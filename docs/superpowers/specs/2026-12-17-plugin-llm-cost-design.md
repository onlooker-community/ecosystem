# Plugin model-call cost: a shared `claude -p` wrapper

*Design, 2026-12-17. Phase 1 of 2: no code until this is approved. No Linear issue yet. Suggested: "Plugins' nested claude -p calls report no tokens, so a plugin's cost is invisible" (`feature`, `cost`, `ecosystem`, `cross-repo`).*

## Why

Ten plugins start nested `claude -p` sessions, and none of them reports what a call used. The nested sessions run with hooks disabled (ONL-195), so they emit no `session.start`. `onlooker sync` reads token usage from transcripts, but only for sessions that came through the event log (`apps/cli/src/commands/sync.ts`, ONL-343). So a nested session's transcript is on disk and never read. Nothing can say what compass costs per turn, or what tribunal's Opus Stop gate costs per session.

The cost isn't small. One trivial Haiku call with every isolation flag the plugins use, measured below, read 15,799 cached tokens and wrote 3,695 to the 1-hour cache: **$0.009 at list price for a prompt of 30 characters.** That fixed overhead is Claude Code's own system prompt and tool definitions, and every call pays it before it sends anything of the plugin's. Compass makes 5 calls per check, and up to 3 checks per turn.

## What the installed CLI returns

Measured against `claude` 2.1.309 (`$CLAUDE_CODE_EXECPATH`), with the flags the plugins already pass, plus `--output-format json`:

```
printf 'Reply with exactly: {"ok":true}' | MAX_THINKING_TOKENS=0 claude -p --max-turns 1 \
  --settings '{"disableAllHooks":true,"autoMemoryEnabled":false}' --setting-sources '' \
  --strict-mcp-config --mcp-config '{"mcpServers":{}}' --output-format json \
  --model claude-haiku-4-5-20251001
```

Success (`rc=0`, 1,530ms wall, of which `duration_ms` 761):

| Field | Value | Use |
|---|---|---|
| `result` | `{"ok":true}` | The text callers parse today |
| `is_error` | `false` | Outcome |
| `subtype` | `"success"` | **Not** an outcome: it is `"success"` on the failure below too |
| `terminal_reason` | `"completed"` | Outcome detail |
| `usage.input_tokens` | 3 | `input` |
| `usage.cache_creation.ephemeral_5m_input_tokens` | 0 | `cache_write_5m` |
| `usage.cache_creation.ephemeral_1h_input_tokens` | 3,695 | `cache_write_1h` |
| `usage.cache_creation_input_tokens` | 3,695 | Their sum, used to check the split |
| `usage.cache_read_input_tokens` | 15,799 | `cache_read` |
| `usage.output_tokens` | 8 | `output` |
| `usage.output_tokens_details.thinking_tokens` | 0 | Confirms `MAX_THINKING_TOKENS=0` works |
| `modelUsage` | `{"claude-haiku-4-5-20251001": {…, "costUSD": 0.0090129, "costBasis": "list"}}` | The model actually used; one key per model |
| `total_cost_usd` | 0.0090129 | List price, not what a subscription pays |
| `num_turns` | 1 | `turns` |
| `duration_ms`, `duration_api_ms`, `ttft_ms` | 761, 506, 744 | Not used. The wrapper measures wall time, which is what a hook waits for (about 770ms more here) |
| `session_id` | a UUID | The nested session. Not emitted (see Open questions) |

Failure, an unknown model: `rc=1`, and JSON is still printed on stdout, with `is_error: true`, `terminal_reason: "api_error"`, `api_error_status: 404`, the message in `result`, every token count 0 and `modelUsage: {}`. The CLI's stderr carries a one-line `[claude-code:unrecognized_model]` tag.

A call killed by `timeout` prints nothing parseable, so its tokens are unknown. Not measured; it follows from `timeout` sending SIGTERM before the CLI writes its result.

The per-model breakdown in `modelUsage` has no 5m/1h split, and `usage` has the split but no model. For a single-model call the two agree, which is every site today. `--agent` runs (librarian's jury, up to 4 turns) could in principle use a second model. The wrapper names the model from `modelUsage` when it has exactly one key, and emits `"mixed"` otherwise (see the schema).

## Inventory

All sites today print plain text and pass `--max-turns`, `--settings '{"disableAllHooks":true,"autoMemoryEnabled":false}'`, `--setting-sources ''`, `--strict-mcp-config`, `--mcp-config '{"mcpServers":{}}'` and `MAX_THINKING_TOKENS=0`. **None passes `--output-format json`.** Every one copies the same `CLAUDE_CODE_EXECPATH` lookup and the same three-way `timeout` / `gtimeout` / bare branch.

| Plugin | Site | Proposed `purpose` | When | Model (default · key) | Turns | Timeout | Calls per firing | What it keeps of the result |
|---|---|---|---|---|---|---|---|---|
| archivist | `scripts/hooks/archivist-extract.sh:181` | `transcript_extract` | PreCompact | Haiku 4.5 · `archivist.extraction.model` | 1 | 90s fixed | 1 | Text, fences stripped, needs `.decisions/.dead_ends/.open_questions`. Empty or bad → approves compaction with a message |
| assayer | `scripts/assayer-audit.sh:108` (detached from `assayer-stop.sh`) | `claim_extract` | Stop, on a claim-like word | Haiku 4.5 · `assayer.evaluation.model` | 1 | 60s | 1 | Text through `assayer_parse_claims`. Empty → exits 0 silently |
| cartographer | `scripts/lib/cartographer-analyze.sh:65`, the one helper `_cartographer_run_cli` | `contradiction_scan`, `stale_ref_scan`, `scope_collision_scan` | SessionStart ≤ every 24h, and on `CLAUDE.md` edits | Haiku 4.5 · `cartographer.extraction.model`, `.synthesis.model` | 1 | 180s per phase | up to 3 | First `[…]` JSON array via python. On failure, the CLI's stderr goes to the hook's stderr |
| compass | `scripts/lib/compass-evaluator.sh:153` | `intent_eval` | PreToolUse on writes | Haiku 4.5 · `compass.evaluator.model` | 1 | 8s | 5 in parallel, ≤3 checks a turn | First JSON object with a numeric `.score`. On failure: `timed out after Ns`, or the first non-empty line of stderr/stdout (≤200 chars) shown in the block message |
| counsel | `scripts/lib/counsel-synthesize.sh:101` | `brief_synthesis` | SessionStart detached, weekly; `/counsel` | Haiku 4.5 · `counsel.evaluator.model` | 1 | 90s | 1 | Text, needs `.summary/.patterns/…` |
| librarian | `scripts/lib/librarian-classifier.sh:168` | `memory_classify` | SessionEnd worker | Haiku 4.5 · `librarian.classifier.model` | 1 | 120s | 1 per new artifact | Validated JSON or nothing. Runs `command "$claude_bin"` to dodge a shell function named `claude` |
| librarian | `scripts/lib/librarian-lesson-transform.sh:192` | `lesson_transform` | same worker | Haiku 4.5 · `librarian.lesson_transform.model` | 1 | 120s | 1 per artifact | JSON, or the first object pulled from prose |
| librarian | `scripts/lib/librarian-lesson-auto.sh:79` | `lesson_judge` | auto-jury, off by default | Haiku 4.5 · `librarian.lesson_auto.judge_model` | **4**, `--agent tribunal-judge-*` | 120s | 2 | First JSON object. Settings add `enabledPlugins` for tribunal |
| scribe | `scripts/lib/scribe-extract.sh:153` | `intent_document` | Stop, detached | Haiku 4.5 · `scribe.evaluator.model` | 1 | 60s | 1 | Text, needs six keys. On failure the CLI's stderr goes to `distill.log` |
| tribunal | `scripts/hooks/tribunal-stop-gate.sh:237` | `stop_judge` | Stop, opt-in | **Opus 4.7** · `tribunal.judges.model` | 1 | 60s | 1 | A verdict object. Tells exit 124 (`judge_timeout`) apart from other failures (`judge_error_rc_N`) |
| warden | `scripts/lib/warden-evaluator.sh:83` | `injection_eval` | PostToolUse, weak match only | Haiku 4.5 · `warden.escalation.model` | 1 | 12s | 3 in parallel | First object with `.is_injection` |
| echo | `scripts/measure-judge-spread.sh:145` | `judge_spread_measure` | by hand | Haiku 4.5 · `echo.evaluation.model` | 1 | 60s | 10+ per file | `.score` |
| echo | `scripts/measure-pairwise-discrimination.sh:142` | `pairwise_measure` | by hand | Haiku 4.5 · same | 1 | 60s | many | `.verdict` |

Out of scope:

* `plugins/librarian/scripts/measure-lesson-transform.sh` makes no call of its own. It sources librarian's libs, so it inherits the wrapper.
* `plugins/librarian/docs/measurements/2026-11-24-self-check/run.sh` is a committed record of a finished measurement. It already reads `total_cost_usd`, and the guard doesn't scan `docs/`. Left as is.
* `/tribunal`'s actor, judges and meta-judge are in-session subagents, not `claude -p`. Their tokens are already in the parent transcript.

## The wrapper

`scripts/lib/onlooker-llm.sh`, one function:

```
onlooker_llm_call <plugin> <purpose> <model> <timeout_s> <prompt_file> [--cwd DIR] [--agent NAME] [--max-turns N] [--settings-extra JSON] [--emit FN]
```

* **Builds the arguments in one place.** The base array and its `--settings '{"disableAllHooks":true,"autoMemoryEnabled":false}'` are written literally on the line that builds `-p`, so the textual guard still reads them. `--settings-extra` (librarian's `enabledPlugins`) is merged into that JSON with `jq`. It is never a second `--settings`. It always adds `--output-format json`.
* **Runs the session's binary:** `$CLAUDE_CODE_EXECPATH` when it is executable, otherwise `claude` through `command`, so a shell function can't shadow it. That covers ONL-330 and librarian's account-picker case. It runs with `MAX_THINKING_TOKENS=0`, in `--cwd` when one is given, under `timeout`, else `gtimeout`, else nothing. Environment prefixes such as `COMPASS_NESTED=1` stay with the caller: `COMPASS_NESTED=1 onlooker_llm_call …` exports them for the call.
* **Stdout is `.result` and nothing else,** and only when the outcome is `ok`. Every caller's existing parsing is unchanged: fences, first object, required keys.
* **Stderr gets one line on failure,** at most 200 characters: the CLI's first non-empty stderr line, otherwise the error `.result`, otherwise `no output (exit N)`. That is what compass, cartographer and scribe surface today.
* **Exit codes keep the distinctions the callers draw:** `0` ok, `124` timed out (also for 137, a SIGKILL after `timeout -k`), `1` failed, `2` skipped (no binary).
* **Outcome:** `skipped` when there is no binary. `timed_out` on rc 124/137. `failed` when rc ≠ 0, or `is_error` is true, or stdout is not the result JSON. `ok` otherwise. A response the caller then can't parse is still `ok` here: the call did what it was asked, and the plugin's own events already report the parse failure.
* **Times the call on the wall clock** with `_hook_health_now_ms` from the vendored `hook-health.sh` (EPOCHREALTIME, else perl). Every adopting plugin already vendors it. Its header measures perl at 6.9ms against python's 18.7ms.
* **Emits once per call** through the plugin's own emitter, passed as `--emit compass_emit_event` and so on. That reuses each plugin's session-id handling and substrate resolution instead of a second path to `onlooker-event.mjs`. With no `--emit`, nothing is emitted.
* **Emits detached,** with stdout and stderr closed: `( "$emit_fn" "$type" "$payload" ) >/dev/null 2>&1 &`. Every caller runs the wrapper inside `$(…)`. A background child holding that stdout open would make the substitution wait for `node`, and compass runs five of these in a PreToolUse hook. Tests have to wait for the event, not for the call (see "Tests await detached-event emission").
* **Runs on bash 3.2.** No associative arrays and no `${var,,}`, the same as the hooks.

What the call sites lose: about 15 lines each of binary lookup, temp-file handling for stderr, and the timeout branch. What they keep: prompt building, parsing, and their own outcome events.

## Event: one substrate family, split by outcome

**Recommendation: three substrate types under `onlooker.llm.*`, with the calling plugin in the envelope's `plugin` field.**

| Type | Role (`event-roles.ts`) | When |
|---|---|---|
| `onlooker.llm.completed` | `lifecycle` | `outcome: "ok"` |
| `onlooker.llm.failed` | `failed` | `outcome: "failed"` or `"timed_out"` |
| `onlooker.llm.skipped` | `skipped` | `outcome: "skipped"` |

This is your single type, split three ways because a role belongs to a type, not to a payload. A single `onlooker.llm.called` carrying `outcome: "failed"` would have to be `lifecycle`, and then the hosted feed, which reads the role from the type alone (ONL-191), could never show a failed call. That is the same mistake ONL-192 fixed in six other types: a failure reported under a name that doesn't say failure. Splitting keeps `outcome` in the payload, so a consumer that wants every call still reads one prefix.

The plugin goes in the envelope, not the payload. The envelope's `plugin` is already the emitting plugin (`ONLOOKER_PLUGIN_NAME`), as for `onlooker.artifact.ready`, which scribe emits. Repeating it in the payload means two values that can disagree. If you'd rather have it in the payload anyway, it is one enum.

**What each choice costs a consumer:**

| | One `onlooker.llm.*` family (recommended) | One type per plugin (`compass.llm.called`, …) |
|---|---|---|
| Spend per plugin | `select(.event_type \| startswith("onlooker.llm."))`, group by `.plugin` | A list of 10 types, ×3 if split by outcome, grown by every new plugin |
| A new plugin adopts the wrapper | No schema change, unless it needs a new `purpose` value | A schema release before its calls are counted, plus 3 bus-coverage entries |
| Schema | 3 types and one shared payload definition | Up to 30 types with identical payloads |
| `purpose` validation | One flat enum, so `intent_eval` from cartographer would validate | Per-plugin enums, which are tighter |
| The CLI's spend view (ONL-343) | One reader folds every plugin's calls into the session that started them | The same reader, but it needs the type list |

The flat enum's looseness is the only thing the per-plugin layout buys. A bats test that checks every literal `purpose` at a call site against its plugin catches the same mistake without the 30 types (see Tests).

**Payload** (identical for all three; numbers and enums only):

| Field | Type | Notes |
|---|---|---|
| `purpose` | enum, 15 values | The `purpose` column above |
| `outcome` | `ok` \| `failed` \| `timed_out` \| `skipped` | Constrained per type |
| `model` | string, pattern `^(claude-[a-z0-9.-]+\|mixed\|unknown)$` | The id, not prompt text. `unknown` when skipped or timed out with no requested model |
| `input`, `cache_write_5m`, `cache_write_1h`, `cache_read`, `output` | integer ≥ 0, or `null` | `null`, not 0, when the tokens are unknown (timed out, skipped, or JSON that didn't parse). A 0 would read as free |
| `turns` | integer ≥ 0 or `null` | `num_turns`. Matters for `--agent` judges |
| `duration_ms` | integer ≥ 0 | Wall time of the call |

Not in the payload: the prompt, the response, the nested session id, the error text, `total_cost_usd`. Cost is left out because `costBasis` is `"list"`, which is wrong for a subscription, and the API already prices tokens from its own table (`apps/api/src/pricing.ts`). The token names match the API's `session_usage` columns, so that table prices these too with no mapping.

## Schema pull request (onlooker `packages/schema`)

> **feat(events): register onlooker.llm.* for the cost of plugins' model calls :receipt:**
>
> **Why**
>
> Plugins start nested `claude -p` sessions with hooks disabled, so those sessions emit nothing and their tokens are never counted. The ecosystem is adding one wrapper that every call goes through. It emits one event per call, carrying the tokens by category and the outcome. Registering the types first lets envelope and payload validation accept them before any plugin emits.
>
> **What**
>
> * `src/event-types.ts`: `ONLOOKER_LLM_COMPLETED = "onlooker.llm.completed"`, `ONLOOKER_LLM_FAILED = "onlooker.llm.failed"`, `ONLOOKER_LLM_SKIPPED = "onlooker.llm.skipped"`, added to `ALL_EVENT_TYPES`.
> * `src/event-roles.ts`: `lifecycle`, `failed` and `skipped` respectively.
> * `schemas/event.v1.json`: the three types in the `event_type` enum.
> * `schemas/payload/plugins-ops.json`: one shared `$defs/llmCall` and a definition per type that sets `outcome`. `additionalProperties: false`. Required: `purpose`, `outcome`, `model`, `input`, `cache_write_5m`, `cache_write_1h`, `cache_read`, `output`, `turns`, `duration_ms`.
>   * `purpose`: `transcript_extract`, `claim_extract`, `contradiction_scan`, `stale_ref_scan`, `scope_collision_scan`, `intent_eval`, `brief_synthesis`, `memory_classify`, `lesson_transform`, `lesson_judge`, `intent_document`, `stop_judge`, `injection_eval`, `judge_spread_measure`, `pairwise_measure`.
>   * `outcome`: `const "ok"` on completed, `enum ["failed","timed_out"]` on failed, `const "skipped"` on skipped.
>   * `model`: string, `pattern ^(claude-[a-z0-9.-]+|mixed|unknown)$`.
>   * The token fields and `turns`: `type: ["integer","null"], minimum: 0`. `duration_ms`: integer, minimum 0.
> * `src/types.ts`: the payload interfaces.
> * `src/validate.test.ts`: one valid payload per type; rejects an extra property, a prompt-like `model`, a negative count, and `outcome: "failed"` under `completed`.
>
> Payloads carry counts and fixed values only. With `additionalProperties: false`, an event can't carry a prompt, a path or an error message.
>
> Refs ONL-<n>

The ecosystem side doesn't emit until a release with these types is published and installed. Until then the wrapper is written and tested with emission off.

## Tests

### `test/bats/nested-claude-runs-no-hooks.bats`

* **Scan the canonical copy too.** `_nested_claude_sites` and `_nested_claude_invocations` add `"${REPO_ROOT}"/scripts/lib` to the plugin paths. The existing flag, thinking and binary checks then read the wrapper itself. The vendored copies match it byte for byte (`shared-lib-vendoring.bats`), and they are under `plugins/*/scripts`, so they are checked too.
* **New: "no plugin builds its own claude -p".** Every site `_nested_claude_sites` finds must be inside an `onlooker-llm.sh`. That turns the guard from "every site has the flags" into "there is one site", so a new plugin can't add a second, hand-rolled one.
* **Rewrite "the guard finds the call sites".** It asserted that each of 8 plugins has a `-p` site. Now: each of the 10 adopting plugins vendors `scripts/lib/onlooker-llm.sh` and calls `onlooker_llm_call` at least once, so a guard that matches nothing still fails.
* **The `-ge 8` floors** in the thinking and binary tests still hold: 3 invocations (the `timeout` branches) × 10 vendored copies.
* **New: every call site's `purpose` is registered.** Grep the literal second argument of every `onlooker_llm_call` and check it against the installed `@onlooker-community/schema` payload enum. A purpose added in a plugin but not in the schema fails here, not in `test:bus`.

### The wrapper and each plugin

`test/bats/onlooker-llm.bats` stubs `claude` on `PATH`, with `CLAUDE_CODE_EXECPATH` unset (as `setup.bash` already does), and prints the JSON measured above. Cases:

* ok
* `is_error` with rc 1 (the 404 shape)
* rc 124 and rc 137
* non-JSON stdout
* no binary
* `--settings-extra` merges into the one `--settings`
* stdout is exactly `.result`
* the stderr line is capped at 200
* a stubbed `claude` that prints a JSON with no `cache_creation` split

The detached emission is awaited with the existing helper, and the rare branches (timed out, skipped) are driven so `test:bus` sees them.

One bats file per plugin, converted one plugin at a time. Each drives that plugin's real entry point with the stub and asserts its existing behavior plus one `onlooker.llm.*` event with its `purpose`.

## Vendoring

Add `onlooker-llm.sh` to `ON_DEMAND_LIBS` in `scripts/sync-shared-libs.sh`: ten plugins use it, and the other eight would carry a copy nobody sources.

On-demand libs are only refreshed where a copy already exists, and the script's header says adopting one "means copying it in by hand first". That conflicts with "never hand-copy". So add **`scripts/sync-shared-libs.sh --adopt <lib> <plugin>…`**: it checks the lib is in `ON_DEMAND_LIBS`, creates the copy from the canonical file, and stamps it like any other sync. The first copy then goes through the same script as every later one. `shared-lib-vendoring.bats` gains one case for `--adopt`, and already fails a plugin that sources a lib it hasn't vendored.

## docs/data-and-cost.md

Nothing new leaves the machine. The CLI sends the same prompt to the same provider, and `--output-format json` only changes what comes back. Additions:

* **Model calls:** a paragraph on the measured fixed cost per call (≈19.5k tokens of Claude Code's own context, $0.009 list on Haiku 4.5 for an empty prompt), and that each call now records its tokens.
* **The shared event log:** `onlooker.llm.*`, with token counts, model id, purpose, duration and outcome, never prompt or response text.

## Plan for Phase 2

1. The schema PR in onlooker. Wait for the release.
2. The wrapper, `--adopt`, `onlooker-llm.bats`, the guard changes, and the bus-coverage entries. Emission off until step 1 is installed.
3. Convert one plugin per commit, each with its bats file: compass, warden, scribe, assayer, archivist, counsel, cartographer, librarian (classifier, transform, then the jury, last, because of `--agent` and 4 turns), tribunal, echo.
4. `docs/data-and-cost.md`.
5. One real session per plugin, if safe. Compass and scribe fire on their own in this repo, and counsel and cartographer can be forced. Tribunal's Stop gate runs Opus and is off by default, so it gets a stub-only test unless you ask for a real run.

## Open questions

1. **The nested session id.** Passing `--session-id <uuid>` to the call would let a timed-out call's tokens be recovered later from its transcript, and let the CLI skip those transcripts if it ever scans all of them. It is an identifier, not content, but your rule says numbers and fixed values. Left out of v1 unless you say otherwise.
2. **`--no-session-persistence`.** Every nested call leaves a transcript on disk (226 in one week in ONL-115). Turning persistence off would stop that, but rules out recovering a timed-out call's tokens (question 1). Not changed here.
3. **Plugin in the payload too?** Recommended no, since it duplicates the envelope.
4. **The fixed cost per call.** Most of a short call is Claude Code's own system prompt and tools: 15.8k read plus 3.7k written of 19.5k. `--tools ""` or `--system-prompt` might cut it a lot. That is a behavior change per plugin, so it's a follow-up, but this event is what would measure it.
5. **`--agent` runs and the 5m/1h split.** For multi-turn runs, is `usage` the sum of `usage.iterations`? I believe so but haven't checked it with a 4-turn run. Phase 2 checks it before converting the jury.

## Implementation notes (Phase 2)

Approved 2026-12-17 with the recommended answers: three outcome types, no nested session id, persistence unchanged.

Where the code departs from the design above:

* **No shared `$defs/llmCall`.** The validator, `packages/schema/src/validate.ts`, compiles every key under a payload file's `$defs` as an event type, so a shared definition would register a type named `llmCall`. The three definitions are written out in full.
* **Emission waited for the schema.** It was built switched off, and was turned on once schema 3.17.0 (onlooker #399) was published and installed. `_ONLOOKER_LLM_EMIT=0` still switches it off. The real-emitter tests (assayer, archivist and tribunal end to end, plus compass's skipped case) emit all three types through validation, so all three are `expected` in `bus-coverage.json`.
* **Librarian gets an adapter.** `librarian_emit` takes the session id as its second argument, so `librarian_llm_emit <type> <payload>` supplies the classify worker's `$SESSION_ID`.
* **Echo recorded nothing at first.** Its measurement scripts called the wrapper with no `--emit`, because echo had had no emitter since ONL-103. A follow-up brought back `plugins/echo/scripts/lib/echo-events.sh`, which emits only `onlooker.llm.*` and finds its plugin root from its own path, since the scripts run by hand with `CLAUDE_PLUGIN_ROOT` unset.
* **scribe and counsel no longer clean up with a RETURN trap.** Under functrace (`set -T`, which bats sets), the trap fired as each function inside the wrapper returned, and deleted the prompt before claude read it. Each now removes its prompt file right after the call.
* **Test stubs.** About 40 test files stub `claude` with plain text. `stub_claude_json` in `test/helpers/setup.bash` wraps such a stub so it answers like the CLI under `--output-format json`.
* **The question 5 check is still open.** The jury is converted, but its stub returns one turn. A real 4-turn `--agent` run hasn't been made, so whether `usage` sums its iterations is unconfirmed.
