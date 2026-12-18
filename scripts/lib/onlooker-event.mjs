#!/usr/bin/env node
/**
 * Canonical Onlooker event helpers for bash hooks.
 * Uses @onlooker-community/schema for envelope shape and validation.
 */
import { randomUUID } from 'node:crypto';
import {
  appendFileSync,
  existsSync,
  linkSync,
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from 'node:fs';
import { join } from 'node:path';
import { redactPayload } from './onlooker-redact.mjs';

// Canonical event-type constants, inlined rather than imported from
// @onlooker-community/schema so this emitter has ZERO runtime dependencies.
// Claude Code installs plugins by cloning the marketplace repo and never runs
// `npm install`, so an installed plugin has no node_modules — a runtime import
// of the schema package fails with ERR_MODULE_NOT_FOUND and silently kills all
// telemetry. The full contract still lives in @onlooker-community/schema; it is
// now a devDependency used to validate emitter output in CI (see tryValidate).
const SKILL_INVOKED = 'skill.invoked';
const TASK_START = 'task.start';
const TASK_COMPLETE = 'task.complete';
const TOOL_AGENT_COMPLETE = 'tool.agent.complete';
const TOOL_AGENT_SPAWN = 'tool.agent.spawn';
const TOOL_FILE_EDIT = 'tool.file.edit';
const TOOL_FILE_READ = 'tool.file.read';
const TOOL_FILE_WRITE = 'tool.file.write';
const TOOL_SHELL_EXEC = 'tool.shell.exec';
const TOOL_WEB_FETCH = 'tool.web.fetch';

const MACHINE_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function readMachineId(path) {
  try {
    const id = readFileSync(path, 'utf8').trim();
    return MACHINE_ID_PATTERN.test(id) ? id : null;
  } catch {
    return null;
  }
}

/**
 * The machine's id, created on first use.
 *
 * Concurrent first callers are the normal case, not an edge: compass starts
 * five evaluators at once. Writing machine_id in place let a reader catch it
 * truncated and emit machine_id "", which the schema rejects, and let every
 * creator write its own id. So the id is written to a private temp file and
 * hard-linked into place: link fails with EEXIST when another caller got there
 * first, and that caller's file is already complete. A file that does not
 * hold a uuid is replaced whole by rename rather than trusted.
 */
export function ensureMachineId(onlookerDir) {
  const path = join(onlookerDir, 'machine_id');
  const existing = readMachineId(path);
  if (existing) return existing;

  mkdirSync(onlookerDir, { recursive: true });
  const id = randomUUID();
  const tmp = `${path}.${process.pid}.${id}.tmp`;
  writeFileSync(tmp, `${id}\n`, 'utf8');
  try {
    linkSync(tmp, path);
    return id;
  } catch (err) {
    if (err?.code === 'EEXIST') {
      const winner = readMachineId(path);
      if (winner) return winner;
    }
    // Garbage left by an older emitter, or a filesystem without hard links.
    renameSync(tmp, path);
    return readMachineId(path) ?? id;
  } finally {
    rmSync(tmp, { force: true });
  }
}

/** File-backed monotonic sequence (per ONLOOKER_DIR). */
export function nextSequence(onlookerDir) {
  const path = join(onlookerDir, 'event-sequence');
  let current = 0;
  if (existsSync(path)) {
    const parsed = Number.parseInt(readFileSync(path, 'utf8').trim(), 10);
    if (!Number.isNaN(parsed)) current = parsed;
  }
  writeFileSync(path, String(current + 1), 'utf8');
  return current;
}

// The schema's plugin_version (event.v1.json): 1 to 64 letters, digits, '.',
// '+' or '-'. Inlined for the same zero-dependency reason as the constants
// above.
const PLUGIN_VERSION = /^(?=.{1,64}$)[0-9A-Za-z.+-]+$/;

// Manifests read so far, by plugin root. A hook process emits for one plugin,
// so in practice this is one read per process; keyed by root rather than held
// as one value so tests can point at several roots in one run. A failed read
// is cached as null, so a broken manifest costs one read, not one per event.
const manifests = new Map();

function manifestAt(root) {
  if (!manifests.has(root)) {
    let manifest = null;
    try {
      const parsed = JSON.parse(readFileSync(join(root, '.claude-plugin', 'plugin.json'), 'utf8'));
      if (
        typeof parsed?.name === 'string' &&
        typeof parsed.version === 'string' &&
        PLUGIN_VERSION.test(parsed.version)
      ) {
        manifest = { name: parsed.name, version: parsed.version };
      }
    } catch {
      // Missing or unreadable: no version, and the event goes out anyway.
    }
    manifests.set(root, manifest);
  }
  return manifests.get(root);
}

/**
 * The version of `plugin` that is running, or undefined (ONL-331).
 *
 * Read from CLAUDE_PLUGIN_ROOT, not from this file's own location: plugins
 * run the newest cached ecosystem's copy of this emitter (see
 * curator-emit.sh), so where this file sits says nothing about who called it.
 * Claude Code sets CLAUDE_PLUGIN_ROOT to the hook's own plugin, and a child
 * process inherits it.
 *
 * Only when the manifest's name is the event's plugin. Ecosystem's own hooks
 * emit as "onlooker" from a root named "ecosystem"; stamping ecosystem's
 * version on those would attribute it to a plugin that never had one.
 */
function pluginVersionFor(plugin) {
  const root = process.env.CLAUDE_PLUGIN_ROOT;
  if (!root) return undefined;
  const manifest = manifestAt(root);
  return manifest?.name === plugin ? manifest.version : undefined;
}

export function buildCanonicalEvent({
  onlookerDir,
  runtime = 'claude-code',
  adapter_id,
  plugin,
  session_id,
  event_type,
  payload,
  cost_usd,
  token_count,
  project,
  project_basis,
}) {
  // Redacted first, before the machine id or a sequence number is taken: a
  // missing pattern table throws here, and the event is dropped rather than
  // written unredacted (ONL-348, ADR-007).
  const redaction = redactPayload(payload);

  // Envelope assembly inlined from @onlooker-community/schema's createEvent so
  // emission needs no external package. The schema is the source of truth for
  // this shape; CI validates against it (see test/node/schema-*.test.mjs).
  const event = {
    id: randomUUID(),
    schema_version: '1.0',
    runtime,
    plugin,
    machine_id: ensureMachineId(onlookerDir),
    timestamp: new Date().toISOString(),
    session_id,
    sequence: nextSequence(onlookerDir),
    event_type,
    payload: redaction.payload,
    redacted: redaction.count > 0,
  };
  if (adapter_id !== undefined) event.adapter_id = adapter_id;
  if (cost_usd !== undefined) event.cost_usd = cost_usd;
  if (token_count !== undefined) event.token_count = token_count;
  const plugin_version = pluginVersionFor(plugin);
  if (plugin_version !== undefined) event.plugin_version = plugin_version;
  // Both or neither, and the conjunction is what enforces it. An empty string
  // is what onlooker_project_resolve exports when it cannot derive a key, and
  // the envelope pattern is ^[0-9a-f]{12}$ — so emitting "" would fail
  // validation. Absent is the documented value for "not attributable", which
  // covers a non-git directory and a hook that never called the resolver alike.
  //
  // A key WITHOUT its basis would validate (project_basis is optional), which
  // is exactly why it has to be refused here: the hosted view could not tell a
  // portable remote-derived key from a machine-local root-derived one, so it
  // would split one repo into two rows with nothing on the wire revealing it.
  // That is the failure the design rejected rather than a cosmetic concern.
  if (project && project_basis) {
    event.project = project;
    event.project_basis = project_basis;
  }
  return event;
}

/**
 * Best-effort schema validation, opt IN via ONLOOKER_VALIDATE=1.
 *
 * We DO want emitter output gated against the contract in dev, CI, and tests —
 * that is what the negative tests across the plugins rely on — and we do NOT
 * want to pay for it in a real session. Everywhere else we fail OPEN: build and
 * emit anyway, so schema drift can never silently kill telemetry the way a hard
 * runtime dependency did. Drift is caught in CI, which validates emitter output
 * against the published schemas at https://schema.onlooker.dev.
 *
 * The gate used to be "does @onlooker-community/schema resolve?", on the
 * premise that it is a devDependency and so absent from an installed
 * marketplace plugin. That premise is false: the published plugin ships its
 * node_modules, and every cached ecosystem version from 0.33.1 through 0.47.0
 * carries the package. So production resolved it and loaded ajv on every
 * single event — ~73ms per emission, about half the measured PostToolUse
 * budget, on a path that runs once per tool call. Resolvability was never a
 * proxy for "this is a dev run"; an explicit variable is. See ecosystem-aya
 * and ADR-005.
 *
 * `force` bypasses the env gate. The `validate` subcommand sets it, because
 * invoking that command IS the request to validate — gating it would have it
 * report the package as missing while the package sits right there.
 *
 * Returns { available: false } when validation was not requested or no
 * validator is installed, otherwise the { valid, errors? } result.
 */
async function tryValidate(event, { force = false } = {}) {
  if (!force && process.env.ONLOOKER_VALIDATE !== '1') return { available: false };
  let schema;
  try {
    schema = await import('@onlooker-community/schema');
  } catch {
    return { available: false };
  }
  return { available: true, ...schema.validate(event) };
}

/**
 * Test-only emission report.
 *
 * When ONLOOKER_TEST_REPORT_DIR is set, append one line per emission recording
 * the event type, whether validation actually ran, and whether it passed.
 *
 * This exists because both signals the emitter produces on rejection — a
 * non-zero exit and stderr — are destroyed by the hook's fail-soft exit 0,
 * which leaves a dropped event indistinguishable from one that never fired.
 * The report lives outside the per-test BATS_TEST_TMPDIR so the suite can gate
 * on it after the fact.
 *
 * Production never sets the variable, so nothing is written there and the
 * fail-open contract in ADR-005 is untouched. `validated` is recorded
 * separately from `valid` so a run where the schema package never resolved is
 * distinguishable from a run where everything passed — without it, a missing
 * node_modules would make the gate pass while checking nothing.
 */
function recordEmission(event, check) {
  const dir = process.env.ONLOOKER_TEST_REPORT_DIR;
  if (!dir) return;
  const record = {
    event_type: event?.event_type ?? null,
    validated: check.available === true,
    valid: check.available === true ? check.valid === true : null,
  };
  // Stamps which suite run produced this record, so check-bus-coverage can
  // reject a report two concurrent runs interleaved (ecosystem-0bh).
  const runId = process.env.ONLOOKER_TEST_RUN_ID;
  if (runId) record.run_id = runId;
  if (check.available && !check.valid) record.errors = check.errors;
  try {
    mkdirSync(dir, { recursive: true });
    appendFileSync(join(dir, 'emissions.jsonl'), `${JSON.stringify(record)}\n`);
  } catch {
    // A broken report must never break an emission.
  }
}

function summarizeText(value, maxLen = 1000) {
  if (value == null) return undefined;
  const text = String(value).replace(/\s+/g, ' ').trim();
  if (!text) return undefined;
  if (text.length <= maxLen) return text;
  // Drop a word the cut lands inside. Redaction runs after this, and the head
  // of a cut token is too short for its pattern, so it would be written as-is
  // (ONL-348). With no space to back up to, the head is the whole cut, long
  // enough for any pattern to match.
  const cut = text.slice(0, maxLen);
  const lastSpace = text[maxLen] === ' ' ? maxLen : cut.lastIndexOf(' ');
  return `${lastSpace > 0 ? cut.slice(0, lastSpace) : cut}…`;
}

function extractPath(toolInput, toolResponse) {
  return toolInput?.file_path ?? toolInput?.path ?? toolResponse?.filePath ?? toolResponse?.path ?? undefined;
}

/** Bytes on disk above which a full read is flagged as large_file_full_read. */
export const LARGE_FILE_BYTES_ON_DISK = 100_000;

const MAX_FILE_LINES_STAT_BYTES = 512 * 1024;

function parseNonNegativeInt(value) {
  if (value == null || value === '') return undefined;
  const n = Number.parseInt(String(value), 10);
  return Number.isFinite(n) && n >= 0 ? n : undefined;
}

function parsePositiveInt(value, min = 1) {
  if (value == null || value === '') return undefined;
  const n = Number.parseInt(String(value), 10);
  return Number.isFinite(n) && n >= min ? n : undefined;
}

/**
 * Derive read_mode and line range from Read tool_input (supports common field aliases).
 */
export function extractReadRange(toolInput) {
  const input = toolInput ?? {};
  const offset = parseNonNegativeInt(
    input.offset ?? input.start_line ?? input.start_line_one_indexed ?? input.line_offset,
  );
  const limit = parsePositiveInt(input.limit ?? input.line_limit ?? input.num_lines ?? input.line_count);
  const read_mode = offset != null || limit != null ? 'partial' : 'full';
  return stripUndefined({ read_mode, offset, limit });
}

/**
 * Stat file on disk for chunking analytics (line count omitted for very large files).
 */
export function measureFileOnDisk(filePath) {
  try {
    if (!filePath || !existsSync(filePath)) return {};
    const st = statSync(filePath);
    if (!st.isFile()) return {};
    const file_bytes_on_disk = st.size;
    let file_lines_on_disk;
    if (st.size <= MAX_FILE_LINES_STAT_BYTES) {
      const text = readFileSync(filePath, 'utf8');
      file_lines_on_disk = text.split('\n').length;
    }
    return stripUndefined({ file_bytes_on_disk, file_lines_on_disk });
  } catch {
    return {};
  }
}

/**
 * Build tool.file.read payload from Read tool hook fields.
 */
export function buildToolFileReadPayload(toolInput, toolResponse, options = {}) {
  const path = extractPath(toolInput, toolResponse);
  if (!path) return null;

  const payload = { path, ...extractReadRange(toolInput) };
  const content = toolResponse?.content;
  if (typeof content === 'string') {
    payload.lines_read = content.split('\n').length;
    payload.file_size_bytes = content.length;
  }

  if (options.measureOnDisk !== false) {
    Object.assign(payload, measureFileOnDisk(path));
  }

  if (
    payload.read_mode === 'full' &&
    payload.file_bytes_on_disk != null &&
    payload.file_bytes_on_disk >= LARGE_FILE_BYTES_ON_DISK
  ) {
    payload.large_file_full_read = true;
  }

  return stripUndefined(payload);
}

function stripUndefined(obj) {
  return Object.fromEntries(Object.entries(obj).filter(([, v]) => v !== undefined && v !== null && v !== ''));
}

function parseTurnNumber() {
  const raw = process.env.ONLOOKER_TURN_NUMBER;
  if (raw == null || raw === '') return undefined;
  const n = Number.parseInt(String(raw), 10);
  return Number.isFinite(n) && n >= 1 ? n : undefined;
}

/**
 * Map UserPromptExpansion or PreToolUse (Skill) hook input to skill.invoked.
 * Returns null when the hook input is not a skill invocation.
 */
export function mapSkillHookInput(hookInput, options) {
  const {
    onlookerDir,
    plugin,
    runtime = 'claude-code',
    adapter_id = 'ecosystem.hooks',
    project,
    project_basis,
  } = options;
  const hookEvent = hookInput?.hook_event_name;
  const sessionId = hookInput?.session_id ?? 'unknown';

  let payload;

  if (hookEvent === 'UserPromptExpansion') {
    const skillName = hookInput?.command_name;
    if (!skillName) return null;
    payload = stripUndefined({
      skill_name: skillName,
      invocation_source: 'slash_command',
      command_args: hookInput?.command_args,
      command_source: hookInput?.command_source,
      expansion_type: hookInput?.expansion_type,
      turn_number: parseTurnNumber(),
    });
  } else if (hookEvent === 'PreToolUse' && hookInput?.tool_name === 'Skill') {
    const toolInput = hookInput?.tool_input ?? {};
    const skillName =
      toolInput.skill ?? toolInput.skill_name ?? toolInput.name ?? toolInput.command ?? toolInput.skill_id;
    if (!skillName) return null;
    const args = toolInput.args ?? toolInput.command_args;
    payload = stripUndefined({
      skill_name: String(skillName),
      invocation_source: 'tool',
      command_args: typeof args === 'string' ? args : args != null ? JSON.stringify(args) : undefined,
      turn_number: parseTurnNumber(),
    });
  } else {
    return null;
  }

  const event = buildCanonicalEvent({
    onlookerDir,
    runtime,
    adapter_id,
    plugin,
    project,
    project_basis,
    session_id: sessionId,
    event_type: SKILL_INVOKED,
    payload,
  });

  return { valid: true, event };
}

/**
 * Map TaskCreated / TaskCompleted hook input to task.start or task.complete.
 * Returns null when the hook input is not a task lifecycle event.
 */
export function mapTaskHookInput(hookInput, options) {
  const {
    onlookerDir,
    plugin,
    runtime = 'claude-code',
    adapter_id = 'ecosystem.hooks',
    project,
    project_basis,
  } = options;
  const hookEvent = hookInput?.hook_event_name;
  const sessionId = hookInput?.session_id ?? 'unknown';
  const taskSubject = hookInput?.task_subject;
  if (!taskSubject) return null;

  let eventType;
  let payload;

  if (hookEvent === 'TaskCreated') {
    eventType = TASK_START;
    payload = stripUndefined({
      task_summary: taskSubject,
    });
  } else if (hookEvent === 'TaskCompleted') {
    eventType = TASK_COMPLETE;
    const durationRaw = process.env.ONLOOKER_TASK_DURATION_MS;
    const durationMs = durationRaw != null && durationRaw !== '' ? Number.parseInt(String(durationRaw), 10) : undefined;
    const description = hookInput?.task_description;
    payload = stripUndefined({
      success: true,
      duration_ms: Number.isFinite(durationMs) && durationMs >= 0 ? durationMs : undefined,
      output_summary: description ? summarizeText(description, 500) : summarizeText(taskSubject, 500),
    });
  } else {
    return null;
  }

  const event = buildCanonicalEvent({
    onlookerDir,
    runtime,
    adapter_id,
    plugin,
    project,
    project_basis,
    session_id: sessionId,
    event_type: eventType,
    payload,
  });

  return { valid: true, event };
}

/**
 * Map WorktreeCreate / WorktreeRemove hook input to tool.shell.exec (interim until
 * worktree.* event types exist in @onlooker-community/schema).
 */
export function mapWorktreeHookInput(hookInput, options) {
  const {
    onlookerDir,
    plugin,
    runtime = 'claude-code',
    adapter_id = 'ecosystem.hooks',
    project,
    project_basis,
  } = options;
  const hookEvent = hookInput?.hook_event_name;
  const sessionId = hookInput?.session_id ?? 'unknown';
  const cwd = hookInput?.cwd;

  let command;
  let worktreePath = hookInput?.worktree_path;

  if (hookEvent === 'WorktreeCreate') {
    const name = hookInput?.name;
    if (!name) return null;
    const branch = hookInput?.branch_name ?? `worktree-${name}`;
    worktreePath = hookInput?.worktree_path;
    command = `worktree:create name=${name} branch=${branch}${worktreePath ? ` path=${worktreePath}` : ''}`;
  } else if (hookEvent === 'WorktreeRemove') {
    if (!worktreePath) return null;
    command = `worktree:remove path=${worktreePath}`;
  } else {
    return null;
  }

  const durationRaw = process.env.ONLOOKER_WORKTREE_DURATION_MS;
  const durationMs = durationRaw != null && durationRaw !== '' ? Number.parseInt(String(durationRaw), 10) : undefined;

  const payload = stripUndefined({
    command,
    exit_code: 0,
    duration_ms: Number.isFinite(durationMs) && durationMs >= 0 ? durationMs : undefined,
    working_directory: cwd,
  });

  const event = buildCanonicalEvent({
    onlookerDir,
    runtime,
    adapter_id,
    plugin,
    project,
    project_basis,
    session_id: sessionId,
    event_type: TOOL_SHELL_EXEC,
    payload,
  });

  return { valid: true, event };
}

const SHELL_KINDS = new Set(['test', 'lint', 'typecheck', 'build', 'install', 'other']);

/**
 * The kinds onlooker_event_from_hook classified a Bash line as, handed over
 * comma-separated in ONLOOKER_SHELL_KINDS (ONL-378). The classifier already
 * keeps to the set; this is the last gate before the bus, so it checks again:
 * members outside the set and repeats are dropped, and `other` is kept only
 * when nothing else is left. Returns undefined when nothing valid remains, so
 * the payload goes out without the field rather than with an empty one.
 */
export function shellKindsFromEnv(value) {
  if (!value) return undefined;
  const kinds = [...new Set(String(value).split(','))].filter((k) => SHELL_KINDS.has(k));
  const work = kinds.filter((k) => k !== 'other');
  if (work.length) return work;
  return kinds.length ? ['other'] : undefined;
}

/**
 * Map Claude Code hook input to a canonical event.
 * Returns null when the hook input is not mapped to a schema event type.
 */
export function mapHookInputToCanonical(hookInput, options) {
  const skillMapped = mapSkillHookInput(hookInput, options);
  if (skillMapped) return skillMapped;

  const taskMapped = mapTaskHookInput(hookInput, options);
  if (taskMapped) return taskMapped;

  const worktreeMapped = mapWorktreeHookInput(hookInput, options);
  if (worktreeMapped) return worktreeMapped;

  const {
    onlookerDir,
    plugin,
    runtime = 'claude-code',
    adapter_id = 'ecosystem.hooks',
    project,
    project_basis,
  } = options;

  const toolName = hookInput?.tool_name;
  const hookEvent = hookInput?.hook_event_name ?? 'PostToolUse';
  const isFailure = hookEvent === 'PostToolUseFailure';
  const toolInput = hookInput?.tool_input ?? {};
  const toolResponse = hookInput?.tool_response ?? {};
  const sessionId = hookInput?.session_id ?? 'unknown';
  const durationMs = hookInput?.duration_ms;

  let eventType;
  let payload;

  switch (toolName) {
    case 'Read': {
      payload = buildToolFileReadPayload(toolInput, toolResponse);
      if (!payload) return null;
      eventType = TOOL_FILE_READ;
      break;
    }
    case 'Write': {
      const path = extractPath(toolInput, toolResponse);
      if (!path) return null;
      eventType = TOOL_FILE_WRITE;
      payload = {
        path,
        operation: toolResponse?.success === false ? 'overwrite' : 'create',
      };
      break;
    }
    case 'Edit': {
      const path = extractPath(toolInput, toolResponse);
      if (!path) return null;
      eventType = TOOL_FILE_EDIT;
      payload = { path };
      break;
    }
    case 'Bash': {
      const command = toolInput?.command;
      if (!command) return null;
      eventType = TOOL_SHELL_EXEC;
      payload = {
        command,
        exit_code: isFailure ? 1 : Number.isFinite(toolResponse?.exit_code) ? toolResponse.exit_code : 0,
        duration_ms: durationMs,
        working_directory: toolInput?.cwd ?? hookInput?.cwd,
        blocked: isFailure ? true : undefined,
      };
      if (payload.blocked === undefined) delete payload.blocked;
      {
        const kinds = shellKindsFromEnv(process.env.ONLOOKER_SHELL_KINDS);
        if (kinds) payload.kinds = kinds;
      }
      break;
    }
    case 'WebFetch': {
      const url = toolInput?.url;
      if (!url) return null;
      eventType = TOOL_WEB_FETCH;
      payload = {
        url,
        status_code: toolResponse?.status_code,
        blocked: isFailure ? true : undefined,
      };
      if (payload.blocked === undefined) delete payload.blocked;
      break;
    }
    case 'Agent': {
      const subagentId = toolInput?.agent_id ?? hookInput?.tool_use_id ?? 'unknown';
      if (hookEvent === 'PreToolUse') {
        eventType = TOOL_AGENT_SPAWN;
        payload = {
          subagent_id: subagentId,
          agent_name: toolInput?.subagent_type,
          task_summary: toolInput?.description,
        };
      } else {
        eventType = TOOL_AGENT_COMPLETE;
        payload = {
          subagent_id: subagentId,
          success: !isFailure && toolResponse?.success !== false,
          agent_name: toolInput?.subagent_type,
          duration_ms: durationMs,
          output_summary: isFailure
            ? summarizeText(hookInput?.error)
            : summarizeText(toolInput?.description ?? toolResponse?.status),
        };
        if (!payload.output_summary) delete payload.output_summary;
      }
      break;
    }
    default:
      return null;
  }

  const event = buildCanonicalEvent({
    onlookerDir,
    runtime,
    adapter_id,
    plugin,
    project,
    project_basis,
    session_id: sessionId,
    event_type: eventType,
    payload,
  });

  return { valid: true, event };
}

function readStdin() {
  return new Promise((resolve) => {
    const chunks = [];
    process.stdin.setEncoding('utf8');
    process.stdin.on('data', (c) => chunks.push(c));
    process.stdin.on('end', () => resolve(chunks.join('')));
  });
}

async function main() {
  const [command, ...args] = process.argv.slice(2);
  const onlookerDir = process.env.ONLOOKER_DIR ?? join(process.env.HOME ?? '/tmp', '.onlooker');
  const plugin = process.env.ONLOOKER_PLUGIN_NAME ?? 'onlooker';
  // Set by onlooker_project_resolve, which a hook calls DIRECTLY — not through
  // command substitution, which runs in a subshell and discards the exports.
  // This process is a child of that shell, so an exported value does reach it.
  const project = process.env.ONLOOKER_PROJECT_KEY || undefined;
  const project_basis = process.env.ONLOOKER_PROJECT_BASIS || undefined;

  if (command === 'validate') {
    const raw = await readStdin();
    const parsed = JSON.parse(raw || '{}');
    const check = await tryValidate(parsed, { force: true });
    if (!check.available) {
      console.error('@onlooker-community/schema is not installed; cannot validate');
      process.exit(1);
    }
    if (!check.valid) {
      console.error(JSON.stringify(check.errors, null, 2));
      process.exit(1);
    }
    console.log(JSON.stringify(parsed));
    return;
  }

  if (command === 'emit-from-hook') {
    const raw = await readStdin();
    const hookInput = JSON.parse(raw || '{}');
    const mapped = mapHookInputToCanonical(hookInput, {
      onlookerDir,
      plugin,
      project,
      project_basis,
    });
    if (!mapped) {
      process.exit(0);
    }
    // Best-effort: reject when a validator is present (dev/CI), fail open in
    // installed plugins so the event is still emitted.
    const check = await tryValidate(mapped.event);
    recordEmission(mapped.event, check);
    if (check.available && !check.valid) {
      console.error(JSON.stringify(check.errors, null, 2));
      process.exit(1);
    }
    console.log(JSON.stringify(mapped.event));
    return;
  }

  const eventFromParams = (params) =>
    buildCanonicalEvent({
      onlookerDir,
      plugin: params.plugin ?? plugin,
      runtime: params.runtime ?? 'claude-code',
      adapter_id: params.adapter_id,
      project: params.project ?? project,
      project_basis: params.project_basis ?? project_basis,
      session_id: params.session_id,
      event_type: params.event_type,
      payload: params.payload,
    });

  // One params object per stdin line, one event per stdout line, for a hook
  // that would otherwise start a process per event (ONL-113). A bad line drops
  // alone, as it would have with one `emit` per event, and the exit is non-zero
  // so a caller can tell; the events on stdout are good either way.
  if (command === 'emit-batch') {
    let failed = false;
    for (const line of (await readStdin()).split('\n')) {
      if (!line.trim()) continue;
      try {
        const event = eventFromParams(JSON.parse(line));
        const check = await tryValidate(event);
        recordEmission(event, check);
        if (check.available && !check.valid) {
          console.error(JSON.stringify(check.errors, null, 2));
          failed = true;
          continue;
        }
        console.log(JSON.stringify(event));
      } catch (err) {
        console.error(err);
        failed = true;
      }
    }
    process.exitCode = failed ? 1 : 0;
    return;
  }

  if (command === 'emit') {
    let params;
    const fileArg = args.find((a) => a.startsWith('--params='));
    if (fileArg) {
      params = JSON.parse(readFileSync(fileArg.slice(9), 'utf8'));
    } else {
      params = JSON.parse(await readStdin());
    }
    const event = eventFromParams(params);
    // Best-effort: reject when a validator is present (dev/CI), fail open in
    // installed plugins so the event is still emitted.
    const check = await tryValidate(event);
    recordEmission(event, check);
    if (check.available && !check.valid) {
      console.error(JSON.stringify(check.errors, null, 2));
      process.exit(1);
    }
    console.log(JSON.stringify(event));
    return;
  }

  console.error(`Usage: onlooker-event.mjs <validate|emit-from-hook|emit|emit-batch>`);
  process.exit(2);
}

const isMain = process.argv[1]?.endsWith('onlooker-event.mjs') ?? false;
if (isMain) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
