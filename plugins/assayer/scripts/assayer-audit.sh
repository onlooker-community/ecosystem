#!/usr/bin/env bash
# Detached claim audit.
#
# assayer-stop.sh used to run `timeout 60 claude -p` inline on every Stop. On
# the bus over 09-03..09-04 that measured p50 10562ms / p95 53328ms / max
# 62766ms — 58% of all hook time across every plugin (ecosystem-449.24).
#
# Nothing consumes the result inline. The audit JSON has no reader at all, and
# the assayer.* events are read by counsel's weekly synthesis, which does not
# care which turn they land on. So the extraction runs here instead, detached,
# and the Stop hook returns as soon as it has snapshotted its inputs.
#
# Why a snapshot rather than transcript_path: counsel could hand its child a
# path because the event log is append-only. A transcript is not — it keeps
# growing after Stop returns. A child that re-read it would extract a LATER
# turn's final message and file those claims against this turn. The parent
# freezes final_message and commands (measured 135ms on a 3.3MB transcript)
# and this script never touches the transcript.
#
# Usage: assayer-audit.sh <snapshot.json>
#
# Contract:
#   - Always exits 0. Nothing waits on it.
#   - Consumes and deletes its snapshot.
#   - Output is events + the advisory audit file; stdout is never a hook channel.

set -uo pipefail

SNAPSHOT="${1:-}"
[[ -z "$SNAPSHOT" || ! -f "$SNAPSHOT" ]] && exit 0

PROMPT_FILE=""
trap 'rm -f "$SNAPSHOT" "$PROMPT_FILE"' EXIT

# Inherited from the hook, but set explicitly: this process outlives its parent
# and its claude call must not re-enter assayer's own Stop hook (ecosystem-449.23).
export ASSAYER_NESTED=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Same ecosystem-root resolution as the hook, and now through the same shared
# lib. The inline copy this replaces re-derived the root with two dirnames where
# three are needed, so the guard below tested <v>/scripts/scripts/lib and never
# passed; it also took the first lexical glob match, which is not the newest
# version (ecosystem-449.35, ecosystem-449.36). The fourteen-hook sweep that
# corrected the rest did not reach here, because this is a command script rather
# than a hook. See scripts/lib/substrate-resolve.sh.
# shellcheck source=lib/substrate-resolve.sh
source "${PLUGIN_ROOT}/scripts/lib/substrate-resolve.sh"
_ECOSYSTEM_ROOT=$(onlooker_resolve_substrate "$PLUGIN_ROOT")

if [[ -n "$_ECOSYSTEM_ROOT" && -f "${_ECOSYSTEM_ROOT}/scripts/lib/validate-path.sh" ]]; then
	# shellcheck disable=SC1091
	CLAUDE_PLUGIN_ROOT="$_ECOSYSTEM_ROOT" source "${_ECOSYSTEM_ROOT}/scripts/lib/validate-path.sh"
	# shellcheck disable=SC1091
	CLAUDE_PLUGIN_ROOT="$_ECOSYSTEM_ROOT" source "${_ECOSYSTEM_ROOT}/scripts/lib/onlooker-schema.sh"
fi

# shellcheck source=lib/assayer-config.sh
source "${PLUGIN_ROOT}/scripts/lib/assayer-config.sh"
# shellcheck source=lib/assayer-ulid.sh
source "${PLUGIN_ROOT}/scripts/lib/assayer-ulid.sh"
# shellcheck source=lib/assayer-extract.sh
source "${PLUGIN_ROOT}/scripts/lib/assayer-extract.sh"
# shellcheck source=lib/assayer-verify.sh
source "${PLUGIN_ROOT}/scripts/lib/assayer-verify.sh"
# shellcheck source=lib/assayer-events.sh
CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" source "${PLUGIN_ROOT}/scripts/lib/assayer-events.sh"

# The claude running this session, not whatever PATH finds (ONL-330).
CLAUDE_BIN="claude"
[[ -n "${CLAUDE_CODE_EXECPATH:-}" && -x "$CLAUDE_CODE_EXECPATH" ]] && CLAUDE_BIN="$CLAUDE_CODE_EXECPATH"

command -v "$CLAUDE_BIN" >/dev/null 2>&1 || exit 0
command -v jq >/dev/null 2>&1 || exit 0

_snap() { jq -r "$1 // \"\"" "$SNAPSHOT" 2>/dev/null; }

FINAL_MESSAGE=$(_snap '.final_message')
COMMANDS=$(jq -c '.commands // []' "$SNAPSHOT" 2>/dev/null) || COMMANDS="[]"
PROJECT_KEY=$(_snap '.project_key')
SESSION_ID=$(_snap '.session_id')
REPO_ROOT=$(_snap '.repo_root')

[[ -z "$FINAL_MESSAGE" || -z "$PROJECT_KEY" ]] && exit 0

export _HOOK_SESSION_ID="${SESSION_ID:-unknown}"

CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" assayer_config_load "$REPO_ROOT"

COMMAND_COUNT=$(printf '%s' "$COMMANDS" | jq 'length' 2>/dev/null) || COMMAND_COUNT=0

# ---------------------------------------------------------------------------
# Extract claims via claude -p
# ---------------------------------------------------------------------------

MAX_CLAIMS=$(CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" assayer_config_max_claims)
MIN_CONFIDENCE=$(CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" assayer_config_min_confidence)
EVAL_MODEL=$(CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" assayer_config_model)
TIMEOUT_SECS=$(CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" assayer_config_timeout)

PROMPT_FILE=$(mktemp -t assayer-prompt.XXXXXX 2>/dev/null) || PROMPT_FILE="/tmp/assayer-prompt.$$"
assayer_build_extraction_prompt "$FINAL_MESSAGE" "$MAX_CLAIMS" >"$PROMPT_FILE"

# The prompt has to be the whole input (ONL-255): no CLAUDE.md, MEMORY.md, MCP
# servers or inherited thinking budget. See archivist-extract.sh.
CLAUDE_ARGS=(-p --max-turns 1 --settings '{"disableAllHooks":true,"autoMemoryEnabled":false}'
	--setting-sources '' --strict-mcp-config --mcp-config '{"mcpServers":{}}')
[[ -n "$EVAL_MODEL" ]] && CLAUDE_ARGS+=(--model "$EVAL_MODEL")

RESPONSE=""
if command -v timeout >/dev/null 2>&1; then
	RESPONSE=$(MAX_THINKING_TOKENS=0 timeout "$TIMEOUT_SECS" "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" <"$PROMPT_FILE" 2>/dev/null) || RESPONSE=""
elif command -v gtimeout >/dev/null 2>&1; then
	RESPONSE=$(MAX_THINKING_TOKENS=0 gtimeout "$TIMEOUT_SECS" "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" <"$PROMPT_FILE" 2>/dev/null) || RESPONSE=""
else
	RESPONSE=$(MAX_THINKING_TOKENS=0 "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" <"$PROMPT_FILE" 2>/dev/null) || RESPONSE=""
fi
[[ -z "$RESPONSE" ]] && exit 0

CLAIMS=$(assayer_parse_claims "$RESPONSE")
CLAIM_COUNT=$(printf '%s' "$CLAIMS" | jq 'length' 2>/dev/null) || CLAIM_COUNT=0

# ---------------------------------------------------------------------------
# Audit
# ---------------------------------------------------------------------------

AUDIT_ID=$(assayer_ulid)
AUDIT_START=$(python3 -c 'import time; print(int(time.time()*1000))' 2>/dev/null || echo 0)

started_payload=$(jq -n \
	--arg audit_id "$AUDIT_ID" \
	--argjson claim_count "$CLAIM_COUNT" \
	--arg trigger "stop" \
	--argjson command_count "${COMMAND_COUNT:-0}" \
	'{audit_id: $audit_id, claim_count: $claim_count, trigger: $trigger, command_count: $command_count}')
assayer_emit_event "assayer.audit.started" "$started_payload" || true

ONLOOKER_BASE="${ONLOOKER_DIR:-$HOME/.onlooker}"
ASSAYER_DIR="${ONLOOKER_BASE}/assayer/${PROJECT_KEY}"
mkdir -p "$ASSAYER_DIR" 2>/dev/null || true

count_corroborated=0
count_contradicted=0
count_unverified=0
checked_claims="[]"

while IFS= read -r claim; do
	[[ -z "$claim" ]] && continue

	# Confidence floor — skip low-confidence extractions. Compare with awk via
	# -v bindings (not string-interpolated into code), so an LLM- or
	# config-supplied value is treated as a number and a non-numeric value
	# degrades to 0 instead of executing as code.
	conf=$(printf '%s' "$claim" | jq -r '.confidence // 0.6' 2>/dev/null) || conf="0.6"
	if awk -v a="$conf" -v b="$MIN_CONFIDENCE" 'BEGIN { exit !(a >= b) }' 2>/dev/null; then
		keep=1
	else
		keep=0
	fi
	[[ "$keep" != "1" ]] && continue

	claim_text=$(printf '%s' "$claim" | jq -r '.text // ""' 2>/dev/null) || claim_text=""
	claim_type=$(printf '%s' "$claim" | jq -r '.type // "generic"' 2>/dev/null) || claim_type="generic"
	[[ -z "$claim_text" ]] && continue

	verdict_obj=$(assayer_classify_claim "$claim" "$COMMANDS")
	verdict=$(printf '%s' "$verdict_obj" | jq -r '.verdict // "unverified"' 2>/dev/null) || verdict="unverified"

	case "$verdict" in
	contradicted)
		count_contradicted=$((count_contradicted + 1))
		evidence_command=$(printf '%s' "$verdict_obj" | jq -r '.evidence_command // ""' 2>/dev/null) || evidence_command=""
		excerpt=$(printf '%s' "$verdict_obj" | jq -r '.excerpt // ""' 2>/dev/null) || excerpt=""
		contradicted_payload=$(jq -n \
			--arg audit_id "$AUDIT_ID" \
			--arg claim "$claim_text" \
			--arg claim_type "$claim_type" \
			--arg evidence_command "$evidence_command" \
			--arg result_excerpt "$excerpt" \
			--argjson confidence "$conf" \
			'{audit_id: $audit_id, claim: $claim, claim_type: $claim_type,
			  evidence_command: $evidence_command, result_excerpt: $result_excerpt,
			  confidence: $confidence}')
		assayer_emit_event "assayer.claim.contradicted" "$contradicted_payload" || true
		;;
	corroborated)
		count_corroborated=$((count_corroborated + 1))
		;;
	*)
		count_unverified=$((count_unverified + 1))
		reason=$(printf '%s' "$verdict_obj" | jq -r '.reason // "no_evidence"' 2>/dev/null) || reason="no_evidence"
		unverified_payload=$(jq -n \
			--arg audit_id "$AUDIT_ID" \
			--arg claim "$claim_text" \
			--arg claim_type "$claim_type" \
			--arg reason "$reason" \
			'{audit_id: $audit_id, claim: $claim, claim_type: $claim_type, reason: $reason}')
		assayer_emit_event "assayer.claim.unverified" "$unverified_payload" || true
		;;
	esac

	checked_claims=$(printf '%s' "$checked_claims" | jq -c \
		--arg text "$claim_text" \
		--arg verdict "$verdict" \
		'. + [{text: $text, verdict: $verdict}]' 2>/dev/null) || true
done < <(printf '%s' "$CLAIMS" | jq -c '.[]' 2>/dev/null)

# ---------------------------------------------------------------------------
# Audit summary
# ---------------------------------------------------------------------------

AUDIT_END=$(python3 -c 'import time; print(int(time.time()*1000))' 2>/dev/null || echo 0)
DURATION_MS=$((AUDIT_END - AUDIT_START))
[[ "$DURATION_MS" -lt 0 ]] && DURATION_MS=0

VERDICT=$(assayer_audit_verdict "$count_contradicted" "$count_corroborated" "$count_unverified")

complete_payload=$(jq -n \
	--arg audit_id "$AUDIT_ID" \
	--argjson claim_count "$CLAIM_COUNT" \
	--argjson corroborated "$count_corroborated" \
	--argjson contradicted "$count_contradicted" \
	--argjson unverified "$count_unverified" \
	--arg verdict "$VERDICT" \
	--argjson duration_ms "$DURATION_MS" \
	'{audit_id: $audit_id, claim_count: $claim_count,
	  corroborated: $corroborated, contradicted: $contradicted,
	  unverified: $unverified, verdict: $verdict, duration_ms: $duration_ms}')
assayer_emit_event "assayer.audit.complete" "$complete_payload" || true

# Advisory file for review in the next session.
#
# Named for the audit, not just the session. Stop fires once per TURN, so a
# session-keyed name meant each turn overwrote the previous turn's audit —
# session 8d59b376 ran 77 and kept 1 (ecosystem-449.25). The session id stays
# in front so a session's audits still glob together.
SAFE_SESSION_ID=$(printf '%s' "${SESSION_ID:-unknown}" | tr -c 'a-zA-Z0-9-' '_')
jq -n \
	--arg audit_id "$AUDIT_ID" \
	--arg session_id "${SESSION_ID:-unknown}" \
	--argjson claim_count "$CLAIM_COUNT" \
	--argjson corroborated "$count_corroborated" \
	--argjson contradicted "$count_contradicted" \
	--argjson unverified "$count_unverified" \
	--arg verdict "$VERDICT" \
	--argjson claims "$checked_claims" \
	'{audit_id: $audit_id, session_id: $session_id, claim_count: $claim_count,
	  corroborated: $corroborated, contradicted: $contradicted,
	  unverified: $unverified, verdict: $verdict, claims: $claims}' \
	>"${ASSAYER_DIR}/audit-${SAFE_SESSION_ID}-${AUDIT_ID}.json" 2>/dev/null || true

exit 0
