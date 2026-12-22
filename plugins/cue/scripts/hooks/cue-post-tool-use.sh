#!/usr/bin/env bash
# cue PostToolUse / PostToolUseFailure hook: show a matched lesson to the
# agent, once per session, and count the calls that follow a showing.
#
# Reads the session's armed.json, matches the tool call against the lessons'
# triggers, and returns the claim of each match (at most two) as additional
# context. Each lesson is claimed with mkdir under <session>/shown/, so it
# is shown once per session; one cue.lesson.shown event, ids only, records
# each showing. Never gates: the output carries context and no decision.
#
# A showing opens a window over the next K hooked calls (cue-window.sh). Each
# later call, failed or not, appends one code to every open window: whether it
# matched the lesson's triggers again, and whether it failed. The K-th call
# closes the window and emits cue.window.closed, detached. A failed call
# (PostToolUseFailure) never shows a lesson; it only updates windows.
#
# Always exits 0. Shown after the tool ran, not before.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "cue-post-tool-use"

# shellcheck source=../lib/cue-paths.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-paths.sh"
# shellcheck source=../lib/cue-events.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-events.sh"
# shellcheck source=../lib/cue-window.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-window.sh"

INPUT=$(cat)
hook_health_context "$INPUT"

# One jq pass for the payload fields, NUL-separated because a path may hold a
# newline and a command usually does. jq emits the NULs through its own
# \u0000 escape; bash strings cannot carry one in an --arg.
SESSION_ID="" TOOL_NAME="" TOOL_TARGET="" TOOL_COMMAND="" HOOK_EVENT="" CWD=""
{
	IFS= read -r -d '' SESSION_ID
	IFS= read -r -d '' TOOL_NAME
	IFS= read -r -d '' TOOL_TARGET
	IFS= read -r -d '' TOOL_COMMAND
	IFS= read -r -d '' HOOK_EVENT
	IFS= read -r -d '' CWD
} < <(printf '%s' "$INPUT" | jq -j '
	def s: if type == "string" then . else "" end;
	(.session_id | s) + "\u0000"
	+ (.tool_name | s) + "\u0000"
	+ ((.tool_input.file_path? // .tool_input.notebook_path?) | s) + "\u0000"
	+ (.tool_input.command? | s) + "\u0000"
	+ (.hook_event_name | s) + "\u0000"
	+ (.cwd | s) + "\u0000"' 2>/dev/null)
_HOOK_SESSION_ID="$SESSION_ID"
export _HOOK_SESSION_ID

case "$TOOL_NAME" in
	Edit | Write | MultiEdit | NotebookEdit) KIND="file" ;;
	Bash) KIND="command" ;;
	*) hook_health_exit 0 ;;
esac

FAILED=false
[[ "$HOOK_EVENT" == "PostToolUseFailure" ]] && FAILED=true

cue_valid_session_id "$SESSION_ID" || hook_health_exit 0

SESSION_DIR=$(cue_session_dir "$SESSION_ID")
ARMED="${SESSION_DIR}/armed.json"
# The common path: a session with nothing armed.
[[ -f "$ARMED" ]] || hook_health_exit 0

# Shown ids are the directory names under shown/, collected with a glob (no
# subprocess) and handed to the pick jq as positional arguments. An unmatched
# glob stays literal, which the -d test rejects. The same loop finds the open
# windows, which live inside those directories.
SHOWN=()
OPEN=()
for _marker in "${SESSION_DIR}/shown/"*; do
	[[ -d "$_marker" ]] || continue
	SHOWN+=("${_marker##*/}")
	cue_window_is_open "$_marker" && OPEN+=("${_marker##*/}")
done

# A failed call shows nothing, so with no open window there is nothing to do.
[[ "$FAILED" == true && ${#OPEN[@]} -eq 0 ]] && hook_health_exit 0

# The subject the triggers are tried against. When it cannot be built (a path
# outside the filesystem, an empty command) the call still counts toward open
# windows, as a non-match.
SUBJECT=""
if [[ "$KIND" == "file" ]]; then
	if [[ "$TOOL_TARGET" == /* ]]; then
		if command -v realpath >/dev/null 2>&1; then
			SUBJECT=$(realpath "$TOOL_TARGET" 2>/dev/null) || SUBJECT=""
		fi
		if [[ -z "$SUBJECT" ]]; then
			# No realpath (a minimal image), or a failed write to a file that does
			# not exist: resolve the parent directory the way the arming worker
			# does, with cd and pwd -P, and append the basename.
			_dir="${TOOL_TARGET%/*}"
			_base="${TOOL_TARGET##*/}"
			[[ -n "$_dir" ]] || _dir="/"
			if [[ -n "$_base" ]] && _dir=$(cd "$_dir" 2>/dev/null && pwd -P); then
				SUBJECT="${_dir%/}/${_base}"
			fi
		fi
	fi
else
	# Only the first 16 KB is matched. jq's global regexes are quadratic, so a
	# large heredoc or pasted log would cost seconds on every Bash call, and an
	# argv string over 128 KiB fails outright on Linux. A cut can only cause a
	# miss: an unterminated quote hides the rest.
	SUBJECT="${TOOL_COMMAND:0:16384}"
fi

[[ -z "$SUBJECT" && ${#OPEN[@]} -eq 0 ]] && hook_health_exit 0

# The second jq. Output is NUL-separated: "ok" or "bad", then tagged records:
# "P" and five fields per pick, "R" and a lesson id per rematch of an open
# window. "bad" is an armed.json that is not what SessionStart writes: a wrong
# version, or no repo_root (which cue_pick would read as "/", so every
# absolute path would match). A pick whose revision is not an integer >= 1 is
# dropped; the event schema would reject it. A failed call picks nothing.
PICK_PROGRAM='
include "cue-match";
def nonul: gsub("\u0000"; "");
$armed[0] as $a
| ($open | split(",") | map(select(length > 0))) as $open_ids
| if ($a | type) == "object"
    and $a.armed_version == 1
    and (($a.repo_root | type) == "string" and ($a.repo_root | length) > 0)
  then
    "ok\u0000",
    ( if $failed or $input == "" then empty
      else $a | cue_pick($kind; $input; $ARGS.positional)
      | select((.trigger_revision | type) == "number"
               and .trigger_revision >= 1
               and .trigger_revision == (.trigger_revision | floor))
      | ("P\u0000" + .lesson_id + "\u0000"
         + ((.claim // "") | tostring | nonul) + "\u0000"
         + .trigger_id + "\u0000"
         + (.trigger_revision | tostring) + "\u0000"
         + ((.path // "") | nonul) + "\u0000")
      end ),
    ( if $input == "" or ($open_ids | length) == 0 then empty
      else $a | cue_rematch($kind; $input; $open_ids) | ("R\u0000" + . + "\u0000")
      end )
  else "bad\u0000"
  end'

_open_csv=""
for _id in ${OPEN[@]+"${OPEN[@]}"}; do _open_csv+="${_open_csv:+,}${_id}"; done

VERDICT=""
PICKS=()
REMATCHED=" "
{
	IFS= read -r -d '' VERDICT
	while IFS= read -r -d '' _tag; do
		case "$_tag" in
			P)
				IFS= read -r -d '' _lid
				IFS= read -r -d '' _claim
				IFS= read -r -d '' _tid
				IFS= read -r -d '' _rev
				IFS= read -r -d '' _path
				PICKS+=("$_lid" "$_claim" "$_tid" "$_rev" "$_path")
				;;
			R)
				IFS= read -r -d '' _lid
				REMATCHED+="${_lid} "
				;;
			*) break ;;
		esac
	done
} < <(jq -j -L "${PLUGIN_ROOT}/scripts/lib" -n \
	--slurpfile armed "$ARMED" --arg kind "$KIND" --arg input "$SUBJECT" \
	--arg open "$_open_csv" --argjson failed "$FAILED" \
	"$PICK_PROGRAM" --args ${SHOWN[@]+"${SHOWN[@]}"} 2>/dev/null)

case "$VERDICT" in
	ok) ;;
	*) hook_health_failure "armed.json"; hook_health_exit 0 ;;
esac

# Count this call in every open window. A window opened by this call's own
# showing is not among them: OPEN was read before any claim below.
CLOSING=()
for _id in ${OPEN[@]+"${OPEN[@]}"}; do
	_ldir="${SESSION_DIR}/shown/${_id}"
	# A window file that is not what cue_window_open writes is closed without
	# an event, once, rather than failing on every later call.
	if ! _k=$(_cue_window_k "$_ldir"); then
		cue_window_claim "$_ldir" && hook_health_failure "window file"
		continue
	fi
	if [[ "$REMATCHED" == *" ${_id} "* ]]; then
		if [[ "$FAILED" == true ]]; then _code="M"; else _code="m"; fi
	else
		if [[ "$FAILED" == true ]]; then _code="f"; else _code="-"; fi
	fi
	_seen=$(cue_window_record "$_ldir" "$_code") || { hook_health_failure "window record"; continue; }
	if [ "$_seen" -ge "$_k" ] && cue_window_claim "$_ldir"; then
		CLOSING+=("$_ldir")
	fi
done

# The closes are emitted detached, so a slow node never holds the tool result.
# Started before the showing below, which waits on its own emits.
if [[ ${#CLOSING[@]} -gt 0 ]]; then
	(
		for _ldir in "${CLOSING[@]}"; do
			cue_window_emit "$_ldir" "call_limit" || true
		done
	) </dev/null >/dev/null 2>&1 &
	disown 2>/dev/null || true
fi

[[ ${#PICKS[@]} -gt 0 ]] || hook_health_exit 0

mkdir -p "${SESSION_DIR}/shown" 2>/dev/null || { hook_health_failure "shown dir"; hook_health_exit 0; }

# Window config is read only here, on a showing, so the per-call path never
# pays for the config loader.
_cue_window_config() {
	[[ -n "${WINDOW_CALLS:-}" ]] && return 0
	# shellcheck source=../lib/cue-config.sh
	source "${PLUGIN_ROOT}/scripts/lib/cue-config.sh"
	cue_config_load "${CWD:-$PWD}"
	WINDOW_ENABLED=$(cue_config_get '.cue.window.enabled')
	WINDOW_CALLS=$(config_get_int "_cue_CONFIG" '.cue.window.calls' "$CUE_WINDOW_DEFAULT_CALLS")
	if [ "$WINDOW_CALLS" -lt 1 ] || [ "$WINDOW_CALLS" -gt "$CUE_WINDOW_MAX_CALLS" ]; then
		WINDOW_CALLS="$CUE_WINDOW_DEFAULT_CALLS"
	fi
}

NOTE=""
CLAIMED=()
i=0
while ((i < ${#PICKS[@]})); do
	lid="${PICKS[i]}" claim="${PICKS[i + 1]}" tid="${PICKS[i + 2]}" rev="${PICKS[i + 3]}" rel="${PICKS[i + 4]}"
	i=$((i + 5))
	# The claim is the once-per-session guard: mkdir is atomic, so two hooks
	# racing on one lesson cannot both show it.
	mkdir "${SESSION_DIR}/shown/${lid}" 2>/dev/null || continue
	_cue_window_config
	if [[ "$WINDOW_ENABLED" != "false" ]]; then
		cue_window_open "${SESSION_DIR}/shown/${lid}" "$tid" "$rev" "$WINDOW_CALLS" \
			|| hook_health_failure "window open"
	fi
	if [[ "$KIND" == "file" ]]; then
		trigger="your edit to ${rel}"
	else
		trigger="a command you just ran"
	fi
	block="A lesson from your pool applies to what you just did (lesson ${lid}; trigger: ${trigger}):"$'\n'"${claim}"
	NOTE+="${NOTE:+$'\n\n'}${block}"
	CLAIMED+=("$lid" "$tid" "$rev")
done

[[ -n "$NOTE" ]] || hook_health_exit 0

jq -cn --arg ctx "$NOTE" \
	'{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $ctx}}'

# After the output, and never able to change it or the exit code.
i=0
while ((i < ${#CLAIMED[@]})); do
	payload=$(jq -cn --arg l "${CLAIMED[i]}" --arg t "${CLAIMED[i + 1]}" --argjson r "${CLAIMED[i + 2]}" --arg tool "$TOOL_NAME" \
		'{lesson_id: $l, trigger_id: $t, trigger_revision: $r, tool: $tool}' 2>/dev/null) || payload=""
	i=$((i + 3))
	[[ -n "$payload" ]] || continue
	cue_emit_event "cue.lesson.shown" "$payload" >/dev/null 2>&1 || true
done

hook_health_exit 0
