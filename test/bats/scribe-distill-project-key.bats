#!/usr/bin/env bats

# Which project a distilled document is filed under (ONL-373).
#
# scribe_distill resolves the project key from the cwd Stop reports, which is
# wherever the session's shell is at that moment, not where the session works.
# A `cd` to the folder that holds the repos, or a worktree removed before Stop,
# leaves a cwd that is no git repo. The key came back empty and the document
# went to scribe/unknown/. Each Stop overwrites the same file, so a session
# whose last Stop ran from such a cwd left its final document in unknown/ and a
# stale one in its project.
#
# The fallback is the cwd the session started in: the first cwd its transcript
# records. A resolvable Stop cwd still wins, so a session that moved between
# repos is filed where it is now, as before.
#
# Extraction is stubbed by redefining scribe_extract_intent after sourcing,
# as scribe-distill-worktree.bats does.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/scribe"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"

	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/scribe-config.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/scribe-project-dir.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/scribe-events.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/scribe-extract.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/scribe-distill.sh"

	REPO_A=$(_make_repo a)
	REPO_B=$(_make_repo b)
	KEY_A=$(onlooker_project_key "$REPO_A")
	KEY_B=$(onlooker_project_key "$REPO_B")

	# Stands in for ~/src/github.com/<org>: holds repos, is not one.
	NOT_A_REPO="${BATS_TEST_TMPDIR}/org"
	mkdir -p "$NOT_A_REPO"

	SESSION_ID="scribe-key-session"
	TRANSCRIPT="${BATS_TEST_TMPDIR}/transcript.jsonl"

	scribe_extract_intent() {
		jq -nc '{problem: "a problem", decisions: ["a decision"], tradeoffs: [], outcome: "done"}'
	}

	scribe_config_load "$REPO_A" 2>/dev/null || true
}

_make_repo() {
	local dir="${BATS_TEST_TMPDIR}/$1"
	mkdir -p "$dir"
	git -C "$dir" init -q
	git -C "$dir" remote add origin "git@github.com:org/$1.git"
	printf '%s' "$dir"
}

# _write_transcript <start_cwd> [<first_line>]
# Three user turns, the first recorded in <start_cwd>. A <first_line> is
# written before them, standing in for whatever the transcript opens with.
_write_transcript() {
	local start_cwd="$1" first_line="${2:-}"
	{
		[[ -n "$first_line" ]] && printf '%s\n' "$first_line"
		jq -cn --arg cwd "$start_cwd" '{type: "user", cwd: $cwd, message: {role: "user", content: "first"}}'
		jq -cn --arg cwd "$NOT_A_REPO" '{type: "user", cwd: $cwd, message: {role: "user", content: "second"}}'
		jq -cn --arg cwd "$NOT_A_REPO" '{type: "user", cwd: $cwd, message: {role: "user", content: "third"}}'
	} > "$TRANSCRIPT"
}

@test "a Stop cwd outside any repo files the document under the repo the session started in" {
	_write_transcript "$REPO_A"

	run scribe_distill "$SESSION_ID" "$NOT_A_REPO" "$TRANSCRIPT"
	[ "$status" -eq 0 ] || return 1
	[ "$output" = "${ONLOOKER_DIR}/scribe/${KEY_A}/$(date '+%Y-%m-%d')-${SESSION_ID:0:8}.md" ] || return 1
	[ ! -d "${ONLOOKER_DIR}/scribe/unknown" ]
}

@test "a Stop cwd that no longer exists falls back to the start cwd" {
	_write_transcript "$REPO_A"

	run scribe_distill "$SESSION_ID" "${BATS_TEST_TMPDIR}/removed-worktree" "$TRANSCRIPT"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == "${ONLOOKER_DIR}/scribe/${KEY_A}/"* ]]
}

@test "the fallback document names the start cwd as its project" {
	_write_transcript "$REPO_A"
	local repo_a_real
	repo_a_real=$(cd "$REPO_A" && pwd -P)

	run scribe_distill "$SESSION_ID" "$NOT_A_REPO" "$TRANSCRIPT"
	[ "$status" -eq 0 ] || return 1
	grep -q "$repo_a_real" "$output"
}

@test "a Stop cwd inside a repo still wins over the start cwd" {
	_write_transcript "$REPO_A"

	run scribe_distill "$SESSION_ID" "$REPO_B" "$TRANSCRIPT"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == "${ONLOOKER_DIR}/scribe/${KEY_B}/"* ]]
}

@test "a session that never entered a repo still goes to unknown/" {
	_write_transcript "$NOT_A_REPO"

	run scribe_distill "$SESSION_ID" "$NOT_A_REPO" "$TRANSCRIPT"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == "${ONLOOKER_DIR}/scribe/unknown/"* ]]
}

@test "a torn opening line and a cwd-less one don't stop the start cwd being found" {
	# The transcript is still being written when Stop fires, and its first
	# records (summaries, snapshots) carry no cwd.
	_write_transcript "$REPO_A" '{"type":"summary","summary":"x"}'
	printf '%s\n' '{"type":"user","cwd":"/torn' "$(cat "$TRANSCRIPT")" > "${TRANSCRIPT}.tmp"
	mv "${TRANSCRIPT}.tmp" "$TRANSCRIPT"

	run scribe_distill "$SESSION_ID" "$NOT_A_REPO" "$TRANSCRIPT"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == "${ONLOOKER_DIR}/scribe/${KEY_A}/"* ]]
}
