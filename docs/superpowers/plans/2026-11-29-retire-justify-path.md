# Retire the Justify Path Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Nothing unattended confirms a lesson any more. `lesson_auto` keeps only its jury dispatch, `librarian_lesson_confirm` is gone, and `version_independent` is accepted only where stored data is read.

**Architecture:** Five code tasks and one docs task, in dependency order:

1. Move every test that seeds a confirmed lesson onto a new helper that calls `_librarian_lesson_confirm_write`, the write nominate makes. No behavior changes.
2. Stop the measurement harness from calling `librarian_lesson_auto_confirm_one`.
3. Remove the stage's confirm loop and everything only it used.
4. Delete `librarian_lesson_confirm`.
5. Narrow the confirm gate, the rubric text and the judge prompt to drop `version_independent`.
6. Update the prose.

The suite is green after every task.

**Tech Stack:** bash and jq (the libs), bats (the tests), `node:test` with ajv (the schema agreement tests).

**Spec:** `docs/superpowers/specs/2026-11-29-retire-justify-path-design.md`. Linear: ONL-318.

**Two refinements of the spec:**

- The only reader of `lesson_auto.visibility` is `librarian_lesson_auto_confirm_one`, so Task 3 removes that config key along with `lesson_auto.on_refusal`.
- The spec says the harness keeps reading `refusal_reason`. Nothing can refuse any more, so Task 2 keeps the field in each record, always `null`, and drops the read.

## Global Constraints

- All work happens in the worktree `/Users/meaganwaller/src/github.com/onlooker-community/ecosystem-onl318`, on branch `meagan/onl-318-retire-the-justify-path`. Run commands from that directory. Never use `git -C`.
- Every commit goes through `/git-workflow:commit`. A subagent that lacks that skill copies its contract instead: `<type>(librarian): <subject> :emoji:`, a body that says why, American English, the trailer `Refs ONL-318`, and intentional `git add <paths>` (never `-A` or `.`).
- American English in code, comments, tests and docs.
- Never type `npx`, even inside a longer command: a hook blocks any command containing that string. Tools come from mise.
- To run one bats file: `scripts/test/run-bats.sh test/bats/<file>.bats`. `npm run test:bats -- <file>` runs the whole suite. Node tests: `node --test test/node/<file>.test.mjs`.
- bats on macOS runs bash 3.2. A non-final `[[ ]]`, `(( ))` or `!` assertion needs `|| return 1`; `npm run lint:bats-assertions` checks this.
- No schema release. `librarian.lesson.asserted` stays registered in `@onlooker-community/schema`. `librarian.autojury.complete` keeps all six of its required fields.
- Keep reading stored data. Leave alone: the vendored `plugins/librarian/schema/lesson-applies-to.subschema.json` and `PROVENANCE.json`, `show`'s `refused:` line, the 46 `auto_refused` rows in `declined.jsonl`, fixtures that write stored `version_independent` lessons straight to disk (for example `test/bats/librarian-lesson-hold.bats:54`, `librarian-lesson-pipeline-events.bats:336`, `librarian-cli-attended-judge.bats:59`), and everything under `plugins/librarian/docs/measurements/`.
- Unchanged: loop 2 of `librarian_lesson_auto_stage`, the `lesson-promotion-public-auto` rubric and its selection by `asserted_by == "model"` (`librarian-lesson-rubric.sh:43-54`), `.auto_hold` writing by defer and withdraw, its clearing by nominate, and `show`'s `held:` line.
- The one known environmental failure, `librarian-author-key.bats` "an ACL-only grant is warned about even though the mode string looks fine", also fails on main. Every other test must pass.

---

### Task 1: Seed confirmed lessons through nominate's write

**Files:**
- Create: `test/helpers/librarian-lesson.bash`
- Modify:
  - `test/bats/librarian-lesson-review.bats`
  - `test/bats/librarian-lesson-pipeline-events.bats`
  - `test/bats/librarian-lesson-auto.bats`
  - `test/bats/librarian-lesson-auto-hold.bats`
  - `test/bats/librarian-lesson-nominate.bats`

**Interfaces:**
- Produces: `seed_confirmed_lesson <key> <lesson_id> <visibility> [asserted_by]`, with `asserted_by` defaulting to `human`. It confirms the pending proposal as it stands, returns non-zero when `_librarian_lesson_confirm_write` refuses, and prints nothing on success. It requires `librarian-lesson-storage.sh`, `librarian-lesson-validate.sh` and `librarian-lesson-review.sh` to be sourced already.
- Tasks 3 and 4 use it in place of every `librarian_lesson_confirm` seeding call.

- [ ] **Step 1: Write the helper**

Create `test/helpers/librarian-lesson.bash`:

```bash
#!/usr/bin/env bash
# Confirms a pending lesson the way nominate does, for tests that need a
# confirmed lesson to start from. It goes through _librarian_lesson_confirm_write,
# nominate's own write, so the transition guard, the confirmed validator and the
# file it writes are production's. The candidate is confirmed as it stands:
# seed a pending proposal whose scope already validates as confirmed (versioned
# or no_stack).
#
# asserted_by is "human" unless a test needs the unattended jury's filter, which
# only juries "model".
#
# Usage: seed_confirmed_lesson <key> <lesson_id> <visibility> [asserted_by]
seed_confirmed_lesson() {
	local key="$1" lesson_id="$2" visibility="$3" asserted_by="${4:-human}"
	local path proposal candidate
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	proposal=$(jq '.' "$path") || return 1
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate') || return 1
	_librarian_lesson_confirm_write "$path" "$proposal" "$lesson_id" "$visibility" \
		"$asserted_by" "$candidate" "" "[]" >/dev/null
}
```

- [ ] **Step 2: Source it in each of the five files**

In each file's `setup()` (and in `_auto_setup`, `_review_setup` and `_cli_setup` wherever those are what sources the libs), add the following line right after `source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"`:

```bash
	source "${BATS_TEST_DIRNAME}/../helpers/librarian-lesson.bash"
```

- [ ] **Step 3: Classify and move every call**

`grep -n 'librarian_lesson_confirm ' <file>` lists the call sites: review 60, pipeline-events 7, auto 6, auto-hold 4, nominate 1. Sort each one into exactly one of three kinds. Record the kind of every call site in the report file.

**Kind S, plain seed.** The call isn't under `run`, isn't the subject of the test's assertions, and passes no justification. Replace it:

```bash
# before
librarian_lesson_confirm "$PROJECT_KEY" "$id" "org"
# after
seed_confirmed_lesson "$PROJECT_KEY" "$id" "org"

# before (nominate.bats:259)
librarian_lesson_confirm "$PROJECT_KEY" "$id" org "" model || return 1
# after
seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
```

**Kind J, seed through a justification.** The call passes a justification, usually on a parked (`unscoped`) seed, only to get a confirmed lesson to work with, and nothing in the test asserts `version_independent`, the justification text or `candidate_before_confirm`. Change the seed to a versioned pending candidate, then use the helper. Keep the visibility and the `asserted_by` it passed:

```bash
# before (pipeline-events.bats)
id=$(_seed_parked)
librarian_lesson_confirm "$PROJECT_KEY" "$id" org "holds regardless of version"
# after
id=$(_seed_versioned)
seed_confirmed_lesson "$PROJECT_KEY" "$id" org

# before (auto.bats)
id=$(_seed_pending_unscoped)
librarian_lesson_confirm "$PROJECT_KEY" "$id" public "holds regardless" model
# after
id=$(_seed_pending)
seed_confirmed_lesson "$PROJECT_KEY" "$id" public model
```

Each file's versioned seeders are:
- review.bats: `_seed_pending` and `_seed_observed`;
- auto.bats: `_seed_pending`;
- pipeline-events.bats: `_seed_versioned`.

auto-hold.bats has only `_seed_parked`. Add this beside it:

```bash
_seed_versioned() {
	librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate '{"kind":"versioned","versions":{"vite":"<6"}}')" "${1:-01KZ45MKAM734ZS7JK24D2DK0R}"
}
```

Then check that auto-hold.bats's `_candidate` takes a scope argument. If it hard-codes `unscoped`, give it a scope parameter that defaults to `{"kind":"unscoped"}`.

When a test needs two seeds, give the second a different artifact id. In pipeline-events.bats, change `_seed_versioned` to take `${1:-01KZ45MKAM734ZS7JK24D2DK0R}` as its artifact id.

**Kind C, a test of `librarian_lesson_confirm` itself.** Leave it unchanged. Task 4 deletes these. A call is kind C when any of these is true:
- it runs under `run`;
- the test asserts on its exit status or stderr;
- the test asserts a `version_independent` scope, a justification, `candidate_before_confirm` or `confirm_edits` that the call produced;
- it passes a claim or a rationale.

**Note on assertions after a kind J change.** If a test you changed under kind J also asserts `.asserted_by` or a rubric id, check that the assertion still holds. Rubric selection depends on `asserted_by` and visibility, not on the scope kind (`librarian-lesson-rubric.sh:43-54`), so it should.

- [ ] **Step 4: Run the five files**

Run each in turn:

```bash
scripts/test/run-bats.sh test/bats/librarian-lesson-review.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-pipeline-events.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-auto-hold.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-nominate.bats
```

Expected: every test passes, with the same count of `ok` lines as before the change. Before Step 3, run the same five files and note each file's count to compare against.

- [ ] **Step 5: Confirm the helper is used and only kind C calls remain**

```bash
grep -c 'seed_confirmed_lesson ' test/bats/librarian-lesson-{review,pipeline-events,auto,auto-hold,nominate}.bats
grep -n 'librarian_lesson_confirm ' test/bats/librarian-lesson-{review,pipeline-events,auto,auto-hold,nominate}.bats
```

Every line the second command prints must be a call you recorded as kind C.

- [ ] **Step 6: Lint and commit**

```bash
npm run lint:bats-assertions
shellcheck -S error test/helpers/librarian-lesson.bash test/bats/librarian-lesson-{review,pipeline-events,auto,auto-hold,nominate}.bats
```

Commit the six files with `/git-workflow:commit`, using the subject `test(librarian): seed confirmed lessons through nominate's write`. The body says why: step 5 deletes `librarian_lesson_confirm`, and every test that needed a confirmed lesson made one through it. The helper makes the same write nominate does, so the seeding no longer depends on the path being retired.

---

### Task 2: Judge in the measurement harness only what a person could nominate

**Files:**
- Modify: `plugins/librarian/scripts/measure-lesson-transform.sh`, in the header comment (:28-56), the dry run (:220-221), the confirm block (:307-321), the progress marks (:340-346) and the refusal block (:362-367).
- Test: `test/bats/librarian-measure-lesson-transform.bats`

**Interfaces:**
- Consumes: nothing from Task 1.
- Produces: a harness that never calls `librarian_lesson_auto_confirm_one` or `librarian_lesson_auto_justify`. Records keep the `confirm_outcome` and `refusal_reason` fields, now always `null`, so new samples have the same shape as the committed ones. `unjudged_reason` is now one of `unscoped`, `unresolved` or `not_nominable`.

- [ ] **Step 1: Rewrite the parked-candidate test, and update the unresolved and judged tests**

In `test/bats/librarian-measure-lesson-transform.bats`, replace the test "a parked candidate is judged in the shape production confirms it into" (:378) with:

```bash
@test "a parked candidate is recorded as not judged, because nominate refuses it" {
	# Since step 5 (ONL-318) nothing unattended confirms a lesson, so the only
	# way to a jury is a person's nominate, and nominate refuses an unscoped
	# candidate. Judging one here would measure a panel production never
	# convenes.
	_stub_parked_claude
	_seed_artifact_unversioned A1
	_register_repo bats 1.0.0-beta.1

	run "$HARNESS" --samples 1 --project-key "$PROJECT_KEY" \
		--artifacts-from "$CORPUS" --out "$OUT"
	[ "$status" -eq 0 ] || return 1

	jq -e '.candidates[0].parked == true' "${OUT}/samples.json" >/dev/null || return 1
	jq -e '.candidates[0].unjudged_reason == "unscoped"' "${OUT}/samples.json" >/dev/null || return 1
	jq -e '.candidates[0].verdicts == [] and .candidates[0].judged_scope_kind == null' \
		"${OUT}/samples.json" >/dev/null || return 1
	jq -e '.candidates[0].confirm_outcome == null and .candidates[0].refusal_reason == null' \
		"${OUT}/samples.json" >/dev/null || return 1
	jq -e '.confirm_shape == true' "${OUT}/samples.json" >/dev/null
}
```

Delete these three tests, which measure a justification production no longer makes:
- "a parked candidate reaches the judges carrying the model's justification" (:400)
- "a refused justification is left unjudged, as production never juries it" (:422)
- "a refused candidate's record carries the model's reason" (:440)

In "a candidate with an unresolved entry is recorded as not judged, never reaching a judge" (:577), replace

```bash
	jq -e '.candidates[0].confirm_outcome == "skipped:unresolved"' \
```

with

```bash
	jq -e '.candidates[0].confirm_outcome == null' \
```

and change its comment's first line from "D6: auto_confirm_one holds a candidate…" to "D6: nominate refuses a candidate…".

In "a judged candidate records no unjudged reason" (:618), replace

```bash
		and (.confirm_outcome | startswith("confirmed:"))' "${OUT}/samples.json" >/dev/null
```

with

```bash
		and .confirm_outcome == null' "${OUT}/samples.json" >/dev/null
```

Read "a candidate nobody refused records a null refusal reason" (:455) and "--raw-scope reproduces the pre-fix shape for comparison" (:468). They should pass unchanged. If either stubs or asserts the justification prompt, drop only that line.

- [ ] **Step 2: Run the file to see the new test fail**

Run: `scripts/test/run-bats.sh test/bats/librarian-measure-lesson-transform.bats`

Expected: "a parked candidate is recorded as not judged…" FAILS, because the harness still confirms the candidate through `auto_confirm_one` and judges it. The `confirm_outcome == null` assertions fail as well.

- [ ] **Step 3: Replace the confirm block**

In `plugins/librarian/scripts/measure-lesson-transform.sh`, replace the `if [[ "$CONFIRM_SHAPE" -eq 1 ]]; then … fi` block inside the per-candidate loop (:307-321) with:

```bash
		if [[ "$CONFIRM_SHAPE" -eq 1 ]]; then
			# Judge only what a person could nominate. Since step 5 (ONL-318)
			# nothing unattended confirms a lesson, so nominate is the only
			# way to a jury, and nominate refuses an unscoped candidate and
			# one with an unresolved entry until a person settles it (D6).
			# The unresolved check fails closed: only an object evidence whose
			# unresolved is absent, null or empty clears the candidate.
			case "$(printf '%s' "$candidate" | jq -r '.applies_to.scope.kind // ""' 2>/dev/null)" in
				versioned | no_stack)
					if ! printf '%s' "$candidate" | jq -e '(.evidence | type) == "object"
						and ((.evidence.unresolved // []) | type == "array" and length == 0)' >/dev/null 2>&1; then
						judgeable=0; unjudged_reason="unresolved"
					fi
					;;
				unscoped) judgeable=0; unjudged_reason="unscoped" ;;
				*) judgeable=0; unjudged_reason="not_nominable" ;;
			esac
		fi
```

Then make these changes:
- **Progress marks.** Delete the `elif [[ "$unjudged_reason" == "no_justification" ]]; then printf 'r' >&2` branch, and its comment about the hold and decline policies. Add a branch that prints `u` for `unscoped`, beside the existing `h` for `unresolved`.
- **Refusal block.** Replace the `refusal_reason` block (:362-367) with the following. Keep its `--argjson rr` and `--arg co` uses in the record unchanged, so the fields stay and read `null`.

  ```bash
  	# Nothing refuses a candidate since step 5 (ONL-318), and nothing confirms
  	# one here, but both fields stay in the record so new samples keep the
  	# shape of the committed ones.
  	refusal_reason='null'
  ```

- **Dry run.** Delete the two lines that print `plus one justification call per parked candidate` (:220-221).
- **Header comment.** Rewrite :32-56. Replace the paragraphs "IT JUDGES THE SHAPE PRODUCTION CONFIRMS INTO", "The justification call IS reproduced" and "Nor is a candidate D6 holds" with one paragraph:

  ```text
  # IT JUDGES ONLY WHAT A PERSON COULD NOMINATE. Since step 5 (ONL-318) nothing
  # unattended confirms a lesson, so a person's nominate is the only way to a
  # jury. Nominate refuses an unscoped candidate, and one carrying a stack entry
  # no source could version until a person settles it (D6), so neither is judged
  # here: its record says unjudged_reason "unscoped" or "unresolved". A versioned
  # or no_stack candidate is judged with its scope unchanged. `--raw-scope` turns
  # this off and judges every candidate, as the pre-fix measurements did.
  ```

- **Other comments.** Update any remaining comment in the file that names `auto_confirm_one` or a justification call.

- [ ] **Step 4: Run the file to see it pass**

Run: `scripts/test/run-bats.sh test/bats/librarian-measure-lesson-transform.bats`

Expected: every test passes, with 3 fewer tests than before.

- [ ] **Step 5: Check the harness no longer calls the stage's confirm**

Run: `grep -n 'auto_confirm_one\|auto_justify\|no_justification' plugins/librarian/scripts/measure-lesson-transform.sh`

Expected: no output.

- [ ] **Step 6: Commit**

Commit both files with `/git-workflow:commit`, using the subject `refactor(librarian): measure only lessons a person could nominate`. The body says why: the harness reproduced the shape `auto_confirm_one` confirmed into, and step 5 removes that confirm, so the only way to a jury is a person's nominate, which refuses `unscoped` and unresolved candidates.

---

### Task 3: Reduce the unattended stage to its jury

**Files:**
- Modify:
  - `plugins/librarian/scripts/lib/librarian-lesson-auto.sh`
  - `plugins/librarian/config.json`
  - `test/bus-coverage.json`
- Delete: `test/bats/librarian-lesson-auto-decline.bats`
- Test:
  - `test/bats/librarian-lesson-auto.bats`
  - `test/bats/librarian-lesson-auto-hold.bats`
  - `test/bats/librarian-lesson-pipeline-events.bats`

**Interfaces:**
- Consumes: `seed_confirmed_lesson` from Task 1.
- Produces: `librarian_lesson_auto_stage <key> [session_id]`, which juries only. These functions stop existing:
  - `librarian_lesson_auto_confirm_one`
  - `librarian_lesson_auto_justify`
  - `_librarian_lesson_auto_justify_preamble`
  - `librarian_lesson_auto_justify_fingerprint`
  - `_librarian_lesson_auto_record_refusal`
  - `_librarian_lesson_auto_declines_refusals`
  - `_librarian_lesson_auto_decline`
  - `_librarian_lesson_auto_emit_asserted`

  These remain:
  - `_librarian_lesson_auto_judge`
  - `librarian_lesson_auto_judge_one`
  - `_record_promote_error`
  - `_librarian_lesson_now_ms`

  Check the last one: if it lives in this file, it stays.

- [ ] **Step 1: Write the regression tests**

In `test/bats/librarian-lesson-auto.bats`, add this helper beside `_seed_pending`:

```bash
# A second versioned pending proposal, from a different source artifact, so two
# can coexist.
_seed_pending_other() {
	librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate "$(_versioned)")" "01M3B87J7046SJE5BECNMP671Z"
}

_enable_auto() {
	mkdir -p "${PROJECT_REPO}/.claude"
	jq -cn --argjson cap "${1:-1}" \
		'{librarian: {lesson_auto: {enabled: true, max_juries_per_scan: $cap}}}' \
		> "${PROJECT_REPO}/.claude/settings.json"
	librarian_config_load "$PROJECT_REPO"
}
```

Add these tests:

```bash
# Step 5 (ONL-318): no model decides that a lesson should leave its project
# (ADR-005 D7). Recurrence (step 6) will be the only unattended way in; until
# then the stage confirms nothing, whatever the candidate's scope.
@test "the auto stage confirms no pending candidate, whatever its scope" {
	_auto_setup; _jury_stub; _enable_auto
	v=$(_seed_pending)
	u=$(_seed_pending_unscoped)
	n=$(librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate '{"kind":"no_stack"}' | jq -c '.applies_to.stack = []')" \
		"01M3B87J7046SJE5BECNMP672Z")
	[ -n "$n" ] || return 1
	run librarian_lesson_auto_stage "$PROJECT_KEY"
	[ "$status" -eq 0 ] || return 1
	for id in "$v" "$u" "$n"; do
		jq -e '.status == "pending" and (has("asserted_by") | not)
			and (has("auto_refusal") | not)' \
			"${LESSONS_DIR}/proposals/${id}.json" >/dev/null || return 1
	done
	[ ! -f "${LESSONS_DIR}/declined.jsonl" ]
}

@test "the auto stage juries a model-asserted confirmed lesson" {
	_auto_setup; _jury_stub; _enable_auto
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	run librarian_lesson_auto_stage "$PROJECT_KEY"
	[ "$status" -eq 0 ] || return 1
	jq -e '.status == "approved" or .status == "rejected"' \
		"${LESSONS_DIR}/proposals/${id}.json" >/dev/null
}
```

Check before trusting it: `n` must be a non-empty id. If `librarian_lesson_write_proposal` refuses that `no_stack` shape, read `_LIBRARIAN_LESSON_SCOPE_NO_STACK` in `librarian-lesson-validate.sh` and build the candidate it accepts.

In `test/bats/librarian-lesson-pipeline-events.bats`, add this test under the `librarian.autojury.complete` section:

```bash
@test "a scan over pending candidates asserts nothing and reports zeros" {
	_stub_claude
	_enable_auto 1
	_seed_versioned >/dev/null
	_seed_parked "" 01M3B87J7046SJE5BECNMP671Z >/dev/null
	run librarian_lesson_auto_stage "$PROJECT_KEY"
	[ "$status" -eq 0 ] || return 1
	[ "$(_count librarian.lesson.asserted)" = "0" ] || return 1
	[ "$(_count librarian.autojury.complete)" = "1" ] || return 1
	_events librarian.autojury.complete | jq -e '
		.payload.asserted == 0 and .payload.refused == 0 and .payload.unavailable == 0
		and .payload.juried == 0 and .payload.deferred_by_cap == 0
		and .payload.duration_ms >= 0' >/dev/null
}
```

- [ ] **Step 2: Run them to see them fail**

Run:

```bash
scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-pipeline-events.bats
```

Expected:
- "the auto stage confirms no pending candidate, whatever its scope" FAILS: the versioned candidate is confirmed as model.
- "a scan over pending candidates asserts nothing and reports zeros" FAILS: an asserted event is emitted, `asserted` is 1, and the justify stub answers for the parked one.
- "the auto stage juries a model-asserted confirmed lesson" PASSES already. Loop 2 is unchanged, and this test pins it.

- [ ] **Step 3: Remove loop 1 and the code only it used**

In `plugins/librarian/scripts/lib/librarian-lesson-auto.sh`:

1. In `librarian_lesson_auto_stage`, delete the `local id result asserted=0 refused=0 unavailable=0` line and the `while … done < <(librarian_lesson_list_pending …)` loop. Leave loop 2 as it is (its `local juried=0 deferred=0` and the `while` over confirmed), but declare `local id` there. Replace the emit with:

   ```bash
   	# asserted, refused and unavailable counted what the stage's confirm step
   	# did, and step 5 (ONL-318) removed that step. They stay, always 0, only
   	# because the schema requires them; step 6 drops or repurposes them when
   	# recurrence feeds this stage.
   	librarian_lesson_emit "librarian.autojury.complete" "$(jq -cn \
   		--argjson juried "$juried" --argjson deferred "$deferred" \
   		--argjson duration_ms "$duration_ms" \
   		'{asserted: 0, refused: 0, unavailable: 0,
   		  juried: $juried, deferred_by_cap: $deferred, duration_ms: $duration_ms}')"
   ```

2. Replace the function's header comment, "Auto-confirm every pending candidate, then jury as many as the cap allows.", with:

   ```bash
   # Jury as many model-asserted confirmed lessons as the cap allows. The stage
   # confirms nothing: no model decides that a lesson should leave its project
   # (ADR-005 D7), and recurrence (step 6) is what will feed this jury. Until
   # then a scan juries nothing. A no-op unless lesson_auto.enabled is true, and
   # then it emits nothing, so a scan with no librarian.autojury.complete is a
   # scan where the stage was off.
   ```

   Keep the paragraph about `session_id` and `LIBRARIAN_SESSION_ID` that follows it. In loop 2's long comment, drop the final sentence beginning "Read the envelope's asserted_by, not the candidate's scope kind: version_independent…". Replace it with: "Read the envelope's asserted_by, not the candidate's scope kind: the scope says nothing about who confirmed it."

3. Delete these functions, together with the comment block directly above each one:
   - `librarian_lesson_auto_justify`
   - `_librarian_lesson_auto_justify_preamble`
   - `librarian_lesson_auto_justify_fingerprint`
   - `_librarian_lesson_auto_record_refusal`
   - `_librarian_lesson_auto_declines_refusals`
   - `_librarian_lesson_auto_decline`
   - `_librarian_lesson_auto_emit_asserted`
   - `librarian_lesson_auto_confirm_one`

   Then check that nothing still references them:

   ```bash
   grep -rn 'auto_justify\|justify_fingerprint\|auto_record_refusal\|declines_refusals\|_auto_decline\|emit_asserted\|auto_confirm_one' plugins test scripts
   ```

   The expected output is only lines in tests that Step 4 deletes.

4. Replace the file's header (:1-13) with the following, and keep the ADR-003 paragraph:

   ```bash
   #!/usr/bin/env bash
   # The unattended lesson jury: judges confirmed lessons with nobody present.
   #
   # Everything here makes LLM calls, so it runs ONLY from the detached classify
   # worker — never on the SessionEnd path (ADR-003).
   #
   # It confirms nothing. Since step 5 (ONL-318) the only way into the portable
   # tier is a person's nominate or, from step 6, recurrence (ADR-005 D7). It
   # juries only lessons recorded asserted_by "model", which are judged on the
   # harder rubric (librarian_lesson_rubric_id_for_visibility) and held for the
   # veto window (librarian_lesson_promote). A human-confirmed lesson waits for
   # the attended walk.
   ```

   Delete the justify-prompt comment that followed the old header (:15-31).

5. In `plugins/librarian/config.json`, delete the `"visibility": "org",` and `"on_refusal": "decline",` lines from `lesson_auto`. Before deleting, confirm that nothing else reads them:

   ```bash
   git grep -n 'lesson_auto\.visibility\|lesson_auto\.on_refusal' -- plugins scripts ':!plugins/librarian/docs'
   ```

   Expected: no output.

6. In `test/bus-coverage.json`, move `"librarian.lesson.asserted"` out of `expected` (:55) and into `excluded`, with this reason:

   ```text
   librarian-lesson-auto.sh emitted it from the stage's confirm step and its justify path, and step 5 (ONL-318) retired both: no model decides that a lesson should leave its project (ADR-005 D7). The type stays registered in @onlooker-community/schema so the committed measurements under plugins/librarian/docs/measurements/ and older event logs remain interpretable.
   ```

   Keep `excluded` in the key order it already uses.

- [ ] **Step 4: Delete and rewrite the tests that drove the old stage**

Delete `test/bats/librarian-lesson-auto-decline.bats` with `git rm`.

**In `test/bats/librarian-lesson-auto.bats`:**
- Delete these tests:
  - "auto_justify returns a one-line justification"
  - "auto_confirm_one confirms a parked candidate as model-asserted"
  - "under the hold policy a refusal leaves the candidate pending and writes no decline"
  - "under the hold policy a refusal records the model's reason on the proposal"
  - "a bare REFUSE is still recorded, with no reason"
  - "a refusal never leaves a reason on a confirmed lesson"
  - "the justification prompt asks for a reason with every refusal"
  - "the justification prompt judges the claim, with the rest as evidence"
  - "an empty model response is infrastructure, not a verdict"
  - "auto_confirm_one confirms a versioned candidate as model-asserted, with no model call"
  - "a versioned candidate with an unresolved entry is left for a person"
  - "a no_stack candidate with nothing unresolved confirms as model-asserted, with no model call"
  - "a parked candidate with an unresolved entry makes no justify call"
  - "an unresolved of {} holds the candidate"
  - "an unresolved of 0 holds the candidate"
  - "an evidence that is a string holds the candidate"
  - "an unresolved candidate is held before the visibility check, so no unavailable event"
  - "a candidate written before unresolved existed behaves as it did"
- Delete the helpers only those tests used, such as `_auto_stub`, `_on_refusal`, `_seed_with` and `_claude_marker_stub`, after a `grep` confirms nothing else calls them.
- Rewrite "the jury cap stops after N candidates and declines nothing". Seed with `a=$(_seed_pending); b=$(_seed_pending_other)`, then `seed_confirmed_lesson "$PROJECT_KEY" "$a" org model` and the same for `"$b"`, then run the stage with `max_juries_per_scan: 1`. Keep its three assertions. Rewrite its comment to say the two lessons are seeded already confirmed as model, since the stage no longer confirms anything.
- In "the worker runs no auto stage when lesson_auto is disabled", seeding with `_seed_pending_unscoped` is fine. Leave it.
- If any kind C call from Task 1 remains in this file, its test is a test of `librarian_lesson_confirm`. Leave it for Task 4.

**In `test/bats/librarian-lesson-auto-hold.bats`:**
- Delete these tests:
  - "a refused candidate is not re-justified on the next scan"
  - "a refusal records the fingerprint of the prompt and model that refused it"
  - "a model change re-asks a refused candidate once, then holds again"
  - "the fingerprint changes with the prompt text and with the model"
  - "a refusal recorded without a fingerprint is re-asked"
  - "auto_confirm_one reports a held refusal as skipped, without a call"
  - "auto_confirm_one reports a human hold as skipped, without a call"
  - "skipped candidates emit no assertion and are not counted as refusals"
  - "a private lesson_auto.visibility is refused before any model call"
  - "an unrecognized lesson_auto.visibility is refused before any model call"
- Delete the stub, `_calls` and the settings helpers that only those tests used.
- Rewrite the file's header comment to say it covers the holds `defer` and `withdraw` record, and nominate's clearing of them. Nothing unattended reads a hold until recurrence (step 6), which will.

**In `test/bats/librarian-lesson-pipeline-events.bats`:**
- Delete the five tests under `# --- librarian.lesson.asserted`:
  - "a model assertion emits asserted"
  - "a refusal with a reason emits refused…"
  - "a bare REFUSE emits refused with no reason given"
  - "an empty model response emits unavailable"
  - "a versioned candidate is confirmed and emits asserted"

  Also delete the section header.
- Rewrite "the stage summary counts each outcome and what the cap deferred" as:

  ```bash
  @test "the stage summary counts what it juried and what the cap deferred" {
  	_stub_claude
  	_enable_auto 1
  	a=$(_seed_versioned 01KZ45MKAM734ZS7JK24D2DK0R)
  	b=$(_seed_versioned 01M3B87J7046SJE5BECNMP671Z)
  	seed_confirmed_lesson "$PROJECT_KEY" "$a" org model || return 1
  	seed_confirmed_lesson "$PROJECT_KEY" "$b" org model || return 1
  	run librarian_lesson_auto_stage "$PROJECT_KEY"
  	[ "$status" -eq 0 ] || return 1
  	[ "$(_count librarian.autojury.complete)" = "1" ] || return 1
  	_events librarian.autojury.complete | jq -e '
  		.payload.asserted == 0 and .payload.refused == 0 and .payload.unavailable == 0
  		and .payload.juried == 1 and .payload.deferred_by_cap == 1
  		and .payload.duration_ms >= 0' >/dev/null
  }
  ```

  This relies on Task 1 having made `_seed_versioned` take an artifact id.
- In "a disabled stage emits nothing at all", keep the `librarian.lesson.asserted` count assertion. It still holds and costs nothing.
- In "stage events carry the session the stage was given", replace `_seed_parked >/dev/null` with `id=$(_seed_versioned); seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1`. Remove `librarian.lesson.asserted` from the `for t in …` list.
- In "the pipeline still works when librarian_emit is not sourced", seed the same way if the test needs a lesson to be juried. Read its assertions and keep them true.
- Delete the justify branches from `_stub_claude` (the `refuse-with-reason` and `say-nothing` markers) once no test uses them. Keep the judge branches.

- [ ] **Step 5: Run the three test files**

Run:

```bash
scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-auto-hold.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-pipeline-events.bats
scripts/test/run-bats.sh test/bats/librarian-classify-worker.bats
```

The fourth command runs `librarian-classify-worker.bats` if that file exists. Check with `ls test/bats/*classify-worker*`, and run whatever file covers the worker.

Expected: every test passes.

- [ ] **Step 6: Run the full suite and the bus gate**

Run: `npm test && npm run test:bus`

Expected: everything passes except the one environmental ACL test. `test:bus` reports no registered type outside `expected` and `excluded`. Note that `test:bus` refuses to check coverage when the bats run exited 1. If the ACL test is the only failure, say so in the report, along with which part of the bus check couldn't run. CI runs it.

- [ ] **Step 7: Lint and commit**

Run:

```bash
npm run lint:bats-assertions
shellcheck -S error plugins/librarian/scripts/lib/librarian-lesson-auto.sh
```

Commit with `/git-workflow:commit`, using the subject `feat(librarian): stop confirming lessons unattended`, with no `!`: a breaking marker majors the root package. The body says why: ADR-005 D7 makes nomination and recurrence the only ways into the portable tier, and the stage's confirm step and justify path let a model decide on its own that a lesson should leave its project. `lesson_auto` now only juries, and `lesson.asserted` stays registered but unemitted.

---

### Task 4: Delete `librarian_lesson_confirm`

**Files:**
- Modify:
  - `plugins/librarian/scripts/lib/librarian-lesson-review.sh`, deleting :130-253 (the `librarian_lesson_confirm` comment block and function) and rewriting the `_librarian_lesson_confirm_write` header;
  - `plugins/librarian/scripts/lib/librarian-cli.sh`, only where a comment names `librarian_lesson_confirm`.
- Test:
  - `test/bats/librarian-lesson-review.bats`
  - `test/bats/librarian-lesson-auto.bats`
  - `test/bats/librarian-lesson-auto-hold.bats`
  - any other file the grep in Step 1 finds

**Interfaces:**
- Consumes: `seed_confirmed_lesson` (Task 1), and `librarian_lesson_nominate <key> <lesson_id> <visibility> <versions_json> <topics_json> [claim] [rationale] [drops_json]` (existing).
- Produces: no `librarian_lesson_confirm` anywhere in `plugins/` or `test/`.

- [ ] **Step 1: List the remaining callers**

Run: `git grep -n 'librarian_lesson_confirm\b' -- plugins test scripts ':!plugins/librarian/docs/measurements'`

Expected: the function itself, the kind C tests from Task 1, and comments. Record the list in the report.

- [ ] **Step 2: Sort the kind C tests into delete or retarget**

**Delete** a test whose subject exists only in confirm:
- a justification, or a rewrite to `version_independent`;
- the refusal of private plus `version_independent`;
- the refusal of a justification on `no_stack`;
- the "requires a justification" refusal for `unscoped`;
- the `asserted_by` value check;
- the refusal of a model's claim or rationale edit.

**Retarget to nominate** a test whose subject still exists in production through `librarian_lesson_nominate`, and that `test/bats/librarian-lesson-nominate.bats` doesn't already cover:
- the invalid-visibility refusal (`""` and `"everyone"`);
- the status-transition guards, which are re-confirming the same lesson (idempotent), a contradictory re-confirm, a passed lesson and a kept-local lesson;
- a claim or rationale edit, which records `confirm_edits`, and its undo by withdraw;
- a confirm that clears `.auto_hold`.

For each candidate to retarget, first `grep` nominate.bats for an equivalent test. If one exists, delete the confirm test instead. Retarget like this, seeding with `_seed_observed` so nominate has a scope to derive:

```bash
# before
id=$(_seed_pending)
run librarian_lesson_confirm "$PROJECT_KEY" "$id" "everyone"
# after
id=$(_seed_observed)
run librarian_lesson_nominate "$PROJECT_KEY" "$id" "everyone" '{}' '[]'
```

```bash
# before
librarian_lesson_confirm "$PROJECT_KEY" "$id" "org" "" human "corrected claim" ""
# after
librarian_lesson_nominate "$PROJECT_KEY" "$id" "org" '{}' '[]' "corrected claim" ""
```

Keep each retargeted test's assertions. Where an error message differs, assert nominate's real message, which you can read in `librarian_lesson_nominate`. Don't loosen an assertion to just "fails". Rename each retargeted test from "confirm …" to "nominate …".

In `test/bats/librarian-lesson-auto-hold.bats`, replace "a human confirm clears the hold" and "a human confirm without a justification clears the hold too" with one test. Skip this if nominate.bats already proves that nominate clears `.auto_hold`.

```bash
@test "a person's nominate clears the hold" {
	id=$(_seed_versioned)
	librarian_cli lessons defer "$id" >/dev/null || return 1
	jq -e 'has("auto_hold")' "$(_proposal "$id")" >/dev/null || return 1
	librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' || return 1
	jq -e '(has("auto_hold") | not) and .status == "confirmed"' "$(_proposal "$id")" >/dev/null
}
```

Read how the existing defer tests in that file call defer, and match their form. If `_seed_versioned`'s candidate has no `observed_on`, nominate may derive `unscoped` and refuse. In that case seed a candidate that carries `evidence.observed_on = {vite: {version: "5.4.21", source: "manifest", basis: "head"}}` and `evidence.unresolved = []`, as review.bats's `_seed_observed` does.

In `test/bats/librarian-lesson-auto.bats`, delete "confirm records asserted_by human by default" and "confirm records asserted_by model when told". The helper now records `asserted_by`, and the rubric-selection tests that follow them depend on it.

- [ ] **Step 3: Delete the function**

In `plugins/librarian/scripts/lib/librarian-lesson-review.sh`, delete `librarian_lesson_confirm` and the comment block above it. That block starts at "# Usage: librarian_lesson_confirm" and includes the paragraphs on justification, `asserted_by` and claim edits; scroll up to where the previous function ends.

Replace the header of `_librarian_lesson_confirm_write` ("The confirm transition and write, shared by confirm and nominate. …") with:

```bash
# The confirm transition and write. Nominate calls it with asserted_by "human"
# once it has built the candidate as it should be confirmed; recurrence (step 6)
# will call it with its own. candidate_before is "" when the caller changed
# nothing. edited_fields is a JSON array, [] for none.
```

In the same function, the comment on the `.candidate` assignment mentions "a version_independent rewrite". Change it to "a rewrite that changes the scope's kind".

- [ ] **Step 4: Run the affected files and the full suite**

Run:

```bash
scripts/test/run-bats.sh test/bats/librarian-lesson-review.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-nominate.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-auto-hold.bats
npm test
```

Expected: every test passes except the environmental ACL test. Then confirm the function is gone:

```bash
git grep -n 'librarian_lesson_confirm\b' -- plugins test scripts ':!plugins/librarian/docs/measurements'
```

Expected: no output.

- [ ] **Step 5: Lint and commit**

Run: `npm run lint:bats-assertions && shellcheck -S error plugins/librarian/scripts/lib/librarian-lesson-review.sh`

Commit with `/git-workflow:commit`, using the subject `refactor(librarian): delete librarian_lesson_confirm`. The body says why: with the stage's confirm step gone nothing in production called it, and it was the only code that wrote `version_independent` or `asserted_by: model`. Tests of transitions nominate shares now drive nominate.

---

### Task 5: Accept `version_independent` only when reading stored data

**Files:**
- Modify:
  - `plugins/librarian/scripts/lib/librarian-lesson-validate.sh` (:225-253)
  - `plugins/librarian/scripts/lib/librarian-lesson-rubric.sh` (:124-140)
  - `plugins/librarian/config.json` (the three `scope_accuracy` descriptions, at :54, :80 and :112 or nearby)
- Test:
  - `test/bats/librarian-lesson-review.bats`
  - `test/bats/librarian-lesson-judge.bats`
  - `test/bats/librarian-lesson-auto.bats`
  - `test/node/lesson-validate-agreement.test.mjs`

**Interfaces:**
- Consumes: Task 4, so that no code writes `version_independent`.
- Produces: `librarian_lesson_validate_confirmed` accepts `versioned` and `no_stack` only. `librarian_lesson_judge_prompt` gives no framing for `version_independent`. No rubric text mentions `version_independent`.

- [ ] **Step 1: Change the tests first**

In `test/bats/librarian-lesson-review.bats`, replace "confirmed validator accepts version_independent with a justification" (:37) with:

```bash
@test "confirmed validator refuses version_independent, even with a justification" {
	# Since step 5 (ONL-318) a confirmed scope is derived, never asserted.
	# Stored version_independent lessons stay readable; none can be confirmed.
	run librarian_lesson_validate_confirmed "$(_candidate "$(_indep)")"
	[ "$status" -ne 0 ]
}
```

Leave the two tests below it ("…an empty justification", "…no justification key") as they are, because they still expect a refusal. Leave "the transform validator still refuses version_independent".

In `test/bats/librarian-lesson-judge.bats`, add this test beside the existing test that keeps the three `scope_accuracy` descriptions identical:

```bash
@test "no lesson rubric's scope_accuracy mentions version_independent" {
	run jq -r '.librarian.lesson_judging.rubrics[]
		| .criteria[] | select(.name == "scope_accuracy") | .description' \
		"${REPO_ROOT}/plugins/librarian/config.json"
	[ "$status" -eq 0 ] || return 1
	[ "$(printf '%s\n' "$output" | grep -c .)" -eq 3 ] || return 1
	[[ "$output" != *version_independent* ]]
}
```

Match the path that test file already uses to reach the config, and the shape of the rubric objects (`.criteria[]` with `.name`), which you can read in `config.json`.

In `test/bats/librarian-lesson-auto.bats`, replace "the judge prompt frames a version_independent scope as a model's assertion" (:656) with:

```bash
@test "the judge prompt makes no assertion about a stored version_independent scope" {
	rubric=$(librarian_lesson_rubric_by_id lesson-promotion-public-auto)
	run librarian_lesson_judge_prompt \
		"$(_candidate '{"kind":"version_independent","justification":"j"}')" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" != *"A MODEL asserted"* ]]
}
```

Use whatever rubric-lookup call the deleted test used. Read it before replacing it.

In `test/node/lesson-validate-agreement.test.mjs`, replace the test "agrees with the schema on a well-formed version_independent candidate" with:

```javascript
  // The one deliberate disagreement. The vendored contract still allows
  // version_independent, because stored lessons carry it, but since step 5
  // (ONL-318) the confirm gate refuses it: a confirmed scope is derived, never
  // asserted. Any other disagreement is drift.
  it('differs from the schema on version_independent, by design since step 5', () => {
    const candidate = baseCandidate();
    candidate.applies_to.scope = {
      kind: 'version_independent',
      justification: 'git aborts checkout on a dirty tree regardless of version.',
    };
    assert.equal(jqAccepts(candidate, 'librarian_lesson_validate_confirmed'), false);
    assert.equal(schemaAccepts(candidate), true);
  });
```

- [ ] **Step 2: Run them to see them fail**

Run:

```bash
scripts/test/run-bats.sh test/bats/librarian-lesson-review.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-judge.bats
scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats
node --test test/node/lesson-validate-agreement.test.mjs
```

Expected: each of the four new or replaced tests FAILS. The gate still accepts `version_independent`, the rubric text still mentions it, and the prompt still says "A MODEL asserted".

- [ ] **Step 3: Narrow the gate, the rubric and the prompt**

In `librarian_lesson_validate_confirmed` (`librarian-lesson-validate.sh`), set `scope_clause` to:

```bash
	# versioned or no_stack: both are derived from what Observe read (D4, D5),
	# so a confirmed scope is never asserted. unscoped is a pending-only shape.
	# version_independent is no longer confirmable since step 5 (ONL-318); stored
	# lessons that carry it are read through the vendored contract, which still
	# allows it.
	local scope_clause='
		(
			('"${_LIBRARIAN_LESSON_SCOPE_VERSIONED}"')
			or ('"${_LIBRARIAN_LESSON_SCOPE_NO_STACK}"')
		)
	'
```

Then rewrite the comment above the function (:225-234). The paragraph beginning "The two are NOT redundant…", which contrasts what a human may assert with what a model may assert, becomes:

```bash
# This and librarian_lesson_validate_candidate differ only in the scope they
# allow: the transform's pending candidate may still be unscoped, which nominate
# refuses, and a confirmed one may not. Neither allows version_independent.
```

In `librarian_lesson_judge_prompt` (`librarian-lesson-rubric.sh`), delete the `version_independent)` case arm. Rewrite the comment above the `case`:

```bash
	# What the judges are told about the scope must be true of the scope they
	# are handed. The transform derives a versioned scope by a fixed rule from
	# versions Observe read (D4), and a no_stack one names no tool at all.
	# Any other kind, such as a stored version_independent, gets no framing.
```

In `plugins/librarian/config.json`, remove the sentence `For a version_independent scope, judge whether it is TRUE that the lesson holds regardless of version.` from all three `scope_accuracy` descriptions, and the single space before it goes too. The three descriptions must stay byte-identical. Check that they still parse:

```bash
jq '.librarian.lesson_judging.rubrics[].criteria[] | select(.name=="scope_accuracy") | .description' plugins/librarian/config.json | sort -u | wc -l
```

Expected: `1`.

- [ ] **Step 4: Run the tests to see them pass**

Run: `npm test`

Expected: everything passes except the environmental ACL test. That includes `lesson-validate-agreement.test.mjs` and `lesson-schema-drift.test.mjs`, which are unchanged and still see the vendored schema's two branches.

- [ ] **Step 5: Lint and commit**

Run: `npm run lint:bats-assertions && npm run lint && shellcheck -S error plugins/librarian/scripts/lib/librarian-lesson-validate.sh plugins/librarian/scripts/lib/librarian-lesson-rubric.sh`

If `npm run lint` doesn't exist, run the biome lint script that `npm run test:ci` names.

Commit with `/git-workflow:commit`, using the subject `feat(librarian): refuse version_independent at confirm`. The body says why: since step 5 a confirmed scope is derived, never asserted, so the confirm gate, the rubric and the judge prompt no longer describe an assertion nothing makes. The vendored contract still allows the kind, because 10 approved lessons in this repo's pool carry it, and the agreement test names that one disagreement.

---

### Task 6: Say what the unattended path does now

**Files:**
- Modify:
  - `plugins/librarian/skills/librarian/SKILL.md` (:12, :97, :108, :113, :198-202, and any other sentence `grep` finds)
  - `docs/lesson-promotion-pipeline.md` (:63, :90)
  - `plugins/librarian/docs/adr/005-evidence-not-argument-makes-a-lesson-portable.md` (:100-101, :113)
  - `plugins/librarian/scripts/lib/librarian-lesson-transform.sh` (:235-236)
  - `plugins/librarian/scripts/lib/librarian-cli.sh` (:437-439, :867-869, :1199-1202, or wherever those comments now sit)

**Interfaces:**
- Consumes: Tasks 1-5.
- Produces: prose that matches the code. Every line in the list below is checked with `grep`.

- [ ] **Step 1: Find every stale sentence**

Run:

```bash
git grep -n -i 'justif\|version.independen\|auto.confirm\|confirm_one\|on_refusal\|lesson_auto\.visibility\|asserts\? .*version' -- plugins/librarian/skills plugins/librarian/scripts docs/lesson-promotion-pipeline.md plugins/librarian/docs/adr/005-evidence-not-argument-makes-a-lesson-portable.md plugins/librarian/README.md
```

Each hit either describes stored data, in which case leave it, or describes a path that no longer exists, in which case fix it. Record the decision for each hit in the report.

- [ ] **Step 2: Rewrite SKILL.md**

Replace :12, starting at the sentence "But when a project turns on `lesson_auto.enabled`…" and continuing to the end of the paragraph, with:

```markdown
When a project turns on `lesson_auto.enabled`, the detached worker (never this skill) may jury a lesson recorded `asserted_by: model` with no human present, and hold an approval behind a veto window (`/librarian lessons queue`, `/librarian lessons veto`). Since step 5 of ADR-005's rollout nothing unattended confirms a lesson, so until recurrence (step 6) feeds that jury it has nothing to judge, and every lesson that leaves this project is one you nominated.
```

In :97, replace the `refused:` sentences ("If `show` prints a `refused:` line … answer that objection.") with:

```markdown
If `show` prints a `refused:` line, it is history: a retired unattended path declined that candidate, and nothing asks the user to answer it.
```

In the same paragraph:
- replace "since it is why the unattended path has not touched it" with "a hold is a person's 'not yet', and recurrence will respect it";
- replace "The unattended path never confirms such a candidate (D6), so the user is its only way out;" with "Nothing confirms such a candidate until a person settles the entry (D6), so the user is its only way out;".

In :108, replace "and that the unattended path will leave it alone until they decide" with "and that it records a hold recurrence will respect".

Replace the whole paragraph at :113 ("**Which decisions hold when the unattended path is on.** …") with:

```markdown
**Which decisions hold when the unattended path is on.** With `lesson_auto.enabled`, a scan confirms nothing: only a person's nominate sends a lesson toward the jury until recurrence (step 6). `defer` and `withdraw` still record a hold, so the candidate stays pending for the user and recurrence will skip it; a later `nominate` by the user clears the hold. `pass` is the durable "never share this". A held candidate is still the user's to decide; nothing releases it automatically.
```

Delete the closing note at :198-202 ("`scope_accuracy` is the criterion that matters most on a `version_independent` candidate…").

In the `lessons judge` steps, look at the sentence at :144 about "a lesson the unattended path asserted (`asserted_by: model`)". Keep it if it explains the rubric choice. It's still true, since loop 2 juries such lessons. Reword "asserted" to "confirmed as" if it now reads as though a model asserts scope.

- [ ] **Step 3: Update the pipeline doc, ADR-005 and the code comments**

`docs/lesson-promotion-pipeline.md`:
- At :63, rewrite the sentence about independence carrying a justification. It now says: a confirmed lesson's scope is `versioned` or `no_stack`, derived from the versions Observe read, and since step 5 nothing confirms `version_independent`. Lessons stored with it stay valid.
- At :90, change the `applies_to.scope` row to: `` `{kind: "versioned", versions}` or `{kind: "no_stack"}` (stored lessons may carry the retired `{kind: "version_independent", justification}`) ``.
- At :154, leave the sentence about past unattended approvals as it is. It describes history.

ADR-005:
- In the Rollout list, change line 5 to: `5. Done. The retirement of the justify path and the unattended confirm (D9, ONL-318).`
- Replace the Negative bullet at :100-101 ("The justify path still runs under `lesson_auto.enabled` until rollout step 5 removes it. …") with:

  ```text
  - From step 5 to step 6 nothing unattended confirms a lesson, so `lesson_auto` has nothing to
    jury until recurrence feeds it. Step 5 also removed the plain auto-confirm of fully resolved
    candidates, which D9 did not name, because it let a model confirm a lesson with no recurrence.
  ```

- Check the ONL-198 bullet that follows and keep it.

`librarian-lesson-transform.sh` :235-236: rewrite the `proposed:<ulid>:unscoped` comment. It should say the candidate is pending with no derivable range, and that a person resolves it at nominate (`--version`, `--topic`, `--drop`) or keeps it local. Nothing is "parked" for a justification.

`librarian-cli.sh`: fix each comment from Step 1 that describes the auto-confirm or the justify path. Leave the `refused:` display code and its comment. If the comment says the line is for candidates the unattended path refused, add "(a path retired in step 5)".

- [ ] **Step 4: Check that nothing stale remains**

Re-run the `git grep` from Step 1. Expected: every remaining hit is one you recorded as describing stored data or history.

Then run the full gate:

```bash
npm run test:ci
```

Expected: everything passes except the environmental ACL test. `skill-blocks-source-what-they-call.bats` and `skill-blocks-run-under-bash.bats` pass, which shows the SKILL.md edits changed no shell block. Also check `npm run lint:agents-mirror` if CLAUDE.md changed. It shouldn't have.

- [ ] **Step 5: Commit**

Commit with `/git-workflow:commit`, using the subject `docs(librarian): say the unattended path confirms nothing`. The body says why: SKILL.md, the pipeline doc and ADR-005 still described an unattended confirm and a justify path that step 5 removed, and the walk would have told the user that the unattended path might confirm their candidates.
