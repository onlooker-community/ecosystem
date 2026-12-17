#!/usr/bin/env bats

# Counsel's weekly synthesis calls the model through the shared wrapper
# (ONL-375), so each brief records what it used.
#
# counsel_emit_event is replaced with a recorder after the libs load, so each
# case reads exactly what counsel handed its emitter.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/counsel"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/llm-events.jsonl"
	: > "$ONLOOKER_EVENTS_LOG"
	export STUB_STDIN="${BATS_TEST_TMPDIR}/claude-stdin"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat > "$STUB_STDIN"
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({summary: "a quiet week", patterns: [], recommendations: [],
				wins: [], watch: []} | tojson),
			usage: {input_tokens: 9, cache_read_input_tokens: 15799, output_tokens: 400,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 18000}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/counsel-events.sh"
		source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/counsel-synthesize.sh"
		counsel_emit_event() {
			jq -cn --arg t "$1" --argjson p "$2" \
				'{plugin: "counsel", event_type: $t, payload: $p}' >> "$ONLOOKER_EVENTS_LOG"
		}
		counsel_synthesize "session.start 2026-12-17 sess-1" claude-haiku-4-5-20251001 90
	DRV
	chmod +x "$DRIVER"
}

_synthesize() {
	mkdir -p "${BATS_TEST_TMPDIR}/tmp"
	run env PATH="${STUB_BIN}:${PATH}" CLAUDE_CODE_EXECPATH="" \
		TMPDIR="${BATS_TEST_TMPDIR}/tmp" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" STUB_STDIN="$STUB_STDIN" \
		bash "$DRIVER"
}

@test "a synthesis records one completed call as brief_synthesis" {
	_synthesize
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	await_events onlooker.llm.completed 1 10 || return 1
	tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -e '.plugin == "counsel"
		and .payload.purpose == "brief_synthesis" and .payload.outcome == "ok"
		and .payload.cache_write_1h == 18000 and .payload.output == 400' >/dev/null
}

@test "the synthesis still returns the brief from the reply text" {
	_synthesize
	[ "$status" -eq 0 ] || return 1
	printf '%s' "$output" | jq -e '.summary == "a quiet week"' >/dev/null
}

@test "the prompt reaches claude with the event log in it, and is removed after" {
	# counsel removed its prompt file with a RETURN trap, which under
	# functrace fired inside the wrapper and deleted it before claude read it.
	_synthesize
	[ "$status" -eq 0 ] || return 1
	grep -q '<event_log>' "$STUB_STDIN" || return 1
	grep -q 'session.start 2026-12-17 sess-1' "$STUB_STDIN" || return 1
	[ -z "$(find "${BATS_TEST_TMPDIR}/tmp" -name 'counsel-synth*' 2>/dev/null)" ]
}
