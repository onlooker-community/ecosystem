# ADR-005: Evidence, Not Argument, Makes a Lesson Portable

- Status: Accepted
- Date: 2026-11-28
- Deciders: Meagan
- Tags: librarian, lessons, evidence, reversal
- Supersedes: [ADR-004](004-a-model-may-assert-version-independence.md)

## Context and Problem Statement

ADR-004 let a model assert that a lesson holds regardless of version, so a candidate no person
had scoped could still reach the jury. The store shows how that went. Across 11 projects on
2026-11-26, 102 unscoped candidates had been passed or declined by a person, 53 were still
pending unscoped, the jury had rejected 45, and 12 were approved. Six of the seven
model-asserted approvals were later vetoed by hand, so about 216 candidates produced 6 lessons
that stand. Only 7 candidates were ever scoped to versions. Every other one either waited for a
person or was argued to hold regardless of version.

The vetoed lessons are true and useful in the project they came from: "historian reports both
query lengths", "export CLAUDE_SESSION_ID in skill Setup blocks", "batch emit-batch at
SessionStart". Each was given a universal justification to clear the version-independence bar,
and the justification defended a nearby principle instead of the claim.

ONL-311 tried to catch that with a second model call, run three times on the same 11 lessons
([`docs/measurements/2026-11-24-self-check/`](../measurements/2026-11-24-self-check/)). The vetoed lessons it failed went 6, 5, then 3 of
6, against a target of at least 5. The approved lessons it failed went 5, 3, then 4 of 5,
against a target of 0. Every wording that caught the vetoed lessons also failed approved ones,
because almost any honest version-independence argument rests on a rule that covers other
claims too. One lesson flipped between runs with its check unchanged. The question has no
reliable answer from a model, whether a model or a person is asked to argue it, so librarian
stops asking it.

The full design is
[`docs/superpowers/specs/2026-11-26-evidenced-lesson-portability-design.md`](../../../../docs/superpowers/specs/2026-11-26-evidenced-lesson-portability-design.md).

## Decision

A lesson becomes portable because evidence shows it travels, not because a model or a person
argues that it does.

**D1. Memory is the local tier.** Project-specific knowledge is a project memory, not a lesson.
A candidate a person keeps local is written through the existing ADR-001 path, so nothing new
stores local knowledge.

**D2. Versions are observed, not claimed.** Each lesson records `evidence.observed_on`, the exact
version of each stack entry at the commit the session ran on. The scope is derived from it by a
fixed rule, with no model call.

**D3. `stack` lists tools; topics go in `topics`.** Concepts have no version. `stack` holds only
things that do (a package, a CLI, a service, a component), and `applies_to.topics` holds the
rest. A lesson with an empty stack depends on no tool.

**D4. A fixed rule turns an observation into a range.** For `X.Y.Z` with `X >= 1`, the range is
the rest of the same major; with `X == 0`, the rest of the same minor. A version that does not
parse as at least `X.Y`, such as BSD awk's `20200816`, stays in `observed_on` and gives no range.
A lesson that breaks within a major is a defect for the jury's grounding check.

**D5. The scope union gains `no_stack` and keeps `versioned`.** `no_stack` is valid only with an
empty stack, and needs no justification because the claim is checkable. `version_independent`
stays so existing pool entries parse, but librarian stops producing it.

**D6. Unresolved entries are visible and keep a lesson local.** `evidence.unresolved` lists stack
entries no source could version. Such a candidate cannot take the recurrence way in. It can
still be nominated, and the person supplies the version.

**D7. Two ways in to the portable tier.** A person nominates a candidate in `/librarian lessons`,
and it goes to the attended jury with no justification to write. Or a candidate recurs in a
second project, both resolve fully, and it goes to the unattended jury, still held for the veto
window. Neither way in has a model assert anything about versions.

**D8. The jury judges against evidence.** `scope_accuracy` changes from "does the justification
support version independence" to "does the claim stay within what `observed_on` and the cited
evidence show". This is the one per-lesson model spend left on the portable path.

**D9. Retire the version-independence assertion.** The `unscoped` transform mode's human-decides
wording, `librarian_lesson_auto_justify` with its fingerprint and refusal records, and ONL-311's
self-check all go. `lesson_auto` keeps only its unattended jury dispatch, fed by recurrence.

In the review walk this means `confirm` and its justification prompt are gone. A person
nominates (with a visibility), keeps local (as a typed memory), passes, or defers a candidate,
and `withdraw` takes back a nomination before the jury sees it. A nominated lesson's status
still reads `confirmed` on disk.

## Consequences

### Positive

- No version argument remains anywhere on the portable path. A person walking the queue writes
  no justification and makes no `scope.kind` decision.
- Local knowledge reaches memory. Candidates that used to be passed or declined because they
  were true only here can be kept local, counted as `librarian.lesson.kept_local` events.
- Scope comes from a deterministic rule over what the project's manifests say, so bats can
  cover it fully and a stored lesson can be re-scoped when the rule changes.

### Negative

- A hosted service versioned only by a date, such as a `compatibility_date`, gives no range, so a
  lesson that rests on one alone cannot be nominated until the spec's open question 2 is
  settled. Keep local is the way out for those until then.
- From step 5 to step 6 nothing unattended confirms a lesson, so `lesson_auto` has nothing to
  jury until recurrence feeds it. Step 5 also removed the plain auto-confirm of fully resolved
  candidates, which D9 did not name, because it let a model confirm a lesson with no recurrence.
- ONL-198 reviewed the retired path as of 0.33.0 and turned `lesson_auto` off (see ADR-004's
  Review section). Recurrence-fed unattended verdicts get their own review once step 6 ships.

## Rollout

Each step ships as its own PR, in order.

1. Done. The lesson contract changes (onlooker) and the schema registrations.
2. Done. Observe, with its resolution measurement.
3. Done. The transform changes and the promote key set.
4. Done. The review actions, the removal of `confirm`, and this ADR.
5. Done. The retirement of the justify path and the unattended confirm (D9, ONL-318).
6. Recurrence, behind `librarian.lesson_recur.enabled`, with its threshold measurement.

The walk of the 53 pending candidates happens after step 4: `lessons reobserve --all`, then
`/librarian lessons`.
