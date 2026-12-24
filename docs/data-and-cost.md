# Data and cost

What each Onlooker plugin writes to disk, what it sends to a model, and how often. Read this before installing a plugin, especially one that keeps transcript content or calls a model on every turn.

Everything here was read from the code and each plugin's `config.json`. The source column names the file to check when you want the detail, or when you suspect this page has fallen behind the code.

## The short version

- **No plugin sends anything to Onlooker.** No plugin posts to onlooker.dev or to any Onlooker service. The separate `onlooker` CLI does, and only from a machine you linked, when `onlooker sync` runs. By default, sync sends one summary per session: its start and end times, event counts by type and by hashed project key, how many prompts and compactions it had, and which plugins and versions ran. It never sends event payloads. Each extra kind of data has its own switch, off by default, and `onlooker status` lists them all. Plugin network traffic is model calls, historian's embedding host, and one `git ls-remote`. See [Other network traffic](#other-network-traffic).
- **Model calls go through your own Claude Code account**, as nested `claude -p` sessions. The content reaches the same provider your session already talks to. The cost is real, though: each call uses your plan or API usage.
- **Everything else stays on your machine**, under `$ONLOOKER_DIR`, which defaults to `~/.onlooker/`.
- **Several stores are never pruned**, such as lineage's change ledger and archivist's notes. The shared event log and hook timing log are rotated monthly and kept for 90 days. See [Retention](#retention).

## At a glance

| Plugin | Calls a model | Keeps transcript or file content on disk | Off switch for its model calls |
|--------|---------------|------------------------------------------|--------------------------------|
| ecosystem | No | Commands and prompt excerpts, secrets redacted, in the event log | — |
| archivist | Yes, on each compaction | Model-written summaries of the transcript | Disable the plugin |
| librarian | Yes, at session end | Summaries passed on from archivist | Disable the plugin |
| curator | No | No | — |
| historian | No (local embedder) | Yes, redacted transcript chunks | `historian.embedder.backend: "none"` |
| scribe | Yes, at stop | First prompt, intent documents | Disable the plugin |
| cartographer | Yes, daily and on `CLAUDE.md` edits | Excerpts of instruction files | Disable the plugin |
| tribunal | Only when you opt in or run `/tribunal` | Verdicts; `/tribunal` keeps actor output | `tribunal.stop_hook.enabled` (off by default) |
| echo | Only when you run its scripts | Measurement results | No hooks |
| assayer | Yes, at stop when you claim a result | Claims, and Bash commands (secrets redacted) in events | Disable the plugin |
| inspector | No | Lint output in events | — |
| compass | Yes, before writes | No | Disable the plugin |
| warden | Sometimes, on a weak threat match | A threat snippet while the gate is closed | `warden.escalation.enabled: false` |
| customs | No | No (secret kinds and hosts only) | — |
| governor | No | No (token estimates) | — |
| bursar | No | No (spend estimates) | — |
| lineage | No | Yes, the added content of every change. At session start, in the background and at most hourly, counts of how many of a change's lines are still on the default branch at least 7 days later (no paths or content in events) | `lineage.survival.enabled: false` stops the survival scan; disable the plugin to stop everything |
| counsel | Yes, weekly | No (event types and counts) | Disable the plugin |
| cue | No | The session's armed lessons: their text and trigger patterns | — |

"Disable the plugin" means there is no config key for it today. Use `/plugin` to turn the whole plugin off.

Tribunal's and assayer's outcomes, scores and claim counts leave your machine only if you run `onlooker quality on`. Their task ids, criterion names, claim text and feedback never do.

What each plugin's own model calls used leaves your machine only if you run `onlooker overhead on`. That means calls and token counts by plugin, purpose and model. The prompts, replies and error text never do.

## Model calls

Every nested call runs `claude -p` with hooks, MCP servers, setting sources and auto-memory turned off, so a nested session can't start more calls of its own. All default to Haiku 4.5 unless noted. Each model is configurable under the key shown.

Every call goes through one shared wrapper, `scripts/lib/onlooker-llm.sh`. It asks the CLI for JSON output, which carries the call's token counts, and keeps only the reply text. Nothing more is sent: the prompt is the same.

**A call costs more than its prompt.** Even with everything above turned off, each nested session still loads Claude Code's own system prompt and tool definitions. Measured on Claude Code 2.1.309, a 30-character prompt to Haiku 4.5 read 15,799 cached tokens and wrote 3,695 more to the cache: about $0.009 at list price before the prompt itself. Compass's 5 samples per check each pay that.

**Each call is recorded as an `onlooker.llm.*` event** (ONL-375). See [The shared event log](#the-shared-event-log). That includes echo's measurement scripts. They run by hand, outside any session, so their calls are recorded under session id `unknown`.

| Plugin | When | Calls per firing | What it sends | Model key | Source |
|--------|------|------------------|---------------|-----------|--------|
| archivist | `PreCompact`, manual or automatic | 1 | The last 60,000 bytes of the raw transcript, tool calls and results included. Not redacted. | `archivist.extraction.model` | `plugins/archivist/scripts/hooks/archivist-extract.sh` |
| librarian | `SessionEnd`, in the background, only when archivist wrote something new | 1 per new artifact to classify, plus 1 per artifact to turn into a lesson, within a 10-minute budget | The artifact's summary, detail and file list, plus up to 16,000 characters of your `MEMORY.md` index lines | `librarian.classifier.model`, `librarian.lesson_transform.model` | `plugins/librarian/scripts/lib/librarian-classify-worker.sh` |
| librarian (auto-jury) | Off by default (`librarian.lesson_auto.enabled`) | 2 per jury, at most 1 jury per scan | A lesson candidate | `librarian.lesson_auto.judge_model` | `plugins/librarian/scripts/lib/librarian-lesson-auto.sh` |
| scribe | `Stop`, in the background, once the session has 3+ turns and 5+ new turns since the last run | 1 | The first 40,000 characters of user and assistant text, with tool blocks dropped. Not redacted. | `scribe.evaluator.model` | `plugins/scribe/scripts/lib/scribe-extract.sh` |
| cartographer | `SessionStart` at most once per `audit_interval_hours` (24), and after every edit to a file named `CLAUDE.md` | Up to 3 | The full text of every `CLAUDE.md`, `AGENTS.md` and `.claude/rules/*.md` it finds, plus your global ones. No size cap. | `cartographer.extraction.model`, `cartographer.synthesis.model` | `plugins/cartographer/scripts/lib/cartographer-analyze.sh` |
| compass | `PreToolUse` on Write, Edit and MultiEdit, and on Bash commands that look like writes. At most 3 checks per turn, skipped during a 120-second cooldown per file | 5 in parallel, so up to 15 per turn | The tool, path, up to 800 characters of the latest assistant text, and up to 2,000 characters of what is being written or run. Your latest message only if `transcript.user_turn_chars_max` is above 0. | `compass.evaluator.model` | `plugins/compass/scripts/lib/compass-gate.sh` |
| assayer | `Stop`, when the final message contains a claim-like word ("pass", "fixed", "built") | 1 | The final assistant message, up to 6,000 characters. The commands it checks claims against stay local. | `assayer.evaluation.model` | `plugins/assayer/scripts/assayer-audit.sh` |
| counsel | `SessionStart`, in the background, when the project's brief is older than 7 days and the log has 10+ events. Also on `/counsel` | 1 | Event types, plugin names, timestamps and session IDs from the last 30 days, up to 60,000 characters. Payloads are dropped, so no prompts, commands or paths. The log is machine-wide, so one project's brief draws on every repo's events. | `counsel.evaluator.model` | `plugins/counsel/scripts/lib/counsel-reader.sh` |
| tribunal (Stop gate) | `Stop`, only with `tribunal.stop_hook.enabled: true`, and only when the session left edited files dirty | 1, on **Opus 4.7** | The last 30,000 bytes of the raw transcript, not redacted, plus a `git diff --stat` | `tribunal.judges.model` | `plugins/tribunal/scripts/hooks/tribunal-stop-gate.sh` |
| tribunal (`/tribunal`) | Only when you run it | Per round: 1 actor (Sonnet 4.6), 2 judges and 1 meta-judge (Opus 4.7). Up to 3 rounds, so up to 12 subagent runs | Your task and the work so far, as in-session subagents | agent frontmatter, `tribunal.judges.model` | `plugins/tribunal/skills/tribunal/SKILL.md` |
| echo | Only when you run `scripts/measure-*.sh` by hand | 10+ per file measured | The whole file being measured | `echo.evaluation.model` | `plugins/echo/scripts/measure-judge-spread.sh` |
| warden | `PostToolUse` on `WebFetch` and `Read`, only when the result gets a weak pattern match. Clean content and strong matches never reach the model | 3 in parallel (`warden.escalation.n`) | Up to 20,000 characters of the fetched page or file, with control characters and delimiter tags stripped. Secrets are not redacted. | `warden.escalation.model` | `plugins/warden/scripts/lib/warden-evaluator.sh` |

### Warden

Until warden 0.8.10, warden called the Anthropic API directly with `curl` and the `ANTHROPIC_API_KEY` environment variable. That billed whoever owned the key, and on stock macOS every response was dropped ([ONL-347](https://linear.app/onlooker/issue/ONL-347)). It now uses `claude -p` like every other plugin, and it reads no key.

What warden sends is untrusted by definition: the page or file it suspects of carrying an injection. `warden.escalation.enabled: false` turns escalation off. Warden then relies on its pattern scan alone.

## What's stored

### The shared event log

Every plugin writes events to `logs/onlooker-events.jsonl` through the ecosystem plugin. Know what's in it:

- **Bash commands**, with the working directory and exit code.
- **The kinds of each Bash command**: whether the line ran a test, lint, typecheck, build or install, or something else. Decided on your machine from the command text alone, with no model call, and never from the command's output. `shell_kinds.enabled: false` leaves the field off.
- **WebFetch URLs.**
- **The first 200 characters of each prompt**, with newlines collapsed.
- **File paths, line ranges and sizes** for reads and writes. **Never file contents.**
- Subagent descriptions, skill arguments, and the names of memory files that were recalled.
- A random `machine_id` stored on your machine, stamped on every event.

Some plugins add more: assayer's contradiction events include a Bash command and 240 characters of its output, and inspector's failure events include up to 4,096 bytes of lint output.

cue's events carry ids and counts only, never a path, a command or a lesson's text. `cue.lesson.shown` names the lesson shown and the trigger that matched. `cue.window.closed` counts the next 20 Edit, Write, MultiEdit, NotebookEdit and Bash calls after a showing: how many matched the lesson's triggers again, how many of those failed, and how many failed in all. `cue.window.enabled: false` stops the counting. As with every event, `onlooker sync` sends only how many of each type a session had.

Plugins that call a model add one `onlooker.llm.completed`, `onlooker.llm.failed` or `onlooker.llm.skipped` event per call. Each carries the purpose of the call, the model id, token counts by category (input, cache writes at 5 minutes and 1 hour, cache reads, output), the number of turns, the duration and the outcome. **Never the prompt, the reply or an error message**, which the schema enforces.

`onlooker sync` reads this log to build its session summaries. It counts events and never sends one. Only the opt-in switches make it open payloads. For example, with `onlooker quality on` it reads four event types:

- `tribunal.session.start`, for its threshold only, matched to a run on your machine
- `tribunal.session.complete`
- `tribunal.gate.blocked`
- `assayer.audit.complete`

It sends counts for each session:

- tribunal runs by outcome
- scores, rounded into tenths
- iterations
- the threshold, in thousandths
- blocks by reason
- assayer audits by verdict, and claim counts

With `onlooker overhead on`, it reads the three `onlooker.llm.*` events. Each session then sends:

- how many calls each plugin made, for which purpose, with which model
- how those calls ended: completed, failed, timed out or never started
- their token counts

It never reads their duration. These calls run with hooks off, so their own sessions never reach the log, and no session's token usage includes them.

**Secrets are redacted before an event is written.** Every string in every event's payload is checked against the same pattern table lineage, historian and customs use, and a match becomes `[REDACTED:secret]`:

- AWS access key IDs, GitHub tokens, Anthropic and OpenAI keys, and `Bearer` tokens.
- The value of any `NAME=value` or `"name": "value"` pair whose name contains `KEY`, `SECRET`, `TOKEN`, `PASSWORD` or `PASSWD`. The name is kept. This errs toward redacting: `max_tokens=192` loses its value too.

An event that had something replaced carries `redacted: true`. The same events go to `session-history/<session>.jsonl`, redacted the same way.

What the patterns miss: a secret with no recognizable shape whose only clue is the name of the field it sits in, such as a random string under an `api_key` key in a JSON payload. Field names are not checked.

If the pattern table is missing, the event is dropped rather than written unredacted ([ADR-007](adr/007-secret-redaction-fails-closed.md)).

**Events written before redaction keep their secrets** until you scrub them. Close every Claude Code session first: a session that appends while the scrub rewrites a file can lose that line. Then, from the ecosystem plugin's directory:

```bash
node scripts/onlooker-scrub-secrets.mjs           # dry run: reports what would change
node scripts/onlooker-scrub-secrets.mjs --apply   # rewrites the log and session history
```

The scrub covers `logs/onlooker-events.jsonl` and `session-history/`, and running it twice changes nothing the second time. It doesn't read the monthly `.jsonl.gz` files the log is rotated into (see [Retention](#retention)); rotation runs the same redaction on every line it moves into one. It can't reach copies of those files made before it ran, such as backups or synced folders.

Source: `scripts/lib/onlooker-event.mjs`, `scripts/lib/onlooker-redact.mjs`, `scripts/lib/onlooker-secret-patterns.json`, `scripts/lib/turn-tracker.sh`, `scripts/onlooker-scrub-secrets.mjs`.

### Per-plugin stores

All paths are under `$ONLOOKER_DIR`. `<key>` is the project key derived from your git remote.

| Plugin | Where | What |
|--------|-------|------|
| ecosystem | `logs/`, `session-history/`, `session-trackers/` | The event log, hook timing records, and a per-session copy of each session's events |
| archivist | `archivist/<key>/` | Decisions, dead ends and open questions as written by the model; git commit messages and changed-file lists |
| librarian | `librarian/<key>/` | Memory proposals and lesson candidates. Writes to your Claude Code memory directory only when you accept a proposal in `/librarian`. |
| curator | `curator/<key>/` | Findings: memory file names and short matched phrases |
| historian | `historian/<key>/sessions/` | Chunks of user and assistant text with tool calls dropped, secrets replaced with `[REDACTED:secret]`, and an embedding for each |
| scribe | `scribe/sessions/`, `scribe/<key>/` | Your first prompt in a session (up to 1,000 characters) and the intent document for each session. Copied into the repo's `docs/decisions/` only if `scribe.output.mirror_to_project` is true. |
| cartographer | `cartographer/<key>/` | Findings, including excerpts from your instruction files |
| tribunal | `tribunal/<key>/` | Verdicts; for `/tribunal`, each round's actor output, verbatim |
| echo | `echo/` | Samples and statistics from manual measurement runs |
| assayer | `assayer/<key>/` | The claims it checked and their verdicts |
| inspector | `inspector/baselines/` | File paths and git blob hashes, not contents |
| compass | `compass/sessions/` | Check counts, cooldowns and circuit-breaker state |
| warden | `warden/sessions/<sid>/` | While the gate is closed: the source, the matched pattern and a snippet of up to 240 characters. Removed by `/warden clear`. |
| customs | — | Events only: which kind of secret and which hosts, never the secret itself |
| governor | `governance/ledgers/` | Estimated tokens and cost per subagent spawn |
| bursar | `bursar/projects/<key>/`, `bursar/sessions/` | Estimated spend per session, taken from governor |
| lineage | `lineage/<key>/changes.jsonl`, `lineage/<key>/survival.json` | For every change: the added content (secrets redacted, up to 4,000 characters per snippet), the path, and the session and transcript it came from. `survival.json` holds the survival scan's watermark and the ids of changes waiting to land |
| counsel | `counsel/<key>/briefs/` | The weekly briefs |
| cue | `cue/<session_id>/` | The armed playbook (lesson text and trigger patterns), a marker per lesson shown, and per shown lesson one character for each later hooked call: whether it matched again and whether it failed. No paths, commands or file content |

Historian's and lineage's secret redaction both use the shared pattern list in `scripts/lib/onlooker-secret-patterns.sh`. It catches known secret formats, not everything sensitive. Add `[historian:skip]` to a message to keep historian from indexing it.

### Retention

The ecosystem plugin's storage cleanup runs at session end, at most once a day (`storage_gc.enabled`, `storage_gc.retention_days`). It deletes only what's on its list:

| Store | Kept for |
|-------|----------|
| `session-trackers/`, `lineage-baselines/` | 48 hours |
| `session-history/`, `scribe/sessions/`, `bursar/sessions/`, `compass/sessions/` | 90 days (`storage_gc.retention_days`) |
| `logs/onlooker-events.jsonl`, `logs/hook-health.jsonl` | Rotated into one gzip file per month; each month is deleted 90 days after it ends (`storage_gc.logs_retention_days`) |
| `historian/<key>/sessions/` | 365 days (`historian.indexing.retention_days`), applied by historian itself |
| `cue/<session_id>/` | 7 days (`cue.retention_days`), applied by cue itself at session start |
| Everything else, including `lineage/`, `archivist/`, `librarian/`, `tribunal/`, `counsel/`, `governance/` and `bursar/projects/` | Forever |

Once a live log holds a past month, the cleanup splits it by month into files such as `logs/onlooker-events.2026-11.jsonl.gz`, and new lines start a fresh live file. Plugins that read history (counsel, bursar, the plugin-liveness check) read the monthly files too. If you read the logs yourself, use `gzip -dc` on the monthly files, or source `scripts/lib/log-segments.sh` and call `onlooker_log_cat <live-log> [days]`.

Lowering `storage_gc.logs_retention_days` below 90 shortens the history bursar can recover for a session whose end it missed. Below 30, counsel's weekly brief loses part of its 30-day window.

For the stores that are kept forever, delete or archive files under `$ONLOOKER_DIR` yourself when you want them gone. Plugins recreate what they need.

Source: `scripts/onlooker-store-prune.mjs`, `scripts/lib/onlooker-log-rotate.mjs`, `scripts/lib/log-segments.sh`, `scripts/hooks/storage-gc.sh`.

## Other network traffic

| What | When | Off switch |
|------|------|-----------|
| ecosystem runs `git ls-remote` against the marketplace's origin to see whether your installed plugins are current | In the background at session start, at most every 6 hours (`plugin_currency.probe_ttl_hours`) | `plugin_currency.enabled: false` |
| historian sends text to its embedding host, `http://127.0.0.1:11434` (a local Ollama) by default. At session end it sends redacted transcript chunks. On each prompt of 60+ characters it sends **the raw prompt, not redacted**, up to 6,000 characters (at most 5 times a session, 60 seconds apart) | Session end and prompt submit | `historian.embedder.backend: "none"` or `historian.retrieval.enabled: false`. If you point `historian.embedder.ollama.host` at another machine, this text goes there. |
| librarian runs `onlooker sync` in the background, which sends approved lessons and the session summaries in the next row | Only if `librarian.lesson_sync.auto` is true (off by default), at most hourly | Leave `lesson_sync.auto` off |
| The `onlooker` CLI sends session summaries to onlooker.dev. By default these are times, event counts by type and by hashed project key, prompt and compaction counts, and plugin names and versions. If you turned them on, they also carry project names, session titles, token usage, tool names, git context, run times, quality counts, and plugin model-call counts. | When `onlooker sync` runs on a machine you linked, by hand or from librarian | Don't link the machine. Each opt-in has its own `off` (`onlooker status` lists them), and `onlooker plugin-timing off`, `onlooker quality off` and `onlooker overhead off` also delete what they had sent. |

Schemas are never fetched at runtime. Event validation is local, and only runs when `ONLOOKER_VALIDATE=1` is set.

## Turning things down

Config keys go in `settings.json` under the plugin's name. See [Configuration](../README.md#configuration).

- **Fewest model calls:** leave tribunal's Stop gate off (the default), set `warden.escalation.enabled: false`, and don't install compass, cartographer, scribe, archivist, librarian, assayer or counsel. None of those seven has a key that stops its calls today.
- **Less sent per call:** `compass.context_chars_max` and `compass.transcript.prior_turn_chars_max` (a Bash command is still sent at 0, since it is the thing being judged), `archivist.extraction.transcript_tail_chars`, `scribe.capture.transcript_chars_max`, `assayer.final_message_chars`, `warden.scan.max_content_chars`.
- **Fewer calls:** raise `cartographer.audit_interval_hours` or `counsel.synthesis_interval_days`, and lower `compass.max_checks_per_turn`.
- **Less on disk:** lower `storage_gc.retention_days`, `storage_gc.logs_retention_days` and `historian.indexing.retention_days`, set `lineage.max_snippet_chars`, and set `warden.scan.store_snippet` to false.
- **Less sent to Onlooker:** leave the `onlooker` CLI's opt-in switches off (the default), such as `onlooker plugin-timing`, `onlooker quality` and `onlooker overhead`. Turning any of those three off deletes what it had sent from that machine.
