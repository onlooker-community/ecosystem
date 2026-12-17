#!/usr/bin/env bats

# Assayer's claim extraction calls the model through the shared wrapper
# (ONL-375), so each audit records what it used.
#
# The call runs in the detached assayer-audit.sh, so the emitter can't be
# swapped for a recorder. These cases run the real path, Stop hook to event
# log, through assayer's own emitter and the schema's validation.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	load_validate_path

	PLUGIN_ROOT="${REPO_ROOT}/plugins/assayer"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"
	HOOK="${PLUGIN_ROOT}/scripts/hooks/assayer-stop.sh"

	REPO="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$REPO"
	git -C "$REPO" init -q
	git -C "$REPO" config user.email test@example.com
	git -C "$REPO" config user.name test
	git -C "$REPO" remote add origin git@github.com:org/fixture.git
	(cd "$REPO" && printf 'initial\n' >README.md && git add README.md && git commit -q -m init)

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ([{text: "All tests pass.", type: "tests_pass",
				command_keyword: "test", confidence: 0.9}] | tojson),
			usage: {input_tokens: 5, cache_read_input_tokens: 15799, output_tokens: 60,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 1200}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
	export CLAUDE_CODE_EXECPATH=""
}

_run_turn() {
	local t="${BATS_TEST_TMPDIR}/t.jsonl"
	jq -cn '{type:"assistant", message:{content:[{type:"text", text:"All tests pass."}]}}' >"$t"
	jq -cn --arg cwd "$REPO" --arg tp "$t" \
		'{cwd:$cwd, session_id:"sess-assayer-llm", transcript_path:$tp}' \
		| "$HOOK" >/dev/null 2>&1
}

@test "an audit records its claim extraction as one completed call" {
	_run_turn
	await_events onlooker.llm.completed 1 20 || return 1
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "assayer" and .session_id == "sess-assayer-llm"
			and .payload.purpose == "claim_extract" and .payload.outcome == "ok"
			and .payload.cache_write_1h == 1200 and .payload.output == 60' >/dev/null
}

@test "the audit still reads its claims from the reply text" {
	_run_turn
	await_events assayer.audit.started 1 20 || return 1
	grep '"event_type":"assayer.audit.started"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.payload.claim_count == 1' >/dev/null
}
