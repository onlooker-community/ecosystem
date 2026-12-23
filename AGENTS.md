# Agent Instructions

This project uses **bd** (beads) for issue tracking. Run `bd prime` for full workflow context.

> **Architecture in one line:** Issues live in a local Dolt database
> (`.beads/dolt/`); cross-machine sync uses `bd dolt push/pull` (a
> git-compatible protocol), stored under `refs/dolt/data` on your git
> remote — separate from `refs/heads/*` where your code lives.
> `.beads/issues.jsonl` is a passive export, not the wire protocol.
>
> See [SYNC_CONCEPTS.md](https://github.com/gastownhall/beads/blob/main/docs/SYNC_CONCEPTS.md)
> for the one-screen overview and anti-patterns (don't treat JSONL as the
> source of truth; don't `bd import` during normal operation; don't
> reach for third-party Dolt hosting before trying the default).

## Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work atomically
bd close <id>         # Complete work
bd dolt push          # Push beads data to remote
```

## Non-Interactive Shell Commands

**ALWAYS use non-interactive flags** with file operations to avoid hanging on confirmation prompts.

Shell commands like `cp`, `mv`, and `rm` may be aliased to include `-i` (interactive) mode on some systems, causing the agent to hang indefinitely waiting for y/n input.

**Use these forms instead:**
```bash
# Force overwrite without prompting
cp -f source dest           # NOT: cp source dest
mv -f source dest           # NOT: mv source dest
rm -f file                  # NOT: rm file

# For recursive operations
rm -rf directory            # NOT: rm -r directory
cp -rf source dest          # NOT: cp -r source dest
```

**Other commands that may prompt:**
- `scp` - use `-o BatchMode=yes` for non-interactive
- `ssh` - use `-o BatchMode=yes` to fail instead of prompting
- `apt-get` - use `-y` flag
- `brew` - use `HOMEBREW_NO_AUTO_UPDATE=1` env var

<!-- Everything between the mirror-of-claude-md markers is a copy of CLAUDE.md
     after its title. Claude Code reads CLAUDE.md; Codex and several other
     tools read this file, so a convention changes in CLAUDE.md first and is
     copied here. `npm run lint:agents-mirror` fails CI when the copy differs.
     The generated Beads block inside is this file's own: `bd setup` writes
     it per file, so the check compares its position, not its text. -->

<!-- mirror-of-claude-md:start -->

## Repository layout

```
ecosystem/                    ← substrate plugin (always-on observability)
  hooks/                      ← session, tool, and prompt hooks
  scripts/lib/                ← shared bash helpers and the canonical event emitter
  skills/                     ← user-invocable slash commands
  config.json                 ← ecosystem defaults

plugins/
  archivist/                  ← session memory across context truncation
  bursar/                     ← multi-session, per-project budget rollup (governor's cross-session view)
  cartographer/               ← instruction-file auditor (CLAUDE.md, AGENTS.md, rules/)
  compass/                    ← pre-write alignment gate (design phase)
  echo/                       ← prompt-change regression detection
  governor/                   ← resource governance and budget enforcement
  inspector/                  ← per-edit lint and typecheck gate
  lineage/                    ← per-change provenance ("why does this line exist?")
  tribunal/                   ← multi-agent quality gate (Actor → Jury → Meta-Judge → Gate)

docs/
  architecture.md             ← how plugins compose and share the event bus
  adr/                        ← ecosystem-level architectural decisions

scripts/lib/onlooker-event.mjs  ← canonical event builder; all plugins route through this
~/.onlooker/                    ← shared runtime storage (logs, plugin artifacts)
```

## Plugin map

| Plugin | Hook surface | When it fires |
|--------|-------------|---------------|
| ecosystem | SessionStart/End, PreToolUse, PostToolUse, PostToolUseFailure, UserPromptSubmit, UserPromptExpansion, PreCompact, PostCompact, TaskCreated, TaskCompleted, WorktreeCreate, WorktreeRemove | Always — substrate |
| archivist | PreCompact, SessionStart | Extracts decisions/dead-ends on compaction; reinjects at next SessionStart |
| cartographer | SessionStart, PostToolUse (Write, Edit, MultiEdit) | Audits instruction files on session start and after instruction-file writes |
| compass | PreToolUse (Write, Edit, MultiEdit, Bash) | Before any write — alignment check |
| echo | None | A manual measurement harness: `scripts/measure-*.sh` checks whether an LLM judge tells prompt-shaped files apart more reliably than it agrees with itself. Ships no hooks; its Stop gate was retired as measured-ineffective in ONL-103 |
| governor | SessionStart, PreToolUse (Task), PostToolUse (Task), Stop | Budget gates on subagent spawns; tracks spend per session |
| tribunal | Stop + skill invocation | Post-task quality gate; also invokable via `/tribunal` |
| warden | PostToolUse (WebFetch, Read), PreToolUse (Write, Edit, MultiEdit, Bash), SessionStart + skill invocation | Scans ingested content for injection; closes a content gate that blocks write-class tools until cleared via `/warden` |
| assayer | Stop | Verifies the agent's final-message claims against actual command results in the transcript; advisory |
| bursar | SessionStart, SessionEnd | Rolls each session's spend into a per-project ledger on SessionEnd; surfaces "this project burned $X this week" at SessionStart. Governor is per-session; bursar is the cross-session rollup |
| lineage | PostToolUse (Edit, Write, MultiEdit, Bash), SessionStart + skill invocation | Records per-change provenance (session_id/turn + redacted, size-capped snippets) into a per-project ledger; `/lineage <file>:<line>` answers "why does this line exist?" by joining records to historian transcripts to recover prompt context. At SessionStart a detached worker measures, once per change, how many of its added lines are still on the default branch after 7 days (`lineage.survival.*`) |
| inspector | PostToolUse (Write, Edit, MultiEdit, Bash) | Per-edit verification: runs the project's configured lint + typecheck commands on just the touched file, or on the files a Bash command changed, and emits `inspector.check.*` / `inspector.run.completed`. Surfaces issues to the agent for the next turn. Cheaper than the planned proctor (which runs the full project verify at Stop); complements assayer (which catches claims the agent makes without running anything) |
| librarian | SessionEnd, SessionStart + skill invocation | Consolidation layer between archivist's per-session artifacts and the user's durable typed memory store. At SessionEnd, decides which decisions/dead-ends deserve to outlive the session, classifies them into user/feedback/project/reference, and queues them as proposals; at SessionStart, surfaces a one-line pointer to the queue. Propose-only (its ADR-001) — auto-promotion is opt-in. Also owns the lesson-promotion pipeline under `lessons/`, walked via `/librarian lessons` |
| cue | SessionStart, PostToolUse (Edit, Write, MultiEdit, NotebookEdit, Bash) | Arms the session with the lessons whose triggers could fire (`onlooker playbook --json --armed`, run by a detached worker) and stores them under `$ONLOOKER_DIR/cue/<session_id>/armed.json`. After a tool call that matches a trigger, shows the lesson as context once per session. Fails soft when the `onlooker` CLI is missing |
| historian | SessionEnd, UserPromptSubmit | Episodic memory. Chunks and sanitizes the transcript at SessionEnd into `$ONLOOKER_DIR/historian/<project-key>/sessions/`; on UserPromptSubmit, embeds the prompt and retrieves similar past chunks. Lineage joins these transcripts to recover the prompt context behind a change |
| counsel | SessionStart + skill invocation | Weekly synthesis across every plugin's event log. When the last brief is stale, SessionStart starts a detached refresh and does not wait; the new brief is injected once, at the next session start. `/counsel` on demand |
| curator | SessionStart | Maintenance for the typed auto-memory store. Runs four cheap heuristic checks (date_decayed, path_broken, broken_index, orphaned_memory) inside a wall-clock budget and surfaces findings as a one-line pointer. Never edits the memory store directly. The `/curator review` walkthrough and the LLM contradiction sweep are both deferred — see the plugin's README |
| scribe | SessionStart, UserPromptSubmit, Stop | Intent documentation from agent activity: captures why changes were made — problem context, decisions, tradeoffs — and distills them into readable artifacts at session end |

Plugins communicate by emitting events to the JSONL log — they do not call each other directly. All plugins depend on the ecosystem substrate; no plugin depends on another plugin directly.

## Compass plugin (design phase)

Compass is the pre-write alignment gate. `plugins/compass/docs/design.md` is the design record, not a statement of what exists. The rollout plan put it in wave 4, last and one gate at a time, because it is the most behaviorally aggressive plugin in the set. It is **enabled** on the dogfood machine at user scope ahead of that wave, deliberately, so its false blocks show up in real sessions; `ecosystem-449` records them. A block offers three ways on: type `compass: proceed` to override it, give the context it asked for, or type `compass: cancel`.

**What it does:** Fires on `PreToolUse` for write-class tools. Samples N=5 parallel Haiku evaluators to score intent clarity. Blocks when `confidence < 0.65 OR stddev > 0.20` and surfaces a clarification prompt.

**Critical architectural decision (ADR-001):** The evaluator must see the **prior assistant turn** alongside the current context — not the current context alone. Evaluating a reply in isolation produces a systematic false-positive class: a user answering an agent's enumerated question ("the internal one") looks ambiguous without the question that prompted it.

The pipeline is:

```
Trigger Gate → Transcript Reader → Symbolic Skip Layer → Sanitizer → N=5 Evaluators → Gate
```

- **Transcript reader** resolves `prior_assistant_turn` from `transcript_path` in the hook JSON payload (same field tribunal-stop-gate.sh reads). Reads one turn back from that file (already committed before `PreToolUse` fires — no timing-skew risk). If `transcript_path` is absent or unreadable, proceeds with an empty prior turn.
- **Symbolic skip layer** short-circuits to `confident` when the prior turn is an enumerated question and the current context is an option reference, without an LLM call. Controlled by `skip_patterns.reply_to_question.enabled` (default `true`).
- **Evaluator prompt** uses a structured pair: `<prior_assistant_turn>` and `<context_excerpt>` as separate XML-delimited slots. The convergence question is: *"Given the prior assistant turn as context, would two independent readers converge on the same interpretation of this write?"*

See `plugins/compass/docs/adr/001-evaluate-prompts-in-context.md` for the full decision record.

## Adding a new plugin

1. Create `plugins/<name>/` with `.claude-plugin/plugin.json`, `config.json`, `hooks/hooks.json`.
2. Use `scripts/lib/onlooker-event.mjs` for all event emission — never write directly to the JSONL log.
3. Store runtime artifacts under `${ONLOOKER_DIR:-$HOME/.onlooker}/<name>/<project-key>/`. Always use `$ONLOOKER_DIR` — never hardcode `~/.onlooker` — so the test suite's isolated temp home is respected.
4. Derive the project key via `onlooker_project_key` from the vendored `onlooker-project-key.sh` — first 12 hex chars of SHA256(`remote:<origin-url>`), falling back to SHA256(`root:<repo-root>`) for repos without a remote, and **empty** when neither resolves. Use `onlooker_project_resolve` instead when you also need the derivation basis; it exports `ONLOOKER_PROJECT_KEY` and `ONLOOKER_PROJECT_BASIS` in one git pass. The canonical copy is `scripts/lib/onlooker-project-key.sh` and it is in `ON_DEMAND_LIBS`, so vendor it with `scripts/sync-shared-libs.sh` — never hand-roll a per-plugin variant. Thirteen hand-maintained copies drifted into seven distinct implementations, two of which returned a 12-hex key for a directory that was not a git repo at all; `shared-lib-vendoring.bats` now keeps every copy byte-identical.
5. Register event types in `@onlooker-community/schema` before emitting them. The runtime emitter is dependency-free and **fails open**: it validates only when `ONLOOKER_VALIDATE=1` is set — `test:bats` and `test:schema` both set it — and emits unconditionally otherwise. Do not assume an installed plugin skips validation because it lacks `node_modules`: it ships one (the install runs `npm install`), so resolvability was never a proxy for "this is a dev run", and gating on it cost ~73ms of `ajv` load on every event in production. Schema drift is caught in CI against the published schemas at `schema.onlooker.dev`. See [ADR-005](docs/adr/005-runtime-emitter-fails-open.md).
6. Triage every new event type into `test/bus-coverage.json` — `expected` when
   a test drives the branch that emits it, `excluded` with a reason when not.
   `npm run test:bus` fails on any registered type that appears in neither list.
7. Fail-soft when `~/.onlooker/` is absent — plugins must not block a session they were not invited to.
8. In `plugins/<name>/scripts/lib/<name>-config.sh`, source the **vendored** `config-loader.sh` that
   sits beside it, resolved from the file's own `${BASH_SOURCE[0]}`. Never from a caller-supplied
   `$PLUGIN_ROOT`, and never through a path that climbs to the repo root — both mistakes end the same
   way, with every accessor undefined while the script still exits 0, so config silently falls back to
   shipped defaults. `$PLUGIN_ROOT` is read at source time from whatever scope did the sourcing, so a
   sub-shell inheriting `CLAUDE_PLUGIN_ROOT` but not `PLUGIN_ROOT` loses it. A repo-root path resolves
   in this checkout and nowhere else: an installed plugin publishes rooted at `plugins/<name>` and has
   no ecosystem tree above it. Edit the canonical `scripts/lib/config-loader.sh`, then run
   `scripts/sync-shared-libs.sh` to propagate it. `test/bats/config-lib-self-locating.bats` enforces
   all of this across every plugin, including from a copied-out standalone tree. `hook-health.sh` and
   `substrate-resolve.sh` are vendored the same way and for the same reason, propagated by the same
   script and guarded by `test/bats/shared-lib-vendoring.bats` — which reads the list straight out of
   `sync-shared-libs.sh`, so a lib added to `SHARED_LIBS` is guarded automatically.
   To find the substrate, call `onlooker_resolve_substrate "$PLUGIN_ROOT"` rather than writing a glob.
   Fourteen hooks each hand-rolled that lookup and all fourteen were wrong the same two ways —
   resolving to `<v>/scripts` instead of `<v>` so nothing was ever sourced, and taking the
   lexically-first cached ecosystem (`0.33.1`) instead of the newest ([ADR-005](docs/adr/005-runtime-emitter-fails-open.md)-era
   `0.49.x`). Both failures are silent: a hook that sources no substrate exports no
   `ONLOOKER_EVENTS_LOG` and reports nothing about it. See ecosystem-449.36 and ecosystem-449.35.
9. In the hook script itself, source the vendored `hook-health.sh` and call
   `hook_health_register "<hook-filename-without-.sh>"` near the top of the script, before any real
   work happens. Once stdin has been read, call `hook_health_context "$INPUT"` so the record picks up
   `session_id`, `tool_name`, and `hook_event`. Skip either step and the hook is invisible to latency
   measurement — it silently reports nothing to `hook-health.jsonl`, with no error and no test failure
   to flag it. `test/bats/hook-health.bats` enforces that every hook under `plugins/*/scripts/hooks/*.sh`
   calls `hook_health_register`.
10. Once a hook has registered, every path out of it must go through `hook_health_exit` rather
    than a bare `exit`. The EXIT trap cannot tell an exit the hook chose from a kill: when a
    signal terminates the shell bash still runs the trap, but `$?` there is the last *completed*
    command's status — typically a successful `jq` — so a killed hook recorded `success`. That is
    how librarian ran up 624 consecutive `status=success` records while being killed at the 1500ms
    SessionEnd deadline on nearly every session. `BASH_COMMAND` cannot separate them either: a hook
    that fell off its own end reports the last command, exactly like an interrupted one. So an
    unmarked exit now records `terminated`, and `hook_health_exit` is what marks it.
    The one exception is the `*_NESTED` re-entry guard: it runs *before* `hook-health.sh` is
    sourced, where `hook_health_exit` is undefined and would exit 127 instead of 0. Those stay a
    plain `exit`, and a guard that returns before registering is not a measured run anyway.
    SIGKILL runs no trap at all, so it is covered separately by the start breadcrumb
    `hook_health_register` writes — a breadcrumb whose `run_id` never appears on a terminal record
    is a run that was killed outright. `test/bats/hook-health.bats` enforces the no-bare-`exit`
    rule; see ecosystem-449.66.

## Development

```bash
mise install          # installs all tools declared in mise.toml
npm ci
npm test              # bats + schema validation
npm run test:ci       # shellcheck + bats + schema + lint
```

Tests use an isolated temp home; nothing writes to your real `~/.onlooker/`.

## Git workflow

**Always open a PR — never push directly to `main`.** Even though bypass rights allow direct pushes, this repo uses release-please for automated changelogs and versioning, so every change must travel through a PR to be picked up correctly. CI also runs on PRs before merge, catching failures before they land.

Workflow:
1. Create a feature branch: `git switch -c <type>/<short-description>`
2. Commit using `/commit`
3. Push the branch and open a PR using `/git-workflow:pr`
4. Wait for CI to pass before merging

## Conventions

- All hooks are bash scripts. No Python, no Node entry points in hook scripts (they may shell out to `node` for event emission or heavy lifting).
- Hook scripts source shared helpers from `scripts/lib/` (or the plugin's own `scripts/lib/`).
- A SKILL.md shell block spells the plugin root exactly `${CLAUDE_PLUGIN_ROOT}`, and tells the agent to run it inside `bash <<'ONLOOKER_SKILL'`. The variable is not exported to the Bash tool and no other spelling is substituted, the tool shell may be zsh, and it keeps no functions between calls. Setup also exports `CLAUDE_SESSION_ID="${CLAUDE_SESSION_ID}"`, because that variable reaches the Bash tool the same way and the libs read it from the environment. `test/bats/skill-blocks-run-under-bash.bats` enforces this (ONL-230, ONL-233). Every plugin function a block or a prose command calls must come from a lib that block or Setup sources: a missing one fails silently under `set -uo pipefail`, and `test/bats/skill-blocks-source-what-they-call.bats` enforces it (ONL-151).
- Every `claude -p` a plugin starts passes `--settings '{"disableAllHooks":true}'` on the line that builds its arguments. A nested session otherwise runs every installed plugin's hooks, which start model calls of their own: in ONL-115's measured run that was 59–66% of the spend, and each plugin's `*_NESTED` guard only stops it re-entering itself. `test/bats/nested-claude-runs-no-hooks.bats` fails on a call site without it (ONL-195).
- Event types follow `<plugin>.<noun>.<verb>` — e.g. `compass.check.skipped`, `tribunal.gate.blocked`.
- ULIDs everywhere for IDs (not UUIDs). Each plugin ships its own `*_ulid` helper (e.g. `archivist-ulid.sh`, `tribunal-ulid.sh`); there is no shared ecosystem helper. Copy `plugins/tribunal/scripts/lib/tribunal-ulid.sh` as a starting point and rename the function prefix.
- Config defaults live in `config.json`. User overrides go in `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json` (global) or `.claude/settings.json` (per-project) under the plugin's namespace key (e.g. `"compass"`, `"tribunal"`). See ADR-004.
- `AGENTS.md` carries a copy of this file, between its `mirror-of-claude-md` markers, for Codex and the other tools that read it. Edit this file, then copy the change there; `npm run lint:agents-mirror` fails CI when the two differ (ONL-155).

<!-- Every `bd`-generated block is fenced by markdownlint-disable/enable pairs.
     `bd setup` rewrites whatever sits between BEGIN and END verbatim, so any
     fix `npm run lint` applies inside a block is undone the next time anyone
     regenerates it. CI runs `lint:check`, which reports but never rewrites, so
     the churn lands as a red build unrelated to whatever that person was doing.
     The pairs sit *outside* the markers so `bd` does not clobber them.
     MD012 (consecutive blank lines), MD024 (duplicate headings) and MD034
     (bare URLs) are the rules the generated text trips. See ecosystem-55g.
     scripts/lint/check-managed-blocks.mjs enforces that every block is fenced. -->
## Issue tracking: Linear is the source of truth

Linear holds **what** the work is, **why** it matters and **where it stands**.
beads holds the **plan** for doing it. The managed Beads sections below describe
how to run `bd`; read them through this section. Where they say to use `bd` for
all task tracking, that now means task-level planning, not the backlog itself.

- Work items live in Linear, team `ONL` (<https://linear.app/onlooker>), which
  covers this repo, `onlooker` and `schema` together. A bead is the local plan
  for one Linear issue, linked by `external_ref`.
- Start work with `bd linear pull ONL-123`, then `bd create --parent <bead-id>`
  for the steps. Name the branch after the issue (`meagan/onl-123-short-name`)
  so the PR links itself.
- Found something that outlives the current task? First check whether it fits
  an existing issue, and add it there if so. Otherwise **file it in Linear**,
  not as a new top-level bead. If it's just the next step of this task, it's a
  child bead.
- **The workspace is on Linear's free plan: 250 non-archived issues, and closed
  issues count until they auto-archive a month later.** File an issue for work
  that is about to start, not for an idea. Ideas, backlogs and candidate lists
  go in a document on the relevant Linear project, as the Blog project's "Post
  backlog" does. If `save_issue` fails with the issue-limit error, stop filing,
  put the content in a project document, and say so. The MCP can't delete
  issues, and canceling one doesn't free its slot.
- **A bead's description mirrors its Linear issue and a pull overwrites it.**
  Measurements, `file:line` references and ruled-out theories go in notes:
  `bd update <id> --append-notes "..."`.
- **Never run a bare `bd linear sync` or `bd linear push`.** Push would create
  Linear issues out of local beads, including closed ones. Pull only:
  `bd linear sync --pull`. `linear.exclude_id_prefix` is set to `ecosystem-` as
  a guard.
- Never set `LINEAR_API_KEY` through `bd config` — that config syncs to the git
  remote. Pass it in the environment for the one command that needs it.

<!-- markdownlint-disable MD012 MD024 MD034 -->
<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:970c3bf2 -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See <https://github.com/gastownhall/beads/blob/main/docs/SYNC_CONCEPTS.md> for details and anti-patterns.

## Agent Context Profiles

The managed Beads block is task-tracking guidance, not permission to override repository, user, or orchestrator instructions.

- **Conservative (default)**: Use `bd` for task tracking. Do not run git commits, git pushes, or Dolt remote sync unless explicitly asked. At handoff, report changed files, validation, and suggested next commands.
- **Minimal**: Keep tool instruction files as pointers to `bd prime`; use the same conservative git policy unless active instructions say otherwise.
- **Team-maintainer**: Only when the repository explicitly opts in, agents may close beads, run quality gates, commit, and push as part of session close. A current "do not commit" or "do not push" instruction still wins.

## Session Completion

This protocol applies when ending a Beads implementation workflow. It is subordinate to explicit user, repository, and orchestrator instructions.

1. **File issues for remaining work** - Create beads for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **Handle git/sync by active profile**:
   ```bash
   # Conservative/minimal/default: report status and proposed commands; wait for approval.
   git status

   # Team-maintainer opt-in only, unless current instructions forbid it:
   git pull --rebase
   bd dolt push
   git push
   git status
   ```
5. **Hand off** - Summarize changes, validation, issue status, and any blocked sync/commit/push step

**Critical rules:**
- Explicit user or orchestrator instructions override this Beads block.
- Do not commit or push without clear authority from the active profile or the current user request.
- If a required sync or push is blocked, stop and report the exact command and error.
<!-- END BEADS INTEGRATION -->
<!-- markdownlint-enable MD012 MD024 MD034 -->

<!-- mirror-of-claude-md:end -->

<!-- The Codex block below repeats the "Beads Issue Tracker" heading from the
     integration block above. Both are generated and re-synced by different `bd`
     subcommands, so neither heading can be renamed by hand without breaking
     idempotent regeneration. -->
<!-- markdownlint-disable MD012 MD024 MD034 -->
<!-- BEGIN BEADS CODEX SETUP: generated by bd setup codex -->
## Beads Issue Tracker

Use Beads (`bd`) for durable task tracking in repositories that include it. Use the `beads` skill at `.agents/skills/beads/SKILL.md` (project install) or `~/.agents/skills/beads/SKILL.md` (global install) for Beads workflow guidance, then use the `bd` CLI for issue operations.

### Quick Reference

```bash
bd ready                # Find available work
bd show <id>            # View issue details
bd update <id> --claim  # Claim work
bd close <id>           # Complete work
bd prime                # Refresh Beads context
```

### Rules

- Use `bd` for all task tracking; do not create markdown TODO lists.
- Run `bd prime` when Beads context is missing or stale. Codex 0.129.0+ can load Beads context automatically through native hooks; use `/hooks` to inspect or toggle them.
- Keep persistent project memory in Beads via `bd remember`; do not create ad hoc memory files.

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/core-concepts/sync-concepts.md for details and anti-patterns.
<!-- END BEADS CODEX SETUP -->
<!-- markdownlint-enable MD012 MD024 MD034 -->
