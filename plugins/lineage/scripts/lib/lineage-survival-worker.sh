#!/usr/bin/env bash
# lineage survival worker (ONL-385): measure which of the agent's added lines
# are still on the default branch, then emit the results.
#
# Started detached by lineage-session-start.sh, so nothing here holds a
# session. One run:
#   1. takes the project's survival lock, or leaves if another run holds it;
#   2. runs lineage-survival.mjs, which writes the state file (watermark and
#      held changes) and prints one emit-batch params line per event;
#   3. sends every line through ONE `onlooker-event.mjs emit-batch` process
#      and appends the results to the shared log.
#
# Step 3 is deliberately not lineage_emit_event in a loop: that starts a node
# process per event, about a minute for a 900-event backfill. Step 2 has
# already written the state when step 3 runs, so a run killed in between
# loses its events rather than emitting them twice on the next run.
#
# Usage: lineage-survival-worker.sh <cwd> <project_key> <session_id>
# Always exits 0.

set -uo pipefail

CWD="${1:-}"
PROJECT_KEY="${2:-}"
SESSION_ID="${3:-}"
[[ -z "$CWD" || -z "$PROJECT_KEY" ]] && exit 0

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export CLAUDE_PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "${LIB_DIR}/../.." && pwd)}"

# shellcheck source=./portable-lock.sh
source "${LIB_DIR}/portable-lock.sh"
# shellcheck source=./lineage-config.sh
source "${LIB_DIR}/lineage-config.sh"
# shellcheck source=./lineage-record.sh
source "${LIB_DIR}/lineage-record.sh"
# shellcheck source=./lineage-events.sh
source "${LIB_DIR}/lineage-events.sh"

command -v node >/dev/null 2>&1 || exit 0

lineage_config_load "$CWD"

DIR=$(lineage_record_dir "$PROJECT_KEY")
LEDGER="${DIR}/changes.jsonl"
STATE="${DIR}/survival.json"
LOCK="${DIR}/survival.lock"
[[ -f "$LEDGER" ]] || exit 0

# One second: a live holder is never broken (portable-lock.sh), so this only
# waits out a holder that is finishing, then leaves the scan to it.
lock_acquire "$LOCK" 1 || exit 0
trap 'lock_release "$LOCK"' EXIT

REPO=$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null) || REPO="$CWD"

PARAMS=$(node "${LIB_DIR}/lineage-survival.mjs" \
	--ledger="$LEDGER" --state="$STATE" --repo="$REPO" \
	--project-key="$PROJECT_KEY" --session-id="$SESSION_ID" \
	--days="$(lineage_config_survival_int days)" \
	--landing-days="$(lineage_config_survival_int landing_window_days)" \
	--budget-ms="$(lineage_config_survival_int budget_ms)" \
	--max-events="$(lineage_config_survival_int max_events_per_run)" \
	--backfill-days="$(lineage_config_survival_int backfill_max_age_days)" \
	--min-line-chars="$(lineage_config_survival_int min_line_chars)" \
	2>/dev/null) || true
[[ -z "$PARAMS" ]] && exit 0

EVENT_JS=$(_lineage_event_js_path) || exit 0
LOG="${ONLOOKER_EVENTS_LOG:-${ONLOOKER_DIR:-$HOME/.onlooker}/logs/onlooker-events.jsonl}"
mkdir -p "$(dirname "$LOG")" 2>/dev/null || exit 0

# A rejected line drops alone and the exit is non-zero; the lines on stdout
# are good either way, so they are appended regardless.
EVENTS=$(printf '%s\n' "$PARAMS" \
	| ONLOOKER_DIR="${ONLOOKER_DIR:-$HOME/.onlooker}" ONLOOKER_PLUGIN_NAME=lineage \
		node "$EVENT_JS" emit-batch 2>/dev/null) || true

while IFS= read -r line; do
	[[ -n "$line" ]] && onlooker_append_line "$LOG" "$line"
done <<<"$EVENTS"

exit 0
