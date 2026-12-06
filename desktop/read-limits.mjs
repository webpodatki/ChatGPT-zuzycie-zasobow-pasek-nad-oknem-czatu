import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';

const child = spawn('codex app-server', [], {
  shell: true, windowsHide: true, stdio: ['pipe', 'pipe', 'ignore']
});
let finished = false;
const rl = createInterface({ input: child.stdout });
const timer = setTimeout(() => finish('Przekroczono czas odczytu.'), 45000);
function finish(error, data) {
  if (finished) return;
  finished = true;
  clearTimeout(timer);
  rl.close();
  child.stdin.end();
  if (error) {
    console.error(error);
    process.exitCode = 1;
  } else console.log(JSON.stringify(data));
  const stop = setTimeout(() => child.kill(), 1000);
  stop.unref();
}
function send(value) {
  child.stdin.write(JSON.stringify(value) + '\n');
}
child.on('error', () => finish('Nie mozna uruchomic Codex.'));
child.stdin.on('error', () => finish('Polaczenie z Codex zostalo przerwane.'));
child.on('exit', () => finish('Codex zakonczyl prace przed odczytem.'));
rl.on('line', line => {
  let m;
  try { m = JSON.parse(line); } catch { return; }
  if (m.id !== 1 && m.id !== 2) return;
  if (m.error) return finish('Codex odrzucil odczyt limitow.');
  if (m.id === 1) {
    send({method:'initialized'});
    send({id:2,method:'account/rateLimits/read'});
    return;
  }
  const r = m.result || {};
  const limits = r.rateLimits || {};
  const windows = [limits.primary, limits.secondary].filter(w =>
    w && Number.isFinite(w.usedPercent) && w.usedPercent >= 0 &&
    w.usedPercent <= 100 && Number.isFinite(w.windowDurationMins)
  ).map(w => ({ usedPercent:w.usedPercent, windowDurationMins:w.windowDurationMins,
    resetsAt:Number.isFinite(w.resetsAt) ? w.resetsAt : null }));
  finish(null, { plan:limits.planType || null, windows,
    resets:r.rateLimitResetCredits?.availableCount ?? null,
    readAt:new Date().toISOString() });
});
send({id:1,method:'initialize',params:{clientInfo:{name:'usage-overlay',version:'0.1.0'}}});
