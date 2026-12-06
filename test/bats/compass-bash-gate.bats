#!/usr/bin/env bats

# Which Bash commands the gate treats as writes (ONL-310).
#
# The redirect pattern matched any `2>`, so `gh pr list ... 2>/dev/null` and
# `run-bats.sh ... 2>&1 | tail` went to the evaluator like a write, and an
# evaluator error then blocked a read-only call. Discarding output or merging
# it into stdout writes nothing; a redirect to a real file still does.
#
# Each command is longer than min_context_chars (80), so a skip for short
# context cannot pass for the read-only verdict. The `claude` stub records
# every evaluator call; a read-only command must leave no record.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	HOOK="${PLUGIN_ROOT}/scripts/hooks/compass-bash-gate.sh"
	export _ONLOOKER_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"

	CALLS="${BATS_TEST_TMPDIR}/evaluator-calls"
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-STUB
		#!/usr/bin/env bash
		cat >/dev/null
		echo call >> "${CALLS}"
		echo '{"score": 0.9, "primary_concern": "none", "one_line_rationale": "stub"}'
	STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"
}

# _gate <command>: run the Bash gate on one command.
_gate() {
	jq -n --arg c "$1" '{
		session_id:"bats-compass-bash-gate", hook_event_name:"PreToolUse",
		tool_name:"Bash", tool_input:{command:$c}
	}' | bash "$HOOK"
}

_evaluated() { [[ -s "$CALLS" ]]; }

@test "discarding stderr is not a write" {
	run _gate 'gh pr list --repo onlooker-community/ecosystem --state open --json number,title 2>/dev/null'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "merging stderr into stdout is not a write" {
	run _gate 'scripts/test/run-bats.sh test/bats/warden-patterns.bats test/bats/warden-scanner.bats 2>&1 | tail -5'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "discarding stdout is not a write" {
	run _gate 'git rev-parse --verify --quiet refs/remotes/origin/meagan/onl-310-compass-read-only-bash >/dev/null'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "discarding both streams is not a write" {
	run _gate 'command -v shellcheck gtimeout timeout jq node npm pnpm bats mise gh git bd &>/dev/null && echo all-present'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "a redirect to a real file is still a write" {
	run _gate 'gh pr list --repo onlooker-community/ecosystem --state open --json number,title > open-prs.json'
	[ "$status" -eq 0 ]
	_evaluated
}

@test "appending stderr to a real file is still a write" {
	run _gate 'scripts/test/run-bats.sh test/bats/warden-patterns.bats test/bats/warden-scanner.bats 2>> bats-errors.log'
	[ "$status" -eq 0 ]
	_evaluated
}

@test "a real file after a discarded stream is still a write" {
	run _gate 'gh pr list --repo onlooker-community/ecosystem --state open --json number 2>/dev/null > open-prs.json'
	[ "$status" -eq 0 ]
	_evaluated
}
