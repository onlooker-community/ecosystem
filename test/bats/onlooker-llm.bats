#!/usr/bin/env bats

# The shared nested-claude wrapper (ONL-375).
#
# onlooker_llm_call is the one place a plugin starts `claude -p`. It has to
# keep what callers rely on -- stdout is only the reply, the exit code tells a
# timeout from a failure, one stderr line says why -- and add what nothing
# reported before: the tokens each call used.
#
# The stub `claude` prints what the installed CLI (2.1.309) printed for one
# Haiku call with every isolation flag, and for a call to an unknown model.
# Emission is tested through a stub emitter, so each case reads exactly the
# payload the wrapper built. The plugins' real emitters are exercised by their
# own *-llm-call.bats files.

bats_require_minimum_version 1.5.0

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	load_validate_path

	# shellcheck disable=SC1091
	source "${REPO_ROOT}/scripts/lib/onlooker-llm.sh"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	export STUB_ARGS="${BATS_TEST_TMPDIR}/claude-args"
	export STUB_STDIN="${BATS_TEST_TMPDIR}/claude-stdin"
	export STUB_ENV="${BATS_TEST_TMPDIR}/claude-env"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$STUB_ARGS"
cat > "$STUB_STDIN"
printf 'MAX_THINKING_TOKENS=%s\nPWD=%s\n' "${MAX_THINKING_TOKENS:-}" "$PWD" > "$STUB_ENV"
case "${STUB_MODE:-ok}" in
ok)
	printf '%s\n' '{"type":"result","subtype":"success","is_error":false,"num_turns":1,"result":"{\"ok\":true}","total_cost_usd":0.0090129,"usage":{"input_tokens":3,"cache_creation_input_tokens":3695,"cache_read_input_tokens":15799,"output_tokens":8,"cache_creation":{"ephemeral_1h_input_tokens":3695,"ephemeral_5m_input_tokens":0}},"modelUsage":{"claude-haiku-4-5-20251001":{"inputTokens":3,"outputTokens":8,"cacheReadInputTokens":15799,"cacheCreationInputTokens":3695,"costUSD":0.0090129}}}'
	;;
api_error)
	printf '%s\n' '{"type":"result","subtype":"success","is_error":true,"num_turns":1,"result":"There'"'"'s an issue with the selected model (claude-nonexistent-0). It may not exist or you may not have access to it.","usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":0,"cache_creation":{"ephemeral_1h_input_tokens":0,"ephemeral_5m_input_tokens":0}},"modelUsage":{},"terminal_reason":"api_error","api_error_status":404}'
	printf '%s\n' '[claude-code:unrecognized_model] {"model":"claude-nonexistent-0"}' >&2
	exit 1
	;;
error_no_stderr)
	printf '%s\n' '{"type":"result","is_error":true,"num_turns":1,"result":"Not logged in · Please run /login\nsecond line","usage":{},"modelUsage":{}}'
	exit 1
	;;
no_split)
	printf '%s\n' '{"type":"result","is_error":false,"num_turns":1,"result":"fine","usage":{"input_tokens":5,"cache_creation_input_tokens":100,"cache_read_input_tokens":0,"output_tokens":2},"modelUsage":{"claude-haiku-4-5-20251001":{}}}'
	;;
two_models)
	printf '%s\n' '{"type":"result","is_error":false,"num_turns":4,"result":"verdict","usage":{"input_tokens":1,"cache_read_input_tokens":2,"output_tokens":3,"cache_creation":{"ephemeral_1h_input_tokens":0,"ephemeral_5m_input_tokens":4}},"modelUsage":{"claude-haiku-4-5-20251001":{},"claude-sonnet-4-6":{}}}'
	;;
noise)
	printf '%s\n' 'warning: something chatty' '{"type":"result","is_error":false,"num_turns":1,"result":"after noise","usage":{"input_tokens":1,"cache_read_input_tokens":0,"output_tokens":1,"cache_creation":{"ephemeral_1h_input_tokens":0,"ephemeral_5m_input_tokens":0}},"modelUsage":{"claude-haiku-4-5-20251001":{}}}'
	;;
garbage)
	printf 'this is not json\n'
	;;
crash)
	printf 'boom: something broke\n' >&2
	exit 3
	;;
sleep)
	sleep 5
	;;
killed)
	exit 137
	;;
esac
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"

	PROMPT_FILE="${BATS_TEST_TMPDIR}/prompt"
	printf 'Reply with exactly: {"ok":true}' > "$PROMPT_FILE"

	# Writes what it was handed as an event line, so await_events can wait for
	# the detached emit the way it waits for a real one.
	_stub_emit() {
		jq -cn --arg type "$1" --argjson payload "$2" \
			'{event_type: $type, payload: $payload}' >> "$ONLOOKER_EVENTS_LOG"
	}
}

_call() {
	onlooker_llm_call compass intent_eval claude-haiku-4-5-20251001 5 "$PROMPT_FILE" "$@"
}

_last_payload() {
	tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -c '.payload'
}

# --- What callers rely on ----------------------------------------------------

@test "stdout is the reply text and nothing else" {
	run _call
	[ "$status" -eq 0 ] || return 1
	[ "$output" = '{"ok":true}' ]
}

@test "the prompt goes in on stdin, not argv" {
	run _call
	[ "$status" -eq 0 ] || return 1
	[ "$(cat "$STUB_STDIN")" = 'Reply with exactly: {"ok":true}' ] || return 1
	! grep -q 'Reply with exactly' "$STUB_ARGS"
}

@test "the call runs with the isolation flags, json output, and no thinking" {
	run _call
	[ "$status" -eq 0 ] || return 1
	local args
	args=$(tr '\n' ' ' < "$STUB_ARGS")
	[[ "$args" == "-p --max-turns 1 --settings {\"disableAllHooks\":true,\"autoMemoryEnabled\":false} --setting-sources  --strict-mcp-config --mcp-config {\"mcpServers\":{}} --output-format json --model claude-haiku-4-5-20251001 " ]] || return 1
	grep -qx 'MAX_THINKING_TOKENS=0' "$STUB_ENV"
}

@test "an empty model passes no --model" {
	run onlooker_llm_call compass intent_eval "" 5 "$PROMPT_FILE"
	[ "$status" -eq 0 ] || return 1
	! grep -qx -- '--model' "$STUB_ARGS"
}

@test "--agent and --max-turns reach the CLI" {
	run _call --agent tribunal-judge-standard --max-turns 4
	[ "$status" -eq 0 ] || return 1
	grep -qx -- 'tribunal-judge-standard' "$STUB_ARGS" || return 1
	[ "$(sed -n '3p' "$STUB_ARGS")" = "4" ]
}

@test "--settings-extra merges into the one --settings and can't turn hooks back on" {
	run _call --settings-extra '{"enabledPlugins":{"tribunal@onlooker-community":true},"disableAllHooks":false}'
	[ "$status" -eq 0 ] || return 1
	[ "$(grep -cx -- '--settings' "$STUB_ARGS")" -eq 1 ] || return 1
	sed -n '5p' "$STUB_ARGS" | jq -e \
		'.disableAllHooks == true and .autoMemoryEnabled == false
		 and .enabledPlugins["tribunal@onlooker-community"] == true' >/dev/null
}

@test "--cwd runs the call in that directory" {
	local dir="${BATS_TEST_TMPDIR}/run-here"
	mkdir -p "$dir"
	run _call --cwd "$dir"
	[ "$status" -eq 0 ] || return 1
	grep -qx "PWD=$(cd "$dir" && pwd -P)" "$STUB_ENV" || grep -qx "PWD=${dir}" "$STUB_ENV"
}

@test "CLAUDE_CODE_EXECPATH wins over claude on PATH" {
	local session_bin="${BATS_TEST_TMPDIR}/session-claude"
	cp "${STUB_BIN}/claude" "$session_bin"
	chmod +x "$session_bin"
	printf '#!/usr/bin/env bash\nexit 99\n' > "${STUB_BIN}/claude"
	CLAUDE_CODE_EXECPATH="$session_bin" run _call
	[ "$status" -eq 0 ] || return 1
	[ "$output" = '{"ok":true}' ]
}

@test "a CLI that reports is_error fails with exit 1 and its stderr line" {
	STUB_MODE=api_error run --separate-stderr _call
	[ "$status" -eq 1 ] || return 1
	[ -z "$output" ] || return 1
	[ "$stderr" = '[claude-code:unrecognized_model] {"model":"claude-nonexistent-0"}' ]
}

@test "with no stderr, the failure line is the first line of the error result" {
	STUB_MODE=error_no_stderr run --separate-stderr _call
	[ "$status" -eq 1 ] || return 1
	[ "$stderr" = 'Not logged in · Please run /login' ]
}

@test "a crash with no JSON fails with its stderr" {
	STUB_MODE=crash run --separate-stderr _call
	[ "$status" -eq 1 ] || return 1
	[ "$stderr" = 'boom: something broke' ]
}

@test "output that is not JSON fails, naming what came back" {
	STUB_MODE=garbage run --separate-stderr _call
	[ "$status" -eq 1 ] || return 1
	[ -z "$output" ] || return 1
	[ "$stderr" = 'this is not json' ]
}

@test "a non-JSON line before the result is skipped, not fatal" {
	STUB_MODE=noise run _call
	[ "$status" -eq 0 ] || return 1
	[ "$output" = 'after noise' ]
}

@test "a call that runs past its timeout exits 124" {
	command -v timeout >/dev/null 2>&1 || command -v gtimeout >/dev/null 2>&1 \
		|| skip "no timeout or gtimeout on this machine"
	STUB_MODE=sleep run --separate-stderr onlooker_llm_call compass intent_eval claude-haiku-4-5-20251001 1 "$PROMPT_FILE"
	[ "$status" -eq 124 ] || return 1
	[ "$stderr" = 'timed out after 1s' ]
}

@test "a call killed outright (137) counts as timed out" {
	STUB_MODE=killed run _call
	[ "$status" -eq 124 ]
}

@test "the failure line is capped at 200 characters" {
	local long
	long=$(printf 'x%.0s' $(seq 1 300))
	printf '#!/usr/bin/env bash\ncat >/dev/null\nprintf "%%s\\n" "%s" >&2\nexit 1\n' "$long" > "${STUB_BIN}/claude"
	run --separate-stderr _call
	[ "$status" -eq 1 ] || return 1
	[ "${#stderr}" -eq 200 ]
}

@test "no claude binary skips with exit 2" {
	rm -f "${STUB_BIN}/claude"
	PATH="${STUB_BIN}:/usr/bin:/bin" run --separate-stderr _call
	[ "$status" -eq 2 ] || return 1
	[ "$stderr" = 'claude CLI not found' ]
}

@test "a missing prompt file fails before any call" {
	run onlooker_llm_call compass intent_eval "" 5 "${BATS_TEST_TMPDIR}/nope"
	[ "$status" -eq 1 ] || return 1
	[ ! -f "$STUB_ARGS" ]
}

# --- The payload -------------------------------------------------------------

@test "a successful call's payload carries the tokens by category" {
	_call --emit _stub_emit >/dev/null
	await_events onlooker.llm.completed 1 5 || return 1
	_last_payload | jq -e '
		.purpose == "intent_eval" and .outcome == "ok"
		and .model == "claude-haiku-4-5-20251001"
		and .input == 3 and .cache_write_5m == 0 and .cache_write_1h == 3695
		and .cache_read == 15799 and .output == 8 and .turns == 1
		and (.duration_ms | type == "number" and . >= 0)
		and (keys | length) == 10' >/dev/null
}

@test "a failed call is onlooker.llm.failed with the counts the CLI gave" {
	STUB_MODE=api_error _call --emit _stub_emit >/dev/null 2>&1 || true
	await_events onlooker.llm.failed 1 5 || return 1
	_last_payload | jq -e '.outcome == "failed" and .input == 0 and .output == 0
		and .model == "claude-haiku-4-5-20251001"' >/dev/null
}

@test "a crashed call's tokens are null, not 0" {
	STUB_MODE=crash _call --emit _stub_emit >/dev/null 2>&1 || true
	await_events onlooker.llm.failed 1 5 || return 1
	_last_payload | jq -e '.outcome == "failed" and .input == null
		and .cache_read == null and .output == null and .turns == null' >/dev/null
}

@test "a killed call is onlooker.llm.failed with outcome timed_out" {
	STUB_MODE=killed _call --emit _stub_emit >/dev/null 2>&1 || true
	await_events onlooker.llm.failed 1 5 || return 1
	_last_payload | jq -e '.outcome == "timed_out" and .output == null' >/dev/null
}

@test "a skipped call is onlooker.llm.skipped with no tokens" {
	rm -f "${STUB_BIN}/claude"
	PATH="${STUB_BIN}:/usr/bin:/bin" _call --emit _stub_emit >/dev/null 2>&1 || true
	await_events onlooker.llm.skipped 1 5 || return 1
	_last_payload | jq -e '.outcome == "skipped" and .duration_ms == 0
		and .model == "claude-haiku-4-5-20251001"
		and ([.input, .cache_write_5m, .cache_write_1h, .cache_read, .output, .turns] | all(. == null))' >/dev/null
}

@test "with no 5m/1h split, both cache writes are null rather than guessed" {
	STUB_MODE=no_split _call --emit _stub_emit >/dev/null
	await_events onlooker.llm.completed 1 5 || return 1
	_last_payload | jq -e '.input == 5 and .cache_write_5m == null and .cache_write_1h == null' >/dev/null
}

@test "a call that used two models reports mixed" {
	STUB_MODE=two_models _call --emit _stub_emit >/dev/null
	await_events onlooker.llm.completed 1 5 || return 1
	_last_payload | jq -e '.model == "mixed" and .turns == 4 and .cache_write_5m == 4' >/dev/null
}

@test "a requested model that isn't a model id is reported as unknown" {
	STUB_MODE=crash onlooker_llm_call compass intent_eval haiku 5 "$PROMPT_FILE" \
		--emit _stub_emit >/dev/null 2>&1 || true
	await_events onlooker.llm.failed 1 5 || return 1
	_last_payload | jq -e '.model == "unknown"' >/dev/null
}

@test "the payload never carries the prompt or the reply" {
	_call --emit _stub_emit >/dev/null
	await_events onlooker.llm.completed 1 5 || return 1
	! grep -q 'Reply with exactly\|"ok\\":true' "$ONLOOKER_EVENTS_LOG"
}

# --- Switching emission off ----------------------------------------------------

@test "nothing is emitted while emission is off" {
	_ONLOOKER_LLM_EMIT=0 _call --emit _stub_emit >/dev/null
	# A sibling write from the same shell, so an empty log can't pass vacuously.
	_stub_emit sentinel.event '{}'
	await_events sentinel.event 1 5 || return 1
	! grep -q 'onlooker.llm' "$ONLOOKER_EVENTS_LOG"
}

@test "the emit does not hold up a caller reading stdout through \$(...)" {
	_slow_emit() { sleep 3; _stub_emit "$@"; }
	local start end out
	start=$(date +%s)
	out=$(_call --emit _slow_emit)
	end=$(date +%s)
	[ "$out" = '{"ok":true}' ] || return 1
	[ $((end - start)) -lt 3 ] || return 1
	await_events onlooker.llm.completed 1 10
}
