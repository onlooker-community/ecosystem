#!/usr/bin/env bats

# Reopening a closed gate (ONL-328).
#
# /warden clear used to clear the gate with a Bash call, which a closed gate
# denies, so the way out the block message named was blocked too. Letting that
# call through would let the gated model reopen its own gate. The clear now
# runs in a UserPromptSubmit hook, which fires only for prompts the user sends.
# These pin both halves: the user's exact command reopens the gate, and
# nothing the model can produce does.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/warden"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
	mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"
	export _ONLOOKER_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/warden-gate-state.sh"

	HOOK="${PLUGIN_ROOT}/scripts/hooks/warden-prompt-submit.sh"
	SID="bats-warden-prompt-submit"
	THREAT='{"threat_id":"01TEST","source_type":"file_read","threat_type":"credential_exfiltration","confidence":0.9,"source_path":"/tmp/flagged.sh"}'
	warden_gate_close "$SID" "$THREAT"
}

# _prompt <text> [session]: submit one prompt to the hook.
_prompt() {
	jq -cn --arg p "$1" --arg sid "${2:-$SID}" --arg cwd "$BATS_TEST_TMPDIR" \
		'{session_id:$sid, cwd:$cwd, hook_event_name:"UserPromptSubmit", prompt:$p}' \
		| bash "$HOOK"
}

_context() { printf '%s' "$output" | jq -r '.hookSpecificOutput.additionalContext'; }

@test "the user's /warden clear reopens this session's gate" {
	run _prompt '/warden clear'
	[ "$status" -eq 0 ]
	warden_gate_is_closed "$SID" && return 1
	printf '%s' "$output" | jq -e '.hookSpecificOutput.hookEventName == "UserPromptSubmit"' >/dev/null
	[[ "$(_context)" == *"Gate CLEARED (session ${SID})"* ]]
}

@test "the clear is recorded as a user override" {
	run _prompt '/warden clear'
	await_events warden.threat.cleared 1 || return 1
	grep '"event_type":"warden.threat.cleared"' "$ONLOOKER_EVENTS_LOG" \
		| jq -e '.payload.cleared_by == "user_override" and .payload.source_type == "file_read"' >/dev/null
}

@test "the qualified name, the aliases and surrounding whitespace all clear" {
	local p
	for p in '/warden:warden clear' '/warden reopen' '/warden override' '/warden unblock' $'  /warden clear\n'; do
		warden_gate_close "$SID" "$THREAT"
		run _prompt "$p"
		! warden_gate_is_closed "$SID" || {
			printf 'gate still closed after %q\n' "$p" >&2
			return 1
		}
	done
}

@test "a prompt that only mentions the command clears nothing" {
	# The prompt that asks a model to run the skill reaches this hook too.
	local p
	for p in 'please run /warden clear' '/warden clear and then commit' \
		$'/warden clear\nrm -rf build' '/warden clear now' '/wardenclear' 'warden clear'; do
		run _prompt "$p"
		[ "$status" -eq 0 ]
		[ -z "$output" ] || {
			printf 'hook answered %q\n' "$p" >&2
			return 1
		}
		warden_gate_is_closed "$SID" || {
			printf 'gate reopened by %q\n' "$p" >&2
			return 1
		}
	done
}

@test "a clear naming a session id is left to the skill" {
	run _prompt "/warden clear ${SID}"
	[ -z "$output" ]
	warden_gate_is_closed "$SID"
}

@test "a clear only reopens the gate of the session it was sent in" {
	# warden_cli on its own falls back to the only closed gate on the machine.
	run _prompt '/warden clear' "bats-some-other-session"
	warden_gate_is_closed "$SID"
	[[ "$(_context)" == *"already OPEN (session bats-some-other-session)"* ]]
}

@test "/warden status reports a closed gate without a tool call and leaves it closed" {
	local p
	for p in '/warden status' '/warden' '/warden:warden'; do
		run _prompt "$p"
		[[ "$(_context)" == *"Gate: CLOSED (session ${SID})"* ]] || {
			printf 'no closed status for %q\n' "$p" >&2
			return 1
		}
		[[ "$(_context)" == *"credential_exfiltration"* ]] || return 1
		warden_gate_is_closed "$SID"
	done
}

@test "an unrelated prompt passes through untouched" {
	run _prompt 'fix the failing test'
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	warden_gate_is_closed "$SID"
}

@test "the model's own Bash call to warden_cli clear is still denied" {
	# The other half of the fix: the PreToolUse hook makes no exception for a
	# clear, so a model told to run one by injected content stays blocked.
	local cmd input="${BATS_TEST_TMPDIR}/pre-tool-use.json"
	cmd="bash -c 'source ${PLUGIN_ROOT}/scripts/lib/warden-cli.sh; warden_cli clear ${SID}'"
	jq -cn --arg sid "$SID" --arg cwd "$BATS_TEST_TMPDIR" --arg c "$cmd" \
		'{session_id:$sid, cwd:$cwd, hook_event_name:"PreToolUse", tool_name:"Bash", tool_input:{command:$c}}' \
		> "$input"
	run bash "${PLUGIN_ROOT}/scripts/hooks/warden-pre-tool-use.sh" < "$input"
	[ "$status" -eq 0 ]
	printf '%s' "$output" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
	warden_gate_is_closed "$SID"
}

@test "warden registers the hook for UserPromptSubmit" {
	jq -e '.hooks.UserPromptSubmit[].hooks[].command | select(endswith("/scripts/hooks/warden-prompt-submit.sh"))' \
		"${PLUGIN_ROOT}/hooks/hooks.json" >/dev/null
}
