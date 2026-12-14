import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const REPO = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SCRIPT = join(REPO, 'scripts', 'lint', 'check-plugin-liveness.mjs');

// A fixture project with a git origin, so the script derives a real project key
// the same way onlooker-project-key.sh does. Without a remote the key is empty
// and every event counts as local, which would hide the no_local_events case.
function fixture({ enabled = { 'demo@m': true }, hooks = ['demo-stop'], remote = true } = {}) {
  const root = mkdtempSync(join(tmpdir(), 'liveness-'));
  const project = join(root, 'project');
  mkdirSync(join(project, '.claude'), { recursive: true });
  writeFileSync(join(project, '.claude', 'settings.json'), JSON.stringify({ enabledPlugins: enabled }));
  for (const plugin of Object.keys(enabled).map((k) => k.split('@')[0])) {
    const dir = plugin === 'ecosystem' ? join(project, 'hooks') : join(project, 'plugins', plugin, 'hooks');
    mkdirSync(dir, { recursive: true });
    writeFileSync(join(dir, 'hooks.json'), JSON.stringify(hooks.map((h) => ({ command: `${h}.sh` }))));
  }
  const git = (...a) => execFileSync('git', ['-C', project, ...a], { stdio: 'ignore' });
  git('init', '-q');
  if (remote) git('remote', 'add', 'origin', 'git@github.com:org/liveness-fixture.git');
  mkdirSync(join(root, 'onlooker', 'logs'), { recursive: true });
  // Empty rather than absent: an absent log is the skip path, and several tests
  // need to read the derived project key back out of --json before writing any
  // records.
  writeFileSync(join(root, 'onlooker', 'logs', 'hook-health.jsonl'), '');
  writeFileSync(join(root, 'onlooker', 'logs', 'onlooker-events.jsonl'), '');
  return { root, project, onlooker: join(root, 'onlooker') };
}

const now = () => new Date().toISOString();

function writeLogs(fx, { health = [], events = [] }) {
  writeFileSync(
    join(fx.onlooker, 'logs', 'hook-health.jsonl'),
    health.map((r) => JSON.stringify({ timestamp: now(), ...r })).join('\n'),
  );
  writeFileSync(
    join(fx.onlooker, 'logs', 'onlooker-events.jsonl'),
    events.map((r) => JSON.stringify({ timestamp: now(), ...r })).join('\n'),
  );
}

function run(fx, extra = []) {
  const out = execFileSync(
    process.execPath,
    [SCRIPT, '--project', fx.project, '--onlooker-dir', fx.onlooker, '--json', ...extra],
    { encoding: 'utf8' },
  );
  return JSON.parse(out);
}

function verdictOf(fx, extra = []) {
  return run(fx, extra).rows.find((r) => r.plugin === 'demo').verdict;
}

test('skips when the logs are absent, rather than failing', () => {
  const root = mkdtempSync(join(tmpdir(), 'liveness-'));
  const project = join(root, 'project');
  mkdirSync(join(project, '.claude'), { recursive: true });
  writeFileSync(join(project, '.claude', 'settings.json'), JSON.stringify({ enabledPlugins: { 'demo@m': true } }));
  const out = execFileSync(process.execPath, [SCRIPT, '--project', project, '--onlooker-dir', join(root, 'nope')], {
    encoding: 'utf8',
  });
  assert.match(out, /skipped \(no logs/);
});

test('a plugin whose declared hooks never ran is not_running, not a broken emitter', () => {
  const fx = fixture();
  writeLogs(fx, { health: [{ hook: 'someone-else' }], events: [] });
  assert.equal(verdictOf(fx), 'not_running');
});

test('hooks running with events for this project is live', () => {
  const fx = fixture();
  const key = run(fx).project_key;
  writeLogs(fx, {
    health: [{ hook: 'demo-stop' }],
    events: [{ plugin: 'demo', payload: { project_key: key } }],
  });
  assert.equal(verdictOf(fx), 'live');
});

// The distinction this whole script exists for: emitting elsewhere is a fact
// about where the work happens, not a fault (ecosystem-449.28).
test('events for a different project read as no_local_events, not silent', () => {
  const fx = fixture();
  writeLogs(fx, {
    health: [{ hook: 'demo-stop' }],
    events: [{ plugin: 'demo', payload: { project_key: 'ffffffffffff' } }],
  });
  assert.equal(verdictOf(fx), 'no_local_events');
});

test('hooks running with no events anywhere is silent', () => {
  const fx = fixture();
  writeLogs(fx, { health: [{ hook: 'demo-stop' }], events: [] });
  assert.equal(verdictOf(fx), 'silent');
});

// Hook names come from hooks.json, not from a `<plugin>-` prefix. The substrate
// is the case that proves it: its hooks are named tool-sequence-tracker and the
// like, and a prefix rule reported the whole plugin dead.
test('a hook not named after its plugin is still attributed to it', () => {
  const fx = fixture({ enabled: { 'ecosystem@m': true }, hooks: ['tool-sequence-tracker'] });
  writeLogs(fx, { health: [{ hook: 'tool-sequence-tracker' }], events: [] });
  assert.equal(run(fx).rows.find((r) => r.plugin === 'ecosystem').verdict, 'silent');
});

// The substrate stamps plugin:"onlooker" while being enabled as "ecosystem".
test('substrate events stamped onlooker count for ecosystem', () => {
  const fx = fixture({ enabled: { 'ecosystem@m': true }, hooks: ['turn-tracker'] });
  const key = run(fx).project_key;
  writeLogs(fx, {
    health: [{ hook: 'turn-tracker' }],
    events: [{ plugin: 'onlooker', payload: { project_key: key } }],
  });
  assert.equal(run(fx).rows.find((r) => r.plugin === 'ecosystem').verdict, 'live');
});

test('records older than the window are excluded', () => {
  const fx = fixture();
  const old = new Date(Date.now() - 90 * 86400000).toISOString();
  writeFileSync(join(fx.onlooker, 'logs', 'hook-health.jsonl'), JSON.stringify({ timestamp: old, hook: 'demo-stop' }));
  writeFileSync(join(fx.onlooker, 'logs', 'onlooker-events.jsonl'), '');
  assert.equal(verdictOf(fx, ['--since', '30']), 'not_running');
  assert.equal(verdictOf(fx, ['--since', '365']), 'silent');
});

test('--strict exits non-zero on findings, plain mode does not', () => {
  const fx = fixture();
  writeLogs(fx, { health: [{ hook: 'demo-stop' }], events: [] });
  execFileSync(process.execPath, [SCRIPT, '--project', fx.project, '--onlooker-dir', fx.onlooker], {
    encoding: 'utf8',
  });
  assert.throws(() =>
    execFileSync(process.execPath, [SCRIPT, '--project', fx.project, '--onlooker-dir', fx.onlooker, '--strict'], {
      encoding: 'utf8',
      stdio: 'pipe',
    }),
  );
});

// ecosystem-449.66. One fire writes a start breadcrumb as well as its terminal
// record, so a naive row count reports every plugin as running twice as often as
// it did — and that count is what the "hooks ran Nx, emitted nothing" diagnosis
// is built on.
test('a start breadcrumb is not counted as a separate hook run', () => {
  const fx = fixture();
  writeLogs(fx, {
    health: [
      { hook: 'demo-stop', status: 'started', run_id: 'r1' },
      { hook: 'demo-stop', status: 'success', run_id: 'r1' },
    ],
    events: [],
  });
  const demo = run(fx).rows.find((r) => r.plugin === 'demo');
  assert.equal(demo.hooks, 1);
});

// ecosystem-449.28. Readiness asks whether a plugin has produced events in the
// target repo, and every other verdict reads absence as a fault. For a plugin
// whose inputs do not exist there, absence is correct and permanent — echo
// watching for agent files in a repo with none is enabled, green, and measuring
// nothing, the Wave 0 failure where inspector shipped checks:{}. These pin that
// the checker can tell "not yet" from "not hostable here".
//
// cartographer is the real registered case: scripts/lib/repo-shaped-inputs.json
// lists cartographer.undocumented_entity.globs as an inclusion glob, so these
// use cartographer rather than a synthetic plugin and exercise the shipped
// config. It took over from echo, whose watch_paths was the original registered
// case until ONL-103 retired the stop gate that read it.
test('a plugin whose inclusion globs match nothing here is not_hostable, not a finding', () => {
  const fx = fixture({ enabled: { 'cartographer@m': true }, hooks: ['cartographer-session-start'] });
  // The fixture repo tracks nothing, so no entity directory can match.
  writeLogs(fx, { health: [{ hook: 'cartographer-session-start' }], events: [] });
  const row = run(fx).rows.find((r) => r.plugin === 'cartographer');
  assert.equal(row.verdict, 'not_hostable');
});

test('not_hostable does not count as a finding', () => {
  const fx = fixture({ enabled: { 'cartographer@m': true }, hooks: ['cartographer-session-start'] });
  writeLogs(fx, { health: [{ hook: 'cartographer-session-start' }], events: [] });
  // --strict exits non-zero on findings. A plugin that cannot run here is an
  // answer, so it must not fail the gate.
  execFileSync(process.execPath, [SCRIPT, '--project', fx.project, '--onlooker-dir', fx.onlooker, '--strict'], {
    encoding: 'utf8',
  });
});

test('the same plugin is judged normally once its inputs exist', () => {
  // The other half: without this, the test above would pass on a checker that
  // simply called cartographer not_hostable everywhere.
  const fx = fixture({ enabled: { 'cartographer@m': true }, hooks: ['cartographer-session-start'] });
  mkdirSync(join(fx.project, '.claude', 'agents'), { recursive: true });
  writeFileSync(join(fx.project, '.claude', 'agents', 'reviewer.md'), '# reviewer\n');
  execFileSync('git', ['-C', fx.project, 'add', '-A'], { stdio: 'ignore' });

  writeLogs(fx, { health: [{ hook: 'cartographer-session-start' }], events: [] });
  const row = run(fx).rows.find((r) => r.plugin === 'cartographer');
  assert.notEqual(row.verdict, 'not_hostable');
  assert.equal(row.verdict, 'silent');
});

// A plugin that declares no hooks at all. Echo after ONL-103 is the live case:
// the stop gate was retired and only the measurement harness remains, so it
// ships no hooks.json. Without this split such a plugin read as not_running,
// whose advice is "check enablement and install" -- a fault hunt with no fault
// at the end of it.
test('a plugin that declares no hooks is no_runtime, not not_running', () => {
  const fx = fixture({ enabled: { 'demo@m': true }, hooks: [] });
  writeLogs(fx, { health: [{ hook: 'other-hook' }], events: [] });
  assert.equal(verdictOf(fx), 'no_runtime');
});

test('no_runtime does not count as a finding', () => {
  const fx = fixture({ enabled: { 'demo@m': true }, hooks: [] });
  writeLogs(fx, { health: [{ hook: 'other-hook' }], events: [] });
  execFileSync(process.execPath, [SCRIPT, '--project', fx.project, '--onlooker-dir', fx.onlooker, '--strict'], {
    encoding: 'utf8',
  });
});

test('declaring hooks that never ran is still not_running', () => {
  // The other half of the split: no_runtime must not swallow the real fault it
  // was carved out of.
  const fx = fixture({ enabled: { 'demo@m': true }, hooks: ['demo-stop'] });
  writeLogs(fx, { health: [{ hook: 'someone-elses-hook' }], events: [] });
  assert.equal(verdictOf(fx), 'not_running');
});

test('a plugin with no registered inclusion globs is hostable anywhere', () => {
  // Most plugins react to events, not to a repo's shape. Absent a registry
  // entry the answer must be "hostable", or every unregistered plugin would
  // silently drop out of the soak.
  const fx = fixture();
  writeLogs(fx, { health: [{ hook: 'demo-stop' }], events: [] });
  assert.equal(verdictOf(fx), 'silent');
});

test('a torn final log line is skipped rather than fatal', () => {
  const fx = fixture();
  const key = run(fx).project_key;
  writeFileSync(
    join(fx.onlooker, 'logs', 'hook-health.jsonl'),
    `${JSON.stringify({ timestamp: now(), hook: 'demo-stop' })}\n{"timestamp":"2026`,
  );
  writeFileSync(
    join(fx.onlooker, 'logs', 'onlooker-events.jsonl'),
    JSON.stringify({ timestamp: now(), plugin: 'demo', payload: { project_key: key } }),
  );
  assert.equal(verdictOf(fx), 'live');
});

// ONL-152. The script used to rebuild the project key in JS, from
// --show-toplevel, while the canonical shell lib anchors a remote-less repo on
// --git-common-dir so a linked worktree shares its parent's key. The two only
// disagreed in that one case, so that is the case these pin: the key the script
// reports must be whatever onlooker-project-key.sh says, byte for byte.
const KEY_LIB = join(REPO, 'scripts', 'lib', 'onlooker-project-key.sh');

function canonicalKey(dir) {
  return execFileSync('bash', ['-c', 'source "$1" && onlooker_project_key "$2"', 'bash', KEY_LIB, dir], {
    encoding: 'utf8',
  }).trim();
}

// A remote-less repo with one commit (worktree add needs a commit to check
// out) and a linked worktree beside it, carrying the same plugin fixture.
function worktreeFixture() {
  const fx = fixture({ remote: false });
  const git = (...a) => execFileSync('git', ['-C', fx.project, ...a], { stdio: 'ignore' });
  git('-c', 'user.email=t@example.com', '-c', 'user.name=T', 'commit', '-q', '--allow-empty', '-m', 'init');
  const linked = join(fx.root, 'linked');
  git('worktree', 'add', '-q', linked);
  mkdirSync(join(linked, '.claude'), { recursive: true });
  writeFileSync(join(linked, '.claude', 'settings.json'), JSON.stringify({ enabledPlugins: { 'demo@m': true } }));
  mkdirSync(join(linked, 'plugins', 'demo', 'hooks'), { recursive: true });
  writeFileSync(join(linked, 'plugins', 'demo', 'hooks', 'hooks.json'), JSON.stringify([{ command: 'demo-stop.sh' }]));
  return { ...fx, linked };
}

test('a linked worktree of a remote-less repo gets the canonical key, shared with its parent', () => {
  const fx = worktreeFixture();
  const expected = canonicalKey(fx.linked);
  assert.match(expected, /^[0-9a-f]{12}$/);
  assert.equal(expected, canonicalKey(fx.project), 'the lib itself should give a worktree its parent key');
  assert.equal(run({ ...fx, project: fx.linked }).project_key, expected);
});

test('the reported key matches the canonical lib for a repo with a remote', () => {
  const fx = fixture();
  assert.equal(run(fx).project_key, canonicalKey(fx.project));
});

test('the reported key matches the canonical lib for a remote-less main checkout', () => {
  const fx = fixture({ remote: false });
  assert.equal(run(fx).project_key, canonicalKey(fx.project));
});

// The store prune rotates both logs into monthly gzip segments (ONL-349), so
// right after a rotation the live files hold almost nothing.
test('reads records a rotation moved into monthly segments', () => {
  const fx = fixture();
  const ts = now();
  const key = run(fx).project_key;
  writeFileSync(
    join(fx.onlooker, 'logs', `hook-health.${ts.slice(0, 7)}.jsonl.gz`),
    gzipSync(`${JSON.stringify({ timestamp: ts, hook: 'demo-stop' })}\n`),
  );
  writeFileSync(
    join(fx.onlooker, 'logs', `onlooker-events.${ts.slice(0, 7)}.jsonl.gz`),
    gzipSync(`${JSON.stringify({ timestamp: ts, plugin: 'demo', payload: { project_key: key } })}\n`),
  );
  assert.equal(verdictOf(fx), 'live');
});

test('skips a segment whose month ended before the window', () => {
  const fx = fixture();
  const old = new Date(Date.now() - 200 * 86400000).toISOString();
  writeFileSync(
    join(fx.onlooker, 'logs', `hook-health.${old.slice(0, 7)}.jsonl.gz`),
    gzipSync(`${JSON.stringify({ timestamp: now(), hook: 'demo-stop' })}\n`),
  );
  assert.equal(verdictOf(fx), 'not_running');
});
