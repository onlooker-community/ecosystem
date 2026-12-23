# Did the code the agent wrote last?

Status: approved 2026-12-22 after one revision. Decisions 1, 2, 4, 5, 6 and 8
in §9 were accepted as written. Decisions 3 and 7, and the event's role, were
changed in review and are marked *Revised*. Built the same day for ONL-385.
Where the build differs from this text, the spec says so with *As built*.

lineage records every change an agent makes, along with the content it added,
but nothing goes back later to see whether those lines are still there. This
spec checks that the ledger can answer the question, defines *survival*,
designs one event per measured change plus one per scan, and lists the schema
additions as pull-request text.

Sources: ecosystem `origin/main` at `e29a5e07` (lineage 0.10.8), schema
`@onlooker-community/schema` 4.3.0 (onlooker `origin/main` at `ed79133`,
`packages/schema`), and this machine's ledger for this repository, read on
2026-12-22. All measurements below are counts. No snippet or path was printed
while making them.

## 0. Summary

- **The ledger can answer the question, with exclusions.** In a read-only scan of
  this repository's ledger (5,762 records), 3,618 of the 5,400 changes older
  than 7 days produced a survival number. The rest were excluded on purpose
  (§2), or their lines never reached the default branch, or their file was
  deleted, or they had nothing left to measure (§3.4).
- **It's cheap.** Scanning the whole backlog took 0.57 s, and later scans see
  only the changes that have aged past D since the previous one (§2.2).
- **86.7% of the lines that landed are still there**, measured at the tip of
  the default branch after 7 days or more (the same at 30 days). By tool: Edit
  82.4%, Bash 87.0%, Write 90.1%. These are observations from one
  repository, not a benchmark. Keep this wording anywhere these numbers
  appear, including the app (§2.3).
- **Changes that never landed are reported separately, never as 0%.** There
  are 763 of them (14%) with 12,937 measurable lines. Counting them as 0% gave
  the first draft's 70.6% headline and put Write lowest, at 63%. That was
  mostly scratch files and plans that were written and never committed, not
  code that was later removed (*Revised*, §3.4).
- **A change that hasn't landed is held, not measured.** Its file has had no
  commit on the default branch since the change. It is rechecked on every
  scan for up to 30 days, so an open branch that merges on day 9 is measured
  then and isn't recorded as 0% (*Revised*, §5.3).
- **Survival describes roughly the first 4,000 characters of each change, not
  the whole change.** Snippets are capped there: of the 335,678 added lines
  the ledger counts, the snippets hold 146,841. Every event carries both
  numbers (§3.3).
- **Two events: `lineage.survival.measured`** (role `observed`, one per change,
  counts and enums only, no paths) and **`lineage.survival.scanned`** (one per
  scan). A detached worker started at SessionStart computes them within a
  wall-clock budget, at most 200 events per run, all emitted through one
  `emit-batch` process (*Revised*, §4, §5).

## 1. What the ledger holds

`$ONLOOKER_DIR/lineage/<project-key>/changes.jsonl`, append-only, one record per
change (`plugins/lineage/scripts/lib/lineage-record.sh`). The fields this
design reads:

| Field | What it means for survival |
|---|---|
| `change_id` | A ULID minted when the record is written, so ordering by `change_id` orders by time. This makes a scalar watermark possible (§5.2). |
| `ts_epoch` | The change's age, compared against D. |
| `file_path` | An absolute path, normalized through `lineage_resolve_path`. The record does **not** store the worktree root, so the repository-relative path has to be reconstructed (§3.5). |
| `tool` | `Edit`, `Write`, `MultiEdit`, or `Bash`. |
| `lines_added` | Computed from the full added text, before truncation. |
| `added_snippets[0]` | The added text after redaction and the cap: `[REDACTED:secret]` replaces secret matches, and text past `max_snippet_chars` (4,000) becomes `… [truncated N chars]`. |
| `content_sha256` | The SHA-256 of the full added text. It can't be used for line matching: it hashes the whole blob, and the full text isn't stored. |
| `content_scope` | Bash records only. `delta` means the file was clean before the change, so the diff is the change. `cumulative` means the file was already dirty, so `git diff HEAD` also repeats earlier uncommitted lines. |
| `provenance_kind` | Bash records only: `authored` or `tool_generated` (checkout, install, formatter, release-please). |
| `authorship` | `"unknown"` (ONL-26) when the file changed before the observing command started, so no session made it. |

### 1.1 Two ways a record overstates what was added

1. **Cumulative Bash records repeat earlier lines.** A second shell edit to an
   already-dirty file records `git diff HEAD`, which includes the first edit's
   lines again. Counting both records would count those lines twice.
2. **Edit records include unchanged context.** `added_snippets` for an Edit is
   the whole `new_string`, and `new_string` usually re-emits lines from
   `old_string` that it didn't change. The ledger never stores `old_string`, so
   those lines can't be subtracted directly. `lines_added` has the same
   inflation.

Both get the same fix, which needs nothing new in the ledger: **a line counts
for a change only if it was new at that point** (§3.2). Not present in the
default branch's last commit before the change, and not already added by an
earlier record in the same uncommitted span.

### 1.2 How `/lineage` content-anchors a line

`lineage_match_line` (`lineage-query.sh`) takes the newest record for the
file whose snippet *contains* the line as a substring. That deliberately
over-includes: it may name a later change that re-emitted the line, but it
never returns nothing. Survival needs the opposite. A line belongs to the
earliest record that introduced it. So this design matches lines by trimmed
equality and attributes each one forward in `change_id` order. It doesn't
reuse `lineage_match_line`.

## 2. Feasibility: the prototype

A read-only Node script (in the session scratchpad, not committed) ran the
algorithm in §3 against this repository's ledger, with the default branch
(`origin/main`) as the reference. It wrote nothing and printed counts only.

### 2.1 What was scanned

| | D = 7 | D = 30 |
|---|---:|---:|
| Records in ledger | 5,762 | 5,762 |
| Older than D | 5,400 | 4,425 |
| Skipped: authorship unknown | 26 | — |
| Skipped: `tool_generated` | 424 | — |
| Path could not be resolved | 31 | — |
| Path resolved via a live worktree | 4,059 | 3,802 |
| Path resolved via suffix match (deleted worktree) | 860 | 222 |
| … of which on a single path component | 17 | 9 |
| **Outcome `measured`** | **3,618** | **2,801** |
| Outcome `no_measurable_lines` | 426 | 368 |
| Outcome `file_deleted` | 112 | 112 |
| Not landed (path never on the default branch) | 763 | 748 |
| Not landed (file exists, but no default-branch commit touched it since the change) | 3 | — |
| Renames followed | 0 | 0 |

The never-landed changes at D=7, split by cause: 736 were under a live
worktree, but the file is gone from disk and never appeared in the default
branch's history (abandoned branches, scratch files, branches still open). 27
still exist on disk but are gitignored. No never-landed file is untracked and
still present.

There are no renames on this default branch at all (`git log -M
--diff-filter=R` and `--summary` both return 0), so rename-following has no
real data here. The bats fixture has to cover it, including a move across
directories (§8).

### 2.2 Wall time

| Stage | ms |
|---|---:|
| Parse ledger (13 MB) | 41 |
| Git index: ref tree, history paths, renames, commit times, worktrees | 168 |
| Blob fetch: 3,327 blobs through one `git cat-file --batch` | 306 |
| Line matching | 80 |
| **Total, full backlog** | **568–595** |

That's the worst case: the first scan, with the whole history. A steady-state
scan processes only the records that crossed D since the last one (about 30 a
day in this repository), plus the held set (§5.3). Its cost is mostly the
fixed ~210 ms of parsing and indexing plus Node startup. The ledger grows
forever (it is on the never-pruned list in `docs/data-and-cost.md`), so parsing
grows linearly. At the 18 MB size of the largest ledger on this machine, it
stays well under the budget in §5.4.

None of this counts emission. The existing `lineage_emit_event` starts one
`node` process per event, which would take about a minute for 900 events. The
worker doesn't use it (§5.1).

### 2.3 What it found

| Lines | D = 7 |
|---|---:|
| `lines_added` in the ledger for those records | 335,678 |
| Lines present in the snippets | 146,841 |
| Excluded: trivial (no letter or digit, or under 4 characters) | 29,166 |
| Excluded: contain `[REDACTED:` | 1,207 |
| Excluded: present in the last default-branch commit before the change | 7,841 |
| Excluded: already added by an earlier record in the same uncommitted span | 39,188 |
| Measured, all outcomes | 69,439 |
| … in changes that never landed | 12,937 |
| … in changes that landed (`measured` + `file_deleted`) | 56,502 |
| **Surviving at the tip of the default branch** | **49,010** |

| Share surviving | D = 7 | D = 30 |
|---|---:|---:|
| **Headline: landed changes** (`measured` + `file_deleted`) | **86.7%** | **86.7%** |
| Edit | 82.4% | 82.2% |
| Bash | 87.0% | 87.1% |
| Write | 90.1% | 89.3% |
| Not landed (reported separately, as a count) | 763 changes, 12,937 lines | 748 changes, 12,528 lines |
| *First draft, not landed counted as 0%* | *70.6%* | *68.8%* |

The first draft's 70.6% put never-landed changes in the denominator at 0%, and
it ranked Write lowest (63.0%). Taken out, Write is the highest. Most Writes
that never landed were new files that were never committed, such as plans,
scratch scripts and specs. Edits that never landed were rarer, because an
Edit's file usually already existed on the default branch.

The 39,188 repeated lines are the double counting from §1.1, removed. Without
that step, cumulative and Edit records would inflate the denominator by more
than half.

Read these numbers as describing this repository, not agent code in general.
The definition here measures *lines kept*, not code quality. A line that
survives because nobody has looked at the file since counts the same as one
that survived review.

### 2.4 How long landing takes

For the 4,152 changes whose file had a default-branch commit after the change,
the time to the first such commit:

| Within | Changes | Cumulative |
|---|---:|---:|
| 1 day | 3,802 | 91.6% |
| 7 days | 328 | 99.5% |
| 14 days | 15 | 99.8% |
| 30 days | 6 | 99.98% |
| Over 30 days | 1 | 100% |

The 30-day landing window (§5.3) catches all but one of them. A wrinkle in
this measurement: an unrelated commit to the same file counts as "touched".
For busy files like a changelog, that releases a change from hold before its
own branch merges, so its lines read as missing. The cost is bounded by how
rarely an unmerged branch edits a file that something else is also changing.
In this repository, only 3 changes of 5,400 were in an existing file the
default branch never touched afterwards.

## 3. Definition

### 3.1 Survival

> For a change older than D days (default 7) **whose file has landed on the
> reference**, **survival** is the share of the change's *measured lines* that
> are present, after trimming, in the corresponding file at the tip of the
> *reference*, following renames.

The **reference** is the default branch's tip, resolved locally from
`refs/remotes/origin/HEAD`, then a local `main`, then `master`, and finally
`HEAD`. The resolved kind travels in the event as `reference`. Why the default
branch and not the checkout's `HEAD` (accepted, §9.1):

- A change is measured once (§5.2). If the reference were the checkout's
  `HEAD`, the number would depend on which branch the session that happened
  to run the scan had checked out. Work on an abandoned branch would read as
  100% surviving from that branch and as 0% from `main`.
- Squash merges rewrite commits but keep lines, so checking line content
  against the default branch tip measures what landed, however it got there.
- The scan never fetches. A stale `origin/HEAD` holds changes longer (§5.3):
  the commits that would land them haven't been fetched yet.

**Landed** means the reference has a first-parent commit, later than the
change's `ts_epoch`, that touched the change's path or the path it was renamed
to. A change that hasn't landed can't have surviving lines. Its lines are new
by construction (§3.2), so if no commit has touched the file since, the lines
can't be in it. Measuring it would only record that it hasn't merged yet.

Matching is on trimmed whole lines and is set membership (accepted, §9.2): a
line survives if an identical trimmed line exists anywhere in the reference
file. That means:

- **Moving a line within its file** still counts as surviving. Moving it to
  another file counts as lost. Cross-file matching would be expensive and
  ambiguous.
- **Common lines can survive by coincidence.** The trivial filter removes the
  worst cases (`}`, `fi`, `end`, blank lines).
- **Reformatting that changes a line's text** counts it as lost. A change in
  indentation alone doesn't, because lines are trimmed.

### 3.2 Measured lines

The snippet's lines, in order, minus:

| Excluded because | Rule |
|---|---|
| **Truncated** | If the snippet ends with the truncation marker, strip the marker and drop the last line, which is partial. Lines past the cap were never stored and can't be measured. |
| **Trivial** | The trimmed line has no letter or digit, or is under 4 characters. That was 20% of snippet lines here (accepted, §9.4). |
| **Redacted** | The line contains `[REDACTED:`. Its real text is unknown, so it can't be matched. |
| **Preexisting** | The line is present in the file at the last first-parent commit of the reference with a commit time at or before `ts_epoch`. This removes Edit context lines and lines that `git diff HEAD` already knew about. |
| **Repeated** | An earlier record for the same file, after that commit's time, already had the line, or the line appears earlier in this same snippet. This removes cumulative Bash repeats and lines an earlier uncommitted Edit already added. |

A line that was added, deleted and re-added with identical text is
attributed to the first record. This is the right call for repeats and slightly
undercounts genuine re-adds.

### 3.3 Truncated snippets

17% of records in this ledger (990 of 5,762; 839 of the 4,919 scanned at D=7)
are truncated, and they are the large changes. Only their first ~4,000
characters can be measured. The snippets hold 146,841 of the 335,678 lines
the ledger counts as added, so **survival describes roughly the first 4,000
characters of each change, not the whole change**. It leans toward small
changes and the opening lines of files. Any chart or summary built on these
events must say so. The design keeps the gap visible and does not try to fix
it (accepted, §9.5):

- Each event carries both `lines_added`, the ledger's count of the full text,
  and `lines_measured`. A consumer can compute coverage and filter on it.
- `snippet_truncated: true` marks those events.
- `lineage.survival.scanned` carries run totals of both, so the coverage
  ratio can be read without summing per-change events.
- Raising `lineage.max_snippet_chars` makes coverage better at a storage cost.
  This spec doesn't change the default.

### 3.4 Outcomes

*Revised.* The first draft had `never_landed`, assigned at day D and never
revisited, and counted it as 0% surviving. That labeled every branch still
open at day D as lost, permanently. Now a change that hasn't landed is held
(§5.3) and gets one final event: either a real measurement once it lands, or
`not_landed` once the landing window closes.

| `outcome` | When | `lines_surviving` | In the headline share |
|---|---|---|---|
| `measured` | Landed, the file exists at the reference (after following renames), and at least one line was measured | Counted | Yes |
| `file_deleted` | Landed, then the file was removed from the reference | 0 | Yes. The lines reached the default branch and were taken out again, so they really didn't survive |
| `no_measurable_lines` | Landed, but every line was excluded | 0, and `lines_measured` is 0 | Contributes nothing |
| `not_landed` | Not landed by the end of the landing window (`landing_window_days`, default 30) | 0 | **No.** Reported separately, as a count of changes and lines |
| `path_unresolved` | No repository-relative path could be reconstructed (§3.5) | 0, and `lines_measured` is 0 | No |

**Headline rule.** The survival share, here and in any later chart, is
`Σ lines_surviving / Σ lines_measured` over `measured`, `file_deleted` and
`no_measurable_lines`. `not_landed` is reported next to it, never inside it:
how many changes and how many lines didn't reach the default branch. It
mixes deliberate scratch work, abandoned work, and branches open longer
than 30 days, and the event can't tell those apart. Folded into the share,
it would make a repository with many open branches look worse than it is.
`file_deleted` stays in the share because those lines did land.

### 3.5 Resolving a path

`file_path` is absolute, and the record doesn't say which worktree it was in.
Resolution:

1. If the path is under a root that `git worktree list --porcelain` lists,
   strip that root.
2. Otherwise, as for a deleted worktree, take the **longest** suffix that is
   in the reference tree or in its history. In the prototype, 17 of 860
   suffix matches rested on a single component (for example `README.md`),
   which is where a wrong match is plausible. Single-component matches are
   accepted only if the path's parent directory has the same name as a
   current worktree root's final directory. Otherwise they become
   `path_unresolved`.
3. **Forward fix:** Phase 2 adds `rel_path`, the path relative to the worktree
   root, to new ledger records (`lineage_build_record` already has
   `WORKTREE_ROOT`). This is a ledger field, not an event field, and it needs
   no schema change. Steps 1 and 2 remain for legacy records only.

A held change whose path never resolved can't be checked for landing, so it
becomes `path_unresolved` right away rather than being held.

Renames follow the chain of `R` entries in `git log <ref> -M --diff-filter=R
--name-status` from the record's relative path, oldest first. That includes
moves across directories.

### 3.6 Excluded records (no event)

Accepted, §9.8.

| Reason | Why |
|---|---|
| `authorship: "unknown"` | No session made the change, so it isn't the agent's code (ONL-26). |
| `provenance_kind: "tool_generated"` | The change came from a checkout, install, formatter, or release tool, not from writing code. |
| Generated file | `git check-attr linguist-generated` is set on the path. One `git check-attr --stdin` call covers every path in the scan. The prototype didn't implement this check, so it has no count. |
| Older than `backfill_max_age_days` at the first scan | §5.5. |

`lineage.ignore_globs` (lockfiles, `dist/`, `node_modules/`) already keeps
those paths out of the ledger, so it needs no second check here. Excluded
records advance the watermark and are counted in `lineage.survival.scanned`.

## 4. Events

Both are lineage events. Neither carries a path, a snippet, a line, or a
session's text.

### 4.1 `lineage.survival.measured` (role: `observed`)

*Revised:* the first draft gave this event the role `output`. Plugin health
counts roles, and about 30 background measurements a day would make lineage
look busy without any change in what it does for the session. The event
records what happened to the agent's earlier work, so it is `observed`, the
same role ONL-383 gave `cue.window.closed`.

One per change, emitted once, when the change reaches its final outcome.

| Field | Type | Notes |
|---|---|---|
| `project_key` | string | As in `lineage.change.recorded`. |
| `change_id` | string | A ULID with no path in it. Joins to the ledger and to `lineage.change.recorded`. Each change gets exactly one `measured` event, so a consumer never has to choose the latest. |
| `tool` | enum `Edit`/`Write`/`MultiEdit`/`Bash` | The most useful way to split the share. |
| `scope` | enum `exact`/`delta`/`cumulative`/`unknown` | The same values `lineage_scope_kind` returns. |
| `reference` | enum `default_branch`/`head` | Which tip the lines were checked against. |
| `days_elapsed` | integer ≥ 0 | Whole days from `ts_epoch` to measurement. At least D. For a change that was held, it's the day it was released. |
| `outcome` | enum `measured`/`file_deleted`/`no_measurable_lines`/`not_landed`/`path_unresolved` | §3.4. |
| `lines_added` | integer ≥ 0 | The ledger's count, from before truncation. |
| `lines_measured` | integer ≥ 0 | |
| `lines_surviving` | integer ≥ 0 | ≤ `lines_measured`. JSON Schema can't express that; a test in `validate.test.ts` asserts it. |
| `lines_excluded` | object of integers: `trivial`, `redacted`, `preexisting`, `repeated` | Explains the gap between snippet lines and measured lines. *As built:* required on every outcome. `not_landed` needs its line counts too, to report how many lines didn't land, and for `path_unresolved` the path-dependent counts are 0. |
| `snippet_truncated` | boolean | |

The measuring session is the envelope's `session_id`. The session that *made*
the change isn't copied into the payload; it is reachable through
`change_id`. Named `measured`, not `outcome` or `success`. A line that
survives isn't proven good, and a line that didn't survive isn't proven bad.

### 4.2 `lineage.survival.scanned` (role: `lifecycle`)

One per worker run, including runs that found nothing to measure.

| Field | Type |
|---|---|
| `project_key` | string |
| `reference` | enum `default_branch`/`head` |
| `days` | integer, the D in force |
| `records_considered` | integer |
| `measured` | integer, the number of `lineage.survival.measured` events emitted |
| `held` | integer, how many changes are waiting to land after this run |
| `released` | integer, how many held changes reached a final outcome in this run |
| `skipped` | object of integers: `unknown_author`, `tool_generated`, `generated_file`, `backfill` |
| `lines_added` | integer, summed over this run's `measured` events |
| `lines_measured` | integer, the same |
| `backlog_remaining` | integer: aged records past the watermark left for the next run, by the budget or the event cap |
| `budget_ms` | integer |
| `elapsed_ms` | integer |
| `stop_reason` | enum `caught_up`/`budget`/`event_cap`/`no_ledger`/`no_reference`/`error` |

## 5. When it runs

### 5.1 Hook and worker

lineage gains a `SessionStart` hook, `lineage-session-start.sh`. It:

1. Sources `hook-health.sh` and calls `hook_health_register
   "lineage-session-start"`, then `hook_health_context "$INPUT"`. Every path
   out of it goes through `hook_health_exit`.
2. Exits if `lineage.survival.enabled` is false, if there's no project key, or
   if `scanned_at` in the state file (§5.2) is within
   `survival.min_interval_minutes` (default 60).
3. Starts `scripts/lib/lineage-survival-worker.sh` detached (`nohup setsid`,
   falling back to `nohup` where `setsid` is missing, then `disown`, as in
   cue-session-start.sh) and exits. The session never waits for the scan.

The worker takes a per-project lock (`portable-lock.sh`, no waiting: if
another worker holds it, it leaves) and runs `lineage-survival.mjs` (plain
Node, no dependencies; hooks may hand heavy work to `node`). The script
prints one `emit-batch` params line per event. *Revised:* the worker pipes
all of them through **one** `node onlooker-event.mjs emit-batch` call (the
mode ONL-113 added for the same problem), then appends the results to the
shared log with `onlooker_append_line`. It does not call
`lineage_emit_event` in a loop. That would start one `node` process per event,
about a minute for 900 events.

### 5.2 Watermark and state

State lives in `$ONLOOKER_DIR/lineage/<key>/survival.json`:

```json
{
  "watermark_change_id": "01K…",
  "scanned_at": "2026-12-22T19:00:00Z",
  "reference": "default_branch",
  "held": [{ "change_id": "01K…", "ts_epoch": 1765000000 }]
}
```

It sits under `lineage/` on purpose. That tree is never pruned, and losing
this state would mean measuring changes again and emitting duplicate events.
The scratch-state rule in `lineage-baseline.sh` doesn't apply: this file is
durable state, not scratch.

The worker reads records with `change_id > watermark` in `change_id` order,
stops at the first one younger than D (every record after it is younger too),
and after each record it finishes, advances the watermark in memory. A
record either reaches a final outcome or joins `held`, and both count as
finished. After the run it writes the state once, atomically (temp file and
rename). Events are emitted **after** the state is written, from the list the
run collected. If the worker is killed between the write and the emit, those
events are lost rather than duplicated. Losing a few is the better failure
for a count.

### 5.3 Held changes

*Revised.* A change older than D that hasn't landed (§3.1) goes into `held`
instead of getting an outcome. Each run checks `held` before new records:

- **Landed since:** measure it as normal and release it with its outcome and
  a `days_elapsed` of today.
- **Still not landed, and older than `landing_window_days` (default 30):**
  release it as `not_landed`.
- **Otherwise:** keep holding it.

Checking a held change costs a lookup in the per-path commit-time index the
scan already builds, plus blob reads only for the ones that landed. The
set's size is bounded: entries leave after the window closes. In this
repository, about 14% of changes don't land, and at ~30 changes a day over
the 23 days between D and the window, that is roughly 100 entries.

Given §2.4, the hold changes the outcome for few changes. 21 of 4,152 changes
landed between day 7 and day 30. But it is what makes `not_landed` mean "didn't
reach the default branch in a month" rather than "hadn't merged a week in",
and only the first is worth reporting.

### 5.4 Budget and event cap

`survival.budget_ms`, default 5,000. That's a soft limit. The worker checks it
between records, and the fixed indexing cost (~210 ms here) is paid before the
first check.

*Revised:* `survival.max_events_per_run`, default 200. When a run has
collected that many events, it stops with `stop_reason: "event_cap"`. The
watermark advances only past the records it finished, so `backlog_remaining`
carries the rest to the next scan. Scanning budget and event count are
separate limits: the full 5,400-record scan fit in 0.6 s, but emitting is
what grows with the backlog, and the cap bounds how much a single run writes
to the shared log.

### 5.5 Backfill

The first scan in a project would otherwise emit one event for every change
in history, 5,400 here. Records older than `survival.backfill_max_age_days`
(default 30) at the first scan are moved past the watermark without an event
and counted under `skipped.backfill`. Setting it to 0 means no limit. At about
30 changes a day, the 30 days that remain are about 900 events. With the
event cap, they reach the log over five runs, at most one an hour.

### 5.6 Config

```json
"lineage": {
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
```

Every numeric value is checked when it's read, with a safe fallback, the way
`historian_config_int` does it. `landing_window_days` is raised to `days` when
it's smaller.

## 6. Cost and data

- **No model calls.** Git and Node, on the local machine, read-only against the
  repository. No fetch.
- **Disk:** one small state file per project.
- **Events:** about one per change that reaches an outcome (≈30 a day in this
  repository), plus one per scan. Scans happen at most once an hour, and a run
  emits at most 200 events.
- **Processes per run:** one detached worker, one `node` for the scan, one
  `node` for `emit-batch`, and a handful of `git` calls.
- **Line for `docs/data-and-cost.md`**, in the plugin table, replacing
  lineage's row:

  | lineage | No | Yes, the added content of every change. At session start, in the background, at most hourly: counts of how many of a change's lines are still on the default branch after 7 days (no paths or content in events) | `lineage.survival.enabled: false` to stop the survival scan; disable the plugin to stop everything |

  And under Retention: `lineage/<key>/survival.json` is kept forever, like the
  ledger.

## 7. Schema additions (pull-request text for onlooker)

> **feat(schema): register lineage.survival.measured and lineage.survival.scanned**
>
> lineage records each change's added content but nothing measures whether
> those lines last. `lineage.survival.measured` carries, for one change older
> than D days, how many of its lines were measured and how many are still in
> the file at the tip of the default branch. A change that hasn't reached the
> default branch is held for up to 30 days and then recorded as `not_landed`,
> so a branch that merges late is measured once it lands, not recorded as
> lost. `lineage.survival.scanned` records each scan: how many records it
> considered, how many it holds and releases, why it skipped some, and the
> backlog, budget and stop reason.
>
> Both payloads are counts, enums and ids. No path, snippet or line text.
> `measured` is `observed`, as `cue.window.closed` is: it records what became
> of the agent's earlier work, and as `output` about 30 background
> measurements a day would make lineage look busy in plugin health. `scanned`
> is `lifecycle`, because it fires on every run, including empty ones.
> Neither is named `outcome` or `success`: a surviving line is kept, not
> proven good.
>
> Changes in `packages/schema`:
> - `src/event-types.ts`: `LINEAGE_SURVIVAL_MEASURED`, `LINEAGE_SURVIVAL_SCANNED`
> - `src/event-roles.ts`: `"lineage.survival.measured": "observed"`,
>   `"lineage.survival.scanned": "lifecycle"`
> - `schemas/event.v1.json`: add both to the type enum
> - `schemas/payload/plugins-ops.json`: both payloads, `additionalProperties:
>   false`, every field in the spec's §4 required (*As built*: including
>   `lines_excluded`, on every outcome). `outcome` enum: `measured`, `file_deleted`,
>   `no_measurable_lines`, `not_landed`, `path_unresolved`. `stop_reason`
>   enum: `caught_up`, `budget`, `event_cap`, `no_ledger`, `no_reference`,
>   `error`
> - `src/types.ts`: `LineageSurvivalMeasuredPayload`,
>   `LineageSurvivalScannedPayload`
> - `src/validate.test.ts`: accepts each outcome and stop reason; rejects
>   unknown enum values, negative counts, a `file_path` property, and
>   `lines_surviving > lines_measured` (asserted in a test, not in the
>   schema)
> - Minor bump: 4.3.0 → 4.4.0

## 8. Phase 2 build outline (for approval, not yet started)

1. Schema PR (§7) in onlooker, then bump `@onlooker-community/schema` here.
2. `lineage-survival.mjs`: the algorithm in §3, taking the ledger, repository,
   reference, D, landing window, budget, event cap and state as arguments,
   and printing `emit-batch` params lines plus the new state. Ported from the
   prototype, with the landing check and held set, the generated-file
   check, the single-component suffix rule, and the backfill limit added.
3. `lineage-survival-worker.sh` (lock, run, write the state, one `emit-batch`),
   `lineage-session-start.sh`, the hooks.json entry, and config defaults and
   accessors in `lineage-config.sh`.
4. `rel_path` on new ledger records (§3.5 step 3).
5. Bats tests against a fixture git repository built in the test: a fixture
   default branch, a ledger written with `lineage_build_record`, and dates set
   through the shared helpers so nothing becomes a time bomb. Cases:
   - surviving and partly surviving lines; Edit context lines excluded as
     preexisting; a cumulative Bash record not double counted; truncated
     and redacted snippets;
   - **a rename that moves a file across directories**, followed to its new
     path; a deleted file (`file_deleted`, counted in the share);
   - **held and then landed:** a change on a branch merged after day D is
     held, then measured on a later run with the right `days_elapsed`;
     **held until the window closes:** released as `not_landed`; an existing
     file on an unmerged branch is held, not measured at 0;
   - a deleted-worktree path resolved by suffix, and a single-component
     one refused;
   - unknown-author, tool-generated and `linguist-generated` exclusions;
   - the watermark (a second run emits nothing); a budget stop and an
     event-cap stop, each with `backlog_remaining`, finished on the next
     run with no duplicates; the backfill limit;
   - a single `emit-batch` process per run (asserted by counting
     invocations through a `node` shim);
   - fail-soft with no ledger, no reference, and no `node`.
6. Add hook-health registration (enforced by `hook-health.bats`), both event
   types in `test/bus-coverage.json` `expected`, the lineage README (including
   the headline rule from §3.4 and the not-a-benchmark wording), and the
   `docs/data-and-cost.md` line in §6.

## 9. Decisions

1. **Accepted.** The reference is the default branch's tip, not the
   checkout's `HEAD`.
2. **Accepted.** Lines are matched by trimmed equality, as a set, within a
   single file.
3. ***Revised.*** Changes that haven't landed are held for up to
   `landing_window_days` (30), then released as `not_landed`. `not_landed`
   is reported separately and never counted in the survival share.
   `file_deleted` is counted in the share at 0%, because those lines did land.
4. **Accepted.** Trivial lines (under 4 characters, or no letter or digit)
   are excluded.
5. **Accepted.** Truncated snippets are measured as far as they go and
   flagged. Coverage (`lines_measured` against `lines_added`) is kept
   visible per event and per scan. The 4,000-character cap stays as it is.
6. **Accepted.** One event per change, plus one per scan.
7. ***Revised.*** Backfill is still limited to 30 days, and emission is now
   limited to 200 events per run through a single `emit-batch` process.
   `backlog_remaining` carries the rest to the next run.
8. **Accepted.** Unknown-author, tool-generated and `linguist-generated`
   changes are skipped silently, and counted in `scanned`.
9. ***New.*** `lineage.survival.measured` has the role `observed`, not
   `output`.
10. ***New, for review.*** "Landed" is tested by whether any default-branch
    commit touched the file after the change (§2.4). An unrelated commit to
    the same file releases the hold early. The alternative is to look up
    each line in the default branch's history (`git log -S` per line), which
    costs far more. The measured case it misses is small here.
