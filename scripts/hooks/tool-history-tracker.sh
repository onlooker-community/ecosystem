#!/usr/bin/env bash
# Onlooker Tool History Tracker
# Invoked by PostToolUse and PostToolUseFailure (matcher: *) after each tool call.
#
# Also clears the permission prompt a call answered, and records an
# interrupted call as session.interrupted (scripts/lib/friction.sh).
#
# Appends canonical OnlookerEvent records to:
#   ~/.onlooker/session-history/<session_id>.jsonl  (per-session analysis)
#   ~/.onlooker/logs/onlooker-events.jsonl           (global telemetry)
#
# Usage:
#   echo "$INPUT" | tool-history-tracker.sh

set -uo pipefail # No -e: never block or alter tool results

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/validate-path.sh"
source "$SCRIPT_DIR/../lib/onlooker-schema.sh"
source "$SCRIPT_DIR/../lib/tool-history.sh"
source "$SCRIPT_DIR/../lib/session-tracker.sh"
source "$SCRIPT_DIR/../lib/friction.sh"

hook_register "tool-history-tracker" "Tool History Tracker" "Records canonical tool events to session JSONL"

INPUT=$(cat)

HOOK_EVENT=$(echo "$INPUT" | jq -r '.hook_event_name // "PostToolUse"')
hook_set_context "$INPUT" "$HOOK_EVENT"

SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // "unknown"')
turn_state_export "$SESSION_ID"

RECORD=$(tool_history_build_record "$INPUT")
if [[ -n "$RECORD" ]]; then
	tool_history_append "$SESSION_ID" "$RECORD" || hook_failure "Failed to append session history"
	onlooker_append_event "$RECORD" || hook_failure "Failed to append global event log"
fi

# The call ran, so a permission prompt for it was answered (ONL-381).
friction_pending_resolve "$SESSION_ID" "$INPUT" || hook_failure "Failed to resolve pending prompt"

# An interrupted tool call is also a session.interrupted, alongside the failed
# tool.* event above, which stays as it was.
if [[ "$HOOK_EVENT" == "PostToolUseFailure" ]]; then
	TOOL_NAME=$(printf '%s' "$INPUT" | jq -r 'select(.is_interrupt == true) | .tool_name // ""' 2>/dev/null)
	if [[ -n "$TOOL_NAME" ]]; then
		INTERRUPT_PAYLOAD=$(jq -cn --arg tool "$(friction_tool_bucket "$TOOL_NAME")" '{scope: "tool", tool: $tool}')
		session_tracker_emit "$SESSION_ID" "session.interrupted" "$INTERRUPT_PAYLOAD" "$INPUT" \
			</dev/null >/dev/null 2>&1 3>&- &
		disown 2>/dev/null || true
	fi
fi

hook_success
exit 0
