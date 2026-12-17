#!/usr/bin/env bats

# Compass's evaluator calls the model through the shared wrapper (ONL-375), so
# each of a check's samples records what it used.
#
# Compass is the plugin that spends most often: 5 samples a check, up to 3
# checks a turn. These cases drive the real evaluator against a stub `claude`
# that answers the way the installed CLI does under --output-format json.
#
# compass_emit_event is replaced with a recorder after the libs load, so each
# case reads exactly what compass handed its emitter. The skipped case keeps
# the real emitter, which is what puts onlooker.llm.skipped on the bus,
# validated, for test:bus.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export SESSION_ID="test-session-compass-llm"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/llm-events.jsonl"
	: > "$ONLOOKER_EVENTS_LOG"

	GATE_CWD="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "${GATE_CWD}/.claude"
	EVAL_OUT="${BATS_TEST_TMPDIR}/eval.json"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	export STUB_ENV_DIR="${BATS_TEST_TMPDIR}/stub-env"
	mkdir -p "$STUB_ENV_DIR"
	# The installed CLI's result object, around the score compass parses. A
	# STUB_FAIL run answers as the CLI does for a model it can't use.
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat >/dev/null
		printf 'COMPASS_NESTED=%s\nPWD=%s\n' "${COMPASS_NESTED:-}" "$PWD" > "${STUB_ENV_DIR}/$$"
		if [[ -n "${STUB_FAIL:-}" ]]; then
			jq -cn '{type: "result", is_error: true, num_turns: 1,
				result: "There'"'"'s an issue with the selected model.",
				usage: {input_tokens: 0, cache_read_input_tokens: 0, output_tokens: 0,
					cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 0}},
				modelUsage: {}}'
			exit 1
		fi
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: "{\"score\": 0.9, \"primary_concern\": \"none\", \"one_line_rationale\": \"clear\"}",
			usage: {input_tokens: 3, cache_read_input_tokens: 15799, output_tokens: 8,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 3695}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive-eval.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		for lib in compass-config compass-events compass-sanitizer \
		           compass-transcript compass-evaluator; do
			# shellcheck disable=SC1090
			source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/${lib}.sh"
		done
		if [[ -z "${REAL_EMIT:-}" ]]; then
			compass_emit_event() {
				jq -cn --arg t "$1" --argjson p "$2" \
					'{plugin: "compass", event_type: $t, payload: $p}' >> "$ONLOOKER_EVENTS_LOG"
			}
		fi
		compass_config_load "$GATE_CWD"
		cd "$GATE_CWD" || exit 1
		compass_evaluate Write /tmp/subject.txt write \
			"shall I refactor the parser?" "$(printf 'x%.0s' {1..200})" "$SESSION_ID" > "$EVAL_OUT" || true
	DRV
	chmod +x "$DRIVER"
}

_evaluate() {
	run env PATH="${STUB_BIN}:${PATH}" \
		CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" ONLOOKER_DIR="$ONLOOKER_DIR" HOME="$HOME" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" STUB_ENV_DIR="$STUB_ENV_DIR" \
		SESSION_ID="$SESSION_ID" GATE_CWD="$GATE_CWD" EVAL_OUT="$EVAL_OUT" \
		STUB_FAIL="${STUB_FAIL:-}" CLAUDE_CODE_EXECPATH="" \
		bash "$DRIVER"
}

@test "each of a check's five samples records one completed call through compass's emitter" {
	_evaluate
	await_events onlooker.llm.completed 5 10 || return 1
	[ "$(jq -s 'length' "$ONLOOKER_EVENTS_LOG")" -eq 5 ] || return 1
	jq -s -e 'all(.[]; .plugin == "compass"
		and .payload.purpose == "intent_eval" and .payload.outcome == "ok"
		and .payload.model == "claude-haiku-4-5-20251001"
		and .payload.cache_read == 15799 and .payload.cache_write_1h == 3695
		and .payload.output == 8)' "$ONLOOKER_EVENTS_LOG" >/dev/null
}

@test "the score still comes from the reply text" {
	_evaluate
	jq -e '.decision == "pass" and .confidence == 0.9 and .sample_count == 5' "$EVAL_OUT" >/dev/null
}

@test "a sample the CLI fails is recorded as failed, and the evaluator says why" {
	STUB_FAIL=1 _evaluate
	await_events onlooker.llm.failed 5 10 || return 1
	! grep -q 'onlooker.llm.completed' "$ONLOOKER_EVENTS_LOG" || return 1
	jq -e '.decision == "error"' "$EVAL_OUT" >/dev/null || return 1
	grep -q "There's an issue with the selected model." "$EVAL_OUT"
}

@test "with no claude to run, each sample is recorded as skipped through compass's real emitter" {
	# A PATH with the tools the wrapper and the emitter need, and no claude.
	local tools="${BATS_TEST_TMPDIR}/tools" t
	mkdir -p "$tools"
	for t in node jq; do ln -s "$(command -v "$t")" "${tools}/${t}"; done
	run env PATH="${tools}:/usr/bin:/bin" CLAUDE_CODE_EXECPATH="" REAL_EMIT=1 \
		CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" ONLOOKER_DIR="$ONLOOKER_DIR" HOME="$HOME" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" STUB_ENV_DIR="$STUB_ENV_DIR" \
		SESSION_ID="$SESSION_ID" GATE_CWD="$GATE_CWD" EVAL_OUT="$EVAL_OUT" \
		bash "$DRIVER"
	await_events onlooker.llm.skipped 1 15 || return 1
	grep '"event_type":"onlooker.llm.skipped"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "compass" and .payload.purpose == "intent_eval"
			and .payload.outcome == "skipped" and .payload.output == null' >/dev/null || return 1
	jq -e '.decision == "error"' "$EVAL_OUT" >/dev/null
}

@test "the nested call keeps compass's re-entry guard and its empty run directory" {
	# Run from the repo, the model judged write paths against it (ONL-334), so
	# compass hands the wrapper an empty scratch directory through --cwd.
	_evaluate
	local env_file
	env_file=$(find "$STUB_ENV_DIR" -type f | head -n 1)
	[ -n "$env_file" ] || return 1
	grep -qx 'COMPASS_NESTED=1' "$env_file" || return 1
	grep -qE '^PWD=.*/compass-eval\.[^/]+/cwd$' "$env_file" || { cat "$env_file"; return 1; }
	! grep -q "PWD=.*${GATE_CWD##*/}$" "$env_file"
}
