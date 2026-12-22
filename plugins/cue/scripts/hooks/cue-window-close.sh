#!/usr/bin/env bash
# cue PreCompact / SessionEnd hook: close the session's open windows (ONL-383).
#
# A window counts the hooked calls after a showing (cue-window.sh). It closes
# early here: at compaction, because after it the lesson's note is no longer
# in context and later calls are not calls made with the lesson in view; and
# at session end. Each open window is claimed with mkdir, so a window the
# PostToolUse hook is closing at the same moment is emitted once.
#
# The emits are detached: a plugin's SessionEnd hook gets 1,500 ms, and a
# node start per event would risk it. Prints nothing. Always exits 0.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "cue-window-close"

# shellcheck source=../lib/cue-paths.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-paths.sh"
# shellcheck source=../lib/cue-events.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-events.sh"
# shellcheck source=../lib/cue-window.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-window.sh"

INPUT=$(cat)
hook_health_context "$INPUT"

SESSION_ID="" HOOK_EVENT=""
{
	IFS= read -r -d '' SESSION_ID
	IFS= read -r -d '' HOOK_EVENT
} < <(printf '%s' "$INPUT" | jq -j '
	def s: if type == "string" then . else "" end;
	(.session_id | s) + "\u0000" + (.hook_event_name | s) + "\u0000"' 2>/dev/null)
_HOOK_SESSION_ID="$SESSION_ID"
export _HOOK_SESSION_ID

case "$HOOK_EVENT" in
	PreCompact) REASON="compacted" ;;
	SessionEnd) REASON="session_end" ;;
	*) hook_health_exit 0 ;;
esac

cue_valid_session_id "$SESSION_ID" || hook_health_exit 0
SESSION_DIR=$(cue_session_dir "$SESSION_ID")

# The common path: no lesson was shown this session.
[[ -d "${SESSION_DIR}/shown" ]] || hook_health_exit 0

CLOSING=()
for _ldir in "${SESSION_DIR}/shown/"*; do
	cue_window_is_open "$_ldir" || continue
	cue_window_claim "$_ldir" && CLOSING+=("$_ldir")
done

[[ ${#CLOSING[@]} -gt 0 ]] || hook_health_exit 0

(
	for _ldir in "${CLOSING[@]}"; do
		cue_window_emit "$_ldir" "$REASON" || true
	done
) </dev/null >/dev/null 2>&1 &
disown 2>/dev/null || true

hook_health_exit 0
