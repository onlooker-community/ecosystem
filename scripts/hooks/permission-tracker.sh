#!/usr/bin/env bash
# Onlooker Permission Tracker
# Invoked by PermissionRequest, PermissionDenied and Interrupt (ONL-381).
#
#   PermissionRequest  -> permission.prompted, and a pending line for the
#                         rejection inference in friction.sh
#   PermissionDenied   -> permission.denied (auto_denied)
#   Interrupt          -> permission.denied (user_rejected) when the person
#                         refused a dialog, session.interrupted otherwise
#
# Interrupt exists from Claude Code 2.1.335; earlier versions ignore the key.
#
# PermissionRequest runs before the dialog appears, so the person waits on
# this hook. It writes the pending line and hands every emission to a detached
# process. It never prints a decision.
#
# Usage:
#   echo "$INPUT" | permission-tracker.sh

set -uo pipefail # No -e: never block or decide a permission prompt

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/validate-path.sh"
source "$SCRIPT_DIR/../lib/onlooker-schema.sh"
source "$SCRIPT_DIR/../lib/tool-history.sh"
source "$SCRIPT_DIR/../lib/session-tracker.sh"
source "$SCRIPT_DIR/../lib/friction.sh"

hook_register "permission-tracker" "Permission Tracker" "Records permission prompts, denials and interrupts"

INPUT=$(cat)

# One jq pass for every field, including the canonical form the pairing key
# hashes; a second jq would cost the person another ~5ms before the dialog.
# The separator is the unit separator, not a tab: tab is IFS whitespace, so
# read would collapse an empty field. tojson escapes it inside the canonical.
IFS=$'\x1f' read -r HOOK_EVENT SESSION_ID TOOL_NAME MODE SUGGESTED SOURCE REASON VIA CANONICAL < <(
	printf '%s' "$INPUT" | jq -r '[
		(.hook_event_name // ""),
		(.session_id // "unknown"),
		(.tool_name // ""),
		(.permission_mode // ""),
		((.permission_suggestions // []) | length > 0 | tostring),
		(.source // ""),
		(.reason // ""),
		(.via // ""),
		('"$FRICTION_CANONICAL_JQ"')
	] | map(tostring) | join("\u001f")' 2>/dev/null
)
hook_set_context "$INPUT" "${HOOK_EVENT:-PermissionRequest}"
turn_state_export "${SESSION_ID:-unknown}"

BUCKET=$(friction_tool_bucket "${TOOL_NAME:-}")

_detach() {
	"$@" </dev/null >/dev/null 2>&1 3>&- &
	disown 2>/dev/null || true
}

_emit() {
	session_tracker_emit "$SESSION_ID" "$1" "$2" "$INPUT"
}

_emit_interrupt() {
	local bucket payload
	if [[ "$REASON" == "permission_denied" ]]; then
		# The prompt this answered is no longer pending, so it must not be
		# counted again as unanswered.
		bucket=$(friction_pending_pop "$SESSION_ID") || bucket="$BUCKET"
		friction_emit_denied "$SESSION_ID" "$bucket" "user_rejected" "interrupt_hook" "$INPUT"
		return
	fi
	payload=$(jq -cn \
		--arg source "$(friction_enum "$SOURCE" other user session system)" \
		--arg reason "$(friction_enum "$REASON" other stop rewind)" \
		--arg via "$(friction_enum "$VIA" other terminal client)" \
		'{scope: "turn", source: $source, reason: $reason, via: $via}')
	_emit "session.interrupted" "$payload"
}

case "$HOOK_EVENT" in
PermissionRequest)
	# The same key tool-history-tracker computes when the call goes on to run.
	KEY=$(friction_pending_key_of "${CANONICAL:-}")
	if [[ -n "$KEY" ]]; then
		friction_pending_add "$SESSION_ID" "$KEY" "$BUCKET" || hook_failure "Failed to record pending prompt"
	fi
	# printf, not jq: every value is a fixed enum member, so none needs quoting.
	MODE=$(friction_enum "$MODE" "(other)" default plan acceptEdits auto dontAsk bypassPermissions)
	[[ "${SUGGESTED:-}" == "true" ]] || SUGGESTED=false
	PAYLOAD=$(printf '{"tool":"%s","permission_mode":"%s","suggested_rule":%s}' "$BUCKET" "$MODE" "$SUGGESTED")
	_detach _emit "permission.prompted" "$PAYLOAD"
	;;
PermissionDenied)
	friction_pending_resolve "$SESSION_ID" "$INPUT"
	_detach friction_emit_denied "$SESSION_ID" "$BUCKET" "auto_denied" "permission_denied_hook" "$INPUT"
	;;
Interrupt)
	_detach _emit_interrupt
	;;
esac

hook_success
exit 0
