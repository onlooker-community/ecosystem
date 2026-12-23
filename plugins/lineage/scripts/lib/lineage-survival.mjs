#!/usr/bin/env node
// Did the lines the agent added last? (ONL-385)
//
// Reads the project's change ledger and measures, once per change, how many of
// its added lines are still in the file at the tip of the default branch at
// least `days` after the change. Design and rationale:
// docs/superpowers/specs/2026-12-22-code-survival-design.md.
//
// Read-only against the repository: no fetch, no checkout, nothing written
// inside it. The only file written is the state file named by --state, by
// temp file and rename, BEFORE any event is printed. A run killed between the
// two loses its events rather than repeating them on the next run.
//
// Output: one `onlooker-event.mjs emit-batch` params line per event on stdout,
// measured events first and the run's lineage.survival.scanned last. Nothing
// else goes to stdout. No path, snippet or line ever reaches an event.
//
// Arguments (all --name=value): ledger, state, repo, project-key, session-id,
// days, landing-days, budget-ms, max-events, backfill-days, min-line-chars.
// LINEAGE_SURVIVAL_NOW (epoch seconds) overrides the clock for tests.

import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs';

const started = performance.now();
const DAY = 86400;

function parseArgs(argv) {
  const out = {};
  for (const a of argv) {
    const m = /^--([a-z-]+)=(.*)$/s.exec(a);
    if (m) out[m[1]] = m[2];
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
const int = (v, dflt) => (/^\d+$/.test(String(v ?? '')) ? Number(v) : dflt);
const cfg = {
  ledger: args.ledger,
  state: args.state,
  repo: args.repo,
  projectKey: args['project-key'] ?? '',
  sessionId: args['session-id'] || 'unknown',
  days: int(args.days, 7),
  landingDays: int(args['landing-days'], 30),
  budgetMs: int(args['budget-ms'], 5000),
  maxEvents: Math.max(1, int(args['max-events'], 200)),
  backfillDays: int(args['backfill-days'], 30),
  minLineChars: int(args['min-line-chars'], 4),
};
if (cfg.landingDays < cfg.days) cfg.landingDays = cfg.days;
const now = int(process.env.LINEAGE_SURVIVAL_NOW, Math.floor(Date.now() / 1000));

const events = [];
const emit = (event_type, payload) =>
  events.push(JSON.stringify({ plugin: 'lineage', session_id: cfg.sessionId, event_type, payload }));

const scan = {
  project_key: cfg.projectKey,
  reference: 'default_branch',
  days: cfg.days,
  records_considered: 0,
  measured: 0,
  held: 0,
  released: 0,
  skipped: { unknown_author: 0, tool_generated: 0, generated_file: 0, backfill: 0 },
  lines_added: 0,
  lines_measured: 0,
  backlog_remaining: 0,
  budget_ms: cfg.budgetMs,
  elapsed_ms: 0,
  stop_reason: 'caught_up',
};

function finish(stopReason) {
  scan.stop_reason = stopReason;
  scan.elapsed_ms = Math.round(performance.now() - started);
  emit('lineage.survival.scanned', scan);
  process.stdout.write(events.map((e) => `${e}\n`).join(''));
}

function git(...a) {
  return execFileSync('git', ['-C', cfg.repo, ...a], {
    encoding: 'utf8',
    maxBuffer: 1 << 30,
    stdio: ['ignore', 'pipe', 'ignore'],
  });
}

function tryGit(...a) {
  try {
    return git(...a).trim();
  } catch {
    return '';
  }
}

// --- Reference -------------------------------------------------------------

// The default branch's tip as this machine last fetched it, then a local main
// or master, then HEAD. Never fetches. The kind travels in every event.
function resolveReference() {
  const originHead = tryGit('symbolic-ref', '--quiet', '--short', 'refs/remotes/origin/HEAD');
  if (originHead && tryGit('rev-parse', '--verify', '--quiet', `${originHead}^{commit}`)) {
    return { ref: originHead, kind: 'default_branch' };
  }
  for (const b of ['main', 'master']) {
    if (tryGit('rev-parse', '--verify', '--quiet', `refs/heads/${b}^{commit}`)) {
      return { ref: `refs/heads/${b}`, kind: 'default_branch' };
    }
  }
  if (tryGit('rev-parse', '--verify', '--quiet', 'HEAD^{commit}')) return { ref: 'HEAD', kind: 'head' };
  return null;
}

// --- State -----------------------------------------------------------------

function readState() {
  if (!existsSync(cfg.state)) return null;
  try {
    const s = JSON.parse(readFileSync(cfg.state, 'utf8'));
    return s && typeof s === 'object' ? s : null;
  } catch {
    return null;
  }
}

function writeState(s) {
  const tmp = `${cfg.state}.tmp.${process.pid}`;
  writeFileSync(tmp, `${JSON.stringify(s)}\n`);
  renameSync(tmp, cfg.state);
}

// --- Main ------------------------------------------------------------------

function main() {
  if (!cfg.ledger || !existsSync(cfg.ledger)) return finish('no_ledger');
  const reference = resolveReference();
  if (!reference) return finish('no_reference');
  scan.reference = reference.kind;
  const { ref } = reference;

  const prior = readState();
  const state = {
    watermark_change_id: prior?.watermark_change_id ?? '',
    scanned_at: new Date(now * 1000).toISOString().replace(/\.\d{3}Z$/, 'Z'),
    reference: reference.kind,
    // Fixed at the first scan, so a backfill that the event cap spreads over
    // several runs skips the same records on every one of them.
    backfill_before_epoch: prior?.backfill_before_epoch ?? (cfg.backfillDays > 0 ? now - cfg.backfillDays * DAY : 0),
    held: Array.isArray(prior?.held) ? prior.held : [],
  };

  const records = [];
  for (const line of readFileSync(cfg.ledger, 'utf8').split('\n')) {
    if (!line.trim()) continue;
    try {
      const r = JSON.parse(line);
      if (typeof r?.change_id === 'string' && typeof r.file_path === 'string') records.push(r);
    } catch {
      // A torn or hand-edited line is skipped, never fatal.
    }
  }
  records.sort((a, b) => (a.change_id < b.change_id ? -1 : a.change_id > b.change_id ? 1 : 0));
  const byId = new Map(records.map((r) => [r.change_id, r]));

  const agedBefore = now - cfg.days * DAY;
  const pending = records.filter((r) => r.change_id > state.watermark_change_id && r.ts_epoch <= agedBefore);
  const heldIds = state.held.map((h) => h.change_id).filter((id) => byId.has(id));

  if (pending.length === 0 && heldIds.length === 0) {
    writeState(state);
    return finish('caught_up');
  }

  const idx = buildIndex(ref);
  const ctx = { ref, idx, records, cache: new Map(), byRel: null };
  ctx.byRel = groupByRel(records, ctx);

  // Plan first, without reading a single file version: which changes reach
  // an outcome this run and which stay held. The budget and the event cap
  // bound the plan; every file version the plan needs is then read through
  // ONE git cat-file process, and only then is anything measured.
  const plan = [];
  const stillHeld = [];
  let stop = 'caught_up';
  const overBudget = () => performance.now() - started > cfg.budgetMs;
  const capped = () => plan.length >= cfg.maxEvents;

  // Held changes first: they are the oldest work outstanding.
  for (let i = 0; i < heldIds.length; i++) {
    if (capped() || overBudget()) {
      stop = capped() ? 'event_cap' : 'budget';
      for (const id of heldIds.slice(i)) stillHeld.push({ change_id: id });
      break;
    }
    const r = byId.get(heldIds[i]);
    const res = resolveFor(r, ctx);
    if (!res) {
      // Resolved once, not now: the worktree it lived in went away, so it
      // cannot be checked for landing again.
      plan.push({ r, res: null, verdict: 'unresolved', released: true });
      continue;
    }
    const verdict = landing(r, res, ctx);
    if (verdict === 'hold') stillHeld.push({ change_id: r.change_id });
    else plan.push({ r, res, verdict, released: true });
  }

  let watermark = state.watermark_change_id;
  if (stop === 'caught_up') {
    idx.prefetchGenerated(pending.map((r) => resolveFor(r, ctx)?.rel).filter(Boolean));
    for (const r of pending) {
      if (capped()) {
        stop = 'event_cap';
        break;
      }
      if (overBudget()) {
        stop = 'budget';
        break;
      }
      scan.records_considered++;
      planNew(r, ctx, state, plan, stillHeld);
      watermark = r.change_id;
    }
  }

  const specs = [];
  for (const p of plan) {
    if (!p.res) continue;
    const priorCommit = idx.commitBefore(p.r.ts_epoch);
    if (priorCommit) specs.push(`${priorCommit.h}:${p.res.rel}`);
    if (idx.refTree.has(p.res.head)) specs.push(`${ref}:${p.res.head}`);
  }
  idx.prefetchBlobs(specs);

  for (const p of plan) {
    if (p.verdict === 'unresolved') emitMeasured(p.r, measureLines(p.r, null, ctx), 'path_unresolved');
    else emitFinal(p.r, p.res, p.verdict, ctx);
    if (p.released) scan.released++;
  }

  state.watermark_change_id = watermark;
  state.held = stillHeld;
  scan.held = stillHeld.length;
  scan.backlog_remaining = records.filter((r) => r.change_id > watermark && r.ts_epoch <= agedBefore).length;
  writeState(state);
  return finish(stop);
}

function planNew(r, ctx, state, plan, stillHeld) {
  if (r.authorship === 'unknown') {
    scan.skipped.unknown_author++;
    return;
  }
  if (r.provenance_kind === 'tool_generated') {
    scan.skipped.tool_generated++;
    return;
  }
  if (state.backfill_before_epoch > 0 && r.ts_epoch < state.backfill_before_epoch) {
    scan.skipped.backfill++;
    return;
  }
  const res = resolveFor(r, ctx);
  if (!res) {
    plan.push({ r, res: null, verdict: 'unresolved' });
    return;
  }
  if (ctx.idx.generated(res.rel)) {
    scan.skipped.generated_file++;
    return;
  }
  const verdict = landing(r, res, ctx);
  if (verdict === 'hold') stillHeld.push({ change_id: r.change_id });
  else plan.push({ r, res, verdict });
}

// Records per repository-relative path, in change_id order, for the
// uncommitted-span lookup. Built once; a ledger repeats paths thousands of
// times.
function groupByRel(records, ctx) {
  const by = new Map();
  for (const r of records) {
    const res = resolveFor(r, ctx);
    if (!res) continue;
    let list = by.get(res.rel);
    if (!list) {
      list = [];
      by.set(res.rel, list);
    }
    list.push(r);
  }
  return by;
}

// landed | not_landed | hold. Landed means a first-parent commit on the
// reference, later than the change, touched its path or the path it was
// renamed to. An unrelated commit to the same file counts too: see the spec's
// section 2.4 for why that is accepted.
function landing(r, res, ctx) {
  const times = [...(ctx.idx.touch.get(res.rel) ?? []), ...(ctx.idx.touch.get(res.head) ?? [])];
  if (times.some((t) => t > r.ts_epoch)) return 'landed';
  return now - r.ts_epoch > cfg.landingDays * DAY ? 'not_landed' : 'hold';
}

function emitFinal(r, res, verdict, ctx) {
  const lines = measureLines(r, res, ctx);
  if (verdict === 'not_landed') {
    lines.surviving = 0;
    return emitMeasured(r, lines, 'not_landed');
  }
  const atHead = ctx.idx.refTree.has(res.head);
  if (!atHead) {
    lines.surviving = 0;
    return emitMeasured(r, lines, 'file_deleted');
  }
  return emitMeasured(r, lines, lines.measured === 0 ? 'no_measurable_lines' : 'measured');
}

function emitMeasured(r, lines, outcome) {
  const scopeKind =
    typeof r.content_scope === 'string' && r.content_scope
      ? r.content_scope
      : ['Edit', 'Write', 'MultiEdit'].includes(r.tool)
        ? 'exact'
        : 'unknown';
  const tool = ['Edit', 'Write', 'MultiEdit', 'Bash'].includes(r.tool) ? r.tool : 'Bash';
  const payload = {
    project_key: cfg.projectKey,
    change_id: r.change_id,
    tool,
    scope: ['exact', 'delta', 'cumulative', 'unknown'].includes(scopeKind) ? scopeKind : 'unknown',
    reference: scan.reference,
    days_elapsed: Math.max(0, Math.floor((now - r.ts_epoch) / DAY)),
    outcome,
    lines_added: Number.isInteger(r.lines_added) && r.lines_added >= 0 ? r.lines_added : 0,
    lines_measured: lines.measured,
    lines_surviving: Math.min(lines.surviving, lines.measured),
    lines_excluded: lines.excluded,
    snippet_truncated: lines.truncated,
  };
  scan.measured++;
  scan.lines_added += payload.lines_added;
  scan.lines_measured += payload.lines_measured;
  emit('lineage.survival.measured', payload);
}

// --- Lines -----------------------------------------------------------------

const TRUNC = /… \[truncated \d+ chars\]$/;
const HAS_WORD = /[\p{L}\p{N}]/u;

function snippetLines(r) {
  let snip = Array.isArray(r.added_snippets) && typeof r.added_snippets[0] === 'string' ? r.added_snippets[0] : '';
  let truncated = false;
  if (TRUNC.test(snip)) {
    truncated = true;
    snip = snip.replace(TRUNC, '');
  }
  const ls = snip === '' ? [] : snip.split('\n');
  // The cap cuts mid-line; the partial last line can never match.
  if (truncated) ls.pop();
  return { ls, truncated };
}

// Measured lines of a change, with what was excluded and why. res is null for
// a change whose path did not resolve: only the per-line exclusions apply.
function measureLines(r, res, ctx) {
  const { ls, truncated } = snippetLines(r);
  const excluded = { trivial: 0, redacted: 0, preexisting: 0, repeated: 0 };
  let pre = new Set();
  const earlier = new Set();
  let atHead = null;

  if (res) {
    const priorCommit = ctx.idx.commitBefore(r.ts_epoch);
    if (priorCommit) pre = ctx.idx.blob(`${priorCommit.h}:${res.rel}`) ?? new Set();
    // The uncommitted span: earlier records of the same file after the commit
    // the change was made on top of. Their lines are cumulative repeats or an
    // earlier edit's work, never this change's.
    for (const e of ctx.byRel.get(res.rel) ?? []) {
      if (e.change_id >= r.change_id) break;
      if (priorCommit && e.ts_epoch <= priorCommit.t) continue;
      for (const l of snippetLines(e).ls) earlier.add(l.trim());
    }
    if (ctx.idx.refTree.has(res.head)) atHead = ctx.idx.blob(`${ctx.ref}:${res.head}`);
  }

  const seen = new Set();
  let measured = 0;
  let surviving = 0;
  for (const raw of ls) {
    const l = raw.trim();
    if (l.length < cfg.minLineChars || !HAS_WORD.test(l)) {
      excluded.trivial++;
      continue;
    }
    if (l.includes('[REDACTED:')) {
      excluded.redacted++;
      continue;
    }
    if (pre.has(l)) {
      excluded.preexisting++;
      continue;
    }
    if (earlier.has(l) || seen.has(l)) {
      excluded.repeated++;
      continue;
    }
    seen.add(l);
    measured++;
    if (atHead?.has(l)) surviving++;
  }
  return { measured, surviving, excluded, truncated };
}

// --- Paths -----------------------------------------------------------------

// Repository-relative path of a record, and where the reference has it now.
// Cached per file_path: a ledger repeats paths thousands of times.
function resolveFor(r, ctx) {
  const key = `${r.rel_path ?? ''}\u0000${r.file_path}`;
  if (ctx.cache.has(key)) return ctx.cache.get(key);
  const rel = relPath(r, ctx.idx);
  const res = rel ? { rel, head: ctx.idx.follow(rel) } : null;
  ctx.cache.set(key, res);
  return res;
}

function relPath(r, idx) {
  if (typeof r.rel_path === 'string' && r.rel_path && !r.rel_path.startsWith('/')) return r.rel_path;
  const abs = r.file_path;
  for (const root of idx.roots) {
    if (abs.startsWith(`${root}/`)) return abs.slice(root.length + 1);
  }
  // A worktree that no longer exists: the longest suffix the reference knows.
  const parts = abs.split('/').filter(Boolean);
  for (let i = 0; i < parts.length; i++) {
    const suffix = parts.slice(i).join('/');
    if (!idx.known(suffix)) continue;
    if (parts.length - i > 1) return suffix;
    // One component, such as README.md, names a file in most repositories.
    // Trust it only when its directory has the name of a live worktree root.
    const parent = parts[i - 1];
    return parent && idx.rootNames.has(parent) ? suffix : null;
  }
  return null;
}

// --- Git index -------------------------------------------------------------

function buildIndex(ref) {
  const roots = tryGit('worktree', 'list', '--porcelain')
    .split('\n')
    .filter((l) => l.startsWith('worktree '))
    .map((l) => l.slice(9));
  const rootNames = new Set(roots.map((r) => r.split('/').pop()));

  const refTree = new Set(tryGit('ls-tree', '-r', '--name-only', ref).split('\n').filter(Boolean));

  // One pass over the reference's first-parent history: when each path was
  // touched, the commit times, and renames. Merges diff against their first
  // parent so a merged branch counts as the commit that landed it.
  const touch = new Map();
  const commits = [];
  const renamePairs = [];
  const log = tryGit(
    'log',
    ref,
    '--first-parent',
    '--diff-merges=first-parent',
    '-M',
    '--name-status',
    '--format=@%H %ct',
  );
  let t = 0;
  const addTouch = (p) => {
    let list = touch.get(p);
    if (!list) {
      list = [];
      touch.set(p, list);
    }
    list.push(t);
  };
  for (const line of log.split('\n')) {
    if (line.startsWith('@')) {
      const [h, ct] = line.slice(1).split(' ');
      t = Number(ct);
      commits.push({ h, t });
      continue;
    }
    if (!line) continue;
    const cols = line.split('\t');
    if (cols[0].startsWith('R') && cols.length === 3) {
      addTouch(cols[1]);
      addTouch(cols[2]);
      renamePairs.push([cols[1], cols[2], t]);
    } else if (cols.length >= 2) {
      addTouch(cols[cols.length - 1]);
    }
  }
  // Oldest first, so a chain a -> b -> c composes.
  renamePairs.sort((a, b) => a[2] - b[2]);
  const renames = new Map(renamePairs.map(([from, to]) => [from, to]));
  const follow = (p) => {
    const seen = new Set();
    let cur = p;
    while (renames.has(cur) && !seen.has(cur)) {
      seen.add(cur);
      cur = renames.get(cur);
    }
    return cur;
  };

  // commits is newest first; the last one at or before ts.
  const commitBefore = (ts) => commits.find((c) => c.t <= ts) ?? null;

  // File versions, as sets of trimmed lines. prefetchBlobs reads a batch
  // through one git cat-file --batch process; blob() falls back to a single
  // read for anything the plan did not ask for.
  const blobs = new Map();
  const prefetchBlobs = (specs) => {
    const keys = [...new Set(specs)].filter((k) => !blobs.has(k) && !k.includes('\n'));
    if (keys.length === 0) return;
    const out = spawnSync('git', ['-C', cfg.repo, 'cat-file', '--batch'], {
      input: `${keys.join('\n')}\n`,
      maxBuffer: 2 ** 31 - 1,
    }).stdout;
    let off = 0;
    for (const k of keys) {
      if (!out || off >= out.length) {
        blobs.set(k, null);
        continue;
      }
      const nl = out.indexOf(10, off);
      const hdr = out.subarray(off, nl).toString();
      off = nl + 1;
      if (hdr.endsWith(' missing') || hdr.endsWith(' ambiguous')) {
        blobs.set(k, null);
        continue;
      }
      const parts = hdr.split(' ');
      const size = Number(parts[2]);
      blobs.set(
        k,
        parts[1] === 'blob'
          ? new Set(
              out
                .subarray(off, off + size)
                .toString()
                .split('\n')
                .map((l) => l.trim()),
            )
          : null,
      );
      off += size + 1;
    }
  };
  const blob = (spec) => {
    if (!blobs.has(spec)) prefetchBlobs([spec]);
    return blobs.get(spec) ?? null;
  };

  // linguist-generated, for every path at once (-z: NUL-separated path,
  // attribute, value triples).
  const genCache = new Map();
  const prefetchGenerated = (rels) => {
    const keys = [...new Set(rels)].filter((k) => !genCache.has(k));
    if (keys.length === 0) return;
    const out =
      spawnSync('git', ['-C', cfg.repo, 'check-attr', '-z', '--stdin', 'linguist-generated'], {
        input: `${keys.join('\0')}\0`,
        encoding: 'utf8',
        maxBuffer: 1 << 30,
      }).stdout ?? '';
    const f = out.split('\0');
    for (let i = 0; i + 2 < f.length; i += 3) genCache.set(f[i], f[i + 2] === 'set' || f[i + 2] === 'true');
    for (const k of keys) if (!genCache.has(k)) genCache.set(k, false);
  };
  const generated = (rel) => {
    if (!genCache.has(rel)) prefetchGenerated([rel]);
    return genCache.get(rel) === true;
  };

  return {
    roots,
    rootNames,
    refTree,
    touch,
    follow,
    commitBefore,
    blob,
    prefetchBlobs,
    generated,
    prefetchGenerated,
    known: (p) => refTree.has(p) || touch.has(p),
  };
}

try {
  main();
} catch (err) {
  process.stderr.write(`lineage-survival: ${err?.stack ?? err}\n`);
  events.length = 0;
  finish('error');
}
