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
// Run --apply with no Claude Code session open. Appends take no lock, and a
// hook that already has the log open keeps appending to the old file after the
// rename, so a line written in that window is lost. The scrub re-reads until
// the file stops growing before it renames, which narrows the window but
// cannot close it. It warns when a session tracker was touched recently.
//
// Usage:
//   node scripts/onlooker-scrub-secrets.mjs [--dir <path>] [--apply] [--json]
import {
  chmodSync,
  existsSync,
  readdirSync,
  readFileSync,
  renameSync,
  statSync,
  unlinkSync,
  writeFileSync,
} from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { loadSecretPatterns, redactPayload, redactString } from './lib/onlooker-redact.mjs';

// A tracker touched this recently means a session may still be writing.
// Trackers themselves linger for 48h (onlooker-store-prune.mjs), so their mere
// presence says nothing.
const ACTIVE_WINDOW_MS = 10 * 60 * 1000;

function scrubLine(line, patterns) {
  let parsed;
  try {
    parsed = JSON.parse(line);
  } catch {
    parsed = undefined;
  }
  if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed) && 'payload' in parsed) {
    const { payload, count } = redactPayload(parsed.payload, patterns);
    if (count === 0) return { line, count };
    return { line: JSON.stringify({ ...parsed, payload, redacted: true }), count };
  }
  // A torn line (ONL-301) or anything else that is not an event: redact it as
  // text and otherwise leave it as it was.
  const { text, count } = redactString(line, patterns);
  return { line: text, count };
}

// Read the whole file, then keep reading whatever was appended since until the
// size holds still. Returns the bytes read.
function readSettled(path, beforeRename) {
  let content = readFileSync(path);
  beforeRename?.();
  for (;;) {
    const size = statSync(path).size;
    if (size === content.length) return content;
    content = readFileSync(path);
  }
}

/**
 * Scrub one JSONL file. Returns {path, lines, lines_changed, substitutions,
 * partial_lines}. Writes only with `apply` and only when something changed.
 *
 * `beforeRename` is a test hook: it runs after the first read, standing in for
 * a hook that appends while the scrub works.
 */
export function scrubFile(path, { apply = false, patterns = loadSecretPatterns(), beforeRename } = {}) {
  const content = readSettled(path, apply ? beforeRename : undefined).toString('utf8');
  const pieces = content.split('\n');
  // split leaves '' after a trailing newline; anything else is a line no writer
  // can finish in the new file, since its writer holds the old one.
  const tail = pieces.pop();
  const partial = tail !== '' ? 1 : 0;
  if (partial) pieces.push(tail);

  let linesChanged = 0;
  let substitutions = 0;
  const out = pieces.map((line) => {
    if (line === '') return line;
    const result = scrubLine(line, patterns);
    if (result.count > 0) {
      linesChanged += 1;
      substitutions += result.count;
    }
    return result.line;
  });

  const report = {
    path,
    lines: pieces.filter((l) => l !== '').length,
    lines_changed: linesChanged,
    substitutions,
    partial_lines: partial,
  };
  if (!apply || (linesChanged === 0 && partial === 0)) return report;

  const tmp = `${path}.scrub-${process.pid}`;
  try {
    writeFileSync(tmp, `${out.join('\n')}\n`, { mode: statSync(path).mode & 0o777 });
    chmodSync(tmp, statSync(path).mode & 0o777);
    renameSync(tmp, path);
  } catch (err) {
    if (existsSync(tmp)) unlinkSync(tmp);
    throw err;
  }
  return report;
}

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
