#!/usr/bin/env bats

# Archivist's PreCompact extraction calls the model through the shared wrapper
# (ONL-375), so each compaction records what its extraction used.
#
# These cases run the real hook, through archivist's own emitter and the
# schema's validation. The failed case is also what puts onlooker.llm.failed
# on the bus for test:bus.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	load_validate_path

	PLUGIN_ROOT="${REPO_ROOT}/plugins/archivist"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"
	HOOK="${PLUGIN_ROOT}/scripts/hooks/archivist-extract.sh"

	REPO="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$REPO"
	git -C "$REPO" init -q
	git -C "$REPO" config user.email test@example.com
	git -C "$REPO" config user.name test
	git -C "$REPO" remote add origin git@github.com:org/fixture.git
	(cd "$REPO" && printf 'seed\n' > README.md && git add README.md && git commit -qm init)

	TRANSCRIPT="${BATS_TEST_TMPDIR}/transcript.jsonl"
	printf '%s\n' '{"type":"user","message":{"role":"user","content":"do the work"}}' > "$TRANSCRIPT"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1,
			result: ({decisions: [{summary: "keep the gate detached", detail: "why", files: []}],
				dead_ends: [], open_questions: []} | tojson),
			usage: {input_tokens: 4, cache_read_input_tokens: 15799, output_tokens: 210,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 22000}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
	export CLAUDE_CODE_EXECPATH=""
}

_run_extract() {
	jq -cn --arg cwd "$REPO" --arg tp "$TRANSCRIPT" \
		'{cwd: $cwd, session_id: "sess-arch-llm", transcript_path: $tp, trigger: "auto"}' \
		| "$HOOK" >/dev/null 2>&1
}

@test "a compaction records its extraction as one completed call" {
	_run_extract
	await_events onlooker.llm.completed 1 20 || return 1
	grep '"event_type":"onlooker.llm.completed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "archivist" and .session_id == "sess-arch-llm"
			and .payload.purpose == "transcript_extract" and .payload.outcome == "ok"
			and .payload.cache_write_1h == 22000 and .payload.output == 210' >/dev/null
}

@test "an extraction the CLI fails is recorded as failed, with the counts it reported" {
	# The CLI's answer for a model it can't use: JSON on stdout, is_error, rc 1.
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat >/dev/null
		jq -cn '{type: "result", is_error: true, num_turns: 1,
			result: "There is an issue with the selected model.",
			usage: {input_tokens: 0, cache_read_input_tokens: 0, output_tokens: 0,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 0}},
			modelUsage: {}}'
		exit 1
	STUB
	_run_extract
	await_events onlooker.llm.failed 1 20 || return 1
	grep '"event_type":"onlooker.llm.failed"' "$ONLOOKER_EVENTS_LOG" | tail -n 1 \
		| jq -e '.plugin == "archivist" and .payload.purpose == "transcript_extract"
			and .payload.outcome == "failed" and .payload.output == 0
			and .payload.model == "claude-haiku-4-5-20251001"' >/dev/null
}

@test "the extraction still writes the decision the reply carried" {
	_run_extract
	local key
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
	key=$(onlooker_project_key "$REPO")
	grep -rq 'keep the gate detached' "${ONLOOKER_DIR}/archivist/${key}/decisions/"
}
