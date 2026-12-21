#!/usr/bin/env bash
# Onlooker Turn Tracker
# Invoked by UserPromptSubmit when the user submits a prompt.
#
# Advances per-session turn_number (first prompt stays at turn 1) and emits
# canonical session.prompt for telemetry.
#
# Usage:
#   echo "$INPUT" | turn-tracker.sh

set -uo pipefail # No -e: never block prompt submission

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/validate-path.sh"
source "$SCRIPT_DIR/../lib/onlooker-schema.sh"
source "$SCRIPT_DIR/../lib/tool-history.sh"
source "$SCRIPT_DIR/../lib/session-tracker.sh"
source "$SCRIPT_DIR/../lib/turn-tracker.sh"
source "$SCRIPT_DIR/../lib/friction.sh"

hook_register "turn-tracker" "Turn Tracker" "Tracks conversation turns and emits session.prompt"

INPUT=$(cat)
hook_set_context "$INPUT" "UserPromptSubmit"

SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // "unknown"')
PROMPT=$(echo "$INPUT" | jq -r '.prompt // ""')

turn_tracker_on_user_prompt "$SESSION_ID" || hook_failure "Failed to advance turn state"
turn_state_export "$SESSION_ID"

PAYLOAD=$(turn_tracker_build_prompt_payload "$SESSION_ID" "$PROMPT")
if [[ -n "$PAYLOAD" ]]; then
	session_tracker_emit "$SESSION_ID" "session.prompt" "$PAYLOAD" "$INPUT" \
		|| hook_failure "Failed to emit session.prompt"
fi

# A permission prompt still pending at the next prompt was rejected: the call
# never ran (ONL-381). Detached, because nothing reads it before the turn.
if [[ -s "$(friction_pending_file "$SESSION_ID")" ]]; then
	friction_emit_unanswered "$SESSION_ID" "$INPUT" </dev/null >/dev/null 2>&1 3>&- &
	disown 2>/dev/null || true
fi

hook_success
exit 0
