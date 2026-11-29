import { spawn } from 'node:child_process';
import { EventEmitter } from 'node:events';

export class AppServerClient extends EventEmitter {
  #process; #nextId = 1; #pending = new Map(); #buffer = '';
  async start() {
    const binary = process.env.CODEX_BIN || 'codex';
    this.#process = spawn(binary, ['app-server', '--stdio'], { stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true });
    this.#process.stdout.setEncoding('utf8'); this.#process.stderr.setEncoding('utf8');
    this.#process.stdout.on('data', chunk => this.#read(chunk));
    this.#process.stderr.on('data', chunk => this.emit('stderr', chunk));
    this.#process.on('error', error => this.emit('error', error));
    this.#process.on('exit', code => { for (const pending of this.#pending.values()) pending.reject(new Error(`app-server zakończył pracę (${code}).`)); this.#pending.clear(); });
    await this.request('initialize', { clientInfo: { name: 'codex_usage_desk', title: 'Codex Usage Desk', version: '0.1.0' }, capabilities: { experimentalApi: true } });
    this.notify('initialized');
  }
  #read(chunk) {
    this.#buffer += chunk;
    while (this.#buffer.includes('\n')) {
      const index = this.#buffer.indexOf('\n'); const line = this.#buffer.slice(0, index).trim(); this.#buffer = this.#buffer.slice(index + 1);
      if (!line) continue;
      let message; try { message = JSON.parse(line); } catch { continue; }
      if (message.id !== undefined && this.#pending.has(message.id)) { const pending = this.#pending.get(message.id); this.#pending.delete(message.id); message.error ? pending.reject(new Error(message.error.message || 'Błąd app-server.')) : pending.resolve(message.result); }
      else if (message.method && message.id !== undefined) this.emit('serverRequest', message);
      else if (message.method) this.emit('notification', message);
    }
  }
  request(method, params = {}) {
    const id = this.#nextId++;
    return new Promise((resolve, reject) => { const timer = setTimeout(() => { this.#pending.delete(id); reject(new Error(`Przekroczono czas oczekiwania: ${method}`)); }, 30_000); this.#pending.set(id, { resolve: value => { clearTimeout(timer); resolve(value); }, reject: error => { clearTimeout(timer); reject(error); } }); this.#process.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`); });
  }
  notify(method, params = {}) { this.#process.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', method, params })}\n`); }
  respond(id, payload) { this.#process.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, ...payload })}\n`); }
  stop() { this.#process?.kill(); }
}
