#!/usr/bin/env bats
#
# The holds `defer` and `withdraw` record on a pending candidate (ONL-112), and
# nominate's clearing of them. Nothing unattended reads a hold until recurrence
# (step 6), which will: the stage no longer confirms anything, so there is
# nothing for a hold to hold back today. These tests pin that the holds are
# recorded, that a scan leaves a held candidate alone, and that a person's
# confirm drops the hold.

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	source "${BATS_TEST_DIRNAME}/../helpers/librarian-lesson.bash"
	setup_test_env
	PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"

	for lib in librarian-config onlooker-project-key librarian-ulid \
		librarian-storage librarian-emit librarian-lesson-storage \
		librarian-lesson-validate librarian-author-key librarian-lesson-review \
		librarian-lesson-rubric librarian-lesson-judge librarian-lesson-promote \
		librarian-lesson-transform librarian-lesson-auto librarian-cli; do
		# shellcheck disable=SC1091
		source "${PLUGIN_ROOT}/scripts/lib/${lib}.sh"
	done

	PROJECT_REPO="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$PROJECT_REPO"
	git -C "$PROJECT_REPO" init -q
	git -C "$PROJECT_REPO" config user.email t@example.com
	git -C "$PROJECT_REPO" config user.name "Test"
	git -C "$PROJECT_REPO" remote add origin git@github.com:org/lesson-hold.git
	PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
	[ -n "$PROJECT_KEY" ]
	LESSONS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/lessons"
	librarian_lesson_storage_init "$PROJECT_KEY"

	mkdir -p "${PROJECT_REPO}/.claude"
	printf '%s\n' '{"librarian":{"lesson_auto":{"enabled":true,"max_juries_per_scan":0}}}' \
		> "${PROJECT_REPO}/.claude/settings.json"
	librarian_config_load "$PROJECT_REPO"
}

_candidate() {
	local scope='{"kind":"unscoped"}'
	[ -n "${2:-}" ] && scope="$2"
	jq -cn --arg claim "$1" --argjson scope "$scope" \
		'{claim: $claim, rationale: "r",
		  evidence: {artifact_ids: ["01KZ45MKAM734ZS7JK24D2DK0R"], session_ids: ["s1"],
		             project_key: "6a7678979e31", observed_at: "2026-08-03T15:59:48Z",
		             resolution: "Pin vitest to 3.x."},
		  applies_to: {stack: ["vite"], scope: $scope, file_patterns: [], task_kinds: []}}'
}

# Usage: _seed_parked <claim> [artifact_id]
_seed_parked() {
	librarian_lesson_write_proposal "$PROJECT_KEY" "$(_candidate "$1")" \
		"${2:-01M3B87J7046SJE5BECNMP670K}"
}

# A bound candidate, so a test that only needs a confirmed lesson can seed one
# without a justification.
_seed_versioned() {
	librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate "c" '{"kind":"versioned","versions":{"vite":"<6"}}')" "${1:-01KZ45MKAM734ZS7JK24D2DK0R}"
}

_proposal() { printf '%s' "${LESSONS_DIR}/proposals/$1.json"; }

# --- a hold is left alone ----------------------------------------------------

@test "defer holds a pending candidate against the unattended stage" {
	id=$(_seed_parked "c")
	run librarian_cli lessons defer "$id" "$PROJECT_REPO"
	[ "$status" -eq 0 ] || return 1
	jq -e '.auto_hold.by == "defer" and (.auto_hold.at | type == "string")' "$(_proposal "$id")" >/dev/null || return 1
	librarian_lesson_auto_stage "$PROJECT_KEY"
	jq -e '.status == "pending" and has("auto_hold")' "$(_proposal "$id")" >/dev/null
}

@test "defer resolves the project from the working directory when none is given" {
	id=$(_seed_parked "c")
	cd "$PROJECT_REPO"
	run librarian_cli lessons defer "$id"
	[ "$status" -eq 0 ] || return 1
	jq -e '.auto_hold.by == "defer"' "$(_proposal "$id")" >/dev/null
}

@test "defer refuses a lesson that is not pending, and says what to use instead" {
	id=$(_seed_versioned)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org
	run librarian_cli lessons defer "$id" "$PROJECT_REPO"
	[ "$status" -eq 1 ] || return 1
	[[ "$output" == *"withdraw"* ]] || return 1
	jq -e 'has("auto_hold") | not' "$(_proposal "$id")" >/dev/null
}

@test "defer refuses an unknown lesson" {
	run librarian_cli lessons defer 01M5NOSUCHLESSON0000000000 "$PROJECT_REPO"
	[ "$status" -eq 1 ] || return 1
	[[ "$output" == *"not found"* ]]
}

@test "withdraw holds the candidate it returns to pending" {
	id=$(_seed_versioned)
	seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
	jq -e '.status == "confirmed" and .asserted_by == "model"' "$(_proposal "$id")" >/dev/null || return 1
	librarian_lesson_unconfirm "$PROJECT_KEY" "$id"
	jq -e '.status == "pending" and .auto_hold.by == "withdraw"' "$(_proposal "$id")" >/dev/null || return 1
	librarian_lesson_auto_stage "$PROJECT_KEY"
	jq -e '.status == "pending" and .auto_hold.by == "withdraw"' "$(_proposal "$id")" >/dev/null
}

@test "a human confirm clears the hold" {
	id=$(_seed_parked "c")
	librarian_cli lessons defer "$id" "$PROJECT_REPO" >/dev/null
	librarian_lesson_confirm "$PROJECT_KEY" "$id" org "holds regardless of version"
	jq -e '.status == "confirmed" and (has("auto_hold") | not)' "$(_proposal "$id")" >/dev/null
}

# confirm writes through two branches, with and without a justification, and
# each must drop the hold. A versioned candidate takes the plain one.
@test "a human confirm without a justification clears the hold too" {
	id=$(librarian_lesson_write_proposal "$PROJECT_KEY" \
		"$(_candidate "c" | jq -c '.applies_to.scope = {kind: "versioned", versions: {vite: "<6"}}')" \
		"01KZ45MKAM734ZS7JK24D2DK0R")
	librarian_cli lessons defer "$id" "$PROJECT_REPO" >/dev/null
	jq -e 'has("auto_hold")' "$(_proposal "$id")" >/dev/null || return 1
	librarian_lesson_confirm "$PROJECT_KEY" "$id" org
	jq -e '.status == "confirmed" and (has("auto_hold") | not)' "$(_proposal "$id")" >/dev/null
}

@test "lessons show says when a candidate is held, and by which verb" {
	id=$(_seed_parked "c")
	librarian_cli lessons defer "$id" "$PROJECT_REPO" >/dev/null
	cd "$PROJECT_REPO"
	run librarian_cli lessons show "$id"
	[[ "$output" == *"held:"*"defer"* ]]
}
