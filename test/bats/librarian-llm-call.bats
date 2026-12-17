#!/usr/bin/env bats

# Librarian's three model calls go through the shared wrapper (ONL-375), each
# under its own purpose: the classifier, the lesson transform, and the
# auto-jury's judges.
#
# librarian_emit takes the session as an argument, so the wrapper reaches it
# through librarian_llm_emit, which supplies the classify worker's
# $SESSION_ID. librarian_emit is replaced with a recorder after the libs load,
# so each case reads the session and payload the adapter passed on.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/llm-events.jsonl"
	: > "$ONLOOKER_EVENTS_LOG"
	export STUB_ARGS="${BATS_TEST_TMPDIR}/claude-args"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	# A reply each caller can parse: the classifier's shape, which is also a
	# JSON object for the transform and the judge.
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		printf '%s\n' "$@" > "$STUB_ARGS"
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({type: "project", title: "t", body: "b", confidence: 0.8} | tojson),
			usage: {input_tokens: 7, cache_read_input_tokens: 15799, output_tokens: 50,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 2500}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		for lib in librarian-config librarian-emit librarian-classifier \
		           librarian-lesson-transform librarian-lesson-auto; do
			# shellcheck disable=SC1090
			source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/${lib}.sh"
		done
		librarian_emit() {
			jq -cn --arg t "$1" --arg sid "$2" --argjson p "$3" \
				'{plugin: "librarian", event_type: $t, session_id: $sid, payload: $p}' >> "$ONLOOKER_EVENTS_LOG"
		}
		SESSION_ID="sess-worker-1"
		artifact='{"kind":"decision","summary":"s","detail":"d","files":[],"session_id":"sess-a","created_at":"2026-12-17T00:00:00Z"}'
		case "$1" in
		classify) librarian_classifier_call "$artifact" claude-haiku-4-5-20251001 "" ;;
		transform) librarian_lesson_call "$artifact" claude-haiku-4-5-20251001 ;;
		judge) _librarian_lesson_auto_judge tribunal-judge-standard "judge this" claude-haiku-4-5-20251001 ;;
		esac
	DRV
	chmod +x "$DRIVER"
}

_drive() {
	run env PATH="${STUB_BIN}:${PATH}" CLAUDE_CODE_EXECPATH="" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" STUB_ARGS="$STUB_ARGS" \
		bash "$DRIVER" "$1"
}

_last_llm_event() {
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1
}

@test "the classifier records its call as memory_classify, in the worker's session" {
	_drive classify
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	printf '%s' "$output" | jq -e '.type == "project"' >/dev/null || return 1
	await_events onlooker.llm.completed 1 10 || return 1
	_last_llm_event | jq -e '.session_id == "sess-worker-1"
		and .payload.purpose == "memory_classify" and .payload.cache_write_1h == 2500' >/dev/null
}

@test "the lesson transform records its call as lesson_transform" {
	_drive transform
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	[ -n "$output" ] || return 1
	await_events onlooker.llm.completed 1 10 || return 1
	_last_llm_event | jq -e '.payload.purpose == "lesson_transform"' >/dev/null
}

@test "a judge records its call as lesson_judge, with its agent, turns and tribunal enabled" {
	_drive judge
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	[ -n "$output" ] || return 1
	await_events onlooker.llm.completed 1 10 || return 1
	_last_llm_event | jq -e '.payload.purpose == "lesson_judge"' >/dev/null || return 1
	grep -qx 'tribunal-judge-standard' "$STUB_ARGS" || return 1
	[ "$(sed -n '3p' "$STUB_ARGS")" = "4" ] || return 1
	sed -n '5p' "$STUB_ARGS" | jq -e '.disableAllHooks == true
		and .enabledPlugins["tribunal@onlooker-community"] == true' >/dev/null
}
