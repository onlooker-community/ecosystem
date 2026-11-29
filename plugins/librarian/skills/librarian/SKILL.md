---
name: librarian
description: Review the librarian's pending memory promotion proposals and lesson candidates queued from past sessions. Walk pending entries with the user one at a time, surfacing provenance and conflict state, and route each to accept (writes the typed memory file and updates MEMORY.md), reject (writes a body-hash tombstone so the same content won't re-propose), or defer (leave in the queue). Lesson candidates route separately to nominate (with a visibility), keep local (as a typed memory), pass, or defer, with withdraw to take back a nomination before the jury sees it. Use when the user types `/librarian`, `/librarian review`, `/librarian triage`, `/librarian status`, `/librarian list`, `/librarian lessons`, `/librarian lessons review`, `/librarian lessons judge`, or `/librarian lessons promote <id>`, or asks to review librarian proposals or lesson candidates.
---

# Librarian: Promotion Queue Review

You are operating the **Librarian** review surface — the user-facing control for promoting per-session artifacts (decisions, dead-ends, open questions captured by Archivist) into the user's durable typed memory store.

Auto-promotion of MEMORY.md proposals is intentionally off, full stop — nothing in this skill or the worker ever writes to `${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<encoded>/memory/` unattended. Librarian queues proposals; the user (with your help) confirms each one. Every accept writes a real file there, so every accept matters.

Lessons are a separate queue with a separate default. By default this walk is also how a lesson gets nominated and judged — nobody moves without you. But when a project turns on `lesson_auto.enabled`, the detached worker (never this skill) may itself assert a parked candidate's version-independence and dispatch its jury, with no human present — see ADR-004. That path never touches MEMORY.md, never bypasses this walk's `pass`/`veto` verbs, and only ever produces a *held* lesson behind a veto window (`/librarian lessons queue`, `/librarian lessons veto`) — but it is real auto-promotion of a lesson's scope assertion, and the sentence above about memory proposals must not be read as also covering it.

## Parse the request

Read the user's argument after `/librarian`:

- no argument, or `review`, `triage`, `walk` → **walk the queue** (default)
- `list` → print the pending table and stop
- `status` → print one-line counts and stop
- a proposal id (starts with a ULID-shaped string) → jump straight to **show** for that id
- `lessons`, `lessons review` → **walk the lesson queue** (see below)
- `lessons list` / `lessons status` → print and stop (`lessons list --nominated` lists nominated lessons instead of pending ones)
- `lessons judge` → **run the jury over nominated candidates** (see below)
- `lessons queue` → print held lessons and stop
- `lessons veto <id> [reason]` → kill a held lesson before it ships
- `lessons promote <id>` → run `librarian_cli lessons promote <id>` once, report its output, and stop. This is how a lesson judged but not promoted gets its pool entry or declined row; the SessionStart line names this verb when one is stranded

If the user passes a free-form intent ("clear out the queue", "what's pending?"), map it to `review` or `list` as appropriate.

## Run the control surface

Source the plugin helpers and invoke `librarian_cli`. The Bash tool may be zsh and keeps no functions between calls, so send this block inside `bash`, in one call:

```text
bash <<'ONLOOKER_SKILL'
<this block, with the action filled in>
ONLOOKER_SKILL
```

```bash
set -uo pipefail
export CLAUDE_SESSION_ID="${CLAUDE_SESSION_ID}"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT}"
export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-config.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-storage.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-emit.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-storage.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-validate.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-observe.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-scope.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-review.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-rubric.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-judge.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-author-key.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-lesson-promote.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-classifier.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-ulid.sh"
source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/librarian-cli.sh"

# action is one of: list | show <id> | accept <id> | reject <id> [reason] | defer <id> | status
# or: lessons <list [--nominated]|show <id>|nominate <id> <visibility> [--version ENTRY=VERSION]... [--topic ENTRY]... [--drop ENTRY]... [--claim TEXT] [--rationale TEXT]|keep-local <id> [type] [--title TEXT]|pass <id> [reason]|withdraw <id>|defer <id>|reobserve <id|--all>|status|judge-prompt <id>>
librarian_cli "<action>" "<args...>"
```

`librarian_cli` resolves the project key from the current working directory automatically and routes writes to the typed memory store under `${CLAUDE_CONFIG_DIR}/projects/${CLAUDE_PROJECT_ENCODED}/memory/` (falling back to `$HOME/.claude` when Claude Code exports no config dir) (deriving the encoded path from `cwd` when the env var is unset).

## The review walkthrough

For `review` (the default), loop:

1. Call `librarian_cli list`. If the output says `No pending proposals.`, tell the user the queue is clear and stop.
2. Take the first pending id from the table. Call `librarian_cli show <id>` to render the proposal's provenance, classifier confidence, conflict state, and full body.
3. Present the proposal to the user in plain English. Lead with the title and the proposed memory **type** (user / feedback / project / reference) — those determine where it lands in the user's memory store. If the **conflict_state** is anything other than `none`, name the memory `conflict_with` lists and read it before recommending anything. `conflict_candidate` means the proposal states something that memory denies, and `merge_candidate` means it covers the same ground. (A `duplicate` never reaches the queue; it is dropped before a proposal is written.)
4. Ask the user how to route it: **accept**, **reject** (optionally with a reason), **defer** (revisit next session), or **skip** (move on without recording a decision).
5. Route the answer:
   - **accept** → `librarian_cli accept <id>`. Confirm the resulting path Librarian printed and move to the next proposal.
   - **reject** → `librarian_cli reject <id> "<reason>"`. The reason is optional but valuable — it's recorded on the proposal and the tombstone is keyed on body hash so the same content won't be re-proposed.
   - **defer** → `librarian_cli defer <id>`. The proposal stays pending; mention it'll resurface next session.
   - **skip** → don't call the CLI for this id, move to the next proposal.
6. After each routed decision, fetch the next pending id (the previous one will have flipped status, so `list` reorders naturally) and repeat. When `list` returns no rows, finish with `librarian_cli status` so the user sees the final counts.

For `list` and `status`, just call `librarian_cli <action>` once and render the output.

## The lesson walkthrough

Lesson candidates are a separate queue from memory proposals. Nominating one is a step toward publishing beyond this machine, and keeping one local writes a memory, so lessons get their own walk rather than folding into the loop above.

Before the walk, if many rows in `librarian_cli lessons list` say `needs versions`, or the queue predates this release, offer `librarian_cli lessons reobserve --all` first. It costs nothing (no model call) and re-reads every pending candidate's versions from the project.

For `lessons` / `lessons review` (default for the `lessons` route), loop:

1. Call `librarian_cli lessons list`. If the output says `No pending lessons.`, tell the user the queue is clear and stop.
2. Take the first pending id. Call `librarian_cli lessons show <id>` to render it.
3. Present the candidate to the user in plain English, showing: `claim`, `rationale`, `evidence.resolution`, `applies_to.stack`, `scope.versions` (or the scope kind if unversioned), and the source artifact id. If `show` prints a `refused:` line, it only explains why an old candidate waited: an earlier unattended path declined to argue it was version-independent. Nothing now asks the user to answer that objection. If `show` prints a `held:` line, the user deferred or withdrew this candidate earlier; say so, since it is why the unattended path has not touched it. If `show` prints an `unresolved:` line (and `list` marks the row "unresolved"), tell the user which stack entries it names: no source could read a version for them, so the candidate's scope does not cover them. The unattended path never confirms such a candidate (D6), so the user is its only way out; it waits here until they nominate, keep local, pass or defer it. A `supplied:` line is a version a person gave at an earlier nominate, not one read from the project.
4. Ask the user how to route it:
   - **nominate** (with a visibility): send it to the jury, toward sharing beyond this project.
   - **keep local** (with a memory type, default `project`): make it a memory in this project only.
   - **pass** (optionally with a reason): decline it for good.
   - **defer**: leave it queued.
5. Route the answer:
   - **nominate** → `librarian_cli lessons nominate <id> <visibility>`. Nominating **requires** a visibility (`private`, `org`, or `public`); never call nominate without one. If `show` lists `unresolved:` entries, ask the user about each one before calling: is it a tool with a version they know (`--version ENTRY=VERSION`, in their words, never guessed), or a concept that belongs in topics (`--topic ENTRY`)? Check the whole stack too, not just the unresolved entries: Observe can name something the lesson doesn't depend on at all, such as `Bash` when it was only the shell the session ran in. Ask the user, and if they agree, drop it with `--drop ENTRY`. A concept the lesson is about goes to topics; something it doesn't depend on is dropped. Both work on any stack entry, observed or not, and `withdraw` restores either. A date or other non-semver version is kept as evidence but gives no range. If every entry is like that, nominate refuses, and keep local is likely the better fit. If nominate says the versions were never read, run `librarian_cli lessons reobserve <id>` and show the candidate again.
   - **A wrong claim or rationale** can be corrected at nominate with `--claim TEXT` and `--rationale TEXT`, on top of the visibility and any versions or topics. The transform writes both from the source artifact, and the jury judges them as written: a factual error the user has already caught otherwise fails the lesson on grounding (ONL-307). If you or the user spot such an error, point it out and offer the flags. The replacement text is the user's own words, never yours, because the jury judges it and it leaves this machine with the lesson. Only the replaced field changes. `withdraw` puts the transform's text back, and `show` prints an `edited:` line naming the fields a person changed.
   - **keep local** → `librarian_cli lessons keep-local <id> <type> [--title TEXT]`. Ask for the type (`user`, `feedback`, `project`, or `reference`; default `project`). Offer `--title` when the claim is long, since the claim is the default title. It writes the memory file at once, so treat it like accepting a memory proposal: the user says yes first.
   - **pass** → `librarian_cli lessons pass <id> "<reason>"`. The reason is optional.
   - **defer** → `librarian_cli lessons defer <id>`. The candidate stays pending; mention it'll resurface next session, and that the unattended path will leave it alone until they decide.
6. After each routed decision, fetch the next pending id and repeat. When `list` returns no rows, finish with `librarian_cli lessons status` so the user sees the final count.

A nomination made at the wrong visibility isn't stuck that way. `librarian_cli lessons withdraw <id>` takes it back, returning the lesson to pending so the user can nominate it again at the right visibility. It only works on a nominated lesson: a `passed` lesson stays passed, because that decision already has its own record and withdraw won't touch it.

**Which decisions hold when the unattended path is on.** With `lesson_auto.enabled`, a scan can still confirm a versioned or no-tool candidate whose entries all resolved (the justify path is retired in a later release). It leaves behind any candidate carrying an `unresolved:` entry, a stack entry no source could version: it never confirms one (D6), whatever its scope, so those wait for the user indefinitely. `defer` and `withdraw` both hold a candidate against that: it stays pending for the user and the unattended path skips it. A later `nominate` by the user clears the hold. `pass` is the durable "never share this". A held candidate is still the user's to decide; nothing releases it automatically.

Finding the lesson is its own step, because `lessons list` shows only the pending queue and a nominated lesson is by definition not in it. The user regretting a nomination is usually back in a later session with the claim in mind and no id, so start from `librarian_cli lessons list --nominated`, which prints the same `<id>  <claim>` rows for everything nominated and not yet judged. Then `librarian_cli lessons show <id>`. Its `visibility` line is what tells you which tier the lesson currently sits at, and whether withdrawing is what the user actually wants.

For `lessons list`, `lessons list --nominated`, and `lessons status`, just call `librarian_cli lessons <action>` once and render the output.

For `lessons judge`, run the jury over nominated candidates. A nominated lesson's status reads `confirmed`, on disk and in every command's output, so the status values below keep that word:

1. Call `librarian_cli lessons list --nominated --json`. Each row carries `id`,
   `visibility`, and the full `candidate`. If the array is empty, tell the user
   there is nothing awaiting judgment and stop.
2. **Report the batch before spending anything.** Say how many candidates are
   nominated and how many are `public`, and ask whether to proceed. This is the
   most expensive step in the pipeline. If the user declines, stop — nothing is
   written and every candidate stays `confirmed`.
3. For each candidate, in order:
   - **If `visibility` is `private`, dispatch no judges at all.** Call
     `librarian_cli lessons judge <id> '[]'` and move on. Private lessons run no
     jury; that is what makes cost scale with intent rather than artifact volume.
   - Otherwise run `librarian_cli lessons judge-prompt <id>` and spawn **both**
     `tribunal-judge-standard` and `tribunal-judge-adversarial` with the Task
     tool. Hand each that output **verbatim** as its whole prompt, adding one
     line: tell each judge its `judge_type` is exactly `standard` (for
     `tribunal-judge-standard`) or `adversarial` (for
     `tribunal-judge-adversarial`). The prompt's own `judge_type` line is a
     placeholder, and a judge that echoes it or answers `standard` twice fails
     the recorder's panel check and the lesson comes back unjudged. It is the prompt the unattended jury is dispatched
     with: the candidate with its `observed_on` and `unresolved`, what its
     scope kind means (a versioned range is derived from the observed version
     by a fixed rule, D4), and every rubric criterion with its weight, floor
     and definition. Pass the **id**: `judge-prompt <id>` resolves the rubric
     the verdict will be recorded against, and a lesson the unattended path
     asserted (`asserted_by: model`) gets a stricter rubric that adds
     `disclosure` even at `org`. Don't assemble a prompt yourself from
     `lessons show` or `lessons rubric`. A hand-built prompt left out
     `observed_on`, and judges then scored a narrow D4 range as a scope
     defect. One without definitions had judges read **disclosure** as
     "acknowledges caveats" when it is a leak check, which floored every
     candidate in the 2026-10-17 baseline.
   - Each judge returns a JSON object with `score`, `passed`, `judge_type`,
     `feedback_summary`, and `criterion_scores` — a map from **each rubric
     criterion named in the prompt** to a score in `[0,1]`. The prompt tells
     each judge it must score every criterion. Every criterion in both lesson
     rubrics carries a floor, and a floor no judge scored makes the whole panel
     UNJUDGED — the candidate stays `confirmed` and is re-judged, at full cost,
     on the next run. So an omission here does not soften a verdict; it prevents
     one. That differs from tribunal, which degrades to a plain mean instead of
     refusing, and the shared judge agents describe tribunal's behavior.
     A judge that genuinely cannot assess a criterion should say so in
     `feedback_summary` and score its honest worst case rather than omit the
     key. Collect both verdicts into a JSON array **verbatim** — never summarize
     or reconstruct a judge's verdict.
   - Call `librarian_cli lessons judge <id> '<verdicts-json>'`. Record before
     moving to the next candidate, so an interrupted run costs at most one
     re-judgment. Recording a verdict also promotes the lesson in the same
     call — approved candidates land in the pool and rejected ones in the
     declined ledger, with no separate step. If the output instead says the
     lesson was judged but not promoted, the verdict is already recorded;
     retry once with `librarian_cli lessons promote <id>`, not by re-judging —
     re-judging would spend tokens again for a verdict that already exists.
     **If that retry itself fails, do not loop on it.** Add the id to the
     judged-but-not-promoted bucket and move to the next candidate; report it
     at the end alongside the retry command rather than retrying again here.
4. **If either judge fails to return parseable JSON, do not invent a verdict and
   do not drop that judge.** The array must still have one entry per empaneled
   judge: put that judge's raw output, as a JSON string, in its slot instead of
   a parsed verdict object. Pass that array to the CLI; it will exit 2, leave
   the candidate `confirmed`, and report that it could not be judged. Collect
   those ids and list them at the end so the user knows to re-run. A broken judge
   must never become a rejection — the artifact's watermark has already moved,
   so a false rejection buries a good lesson permanently.
5. **Finish on `librarian_cli lessons status`, not on your own tally.** It
   prints one line — pending, nominated, approved, rejected, declined, kept
   local, and **awaiting promotion** — read from disk, so it is the same kind of authoritative close
   the review walk ends on. Report those numbers as it gives them; a long batch
   is exactly where a running count kept in your head drifts.

   Two things the call cannot tell you, which you must still report yourself:

   - **could-not-judge** — those candidates stay `confirmed`, which on disk is
     indistinguishable from a candidate that was never judged this run. Keep
     the ids from step 4 and list them.
   - **which** lessons are awaiting promotion. The call gives the count; you
     have the ids. List them with `librarian_cli lessons promote <id>` as the
     next step, and don't fold them into "approved" — a lesson here has no pool
     entry yet. If your ids and the count disagree, trust the count and say so.

`scope_accuracy` is the criterion that matters most on a `version_independent`
candidate. The schema guarantees such a lesson **carries** a justification; this
criterion asks whether it is **true**.

## Safety rules

- **Never accept a proposal on the user's behalf without explicit confirmation.** Accepting writes a file to the user's typed memory store and that memory will be loaded into every future session in this project. Treat each accept like editing a CLAUDE.md.
- **Do not edit MEMORY.md directly.** `accept` updates the index for you; hand-editing risks duplicate entries or stale links.
- **Do not delete proposal files manually.** Reject (with a tombstone) is the cleanup path. Direct deletion would let the same body re-propose on the next scan.
- **Conflict-state proposals deserve a careful read.** When `conflict_state` is `conflict_candidate` or `merge_candidate`, surface the conflict and the memory `conflict_with` names to the user before they decide. Often the right answer is reject (the existing memory is better) or accept-and-then-prune (you can mention that follow-up).
- **Never nominate a lesson on the user's behalf without an explicit visibility.** Nominating commits a candidate toward leaving this machine — a decision separate from, and heavier than, accepting a memory proposal.
- **Never keep a lesson local on the user's behalf.** It writes a memory file loaded into every future session.
- **In this skill, never dispatch judges without reporting the batch and getting the user's go-ahead first.** Judge dispatch is the most expensive step in the pipeline; report the nominated and `public` counts and wait before spawning a single judge. This binds the skill agent, not the worker: with `lesson_auto.enabled` true, the detached worker dispatches judges on model-confirmed candidates with no go-ahead and no session present (ADR-004) — a compensating rubric, hold, and veto window stand in for the go-ahead this rule describes. If you see a candidate already judged when you walk in, that is expected on such a project, not a violation of this rule.
