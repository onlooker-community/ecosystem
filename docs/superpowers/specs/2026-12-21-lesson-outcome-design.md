# What happens after cue shows a lesson

Status: approved 2026-12-21, with every decision in §10 accepted as written.
Built on 2026-12-22 for ONL-383. Where the build differs from this text, the
spec says so with *As built*.

Today `cue.lesson.shown` records that a lesson was put in front of the agent
and nothing about what the agent did next. This spec defines what cue can
measure about the calls that follow a showing, designs one event to carry it,
and says plainly what that measurement can and cannot mean.

Read from ecosystem `main` at `52e61640` (cue 0.2.0), schema
`@onlooker-community/schema` 4.2.0 (onlooker `origin/main` at `e27131c`,
`packages/schema`), and this machine's `$ONLOOKER_DIR` on 2026-12-21.

## 0. Summary

- **`meridian.outcome.recorded` is retired.** Schema 4.0.0 removed it, and its
  fields describe a different thing anyway (§1).
- **Two definitions.** *Rematch* counts later calls that match one of the
  lesson's triggers again. *Failed rematch* counts the rematches that failed.
  Neither tells you whether the agent made the mistake the lesson warns
  about (§2).
- **Run against the three showings this machine has**, a 20-call window would
  have recorded 1, 1 and 0 rematches and **0 failed rematches**. The current
  lessons' mistakes don't show up as tool errors (§2.4). Shipping this starts
  the series and the denominators; it will not produce a usable rate for a
  long time.
- **One event, `cue.window.closed`**, carries ids and counts. Its name and its
  fields avoid `outcome`, `repeated` and `success`, because a consumer would
  read any of those as "the lesson worked" or "the lesson failed" (§3).
- **The cost lands on sessions that showed a lesson.** It is an append and a
  read of at most 20 lines, inside the jq pass cue already runs. Sessions with
  nothing armed don't change. Failed calls add one hook process each (§4).
  That hook goes in from the start, so every window carries a `failures`
  base and all windows can be pooled (§10.6).

## 1. Where `meridian.outcome.recorded` comes from

It was never emitted, and it is no longer registered.

> **Correction, 2026-12-22.** The first draft of this section said the six
> `meridian.*` types were still registered. That came from the standalone
> `schema` repo, which stopped at 3.15.0 when the schema moved into
> `onlooker/packages/schema`. In the current package, 4.0.0 retired all six
> along with 15 other never-emitted types (ONL-193). `validate` rejects them,
> and `validate.test.ts` asserts that it does. The decision stands, and for a
> stronger reason: no consumer could read the type even if cue emitted it.

- There is no emitter in ecosystem, in onlooker's `packages/` or `apps/`, or
  in the schema repos. The only other mentions are counsel's README, which
  lists `meridian` as a source it would recognize, and two older specs that
  cite `meridian.lesson.curated` as the only lesson type registered at the
  time. No meridian plugin was ever built.

Its shape (as of 3.15.0) didn't fit what cue sees either:

| `meridian.outcome.recorded` field | What cue would have to put there |
|---|---|
| `hint_id`, `case_id` (required, free strings) | lesson id and session id. A "case" is a failing task that was handed a hint. cue has no task and no failure that it is answering |
| `succeeded` (required) | Whether the task succeeded. cue cannot observe that. Writing `!repeated` here would state the very causal claim §2.3 rules out |
| `attempts_after_hint` (required) | No notion of an attempt. Tool calls aren't attempts at anything in particular |
| `time_to_success_ms` | No success event to time |

It is also another plugin's namespace. A `cue` emitter writing `meridian.*`
would break the `<plugin>.<noun>.<verb>` ownership the roles table and counsel
partition on. **Decision 1:** add a `cue.*` type. There is nothing of
meridian's left to clean up.

## 2. Definitions

### 2.1 The window

A **window** opens when cue shows lesson *L* in session *S*, on the call that
showed it. It covers the next **K hooked calls** in *S*, K = 20 by default
(`cue.window.calls`). It closes at whichever comes first:

| Close reason | When |
|---|---|
| `call_limit` | the K-th hooked call after the showing |
| `compacted` | `PreCompact` in *S*. After compaction the note is no longer in context (README, "Known limits"), so calls after it aren't calls made with the lesson in view |
| `session_end` | `SessionEnd` in *S* |
| `swept` | a later SessionStart finds the window still open and untouched for 24 hours (a crash, or a killed terminal) |

A **hooked call** is a call to one of the five tools cue already hooks: Edit,
Write, MultiEdit, NotebookEdit or Bash, ending in either `PostToolUse` or
`PostToolUseFailure`. The call that showed the lesson isn't counted. Reads,
Greps and MCP calls aren't counted. Hooking them would put a cue process on
every call of every session.

Why a fixed K and not the rest of the session: the three sessions here ran
**365, 392 and 469** hooked calls after their showing. A window that long
measures the session's task, not anything near the lesson. K = 20 is a
judgment call, not a measurement. It is configurable, and the event records
it (`window_calls`) so that windows with different K are never pooled
silently.

### 2.2 The two counts

- **Rematch (R1).** A hooked call in the window that matches **any** trigger of
  *L*, whichever trigger showed it, using cue's own matcher (`cue_pick`'s
  rules, so the shared vectors still pin it). `rematches` counts them.
- **Failed rematch (R2).** A rematch that ended in `PostToolUseFailure`.
  `rematch_failures` counts them. For Bash that is a non-zero exit: on this
  machine all 58 failed `tool.shell.exec` events came through
  `PostToolUseFailure`, and no `PostToolUse` carried a non-zero exit. For Edit
  it is a rejected edit, for example `old_string` not found.

Two context counts go with them, so each count has a denominator:

- `calls_observed`: hooked calls in the window, at most K. Fewer than K means
  the window closed early, and `close_reason` says why.
- `failures`: all failed hooked calls in the window, matched or not. This is
  the within-window base that `rematch_failures` should be read against.

### 2.3 What each can show, and what it can't

**R1 shows re-exposure.** The agent went back to the kind of work the
lesson's trigger marks within K calls. It **cannot** show that the agent made
the mistake again. A trigger marks *where* a mistake can happen (`test/bats/*.bats`),
not the mistake. A rematch is just as likely to be the agent doing what the
lesson says: fixing the weak assertion is itself an edit to a `.bats` file.
Session `1673245b` made 97 rematching edits after its showing because it was a
test-writing session. R1 is mostly a measure of what the session was about.

**R2 is closer to "the same mistake", and only for some lessons.** It is a
failure on a call in the lesson's territory. It means something only for a
lesson whose mistake **surfaces as a tool error**: "run the build before the
tests or they fail", or "this migration command needs a flag". For the two
lessons armed today it can't: a weak negative assertion *passes*, and
deploying older code over newer code *succeeds*. Nothing in the lesson record
says which kind a lesson is, so a consumer cannot tell where R2 applies.

**Neither is an effect of the lesson.** A repeat rate after a showing is not
the lesson's effect, in either direction:

- There is no comparison group. Every first trigger match shows the lesson,
  so there is no matched session where it wasn't shown.
- The sample is selected. Windows exist only in sessions that were already
  doing the trigger's kind of work.
- The lesson isn't the only thing in context. Subagent calls share the
  session id (§6), and the person may have said the same thing in the prompt.

A causal estimate would need a holdout: withhold the showing on a random
fraction of first matches and run the same window on those. That is a product
decision (deliberately not showing a lesson the agent should see) and is out
of scope. The event is shaped so that a holdout arm could reuse it by adding
one optional field later.

### 2.4 What the data here says today

Computed from this machine's event log for the three showings on record
(18 armed sessions in the last 7 days, 2 armed lessons, 1 ever shown):

| Session | Hooked calls after showing | Rematches in first 20 | Failures in first 20 | Rematches, rest of session |
|---|---|---|---|---|
| `0298823f` | 469 | 1 | 0 | 12 |
| `1673245b` | 392 | 1 | 0 | 97 |
| `2f8a6e41` | 365 | 0 | 0 | 6 |

Caveats on this table: the log can't separate a failed Edit from a successful
one (`tool.file.edit` carries no failure flag), so the failure column counts
Bash only. The rematch column uses the file trigger's regex against the
logged path.

At about one showing every two days, a single lesson reaches 30 windows in
about two months. Thirty windows put a proportion's 95% interval at roughly
±0.18. **Consumers should show counts, not rates, below 30 windows per
lesson**, and the README will say so.

### 2.5 Rejected: "the same tool fails within K calls"

Any Bash failure within K calls, unconditioned on the trigger. Bash fails on
about 1.7% of calls here (58 of 3,502). That base rate has nothing to do with
any lesson, and the measure would read a flaky test run after a deploy lesson
as a repeat. Recording `failures` alongside `rematch_failures` gives the
useful part of it, a base to compare against, without naming it a repeat.

### 2.6 What would actually measure "the same mistake"

A per-lesson **repeat detector**. This is an optional pattern, written with
the lesson, that matches the mistake itself, not the territory. For example,
a content pattern on an Edit's `new_string` (`refute_output --partial`), or a
command pattern (`wrangler deploy` without a preceding version check). cue
would test it locally and emit only a count. That changes the lesson and
playbook format in the onlooker CLI and is outside this repo and this spec.
§8 has the issue to file. The event leaves room for a `detector_hits` count.

## 3. The event: `cue.window.closed`

**Why not `cue.lesson.outcome`:** "outcome" says the numbers are what the
lesson led to, which §2.3 rules out. **Why no `repeated` boolean:** a single
true/false invites "the lesson failed 1 time in 3". The event says what was
observed: a window of calls closed, and here is what was in it.

The metric names consumers should use, and the README will define:

- **post-showing rematch count** (`rematches` / `calls_observed`)
- **post-showing failed-rematch count** (`rematch_failures`, read against
  `failures`)

Each is always qualified as **"not a measure of the lesson's effect"**.

Payload (ids, integers and one enum: no path, command, claim or error text):

| Field | Type | Holds |
|---|---|---|
| `lesson_id` | ULID | the lesson shown |
| `trigger_id` | ULID | the trigger that showed it |
| `trigger_revision` | integer ≥ 1 | that trigger's revision |
| `window_calls` | integer 1–200 | K, as configured when the window opened |
| `calls_observed` | integer 0–200 | hooked calls in the window, at most `window_calls` |
| `rematches` | integer ≥ 0 | calls in the window matching any of the lesson's triggers |
| `rematch_failures` | integer ≥ 0 | rematches that failed |
| `failures` | integer ≥ 0 | all failed calls in the window |
| `close_reason` | `call_limit` \| `compacted` \| `session_end` \| `swept` | why it closed |

`rematch_failures ≤ rematches ≤ calls_observed` and
`rematch_failures ≤ failures ≤ calls_observed` can't be expressed in JSON
Schema. cue guarantees them by construction (§4.2), and a bats test asserts
them.

Role: **`observed`**. It records what the agent did after a showing, not
plugin work. The showing itself stays `output`.

One event per window, and so at most one per showing. Every
`cue.window.closed` has a `cue.lesson.shown` with the same session,
`lesson_id` and `trigger_id`. A showing with no window event means the window
was lost (§6).

## 4. Where it runs

### 4.1 State

cue already claims each showing with `mkdir <session>/shown/<lesson_id>`. The
window lives inside that directory, so cue needs no new glob to find open
windows:

```text
$ONLOOKER_DIR/cue/<session_id>/shown/<lesson_id>/
  window        # one line, written at showing: "<trigger_id> <revision> <K>"
  calls         # one character appended per hooked call: m, M, f, -
  closed/       # mkdir'd by whoever closes it: the claim that one emitter wins
```

`calls` codes: `m` rematch, `M` failed rematch, `f` failed non-matching call,
`-` other. It holds no content. A lesson shown before this ships has no
`window` file and is never treated as open. cue's state stays keyed by
session, not project, as it is today (§7).

### 4.2 The per-call path (`cue-post-tool-use.sh`)

1. Register the same script for **`PostToolUseFailure`** on the same five
   matchers. A failure call never shows a lesson: showings stay on
   `PostToolUse`, as today. It only updates windows.
2. The existing loop over `shown/*` also records which windows are open:
   `window` present, `closed/` absent.
3. The existing jq pass gets a second output section. A new
   `cue_rematch($kind; $input; $open)` in `cue-match.jq` emits the ids in
   `$open` whose triggers of `$kind` match, using the subjects `cue_pick`
   already builds. **No new process**: the same jq call returns picks and
   rematches.
4. For each open window: append one code with `printf >>`. O_APPEND, so
   parallel tool calls don't tear lines, and it's a builtin. Then count the
   lines with a `while read` loop over at most K lines. No `mapfile`, because
   of bash 3.2. If the count is K or more, `mkdir closed/`, and the winner
   emits.
5. Counts come from the **first K lines** of `calls`. Parallel hooks can push
   the file past K, and taking the first K keeps the event deterministic and
   inside its bounds.
6. Emission goes after the hook's output, as `cue.lesson.shown` does today,
   in a detached subshell so a slow `node` never holds up the tool result.

### 4.3 Close on compaction and session end (`cue-window-close.sh`, new)

Registered on `PreCompact` and `SessionEnd`. It globs `shown/*/` for open
windows, claims each with `mkdir closed/`, and emits detached with
`compacted` or `session_end`. It registers with `hook_health_register` and
every path out goes through `hook_health_exit`. The emits are detached, so
the hook returns before `node` starts. Librarian was killed at the 1,500 ms
SessionEnd deadline in nearly every session until that rule existed, and a
bats test checks the hook returns before its events land. The work is one glob plus one detached emit per
open window, and a session has at most one window per armed lesson (2 today).
That is well under the 1,500 ms SessionEnd ceiling a plugin hook gets.

### 4.4 Sweep (`cue-arm.sh`, the existing detached worker)

When the worker arms a new session, it also looks for windows in **other**
session directories that are open and whose `calls` file hasn't changed in
24 hours. It closes each as `swept`, emitting with **that** session's id. The
24-hour rule is what stops one live session from sweeping another session's
open windows when two run side by side. It runs in the worker, so SessionStart
stays as cheap as it is today. A window older than `retention_days` (7) is
deleted by the existing prune before any sweep can reach it, and is lost.

### 4.5 The budget

Measured: `cue-post-tool-use` across 5,353 runs here, p50 33 ms, p95 47 ms.
hook-health.bats holds a no-op hook to `duration_ms < 50`.

| Session | Added per hooked call |
|---|---|
| Nothing armed (most sessions) | nothing: it exits at the `armed.json` test, as today |
| Armed, nothing shown | a slightly longer jq program, same process |
| A window open | one append and one ≤ K-line read per open window (builtins), plus a detached emit once per window |
| Any session, failed hooked call | one new hook process, about 30 ms, on roughly 1.7% of Bash calls. It exits at the `armed.json` test when nothing is armed |

Acceptance in Phase 2: p95 for `cue-post-tool-use` in sessions with an open
window stays within 5 ms of 47 ms, read from hook-health once dogfooded. No
clock-based bats test, because those flake.

Config, read through `cue-config.sh` with read-time validation:
`cue.window.enabled` (default `true`) and `cue.window.calls` (default 20,
integer 1–200, falls back to 20).

## 5. Tests (Phase 2, following the writing-tests skill)

`test/bats/cue-window.bats`, using the isolated helpers in
`test/helpers/setup.bash` and cue's existing fixtures. Detached emission is
awaited, never assumed (librarian lesson: absence checks pass falsely
otherwise):

- A showing writes `window`. The showing call itself is not counted.
- K calls close it with `call_limit`. The counts match a scripted sequence of
  match, failed match, failed non-match and other.
- `PostToolUseFailure` on a matching call counts as `M`. On a failure call,
  no lesson is shown.
- `PreCompact` closes it with `compacted`. `SessionEnd` closes it with
  `session_end`. A second close emits nothing (the `closed/` claim).
- Sweep: an idle window over 24 hours in another session closes as `swept`
  with that session's id. A fresh one isn't touched, and neither is the
  current session's.
- A lesson shown before the upgrade (no `window` file) is never treated as
  open.
- The payload holds only the nine fields. Asserted by key list, not by the
  absence of one string. The ordering invariants hold.
- `cue.window.enabled: false` writes no `window` file and emits nothing.
  `cue.window.calls: "abc"` falls back to 20.
- `cue_rematch` is checked against every case in the shared vector file:
  for each one, a rematch must agree with `cue_pick` and with the case's
  `matches`. *As built:* the vector file itself is unchanged. It is shared
  with onlooker's JavaScript matcher, which has no notion of a rematch, and
  `cue_rematch` uses the same per-trigger test (`cue_trigger_matches`) as
  `cue_pick`, so the existing vectors already pin it.

Also: `test/bus-coverage.json` lists `cue.window.closed` under `expected`,
and `npm run test:ci` passes.

## 6. Known limits (these go in the README)

- **Subagents share the session.** A subagent's calls count toward the
  window, and a subagent can be the one that saw the lesson. Whether hook
  input carries `agent_id` on a subagent's call is still unverified: on
  2.1.352 the binary couldn't be read with `strings`. If it does, a later
  change can count main-agent calls only. Not assumed here.
- **A failed write to a file that doesn't exist** still resolves through
  its parent directory, so it can count as a rematch. *As built:* `realpath`
  fails on a missing file, and the hook now falls back to resolving the
  parent with `cd` and `pwd -P`, as it already did without `realpath`.
- **Only the five hooked tools count.** A mistake made through another tool
  is invisible.
- **Rejected permission dialogs fire no Post hook** (friction spec §1), so a
  refused call is neither counted nor failed.
- **A window can be lost** when the session crashes and no new session starts
  within `retention_days`. That shows up as a showing with no
  `cue.window.closed`.
- **Bash failure is any non-zero exit,** whatever the cause.

## 7. Data and cost (Phase 2 adds this to `docs/data-and-cost.md`)

- **Per-plugin stores**, a new cue row: `cue/<session_id>/`, which holds
  the armed playbook (lesson claims and trigger patterns), the
  once-per-session markers, and, per shown lesson, one character per later
  hooked call recording whether it matched or failed. No paths, commands or
  file content. Kept 7 days (`cue.retention_days`). cue isn't on that page
  at all today, so its `armed.json` line goes in too.
- **The shared event log:** `cue.window.closed`, ids and counts only.
- **What leaves the machine:** `onlooker sync` already sends event counts by
  type, so the count of `cue.window.closed` per session leaves the machine.
  Its payload never does, since no opt-in switch reads it. No model calls,
  no network.

## 8. Schema change (pull request text for `@onlooker-community/schema`, in `onlooker/packages/schema`)

> **feat(cue): register `cue.window.closed`**
>
> cue shows a lesson when one of its triggers matches (`cue.lesson.shown`).
> This adds the record of the calls that followed: a window of the next K
> hooked calls (Edit, Write, MultiEdit, NotebookEdit, Bash), closed at K, at
> compaction, at session end, or by a sweep. It counts how many of those
> calls matched the lesson's triggers again and how many of those failed.
>
> These are observations, not the lesson's effect. There is no unshown
> comparison group, and a rematch is often the agent following the lesson.
> The type is named for what happened (a window closed) and has no
> `outcome`/`repeated`/`success` field, so consumers can't read it as one.
>
> - `event-types.ts`: `CUE_WINDOW_CLOSED = "cue.window.closed"`, added to the
>   registered list.
> - `event-roles.ts`: `"cue.window.closed": "observed"`, commented: "What the
>   agent did after a showing. Not plugin work, and not the lesson's effect."
> - `schemas/payload/plugins-memory.json`, next to `cue.lesson.shown`:
>
>   ```json
>   "cue.window.closed": {
>     "type": "object",
>     "additionalProperties": false,
>     "required": ["lesson_id", "trigger_id", "trigger_revision", "window_calls",
>                  "calls_observed", "rematches", "rematch_failures", "failures",
>                  "close_reason"],
>     "properties": {
>       "lesson_id":  { "type": "string", "pattern": "^[0-9A-HJKMNP-TV-Z]{26}$" },
>       "trigger_id": { "type": "string", "pattern": "^[0-9A-HJKMNP-TV-Z]{26}$",
>                       "description": "The trigger whose match showed the lesson and opened the window." },
>       "trigger_revision": { "type": "integer", "minimum": 1 },
>       "window_calls":   { "type": "integer", "minimum": 1, "maximum": 200,
>                           "description": "The window's length in hooked calls, as configured when it opened." },
>       "calls_observed": { "type": "integer", "minimum": 0, "maximum": 200,
>                           "description": "Hooked calls after the showing, at most window_calls." },
>       "rematches":        { "type": "integer", "minimum": 0, "maximum": 200,
>                             "description": "Calls that matched any of the lesson's triggers again. Re-exposure, not a repeated mistake." },
>       "rematch_failures": { "type": "integer", "minimum": 0, "maximum": 200,
>                             "description": "Rematches that ended in PostToolUseFailure." },
>       "failures":         { "type": "integer", "minimum": 0, "maximum": 200,
>                             "description": "All failed hooked calls in the window: the base for rematch_failures." },
>       "close_reason": { "type": "string",
>                         "enum": ["call_limit", "compacted", "session_end", "swept"] }
>     }
>   }
>   ```
>
> - `types.ts`: `CueWindowClosedPayload` and its entry in the payload map.
> - `schemas/event.v1.json`: the type in the event-type enum.
> - `validate.test.ts`: accepts a valid event. Refuses an extra `path` field,
>   a `trigger_revision` of 0, `window_calls` of 0 or 201, and a
>   `close_reason` outside the four.
>
> Additive, so a minor release. Ecosystem bumps its dependency after it
> publishes.

*As built:* onlooker #409, released as **4.3.0**. The schema package's
version is bumped by hand in the PR with a CHANGELOG entry, which CI
enforces. It isn't left to release-please.

## 9. Phase 2 order

1. Schema PR (above) merged and published. Ecosystem dependency bumped.
2. `cue-match.jq`: `cue_rematch`, with vectors.
3. `cue-post-tool-use.sh`: the failure branch, window state and close at K.
   `hooks.json`: the five `PostToolUseFailure` entries.
4. `cue-window-close.sh` on `PreCompact` and `SessionEnd`. Sweep in
   `cue-arm.sh`.
5. Config keys, README (metric names, the not-an-effect warning, limits),
   `docs/data-and-cost.md`, and `bus-coverage.json`.
6. `npm run test:ci`.

## 10. Decisions (approved 2026-12-21)

1. **Don't reuse meridian.** Add `cue.window.closed` (§1).
2. **The definitions:** R1 rematch and R2 failed rematch, with `failures` as
   the base. "Same tool fails" is rejected (§2.5).
3. **K = 20 hooked calls.** It's a judgment call. It is configurable, and
   each event records `window_calls`, so changing K later never mixes
   windows silently.
4. **Close on compaction.** Windows will mostly close at K or at session end,
   since sessions ran 365–469 calls after a showing. When a compaction does
   come first, the note is gone from context, so counting past it measures
   nothing. The cost is small: the script has to be registered on
   SessionEnd anyway.
5. **Sweep with a 24-hour idle rule.** Without it, crashed sessions silently
   lose their window.
6. **Hook `PostToolUseFailure` from the start.** The reason isn't R2, which
   would be 0 for both armed lessons today. Windows recorded without the
   `failures` base can't be pooled with windows recorded after it. Adding
   the hook once data exists would leave two kinds of record.
7. **Consumers.** Anything that displays this (the app prompt known as 6b,
   kept outside this repo) shows rematch counts per lesson and per window,
   counts and not rates below 30 windows per lesson, and never implies the
   lesson worked. It must not use the names `cue.lesson.outcome` or
   `repeated`.
8. **Where the follow-ups go:**
   - *Linear issue, ecosystem:* **ONL-383**, "cue records nothing about the
     calls after a lesson is shown". This spec's implementation, on branch
     `meagan/onl-383-cue-window`.
   - *Lesson sharing project document "Idea backlog", not an issue:* the repeat detector of
     §2.6 ("a lesson can't say what its mistake looks like, so a repeat
     can't be told from re-exposure"). It is an idea, not work about to
     start, and the workspace is near its 250-issue cap.
   - *Not needed:* retiring the `meridian.*` types. 4.0.0 already did (§1).
