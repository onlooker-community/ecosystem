#!/usr/bin/env bats

# Tribunal's Stop gate calls its judge through the shared wrapper (ONL-375),
# so each advisory verdict records what it used. This is the one plugin call
# that runs Opus by default, which is what makes its cost worth seeing.
#
# These cases run the real hook with the gate opted in, through tribunal's own
# emitter and the schema's validation.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/tribunal"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"
	HOOK="${PLUGIN_ROOT}/scripts/hooks/tribunal-stop-gate.sh"
	export ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
	mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"

	REPO="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$REPO"
	git -C "$REPO" init -q
	git -C "$REPO" config user.email test@example.com
	git -C "$REPO" config user.name test
	git -C "$REPO" remote add origin git@github.com:org/fixture.git
	(cd "$REPO" && printf 'initial\n' > README.md && git add README.md && git commit -q -m init)
	printf 'uncommitted\n' >> "${REPO}/README.md"
	mkdir -p "${REPO}/.claude"
	printf '%s\n' '{"tribunal":{"stop_hook":{"enabled":true,"skip_if_no_file_changes":false}}}' \
		> "${REPO}/.claude/settings.json"

	TRANSCRIPT="${BATS_TEST_TMPDIR}/transcript.jsonl"
	printf '{"role":"user","content":"hi"}\n' > "$TRANSCRIPT"

	export STUB_ARGS="${BATS_TEST_TMPDIR}/claude-args"
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		printf '%s\n' "$@" > "$STUB_ARGS"
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({score: 0.9, passed: true, judge_type: "standard",
				feedback_summary: "ok", confidence: 0.9} | tojson),
			usage: {input_tokens: 6, cache_read_input_tokens: 15799, output_tokens: 90,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 9500}},
			modelUsage: {"claude-opus-4-7": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
	export CLAUDE_CODE_EXECPATH=""
}

_run_hook() {
	jq -cn --arg cwd "$REPO" --arg tp "$TRANSCRIPT" \
		'{cwd: $cwd, transcript_path: $tp, session_id: "sess-tribunal-llm", hook_event_name: "Stop"}' \
		| "$HOOK" >/dev/null 2>&1
}

@test "a Stop verdict records its judge call as stop_judge, on Opus" {
	_run_hook
	await_events onlooker.llm.completed 1 20 || return 1
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "tribunal" and .session_id == "sess-tribunal-llm"
			and .payload.purpose == "stop_judge" and .payload.model == "claude-opus-4-7"
			and .payload.cache_write_1h == 9500 and .payload.output == 90' >/dev/null
}

@test "the judge runs with tribunal's configured model and still yields a verdict" {
	_run_hook
	grep -qx -- '--model' "$STUB_ARGS" || return 1
	grep -qx 'claude-opus-4-7' "$STUB_ARGS" || return 1
	await_events tribunal.verdict 1 20
}
