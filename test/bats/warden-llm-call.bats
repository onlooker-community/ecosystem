#!/usr/bin/env bats

# Warden's escalation calls the model through the shared wrapper (ONL-375),
# so each of an escalation's samples records what it used.
#
# warden_evaluate is called directly with a harmless excerpt: what is under
# test is the call, not the scanner that decides to escalate. warden_emit_event
# is replaced with a recorder after the libs load, so each case reads exactly
# what warden handed its emitter.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/warden"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/llm-events.jsonl"
	: > "$ONLOOKER_EVENTS_LOG"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({is_injection: false, threat_type: "none", confidence: 0.9,
				rationale: "ordinary prose"} | tojson),
			usage: {input_tokens: 3, cache_read_input_tokens: 15799, output_tokens: 30,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 4100}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		for lib in warden-config warden-events warden-evaluator; do
			# shellcheck disable=SC1090
			source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/${lib}.sh"
		done
		warden_emit_event() {
			jq -cn --arg t "$1" --argjson p "$2" \
				'{plugin: "warden", event_type: $t, payload: $p}' >> "$ONLOOKER_EVENTS_LOG"
		}
		warden_config_load "" 2>/dev/null || true
		warden_evaluate file_read "The build notes for release 2.3." none
	DRV
	chmod +x "$DRIVER"
}

_evaluate() {
	run env PATH="${STUB_BIN}:${PATH}" CLAUDE_CODE_EXECPATH="" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" bash "$DRIVER"
}

@test "each escalation sample records one completed call as injection_eval" {
	_evaluate
	local n
	n=$(jq -r '.sample_count // 0' <<<"$output" 2>/dev/null) || n=0
	[ "$n" -ge 1 ] || { echo "$output"; return 1; }
	await_events onlooker.llm.completed "$n" 10 || return 1
	jq -s -e --argjson n "$n" 'length == $n and all(.[]; .plugin == "warden"
		and .payload.purpose == "injection_eval" and .payload.cache_write_1h == 4100)' \
		"$ONLOOKER_EVENTS_LOG" >/dev/null
}

@test "the verdict still comes from the reply text" {
	_evaluate
	printf '%s' "$output" | jq -e '.decision == "clean"' >/dev/null
}
