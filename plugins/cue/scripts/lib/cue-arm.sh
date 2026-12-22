#!/usr/bin/env bash
# cue's arming worker: ask the onlooker CLI which lessons could fire this
# session and store the answer for the PostToolUse hook.
#
# Usage: cue-arm.sh <session_id> <cwd>
#
# Runs detached from SessionStart (cue-session-start.sh), because the CLI reads
# the lesson store and must not hold the session start. It writes
# <session_dir>/armed.json atomically, shaped like `onlooker playbook --json
# --armed` with repo_root replaced by its resolved physical path. It removes
# armed.json when there is nothing to arm and on any failure, so a stale file
# from an earlier run is never read as current. Every failure is recorded with
# hook_health_failure under the hook name cue-arm.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=hook-health.sh
source "${SCRIPT_DIR}/hook-health.sh"
hook_health_register "cue-arm"

# shellcheck source=cue-paths.sh
source "${SCRIPT_DIR}/cue-paths.sh"
# shellcheck source=cue-config.sh
source "${SCRIPT_DIR}/cue-config.sh"
# shellcheck source=cue-events.sh
source "${SCRIPT_DIR}/cue-events.sh"
# shellcheck source=cue-window.sh
source "${SCRIPT_DIR}/cue-window.sh"

SESSION_ID="${1:-}"
CWD="${2:-}"
export _HOOK_SESSION_ID="$SESSION_ID"

cue_valid_session_id "$SESSION_ID" || { hook_health_failure "invalid session id"; hook_health_exit 0; }
SESSION_DIR=$(cue_session_dir "$SESSION_ID")
ARMED="${SESSION_DIR}/armed.json"
TMP=""

_cue_fail() {
	[[ -n "$TMP" ]] && rm -f "$TMP"
	rm -f "$ARMED"
	hook_health_failure "$1"
	hook_health_exit 0
}

[[ -d "$CWD" ]] || _cue_fail "cwd missing"
mkdir -p "$SESSION_DIR" 2>/dev/null || _cue_fail "session dir"

# Windows left open by sessions that never ended cleanly (ONL-383). Before the
# CLI call, so an arming failure cannot skip it; this worker is detached, so
# the emits never hold the session start.
cue_window_sweep "$(dirname "$SESSION_DIR")" "$SESSION_ID"

cue_config_load "$CWD"
TIMEOUT=$(cue_config_get '.cue.arm_timeout_seconds')
case "$TIMEOUT" in '' | null | *[!0-9]*) TIMEOUT=10 ;; esac

_cue_run_cli() {
	cd "$CWD" || return 1
	if command -v timeout >/dev/null 2>&1; then
		timeout "$TIMEOUT" onlooker playbook --json --armed 2>/dev/null
	elif command -v gtimeout >/dev/null 2>&1; then
		gtimeout "$TIMEOUT" onlooker playbook --json --armed 2>/dev/null
	else
		onlooker playbook --json --armed 2>/dev/null
	fi
}

OUT=$(_cue_run_cli) || _cue_fail "onlooker playbook failed"

printf '%s' "$OUT" | jq -e '.armed_version == 1 and (.lessons | type) == "array"' >/dev/null 2>&1 \
	|| _cue_fail "unsupported armed output"

# Nothing to arm is a normal answer, not a failure: drop any earlier file.
if [[ "$(printf '%s' "$OUT" | jq '.lessons | length')" == "0" ]]; then
	rm -f "$ARMED"
	hook_health_exit 0
fi

printf '%s' "$OUT" | jq -e '(.repo_root | type) == "string"' >/dev/null 2>&1 \
	|| _cue_fail "no repo root"

ROOT=$(printf '%s' "$OUT" | jq -r '.repo_root')
RESOLVED=$(cd "$ROOT" 2>/dev/null && pwd -P) || _cue_fail "repo root unresolvable"

TMP=$(mktemp "${SESSION_DIR}/.armed.XXXXXX") || _cue_fail "temp file"
printf '%s' "$OUT" | jq --arg r "$RESOLVED" '.repo_root = $r' >"$TMP" 2>/dev/null \
	|| _cue_fail "write"
mv -f "$TMP" "$ARMED" || _cue_fail "rename"

hook_health_exit 0
