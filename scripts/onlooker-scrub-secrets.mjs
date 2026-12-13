#!/usr/bin/env node
// One-off scrub for secrets already on disk in the Onlooker store (ONL-348).
//
// The emitter redacts payloads before they are written now, but every event
// written before that change keeps whatever it captured: Bash commands as
// typed, WebFetch URLs whole, prompt excerpts. This rewrites those stores with
// the same redaction the emitter applies, from the same pattern table.
//
// DRY RUN BY DEFAULT. Without --apply it reports what it would change and
// writes nothing.
//
// Run --apply with no Claude Code session open. Session-history appends take a
// lock, and the scrub holds it, so those files are safe either way. Appends to
// the main log take none: a hook that already has it open keeps appending to
// the old file after the rename, so a line written in that window is lost. The
// scrub re-reads until the file stops growing before it renames, which narrows
// the window but cannot close it. It warns when a session tracker was touched
// recently.
//
// Usage:
//   node scripts/onlooker-scrub-secrets.mjs [--dir <path>] [--apply] [--json]
import {
  chmodSync,
  closeSync,
  existsSync,
  mkdirSync,
  openSync,
  readdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmdirSync,
  statSync,
  unlinkSync,
  writeSync,
} from 'node:fs';
import { homedir } from 'node:os';
import { basename, dirname, join } from 'node:path';
import { loadSecretPatterns, redactPayload, redactString } from './lib/onlooker-redact.mjs';

// A tracker touched this recently means a session may still be writing.
// Trackers themselves linger for 48h (onlooker-store-prune.mjs), so their mere
// presence says nothing.
const ACTIVE_WINDOW_MS = 10 * 60 * 1000;

// How long to wait for a writer's lock before leaving the file for a later run.
// portable-lock.sh treats a lock older than 5s as abandoned, so waiting longer
// would only race the writer that breaks it.
const LOCK_TIMEOUT_MS = 5000;
const NEWLINE = 0x0a;

function scrubLine(line, patterns) {
  let parsed;
  try {
    parsed = JSON.parse(line);
  } catch {
    // A torn line (ONL-301) is text, not JSON: redact it as text and otherwise
    // leave it as it was. A torn line can hold a secret as well as any other.
    const { text, count } = redactString(line, patterns);
    return { line: text, count };
  }
  if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed) && 'payload' in parsed) {
    const { payload, count } = redactPayload(parsed.payload, patterns);
    if (count === 0) return { line, count };
    return { line: JSON.stringify({ ...parsed, payload, redacted: true }), count };
  }
  // Valid JSON that is not an event. Redacted as a value, never as raw text:
  // compact JSON has no spaces, so the KV pattern's \S+ would run through the
  // rest of the line and cut it off.
  const { payload, count } = redactPayload(parsed, patterns);
  return { line: count === 0 ? line : JSON.stringify(payload), count };
}

// Split on newline bytes, not characters, so a line the scrub does not change
// goes back out byte for byte, invalid UTF-8 included.
function splitLines(buf) {
  const lines = [];
  let start = 0;
  for (let i = buf.indexOf(NEWLINE); i !== -1; i = buf.indexOf(NEWLINE, start)) {
    lines.push(buf.subarray(start, i));
    start = i + 1;
  }
  // Bytes after the last newline are a line no writer can finish in the new
  // file, since its writer holds the old one.
  return { lines, partial: start < buf.length ? buf.subarray(start) : null };
}

// Read the whole file, then keep reading whatever was appended since until the
// size holds still.
function readSettled(path, beforeRename) {
  let content = readFileSync(path);
  beforeRename?.();
  for (;;) {
    if (statSync(path).size === content.length) return content;
    content = readFileSync(path);
  }
}

// The lock tool_history_append takes around each session-history append
// (portable-lock.sh: mkdir of "<file>.lock.d"). Holding it from the first read
// to the rename closes the append race for session history. The main log's
// writers take no lock, so there it only keeps two scrubs apart.
function acquireLock(lockdir, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  const pause = new Int32Array(new SharedArrayBuffer(4));
  for (;;) {
    try {
      mkdirSync(lockdir);
      return () => rmdirSync(lockdir);
    } catch (err) {
      if (err.code !== 'EEXIST') throw err;
      if (Date.now() >= deadline) throw new Error(`lock held at ${lockdir}; left for a later run`);
      Atomics.wait(pause, 0, 0, 20);
    }
  }
}

/**
 * Scrub one JSONL file. Returns {path, lines, lines_changed, substitutions,
 * partial_lines}. Writes only with `apply` and only when something changed.
 *
 * A symlink is followed: its target is rewritten and the link is kept.
 *
 * `beforeRename` is a test hook: it runs after the first read, standing in for
 * a hook that appends while the scrub works.
 */
export function scrubFile(
  path,
  { apply = false, patterns = loadSecretPatterns(), beforeRename, lockTimeoutMs = LOCK_TIMEOUT_MS } = {},
) {
  const release = apply ? acquireLock(`${path}.lock.d`, lockTimeoutMs) : () => {};
  try {
    const target = realpathSync(path);
    const { lines, partial } = splitLines(readSettled(target, apply ? beforeRename : undefined));
    if (partial) lines.push(partial);

    let linesChanged = 0;
    let substitutions = 0;
    const out = lines.map((bytes) => {
      if (bytes.length === 0) return bytes;
      const result = scrubLine(bytes.toString('utf8'), patterns);
      if (result.count === 0) return bytes;
      linesChanged += 1;
      substitutions += result.count;
      return Buffer.from(result.line, 'utf8');
    });

    const report = {
      path,
      lines: lines.filter((l) => l.length > 0).length,
      lines_changed: linesChanged,
      substitutions,
      partial_lines: partial ? 1 : 0,
    };
    if (!apply || (linesChanged === 0 && !partial)) return report;

    const mode = statSync(target).mode & 0o777;
    const tmp = join(dirname(target), `.${basename(target)}.scrub-${process.pid}`);
    try {
      const fd = openSync(tmp, 'w', mode);
      try {
        for (const bytes of out) {
          writeSync(fd, bytes);
          writeSync(fd, NEWLINE_BYTE);
        }
      } finally {
        closeSync(fd);
      }
      chmodSync(tmp, mode);
      renameSync(tmp, target);
    } catch (err) {
      if (existsSync(tmp)) unlinkSync(tmp);
      throw err;
    }
    return report;
  } finally {
    release();
  }
}

const NEWLINE_BYTE = Buffer.from([NEWLINE]);

function targets(dir) {
  const files = [];
  const log = join(dir, 'logs', 'onlooker-events.jsonl');
  if (existsSync(log)) files.push(log);
  const history = join(dir, 'session-history');
  if (existsSync(history)) {
    for (const name of readdirSync(history).sort()) {
      if (name.endsWith('.jsonl')) files.push(join(history, name));
    }
  }
  return files;
}

function activeSessions(dir) {
  const trackers = join(dir, 'session-trackers');
  if (!existsSync(trackers)) return [];
  const cutoff = Date.now() - ACTIVE_WINDOW_MS;
  return readdirSync(trackers).filter((name) => {
    try {
      return statSync(join(trackers, name)).mtimeMs >= cutoff;
    } catch {
      return false;
    }
  });
}

function parseArgs(argv) {
  const opts = { dir: process.env.ONLOOKER_DIR || join(homedir(), '.onlooker'), apply: false, json: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--apply') opts.apply = true;
    else if (arg === '--json') opts.json = true;
    else if (arg === '--dir') opts.dir = argv[++i];
    else throw new Error(`unknown argument: ${arg}`);
  }
  return opts;
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const patterns = loadSecretPatterns();

  if (opts.apply) {
    const active = activeSessions(opts.dir);
    if (active.length > 0) {
      console.error(
        `warning: ${active.length} session(s) active in the last 10 minutes. ` +
          'A line a running session appends during the rewrite can be lost; close them and run again to be safe.',
      );
    }
  }

  const files = [];
  let failed = false;
  for (const path of targets(opts.dir)) {
    try {
      files.push(scrubFile(path, { apply: opts.apply, patterns }));
    } catch (err) {
      failed = true;
      console.error(`could not scrub ${path}: ${err.message}`);
    }
  }

  if (opts.json) {
    console.log(JSON.stringify({ applied: opts.apply, files }));
  } else {
    const changed = files.filter((f) => f.lines_changed > 0 || f.partial_lines > 0);
    const lines = changed.reduce((n, f) => n + f.lines_changed, 0);
    const subs = changed.reduce((n, f) => n + f.substitutions, 0);
    for (const f of changed) {
      console.log(
        `${f.path}: ${f.lines_changed} of ${f.lines} lines, ${f.substitutions} substitution(s)` +
          (f.partial_lines ? ', 1 partial final line' : ''),
      );
    }
    const verb = opts.apply ? 'Scrubbed' : 'Would scrub';
    console.log(`${verb} ${lines} line(s), ${subs} substitution(s), in ${changed.length} of ${files.length} file(s).`);
    if (!opts.apply && changed.length > 0) console.log('Dry run: nothing was written. Re-run with --apply to rewrite.');
  }
  process.exitCode = failed ? 1 : 0;
}

const isMain = process.argv[1]?.endsWith('onlooker-scrub-secrets.mjs') ?? false;
if (isMain) {
  try {
    main();
  } catch (err) {
    console.error(err.message);
    process.exit(1);
  }
}
