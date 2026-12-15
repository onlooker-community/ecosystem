#!/usr/bin/env bash
# Onlooker Session Start Tracker
# Invoked by SessionStart (matcher: *) when a session starts or resumes.
#
# Initializes per-session tracker state and emits session.start for
# startup, resume, and clear sources (compact is metadata-only).
#
# Usage:
#   echo "$INPUT" | session-start-tracker.sh

set -uo pipefail # No -e: never block session startup

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/validate-path.sh"
source "$SCRIPT_DIR/../lib/onlooker-schema.sh"
source "$SCRIPT_DIR/../lib/tool-history.sh"
source "$SCRIPT_DIR/../lib/session-tracker.sh"

hook_register "session-start-tracker" "Session Start Tracker" "Records session.start and initializes session tracker"

INPUT=$(cat)
hook_set_context "$INPUT" "SessionStart"

SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // "unknown"')
SOURCE=$(echo "$INPUT" | jq -r '.source // "startup"')

session_tracker_record_start "$SESSION_ID" "$INPUT" || hook_failure "Failed to record session start metadata"

# Build and emit session.start detached. Nothing reads it before this hook
# exits, and the two steps were over half the hook's time: the payload's git
# and jq calls (~56ms) and node (~54ms), on the hook that sets the
# SessionStart span (ONL-363). Same shape as bursar's emit (ONL-296):
# output discarded, stdin closed, fd 3 closed so a bats run doesn't wait on
# it, disowned. A failed emit is no longer reported through hook_failure: from
# here it would write a second final record for a run already marked success.
_emit_session_start() {
	local payload
	payload=$(session_tracker_build_start_payload "$INPUT")
	[[ -n "$payload" ]] || return 0
	session_tracker_emit "$SESSION_ID" "session.start" "$payload" "$INPUT"
}

# Compaction reuses the session; do not emit another session.start.
if [[ "$SOURCE" != "compact" ]]; then
	_emit_session_start </dev/null >/dev/null 2>&1 3>&- &
	disown 2>/dev/null || true
fi

hook_success
exit 0
