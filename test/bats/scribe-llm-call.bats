#!/usr/bin/env bats

# Scribe's intent extraction calls the model through the shared wrapper
# (ONL-375), so each distill pass records what it used.
#
# scribe_emit_event is replaced with a recorder after the libs load, so each
# case reads exactly what scribe handed its emitter.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/scribe"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/llm-events.jsonl"
	: > "$ONLOOKER_EVENTS_LOG"
	export STUB_STDIN="${BATS_TEST_TMPDIR}/claude-stdin"

	TRANSCRIPT="${BATS_TEST_TMPDIR}/transcript.jsonl"
	printf '%s\n' \
		'{"type":"user","message":{"role":"user","content":"why does the gate block?"}}' \
		'{"type":"assistant","message":{"role":"assistant","content":"because the prior turn is missing"}}' \
		> "$TRANSCRIPT"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat > "$STUB_STDIN"
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({problem: "p", decisions: [], tradeoffs: [], constraints: [],
				out_of_scope: [], summary: "s"} | tojson),
			usage: {input_tokens: 12, cache_read_input_tokens: 15799, output_tokens: 140,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 9000}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/scribe-config.sh"
		source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/scribe-events.sh"
		source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/scribe-extract.sh"
		scribe_emit_event() {
			jq -cn --arg t "$1" --argjson p "$2" \
				'{plugin: "scribe", event_type: $t, payload: $p}' >> "$ONLOOKER_EVENTS_LOG"
		}
		scribe_extract_intent "$1" claude-haiku-4-5-20251001 60
	DRV
	chmod +x "$DRIVER"
}

_extract() {
	mkdir -p "${BATS_TEST_TMPDIR}/tmp"
	run env PATH="${STUB_BIN}:${PATH}" CLAUDE_CODE_EXECPATH="" \
		TMPDIR="${BATS_TEST_TMPDIR}/tmp" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" STUB_STDIN="$STUB_STDIN" \
		bash "$DRIVER" "$TRANSCRIPT"
}

@test "an extraction records one completed call as intent_document" {
	_extract
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	await_events onlooker.llm.completed 1 10 || return 1
	tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -e '.plugin == "scribe"
		and .payload.purpose == "intent_document" and .payload.outcome == "ok"
		and .payload.input == 12 and .payload.cache_write_1h == 9000
		and .payload.output == 140' >/dev/null
}

@test "the extraction still returns the intent JSON from the reply text" {
	_extract
	[ "$status" -eq 0 ] || return 1
	printf '%s' "$output" | jq -e '.problem == "p" and .summary == "s"' >/dev/null
}

@test "the prompt reaches claude, with the transcript in it" {
	# scribe removed its prompt file with a RETURN trap, which under
	# functrace fired inside the wrapper and deleted it before claude read it.
	_extract
	[ "$status" -eq 0 ] || return 1
	grep -q '<session_transcript>' "$STUB_STDIN" || return 1
	grep -q 'why does the gate block?' "$STUB_STDIN"
}

@test "the prompt file is gone after the call" {
	_extract
	[ "$status" -eq 0 ] || return 1
	# The driver's own TMPDIR, so a parallel run's files can't be counted.
	[ -z "$(find "${BATS_TEST_TMPDIR}/tmp" -name 'scribe-extract*' 2>/dev/null)" ]
}
