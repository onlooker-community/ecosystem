#!/usr/bin/env bash
# Canonical echo event emission.
# Thin wrapper around the ecosystem plugin's onlooker-event.mjs `emit` mode.
#
# Echo ships no hooks since ONL-103, and this lib went with them. Its
# measurement scripts still make model calls, 30 or more a run, and with no
# emitter to pass the shared wrapper none of them reached the event log
# (ONL-375). They emit only onlooker.llm.* now; the echo.* types stay retired.
#
# Usage:
#   echo_emit_event "onlooker.llm.completed" '{"purpose":"pairwise_measure",...}'

_ECHO_PLUGIN_NAME="echo"

# Vendored substrate resolver, located from this file's own path and tolerated
# absent — see substrate-resolve.sh, "FAIL-SOFT CALLERS", for why both.
_ECHO_EVENTS_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${_ECHO_EVENTS_LIB_DIR}/substrate-resolve.sh" ]]; then
	# shellcheck source=plugins/echo/scripts/lib/substrate-resolve.sh
	source "${_ECHO_EVENTS_LIB_DIR}/substrate-resolve.sh"
fi
if [[ -f "${_ECHO_EVENTS_LIB_DIR}/event-append.sh" ]]; then
	# shellcheck source=plugins/echo/scripts/lib/event-append.sh
	source "${_ECHO_EVENTS_LIB_DIR}/event-append.sh"
fi

_echo_event_js_path() {
	if [[ -n "${_ONLOOKER_EVENT_JS:-}" && -f "$_ONLOOKER_EVENT_JS" ]]; then
		printf '%s' "$_ONLOOKER_EVENT_JS"
		return 0
	fi
	# The scripts are run by hand, outside any hook, where CLAUDE_PLUGIN_ROOT
	# is usually unset. Hook-only plugins can lean on it; echo cannot, so it
	# falls back to the plugin root this file sits in.
	local plugin_root="${CLAUDE_PLUGIN_ROOT:-$(cd "${_ECHO_EVENTS_LIB_DIR}/../.." && pwd)}"
	local candidates=(
		"${plugin_root}/scripts/lib/onlooker-event.mjs"
		"${plugin_root}/../../scripts/lib/onlooker-event.mjs"
	)
	local c
	for c in "${candidates[@]}"; do
		[[ -f "$c" ]] && {
			printf '%s' "$c"
			return 0
		}
	done
	# Version-ordered, not glob-ordered (ecosystem-449.35). substrate-resolve.sh
	# does the ordering; this lib only appends the filename it wants.
	local root=""
	if declare -F onlooker_resolve_substrate >/dev/null 2>&1; then
		root="$(onlooker_resolve_substrate "$plugin_root")"
	fi
	if [[ -n "$root" && -f "${root}/scripts/lib/onlooker-event.mjs" ]]; then
		printf '%s' "${root}/scripts/lib/onlooker-event.mjs"
		return 0
	fi
	return 1
}

# A run started from a shell has no session, so its calls land under
# "unknown"; per-project totals still count them.
_echo_session_id() {
	if [[ -n "${CLAUDE_SESSION_ID:-}" ]]; then
		printf '%s' "$CLAUDE_SESSION_ID"
		return 0
	fi
	printf 'unknown'
}

# Emit a single event. Returns 0 on success, non-zero on failure.
echo_emit_event() {
	local event_type="${1:-}"
	local payload="${2:-}"

	[[ -z "$event_type" || -z "$payload" ]] && return 1

	local event_js
	event_js=$(_echo_event_js_path) || {
		printf 'echo-events: cannot locate onlooker-event.mjs\n' >&2
		return 1
	}

	local params
	params=$(jq -n \
		--arg plugin "$_ECHO_PLUGIN_NAME" \
		--arg sid "$(_echo_session_id)" \
		--arg type "$event_type" \
		--argjson payload "$payload" \
		'{plugin: $plugin, session_id: $sid, event_type: $type, payload: $payload}' \
		2>/dev/null) || return 1

	local event stderr_file
	stderr_file=$(mktemp -t echo-event-err.XXXXXX 2>/dev/null) || stderr_file="/tmp/echo-event-err.$$"
	event=$(printf '%s' "$params" \
		| ONLOOKER_DIR="${ONLOOKER_DIR:-$HOME/.onlooker}" \
			ONLOOKER_PLUGIN_NAME="$_ECHO_PLUGIN_NAME" \
			node "$event_js" emit 2>"$stderr_file") || {
		printf 'echo_emit_event: schema validation failed for %s\n' "$event_type" >&2
		[[ -s "$stderr_file" ]] && cat "$stderr_file" >&2
		rm -f "$stderr_file"
		return 1
	}
	rm -f "$stderr_file"

	local log_path="${ONLOOKER_EVENTS_LOG:-${ONLOOKER_DIR:-$HOME/.onlooker}/logs/onlooker-events.jsonl}"
	mkdir -p "$(dirname "$log_path")" 2>/dev/null || return 1
	onlooker_append_line "$log_path" "$event"
}
