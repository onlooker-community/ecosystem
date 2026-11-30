#!/usr/bin/env bats
#
# Task 4: who asserted a lesson's scope, and judging it accordingly. A
# model-asserted lesson is judged against a stricter rubric than a
# human-asserted one, at every tier that runs a jury at all.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	source "${BATS_TEST_DIRNAME}/../helpers/librarian-lesson.bash"
	setup_test_env
	PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
}

_evidence() {
	printf '%s' '{"artifact_ids":["01KZ45MKAM734ZS7JK24D2DK0R"],"session_ids":["s1"],"project_key":"6a7678979e31","observed_at":"2026-08-03T15:59:48Z","resolution":"Pin vitest to 3.x."}'
}

# Usage: _candidate <scope_json>
_candidate() {
	jq -cn --argjson ev "$(_evidence)" --argjson scope "$1" \
		'{claim: "c", rationale: "r", evidence: $ev,
		  applies_to: {stack: ["vite"], scope: $scope, file_patterns: [], task_kinds: []}}'
}

# A parked candidate: the transform could not bind a range and left the scope to
# a human. Legal while pending and nowhere else (ONL-107).
_unscoped() { printf '%s' '{"kind":"unscoped"}'; }

# A bound candidate: needs no justification to confirm.
_versioned() { printf '%s' '{"kind":"versioned","versions":{"vite":"<6"}}'; }

_auto_setup() {
	for lib in onlooker-project-key librarian-ulid librarian-storage \
		librarian-lesson-storage librarian-lesson-validate librarian-config \
		librarian-author-key librarian-lesson-review librarian-lesson-rubric \
		librarian-lesson-judge librarian-lesson-promote librarian-lesson-transform \
		librarian-lesson-auto; do
		# shellcheck disable=SC1091
		source "${PLUGIN_ROOT}/scripts/lib/${lib}.sh"
	done
	PROJECT_REPO="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$PROJECT_REPO"
	git -C "$PROJECT_REPO" init -q
	git -C "$PROJECT_REPO" config user.email t@example.com
	git -C "$PROJECT_REPO" config user.name "Test"
	git -C "$PROJECT_REPO" remote add origin git@github.com:org/lesson-auto.git
	PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
	[ -n "$PROJECT_KEY" ]
	LESSONS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/lessons"
	librarian_lesson_storage_init "$PROJECT_KEY"
	librarian_config_load "$PROJECT_REPO"
}

# Seeds one PARKED pending proposal and prints its id.
_seed_pending_unscoped() {
	librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate "$(_unscoped)")" "01M3B87J7046SJE5BECNMP670K"
}

# A pending proposal with a bound version range — not parked, so auto-confirm
# has nothing to assert.
_seed_pending() {
	librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate "$(_versioned)")" "01KZ45MKAM734ZS7JK24D2DK0R"
}

# _seed_pending with the marker spliced into the candidate's claim, so the
# stubbed `claude` can select a branch on it.
_seed_pending_marked() {
	local marker="$1"
	local candidate
	candidate=$(_candidate "$(_versioned)" | jq -c --arg m "$marker" '.claim = .claim + " " + $m')
	librarian_lesson_write_proposal "$PROJECT_KEY" "$candidate" "01KZ45MKAM734ZS7JK24D2DK0R"
}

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

@test "confirm records asserted_by human by default" {
	_auto_setup
	id=$(_seed_pending_unscoped)
	librarian_lesson_confirm "$PROJECT_KEY" "$id" org "holds regardless of version"
	jq -e '.asserted_by == "human"' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "confirm records asserted_by model when told" {
	_auto_setup
	id=$(_seed_pending_unscoped)
	librarian_lesson_confirm "$PROJECT_KEY" "$id" org "holds regardless of version" model
	jq -e '.asserted_by == "model"' "${LESSONS_DIR}/proposals/${id}.json"
	jq -e '.candidate.applies_to.scope.kind == "version_independent"
	   and (.candidate.applies_to.scope | has("versions") | not)' \
		"${LESSONS_DIR}/proposals/${id}.json"
}

@test "rubric selection is unchanged for a human assertion" {
	_auto_setup
	run librarian_lesson_rubric_id_for_visibility public
	[ "$output" = "lesson-promotion-public" ]
	run librarian_lesson_rubric_id_for_visibility org
	[ "$output" = "lesson-promotion" ]
	run librarian_lesson_rubric_id_for_visibility public human
	[ "$output" = "lesson-promotion-public" ]
}

@test "a model assertion selects the auto rubric at every tier" {
	_auto_setup
	run librarian_lesson_rubric_id_for_visibility public model
	[ "$output" = "lesson-promotion-public-auto" ]
	# org omits disclosure entirely, which does not hold once nobody is present.
	run librarian_lesson_rubric_id_for_visibility org model
	[ "$output" = "lesson-promotion-public-auto" ]
}

@test "private runs no jury even for a model assertion" {
	_auto_setup
	run librarian_lesson_rubric_id_for_visibility private model
	[ -z "$output" ]
}

@test "the auto rubric is defined and strictly harder than the public one" {
	_auto_setup
	auto=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	[ -n "$auto" ]
	human=$(librarian_lesson_rubric_get lesson-promotion-public)
	# Same criteria and weights, every floor at least as high, threshold higher.
	[ "$(printf '%s' "$auto" | jq -c '[.criteria[] | {name, weight}] | sort_by(.name)')" \
	  = "$(printf '%s' "$human" | jq -c '[.criteria[] | {name, weight}] | sort_by(.name)')" ]
	printf '%s' "$auto" | jq -e '.score_threshold == 0.85'
	printf '%s' "$auto" | jq -e '[.criteria[] | .min_pass] | min >= 0.7'
	printf '%s' "$auto" | jq -e '.judge_types | sort == ["adversarial","standard"]'
}

@test "a model-asserted lesson is rejected at a score the human floor would pass" {
	_auto_setup
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" public model
	# scope_accuracy 0.75 clears the human floor (0.70) and fails the model one (0.80).
	verdicts='[{"score":0.9,"passed":true,"judge_type":"standard","criterion_scores":{"grounding":0.9,"scope_accuracy":0.75,"generality":0.9,"disclosure":0.99}},
	           {"score":0.9,"passed":true,"judge_type":"adversarial","criterion_scores":{"grounding":0.9,"scope_accuracy":0.75,"generality":0.9,"disclosure":0.99}}]'
	run librarian_lesson_judge "$PROJECT_KEY" "$id" "$verdicts"
	[ "$status" -eq 0 ]
	jq -e '.status == "rejected" and .verdict.failed_criterion == "scope_accuracy"' \
		"${LESSONS_DIR}/proposals/${id}.json"
}

# ----------------------------------------------------------------------------
# Task 6: auto-jury — dispatch the named judges from bash, and the stage
# driver that runs unattended from the worker.
# ----------------------------------------------------------------------------

# Extend the stub to answer as each judge. `--agent` is how the judge is
# selected, and the stub sees it in its own argv, not in the prompt — so it
# must branch on "$@".
_jury_stub() {
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
agent=""
for ((i = 1; i <= $#; i++)); do
  if [[ "${!i}" == "--agent" ]]; then j=$((i + 1)); agent="${!j}"; fi
done
prompt=$(cat)
pass='{"score":0.93,"passed":true,"judge_type":"TYPE","feedback_summary":"ok","criterion_scores":{"grounding":0.9,"scope_accuracy":0.9,"generality":0.85,"disclosure":0.97}}'
fail='{"score":0.6,"passed":false,"judge_type":"TYPE","feedback_summary":"no","criterion_scores":{"grounding":0.5,"scope_accuracy":0.4,"generality":0.5,"disclosure":0.97}}'
case "$agent" in
  tribunal-judge-standard)    printf '%s' "${pass//TYPE/standard}" ;;
  tribunal-judge-adversarial)
    if [[ "$prompt" == *"adversary-fails"* ]]; then printf '%s' "${fail//TYPE/adversarial}"
    else printf '%s' "${pass//TYPE/adversarial}"; fi ;;
  *) printf '%s' 'The failure is a property of the exec boundary, not of any release.' ;;
esac
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
}

@test "auto_judge_one promotes a candidate both judges pass" {
	_auto_setup; _jury_stub
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	run librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id"
	[ "$status" -eq 0 ]
	[ "$output" = "judged:${id}" ]
	jq -e '.status == "approved"' "${LESSONS_DIR}/proposals/${id}.json"
	# Model-asserted, so it is held rather than shipped (Task 1).
	[ -f "${LESSONS_DIR}/approved_held/${id}.json" ]
	[ ! -f "${LESSONS_DIR}/approved/${id}.json" ]
}

@test "auto_judge_one records a rejection when the adversary fails it" {
	_auto_setup; _jury_stub
	id=$(_seed_pending_marked "adversary-fails")
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	run librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id"
	[ "$output" = "judged:${id}" ]
	jq -e '.status == "rejected"' "${LESSONS_DIR}/proposals/${id}.json"
	[ ! -f "${LESSONS_DIR}/approved_held/${id}.json" ]
}

# Both agents answer "standard" in their own JSON (e.g. one echoed the literal
# "standard|adversarial" template from the prompt, or just got it wrong) — the
# self-reported judge_type is not what librarian_lesson_judge checks against
# the rubric's judge_types. auto_judge_one stamps judge_type from the agent it
# actually dispatched, so the panel is still a proper {standard, adversarial}
# multiset and the candidate is judged rather than falling into
# skipped:unjudged forever.
_jury_stub_self_reports_standard_for_both() {
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s' '{"score":0.93,"passed":true,"judge_type":"standard","feedback_summary":"ok","criterion_scores":{"grounding":0.9,"scope_accuracy":0.9,"generality":0.85,"disclosure":0.97}}'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
}

@test "auto_judge_one still judges a panel when both agents self-report the same judge_type" {
	_auto_setup; _jury_stub_self_reports_standard_for_both
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	run librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id"
	[ "$status" -eq 0 ]
	[ "$output" = "judged:${id}" ]
	jq -e '.status == "approved"' "${LESSONS_DIR}/proposals/${id}.json"
	# The stamped panel carries the dispatched agents' identities, not the
	# self-reported (and here, wrong) "standard"/"standard".
	jq -e '[.verdict.judges[].judge_type] | sort == ["adversarial","standard"]' \
		"${LESSONS_DIR}/proposals/${id}.json"
}

@test "a judge returning nothing leaves the candidate confirmed for a retry" {
	_auto_setup; _jury_stub
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	rm -f "${STUB_BIN}/claude"
	run librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id"
	[ "$output" = "unavailable" ]
	jq -e '.status == "confirmed"' "${LESSONS_DIR}/proposals/${id}.json"
	[ ! -f "${LESSONS_DIR}/declined.jsonl" ]
}

# ONL-194, measured: a judge restating a bash lesson in prose before its fenced
# verdict handed the extractor `{v:-N}` out of `${v:-N}`. That is not JSON, so
# the jury came back unavailable and the candidate was re-juried every scan.
_jury_stub_quotes_expansion_first() {
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s\n\n' 'The claim says ${v:-N} silently substitutes N, and "${v:-N}" under set -u is fine.'
printf '%s\n' '```json'
printf '%s\n' '{"score":0.93,"passed":true,"judge_type":"standard","feedback_summary":"ok","criterion_scores":{"grounding":0.9,"scope_accuracy":0.9,"generality":0.85,"disclosure":0.97}}'
printf '%s\n' '```'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
}

@test "a judge that quotes a parameter expansion before its verdict is still judged" {
	_auto_setup; _jury_stub_quotes_expansion_first
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	run librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id"
	[ "$output" = "judged:${id}" ] || return 1
	jq -e '.status == "approved"' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "the worker runs no auto stage when lesson_auto is disabled" {
	_auto_setup; _jury_stub
	mkdir -p "${PROJECT_REPO}/.claude"
	printf '%s\n' '{"librarian":{"lesson_auto":{"enabled":false}}}' \
		> "${PROJECT_REPO}/.claude/settings.json"
	librarian_config_load "$PROJECT_REPO"
	id=$(_seed_pending_unscoped)
	run librarian_lesson_auto_stage "$PROJECT_KEY"
	[ "$status" -eq 0 ]
	jq -e '.status == "pending"' "${LESSONS_DIR}/proposals/${id}.json"
}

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

# The cap tests exactly what the brief's own assertions would not have caught:
# `-le 2` / `-ge 1` pass even if the cap did nothing at all. The stage confirms
# nothing, so the two lessons are seeded already confirmed as model. With
# max_juries_per_scan=1 it juries exactly ONE and leaves the other confirmed.
@test "the jury cap stops after N candidates and declines nothing" {
	_auto_setup; _jury_stub
	mkdir -p "${PROJECT_REPO}/.claude"
	printf '%s\n' '{"librarian":{"lesson_auto":{"enabled":true,"max_juries_per_scan":1}}}' \
		> "${PROJECT_REPO}/.claude/settings.json"
	librarian_config_load "$PROJECT_REPO"
	a=$(_seed_pending); b=$(_seed_pending_other)
	seed_confirmed_lesson "$PROJECT_KEY" "$a" org model || return 1
	seed_confirmed_lesson "$PROJECT_KEY" "$b" org model || return 1
	run librarian_lesson_auto_stage "$PROJECT_KEY"
	[ "$status" -eq 0 ]
	# Exactly one proposal reached a jury and got a terminal verdict.
	[ "$(jq -r -s '[.[] | select(.status == "approved" or .status == "rejected")] | length' \
		"${LESSONS_DIR}/proposals/"*.json)" -eq 1 ]
	# Exactly one is still confirmed, capped out for the next scan.
	[ "$(jq -r -s '[.[] | select(.status == "confirmed")] | length' \
		"${LESSONS_DIR}/proposals/"*.json)" -eq 1 ]
	# Cost control must never write a decline — a decline is terminal
	# (librarian_lesson_seen reads that file), so capping the jury must not
	# look like judging the candidate that never reached one.
	[ ! -f "${LESSONS_DIR}/declined.jsonl" ]
}

# Fix round 1 (Critical): the jury loop reads the same `confirmed` queue the
# attended `/librarian lessons judge` walk reads, and that walk's SKILL.md
# makes "never dispatch judges without reporting the batch and getting the
# user's go-ahead" a hard invariant — a human-confirmed candidate can sit
# `confirmed` across sessions on purpose, waiting on a human's go-ahead.
# Without a filter, an unattended scan would jury it anyway, and because a
# human-asserted pass is not held, it would land straight in approved/ (the
# live sync directory) with no veto window. The auto stage must only jury
# candidates asserted_by == "model".
@test "the auto stage never juries a human-confirmed candidate" {
	_auto_setup; _jury_stub
	mkdir -p "${PROJECT_REPO}/.claude"
	printf '%s\n' '{"librarian":{"lesson_auto":{"enabled":true}}}' \
		> "${PROJECT_REPO}/.claude/settings.json"
	librarian_config_load "$PROJECT_REPO"
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org
	jq -e '.asserted_by == "human"' "${LESSONS_DIR}/proposals/${id}.json"
	run librarian_lesson_auto_stage "$PROJECT_KEY"
	[ "$status" -eq 0 ]
	jq -e '.status == "confirmed"' "${LESSONS_DIR}/proposals/${id}.json"
	jq -e '.verdict == null' "${LESSONS_DIR}/proposals/${id}.json"
	[ ! -f "${LESSONS_DIR}/approved/${id}.json" ]
	[ ! -f "${LESSONS_DIR}/approved_held/${id}.json" ]
}

# --- judge prompt builder (ONL-110) -----------------------------------------
#
# One builder is shared by the unattended jury, the attended walk (`lessons
# judge-prompt`) and the measurement harness
# (plugins/librarian/scripts/measure-lesson-transform.sh), so all three score
# candidates against the SAME text production dispatches. A harness carrying its own copy
# measures a prompt nobody runs, which is the failure mode these tests exist to
# prevent -- see the last test in this block.

@test "the judge prompt names every rubric criterion with its weight and floor" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public)
	run librarian_lesson_judge_prompt "$(_candidate "$(_versioned)")" "$rubric"
	[ "$status" -eq 0 ] || return 1
	# disclosure is the strictest floor and the one the issue body omitted.
	[[ "$output" == *"disclosure"* ]] || return 1
	[[ "$output" == *"min_pass 0.9"* ]] || return 1
	[[ "$output" == *"grounding"* ]] || return 1
	[[ "$output" == *"scope_accuracy"* ]] || return 1
	[[ "$output" == *"generality"* ]] || return 1
}

@test "the judge prompt defines every criterion, not just names it (1z07vm.6)" {
	# Given only the word, both judges scored `disclosure` as "acknowledges
	# caveats" and floored every candidate in the 2026-10-17 baseline.
	_auto_setup
	local r
	for r in lesson-promotion lesson-promotion-public lesson-promotion-public-auto; do
		rubric=$(librarian_lesson_rubric_get "$r")
		run librarian_lesson_judge_prompt "$(_candidate "$(_versioned)")" "$rubric"
		[ "$status" -eq 0 ] || return 1
		while IFS= read -r d; do
			[ -n "$d" ] || return 1
			[[ "$output" == *"$d"* ]] || { echo "$r: prompt lacks: $d"; return 1; }
		done < <(printf '%s' "$rubric" | jq -r '.criteria[].description')
	done
}

@test "the judge prompt carries the candidate's claim, resolution and scope" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public)
	candidate=$(_candidate "$(_versioned)" | jq -c '.claim = "CLAIM-MARKER"')
	run librarian_lesson_judge_prompt "$candidate" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"CLAIM-MARKER"* ]] || return 1
	[[ "$output" == *"Pin vitest to 3.x."* ]] || return 1
	[[ "$output" == *"versioned"* ]] || return 1
}

# What the prompt tells the judges about the scope has to be true of it. Only a
# version_independent scope is a model's assertion; the transform derives a
# versioned one by D4 from observed versions, and no_stack names no tool.

@test "the judge prompt frames a version_independent scope as a model's assertion" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	run librarian_lesson_judge_prompt \
		"$(_candidate '{"kind":"version_independent","justification":"j"}')" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"A MODEL asserted that this lesson holds regardless of version"* ]] || return 1
	[[ "$output" != *"No model chose"* ]]
}

@test "the judge prompt frames a versioned scope as derived by rule, not asserted" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	run librarian_lesson_judge_prompt "$(_candidate "$(_versioned)")" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" != *"A MODEL asserted"* ]] || return 1
	[[ "$output" == *"No model chose the version ranges"* ]] || return 1
	# The D4 rule itself, both branches, so a judge can check a range by hand.
	[[ "$output" == *">=X.Y.Z <X+1"* ]] || return 1
	[[ "$output" == *">=0.Y.Z <0.Y+1"* ]] || return 1
	[[ "$output" == *"plausibly holds across each range"* ]]
}

@test "the judge prompt says a no_stack claim has no version to judge" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	candidate=$(_candidate '{"kind":"no_stack"}' | jq -c '.applies_to.stack = []')
	run librarian_lesson_judge_prompt "$candidate" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" != *"A MODEL asserted"* ]] || return 1
	[[ "$output" != *"No model chose"* ]] || return 1
	[[ "$output" == *"names no tool, so there is no version to judge"* ]]
}

@test "the judge prompt shows the versions a range was derived from" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	candidate=$(_candidate "$(_versioned)" | jq -c \
		'.evidence.observed_on = {vite: {version: "5.4.21", source: "lockfile", basis: "session_commit"}}
		 | .evidence.unresolved = []')
	run librarian_lesson_judge_prompt "$candidate" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *'observed_on: {"vite":{"version":"5.4.21","source":"lockfile","basis":"session_commit"}}'* ]] || return 1
	# An empty unresolved list is not rendered: there is nothing to say.
	[[ "$output" != *"unresolved"* ]]
}

@test "the judge prompt names the entries no source could version" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	candidate=$(_candidate "$(_versioned)" | jq -c \
		'.applies_to.stack = ["vite", "mystery"]
		 | .evidence.observed_on = {vite: {version: "5.4.21", source: "lockfile", basis: "session_commit"}}
		 | .evidence.unresolved = ["mystery"]')
	run librarian_lesson_judge_prompt "$candidate" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *'the scope does not cover them): ["mystery"]'* ]]
}

@test "the judge prompt frames a person-supplied version as that person's report" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	candidate=$(_candidate "$(_versioned)" | jq -c \
		'.evidence.observed_on = {vite: {version: "5.4.21", source: "person", basis: "machine"}}')
	run librarian_lesson_judge_prompt "$candidate" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *'Entries whose observed_on source is "person" were not read from the project'* ]] || return 1
	[[ "$output" == *"Judge them as that person's report."* ]]
}

@test "the judge prompt omits the person framing when every version was read" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public-auto)
	candidate=$(_candidate "$(_versioned)" | jq -c \
		'.evidence.observed_on = {vite: {version: "5.4.21", source: "lockfile", basis: "session_commit"}}')
	run librarian_lesson_judge_prompt "$candidate" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" != *"person who nominated"* ]]
}

@test "the judge prompt builder refuses missing arguments" {
	_auto_setup
	run librarian_lesson_judge_prompt "" ""
	[ -z "$output" ]
}

@test "auto_judge_one dispatches exactly the prompt the builder returns" {
	_auto_setup
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" public model

	# Capture what the judge actually received on stdin.
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat > "${BATS_TEST_TMPDIR}/dispatched-prompt.txt"
printf '%s' '{"score":0.9,"passed":true,"judge_type":"standard","feedback_summary":"f","criterion_scores":{"grounding":0.9,"scope_accuracy":0.9,"generality":0.9,"disclosure":0.95}}'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"

	librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id" >/dev/null

	candidate=$(jq -c '.candidate' "${LESSONS_DIR}/proposals/${id}.json")
	rubric=$(librarian_lesson_rubric_get \
		"$(librarian_lesson_rubric_id_for_visibility public model)")
	expected=$(librarian_lesson_judge_prompt "$candidate" "$rubric")

	[ -f "${BATS_TEST_TMPDIR}/dispatched-prompt.txt" ] || return 1
	diff <(printf '%s' "$expected") "${BATS_TEST_TMPDIR}/dispatched-prompt.txt"
}

@test "lessons judge-prompt <id> prints exactly what auto_judge_one dispatches" {
	# The attended walk hands its judges this command's output; the
	# unattended jury is dispatched by auto_judge_one. One text, two juries.
	_auto_setup
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/librarian-emit.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/librarian-cli.sh"
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" public model

	# Before the jury runs: recording a verdict moves the lesson on.
	librarian_cli_lessons_judge_prompt "$id" "$PROJECT_REPO" > "${BATS_TEST_TMPDIR}/attended-prompt.txt" || return 1

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat > "${BATS_TEST_TMPDIR}/dispatched-prompt.txt"
printf '%s' '{"score":0.9,"passed":true,"judge_type":"standard","feedback_summary":"f","criterion_scores":{"grounding":0.9,"scope_accuracy":0.9,"generality":0.9,"disclosure":0.95}}'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"

	librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id" >/dev/null

	[ -f "${BATS_TEST_TMPDIR}/dispatched-prompt.txt" ] || return 1
	# The CLI ends its output with a newline; the dispatch pipes it without one.
	diff <(printf '%s' "$(cat "${BATS_TEST_TMPDIR}/attended-prompt.txt")") "${BATS_TEST_TMPDIR}/dispatched-prompt.txt"
}

# --- judge dispatch must be able to answer (ONL-168) ------------------------
#
# tribunal-judge-standard holds Read/Grep/Glob and the adversarial judge also
# holds Bash. Handed a candidate that cites artifact_ids and a project_key, a
# judge spends its turns hunting that evidence on disk and never reaches a
# final message. Measured on a real 1708-byte candidate: --max-turns 1 and
# --max-turns 8 both returned "Reached max turns"; --max-turns 2 plus an
# instruction that the candidate is self-contained returned a full verdict in
# 40s. Both halves are load-bearing, so both are pinned here.

@test "the judge prompt says the candidate is self-contained" {
	_auto_setup
	rubric=$(librarian_lesson_rubric_get lesson-promotion-public)
	run librarian_lesson_judge_prompt "$(_candidate "$(_versioned)")" "$rubric"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"Do NOT use any tools"* ]] || return 1
	[[ "$output" == *"self-contained"* ]]
}

@test "the judge is dispatched with more than one turn" {
	_auto_setup
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${BATS_TEST_TMPDIR}/dispatch-args.txt"
cat > /dev/null
printf '%s' '{"score":0.9,"passed":true,"judge_type":"standard","feedback_summary":"f","criterion_scores":{"grounding":0.9}}'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"

	run _librarian_lesson_auto_judge tribunal-judge-standard "a prompt" "a-model"
	[ "$status" -eq 0 ] || return 1

	args=$(cat "${BATS_TEST_TMPDIR}/dispatch-args.txt")
	[[ "$args" == *"--agent tribunal-judge-standard"* ]] || return 1
	# The defect, pinned: one turn cannot survive a single tool call.
	[[ "$args" != *"--max-turns 1"* ]] || return 1
	turns=$(printf '%s' "$args" | sed -n 's/.*--max-turns \([0-9]*\).*/\1/p')
	[ -n "$turns" ] || return 1
	[ "$turns" -gt 1 ]
}

@test "the judge dispatch still passes the model through" {
	_auto_setup
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${BATS_TEST_TMPDIR}/dispatch-args.txt"
cat > /dev/null
printf '%s' '{"score":0.9,"passed":true,"judge_type":"standard","feedback_summary":"f","criterion_scores":{"grounding":0.9}}'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"

	run _librarian_lesson_auto_judge tribunal-judge-adversarial "a prompt" "pinned-model"
	[ "$status" -eq 0 ] || return 1
	grep -q -- "--model pinned-model" "${BATS_TEST_TMPDIR}/dispatch-args.txt"
}

# ONL-220: a promote that refuses before the pool write leaves the lesson
# judged with no pool entry. The worker used to discard promote's stderr, so
# the reason was lost; it now lands on the envelope as promote_error. The
# author-key failure is one of promote's real pre-write refusals, and the
# override reaches promote because `run` inherits the shell's functions.
@test "auto_judge_one records promote's refusal on the envelope" {
	_auto_setup; _jury_stub
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	librarian_author_key() { return 1; }
	run librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id"
	[ "$output" = "judged:${id}" ]
	local p="${LESSONS_DIR}/proposals/${id}.json"
	jq -e '.status == "approved" and (has("promoted_at") | not)' "$p"
	[ ! -f "${LESSONS_DIR}/approved_held/${id}.json" ]
	jq -e '.promote_error.reason | test("cannot derive an author key")' "$p"
	jq -e '.promote_error.refused_at | type == "string"' "$p"
}

@test "a later successful promote clears the recorded refusal" {
	_auto_setup; _jury_stub
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	librarian_author_key() { return 1; }
	librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id" >/dev/null
	local p="${LESSONS_DIR}/proposals/${id}.json"
	jq -e 'has("promote_error")' "$p"

	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/librarian-author-key.sh"
	run librarian_lesson_promote "$PROJECT_KEY" "$id"
	[ "$status" -eq 0 ]
	jq -e 'has("promoted_at") and (has("promote_error") | not)' "$p"
	[ -f "${LESSONS_DIR}/approved_held/${id}.json" ]
}

@test "a promote that succeeds first time records no refusal" {
	_auto_setup; _jury_stub
	id=$(_seed_pending)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id" >/dev/null
	jq -e 'has("promote_error") | not' "${LESSONS_DIR}/proposals/${id}.json"
}
