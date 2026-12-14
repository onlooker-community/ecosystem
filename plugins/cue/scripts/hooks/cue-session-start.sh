#!/usr/bin/env bash
# cue SessionStart hook: arm the session.
#
# Asks (through the detached worker cue-arm.sh) for the lessons whose triggers
# could fire in this session and stores them under
# $ONLOOKER_DIR/cue/<session_id>/armed.json. Prints nothing: SessionStart
# output reaches the model, and arming is bookkeeping.
#
# Always exits 0. A missing onlooker CLI or a worker failure leaves the
# session unarmed and recorded in hook-health, never blocked.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "cue-session-start"

# shellcheck source=../lib/cue-paths.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-paths.sh"
# shellcheck source=../lib/cue-config.sh
source "${PLUGIN_ROOT}/scripts/lib/cue-config.sh"

INPUT=$(cat)
hook_health_context "$INPUT"

printf '%s' "$INPUT" | jq -e 'type == "object"' >/dev/null 2>&1 \
	|| { hook_health_failure "input"; hook_health_exit 0; }
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // ""')
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // ""')
[[ -z "$CWD" ]] && CWD="$PWD"

cue_valid_session_id "$SESSION_ID" \
	|| { hook_health_failure "invalid session id"; hook_health_exit 0; }

SESSION_DIR=$(cue_session_dir "$SESSION_ID")
mkdir -p "$SESSION_DIR" 2>/dev/null \
	|| { hook_health_failure "session dir"; hook_health_exit 0; }

cue_config_load "$CWD"
RETENTION=$(cue_config_get '.cue.retention_days')
case "$RETENTION" in '' | null | *[!0-9]*) RETENTION=7 ;; esac

# Sessions never announce their end, so age is the only signal. mkdir -p on an
# existing directory does not refresh its mtime, so a reused session id (a
# resume) can have an old directory; it is excluded by name, never by age.
find "$(dirname "$SESSION_DIR")" -mindepth 1 -maxdepth 1 -type d ! -name "$SESSION_ID" \
	-mtime +"$RETENTION" -exec rm -rf {} + 2>/dev/null || true

if ! command -v onlooker >/dev/null 2>&1; then
	hook_health_failure "onlooker CLI not found"
	hook_health_exit 0
fi

WORKER="${PLUGIN_ROOT}/scripts/lib/cue-arm.sh"
[[ -x "$WORKER" ]] || { hook_health_failure "worker missing"; hook_health_exit 0; }

if [[ "${CUE_ARM_FOREGROUND:-}" == "1" ]]; then
	"$WORKER" "$SESSION_ID" "$CWD" >/dev/null 2>&1 || true
	hook_health_exit 0
fi

# Detached: the CLI reads the lesson store and must not hold the session start.
# setsid keeps the worker out of the terminal's hangup; nohup alone on macOS,
# where setsid needs coreutils. The worker inherits ONLOOKER_DIR and PATH.
if command -v setsid >/dev/null 2>&1; then
	nohup setsid "$WORKER" "$SESSION_ID" "$CWD" >/dev/null 2>&1 &
else
	nohup "$WORKER" "$SESSION_ID" "$CWD" >/dev/null 2>&1 &
fi
disown 2>/dev/null || true

hook_health_exit 0
