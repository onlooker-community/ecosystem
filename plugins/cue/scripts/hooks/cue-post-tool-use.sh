#!/usr/bin/env bash
# cue PostToolUse hook: show a matched lesson to the agent, once per session.
#
# Reads the session's armed.json, matches the tool call against the lessons'
# triggers, and returns the claim of each match (at most two) as additional
# context. Each lesson is claimed with mkdir under <session>/shown/, so it
# is shown once per session; one cue.lesson.shown event, ids only, records
# each showing. Never gates: the output carries context and no decision.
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

INPUT=$(cat)
hook_health_context "$INPUT"

# One jq pass for the payload fields, NUL-separated because a path may hold a
# newline and a command usually does. jq emits the NULs through its own
# \u0000 escape; bash strings cannot carry one in an --arg.
SESSION_ID="" TOOL_NAME="" TOOL_TARGET="" TOOL_COMMAND=""
{
	IFS= read -r -d '' SESSION_ID
	IFS= read -r -d '' TOOL_NAME
	IFS= read -r -d '' TOOL_TARGET
	IFS= read -r -d '' TOOL_COMMAND
} < <(printf '%s' "$INPUT" | jq -j '
	def s: if type == "string" then . else "" end;
	(.session_id | s) + "\u0000"
	+ (.tool_name | s) + "\u0000"
	+ ((.tool_input.file_path? // .tool_input.notebook_path?) | s) + "\u0000"
	+ (.tool_input.command? | s) + "\u0000"' 2>/dev/null)
_HOOK_SESSION_ID="$SESSION_ID"
export _HOOK_SESSION_ID

case "$TOOL_NAME" in
	Edit | Write | MultiEdit | NotebookEdit) KIND="file" ;;
	Bash) KIND="command" ;;
	*) hook_health_exit 0 ;;
esac

cue_valid_session_id "$SESSION_ID" || hook_health_exit 0

SESSION_DIR=$(cue_session_dir "$SESSION_ID")
ARMED="${SESSION_DIR}/armed.json"
# The common path: a session with nothing armed.
[[ -f "$ARMED" ]] || hook_health_exit 0

if [[ "$KIND" == "file" ]]; then
	[[ "$TOOL_TARGET" == /* ]] || hook_health_exit 0
	if command -v realpath >/dev/null 2>&1; then
		SUBJECT=$(realpath "$TOOL_TARGET" 2>/dev/null) || hook_health_exit 0
	else
		# No realpath (a minimal image): resolve the parent directory the way
		# the arming worker does, with cd and pwd -P, and append the basename.
		_dir="${TOOL_TARGET%/*}"
		_base="${TOOL_TARGET##*/}"
		[[ -n "$_dir" ]] || _dir="/"
		[[ -n "$_base" ]] || hook_health_exit 0
		_dir=$(cd "$_dir" 2>/dev/null && pwd -P) || hook_health_exit 0
		SUBJECT="${_dir%/}/${_base}"
	fi
	[[ -n "$SUBJECT" ]] || hook_health_exit 0
else
	[[ -n "$TOOL_COMMAND" ]] || hook_health_exit 0
	# Only the first 16 KB is matched. jq's global regexes are quadratic, so a
	# large heredoc or pasted log would cost seconds on every Bash call, and an
	# argv string over 128 KiB fails outright on Linux. A cut can only cause a
	# miss: an unterminated quote hides the rest.
	SUBJECT="${TOOL_COMMAND:0:16384}"
fi

# Shown ids are the directory names under shown/, collected with a glob (no
# subprocess) and handed to the pick jq as positional arguments. An unmatched
# glob stays literal, which the -d test rejects.
SHOWN=()
for _marker in "${SESSION_DIR}/shown/"*; do
	[[ -d "$_marker" ]] && SHOWN+=("${_marker##*/}")
done

# The second jq. Output is NUL-separated: "ok" or "bad", then six fields per
# pick. "bad" is an armed.json that is not what SessionStart writes: a wrong
# version, or no repo_root (which cue_pick would read as "/", so every
# absolute path would match). A pick whose revision is not an integer >= 1 is
# dropped; the event schema would reject it.
PICK_PROGRAM='
include "cue-match";
def nonul: gsub("\u0000"; "");
$armed[0] as $a
| if ($a | type) == "object"
    and $a.armed_version == 1
    and (($a.repo_root | type) == "string" and ($a.repo_root | length) > 0)
  then
    "ok\u0000",
    ( $a | cue_pick($kind; $input; $ARGS.positional)
      | select((.trigger_revision | type) == "number"
               and .trigger_revision >= 1
               and .trigger_revision == (.trigger_revision | floor))
      | (.lesson_id + "\u0000"
         + ((.claim // "") | tostring | nonul) + "\u0000"
         + .trigger_id + "\u0000"
         + (.trigger_revision | tostring) + "\u0000"
         + ((.path // "") | nonul) + "\u0000") )
  else "bad\u0000"
  end'

VERDICT=""
PICKS=()
{
	IFS= read -r -d '' VERDICT
	while IFS= read -r -d '' _lid; do
		IFS= read -r -d '' _claim
		IFS= read -r -d '' _tid
		IFS= read -r -d '' _rev
		IFS= read -r -d '' _path
		PICKS+=("$_lid" "$_claim" "$_tid" "$_rev" "$_path")
	done
} < <(jq -j -L "${PLUGIN_ROOT}/scripts/lib" -n \
	--slurpfile armed "$ARMED" --arg kind "$KIND" --arg input "$SUBJECT" \
	"$PICK_PROGRAM" --args ${SHOWN[@]+"${SHOWN[@]}"} 2>/dev/null)

case "$VERDICT" in
	ok) ;;
	*) hook_health_failure "armed.json"; hook_health_exit 0 ;;
esac

[[ ${#PICKS[@]} -gt 0 ]] || hook_health_exit 0

mkdir -p "${SESSION_DIR}/shown" 2>/dev/null || { hook_health_failure "shown dir"; hook_health_exit 0; }

NOTE=""
CLAIMED=()
i=0
while ((i < ${#PICKS[@]})); do
	lid="${PICKS[i]}" claim="${PICKS[i + 1]}" tid="${PICKS[i + 2]}" rev="${PICKS[i + 3]}" rel="${PICKS[i + 4]}"
	i=$((i + 5))
	# The claim is the once-per-session guard: mkdir is atomic, so two hooks
	# racing on one lesson cannot both show it.
	mkdir "${SESSION_DIR}/shown/${lid}" 2>/dev/null || continue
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
