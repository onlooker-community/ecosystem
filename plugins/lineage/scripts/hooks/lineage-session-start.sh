#!/usr/bin/env bash
# lineage SessionStart hook: start the survival scan (ONL-385).
#
# Measures, in a detached worker, how many of the agent's added lines are
# still on the default branch at least `lineage.survival.days` after the
# change. The session never waits for it. Prints nothing: SessionStart output
# reaches the model, and this is bookkeeping.
#
# Runs at most once per `survival.min_interval_minutes` per project, and only
# where a change ledger exists. Always exits 0.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "lineage-session-start"

# shellcheck source=../lib/lineage-config.sh
source "${PLUGIN_ROOT}/scripts/lib/lineage-config.sh"
# shellcheck source=../lib/lineage-record.sh
source "${PLUGIN_ROOT}/scripts/lib/lineage-record.sh"
# shellcheck source=../lib/onlooker-project-key.sh
source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"

INPUT=$(cat)
hook_health_context "$INPUT"

SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // ""' 2>/dev/null) || SESSION_ID=""
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // ""' 2>/dev/null) || CWD=""
[[ -z "$CWD" ]] && CWD="$PWD"

lineage_config_load "$CWD"
lineage_config_survival_enabled || hook_health_exit 0

onlooker_project_resolve "$CWD"
PROJECT_KEY="${ONLOOKER_PROJECT_KEY:-}"
[[ -z "$PROJECT_KEY" ]] && hook_health_exit 0

DIR=$(lineage_record_dir "$PROJECT_KEY")
[[ -f "${DIR}/changes.jsonl" ]] || hook_health_exit 0

# Throttle on the last scan's own timestamp. A scan stopped by its budget or
# event cap leaves the rest for the next one, so this also paces a backfill.
INTERVAL=$(lineage_config_survival_int min_interval_minutes)
if [[ -f "${DIR}/survival.json" && "$INTERVAL" -gt 0 ]]; then
	LAST=$(jq -r '.scanned_at // "" | if . == "" then 0 else (fromdateiso8601? // 0) end' \
		"${DIR}/survival.json" 2>/dev/null) || LAST=0
	[[ "$LAST" =~ ^[0-9]+$ ]] || LAST=0
	if (( $(lineage_now_epoch) - LAST < INTERVAL * 60 )); then
		hook_health_exit 0
	fi
fi

command -v node >/dev/null 2>&1 || { hook_health_failure "node not found"; hook_health_exit 0; }

WORKER="${PLUGIN_ROOT}/scripts/lib/lineage-survival-worker.sh"
[[ -x "$WORKER" ]] || { hook_health_failure "worker missing"; hook_health_exit 0; }

if [[ "${LINEAGE_SURVIVAL_FOREGROUND:-}" == "1" ]]; then
	"$WORKER" "$CWD" "$PROJECT_KEY" "$SESSION_ID" >/dev/null 2>&1 || true
	hook_health_exit 0
fi

# setsid keeps the worker out of the terminal's hangup; nohup alone on macOS,
# where setsid needs coreutils. The worker inherits ONLOOKER_DIR and PATH.
if command -v setsid >/dev/null 2>&1; then
	nohup setsid "$WORKER" "$CWD" "$PROJECT_KEY" "$SESSION_ID" >/dev/null 2>&1 &
else
	nohup "$WORKER" "$CWD" "$PROJECT_KEY" "$SESSION_ID" >/dev/null 2>&1 &
fi
disown 2>/dev/null || true

hook_health_exit 0
