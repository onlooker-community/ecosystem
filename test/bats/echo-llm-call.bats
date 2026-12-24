#!/usr/bin/env bats

# Echo's hand-run measurement scripts call the judge through the shared
# wrapper (ONL-375): the same isolation flags as every plugin call, and the
# reply read out of the CLI's JSON result.
#
# Echo lost its emitter when its hooks were retired (ONL-103), and for a while
# these calls recorded nothing, so a measurement run's spend, 30 or more calls,
# never reached the event log. They pass --emit echo_emit_event now.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	load_validate_path

	PLUGIN_ROOT="${REPO_ROOT}/plugins/echo"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

	SUBJECT_DIR="${BATS_TEST_TMPDIR}/subjects"
	mkdir -p "$SUBJECT_DIR"
	printf '# Reviewer\n\nA well-specified agent.\n' > "${SUBJECT_DIR}/one.md"
	printf '# Auditor\n\nAnother one.\n' > "${SUBJECT_DIR}/two.md"
	OUT_DIR="${BATS_TEST_TMPDIR}/out"

	export STUB_ARGS="${BATS_TEST_TMPDIR}/claude-args"
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	# Answers both harnesses: a score for the spread judge, a verdict for the
	# pairwise one.
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		printf '%s\n' "$@" > "$STUB_ARGS"
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({score: 0.8, verdict: "same", passed: true} | tojson),
			usage: {input_tokens: 1, cache_read_input_tokens: 0, output_tokens: 1,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 0}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
	export CLAUDE_CODE_EXECPATH=""
}

@test "the spread harness asks for JSON and still reads each score" {
	run "${PLUGIN_ROOT}/scripts/measure-judge-spread.sh" --samples 4 --out "$OUT_DIR" "${SUBJECT_DIR}/one.md"
	grep -qx -- '--output-format' "$STUB_ARGS" || return 1
	grep -qx 'json' "$STUB_ARGS" || return 1
	# The scores reached the sample file whether or not the statistics, which
	# want spread a constant stub doesn't give, could be drawn from them.
	jq -e '.samples | to_entries[0].value == [0.8, 0.8, 0.8, 0.8]' "${OUT_DIR}/samples.json" >/dev/null
}

@test "the pairwise harness asks for JSON and still reads each verdict" {
	run "${PLUGIN_ROOT}/scripts/measure-pairwise-discrimination.sh" --repeats 1 --out "$OUT_DIR" \
		"${SUBJECT_DIR}/one.md" "${SUBJECT_DIR}/two.md"
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	grep -qx 'json' "$STUB_ARGS" || return 1
	grep -rq '"same"' "$OUT_DIR"
}

@test "each spread sample is recorded as a completed call" {
	run "${PLUGIN_ROOT}/scripts/measure-judge-spread.sh" --samples 4 --out "$OUT_DIR" "${SUBJECT_DIR}/one.md"
	[ -f "${OUT_DIR}/samples.json" ] || return 1
	await_events onlooker.llm.completed 4 20 || return 1
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" \
		| jq -se 'length == 4 and all(.plugin == "echo"
			and .payload.purpose == "judge_spread_measure" and .payload.outcome == "ok")' >/dev/null
}

@test "a pairwise comparison is recorded as a completed call" {
	run "${PLUGIN_ROOT}/scripts/measure-pairwise-discrimination.sh" --repeats 1 --out "$OUT_DIR" \
		"${SUBJECT_DIR}/one.md" "${SUBJECT_DIR}/two.md"
	[ "$status" -eq 0 ] || { echo "$output"; return 1; }
	await_events onlooker.llm.completed 1 20 || return 1
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "echo" and .payload.purpose == "pairwise_measure"' >/dev/null
}

@test "a run started by hand, with no plugin root set, is still recorded" {
	# How these scripts are actually run: from a shell, outside any hook, so
	# CLAUDE_PLUGIN_ROOT is unset and the emitter has to find itself.
	run env -u CLAUDE_PLUGIN_ROOT -u CLAUDE_SESSION_ID \
		"${PLUGIN_ROOT}/scripts/measure-judge-spread.sh" --samples 2 --out "$OUT_DIR" "${SUBJECT_DIR}/one.md"
	[ -f "${OUT_DIR}/samples.json" ] || return 1
	await_events onlooker.llm.completed 2 20 || return 1
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "echo" and .session_id == "unknown"' >/dev/null
}
