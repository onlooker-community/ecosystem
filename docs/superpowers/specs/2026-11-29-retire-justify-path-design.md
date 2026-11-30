# Retire the justify path and the plain auto-confirm

Linear: ONL-318. Rollout step 5 of
[evidenced lesson portability](2026-11-26-evidenced-lesson-portability-design.md)
(ADR-005 D9). Follows ONL-316 (PR #639).

## Problem

ADR-005 D7 allows two ways into the portable tier: nomination by a person, and
recurrence. No model decides that a lesson should leave its project. The
unattended stage (`librarian_lesson_auto_stage`, on in this repo through
`.claude/settings.json`) still has two paths that do:

1. **The justify path.** A model argues that an `unscoped` candidate holds
   regardless of version. If the argument stands, the candidate is confirmed as
   `version_independent`. If the model declines, a refusal record is written,
   and under `lesson_auto.on_refusal: decline` the candidate is declined.
2. **The plain auto-confirm** (`librarian-lesson-auto.sh:301-307`). A
   `versioned` or `no_stack` candidate whose stack entries all resolved is
   confirmed as `asserted_by: model` at `lesson_auto.visibility`, with no model
   call and no recurrence.

Since the rollout began on 2026-11-26, the event log has no
`librarian.lesson.asserted` or `librarian.autojury.complete` events. Every
`librarian.lesson.judged` event has `asserted_by: human`. Neither path has a
track record to weigh.

## Decisions

- **Both paths go.** `lesson_auto` keeps only its jury dispatch (loop 2). Until
  recurrence (step 6) feeds it, a scan juries nothing. ONL-198's review of
  unattended verdicts waits for step 6, which answers the rollout design's
  open question 3.
- **`unscoped` stays** as a pending-only "needs versions" state. Scope is
  derived (D4, D5), and `unscoped` only means no range could be derived. A
  person resolves it at nominate with `--version`, `--topic` or `--drop`, or
  keeps the lesson local or passes it. Nominate already refuses `unscoped`.
- **`librarian_lesson_confirm` is deleted.** With the auto-confirm gone,
  nothing in production calls it. Tests seed confirmed lessons through
  `_librarian_lesson_confirm_write`, the write nominate makes. Step 6 designs
  its own confirm and its own `asserted_by` value.
- **`version_independent` is accepted only where stored data is read.** This
  repo's approved pool holds 10 `version_independent` lessons, and the
  published contract allows the kind, so readers keep accepting it. Places only
  a new lesson reaches no longer accept it: the confirm gate, the rubric text
  and the judge prompt. No pending or confirmed lesson carries it today.
- **No schema release.** `librarian.lesson.asserted` stops being emitted and
  stays registered. `librarian.autojury.complete` keeps its required fields and
  reports `asserted`, `refused` and `unavailable` as `0`. Step 6 reshapes that
  payload anyway.
- **The 46 `auto_refused` declines stay declined.** D7 objects to a model
  deciding a lesson should leave its project. A decline keeps it in, which is
  the safe direction. The proposal files and `declined.jsonl` rows stay, and
  `show` keeps printing their `refused:` line as history.
- **Unchanged:** loop 2's jury dispatch, the `lesson-promotion-public-auto`
  rubric, its selection by `asserted_by == "model"`, and this repo's
  `lesson_auto.enabled: true`.
- **One PR.** The test seeding migration is the first task, so it can be
  reviewed apart from the behavior change.

## Design

### 1. The unattended stage

`librarian_lesson_auto_stage` (`librarian-lesson-auto.sh:476-549`):

- Loop 1, which ran `librarian_lesson_auto_confirm_one` on every pending
  candidate, is removed.
- Loop 2 is unchanged. It juries confirmed lessons with
  `asserted_by == "model"`, capped by `max_juries_per_scan`, behind the veto
  hold.
- The stage still emits `librarian.autojury.complete` when
  `lesson_auto.enabled` is true. `asserted`, `refused` and `unavailable` are
  the literal `0`, because loop 1 was their only source. `juried`,
  `deferred_by_cap` and `duration_ms` come from loop 2 as before. A comment
  says the zero fields remain only because the schema requires them, and that
  step 6 drops or repurposes them.
- The function's header says it only juries, and that recurrence (step 6) will
  feed it.

Deleted from `librarian-lesson-auto.sh`:

- `librarian_lesson_auto_confirm_one`, with both its versioned/no_stack confirm
  and its justify half;
- `librarian_lesson_auto_justify` and `_librarian_lesson_auto_justify_preamble`;
- `librarian_lesson_auto_justify_fingerprint`;
- `_librarian_lesson_auto_record_refusal`;
- `_librarian_lesson_auto_declines_refusals` and `_librarian_lesson_auto_decline`;
- `_librarian_lesson_auto_emit_asserted`.

Kept: `_librarian_lesson_auto_judge`, `librarian_lesson_auto_judge_one` and
`_record_promote_error`.

`lesson_auto.on_refusal` is removed from `config.json`.

**Holds (`.auto_hold`).** `defer` and `withdraw` keep writing holds, nominate
keeps clearing them, and `show` keeps printing `held:`. Nothing unattended
reads a hold until step 6. Recurrence is unattended again and should respect
a person's "not yet" recorded today, so the record is kept rather than lost.

The worker (`librarian-classify-worker.sh:575`) keeps calling the stage
unchanged.

### 2. Confirming, validating, judging

**`librarian_lesson_confirm`** (`librarian-lesson-review.sh:130-253`) is
deleted. Three things go with it:

- its justification branch, which was the only code that wrote
  `version_independent`;
- the refusals that branch alone needed: private plus `version_independent`,
  and justify on `no_stack`;
- the model-may-not-edit check.

`_librarian_lesson_confirm_write` stays as the one confirm write and keeps its
`asserted_by` parameter. Nominate passes `human`. The test seeding helper
passes `model` when a test needs loop 2's filter. Its header comment changes
from "shared by confirm and nominate" to say it is nominate's write and the one
step 6 will reuse.

**`librarian_lesson_validate_confirmed`** (`librarian-lesson-validate.sh:235-253`)
accepts only `versioned` and `no_stack`. The comment that contrasts what a
human may assert with what a model may assert is rewritten: a confirmed scope
is now always derived, never asserted. The pending validator is unchanged, and
`unscoped` stays pending-only.

**The agreement test** (`test/node/lesson-validate-agreement.test.mjs`) checks
that the jq confirm gate and the vendored contract subschema agree on every
candidate in its corpus. The contract still accepts `version_independent` and
the gate no longer does. The test names that one disagreement as an exception:
the contract accepts it and the confirm gate refuses it, by design, since step
5. Any other disagreement still fails the test. The vendored subschema and
`PROVENANCE.json` don't change.

**Rubrics and the judge prompt:**

- The sentence "For a version_independent scope, judge whether it is TRUE that
  the lesson holds regardless of version." leaves `scope_accuracy` in all three
  rubrics in `config.json`.
- The `version_independent` framing in `librarian_lesson_judge_prompt`
  (`librarian-lesson-rubric.sh:132-134`) is removed.
- The selection of `lesson-promotion-public-auto` by `asserted_by == "model"`
  (`librarian-lesson-rubric.sh:43-54`) stays.

**CLI display** (`librarian-cli.sh`):

- `show`'s `refused:` line stays, because it reads stored data.
- "needs versions" stays on `unscoped` rows.
- The stale comments at :437-439, :867-869 and :1199-1202 that describe the
  auto-confirm or justify path are corrected.

### 3. Tests, events, documentation

**The seeding helper.** A new file, `test/helpers/librarian-lesson.bash`,
defines `seed_confirmed_lesson <key> <lesson_id> <visibility> [asserted_by]`,
where `asserted_by` defaults to `human`. It reads the proposal and calls
`_librarian_lesson_confirm_write` with the candidate unchanged. That is the same
transition, validation and file nominate writes. The 78 seeding calls move to
it, file by file:

| File | Calls |
|---|---|
| `librarian-lesson-review.bats` | 60 |
| `librarian-lesson-pipeline-events.bats` | 7 |
| `librarian-lesson-auto.bats` | 6 |
| `librarian-lesson-auto-hold.bats` | 4 |
| `librarian-lesson-nominate.bats` | 1 |

The first task moves them while `librarian_lesson_confirm` still exists. A call
that exercises `librarian_lesson_confirm` itself is not a seeding call, does not
move, and is deleted later with the function. The suite stays green after the
first task.

**Tests deleted along with the code they cover:**

- `librarian-lesson-auto-decline.bats`, the whole file;
- the justify, fingerprint, refusal and auto-confirm tests in
  `librarian-lesson-auto.bats` and `librarian-lesson-auto-hold.bats`;
- the `librarian-lesson-review.bats` tests that exercise `librarian_lesson_confirm`
  itself: justification, private plus `version_independent`, and model edits;
- the `CONFIRM_SHAPE` tests in `librarian-measure-lesson-transform.bats`.

**Tests added:**

- With `lesson_auto.enabled`, a scan over a pending `versioned` candidate whose
  entries all resolved leaves it `pending`, and the same for a `no_stack` and
  an `unscoped` candidate. No `librarian.lesson.asserted` is emitted, and
  `librarian.autojury.complete` reports `asserted: 0, refused: 0,
  unavailable: 0`.
- A model-asserted lesson seeded as confirmed is juried, and a human-confirmed
  one is skipped.
- `librarian_lesson_validate_confirmed` refuses a `version_independent`
  candidate that carries a justification.
- No rubric's `scope_accuracy` description contains `version_independent`. The
  existing test keeps the three copies identical.
- The agreement test's named exception.

**The measure script.** `scripts/measure-lesson-transform.sh` loses its
`CONFIRM_SHAPE` branch (:306-322), which called `auto_confirm_one`. It keeps
reading `refusal_reason` (:366), which the committed measurements under
`plugins/librarian/docs/measurements/` contain.

**Event bus.** `librarian.lesson.asserted` moves from `expected`
(`test/bus-coverage.json:55`) to `excluded`. The reason follows echo's: its
only emitters were retired in step 5 (ONL-318), and the type stays registered
in `@onlooker-community/schema` so the committed measurements and old event
logs remain interpretable.

**Documentation:**

- ADR-005: step 5 is marked done in the Rollout list, and the Negative
  consequence that says the justify path still runs is updated.
- SKILL.md: the opening paragraph on `lesson_auto`, the `refused:` and `held:`
  guidance in the lesson walk, "Which decisions hold when the unattended path
  is on", and the closing note on `version_independent` say that nothing
  unattended confirms a lesson until recurrence, that `defer` and `withdraw`
  still record a hold for it, and that a `refused:` line is history.
- `docs/lesson-promotion-pipeline.md`: :63 and :90.
- The `librarian-lesson-auto.sh` header (:1-31), the transform's "PARKED"
  comment (`librarian-lesson-transform.sh:235`), and the `lesson_auto`
  description in `config.json`.

**Linear.** ONL-198 gets a comment saying its review waits for step 6.

## How we'll know it works

- `npm run test:ci` passes. The one environmental failure, the ACL-only grant
  test in `librarian-author-key.bats`, also fails on main.
- `git grep` finds no call to `librarian_lesson_confirm`, `auto_confirm_one` or
  `auto_justify` outside the committed measurements and specs.
- After merge and a plugin reload, the next scan in this repo emits
  `librarian.autojury.complete` with `asserted: 0, juried: 0`. The pending
  queue keeps every candidate the scan saw.

## Out of scope

- Recurrence, its confirm and its `asserted_by` value (step 6).
- Dropping `asserted`, `refused` and `unavailable` from the
  `autojury.complete` schema (step 6, schema repo).
- Reopening the 46 `auto_refused` declines.
- The rollout design's open question 2: date-versioned services.
