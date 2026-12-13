// The one-off scrub for secrets already written to the event log and session
// history (ONL-348). Events written before the emitter redacted keep their
// secrets until this runs.
//
// Fixture secrets are built by concatenation so none sits whole in this file.

import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import {
  appendFileSync,
  chmodSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmdirSync,
  statSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(HERE, '..', '..');
const SCRIPT = join(REPO_ROOT, 'scripts', 'onlooker-scrub-secrets.mjs');
const { scrubFile } = await import(pathToFileURL(SCRIPT).href);

const PLACEHOLDER = '[REDACTED:secret]';
const SECRET = 'k'.repeat(20);
const DIRTY = JSON.stringify({
  event_type: 'tool.shell.exec',
  payload: { command: `export API_KEY=${SECRET} && npm test`, exit_code: 0 },
  redacted: false,
});
const CLEAN = JSON.stringify({
  event_type: 'tool.shell.exec',
  payload: { command: 'ls', exit_code: 0 },
  redacted: false,
});

function store(lines, { mode } = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'scrub-'));
  mkdirSync(join(dir, 'logs'));
  mkdirSync(join(dir, 'session-history'));
  const log = join(dir, 'logs', 'onlooker-events.jsonl');
  writeFileSync(log, lines);
  if (mode) chmodSync(log, mode);
  return { dir, log };
}

function cli(dir, ...args) {
  return spawnSync('node', [SCRIPT, '--dir', dir, '--json', ...args], { encoding: 'utf8' });
}

describe('onlooker-scrub-secrets', () => {
  it('dry run reports and writes nothing', () => {
    const { dir, log } = store(`${CLEAN}\n${DIRTY}\n`);
    const before = readFileSync(log);
    const run = cli(dir);
    assert.equal(run.status, 0, run.stderr);
    const [report] = JSON.parse(run.stdout).files;
    assert.equal(report.lines, 2);
    assert.equal(report.lines_changed, 1);
    assert.equal(report.substitutions, 1);
    assert.deepStrictEqual(readFileSync(log), before);
  });

  it('apply removes the secret, marks the event and leaves other lines byte-identical', () => {
    const { dir, log } = store(`${CLEAN}\n${DIRTY}\n`);
    const run = cli(dir, '--apply');
    assert.equal(run.status, 0, run.stderr);
    const text = readFileSync(log, 'utf8');
    assert.ok(!text.includes(SECRET));
    const [first, second] = text.trimEnd().split('\n');
    assert.equal(first, CLEAN);
    const event = JSON.parse(second);
    assert.equal(event.redacted, true);
    assert.equal(event.payload.command, `export API_KEY=${PLACEHOLDER} && npm test`);
  });

  it('scrubs session history files too', () => {
    const { dir } = store(`${CLEAN}\n`);
    const history = join(dir, 'session-history', 'abc.jsonl');
    writeFileSync(history, `${DIRTY}\n`);
    const run = cli(dir, '--apply');
    assert.equal(run.status, 0, run.stderr);
    assert.ok(!readFileSync(history, 'utf8').includes(SECRET));
  });

  it('redacts a torn line as text and leaves the rest of it alone', () => {
    const torn = `{"payload":{"command":"export API_KEY=${SECRET}`;
    const { dir, log } = store(`${torn}\n${CLEAN}\n`);
    cli(dir, '--apply');
    const [first, second] = readFileSync(log, 'utf8').split('\n');
    assert.equal(first, `{"payload":{"command":"export API_KEY=${PLACEHOLDER}`);
    assert.equal(second, CLEAN);
  });

  it('keeps a line appended while the scrub is reading', () => {
    const { log } = store(`${DIRTY}\n`);
    const appended = JSON.stringify({ event_type: 'tool.shell.exec', payload: { command: `MY_TOKEN=${SECRET}` } });
    scrubFile(log, { apply: true, beforeRename: () => appendFileSync(log, `${appended}\n`) });
    const lines = readFileSync(log, 'utf8').trimEnd().split('\n');
    assert.equal(lines.length, 2);
    assert.ok(!lines.join('\n').includes(SECRET));
    assert.equal(JSON.parse(lines[1]).payload.command, `MY_TOKEN=${PLACEHOLDER}`);
  });

  it('is idempotent: a second run changes nothing', () => {
    const { dir, log } = store(`${CLEAN}\n${DIRTY}\n`);
    cli(dir, '--apply');
    const after = readFileSync(log);
    const run = cli(dir, '--apply');
    const [report] = JSON.parse(run.stdout).files;
    assert.equal(report.lines_changed, 0);
    assert.equal(report.substitutions, 0);
    assert.deepStrictEqual(readFileSync(log), after);
  });

  it('preserves the file mode', () => {
    const { dir, log } = store(`${DIRTY}\n`, { mode: 0o600 });
    cli(dir, '--apply');
    assert.equal(statSync(log).mode & 0o777, 0o600);
  });

  it('terminates a partial final line so the next append starts fresh', () => {
    const { dir, log } = store(`${CLEAN}\n{"payload":{"command":"MY_TOKEN=${SECRET}`);
    const run = cli(dir, '--apply');
    const [report] = JSON.parse(run.stdout).files;
    assert.equal(report.partial_lines, 1);
    const text = readFileSync(log, 'utf8');
    assert.ok(text.endsWith('\n'));
    assert.ok(!text.includes(SECRET));
  });

  it('warns about a session active in the last few minutes, not a stale tracker', () => {
    const { dir } = store(`${DIRTY}\n`);
    const trackers = join(dir, 'session-trackers');
    mkdirSync(trackers);
    const stale = join(trackers, 'old-session');
    writeFileSync(stale, '{}');
    const hourAgo = new Date(Date.now() - 60 * 60 * 1000);
    utimesSync(stale, hourAgo, hourAgo);
    assert.doesNotMatch(cli(dir, '--apply').stderr, /active/i);

    writeFileSync(join(trackers, 'live-session'), '{}');
    assert.match(cli(dir, '--apply').stderr, /active/i);
  });

  it('keeps the structure of a valid JSON line that has no payload', () => {
    // Redacting such a line as raw text let the KV pattern's \S+ run through
    // the rest of the compact JSON and cut the line off.
    const line = JSON.stringify({ command: `export API_KEY=${SECRET}`, other: 'x' });
    const { log } = store(`${line}\n`);
    scrubFile(log, { apply: true });
    const parsed = JSON.parse(readFileSync(log, 'utf8'));
    assert.equal(parsed.command, `export API_KEY=${PLACEHOLDER}`);
    assert.equal(parsed.other, 'x');
  });

  it('leaves the bytes of unchanged lines alone, invalid UTF-8 included', () => {
    const odd = Buffer.from([0x7b, 0x22, 0x78, 0x22, 0x3a, 0x22, 0xff, 0xfe, 0x22, 0x7d]); // {"x":"\xff\xfe"}
    const { log } = store(Buffer.concat([odd, Buffer.from(`\n${DIRTY}\n`)]));
    scrubFile(log, { apply: true });
    const after = readFileSync(log);
    assert.deepStrictEqual(after.subarray(0, odd.length), odd);
    assert.ok(!after.toString('latin1').includes(SECRET));
  });

  it('rewrites the target of a symlinked log and keeps the link', () => {
    const { dir, log } = store(`${DIRTY}\n`);
    const real = join(dir, 'real-events.jsonl');
    writeFileSync(real, readFileSync(log));
    const link = join(dir, 'logs', 'linked.jsonl');
    symlinkSync(real, link);
    scrubFile(link, { apply: true });
    assert.ok(lstatSync(link).isSymbolicLink());
    assert.ok(!readFileSync(real, 'utf8').includes(SECRET));
  });

  it('respects the session-history lock and releases its own', () => {
    const { dir } = store(`${CLEAN}\n`);
    const history = join(dir, 'session-history', 'locked.jsonl');
    writeFileSync(history, `${DIRTY}\n`);
    // tool_history_append holds <file>.lock.d while it appends (portable-lock.sh).
    mkdirSync(`${history}.lock.d`);
    assert.throws(() => scrubFile(history, { apply: true, lockTimeoutMs: 100 }), /lock/);
    assert.ok(readFileSync(history, 'utf8').includes(SECRET), 'a locked file is left alone');

    rmdirSync(`${history}.lock.d`);
    scrubFile(history, { apply: true, lockTimeoutMs: 100 });
    assert.ok(!readFileSync(history, 'utf8').includes(SECRET));
    assert.ok(!existsSync(`${history}.lock.d`), 'the scrub released its lock');
  });
});
