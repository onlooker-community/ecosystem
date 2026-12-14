#!/usr/bin/env node
// Liveness checker for enabled Claude Code plugins.
//
// check-plugin-installs answers "is this plugin installed?". That is necessary
// and not sufficient: a plugin can be enabled, installed, and still contribute
// nothing, either because its hooks never run or because they run and their
// events go nowhere. Those two need opposite fixes and look identical in the
// event log, which is how ecosystem-449.34 came to be diagnosed as a broken
// emitter for two plugins that were simply never loaded.
//
// Two sources, because neither answers it alone:
//
//   hook-health.jsonl      did this plugin's hooks RUN? Carries no project
//                          field, so this is a machine-wide answer.
//   onlooker-events.jsonl  did it EMIT, and for which project? Carries both a
//                          `plugin` field and a payload project_key.
//
// NEITHER SIDE IS MATCHED BY NAMING CONVENTION, because the convention does not
// hold. A first version of this script assumed hooks are named `<plugin>-*` and
// event types are `<plugin>.<noun>.<verb>`, per CLAUDE.md. It produced three
// findings and all three were false:
//
//   ecosystem  hooks are tool-sequence-tracker, turn-tracker and friends, and
//              it emits canonical types (tool.*, memory.*) stamped
//              plugin:"onlooker" -- so the substrate looked entirely dead.
//   archivist  emits onlooker.artifact.ready, not archivist.*, so its events
//              were invisible and it looked like a broken emitter.
//   echo       emits, just not for this project -- a fact about where the work
//              happens (ecosystem-449.28), not a fault.
//
// So hooks come from each plugin's own hooks/hooks.json and events are
// attributed by the record's own `plugin` field. Declarations, not guesses.
//
//   hooks  events          verdict           meaning
//   ---------------------------------------------------------------------
//    no    -               not_running       never loaded; an enablement or
//                                            install question
//    yes   none anywhere   silent            hooks run, nothing comes out --
//                                            either the 449.34 class, or these
//                                            hooks have no emit site on the
//                                            path taken. Needs a human look.
//    yes   elsewhere only  no_local_events   works, but this repo is not where
//                                            it runs (449.28)
//    yes   here            live              working
//
// `silent` is a question, not a verdict, and the window is why. archivist-inject
// has no emit site at all, and echo only emits when it actually grades
// something, so both read silent over 30 days and live over 3650. Widen --since
// before concluding anything about a low-frequency hook (PreCompact, Stop gates).
//
// Fails soft by design: these logs are local user state absent in CI, so a
// missing log is a skip. --strict turns findings into a non-zero exit for a
// local wave-readiness check.
//
// Exit codes:
//   0  ok, skipped, or findings without --strict
//   1  findings, with --strict
//   2  setup/usage error

import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gunzipSync } from 'node:zlib';

// This checker reads the SHIPPED config of the plugins in this repo, which is
// not the same place as the project being checked — --project can point
// anywhere, and for the dogfooding soak it points at a different repo entirely.
const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');

function parseArgs(argv) {
  const args = { project: null, onlookerDir: null, since: 30, strict: false, json: false };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--strict') args.strict = true;
    else if (a === '--json') args.json = true;
    else if (a === '--project') args.project = argv[++i];
    else if (a === '--onlooker-dir') args.onlookerDir = argv[++i];
    else if (a === '--since') args.since = Number(argv[++i]);
    else if (a === '--help' || a === '-h') {
      process.stdout.write(
        'usage: check-plugin-liveness [--project <path>] [--onlooker-dir <path>] ' +
          '[--since <days>] [--strict] [--json]\n',
      );
      process.exit(0);
    } else {
      process.stderr.write(`check-plugin-liveness: unknown argument ${a}\n`);
      process.exit(2);
    }
  }
  if (!Number.isFinite(args.since) || args.since <= 0) {
    process.stderr.write('check-plugin-liveness: --since must be a positive number of days\n');
    process.exit(2);
  }
  return args;
}

// The project key, from the canonical shell lib itself rather than a JS copy of
// it. A copy is what this used to be: it took the root from --show-toplevel
// where the lib uses --git-common-dir, so for a remote-less repo in a linked
// worktree it named the worktree instead of the parent checkout and stopped
// matching the key every plugin files that project's events under (ONL-152).
// Shelling out costs one bash start per run of a lint script, and the key can
// no longer drift. onlooker_project_key is the uncached resolve, so a --project
// pointing anywhere never touches the session cache. Empty for a directory
// that is not a git repo, as the lib returns.
const PROJECT_KEY_LIB = join(REPO_ROOT, 'scripts', 'lib', 'onlooker-project-key.sh');
function projectKey(projectRoot) {
  try {
    return execFileSync(
      'bash',
      ['-c', 'source "$1" && onlooker_project_key "$2"', 'bash', PROJECT_KEY_LIB, projectRoot],
      {
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'ignore'],
      },
    ).trim();
  } catch {
    return '';
  }
}

function readJson(path) {
  try {
    return JSON.parse(readFileSync(path, 'utf8'));
  } catch {
    return null;
  }
}

// Scan a JSONL log once. Malformed lines are skipped rather than fatal: these
// logs are appended to by concurrent hooks and a torn final line is normal.
// Can this plugin do any work in this repo at all?
//
// Only inclusion globs answer that — see scripts/lib/repo-shaped-inputs.json for
// why exclusion globs do not, and why the distinction has to be declared rather
// than inferred. A plugin with no registered inclusion key is hostable
// everywhere, which is the right default: most plugins react to events rather
// than to a repo's shape.
//
// Fails OPEN. If the registry is unreadable, a glob is malformed, or the walk
// errors, the answer is "hostable" — a readiness check that wrongly reports
// "not hostable" would retire a plugin from the soak silently, which is a worse
// error than leaving it at zero where someone will ask why.
function isHostable(plugin, projectDir) {
  let entry;
  try {
    const reg = JSON.parse(readFileSync(join(REPO_ROOT, 'scripts', 'lib', 'repo-shaped-inputs.json'), 'utf8'));
    entry = reg.inclusion?.[plugin];
  } catch {
    return true;
  }
  if (!entry?.config_key) return true;

  let globs;
  try {
    const cfg = JSON.parse(readFileSync(join(REPO_ROOT, 'plugins', plugin, 'config.json'), 'utf8'));
    globs = entry.config_key.split('.').reduce((o, k) => (o == null ? o : o[k]), cfg);
  } catch {
    return true;
  }
  if (!Array.isArray(globs) || globs.length === 0) return true;

  // git ls-files rather than a filesystem walk: it respects .gitignore, so a
  // match inside node_modules or dist cannot make a plugin look hostable on
  // files nobody tracks.
  let tracked;
  try {
    tracked = execFileSync('git', ['-C', projectDir, 'ls-files'], {
      encoding: 'utf8',
      maxBuffer: 64 * 1024 * 1024,
    }).split('\n');
  } catch {
    return true;
  }

  return globs.some((g) => {
    const re = globToRegExp(g);
    return re !== null && tracked.some((f) => f && re.test(f));
  });
}

// Minimal glob matcher for the shapes these configs actually use: `*` within a
// path segment, `**` across segments, and a trailing `/` meaning "this
// directory". Returns null for anything it cannot represent, and the caller
// treats that as no-match-from-this-glob rather than guessing.
function globToRegExp(glob) {
  if (typeof glob !== 'string' || glob === '') return null;
  const dirOnly = glob.endsWith('/');
  const body = dirOnly ? glob.slice(0, -1) : glob;
  let out = '';
  for (let i = 0; i < body.length; i++) {
    const c = body[i];
    if (c === '*') {
      if (body[i + 1] === '*') {
        out += '.*';
        i++;
        if (body[i + 1] === '/') i++;
      } else {
        out += '[^/]*';
      }
    } else if ('\\^$.|?+()[]{}'.includes(c)) {
      out += `\\${c}`;
    } else {
      out += c;
    }
  }
  // A trailing-slash glob names a directory, so anything beneath it counts.
  try {
    return new RegExp(`^${out}${dirOnly ? '/.*' : ''}$`);
  } catch {
    return null;
  }
}

// The live log plus what the store prune rotated out of it (ONL-349): monthly
// gzip segments, then any rotation in progress, the same order as
// scripts/lib/log-segments.sh. A segment whose whole month ended before the
// cutoff is skipped unread.
function logFiles(path, cutoffMs) {
  const dir = dirname(path);
  const base = basename(path, '.jsonl');
  const cutoffMonth = new Date(cutoffMs).toISOString().slice(0, 7);
  let names = [];
  try {
    names = readdirSync(dir).sort();
  } catch {
    return [];
  }
  const segRe = new RegExp(`^${base}\\.(\\d{4}-\\d{2})\\.jsonl\\.gz$`);
  const segments = names.filter((n) => segRe.test(n) && segRe.exec(n)[1] >= cutoffMonth).map((n) => join(dir, n));
  const rotating = names
    .filter((n) => n.startsWith(`${base}.rotating-`) && n.endsWith('.jsonl'))
    .map((n) => join(dir, n));
  return [...segments, ...rotating, ...(existsSync(path) ? [path] : [])];
}

function scanJsonl(path, cutoffMs, onRecord) {
  const files = logFiles(path, cutoffMs);
  if (files.length === 0) return false;
  let read = false;
  for (const file of files) {
    let text;
    try {
      text = file.endsWith('.gz') ? gunzipSync(readFileSync(file)).toString('utf8') : readFileSync(file, 'utf8');
    } catch {
      continue;
    }
    read = true;
    scanText(text, cutoffMs, onRecord);
  }
  return read;
}

function scanText(text, cutoffMs, onRecord) {
  for (const line of text.split('\n')) {
    if (!line) continue;
    let rec;
    try {
      rec = JSON.parse(line);
    } catch {
      continue;
    }
    const ts = Date.parse(rec.timestamp || '');
    if (Number.isFinite(ts) && ts < cutoffMs) continue;
    onRecord(rec);
  }
}

const args = parseArgs(process.argv);
const project = resolve(args.project || process.cwd());
const onlookerDir = args.onlookerDir || process.env.ONLOOKER_DIR || join(homedir(), '.onlooker');

const settings = readJson(join(project, '.claude', 'settings.json'));
const enabled = Object.entries(settings?.enabledPlugins || {})
  .filter(([, on]) => on)
  .map(([key]) => key.split('@')[0]);

if (enabled.length === 0) {
  process.stdout.write('check-plugin-liveness: skipped (no enabled plugins)\n');
  process.exit(0);
}

// Hook script basenames each plugin declares. The substrate's hooks.json lives
// at the repo root rather than under plugins/.
function declaredHooks(plugin) {
  const path =
    plugin === 'ecosystem'
      ? join(project, 'hooks', 'hooks.json')
      : join(project, 'plugins', plugin, 'hooks', 'hooks.json');
  if (!existsSync(path)) return [];
  try {
    return [...readFileSync(path, 'utf8').matchAll(/([a-z0-9-]+)\.sh/g)].map((m) => m[1]);
  } catch {
    return [];
  }
}

// The substrate is enabled as "ecosystem" but stamps its events plugin:"onlooker".
const EMITTER_ALIAS = new Map([['ecosystem', 'onlooker']]);

const hookOwner = new Map();
const declaredCounts = new Map();
for (const plugin of enabled) {
  const declared = declaredHooks(plugin);
  declaredCounts.set(plugin, declared.length);
  for (const hook of declared) hookOwner.set(hook, plugin);
}
const byEmitter = new Map(enabled.map((p) => [EMITTER_ALIAS.get(p) || p, p]));

const cutoff = Date.now() - args.since * 86400000;
const key = projectKey(project);
const hookCounts = new Map();
const eventsHere = new Map();
const eventsAnywhere = new Map();

const sawHealth = scanJsonl(join(onlookerDir, 'logs', 'hook-health.jsonl'), cutoff, (r) => {
  // One fire writes two rows since ecosystem-449.66: a start breadcrumb and a
  // terminal record. Counting both would report every plugin as having run
  // twice as often as it did, and this count is what the "hooks ran Nx,
  // emitted nothing" diagnosis below is built on.
  if (r.status === 'started') return;
  const plugin = hookOwner.get(typeof r.hook === 'string' ? r.hook : '');
  if (plugin) hookCounts.set(plugin, (hookCounts.get(plugin) || 0) + 1);
});

const sawEvents = scanJsonl(join(onlookerDir, 'logs', 'onlooker-events.jsonl'), cutoff, (r) => {
  const plugin = byEmitter.get(typeof r.plugin === 'string' ? r.plugin : '');
  if (!plugin) return;
  eventsAnywhere.set(plugin, (eventsAnywhere.get(plugin) || 0) + 1);
  // Events with no project_key count as local: attributing them to some other
  // repo would be a guess, and over-counting here is the safer error.
  const pk = r.payload?.project_key;
  if (key && pk && pk !== key) return;
  eventsHere.set(plugin, (eventsHere.get(plugin) || 0) + 1);
});

if (!sawHealth && !sawEvents) {
  process.stdout.write(`check-plugin-liveness: skipped (no logs under ${onlookerDir})\n`);
  process.exit(0);
}

const rows = enabled.map((plugin) => {
  const hooks = hookCounts.get(plugin) || 0;
  const here = eventsHere.get(plugin) || 0;
  const anywhere = eventsAnywhere.get(plugin) || 0;
  let verdict;
  // Declaring no hooks at all comes before everything else, because a plugin
  // with no runtime cannot run in ANY repo — which makes the repo-shaped
  // question below moot rather than merely unanswered. Kept distinct from
  // not_running, which means hooks are declared and none of them fired: that
  // is an install or enablement fault with something to fix, and its advice
  // ("check enablement and install") would send a reader after a fault that
  // does not exist here. Echo after ONL-103 is the first of these — its stop
  // gate was retired as measured-ineffective and only the judge-measurement
  // harness remains, so zero is the correct and permanent answer.
  if (declaredCounts.get(plugin) === 0) verdict = 'no_runtime';
  // Applicability comes next, because it changes what silence MEANS
  // (ecosystem-449.28). Every verdict below reads absence as a fault: a plugin
  // at zero is not running, or running and mute. For a plugin whose inputs do
  // not exist in this repo, absence is the correct outcome and forever will be
  // — cartographer walking for entity directories in a repo that has none is
  // enabled, green, and measuring nothing, which is the Wave 0 failure where
  // inspector shipped checks:{}. Reported separately so it does not sit at
  // zero looking like a stalled wave, and excluded from findings because there
  // is nothing to fix.
  else if (!isHostable(plugin, project)) verdict = 'not_hostable';
  else if (hooks === 0) verdict = 'not_running';
  else if (anywhere === 0) verdict = 'silent';
  else if (here === 0) verdict = 'no_local_events';
  else verdict = 'live';
  return { plugin, hooks, here, anywhere, verdict };
});

// not_hostable and no_runtime are answers, not findings. The first has no
// inputs in this repo, the second has no hooks anywhere; either way there is
// nothing to fix and nothing to wait for, and counting them would make a
// correctly-configured soak look permanently broken, which is what
// ecosystem-449.28 asked for in the first place.
const ANSWERS = new Set(['live', 'not_hostable', 'no_runtime']);
const findings = rows.filter((r) => !ANSWERS.has(r.verdict));

if (args.json) {
  process.stdout.write(`${JSON.stringify({ project, project_key: key, since_days: args.since, rows }, null, 2)}\n`);
} else {
  for (const r of rows) {
    process.stdout.write(
      `  ${r.plugin.padEnd(14)} hooks=${String(r.hooks).padEnd(6)} ` +
        `here=${String(r.here).padEnd(6)} anywhere=${String(r.anywhere).padEnd(7)} ${r.verdict}\n`,
    );
  }
  process.stdout.write(
    `check-plugin-liveness: ${findings.length === 0 ? 'ok' : `${findings.length} finding(s)`} ` +
      `(${enabled.length} enabled, last ${args.since}d, key ${key || 'unknown'})\n`,
  );
  for (const r of findings) {
    if (r.verdict === 'silent') {
      process.stdout.write(
        `  ${r.plugin}: hooks ran ${r.hooks}x, emitted nothing in ${args.since}d — broken emitter, or no emit site on the path taken; try a wider --since\n`,
      );
    } else if (r.verdict === 'not_running') {
      process.stdout.write(`  ${r.plugin}: no declared hook ran — check enablement and install, not the emitter\n`);
    } else {
      process.stdout.write(
        `  ${r.plugin}: emitted ${r.anywhere} event(s), none for this project — ` + `this repo is not where it runs\n`,
      );
    }
  }
}

process.exit(args.strict && findings.length > 0 ? 1 : 0);
