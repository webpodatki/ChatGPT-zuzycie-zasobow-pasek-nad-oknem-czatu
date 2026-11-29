import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { AppServerClient } from './src/appserver.mjs';
import { normalizeMetrics, summarizePlan } from './src/normalize.mjs';

const ROOT = fileURLToPath(new URL('.', import.meta.url));
const PORT = Number(process.env.PORT || 4318);
const HOST = '127.0.0.1';
const client = new AppServerClient();
const state = { connected: false, error: null, threads: [], selectedThreadId: null, messages: [], approvals: [], plan: [], turnState: 'idle', turnStartedAt: null, tokenUsage: null, rateLimits: null, accountUsage: null };
const subscribers = new Set();
const emit = (type, data) => { const payload = `event: ${type}\ndata: ${JSON.stringify(data)}\n\n`; for (const res of subscribers) res.write(payload); };
const snapshot = () => ({ ...state, metrics: normalizeMetrics(state), planSummary: summarizePlan(state.plan), elapsedMs: state.turnStartedAt ? Date.now() - state.turnStartedAt : 0 });

client.on('notification', ({ method, params }) => {
  if (method === 'account/rateLimits/updated') state.rateLimits = params;
  if (method === 'thread/tokenUsage/updated' && params.threadId === state.selectedThreadId) state.tokenUsage = params.tokenUsage;
  if (method === 'turn/plan/updated' && params.threadId === state.selectedThreadId) state.plan = params.plan || [];
  if (method === 'turn/started' && params.threadId === state.selectedThreadId) { state.turnState = 'working'; state.turnStartedAt = params.startedAt ? Date.parse(params.startedAt) : Date.now(); }
  if (method === 'turn/completed' && params.threadId === state.selectedThreadId) { state.turnState = 'complete'; state.turnStartedAt = null; if (params.plan) state.plan = params.plan; }
  if (method === 'item/agentMessage/delta' && params.threadId === state.selectedThreadId) {
    const last = state.messages.at(-1);
    if (last?.role === 'assistant' && last.streaming) last.text += params.delta || '';
    else state.messages.push({ role: 'assistant', text: params.delta || '', streaming: true });
  }
  if (method === 'item/completed' && params.threadId === state.selectedThreadId) {
    const last = state.messages.at(-1); if (last?.role === 'assistant') last.streaming = false;
  }
  emit('state', snapshot());
});

client.on('serverRequest', request => {
  if (request.method === 'item/commandExecution/requestApproval' || request.method === 'item/fileChange/requestApproval') {
    state.approvals.push({ id: request.id, method: request.method, params: request.params });
    emit('state', snapshot());
  } else {
    client.respond(request.id, { error: { code: -32601, message: 'This client does not support this request.' } });
  }
});

client.on('error', error => { state.error = error.message; emit('state', snapshot()); });

async function refreshUsage() {
  try { state.rateLimits = await client.request('account/rateLimits/read', { excludeResetCreditDetails: true, supportsLunaReserve: false }); }
  catch { state.rateLimits = null; }
  if (state.selectedThreadId) {
    try { state.accountUsage = await client.request('account/usage/read', { threadId: state.selectedThreadId }); }
    catch { state.accountUsage = null; }
  }
}

async function refreshThreads() {
  try {
    const result = await client.request('thread/list', { limit: 40, sortKey: 'updated_at', sortDirection: 'desc', currentAccountOnly: true });
    state.threads = result.data || result.threads || [];
  } catch { state.threads = []; }
  return state.threads;
}

async function selectThread(threadId) {
  const result = await client.request('thread/resume', { threadId, excludeTurns: false, initialTurnsPage: { limit: 12, itemsView: 'full' } });
  state.selectedThreadId = threadId;
  state.messages = [];
  state.plan = [];
  state.tokenUsage = null;
  state.turnState = result.thread?.status?.type === 'active' ? 'working' : 'idle';
  const turns = result.thread?.turns || [];
  for (const turn of turns) for (const item of turn.items || []) {
    if (item.type === 'userMessage') state.messages.push({ role: 'user', text: (item.content || []).map(part => part.text || '').join('\n'), streaming: false });
    if (item.type === 'agentMessage') state.messages.push({ role: 'assistant', text: item.text || '', streaming: false });
  }
  await refreshUsage();
  return result;
}

function json(res, status, data) { res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' }); res.end(JSON.stringify(data)); }
async function body(req) { let raw = ''; for await (const part of req) raw += part; return raw ? JSON.parse(raw) : {}; }

const server = http.createServer(async (req, res) => {
  try {
    if (req.headers.host && ![`${HOST}:${PORT}`, `localhost:${PORT}`].includes(req.headers.host)) return json(res, 403, { error: 'Dozwolone są tylko lokalne połączenia.' });
    if (req.method === 'POST') {
      const origin = req.headers.origin;
      if ((origin && ![`http://${HOST}:${PORT}`, `http://localhost:${PORT}`].includes(origin)) || req.headers['x-codex-usage-desk'] !== 'local') return json(res, 403, { error: 'Odrzucono żądanie spoza lokalnego interfejsu.' });
    }
    const url = new URL(req.url, `http://${HOST}:${PORT}`);
    if (req.method === 'GET' && url.pathname === '/api/state') return json(res, 200, snapshot());
    if (req.method === 'GET' && url.pathname === '/api/events') { res.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-cache', connection: 'keep-alive' }); res.write(`event: state\ndata: ${JSON.stringify(snapshot())}\n\n`); subscribers.add(res); req.on('close', () => subscribers.delete(res)); return; }
    if (req.method === 'POST' && url.pathname === '/api/refresh') { await refreshUsage(); await refreshThreads(); return json(res, 200, snapshot()); }
    if (req.method === 'POST' && url.pathname === '/api/thread/new') {
      const data = await body(req); const result = await client.request('thread/start', { cwd: data.cwd || process.cwd() });
      const id = result.thread?.id || result.threadId; state.selectedThreadId = id; state.messages = []; state.plan = []; state.tokenUsage = null; state.accountUsage = null; state.turnStartedAt = null; state.turnState = 'idle'; await refreshThreads(); await refreshUsage(); emit('state', snapshot()); return json(res, 200, snapshot());
    }
    if (req.method === 'POST' && url.pathname === '/api/thread/select') { const data = await body(req); await selectThread(data.threadId); emit('state', snapshot()); return json(res, 200, snapshot()); }
    if (req.method === 'POST' && url.pathname === '/api/turn/send') {
      if (!state.selectedThreadId) return json(res, 400, { error: 'Najpierw wybierz lub utwórz rozmowę.' });
      const data = await body(req); const text = String(data.text || '').trim(); if (!text) return json(res, 400, { error: 'Wpisz treść wiadomości.' });
      state.messages.push({ role: 'user', text, streaming: false }); state.turnState = 'working'; state.turnStartedAt = Date.now();
      const result = await client.request('turn/start', { threadId: state.selectedThreadId, input: [{ type: 'text', text }] }); emit('state', snapshot()); return json(res, 200, result);
    }
    if (req.method === 'POST' && url.pathname === '/api/approval') {
      const data = await body(req); const approval = state.approvals.find(item => item.id === data.id); if (!approval) return json(res, 404, { error: 'Nie znaleziono prośby o zgodę.' });
      client.respond(approval.id, { result: { decision: data.decision === 'accept' ? 'accept' : 'decline' } }); state.approvals = state.approvals.filter(item => item.id !== approval.id); emit('state', snapshot()); return json(res, 200, snapshot());
    }
    if (req.method === 'GET' && url.pathname.startsWith('/')) {
      const requested = url.pathname === '/' ? '/index.html' : url.pathname;
      const base = resolve(ROOT, 'public'); const path = resolve(base, `.${requested}`); if (!relative(base, path) || relative(base, path).startsWith('..')) return json(res, 403, { error: 'Forbidden' });
      const data = await readFile(path); const mime = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8' }[extname(path)] || 'application/octet-stream'; res.writeHead(200, { 'content-type': mime, 'cache-control': 'no-store' }); return res.end(data);
    }
    return json(res, 404, { error: 'Not found' });
  } catch (error) { json(res, 500, { error: error.message }); }
});

await client.start();
state.connected = true;
await refreshThreads();
await refreshUsage();
emit('state', snapshot());
server.listen(PORT, HOST, () => console.log(`Codex Usage Desk: http://${HOST}:${PORT}`));
setInterval(() => refreshUsage().then(() => emit('state', snapshot())).catch(error => { state.error = error.message; emit('state', snapshot()); }), 60_000).unref();
process.on('SIGINT', () => { client.stop(); server.close(() => process.exit(0)); });

