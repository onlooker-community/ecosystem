# Friction events: permission prompts, interruptions and course corrections

Status: draft for review, 2026-12-20. Phase 1 (design) only. Nothing here is
built yet.

Onlooker records what the agent did: tools, prompts, compactions, plugin
verdicts. It records nothing about the moments the person pushed back. It
doesn't record when a permission prompt asked for their attention or when they
refused one. It doesn't record when they pressed Esc, or when they typed "no,
revert that". This spec designs three substrate events for what Claude Code's
hooks can report, and a minimal first `attendant` plugin for the course
corrections they can't.

Read from ecosystem `origin/main` at `43ad0e32` (after #712), schema
`@onlooker-community/schema` 4.1.0 (onlooker `origin/main`), the Claude Code
hooks reference at <https://code.claude.com/docs/en/hooks.md> (read
2026-12-20), and the installed binary, Claude Code **2.1.309**
(`/opt/homebrew/Caskroom/claude-code/2.1.309/claude`).

**Correction to the brief:** the registry holds **138** types, not 156. 4.0.0
retired 21 (ONL-193), and 4.1.0 added a field, not a type. None of the 138
covers any of this.

## 1. What the hooks supply

The documentation and the binary disagree in one place that matters, so every
event below was checked against both. The binary check is the hook-event enum
compiled into 2.1.309, read with `strings`.

| Hook | In the docs | In 2.1.309 | Fires when | Payload (beyond the common fields) |
|---|---|---|---|---|
| `PermissionRequest` | Yes | Yes | A tool call needs a permission decision, before the dialog is shown | `tool_name`, `tool_input`, `permission_suggestions` (optional array of suggested rules), `mcp_server` for MCP tools. **No `tool_use_id`.** It can decide (allow or deny), but our hook never will |
| `PermissionDenied` | Yes | Yes | **Auto mode** denies a tool call, including denials with no classifier verdict | `tool_name`, `tool_input`, `tool_use_id`, `reason` (for example `"[Irreversible Local Destruction]"`), `mcp_server`. Doesn't fire when the person rejects a dialog |
| `Notification` | Yes | Yes | Claude Code shows a notification | `message`, optional `title`, `notification_type`: `permission_prompt`, `idle_prompt`, `auth_success`, `auth_storage_failure`, `elicitation_dialog`, `elicitation_url_dialog`, `elicitation_complete`, `elicitation_response`, `agent_needs_input`, `agent_completed`, `quota_auto_resume_fired`, `quota_auto_resume_stale`, `quota_auto_resume_disabled`, `plugin_notification`. All 14 are present in 2.1.309 |
| `SubagentStart` | Yes | Yes | A subagent starts | `agent_id`, `agent_type` |
| `SubagentStop` | Yes | Yes | A subagent finishes | `stop_hook_active`, `agent_id`, `agent_type`, `agent_transcript_path`, `last_assistant_message`, `background_tasks`, `session_crons` |
| `PostToolUseFailure` | Yes | Yes (already hooked) | A tool call fails | `tool_name`, `tool_input`, `tool_use_id`, `error`, `duration_ms`, and **`is_interrupt`** (optional boolean, "true when the failure reached Claude Code as an abort rather than an error the tool reported"). The docs add: "Cancelling a running tool does not fire this hook." |
| `Interrupt` | Yes, "requires Claude Code v2.1.335 or later" | **No.** It's absent from 2.1.309's hook-event enum | An interrupt ends the main conversation's turn (Esc, Ctrl+C, a denial that ends the turn, a rewind) | `source` (`user` \| `session` \| `system`), `reason` (`stop` \| `permission_denied` \| `rewind` \| `other`), optional `via` (`terminal` \| `client`). It doesn't fire while Claude Code exits, or on Ctrl+Enter queued messages |
| `Stop` | Yes | Yes | The turn ends normally | The docs say it "does not run if the stoppage occurred due to a user interrupt" |
| `StopFailure` | Yes | Yes | The turn ends on an API error | `error` (`rate_limit`, `authentication_failed`, `server_error`, `unknown`, …), `error_details`, `last_assistant_message`. An outage, not a person's choice. Out of scope |
| `Elicitation` / `ElicitationResult` | Yes | Yes | An MCP server asks the person for input | `mcp_server_name`, `message`, `mode`, …; the result adds `action` (`accept` \| `decline` \| `cancel`). Out of scope for v1 (§2.5) |

Common fields on every hook: `session_id`, `prompt_id`, `transcript_path`,
`cwd`, `hook_event_name`, and on most events `permission_mode` (`default` \|
`plan` \| `acceptEdits` \| `auto` \| `dontAsk` \| `bypassPermissions`).

### What no hook on 2.1.309 reports

When **the person rejects a permission dialog**, no hook fires afterwards.
This session has a measured case. A Bash call was refused at
2026-12-20T17:49:32Z. `hook-health.jsonl` shows its `PreToolUse` hooks ran
(compass, customs, warden, tool-sequence-tracker), then nothing for that call:
no `PostToolUse` and no `PostToolUseFailure`. The model gets a tool result
reading "The user doesn't want to proceed with this tool use", but no hook
sees it.

On 2.1.335 or later, `Interrupt` with `reason: "permission_denied"` reports
the rejection directly. On 2.1.309 the only evidence is a `PermissionRequest`
that no Post hook ever answered (§2.2).

## 2. Substrate events

Three new types, all emitted by the ecosystem substrate and all role
`observed`. Like `tool.*`, they record what the harness and the person did,
not plugin work. Each is named `<noun>.<verb>`, after the substrate's
`session.*` and `tool.*` types.

### 2.1 Tool names are bucketed

Every event below carries `tool`, from a fixed list:
`Bash`, `Read`, `Write`, `Edit`, `MultiEdit`, `NotebookEdit`, `WebFetch`,
`WebSearch`, `Glob`, `Grep`, `Task`, `Agent`, `Skill`, `(mcp)`, `(other)`.

- Any tool named `mcp__*` becomes `(mcp)`. Server and tool names can name a
  person's private systems, and the count alone answers "how often do MCP
  calls need permission".
- Anything else not on the list becomes `(other)`. The raw name is never sent.

None of these events carries `tool_input`, a command, a path, a URL or a
reason string.

### 2.2 `permission.prompted` and `permission.denied`

**Source hooks:** `PermissionRequest`, `PermissionDenied`, and the existing
`PostToolUse`/`PostToolUseFailure` and `UserPromptSubmit` hooks (to resolve a
pending prompt).

`permission.prompted` fires once for each `PermissionRequest`:

```json
{ "tool": "Bash", "permission_mode": "default", "suggested_rule": true }
```

- `permission_mode`: the common field, from its documented enum, or
  `(other)`.
- `suggested_rule`: true when `permission_suggestions` is non-empty. This means
  the dialog offered "always allow", so a run of prompts like this is fixable
  with one setting.

`permission.denied` fires for a denial, with an `outcome`:

```json
{ "tool": "Bash", "outcome": "user_rejected", "evidence": "unanswered" }
```

| `outcome` | Meaning | `evidence` |
|---|---|---|
| `auto_denied` | Auto mode refused the call | `permission_denied_hook`: the `PermissionDenied` hook fired |
| `user_rejected` | The person refused the dialog | `interrupt_hook` on 2.1.335 or later (`Interrupt` with `reason: "permission_denied"`), otherwise `unanswered` (below) |

**How an unanswered prompt is detected on 2.1.309.** `PermissionRequest`
carries no `tool_use_id`, so the pairing key is
`sha256(tool_name + canonical tool_input)`, truncated to 16 hex. Only the key
is stored, never the input.

1. `PermissionRequest` appends `<key>` to
   `$ONLOOKER_DIR/permission-pending/<session_id>`.
2. `PostToolUse` and `PostToolUseFailure` already run on every tool call
   (`tool-history-tracker.sh`). They compute the same key and remove one
   matching line. The call was allowed and ran.
3. The next `UserPromptSubmit`, or `SessionEnd`, turns each line still pending
   into one `permission.denied` with `outcome: user_rejected` and
   `evidence: unanswered`, then clears the file.

The `evidence` field keeps the inferred case apart from the observed case,
so any later analysis can weigh or drop it.

**Known gaps:**

- A dialog that was still open when the session ended counts as a rejection.
- Another plugin's `PermissionRequest` hook that auto-allows still counts as
  `prompted`, although no dialog was shown. Nothing in this repo registers a
  `PermissionRequest` hook today.
- `Notification` with `permission_prompt` would show that a dialog was
  actually displayed, but it carries no tool name. v1 uses
  `PermissionRequest` alone and records this gap.

**Latency matters here more than anywhere else.** `PermissionRequest` runs
before the dialog appears, so the person waits for it. The hook writes the
pending line and then hands the event to a detached subshell. That's the
pattern from `feedback_defer_non_blocking_events_to_detached_subshells`. It
never prints a decision. Budget: p50 under 30 ms, measured in hook-health
like every other hook.

### 2.3 `session.interrupted`

```json
{ "scope": "tool", "tool": "Bash", "source": "user", "reason": "stop" }
```

| Source hook | Version | `scope` | Other fields |
|---|---|---|---|
| `PostToolUseFailure` with `is_interrupt: true` | 2.1.309 (available now) | `tool` | `tool` |
| `Interrupt` | 2.1.335 or later | `turn` | `source`, `reason`, `via`, each from its documented enum or `other` |

- When `Interrupt` has `reason: "permission_denied"`, it emits
  `permission.denied` (`evidence: interrupt_hook`) **instead of**
  `session.interrupted`, so one action is never counted twice. The pending line
  for the same key is cleared.
- `is_interrupt` is already on the payload `tool-history-tracker.sh` reads.
  Today the mapper turns it into an ordinary failed `tool.*` event. This
  change adds the `session.interrupted` alongside it and doesn't change the
  `tool.*` event.

**Registering `Interrupt` safely.** The hook-event enum in 2.1.309 has no
`Interrupt` entry. If Claude Code validates `hooks.json` keys against that
enum, an unknown key could fail the whole substrate's hooks on every
older install, which is every install today. Phase 2 tests this first, by
loading a throwaway plugin with an `Interrupt` key on 2.1.309:

- **If the unknown key is ignored:** register it now, and it starts working
  once Claude Code updates.
- **If it is rejected:** leave it out, and file it as a follow-up for when the
  minimum supported version reaches 2.1.335.

**Result (2026-12-20, Claude Code 2.1.309): ignored.** A probe plugin whose
`hooks.json` held `SessionStart`, `UserPromptSubmit` and `Interrupt` passed
`claude plugin validate` with the warning `hooks.Interrupt: unknown hook
event; entry ignored at runtime`. In a headless session the runtime logged the
same warning, and the probe's `SessionStart` and `UserPromptSubmit` hooks both
fired, exactly as in a control copy without the `Interrupt` key. The substrate
registers `Interrupt` in Phase 2.

### 2.4 Not in v1: `Notification` and `SubagentStop`

- **`Notification`**:
  - `permission_prompt` duplicates §2.2 without a tool name.
  - `idle_prompt` and `agent_needs_input` measure the person stepping away,
    not friction.
  - The rest are auth and quota housekeeping.

  It's worth hooking only if a later question needs "was the dialog
  actually shown". Its `message` must never be recorded either way.
- **`SubagentStop`**: not friction. `tool.agent.complete` already records
  subagent completion from `PostToolUse(Task)`. `SubagentStop` would add
  `agent_type` for background agents, which belongs to a separate subagent
  observability issue, not this one.

### 2.5 Not in v1: `Elicitation` / `ElicitationResult`

An MCP server asking the person for input, and the person declining it, is
friction, but it's rare and specific to particular servers. It can be added
later as `permission.denied`-style counts by `action`. Until then it isn't
designed here.

## 3. `attendant` v1: course corrections in the prompt

Catalog entry (`docs/plugin-catalog.md:98`): "UserPromptSubmit. Detects
course-corrections in the user's prompt ('no', 'stop', 'don't', revert
patterns); emits `attendant.pushback.detected` for other plugins to consume."

### 3.1 Scope

- One `UserPromptSubmit` hook, `attendant-prompt-submit.sh`.
- Fixed patterns, no model call, no network.
- **Off until enabled.** Shipped config is `"attendant": { "enabled": false }`.
  When it's off, the hook exits right after reading config.
- **It never stores or emits prompt text.** No excerpt, no hash, no length.
  The event carries only enum values and the turn number.
- No output to the model. Attendant observes. `interpreter` and `adept` are
  the planned consumers.

### 3.2 The event

`attendant.pushback.detected`, role `output` (detecting pushback is the
plugin's job):

```json
{ "kinds": ["revert"], "patterns": ["revert.undo"], "turn_number": 14, "leading": true }
```

- `kinds`: a set of one or more, from `negation`, `stop` or `revert`. One
  prompt can do two things at once ("no, stop, undo that"), so it's one
  event with an array, not one event per kind.
- `patterns`: the IDs of the rules that matched, each from the fixed table in
  §3.3. A pattern ID is code, not text. It lets false positives be audited
  per rule (§3.5).
- `turn_number`: from the substrate's turn tracker, which is the join key
  for a local audit.
- `leading`: true when a match falls in the prompt's first clause, where
  pushback usually sits. "No, …" is a correction. "There's no test for …" is
  not.

No event is emitted for a prompt with no match. A per-prompt "nothing found"
event would double the substrate's `session.prompt` volume and say nothing
new.

### 3.3 Patterns

These are matched case-insensitively against the prompt after stripping
leading whitespace and quote characters. `^` means the first clause: up to the
first `.`, `!`, `?`, `;` or newline, capped at 120 characters. Anywhere means
anywhere in the first 400 characters.

| ID | Kind | Where | Pattern |
|---|---|---|---|
| `stop.leading` | stop | `^` | `^(stop\|wait\|hold on\|hang on\|pause\|abort\|cancel that)\b` |
| `negation.leading` | negation | `^` | `^(no\|nope\|nah)\b[\s,.!]` |
| `negation.not_that` | negation | anywhere | `\b(that's not\|that is not\|not what i (asked\|meant\|wanted))\b` |
| `negation.dont` | negation | `^` | `^(don't\|do not\|never)\b` |
| `negation.wrong` | negation | `^` | `^(wrong\|incorrect)\b` and `\byou (shouldn't\|should not) have\b` anywhere |
| `revert.undo` | revert | anywhere | `\b(revert\|undo\|roll ?back\|back out)\b` |
| `revert.restore` | revert | anywhere | `\b(put (it\|that\|them) back\|restore (it\|that\|the)\|go back to (the\|what\|how))\b` |

**Skipped before matching:**

- Prompts that start with `/`, which are slash commands such as
  `/warden clear`.
- Prompts that match a plugin override phrase (`compass: proceed`,
  `compass: cancel`). These are answers to a gate, not corrections. The list
  sits in `attendant`'s `config.json` so a new gate can add to it.

**Accepted false positives,** to be measured rather than designed away:

- "no worries, go ahead"
- "don't forget the tests"
- "revert is the wrong word here"

### 3.4 Not v1: was the person answering a question?

"No" in reply to "Should I also update the docs?" isn't pushback.
Compass's ADR-001 is about exactly this, and its fix is to read the prior
assistant turn. That costs a transcript read on every prompt. v1 leaves it
out. It records `leading` and stops there, and §3.5 measures how much this
matters. A v2 could read the transcript's last 4 KB for a trailing `?`, but only
if the measured false-positive rate justifies the read.

### 3.5 How it gets measured

The substrate already writes the first 200 characters of every prompt to the
local log as `session.prompt.input_summary` (`docs/data-and-cost.md`, "The
shared event log"). The person who owns the machine can join
`attendant.pushback.detected` to `session.prompt` on
`(session_id, turn_number)`, then read each match and label it. Attendant
adds no text of its own. That join is the audit path, and it never leaves the
machine. A later `/attendant audit` skill could walk it, but that isn't in v1.

### 3.6 Following "Adding a new plugin" (CLAUDE.md)

1. `plugins/attendant/` with `.claude-plugin/plugin.json`, `config.json` and
   `hooks/hooks.json`, plus `README.md` and `CHANGELOG.md`.
2. Emit only through `scripts/lib/onlooker-event.mjs`, via a vendored
   `attendant-emit.sh` modeled on `curator-emit.sh`.
3. Runtime state: none in v1. If a later version needs some, it goes under
   `${ONLOOKER_DIR:-$HOME/.onlooker}/attendant/<project-key>/`.
4. The project key comes from the vendored `onlooker-project-key.sh` (added to
   the plugin with `sync-shared-libs.sh --adopt`). The event needs only the
   envelope's project dimension, which the emitter adds.
5. `attendant.pushback.detected` is registered in the schema before anything
   emits it (§5).
6. The new type is triaged in `test/bus-coverage.json` as `expected`, driven
   by a bats test.
7. It fails soft when `~/.onlooker/` is absent, and exits 0 on every path.
8. `scripts/lib/attendant-config.sh` sources the vendored `config-loader.sh`
   beside it, resolved from `${BASH_SOURCE[0]}`. `config-lib-self-locating.bats`
   covers it automatically.
9. Source `hook-health.sh` and call `hook_health_register
   "attendant-prompt-submit"`, then call `hook_health_context "$INPUT"` once
   stdin is read.
10. Every exit goes through `hook_health_exit`, except the `ATTENDANT_NESTED`
    guard.

Also part of Phase 2:

- `marketplace.json`, `release-please-config.json` and
  `.release-please-manifest.json` entries.
- The catalog entry moves from planned to shipped, and its totals line
  changes from "18 shipped, 0 design, 14 planned" to "19 shipped, 0 design,
  13 planned".
- `docs/data-and-cost.md` gets lines for the new events.

**Latency budget:** UserPromptSubmit already runs six hooks. Attendant does
its matching in bash, with the regexes compiled once in the script, and
spawns one `node` only when something matched. Target: p50 under 15 ms with
no match, and under 60 ms with one.

## 4. Whose behavior this is, and where it goes

**These signals describe the person, not the agent.** They record:

- how often someone refuses a tool;
- how often they hit Esc;
- how often they tell the agent it was wrong.

Everything else Onlooker records is the agent's work, or the plugins' verdicts
on it. In a team setting this data can be read as a measure of the person:
patience, trust, how often they overrule. It's also a fair proxy for how
well the agent served them, which is why it's worth having.

**Recommendation: local only for now.** No `onlooker sync` category, no
hosted field. The events go to the local log like any other, they're covered
by the same retention and scrub as everything else, and they're described in
`docs/data-and-cost.md`.

**A hosted category later, if at all, on the existing opt-in model** (as
`quality` and `overhead` are), and only after:

- ONL-377's "steering load" metric shows a concrete use, on one person's own
  data, that needs it;
- it sends per-session counts only: prompts and denials by bucketed tool,
  interrupts by scope, pushback by kind. No timestamps finer than the
  session, no pattern IDs and no turn numbers, so no single exchange can be
  reconstructed;
- in an organization, it's visible to the person it describes and not to
  others by default. That's a product decision the hosted side has to make
  before this category exists, not after.

## 5. Schema change (pull request text for `@onlooker-community/schema`)

> **feat(schema): register friction events (permission prompts and denials,
> interruptions, course corrections) :raised_hand:**
>
> ### Why
>
> No registered type records the moments a person pushes back on the agent:
> a permission prompt, a refusal, an interrupt, a "no, revert that". The
> ecosystem substrate can now observe the first three through Claude Code's
> `PermissionRequest`, `PermissionDenied`, `PostToolUseFailure.is_interrupt`
> and (on 2.1.335 or later) `Interrupt` hooks. The new `attendant` plugin
> detects the fourth with fixed patterns.
>
> ### What
>
> A minor release (4.2.0), with four new types and no changes to existing
> ones.
>
> | Type | Payload file | Role | Required | Optional |
> |---|---|---|---|---|
> | `permission.prompted` | `payload/permission.json` (new) | observed | `tool` | `permission_mode`, `suggested_rule` (boolean) |
> | `permission.denied` | `payload/permission.json` | observed | `tool`, `outcome`, `evidence` | none |
> | `session.interrupted` | `payload/session.json` | observed | `scope` | `tool`, `source`, `reason`, `via` |
> | `attendant.pushback.detected` | `payload/plugins-feedback.json` (new) | output | `kinds`, `patterns`, `turn_number` | `leading` (boolean) |
>
> Enums:
>
> - **`tool`:** `Bash`, `Read`, `Write`, `Edit`, `MultiEdit`, `NotebookEdit`,
>   `WebFetch`, `WebSearch`, `Glob`, `Grep`, `Task`, `Agent`, `Skill`,
>   `(mcp)`, `(other)`. Shared through a `$defs/bucketed_tool`.
> - **`permission_mode`:** `default`, `plan`, `acceptEdits`, `auto`,
>   `dontAsk`, `bypassPermissions`, `(other)`.
> - **`permission.denied.outcome`:** `auto_denied`, `user_rejected`.
> - **`permission.denied.evidence`:** `permission_denied_hook`,
>   `interrupt_hook`, `unanswered`.
> - **`session.interrupted.scope`:** `tool`, `turn`.
>   - **`source`:** `user`, `session`, `system`, `other`.
>   - **`reason`:** `stop`, `rewind`, `other`. `permission_denied` is left out
>     on purpose: those interrupts become `permission.denied`.
>   - **`via`:** `terminal`, `client`, `other`.
> - **`attendant.pushback.detected.kinds`:** an array, `minItems: 1`,
>   `uniqueItems`, of `negation`, `stop`, `revert`.
> - **`attendant.pushback.detected.patterns`:** an array, `minItems: 1`,
>   `uniqueItems`, of the seven rule IDs: `stop.leading`, `negation.leading`,
>   `negation.not_that`, `negation.dont`, `negation.wrong`, `revert.undo`,
>   `revert.restore`.
> - **`turn_number`:** an integer, at least 1.
>
> Every payload is `additionalProperties: false`. No field takes free text,
> so a prompt, command, path, tool input or reason string can't pass
> validation. That's intentional, and `validate.test.ts` gets a negative case
> for each.
>
> Also:
>
> - `event-types.ts`, `index.ts` and `types.ts` gain the four types, and
>   `PermissionOutcome`, `PushbackKind` and `BucketedTool` are exported.
> - `event-roles.ts` gives each type the role above.
> - `event.v1.json`'s type enum grows from 138 to 142.
> - The README and CHANGELOG are updated, with the version at 4.2.0.
>
> ### Notes for reviewers
>
> - **`(mcp)` and `(other)` are values, not gaps.** The raw tool name is never
>   sent, because MCP server names can identify private systems.
> - **Pattern IDs are part of the contract.** Adding a rule to attendant means
>   adding its ID here, in a minor release.
> - **These events describe the user's own behavior.** The ecosystem keeps
>   them local. No hosted category reads them (see the ecosystem spec
>   `2026-12-20-friction-events-design.md`, §4).

## 6. Phase 2 order

1. **Schema 4.2.0** in onlooker, released by hand, then confirmed on npm.
2. **The `Interrupt` key test** on 2.1.309 (§2.3). Its result decides whether
   the substrate registers it.
3. **Substrate hooks, with tests:**
   - the `PermissionRequest` and `PermissionDenied` hook entries;
   - the pending-file add, clear and resolve steps;
   - `is_interrupt` handling in `tool-history-tracker.sh`;
   - the mapper cases in `onlooker-event.mjs`;
   - bats tests for each path, including the unanswered-prompt resolution on
     `UserPromptSubmit` and `SessionEnd`, and a latency test for the
     `PermissionRequest` hook;
   - `test/bus-coverage.json` updated.
4. **The `attendant` scaffold** (§3.6), with a table-driven bats test of
   positive and negative prompts. The test asserts that no prompt text
   appears anywhere in the emitted event or on disk.
5. **Docs:** `docs/data-and-cost.md` and `docs/plugin-catalog.md`.

## 7. Decisions for review

1. **Do the substrate events default to on?** I recommend on, like every other
   substrate event. They hold enum values only, they're local, and they're
   cheap except for the `PermissionRequest` latency, which is budgeted. The
   alternative is a `friction.enabled` switch defaulting to off, matching
   attendant.
2. **Inferred rejections (`evidence: unanswered`) on 2.1.309.** I recommend
   shipping them, labeled. Without them, a denial is invisible until 2.1.335.
   The alternative is waiting for `Interrupt`.
3. **Local only (§4).** I recommend yes, with no hosted category until
   ONL-377 needs one.
