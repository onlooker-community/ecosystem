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
	stub_claude_json "${STUB_BIN}/claude"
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

# Quoted text is an argument, not shell (ONL-339). Both checks ran over the
# raw command, so a `>` in a jq filter or a grep pattern read as a redirect,
# and a write word in a quoted message read as a write. The first three are
# the commands compass blocked on 2026-12-11, each scored about 0.2.

@test "a comparison inside a single-quoted jq filter is not a write" {
	run _gate "jq -r 'select((.timestamp // \"\") > \"2026-12-08T23:00\") | select(.type==\"user\")' ~/.onlooker/logs/onlooker-events.jsonl | head -6"
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "a greater-or-equal inside a jq filter is not a write" {
	run _gate "grep -E '\"compass.check.failed\"' ~/.onlooker/logs/onlooker-events.jsonl | jq -r 'select((.timestamp // \"\") >= \"2026-12-11T00:10\") | .payload.tool_name' | sort | uniq -c"
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "a redirect operator inside a grep pattern is not a write" {
	run _gate "grep -n -E 'redirect|>>?|_is_write|bash_write' plugins/compass/scripts/hooks/compass-bash-gate.sh | head -30"
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "a redirect operator inside double quotes is not a write" {
	run _gate 'git log --format="%h > %s" --since=2026-12-01 -- plugins/compass/scripts/hooks/compass-bash-gate.sh | head -20'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "a write word inside a quoted search is not a write" {
	run _gate 'gh issue list --repo onlooker-community/ecosystem --search "install fails, rm the cache and mkdir again" --json number,title'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "an escaped quote does not end a double-quoted string" {
	run _gate 'gh pr list --repo onlooker-community/ecosystem --search "title says \"a > b\" and rm" --json number,title --limit 5'
	[ "$status" -eq 0 ]
	! _evaluated
}

@test "a redirect to a quoted file name is still a write" {
	run _gate 'gh pr list --repo onlooker-community/ecosystem --state open --json number,title > "open prs.json"'
	[ "$status" -eq 0 ]
	_evaluated
}

@test "a real redirect after a quoted comparison is still a write" {
	run _gate "jq -r 'select(.score > 0.5) | .id' ~/.onlooker/logs/onlooker-events.jsonl > high-scores-from-the-event-log.txt"
	[ "$status" -eq 0 ]
	_evaluated
}

@test "a write inside bash -c is still a write" {
	run _gate "bash -c 'cd ~/src/github.com/onlooker-community/ecosystem && rm -rf node_modules/.cache'"
	[ "$status" -eq 0 ]
	_evaluated
}

@test "a redirect inside sh -c is still a write" {
	run _gate 'sh -c "gh pr list --repo onlooker-community/ecosystem --state open --json number,title > open-prs.json"'
	[ "$status" -eq 0 ]
	_evaluated
}

@test "an unclosed quote is judged as written, not unquoted" {
	# Removing the text after a stray quote would hide the redirect behind it.
	run _gate "gh pr list --repo onlooker-community/ecosystem --json title --jq '.[].title > open-pr-titles.txt"
	[ "$status" -eq 0 ]
	_evaluated
}

@test "a write inside eval is still a write" {
	run _gate "eval 'mkdir -p ~/src/github.com/onlooker-community/ecosystem/tmp/scratch-output-directory'"
	[ "$status" -eq 0 ]
	_evaluated
}
