// Monthly rotation and retention for logs/ (ONL-349).
//
// onlooker-events.jsonl and hook-health.jsonl grew without limit: ~235MB and
// ~258MB after six months on one machine, and every reader scans the whole
// file. This splits each live log into one gzip segment per calendar month,
// named by the month of the lines it holds:
//
//   logs/onlooker-events.jsonl            live, appended to by every hook
//   logs/onlooker-events.2026-11.jsonl.gz November's lines
//
// Readers that need history go through scripts/lib/log-segments.sh, which
// reads the segments in a window and then the live file.
//
// Rotation is safe without a lock because no writer holds the log open
// between lines: event-append.sh, hook-health.sh and the emitter each open the
// path, append one line in one write(), and close it. Renaming the live file
// therefore sends every later append to a fresh file at the same path. The
// only exposure is a writer that opened the old inode just before the rename
// and writes just after it, so we wait settleMs before reading the renamed
// file, which is far longer than one open+write.
//
// Event lines are redacted on the way into a segment. The secret scrub reads
// only the live log, so a line written before redaction shipped (ONL-348)
// would otherwise be sealed into a segment the scrub never reaches. It is the
// scrub's own per-line function, so a line it already scrubbed passes through
// unchanged. hook-health lines carry no payloads and are copied as they are.
//
// A month's segment is added to, never rewritten: each rotation appends a new
// gzip member, and a multi-member gzip file decompresses as one stream with
// `gzip -dc` and with node's zlib.
import {
  closeSync,
  createReadStream,
  existsSync,
  openSync,
  readdirSync,
  renameSync,
  statSync,
  unlinkSync,
  writeSync,
} from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';
import { loadSecretPatterns, redactEventLine } from './onlooker-redact.mjs';

export const LOG_NAMES = ['onlooker-events', 'hook-health'];

const DAY_MS = 24 * 60 * 60 * 1000;
const MONTH_RE = /^\d{4}-\d{2}$/;
// How far into a log we look for a timestamp before deciding it has none.
// A torn first line must not stop rotation for good.
const PROBE_LINES = 100;
// Flush a month's buffered lines as a gzip member at this size, so a month of
// hook-health (~40MB) never sits in memory whole.
const FLUSH_BYTES = 4 * 1024 * 1024;
const NEWLINE = 0x0a;
const NEWLINE_BYTE = Buffer.from([NEWLINE]);

// Lines as raw bytes, split on the newline byte only. Not node:readline: it
// also ends a line at U+2028 and U+2029, which JSON allows raw inside a
// string, and it decodes to text, which rewrites invalid UTF-8. Both corrupt a
// line that is only being moved. Bytes after the last newline are yielded too:
// by now the file has been renamed and its writers have finished.
async function* readLines(path) {
  let carry = Buffer.alloc(0);
  for await (const chunk of createReadStream(path)) {
    const buf = carry.length > 0 ? Buffer.concat([carry, chunk]) : chunk;
    let start = 0;
    for (let i = buf.indexOf(NEWLINE); i !== -1; i = buf.indexOf(NEWLINE, start)) {
      yield buf.subarray(start, i);
      start = i + 1;
    }
    carry = Buffer.from(buf.subarray(start));
  }
  if (carry.length > 0) yield carry;
}

function monthOf(bytes) {
  try {
    const ts = JSON.parse(bytes.toString('utf8'))?.timestamp;
    if (typeof ts !== 'string') return null;
    const m = ts.slice(0, 7);
    return MONTH_RE.test(m) ? m : null;
  } catch {
    return null;
  }
}

function currentMonth(now) {
  return new Date(now).toISOString().slice(0, 7);
}

// The month after YYYY-MM, as epoch ms at its first instant (UTC).
function monthEndMs(month) {
  const [y, m] = month.split('-').map(Number);
  return Date.UTC(y, m, 1);
}

async function firstMonth(path) {
  let seen = 0;
  for await (const line of readLines(path)) {
    const m = monthOf(line);
    if (m) return m;
    seen += 1;
    if (seen >= PROBE_LINES) break;
  }
  return null;
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function appendMember(segmentPath, bytes) {
  const fd = openSync(segmentPath, 'a');
  try {
    writeSync(fd, gzipSync(bytes));
  } finally {
    closeSync(fd);
  }
}

// Split one file into its months' segments. Lines without a readable month
// (torn appends) go with the line before them, so nothing is dropped.
async function splitIntoSegments(logsDir, name, path, fallbackMonth, transform) {
  const buffers = new Map(); // month -> { lines: Buffer[], bytes: number }
  const counts = new Map(); // month -> lines written
  const flush = (month) => {
    const buf = buffers.get(month);
    if (!buf || buf.lines.length === 0) return;
    appendMember(join(logsDir, `${name}.${month}.jsonl.gz`), Buffer.concat(buf.lines));
    buffers.set(month, { lines: [], bytes: 0 });
  };

  let month = fallbackMonth;
  let lines = 0;
  for await (const line of readLines(path)) {
    if (line.length === 0) continue;
    month = monthOf(line) ?? month;
    const out = transform(line);
    const buf = buffers.get(month) ?? { lines: [], bytes: 0 };
    buf.lines.push(out, NEWLINE_BYTE);
    buf.bytes += out.length + 1;
    buffers.set(month, buf);
    counts.set(month, (counts.get(month) ?? 0) + 1);
    lines += 1;
    if (buf.bytes >= FLUSH_BYTES) flush(month);
  }
  for (const m of counts.keys()) flush(m);
  return { lines, months: [...counts.keys()].sort() };
}

async function rotateOne(logsDir, name, opts, now) {
  const result = { name, rotated: false, linesRotated: 0, months: [], segmentsDeleted: 0, reclaimedBytes: 0 };
  const live = join(logsDir, `${name}.jsonl`);
  const thisMonth = currentMonth(now);

  // A crashed run leaves its renamed file behind; finish it first.
  let pending = [];
  try {
    pending = readdirSync(logsDir)
      .filter((f) => f.startsWith(`${name}.rotating-`) && f.endsWith('.jsonl'))
      .map((f) => join(logsDir, f));
  } catch {
    return result;
  }

  let rotateLive = false;
  if (existsSync(live)) {
    try {
      if (statSync(live).size > 0) {
        const first = await firstMonth(live);
        rotateLive = first !== null && first < thisMonth;
      }
    } catch {
      rotateLive = false;
    }
  }

  if (opts.dryRun) {
    result.rotated = rotateLive || pending.length > 0;
  } else {
    if (rotateLive) {
      const target = join(logsDir, `${name}.rotating-${process.pid}.jsonl`);
      try {
        renameSync(live, target);
        pending.push(target);
        await sleep(opts.settleMs);
      } catch {
        // Vanished between stat and rename: nothing to rotate.
      }
    }
    const months = new Set();
    // A line redaction leaves alone goes out as the bytes it came in as.
    let transform = (bytes) => bytes;
    if (name === 'onlooker-events') {
      const patterns = loadSecretPatterns();
      transform = (bytes) => {
        const { line, count } = redactEventLine(bytes.toString('utf8'), patterns);
        return count === 0 ? bytes : Buffer.from(line, 'utf8');
      };
    }
    for (const path of pending) {
      try {
        const fallback = (await firstMonth(path)) ?? thisMonth;
        const { lines, months: ms } = await splitIntoSegments(logsDir, name, path, fallback, transform);
        unlinkSync(path);
        result.linesRotated += lines;
        for (const m of ms) months.add(m);
        result.rotated = true;
      } catch {
        // Leave the file for the next run rather than lose lines.
      }
    }
    result.months = [...months].sort();
  }

  // Retention: a segment goes once its whole month is older than the window.
  const cutoff = now - opts.retentionDays * DAY_MS;
  const segRe = new RegExp(`^${name}\\.(\\d{4}-\\d{2})\\.jsonl\\.gz$`);
  let files = [];
  try {
    files = readdirSync(logsDir);
  } catch {
    return result;
  }
  for (const f of files) {
    const m = segRe.exec(f);
    if (!m || monthEndMs(m[1]) > cutoff) continue;
    const path = join(logsDir, f);
    let onDisk = 0;
    try {
      onDisk = statSync(path).blocks * 512;
      if (!opts.dryRun) unlinkSync(path);
    } catch {
      continue;
    }
    result.segmentsDeleted += 1;
    result.reclaimedBytes += onDisk;
  }
  return result;
}

// opts: { retentionDays, settleMs, dryRun }
export async function rotateLogs(root, opts, now = Date.now()) {
  const logsDir = join(root, 'logs');
  if (!existsSync(logsDir)) return [];
  const results = [];
  for (const name of LOG_NAMES) {
    results.push(await rotateOne(logsDir, name, opts, now));
  }
  return results;
}
