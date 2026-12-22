#!/usr/bin/env bats

# cue's observation window (ONL-383): a showing opens a window over the next K
# hooked calls; each later call records whether it matched the lesson's
# triggers again and whether it failed; the window closes at K, at compaction,
# at session end, or by a sweep, and emits one cue.window.closed with ids and
# counts only.

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}/plugins/cue"
	HOOK="${CLAUDE_PLUGIN_ROOT}/scripts/hooks/cue-post-tool-use.sh"
	CLOSE_HOOK="${CLAUDE_PLUGIN_ROOT}/scripts/hooks/cue-window-close.sh"
	START_HOOK="${CLAUDE_PLUGIN_ROOT}/scripts/hooks/cue-session-start.sh"
	export ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
	mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"
	export _ONLOOKER_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
	export ONLOOKER_VALIDATE=1

	CUE_DIR="${ONLOOKER_DIR}/cue"
	SESSION_DIR="${CUE_DIR}/s1"
	mkdir -p "$SESSION_DIR" "${BATS_TEST_TMPDIR}/repo/packages/db/src" "${BATS_TEST_TMPDIR}/repo/src"
	REPO="$(realpath "${BATS_TEST_TMPDIR}/repo")"
	: >"${REPO}/packages/db/src/schema.ts"
	: >"${REPO}/src/other.ts"
	L1="01HAAAAAAAAAAAAAAAAAAAAAA1"
	T1="01HBBBBBBBBBBBBBBBBBBBBBB1"
	T1B="01HBBBBBBBBBBBBBBBBBBBBBC1"
	WIN="${SESSION_DIR}/shown/${L1}"

	# K = 3 unless a test says otherwise, through the user settings layer.
	_set_cue_config '{"window": {"calls": 3}}'
}

_set_cue_config() {
	mkdir -p "$CLAUDE_HOME"
	jq -cn --argjson c "$1" '{cue: $c}' >"${CLAUDE_HOME}/settings.json"
}

# One lesson, two triggers: the schema file, and a migrations command.
_arm() {
	jq -cn --arg r "$REPO" --arg l "$L1" --arg t "$T1" --arg tb "$T1B" '
		{armed_version: 1, repo_root: $r, lessons: [{id: $l, claim: "Regenerate the migrations.",
		  triggers: [{id: $t, revision: 2, kind: "file", regex: "packages/db/src/schema\\.ts$"},
		             {id: $tb, revision: 1, kind: "command", regex: "\\bpnpm generate:migrations\\b"}]}]}' \
		>"${SESSION_DIR}/armed.json"
}

# _call <hook_event> <tool> <file-or-command> [session]
_call() {
	local event="$1" tool="$2" arg="$3" sid="${4:-s1}"
	if [[ "$tool" == "Bash" ]]; then
		jq -cn --arg e "$event" --arg c "$arg" --arg s "$sid" --arg cwd "$REPO" \
			'{session_id: $s, cwd: $cwd, hook_event_name: $e, tool_name: "Bash", tool_input: {command: $c}}'
	else
		jq -cn --arg e "$event" --arg t "$tool" --arg f "$arg" --arg s "$sid" --arg cwd "$REPO" \
			'{session_id: $s, cwd: $cwd, hook_event_name: $e, tool_name: $t, tool_input: {file_path: $f}}'
	fi
}

_ok_edit() { "$HOOK" <<<"$(_call PostToolUse Edit "$1")"; }
_fail_edit() { "$HOOK" <<<"$(_call PostToolUseFailure Edit "$1")"; }
_ok_bash() { "$HOOK" <<<"$(_call PostToolUse Bash "$1")"; }
_fail_bash() { "$HOOK" <<<"$(_call PostToolUseFailure Bash "$1")"; }
_close() { "$CLOSE_HOOK" <<<"$(jq -cn --arg e "$1" --arg s "${2:-s1}" '{session_id: $s, hook_event_name: $e}')"; }

_show() { _ok_edit "${REPO}/packages/db/src/schema.ts" >/dev/null; }
_windows() { grep '"event_type":"cue.window.closed"' "$ONLOOKER_EVENTS_LOG" 2>/dev/null; }
_window_count() { _windows | wc -l | tr -d ' '; }
_codes() { [ -f "${WIN}/calls" ] && tr -d '\n' <"${WIN}/calls" || true; }

@test "a showing opens a window: trigger, revision and K, and the showing call is not counted" {
	_arm
	_show
	[ "$(cat "${WIN}/window")" = "${T1} 2 3" ] || return 1
	[ ! -e "${WIN}/calls" ]
}

@test "the K-th call closes the window with the counts of each kind of call" {
	_arm
	_show
	_ok_edit "${REPO}/packages/db/src/schema.ts"      # m: rematch
	_fail_bash "ls nope"                             # f: failed, no match
	_fail_bash "pnpm generate:migrations --name x"   # M: failed rematch, through the other trigger
	await_events "cue.window.closed" 1
	_windows | jq -e --arg l "$L1" --arg t "$T1" '.payload == {lesson_id: $l, trigger_id: $t,
		trigger_revision: 2, window_calls: 3, calls_observed: 3, rematches: 2,
		rematch_failures: 1, failures: 2, close_reason: "call_limit"}' >/dev/null
}

@test "the event carries ids and counts only, and its counts are ordered" {
	_arm
	_show
	_ok_bash "pnpm generate:migrations"
	_ok_edit "${REPO}/src/other.ts"
	_fail_edit "${REPO}/src/other.ts"
	await_events "cue.window.closed" 1
	[ "$(_windows | jq -c '.payload | keys')" = '["calls_observed","close_reason","failures","lesson_id","rematch_failures","rematches","trigger_id","trigger_revision","window_calls"]' ] || return 1
	_windows | jq -e '.payload | .rematch_failures <= .rematches and .rematches <= .calls_observed
		and .rematch_failures <= .failures and .failures <= .calls_observed
		and .calls_observed <= .window_calls' >/dev/null || return 1
	run grep -c 'other.ts\|generate:migrations\|schema.ts' "$ONLOOKER_EVENTS_LOG"
	[ "$output" = "0" ]
}

@test "a non-matching successful call is recorded as other" {
	_arm
	_show
	_ok_edit "${REPO}/src/other.ts"
	_ok_bash "ls"
	[ "$(_codes)" = "--" ]
}

@test "a failed write to a file that does not exist still counts as a rematch" {
	_arm
	_show
	rm -f "${REPO}/packages/db/src/schema.ts"
	_fail_edit "${REPO}/packages/db/src/schema.ts"
	[ "$(_codes)" = "M" ]
}

@test "a failed matching call shows no lesson and opens no window" {
	_arm
	run "$HOOK" <<<"$(_call PostToolUseFailure Edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ] || return 1
	[ -z "$output" ] || return 1
	[ ! -e "${SESSION_DIR}/shown" ] || return 1
	[ ! -f "$ONLOOKER_EVENTS_LOG" ]
}

@test "a closed window records no more calls" {
	_set_cue_config '{"window": {"calls": 1}}'
	_arm
	_show
	_ok_bash "ls"
	await_events "cue.window.closed" 1
	_ok_edit "${REPO}/packages/db/src/schema.ts"
	_fail_bash "ls"
	[ "$(_codes)" = "-" ] || return 1
	[ "$(_window_count)" = "1" ]
}

@test "parallel calls past K: the event counts only the first K codes" {
	_arm
	_show
	# Two hooks raced past K before either closed it.
	printf 'M\nm\n-\nf\n' >"${WIN}/calls"
	_ok_bash "ls"
	await_events "cue.window.closed" 1
	_windows | jq -e '.payload | .calls_observed == 3 and .rematches == 2
		and .rematch_failures == 1 and .failures == 1' >/dev/null
}

@test "PreCompact closes an open window as compacted, with the calls so far" {
	_arm
	_show
	_ok_edit "${REPO}/packages/db/src/schema.ts"
	run _close PreCompact
	[ "$status" -eq 0 ] || return 1
	[ -z "$output" ] || return 1
	await_events "cue.window.closed" 1
	_windows | jq -e '.payload | .close_reason == "compacted" and .calls_observed == 1
		and .rematches == 1 and .window_calls == 3' >/dev/null
}

@test "SessionEnd closes an open window as session_end, and a second close emits nothing" {
	_arm
	_show
	_close SessionEnd
	await_events "cue.window.closed" 1
	_windows | jq -e '.payload | .close_reason == "session_end" and .calls_observed == 0' >/dev/null || return 1
	_close SessionEnd
	_close PreCompact
	# A second emit would be detached too; give it the time a real one takes.
	sleep 1
	[ "$(_window_count)" = "1" ]
}

@test "the close hook returns before its events land" {
	_arm
	_show
	# Slow every node start: a detached emit lands after the hook returns.
	STUB_BIN="${BATS_TEST_TMPDIR}/slow-bin"
	mkdir -p "$STUB_BIN"
	printf '#!/usr/bin/env bash\nsleep 2\nexec %q "$@"\n' "$(command -v node)" >"${STUB_BIN}/node"
	chmod +x "${STUB_BIN}/node"
	PATH="${STUB_BIN}:${PATH}" _close SessionEnd
	[ "$(_window_count)" = "0" ] || return 1
	await_events "cue.window.closed" 1
}

@test "the close hook does nothing for an event it does not handle, or a session with no showing" {
	_arm
	_show
	_close Stop
	_close SessionEnd s-other
	[ -d "$WIN" ] || return 1
	[ ! -e "${WIN}/closed" ]
}

@test "a lesson shown before windows existed is never treated as open" {
	_arm
	mkdir -p "$WIN"
	_ok_edit "${REPO}/packages/db/src/schema.ts"
	_fail_bash "ls"
	[ ! -e "${WIN}/calls" ] || return 1
	_close SessionEnd
	[ ! -e "${WIN}/closed" ]
}

@test "a corrupt window file is closed once, with no event" {
	_arm
	_show
	printf 'garbage\n' >"${WIN}/window"
	_ok_bash "ls"
	[ -d "${WIN}/closed" ] || return 1
	[ ! -e "${WIN}/calls" ] || return 1
	_ok_bash "ls"
	[ "$(jq -s '[.[] | select(.hook == "cue-post-tool-use" and .status == "failure")] | length' \
		"${ONLOOKER_DIR}/logs/hook-health.jsonl")" = "1" ] || return 1
	[ "$(_window_count)" = "0" ]
}

@test "cue.window.enabled false opens no window" {
	_set_cue_config '{"window": {"enabled": false}}'
	_arm
	_show
	[ -d "$WIN" ] || return 1
	[ ! -e "${WIN}/window" ] || return 1
	_ok_edit "${REPO}/packages/db/src/schema.ts"
	[ ! -e "${WIN}/calls" ]
}

@test "a cue.window.calls that is not an integer from 1 to 200 falls back to 20" {
	local bad
	for bad in '"abc"' 0 201 -5 2.5; do
		rm -rf "${SESSION_DIR}/shown"
		_set_cue_config "{\"window\": {\"calls\": ${bad}}}"
		_arm
		_show
		[ "$(cat "${WIN}/window")" = "${T1} 2 20" ] || { echo "calls=${bad}: $(cat "${WIN}/window")"; return 1; }
	done
}

@test "with no config at all, K is the shipped default of 20" {
	rm -f "${CLAUDE_HOME}/settings.json"
	_arm
	_show
	[ "$(cat "${WIN}/window")" = "${T1} 2 20" ]
}

# The sweep runs in the arming worker, driven here in the foreground.
_sweep_setup() {
	export CUE_ARM_FOREGROUND=1
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	printf '#!/usr/bin/env bash\nprintf "%%s" "{\\"armed_version\\":1,\\"lessons\\":[]}"\n' >"${STUB_BIN}/onlooker"
	chmod +x "${STUB_BIN}/onlooker"
	export PATH="${STUB_BIN}:${PATH}"
}

# _seed_window <session> <age-days>: an open window with one rematch code.
_seed_window() {
	local dir="${CUE_DIR}/${1}/shown/${L1}"
	mkdir -p "$dir"
	printf '%s 2 3\n' "$T1" >"${dir}/window"
	printf 'm\n' >"${dir}/calls"
	if [ "$2" -gt 0 ]; then
		touch -d "$(relative_iso_days_ago "$2")" "${dir}/window" "${dir}/calls"
	fi
}

@test "a later session's start sweeps an idle window, under its own session's id" {
	_sweep_setup
	_seed_window s-crashed 2
	"$START_HOOK" <<<"$(jq -cn --arg c "$REPO" '{session_id: "s-new", cwd: $c, hook_event_name: "SessionStart"}')"
	await_events "cue.window.closed" 1
	_windows | jq -e '.session_id == "s-crashed" and .payload.close_reason == "swept"
		and .payload.calls_observed == 1 and .payload.rematches == 1' >/dev/null
}

@test "the sweep leaves a window touched in the last day, and the current session's own" {
	_sweep_setup
	_seed_window s-live 0
	_seed_window s-new 2
	_seed_window s-crashed 2
	"$START_HOOK" <<<"$(jq -cn --arg c "$REPO" '{session_id: "s-new", cwd: $c, hook_event_name: "SessionStart"}')"
	await_events "cue.window.closed" 1
	[ "$(_window_count)" = "1" ] || return 1
	[ ! -e "${CUE_DIR}/s-live/shown/${L1}/closed" ] || return 1
	[ ! -e "${CUE_DIR}/s-new/shown/${L1}/closed" ] || return 1
	_windows | jq -e '.session_id == "s-crashed"' >/dev/null
}

@test "hooks.json routes failures, compaction and session end" {
	local hooks="${CLAUDE_PLUGIN_ROOT}/hooks/hooks.json"
	[ "$(jq -c '[.hooks.PostToolUseFailure[].matcher]' "$hooks")" = '["Edit","Write","MultiEdit","NotebookEdit","Bash"]' ] || return 1
	jq -e '[.hooks.PostToolUseFailure[].hooks[0].command] | all(endswith("/scripts/hooks/cue-post-tool-use.sh"))' "$hooks" >/dev/null || return 1
	jq -e '.hooks.PreCompact[0].hooks[0].command | endswith("/scripts/hooks/cue-window-close.sh")' "$hooks" >/dev/null || return 1
	jq -e '.hooks.SessionEnd[0].hooks[0].command | endswith("/scripts/hooks/cue-window-close.sh")' "$hooks" >/dev/null
}
