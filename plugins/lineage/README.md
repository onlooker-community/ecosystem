# Lineage

Per-change provenance for the Onlooker ecosystem — "why does this line exist?"

Git records *what* changed and scribe records a session's *intent*, but nothing
connects a **specific piece of code** to the prompt, agent, and session that
produced it. Lineage records provenance for every `Edit`/`Write`/`MultiEdit` at
`PostToolUse`, then answers `/lineage <file>:<line>` by joining its change records
to the transcripts [historian](../historian) preserves.

Lineage is a sibling plugin to [`ecosystem`](../../) and assumes the Onlooker
observability substrate (`~/.onlooker/`) is present.

## How it works

| Hook | Matcher | What Lineage does |
|------|---------|-------------------|
| `PostToolUse` | `Edit`, `Write`, `MultiEdit`, `Bash` | Derives the project key from `cwd`, reads the current turn from the session tracker, extracts the change's added content, redacts secrets + caps size, and appends a record to the per-project change ledger — one for an edit-tool call, one per changed file for a `Bash` call. Emits a lean `lineage.change.recorded` (metadata + digest, never the content). Skips ignored paths and files outside the repo. |

The `/lineage` skill is the query side: it reads the ledger and resolves each
change's originating prompt at query time. It makes no LLM call.

### Content-anchored provenance

Lineage records the **added content** of each change (redacted, capped at
`max_snippet_chars`). To answer "why does line N exist?", it reads the current
line's text and finds the most recent change whose added content contains it.
This is honest about what it is: *what change introduced this content, and why* —
not a git-blame-exact line mapping. If later edits move or rewrite the line, the
match is the most recent change that introduced the matching text.

### What shell-shaped edits can and cannot tell you

Lineage watches `Bash` as well as the edit tools, so a change made with a
heredoc, `sed -i`, or a short script still lands in the ledger. It gets there a
different way: git is asked what changed, rather than the tool being asked what
it did. Two fields say what that record is worth.

`provenance_kind` separates an authored edit from mechanical churn — a
formatter, a package manager, a branch switch. Classification reads the command
string, and **anything unrecognized is recorded as `authored`**. An
unclassified writer therefore shows up as noise rather than disappearing, which
is the failure this exists to prevent.

`content_scope` is the honest caveat. When the file was clean beforehand,
`delta` means the captured content is exactly this change. When it was already
modified, `cumulative` means the content also includes earlier uncommitted
work, because git diffs against the last commit and not against the last edit.
**`cumulative` is the common case**, since agents usually work with a dirty
tree. The content-anchored lookup tolerates it — a line is attributed to a
slightly later change rather than to nothing — but a `cumulative` record is a
weaker claim than a `delta` one.

`/lineage` prints the scope on every answer, so the caveat travels with the
claim instead of staying in the ledger. Records the tool itself reported —
`Edit`, `Write`, `MultiEdit` — carry no `content_scope` and are shown as
`exact`: the tool said what it changed. A `Bash` record with no scope predates
the field and is shown as `unknown`.

`authorship` is the third. Git says *what* changed, not *who* changed it, and
the shell path only learns about a change when some session next runs a
command. A change made with no lineage hook behind it — an editor save, a
checkout, a script outside Claude, a session still on an older plugin — would
otherwise be credited to whichever session looked first. So when a changed
file's mtime is older than the start of the command that noticed it, that
command cannot have written it, and the record is marked `authorship:
"unknown"` with `authorship_reason: "predates_call"`. It keeps the observing
session in `observed_by_session_id` and drops `session_id`, `turn` and
`transcript_path`, so `/lineage` names no author and resolves no prompt for it.

The command's start comes from the `duration_ms` Claude Code reports, minus
`attribution_slack_seconds`. A payload without `duration_ms` is attributed the
old way. The check cannot see a change made by something else *during* a long
command, and a command that preserves mtimes (`cp -p`, `tar`, `rsync -a`) reads
as `predates_call`. Both are deliberate trade-offs: the first is the residual
case, the second errs toward a missing author rather than a false one.

### The historian join

Lineage records only `session_id` + `turn` (+ a `transcript_path` pointer) on the
hot path — never the prompt. The prompt is resolved lazily at query time:

1. **historian** — read the session's durable chunks at
   `~/.onlooker/historian/<project-key>/sessions/<session-id>.jsonl` and take the
   chunk whose turn range contains the change's turn (tolerant: nearest preceding,
   else the last chunk). This is the preferred source because historian persists
   transcripts long after the live `transcript_path` is gone.
2. **transcript** — fall back to the live `transcript_path` (the turn-th user
   message).
3. **none** — neither available; report the change without a prompt.

The content match — not the turn — is the precise provenance key; the prompt is
best-effort context, since historian's turn indices need not line up exactly with
the substrate's turn counter.

## Activation

Install the plugin in Claude from the marketplace with:

```
/plugin install lineage@onlooker-community
```

## Configuration

All keys are optional. Unset keys fall back to the plugin's `config.json` defaults.

```json
{
  "lineage": {
    "max_snippet_chars": 4000,
    "redact_secrets": true,
    "ignore_globs": ["**/.git/**", "**/node_modules/**", "**/dist/**", "**/*.lock"],
    "prompt_source": "historian_then_transcript",
    "attribution_slack_seconds": 2,
    "survival": {
      "enabled": true,
      "days": 7,
      "landing_window_days": 30,
      "budget_ms": 5000,
      "max_events_per_run": 200,
      "min_interval_minutes": 60,
      "backfill_max_age_days": 30,
      "min_line_chars": 4
    }
  }
}
```

| Key | Default | Description |
|-----|---------|-------------|
| `max_snippet_chars` | `4000` | Cap on the added-content snippet stored per change. |
| `redact_secrets` | `true` | Scrub secret-shaped substrings (AWS/GitHub/Anthropic/OpenAI keys, bearer tokens, KEY=value secrets) before storing a snippet. |
| `ignore_globs` | `[".git", "node_modules", "dist", "*.lock"]` | Paths matching these are not recorded. Supports `**/<dir>/**` (path segment) and `**/*.<ext>` (suffix) shapes. |
| `prompt_source` | `"historian_then_transcript"` | Prompt-resolution strategy: `historian_then_transcript`, `historian_only`, or `transcript_only`. |
| `attribution_slack_seconds` | `2` | How far before a `Bash` command's reported start a file's mtime must be to count as predating it and be recorded with unknown authorship. Raise it on a filesystem with clock skew. |
| `survival.enabled` | `true` | Run the [survival scan](#did-the-lines-last) at session start. |
| `survival.days` | `7` | How old a change must be before it is measured. |
| `survival.landing_window_days` | `30` | How long a change that has not reached the default branch is held before it is recorded as `not_landed`. Never less than `days`. |
| `survival.budget_ms` | `5000` | Soft wall-clock budget for one scan, checked between changes. |
| `survival.max_events_per_run` | `200` | At most this many `lineage.survival.measured` events per scan; the rest wait for the next one. |
| `survival.min_interval_minutes` | `60` | A session start within this long of the last scan starts none. |
| `survival.backfill_max_age_days` | `30` | At the first scan, changes older than this are skipped rather than measured. `0` means no limit. |
| `survival.min_line_chars` | `4` | Lines shorter than this, trimmed, are too common to measure. Lines with no letter or digit are always skipped. |

Every numeric value that is not a non-negative integer falls back to its default.

Config resolves in three layers, latest wins: plugin `config.json` →
`${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json` → `<repo>/.claude/settings.json`.

## Did the lines last?

At session start, lineage starts a detached worker that measures, once per
change, how many of the change's added lines are still in the file at the tip
of the default branch at least `survival.days` later. The session never waits
for it. The design, with the measurements behind each choice, is in
[`docs/superpowers/specs/2026-12-22-code-survival-design.md`](../../docs/superpowers/specs/2026-12-22-code-survival-design.md).

- **The reference** is the default branch's tip as this machine last fetched
  it (`origin/HEAD`, then a local `main` or `master`), never the checkout's
  `HEAD`. Each change is measured once, so a number that depended on the
  branch the scanning session had checked out would not be stable. The scan
  never fetches.
- **A line counts only if it was new.** Lines already in the default branch's
  last commit before the change (an `Edit`'s unchanged context), lines an
  earlier record in the same uncommitted stretch already added (a cumulative
  `Bash` diff), redacted lines, and trivial lines (`}`, `fi`) are excluded and
  counted under `lines_excluded`.
- **A change that has not landed is held.** Until a default-branch commit
  touches its file, it is rechecked on every scan. If one does within
  `landing_window_days`, it is measured then; otherwise it is recorded as
  `not_landed`.
- **Survival describes roughly the first 4,000 characters of each change.**
  Snippets are capped at `max_snippet_chars`, so every event carries both
  `lines_added` (the full change) and `lines_measured`, and
  `snippet_truncated`.

**Reading the numbers.** The survival share is `Σ lines_surviving /
Σ lines_measured` over the `measured`, `file_deleted` and
`no_measurable_lines` outcomes. Report `not_landed` beside it as a count of
changes and lines, never inside it. It mixes scratch work, abandoned work and
branches open longer than the window, and folded in it would make a
repository with many open branches look worse than it is. A surviving line is
kept, not proven good, and the share describes one repository, not agent code
in general.

## The `/lineage` query

| Invocation | Answers |
|------------|---------|
| `/lineage <file>` | Full change history for the file, newest first, each with its resolved prompt context. |
| `/lineage <file>:<line>` or `/lineage <file> --line N` | Which change introduced the content currently on line N — with the prompt/agent/session behind it. |
| `/lineage <file> --grep <text>` | Which change introduced content matching `<text>`. |
| `/lineage --status` | Ledger stats for the project (changes recorded, files touched). |

## Storage layout

```text
~/.onlooker/lineage/<project-key>/
├── changes.jsonl        # append-only, one change record per line
├── changes.jsonl.lock   # write lock
└── survival.json        # survival scan: watermark, held changes, last scan time

~/.onlooker/lineage-baselines/<scope-id>/
└── <session-id>.json    # rolling per-session content-sha baseline for Bash
```

Each record: `{ change_id, ts, ts_epoch, session_id, turn?, tool, operation,
file_path, lines_added, lines_removed, bytes, edit_count, content_sha256,
added_snippets[], transcript_path, provenance_kind?, content_scope?, rel_path? }`.
`rel_path` is the path relative to the worktree root, written since ONL-385 so
the survival scan never has to guess it once a worktree is deleted. A record
with unknown authorship replaces `session_id`, `turn` and `transcript_path` with
`authorship`, `authorship_reason` and `observed_by_session_id`. The added
content lives only in this ledger; the bus event carries metadata and the
`content_sha256` digest, never the content. `provenance_kind` and `content_scope`
are set only for records the `Bash` path builds from a git diff — see [What
shell-shaped edits can and cannot tell you](#what-shell-shaped-edits-can-and-cannot-tell-you)
below.

`lineage-baselines/` is separate scratch state, never joined to the ledger: a
cheap scope id (a hash of the repo root, not the project key) keyed per
session, holding the content sha of every path git considers dirty. It exists
only so the `Bash` path can tell what changed since it last looked, and is
never read by `/lineage`.

Every writer advances it, not just the `Bash` path. An `Edit`, `Write`, or
`MultiEdit` stamps its file's new sha into the baseline after recording, so the
next `Bash` call does not see that file as an unattributed change and record it
a second time as a `shell_edit`. Without that, the newest record wins the
content lookup and `/lineage` would answer "a Bash call" for a line an edit
tool wrote.

Lineage honors `$ONLOOKER_DIR`; it never hardcodes `~/.onlooker`, so the test
suite's isolated temp home is respected.

## Events emitted

Lineage emits the canonical `lineage.*` surface from
[`@onlooker-community/schema`](https://github.com/onlooker-community/schema) v2.8.0+.

| Event | When |
|-------|------|
| `lineage.change.recorded` | At `PostToolUse`, after a change is appended to the ledger. Carries `project_key`, `session_id`, `file_path`, `tool`, `operation`, `change_id`, and metadata (`lines_added`/`lines_removed`/`bytes`/`edit_count`/`content_sha256`); no content. |
| `lineage.query.answered` | When `/lineage` answers. Carries `project_key`, `file_path`, `matches`, and (for line queries) `line` and `resolved_via`. |
| `lineage.survival.measured` | Once per change, when it reaches an outcome: `measured`, `file_deleted`, `no_measurable_lines`, `not_landed` or `path_unresolved`. Line counts, `days_elapsed`, `tool`, `scope`, `reference` and `change_id`; no path and no content. Schema 4.4.0+. |
| `lineage.survival.scanned` | Once per survival scan: records considered, held and released, skip counts, the backlog, the budget and a `stop_reason`. Schema 4.4.0+. |

## Requirements

- The `ecosystem` plugin installed (for the `~/.onlooker/` substrate and canonical event emission).
- The [`historian`](../historian) plugin enabled, for the most reliable prompt resolution. Without it, lineage falls back to the live transcript, then to "prompt unavailable."
- `jq` for JSON manipulation.
- `node` for canonical-event emission.
- `python3` for secret redaction (the same dependency historian uses for sanitizing).
