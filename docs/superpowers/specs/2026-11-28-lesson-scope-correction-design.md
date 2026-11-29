# Lesson scope correction: D8 rubric, one judge prompt, `--drop`

Linear: ONL-316. Follows rollout step 4 of
[evidenced lesson portability](2026-11-26-evidenced-lesson-portability-design.md)
(ONL-315, PR #637).

## Problem

All four lessons nominated or examined in the first walk after step 4 had the
wrong scope:

| Lesson | What was wrong | Cause |
|---|---|---|
| Bash `-nt` divergence | stack `bash >=4`, true boundary is 4.3 | a D4 range can't express a boundary inside a major version; waits for recurrence (step 6) |
| `Record<EventType, Role>` registry | TypeScript range narrower than the claim holds; failed `scope_accuracy` | D8 never shipped |
| a schema lesson | `Bash` read as the shell, not a tool the claim depends on | no way to remove a stack entry |
| an ecosystem lesson | a `tribunal` stack entry the lesson never mentions | no way to remove a stack entry |

Two defects explain these.

1. **D8 never shipped.** ADR-005 D8 says `scope_accuracy` asks whether the claim
   stays within what `observed_on` and the cited evidence show. None of the
   rollout steps changed the rubric, so all three rubrics in `config.json` still
   ask whether `applies_to` is "neither broader than the evidence supports nor
   narrower than the lesson holds". A D4 range is narrow by design, so
   `scope_accuracy` fails every versioned lesson that holds more widely than
   the version observed.
2. **A person can't remove a wrong stack entry.** At nominate, `--topic ENTRY`
   moves an entry into `topics`, which is right for a concept the lesson is
   about. Nothing removes an entry the lesson doesn't depend on at all.

A third defect makes the first worse. The attended `/librarian lessons judge`
walk builds its own judge prompt. It gives the judges claim, rationale,
resolution and `applies_to`, but not `observed_on`, not the D4 framing, and
not the note on versions a person supplied.
`librarian_lesson_auto_judge_prompt` gives the unattended jury all three.
SKILL.md says "both panels score the same question", and that isn't true.
Under D8 the attended jury can't judge scope without `observed_on`.

## Decisions

- **No person-supplied range override.** A narrow D4 range is correct.
  Widening it waits for recurrence (step 6), not for a person's assertion.
- **The version_independent clause stays** in `scope_accuracy` until step 5
  retires the justify path, which still produces such lessons.
- Weights and floors are unchanged.

## Design

### 1. The D8 rubric

In all three rubrics in `plugins/librarian/config.json` (`lesson-promotion`,
`lesson-promotion-public`, `lesson-promotion-public-auto`), `scope_accuracy`'s
`description` becomes:

> Does the claim stay within what applies_to, observed_on and the cited
> evidence show? A versioned range is derived by a fixed rule from the version
> observed, so a range narrower than the claim could hold is expected and is
> not a defect. Score low when the claim depends on behavior outside its range
> or its evidence, or when the stack names a tool the claim does not depend
> on. For a version_independent scope, judge whether it is TRUE that the
> lesson holds regardless of version.

A test asserts that all three rubrics carry the same `scope_accuracy`
description and that it contains "is not a defect". A copy that drifts in one
rubric fails it.

### 2. One judge prompt for both juries

- Move `librarian_lesson_auto_judge_prompt` from `librarian-lesson-auto.sh` to
  `librarian-lesson-rubric.sh` and rename it `librarian_lesson_judge_prompt`.
  Its body doesn't change. `librarian-lesson-rubric.sh` already holds
  `librarian_lesson_rubric_render_criteria`, and SKILL.md's Setup already
  sources it, which it doesn't do for `librarian-lesson-auto.sh`.
  `librarian_lesson_auto_judge_one` calls the new name. The existing prompt
  tests in `librarian-lesson-auto.bats` move with it, under the new name.
- Add `librarian_cli lessons judge-prompt <id>`. It resolves the lesson's
  rubric the same way `lessons rubric <id>` does, from the visibility and
  `asserted_by` on the proposal file. Then it prints
  `librarian_lesson_judge_prompt` for the lesson's candidate. Both commands
  share one resolution helper, extracted from `librarian_cli_lessons_rubric`,
  so they can't disagree. The command refuses a private lesson (no jury) and
  a missing one, with the same messages as `lessons rubric`.
- SKILL.md's `lessons judge` step: for each non-private candidate, run
  `librarian_cli lessons judge-prompt <id>` and give its output to both
  `tribunal-judge-standard` and `tribunal-judge-adversarial` verbatim. The
  steps that build the prompt by hand go away. The parts about scoring every
  criterion, keeping verdicts verbatim and handling unparseable output stay.
  The prompt text already tells a judge to score every criterion and return
  one JSON object.
- A test pins parity. For one lesson, `lessons judge-prompt <id>` must equal
  the stdin `librarian_lesson_auto_judge_one` sends its stubbed `claude`.

### 3. `--drop ENTRY` on nominate

`librarian_cli lessons nominate <id> <visibility> --drop ENTRY` (repeatable)
removes the entry from the lesson entirely:

- from `applies_to.stack`;
- from `evidence.observed_on`;
- from `evidence.unresolved`.

It doesn't add the entry to `topics`. This is how it differs from `--topic`,
which is for a concept the lesson is about. `--drop` is for something the
lesson doesn't depend on at all.

Validation, in nominate's existing validation block:

- The entry must be in `applies_to.stack`. Otherwise nominate refuses and
  names the entry.
- Any stack entry can be dropped, including one Observe read. A misread entry
  is exactly what a person needs to remove, and its version isn't evidence for
  the claim.
- Each entry gets one flag. `--drop` together with `--topic` or `--version` on
  the same entry is refused.

After the transform, scope is derived again as it is today. Dropping the last
entry gives `no_stack` (D5). An `unscoped` result is still refused.

Record and undo:

- `edited` includes `stack`, and `observed_on` too when an observed entry was
  removed.
- `candidate_before` keeps the original candidate, so `withdraw` restores the
  entry, its observed version and its unresolved status.
- `show` prints `edited:` as it does now.

`librarian_lesson_nominate` gets the dropped entries as a JSON array in an
eighth parameter, after `claim` and `rationale`, so existing callers are
unchanged. The CLI builds it from the repeated `--drop` flags. The refusal for
an entry left unresolved names `--drop` beside `--version` and `--topic`.

SKILL.md: the nominate route documents `--drop`, with the topic-or-drop test
above. The Setup usage line names it.

### 4. ONL-316's description

Correct ONL-316's description. It says `--topic` only works on unresolved
entries, which is wrong: `--topic` takes any stack entry, and only
`--version` is limited to unresolved ones. Replace the range override with
the decision above. Make its done-when list match this spec.

## Testing

`test/bats/librarian-lesson-nominate.bats`:

- dropping an observed entry removes it from stack, `observed_on` and
  `unresolved`, and leaves `topics` unchanged;
- dropping the only entry gives scope `no_stack`;
- dropping an entry not in the stack is refused, and the output names the
  entry;
- `--drop` with `--topic` on the same entry is refused, and so is `--drop`
  with `--version`;
- `withdraw` after `--drop` restores the candidate exactly (`jq -S` equality
  with the candidate before nominate);
- `edited` names `stack` and `observed_on`.

`test/bats/librarian-lesson-judge.bats`:

- `scope_accuracy` contains "is not a defect". The existing test that a
  criterion means the same thing in every lesson rubric keeps the three
  copies identical.

`test/bats/librarian-lesson-auto.bats`:

- the prompt tests, renamed to `librarian_lesson_judge_prompt`;
- `lessons judge-prompt <id>` output equals the dispatched stdin.

`test/bats/librarian-cli-attended-judge.bats`, run through SKILL.md's own
setup block:

- `lessons judge-prompt <id>` carries the candidate and the rubric `lessons
  rubric <id>` renders;
- it refuses a private lesson and an unknown id;
- SKILL.md tells the walk to use `lessons judge-prompt <id>`.

`skill-blocks-source-what-they-call.bats` already checks that SKILL.md sources
whatever it calls.

## How we'll know it works

After this ships and the session reloads the plugin, renominate the
`Record<EventType, Role>` lesson (01M5R3E0…, schema repo) with the user's claim
and rationale from the ONL-316 comment. Judge it with the attended jury: two
judges, with the user's go-ahead first. It passes if `scope_accuracy` clears
its 0.7 floor and the other criteria score no lower than before.

## Out of scope

- Fixing the Observe misreads (Bash as the shell, a stack entry the lesson
  never mentions). `--drop` lets a person correct them. Fixing Observe waits
  until we have more examples.
- Step 5 (retire the justify path) and step 6 (recurrence).
