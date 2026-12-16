#!/usr/bin/env bash
# Customs PreToolUse hook - the outbound secret gate for Bash and WebFetch, and
# the destructive-action gate for Bash.
#
# Two questions per call. Is a secret-shaped literal in this call headed to a
# host that is not where that kind of secret goes? Design and reasoning:
# docs/superpowers/specs/2026-10-25-customs-outbound-gate-design.md. And does a
# Bash call run an `rm -rf`, `git push --force` or `git reset --hard` that
# could lose work? docs/superpowers/specs/2026-12-15-customs-destructive-gate-design.md.
# When both ask, the call gets one decision: deny wins, and both reasons show.
#
# Hook contract (Claude Code PreToolUse protocol):
#   - Always exits 0.
#   - To ask or deny: write a hookSpecificOutput payload with
#     permissionDecision "ask" or "deny". Pinned by gate-block-contract.bats.
#   - To pass: write nothing. Customs never writes "allow", so it can add a
#     prompt to a call another gate allowed but can never loosen one.
#
# FAILS OPEN, the reverse of onlooker-secret-patterns.sh. That lib fails closed
# because a redactor that fails open writes the secret to disk. A gate on every
# Bash call that failed closed would turn a missing python3 into a session
# where no shell command runs, and the likely response is to disable customs
# entirely. Every failure emits customs.check.failed naming its stage, so a
# broken customs reads as failed on the Sessions page, never as quiet.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "customs-pre-tool-use"

# shellcheck source=../lib/customs-config.sh
source "${PLUGIN_ROOT}/scripts/lib/customs-config.sh"
# shellcheck source=../lib/customs-events.sh
source "${PLUGIN_ROOT}/scripts/lib/customs-events.sh"
# shellcheck source=../lib/customs-destination.sh
source "${PLUGIN_ROOT}/scripts/lib/customs-destination.sh"
# shellcheck source=../lib/customs-allowlist.sh
source "${PLUGIN_ROOT}/scripts/lib/customs-allowlist.sh"
# shellcheck source=../lib/onlooker-secret-patterns.sh
source "${PLUGIN_ROOT}/scripts/lib/onlooker-secret-patterns.sh"
# Tolerated absent, so a broken install fails open with stage "destructive"
# instead of taking the secret check down with it.
if [[ -f "${PLUGIN_ROOT}/scripts/lib/customs-destructive.sh" ]]; then
	# shellcheck source=../lib/customs-destructive.sh
	source "${PLUGIN_ROOT}/scripts/lib/customs-destructive.sh"
fi

TOOL_NAME=""
# The destructive gate's decision and prompt line, when it asked. Every exit
# below that would otherwise write nothing writes this instead.
DX_DECISION=""
DX_TEXT=""
CONFIG_LOADED=0

_customs_record_failure() {
	local stage="$1" payload=""
	if [[ "$TOOL_NAME" == "Bash" || "$TOOL_NAME" == "WebFetch" ]]; then
		payload=$(jq -cn --arg t "$TOOL_NAME" --arg s "$stage" '{tool: $t, stage: $s}' 2>/dev/null)
	else
		payload=$(jq -cn --arg s "$stage" '{stage: $s}' 2>/dev/null)
	fi
	[[ -n "$payload" ]] && { customs_emit_event "customs.check.failed" "$payload" || true; }
	return 0
}

# $1 is the decision, $2 the reason.
_customs_respond() {
	jq -cn --arg d "$1" --arg r "$2" \
		'{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: $d, permissionDecisionReason: $r}}'
}

# Every path on which the secret check passes ends here.
_customs_pass() {
	[[ -n "$DX_DECISION" ]] && _customs_respond "$DX_DECISION" "$DX_TEXT"
	hook_health_exit 0
}

_customs_fail_open() {
	_customs_record_failure "$1"
	_customs_pass
}

_customs_config_load() {
	((CONFIG_LOADED)) && return 0
	customs_config_load "$CWD"
	CONFIG_LOADED=1
}

INPUT=$(cat)
hook_health_context "$INPUT"

printf '%s' "$INPUT" | jq -e 'type == "object"' >/dev/null 2>&1 || _customs_fail_open "input"
TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // ""')
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // ""')
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // ""')
export _HOOK_SESSION_ID="$SESSION_ID"

case "$TOOL_NAME" in
	Bash)     TEXT=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // ""') ;;
	WebFetch) TEXT=$(printf '%s' "$INPUT" | jq -r '.tool_input.url // ""') ;;
	*)        hook_health_exit 0 ;;
esac
[[ -z "$TEXT" ]] && hook_health_exit 0

# The destructive gate. Most Bash calls mention neither rm nor git and leave
# at the prefilter, before config, jq or git. A missing library can't
# prefilter, so it goes on to record the failure.
if [[ "$TOOL_NAME" == "Bash" ]] &&
	{ ! declare -F customs_destructive_maybe >/dev/null || customs_destructive_maybe "$TEXT"; }; then
	_customs_config_load
	if [[ "$(customs_config_get '.customs.destructive.enabled')" != "false" ]]; then
		DX_MODE=$(customs_config_get '.customs.destructive.mode')
		if [[ "$DX_MODE" != "ask" && "$DX_MODE" != "deny" ]]; then
			_customs_record_failure "config"
			DX_MODE="ask"
		fi
		DX_STATUS=3
		if declare -F customs_destructive_check >/dev/null; then
			customs_destructive_check "$TEXT" "$CWD"
			DX_STATUS=$?
		fi
		case "$DX_STATUS" in
			0)
				customs_emit_event "customs.destructive.flagged" \
					"$(jq -cn --arg a "$CUSTOMS_DX_ACTION" --arg r "$CUSTOMS_DX_REASON" --arg d "$DX_MODE" \
						'{action: $a, reason: $r, decision: $d}')" || true
				DX_DECISION="$DX_MODE"
				DX_TEXT="$CUSTOMS_DX_TEXT"
				;;
			1)
				customs_emit_event "customs.destructive.passed" \
					"$(jq -cn --arg a "$CUSTOMS_DX_ACTION" '{action: $a}')" || true
				;;
			2) ;;
			*) _customs_record_failure "destructive" ;;
		esac
	fi
fi

# The common path. A Bash call that runs no network tool ends here, before
# python3 starts: customs guards egress, not storage.
if [[ "$TOOL_NAME" == "Bash" ]] && ! customs_has_network_tool "$TEXT"; then
	_customs_pass
fi

DETECTED=$(onlooker_detect_secrets "$(jq -cn --arg s "$TEXT" '[$s]')" 2>/dev/null)
KINDS=$(printf '%s' "$DETECTED" | jq -c '.[0].kinds | arrays' 2>/dev/null)
[[ -z "$KINDS" ]] && _customs_fail_open "detect"
[[ "$KINDS" == "[]" ]] && _customs_pass

HOST_LINES=$(customs_destination_hosts "$TOOL_NAME" "$TEXT")
HOST_STATUS=$?
HOSTS_ALL=$(printf '%s' "$HOST_LINES" | jq -R . | jq -sc 'map(select(length > 0))' 2>/dev/null)
[[ -z "$HOSTS_ALL" ]] && _customs_fail_open "destination"
# The cap bounds the event only, never the decision: a host past the 16th must
# still reach customs_decide.
HOSTS=$(printf '%s' "$HOSTS_ALL" | jq -c '.[:16]')
# Exit 2: a candidate customs could not read (or one shaped like a secret), a
# network command that named no readable host, or a WebFetch URL a URL parser
# would read differently. It is decided as if no host were readable, so an
# allowed host beside it cannot carry the call through. The event still lists
# the hosts that were read.
DECIDE_HOSTS="$HOSTS_ALL"
[[ "$HOST_STATUS" -eq 2 ]] && DECIDE_HOSTS='[]'

_customs_config_load
MODE=$(customs_config_get '.customs.mode')
if [[ "$MODE" != "ask" && "$MODE" != "deny" ]]; then
	# Spec, "Config": anything else asks, and says the config was wrong.
	_customs_record_failure "config"
	MODE="ask"
fi
USER_PAIRS=$(customs_config_get_json '.customs.pairs')
RECORD_ONLY=$(customs_config_get_json '.customs.record_only_kinds')

DECISION=$(customs_decide "$KINDS" "$DECIDE_HOSTS" "$USER_PAIRS" "$RECORD_ONLY" 2>/dev/null)

# $1 is the jq filter, $2 the decision (flagged only).
_customs_payload() {
	jq -cn --arg t "$TOOL_NAME" --argjson k "$KINDS" --argjson h "$HOSTS" \
		--arg d "${2:-}" "$1"
}

case "$DECISION" in
	allow)
		customs_emit_event "customs.egress.allowed" \
			"$(_customs_payload '{tool: $t, kinds: $k, hosts: $h}')" || true
		_customs_pass
		;;
	record)
		customs_emit_event "customs.egress.flagged" \
			"$(_customs_payload '{tool: $t, kinds: $k, hosts: $h, decision: $d}' none)" || true
		_customs_pass
		;;
	flag)
		customs_emit_event "customs.egress.flagged" \
			"$(_customs_payload '{tool: $t, kinds: $k, hosts: $h, decision: $d}' "$MODE")" || true
		REASON=$(customs_reason "$KINDS" "$DECIDE_HOSTS")
		# One decision for both checks. The egress event above keeps the
		# secret check's own mode.
		FINAL="$MODE"
		if [[ -n "$DX_DECISION" ]]; then
			[[ "$DX_DECISION" == "deny" ]] && FINAL="deny"
			REASON="${DX_TEXT}"$'\n'"${REASON}"
		fi
		_customs_respond "$FINAL" "$REASON"
		hook_health_exit 0
		;;
	*)
		_customs_fail_open "config"
		;;
esac
