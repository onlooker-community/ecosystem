#!/usr/bin/env bats

# The cue PostToolUse hook end to end: a matching edit or command shows the
# lesson once, records one event with ids only, and never gates anything.

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}/plugins/cue"
	HOOK="${CLAUDE_PLUGIN_ROOT}/scripts/hooks/cue-post-tool-use.sh"
	export ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
	mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"
	export _ONLOOKER_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
	export ONLOOKER_VALIDATE=1

	CUE_DIR="${ONLOOKER_DIR}/cue"
	SESSION_DIR="${CUE_DIR}/s1"
	mkdir -p "$SESSION_DIR" "${BATS_TEST_TMPDIR}/repo/packages/db/src"
	REPO="$(realpath "${BATS_TEST_TMPDIR}/repo")"
	# PostToolUse: the file exists by the time the hook sees it.
	: >"${REPO}/packages/db/src/schema.ts"
	L1="01HAAAAAAAAAAAAAAAAAAAAAA1"
	T1="01HBBBBBBBBBBBBBBBBBBBBBB1"
	L2="01HAAAAAAAAAAAAAAAAAAAAAA2"
	T2="01HBBBBBBBBBBBBBBBBBBBBBB2"
	L3="01HAAAAAAAAAAAAAAAAAAAAAA3"
	T3="01HBBBBBBBBBBBBBBBBBBBBBB3"
}

# lesson <lesson-id> <trigger-id> <claim> <kind> <regex> [revision]
_lesson() {
	jq -cn --arg l "$1" --arg t "$2" --arg c "$3" --arg k "$4" --arg r "$5" --argjson rev "${6:-1}" \
		'{id:$l, claim:$c, triggers:[{id:$t, revision:$rev, kind:$k, regex:$r}]}'
}

# _arm <root> <lesson-json>...
_arm() {
	local root="$1"
	shift
	local joined="" l
	for l in "$@"; do joined+="${joined:+,}${l}"; done
	printf '{"armed_version":1,"repo_root":"%s","lessons":[%s]}\n' "$root" "$joined" >"${SESSION_DIR}/armed.json"
}

_file_lesson() { _lesson "$L1" "$T1" "Run pnpm generate:migrations after a schema change." file 'packages/db/src/schema\.ts$'; }
_cmd_lesson() { _lesson "$L1" "$T1" "Regenerate the migrations first." command '\bpnpm generate:migrations\b'; }

_edit() { jq -cn --arg f "$1" --arg s "${2:-s1}" '{session_id:$s, cwd:env.HOME, tool_name:"Edit", tool_input:{file_path:$f}}'; }
_bash() { jq -cn --arg c "$1" '{session_id:"s1", cwd:env.HOME, tool_name:"Bash", tool_input:{command:$c}}'; }
_context() { printf '%s' "$output" | jq -r '.hookSpecificOutput.additionalContext'; }
_event_count() { [ -f "$ONLOOKER_EVENTS_LOG" ] && wc -l <"$ONLOOKER_EVENTS_LOG" | tr -d ' ' || echo 0; }
_health_failures() {
	local log="${ONLOOKER_DIR}/logs/hook-health.jsonl"
	[ -f "$log" ] || { echo 0; return; }
	jq -s '[.[] | select(.hook == "cue-post-tool-use" and .status == "failure")] | length' "$log"
}

@test "an edit matching a file trigger adds the lesson as context" {
	_arm "$REPO" "$(_file_lesson)"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ "$(printf '%s' "$output" | jq -r '.hookSpecificOutput.hookEventName')" = "PostToolUse" ]
	ctx="$(_context)"
	[[ "$ctx" == *"Run pnpm generate:migrations after a schema change."* ]] || return 1
	[[ "$ctx" == *"your edit to packages/db/src/schema.ts"* ]] || return 1
	want="A lesson from your pool applies to what you just did (lesson ${L1}; trigger: your edit to packages/db/src/schema.ts):"$'\n'"Run pnpm generate:migrations after a schema change."
	[ "$ctx" = "$want" ]
}

@test "the showing is one event with ids only" {
	_arm "$REPO" "$(_file_lesson)"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ "$(_event_count)" = "1" ]
	[ "$(tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -r '.event_type')" = "cue.lesson.shown" ]
	[ "$(tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -c '.payload | keys')" = '["lesson_id","tool","trigger_id","trigger_revision"]' ]
	[ "$(tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -r '.payload.tool')" = "Edit" ]
	run grep -c 'schema.ts' "$ONLOOKER_EVENTS_LOG"
	[ "$output" = "0" ]
}

@test "a second matching edit in the session shows nothing" {
	_arm "$REPO" "$(_file_lesson)"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ -n "$output" ]
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "1" ]
}

@test "a lesson already claimed is not shown again" {
	_arm "$REPO" "$(_file_lesson)"
	mkdir -p "${SESSION_DIR}/shown/${L1}"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
}

@test "a matching command segment shows the command note" {
	_arm "$REPO" "$(_cmd_lesson)"
	run "$HOOK" <<<"$(_bash "cd app && pnpm generate:migrations --name x")"
	[ "$status" -eq 0 ]
	want="A lesson from your pool applies to what you just did (lesson ${L1}; trigger: a command you just ran):"$'\n'"Regenerate the migrations first."
	[ "$(_context)" = "$want" ]
	[ "$(tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -r '.payload.tool')" = "Bash" ]
}

@test "a quoted command shows nothing" {
	_arm "$REPO" "$(_cmd_lesson)"
	run "$HOOK" <<<"$(_bash 'echo "pnpm generate:migrations"')"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
}

@test "no armed file: exit 0, no output, no event" {
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
}

@test "a corrupt armed file shows nothing" {
	printf '{not json' >"${SESSION_DIR}/armed.json"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
	[ "$(_health_failures)" = "1" ]
}

@test "armed.json without repo_root shows nothing" {
	printf '{"armed_version":1,"lessons":[%s]}\n' "$(_file_lesson)" >"${SESSION_DIR}/armed.json"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
	[ "$(_health_failures)" = "1" ]
}

@test "an armed_version other than 1 shows nothing" {
	_arm "$REPO" "$(_file_lesson)"
	jq '.armed_version = 2' "${SESSION_DIR}/armed.json" >"${SESSION_DIR}/armed.tmp"
	mv "${SESSION_DIR}/armed.tmp" "${SESSION_DIR}/armed.json"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_health_failures)" = "1" ]
}

@test "a non-integer revision is not emitted" {
	_arm "$REPO" "$(_lesson "$L1" "$T1" "claim" file 'schema\.ts$' '"x"')"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
	[ ! -d "${SESSION_DIR}/shown/${L1}" ]
}

@test "a file outside the repository shows nothing" {
	_arm "$REPO" "$(_file_lesson)"
	mkdir -p "${BATS_TEST_TMPDIR}/other/packages/db/src"
	: >"${BATS_TEST_TMPDIR}/other/packages/db/src/schema.ts"
	run "$HOOK" <<<"$(_edit "${BATS_TEST_TMPDIR}/other/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
}

@test "a file reached through a symlinked root matches" {
	_arm "$REPO" "$(_file_lesson)"
	ln -s "$REPO" "${BATS_TEST_TMPDIR}/link"
	: >"${REPO}/packages/db/src/schema.ts"
	run "$HOOK" <<<"$(_edit "${BATS_TEST_TMPDIR}/link/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[[ "$(_context)" == *"your edit to packages/db/src/schema.ts"* ]]
}

@test "a path with a newline never matches" {
	_arm "$REPO" "$(_lesson "$L1" "$T1" "claim" file 'schema')"
	: >"${REPO}/packages/db/src/sch"$'\n'"ema.ts"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/sch"$'\n'"ema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
}

@test "a lesson whose id is not a ULID is never shown" {
	_arm "$REPO" "$(_lesson "../../etc" "$T1" "claim" file 'schema\.ts$')"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
	[ ! -d "${SESSION_DIR}/shown" ] || [ -z "$(ls -A "${SESSION_DIR}/shown")" ]
}

@test "the note never carries a gate decision" {
	_arm "$REPO" "$(_file_lesson)"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	run jq -e '[.. | objects | keys[]] | any(. == "permissionDecision" or . == "decision" or . == "continue")' <<<"$output"
	[ "$status" -ne 0 ]
}

@test "three matching lessons: two shown now, the third on the next match" {
	_arm "$REPO" \
		"$(_lesson "$L1" "$T1" "first" file 'schema\.ts$')" \
		"$(_lesson "$L2" "$T2" "second" file 'schema\.ts$')" \
		"$(_lesson "$L3" "$T3" "third" file 'schema\.ts$')"
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	ctx="$(_context)"
	[[ "$ctx" == *first* && "$ctx" == *second* && "$ctx" != *third* ]] || return 1
	# Blocks are joined by a blank line.
	[[ "$ctx" == *$'first\n\nA lesson from your pool'* ]] || return 1
	[ "$(_event_count)" = "2" ]
	run "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	ctx="$(_context)"
	[[ "$ctx" == *third* && "$ctx" != *first* ]] || return 1
	[ "$(_event_count)" = "3" ]
}

# A wrapper first on PATH that logs one line per jq call the hook itself makes,
# then runs the real jq. The vendored hook-health.sh makes three calls of its
# own on every run (-rn for the start stamp, -r for the context, and -cn --arg
# hook for the record); they are not the hook's cost, so they are skipped.
_count_jq() {
	local real bin="${BATS_TEST_TMPDIR}/jqbin"
	real="$(command -v jq)"
	mkdir -p "$bin"
	{
		printf '#!/bin/sh\ncase "$1 $2 $3" in\n'
		printf '  "-rn "*|"-r "*|"-cn --arg hook") ;;\n'
		printf '  *) echo call >>"%s" ;;\nesac\nexec "%s" "$@"\n' "${BATS_TEST_TMPDIR}/jq-calls" "$real"
	} >"${bin}/jq"
	chmod +x "${bin}/jq"
	export PATH="${bin}:${PATH}"
	: >"${BATS_TEST_TMPDIR}/jq-calls"
}
_jq_calls() { wc -l <"${BATS_TEST_TMPDIR}/jq-calls" | tr -d ' '; }

@test "a miss in a session with a shown marker costs two jq calls" {
	_arm "$REPO" "$(_file_lesson)"
	mkdir -p "${SESSION_DIR}/shown/${L2}"
	: >"${REPO}/packages/db/src/other.ts"
	# Built before the wrapper goes on PATH, so the helper's own jq is not counted.
	input="$(_edit "${REPO}/packages/db/src/other.ts")"
	_count_jq
	run "$HOOK" <<<"$input"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_jq_calls)" = "2" ]
}

@test "no armed file costs one jq call" {
	input="$(_edit "${REPO}/packages/db/src/schema.ts")"
	_count_jq
	run "$HOOK" <<<"$input"
	[ "$status" -eq 0 ]
	[ "$(_jq_calls)" = "1" ]
}

@test "an emit failure changes neither output nor exit code" {
	_arm "$REPO" "$(_file_lesson)"
	# The log's parent is a regular file, so the append cannot succeed.
	: >"${BATS_TEST_TMPDIR}/not-a-dir"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/not-a-dir/events.jsonl"
	run --separate-stderr "$HOOK" <<<"$(_edit "${REPO}/packages/db/src/schema.ts")"
	[ "$status" -eq 0 ]
	[[ "$(_context)" == *"Run pnpm generate:migrations"* ]] || return 1
	[ ! -f "$ONLOOKER_EVENTS_LOG" ]
}

# _path_without_realpath: a PATH holding every tool the hook could need and
# no realpath (a minimal Linux image, or macOS before 13).
_path_without_realpath() {
	local bin="${BATS_TEST_TMPDIR}/no-realpath-bin" dir f name
	mkdir -p "$bin"
	local IFS=:
	for dir in $PATH; do
		[ -d "$dir" ] || continue
		for f in "$dir"/*; do
			[ -x "$f" ] && [ -f "$f" ] || continue
			name="${f##*/}"
			[ "$name" = "realpath" ] && continue
			[ -e "${bin}/${name}" ] || ln -s "$f" "${bin}/${name}"
		done
	done
	printf '%s' "$bin"
}

@test "without realpath on PATH a file trigger still shows, through a symlinked root" {
	_arm "$REPO" "$(_file_lesson)"
	ln -s "$REPO" "${BATS_TEST_TMPDIR}/link"
	input="$(_edit "${BATS_TEST_TMPDIR}/link/packages/db/src/schema.ts")"
	bin="$(_path_without_realpath)"
	[ ! -e "${bin}/realpath" ]
	PATH="$bin" run bash -c 'command -v realpath'
	[ "$status" -ne 0 ] || return 1
	PATH="$bin" run "$HOOK" <<<"$input"
	[ "$status" -eq 0 ]
	[[ "$(_context)" == *"your edit to packages/db/src/schema.ts"* ]] || return 1
	[ "$(_event_count)" = "1" ]
}

@test "without realpath a file in a directory that does not exist shows nothing" {
	_arm "$REPO" "$(_file_lesson)"
	input="$(_edit "${REPO}/packages/nope/schema.ts")"
	bin="$(_path_without_realpath)"
	PATH="$bin" run "$HOOK" <<<"$input"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" = "0" ]
}

# A large Bash command (a heredoc, a pasted log) must not cost seconds on every
# call of an armed session: jq's global regexes are quadratic in the input.
_now_ms() { jq -n 'now * 1000 | floor'; }
# _big_command <bytes>: a many-segment command of about that size.
_big_command() { yes 'echo hello world; ls -la | grep foo && true' | head -c "$1"; }

@test "a 100 KB command with a command trigger armed is matched in bounded time" {
	_arm "$REPO" "$(_cmd_lesson)"
	input="$(_bash "$(_big_command 100000)")"
	start="$(_now_ms)"
	run "$HOOK" <<<"$input"
	elapsed=$(($(_now_ms) - start))
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	echo "elapsed ${elapsed} ms" >&3
	[ "$elapsed" -lt 1500 ]
}

@test "a 100 KB command with only file triggers armed is skipped quickly" {
	_arm "$REPO" "$(_file_lesson)"
	input="$(_bash "$(_big_command 100000)")"
	start="$(_now_ms)"
	run "$HOOK" <<<"$input"
	elapsed=$(($(_now_ms) - start))
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	echo "elapsed ${elapsed} ms" >&3
	[ "$elapsed" -lt 1500 ]
}

@test "a command trigger matching inside the first 16 KB still shows" {
	_arm "$REPO" "$(_cmd_lesson)"
	run "$HOOK" <<<"$(_bash "pnpm generate:migrations; $(_big_command 100000)")"
	[ "$status" -eq 0 ]
	[[ "$(_context)" == *"Regenerate the migrations first."* ]] || return 1
	[ "$(_event_count)" = "1" ]
}

@test "a NotebookEdit path is read from notebook_path" {
	_arm "$REPO" "$(_lesson "$L1" "$T1" "nb" file 'schema\.ts$')"
	run "$HOOK" <<<"$(jq -cn --arg f "${REPO}/packages/db/src/schema.ts" '{session_id:"s1", cwd:env.HOME, tool_name:"NotebookEdit", tool_input:{notebook_path:$f}}')"
	[ "$status" -eq 0 ]
	[[ "$(_context)" == *nb* ]] || return 1
	[ "$(tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -r '.payload.tool')" = "NotebookEdit" ]
}
