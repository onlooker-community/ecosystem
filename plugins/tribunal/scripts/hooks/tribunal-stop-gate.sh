#!/usr/bin/env bash
# Tribunal Stop-gate hook.
#
# Triggered by Stop. 
# runs a single-judge advisory pass on the just-finished session's last turn and writes a verdict for review on the next session.
#
# Hook contract:
#   - Always exits 0. Never blocks Stop.
#   - Skips silently if disabled, no git context, no transcript, or skip_if_no_file_changes
#     is true and this session left no changed files in the worktree.
#   - Judges only this session's files, taken from its transcript, never the
#     whole worktree's diff (ecosystem-449.42).
#   - Errors from `claude -p` are swallowed; worst case is "no verdict for this stop".
#   - Recursion guard: exits immediately if TRIBUNAL_NESTED=1. This hook runs
#     `claude` below, and that nested session's own Stop re-enters this hook —
#     which is how tribunal ended up judging its own judge (ecosystem-449.22).
#     echo and assayer carry the same guard for the same reason.

set -uo pipefail

# Recursion guard — must be first, above hook_health_register, so a nested
# invocation is not measured as a real Stop-cadence hook run.
[[ "${TRIBUNAL_NESTED:-}" == "1" ]] && exit 0
export TRIBUNAL_NESTED=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
# PROMPT_FILE is declared here (empty) and its cleanup trap installed before
# hook_health_register so the health EXIT trap is the one already in place
# when PROMPT_FILE gets its real mktemp path below — trap installs replace,
# they don't chain, and hook_health_register's own chaining only protects a
# trap that predates it. `rm -f ""` is a harmless no-op if we never reach the
# mktemp line.
PROMPT_FILE=""
trap 'rm -f "$PROMPT_FILE"' EXIT
hook_health_register "tribunal-stop-gate"

# Ecosystem substrate (validate-path.sh) lives in the sibling ecosystem plugin.
# Resolution is shared rather than repeated: fourteen hooks each carried a
# byte-identical copy of this lookup, and it was wrong the same two ways in all
# fourteen (ecosystem-449.36, ecosystem-449.35). Fixing it fourteen times is how
# it stayed broken. See scripts/lib/substrate-resolve.sh.
# shellcheck source=../lib/substrate-resolve.sh
source "${PLUGIN_ROOT}/scripts/lib/substrate-resolve.sh"
_ECOSYSTEM_ROOT=$(onlooker_resolve_substrate "$PLUGIN_ROOT")

if [[ -n "$_ECOSYSTEM_ROOT" && -f "${_ECOSYSTEM_ROOT}/scripts/lib/validate-path.sh" ]]; then
	# shellcheck disable=SC1091
	CLAUDE_PLUGIN_ROOT="$_ECOSYSTEM_ROOT" source "${_ECOSYSTEM_ROOT}/scripts/lib/validate-path.sh"
	# shellcheck disable=SC1091
	CLAUDE_PLUGIN_ROOT="$_ECOSYSTEM_ROOT" source "${_ECOSYSTEM_ROOT}/scripts/lib/onlooker-schema.sh"
fi

# shellcheck source=../lib/tribunal-config.sh
source "${PLUGIN_ROOT}/scripts/lib/tribunal-config.sh"
# shellcheck source=../lib/onlooker-project-key.sh
source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
# shellcheck source=../lib/tribunal-ulid.sh
source "${PLUGIN_ROOT}/scripts/lib/tribunal-ulid.sh"
# shellcheck source=../lib/tribunal-events.sh
source "${PLUGIN_ROOT}/scripts/lib/tribunal-events.sh"
# shellcheck source=../lib/tribunal-verdict.sh
source "${PLUGIN_ROOT}/scripts/lib/tribunal-verdict.sh"
# shellcheck source=../lib/tribunal-session-files.sh
source "${PLUGIN_ROOT}/scripts/lib/tribunal-session-files.sh"

INPUT=$(cat)
hook_health_context "$INPUT"

CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // ""' 2>/dev/null) || CWD=""
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // ""' 2>/dev/null) || SESSION_ID=""
TRANSCRIPT_PATH=$(printf '%s' "$INPUT" | jq -r '.transcript_path // ""' 2>/dev/null) || TRANSCRIPT_PATH=""

# Stop hook MUST NOT emit any stdout besides the optional `{continue: ...}`
# acknowledgement. Exiting 0 with no output is the safe path.
#
# Takes the reason this gate judged nothing, and reports it (ONL-172). Without
# it the only signal is the ABSENCE of tribunal.gate.passed/blocked, which
# cannot tell "the gate is switched off" from "the emitter is broken" --
# check-plugin-liveness called tribunal a broken emitter over 3398 hook runs
# while stop_hook.enabled was false, and its own advice to widen the window
# then called the plugin healthy on 1076 events that all predated the
# off-switch. No window read it correctly.
#
# The reason is optional on purpose: the last caller, after the full event
# chain has been emitted, is the SUCCESS path and must not claim a skip.
#
# On the spend this adds to a disabled gate. The off-switch above is documented
# as "consulted before anything else this hook could spend" (ecosystem-449.32),
# and tribunal_emit_event does exec node. But what 449.32 was protecting against
# is a `claude -p` costing seconds and money on every dirty-tree Stop; this is
# one ~100ms exec, measured at 3398 Stops in 30 days -- about 11 seconds of CPU
# per day for the whole fleet. A gate that cannot be distinguished from a broken
# one costs more than that.
#
# No project resolve is needed first, even though the `disabled` caller runs
# before onlooker_project_resolve. check-plugin-liveness counts an event with no
# project_key as local by its own documented rule ("attributing them to some
# other repo would be a guess, and over-counting here is the safer error"), and
# no tribunal event has ever carried one.
#
# A reason that means the gate could not reach a verdict -- no claude to call,
# or a judge that was dispatched and gave nothing usable -- is reported as
# tribunal.gate.errored rather than .skipped (ONL-192). A consumer that keeps
# only event types counts a skip as the gate choosing to do nothing, which is
# not what happened.
_done() {
	local reason="${1:-}"
	if [[ -n "$reason" ]]; then
		local event_type="tribunal.gate.skipped"
		case "$reason" in
			claude_unavailable | judge_*) event_type="tribunal.gate.errored" ;;
		esac
		tribunal_emit_event "$event_type" \
			"$(jq -cn --arg r "$reason" '{reason: $r}')" >/dev/null 2>&1 || true
	fi
	hook_health_exit 0
}

REPO_ROOT=$(onlooker_project_repo_root "$CWD")
tribunal_config_load "$CWD"

# The tree this session is in, which for a worktree is not REPO_ROOT
# (ecosystem-449.37). Every git read below uses it; REPO_ROOT stays identity.
# Config still loads from REPO_ROOT above — that is the parent's config, and
# whether it should be is the same question for every plugin, tracked on 449.37
# rather than decided here.
WORKTREE_ROOT=$(onlooker_worktree_root "$CWD")
[[ -z "$WORKTREE_ROOT" ]] && WORKTREE_ROOT="$REPO_ROOT"

# The off switch, consulted before anything else this hook could spend
# (ecosystem-449.32). tribunal_config_stop_hook_enabled has existed in
# tribunal-config.sh the whole time; this hook simply never called it, so
# `stop_hook.enabled: false` was documented, tested, and inert — the gate ran a
# `claude -p` on every dirty-tree Stop regardless. The only way to stop it was
# to disable the plugin outright.
#
# Default is off: the accessor requires a literal true, so absent config keeps
# the gate silent rather than opting a repo in by omission.
tribunal_config_stop_hook_enabled || _done "disabled"

onlooker_project_resolve "$CWD"
PROJECT_KEY="$ONLOOKER_PROJECT_KEY"
if [[ -z "$PROJECT_KEY" || -z "$REPO_ROOT" ]]; then
	_done "no_project_context"
fi

if [[ -z "$TRANSCRIPT_PATH" || ! -f "$TRANSCRIPT_PATH" ]]; then
	_done "no_transcript"
fi

# This session's changes: the files its transcript shows it editing that are
# still dirty in this worktree. The worktree can also hold another session's
# work, and the whole-tree diff used to decide both whether the gate ran and
# what the judge saw, so a session could be judged on its neighbor's code and an
# idle one paid for a judge on every Stop (ecosystem-449.42).
SESSION_FILES=()
_EDITED_FILES=()
while IFS= read -r _f; do
	[[ -n "$_f" ]] && _EDITED_FILES+=("$_f")
done < <(tribunal_session_edited_files "$TRANSCRIPT_PATH" "$WORKTREE_ROOT")
if [[ ${#_EDITED_FILES[@]} -gt 0 ]]; then
	while IFS= read -r _f; do
		[[ -n "$_f" ]] && SESSION_FILES+=("$_f")
	done < <(tribunal_dirty_files "$WORKTREE_ROOT" "${_EDITED_FILES[@]}")
fi
_ALL_DIRTY=$(tribunal_dirty_files "$WORKTREE_ROOT" | grep -c .) || _ALL_DIRTY=0
FOREIGN_DIRTY=$((_ALL_DIRTY - ${#SESSION_FILES[@]}))
[[ "$FOREIGN_DIRTY" -lt 0 ]] && FOREIGN_DIRTY=0

SKIP_IF_CLEAN=$(tribunal_config_get '.tribunal.stop_hook.skip_if_no_file_changes')
if [[ "$SKIP_IF_CLEAN" == "true" && ${#SESSION_FILES[@]} -eq 0 ]]; then
	_done "no_file_changes"
fi

# The claude running this session, not whatever PATH finds (ONL-330).
CLAUDE_BIN="claude"
[[ -n "${CLAUDE_CODE_EXECPATH:-}" && -x "$CLAUDE_CODE_EXECPATH" ]] && CLAUDE_BIN="$CLAUDE_CODE_EXECPATH"

if ! command -v "$CLAUDE_BIN" >/dev/null 2>&1; then
	_done "claude_unavailable"
fi

# ----------------------------------------------------------------------------
# Build the advisory-judge prompt.
# ----------------------------------------------------------------------------

JUDGE_MODEL=$(tribunal_config_judge_model "standard")
[[ -z "$JUDGE_MODEL" || "$JUDGE_MODEL" == "null" ]] && JUDGE_MODEL=""

SCORE_THRESHOLD=$(tribunal_config_get '.tribunal.session.score_threshold')
[[ -z "$SCORE_THRESHOLD" ]] && SCORE_THRESHOLD="0.75"

TRANSCRIPT_TAIL=$(tail -c 30000 "$TRANSCRIPT_PATH" 2>/dev/null) || TRANSCRIPT_TAIL=""
[[ -z "$TRANSCRIPT_TAIL" ]] && _done "empty_transcript"

DIFF_SUMMARY=""
if [[ ${#SESSION_FILES[@]} -gt 0 ]]; then
	DIFF_SUMMARY=$(tribunal_diff_summary "$WORKTREE_ROOT" "${SESSION_FILES[@]}" | tail -c 4000) || DIFF_SUMMARY=""
fi

PROMPT_FILE=$(mktemp -t tribunal-stop-prompt.XXXXXX 2>/dev/null) || PROMPT_FILE="/tmp/tribunal-stop-prompt.$$"

{
	printf '%s\n' 'You are a Tribunal Standard Judge performing an advisory pass on a just-finished Claude Code turn. Return JSON only — no prose, no markdown fences.'
	printf '\n'
	printf '%s\n' 'Output schema (TribunalVerdictPayload, exactly these keys):'
	printf '%s\n' '{'
	printf '%s\n' '  "score": 0.0..1.0,'
	printf '%s\n' '  "passed": true|false,'
	printf '%s\n' '  "judge_type": "standard",'
	printf '%s\n' '  "feedback_summary": "1-3 sentences naming the highest-leverage concern, if any.",'
	printf '%s\n' '  "confidence": 0.0..1.0'
	printf '%s\n' '}'
	printf '\n'
	printf '%s\n' "Score the work the assistant performed in this turn against general correctness, completeness, and clarity. A score >= ${SCORE_THRESHOLD} is \"passed\"."
	printf '%s\n' 'This is advisory — the main session has already ended, no retry will happen. Be concise.'
	printf '\n'
	if [[ -n "$DIFF_SUMMARY" ]]; then
		printf '%s\n' '---THIS SESSION DIFF STAT---'
		printf '%s\n' "$DIFF_SUMMARY"
		printf '%s\n' '---END DIFF STAT---'
		printf '\n'
	fi
	printf '%s\n' '---TRANSCRIPT TAIL---'
	printf '%s\n' "$TRANSCRIPT_TAIL"
	printf '%s\n' '---END TRANSCRIPT TAIL---'
} > "$PROMPT_FILE"

# The prompt has to be the judge's whole input (ONL-255): no CLAUDE.md,
# MEMORY.md, MCP servers or inherited thinking budget, so a verdict doesn't
# depend on whose machine ran it. A user's MAX_THINKING_TOKENS=128000 also
# puts a single-turn JSON verdict at risk of the 60s limit.
CLAUDE_ARGS=(-p --max-turns 1 --settings '{"disableAllHooks":true,"autoMemoryEnabled":false}'
	--setting-sources '' --strict-mcp-config --mcp-config '{"mcpServers":{}}')
[[ -n "$JUDGE_MODEL" ]] && CLAUDE_ARGS+=(--model "$JUDGE_MODEL")

RESPONSE=""
_JUDGE_RC=0
if command -v timeout >/dev/null 2>&1; then
	RESPONSE=$(MAX_THINKING_TOKENS=0 timeout 60 "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" < "$PROMPT_FILE" 2>/dev/null) || _JUDGE_RC=$?
elif command -v gtimeout >/dev/null 2>&1; then
	RESPONSE=$(MAX_THINKING_TOKENS=0 gtimeout 60 "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" < "$PROMPT_FILE" 2>/dev/null) || _JUDGE_RC=$?
else
	RESPONSE=$(MAX_THINKING_TOKENS=0 "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" < "$PROMPT_FILE" 2>/dev/null) || _JUDGE_RC=$?
fi

# Report a judge that never answered instead of swallowing it (ecosystem-449.32).
# `|| RESPONSE=""` collapsed three outcomes into one: a judge that answered with
# nothing, one that errored, and one that burned the full 60s and was killed.
# All three then took the same silent _done, so hook-health recorded success and
# the spend was invisible — which is how a gate nobody could turn off also
# looked free. 124 is the timeout(1) convention for "killed at the deadline";
# gtimeout matches it.
if [[ "$_JUDGE_RC" -eq 124 ]]; then
	hook_health_failure "judge_timeout"
	_done "judge_timeout"
elif [[ "$_JUDGE_RC" -ne 0 ]]; then
	hook_health_failure "judge_error_rc_${_JUDGE_RC}"
	_done "judge_error"
fi

[[ -z "$RESPONSE" ]] && _done "judge_no_response"

CLEAN_RESPONSE=$(printf '%s' "$RESPONSE" | sed -e 's/^```json//' -e 's/^```//' -e 's/```$//')
if ! printf '%s' "$CLEAN_RESPONSE" | jq -e '.score and (.passed // false | type == "boolean") and .judge_type' >/dev/null 2>&1; then
	_done "judge_unparseable"
fi

# ----------------------------------------------------------------------------
# Emit the canonical event chain + persist the advisory verdict.
# ----------------------------------------------------------------------------

TASK_ID=$(tribunal_ulid)
ITERATION_ID=$(tribunal_ulid)
JUDGE_ID=$(tribunal_ulid)

START_PAYLOAD=$(jq -n \
	--arg task_id "$TASK_ID" \
	--arg model "$JUDGE_MODEL" \
	--argjson thr "$SCORE_THRESHOLD" \
	'{
		task_id: $task_id,
		judge_types: ["standard"],
		gate_policy: "strict",
		score_threshold: $thr,
		max_iterations: 1
	} + (if $model != "" then {judge_model_ids: [$model]} else {} end)')

ITER_PAYLOAD=$(jq -n \
	--arg task_id "$TASK_ID" \
	--arg iter_id "$ITERATION_ID" \
	'{task_id: $task_id, iteration_id: $iter_id, iteration_number: 0, trigger: "initial"}')

JUDGE_START_PAYLOAD=$(jq -n \
	--arg task_id "$TASK_ID" \
	--arg iter_id "$ITERATION_ID" \
	--arg judge_id "$JUDGE_ID" \
	--arg model "$JUDGE_MODEL" \
	'{
		task_id: $task_id,
		iteration_id: $iter_id,
		judge_id: $judge_id,
		judge_type: "standard",
		judge_model_id: (if $model == "" then null else $model end)
	} | with_entries(select(.value != null))')

VERDICT_PAYLOAD=$(printf '%s' "$CLEAN_RESPONSE" | jq -c \
	--arg task_id "$TASK_ID" \
	--arg iter_id "$ITERATION_ID" \
	--arg judge_id "$JUDGE_ID" \
	--arg model "$JUDGE_MODEL" \
	--argjson thr "$SCORE_THRESHOLD" \
	'{
		task_id: $task_id,
		score: .score,
		passed: (.passed // (.score >= $thr)),
		judge_type: "standard",
		iteration_id: $iter_id,
		judge_id: $judge_id,
		feedback_summary: (.feedback_summary // ""),
		confidence: (.confidence // 0.6),
		judge_model_id: (if $model == "" then null else $model end)
	} | with_entries(select(.value != null and .value != ""))')

SCORE=$(printf '%s' "$VERDICT_PAYLOAD" | jq -r '.score')
PASSED=$(printf '%s' "$VERDICT_PAYLOAD" | jq -r '.passed')

if [[ "$PASSED" == "true" ]]; then
	GATE_PAYLOAD=$(jq -n \
		--arg task_id "$TASK_ID" \
		--arg iter_id "$ITERATION_ID" \
		--argjson score "$SCORE" \
		'{task_id: $task_id, iteration_id: $iter_id, final_score: $score, iteration_number: 0, judges_consulted: 1}')
	GATE_EVENT="tribunal.gate.passed"
	OUTCOME="accepted"
else
	GATE_PAYLOAD=$(jq -n \
		--arg task_id "$TASK_ID" \
		--arg iter_id "$ITERATION_ID" \
		--argjson score "$SCORE" \
		'{task_id: $task_id, iteration_id: $iter_id, reason: "low_score", final_score: $score, iteration_number: 0, will_retry: false}')
	GATE_EVENT="tribunal.gate.blocked"
	OUTCOME="rejected"
fi

COMPLETE_PAYLOAD=$(jq -n \
	--arg task_id "$TASK_ID" \
	--arg outcome "$OUTCOME" \
	--argjson score "$SCORE" \
	'{task_id: $task_id, outcome: $outcome, final_score: $score, iterations_used: 1}')

# Emit in canonical order. Each call is best-effort — a single schema failure
# should not break the user's Stop.
tribunal_emit_event "tribunal.session.start"     "$START_PAYLOAD"        || true
tribunal_emit_event "tribunal.iteration.start"   "$ITER_PAYLOAD"         || true
tribunal_emit_event "tribunal.judge.start"       "$JUDGE_START_PAYLOAD"  || true
tribunal_emit_event "tribunal.verdict"           "$VERDICT_PAYLOAD"      || true
tribunal_emit_event "$GATE_EVENT"                "$GATE_PAYLOAD"         || true
tribunal_emit_event "tribunal.session.complete"  "$COMPLETE_PAYLOAD"     || true

# Persist a single advisory file for the next session to surface.
STOP_DIR="$(tribunal_project_dir "$PROJECT_KEY")"
mkdir -p "$STOP_DIR" 2>/dev/null || _done
SAFE_SESSION_ID=$(printf '%s' "$SESSION_ID" | tr -c 'a-zA-Z0-9-' '_')
[[ -z "$SAFE_SESSION_ID" ]] && SAFE_SESSION_ID="unknown"

jq -n \
	--arg task_id "$TASK_ID" \
	--arg session_id "$SESSION_ID" \
	--arg outcome "$OUTCOME" \
	--argjson verdict "$VERDICT_PAYLOAD" \
	--argjson session_files "${#SESSION_FILES[@]}" \
	--argjson foreign_dirty "$FOREIGN_DIRTY" \
	'{
		task_id: $task_id,
		session_id: $session_id,
		outcome: $outcome,
		verdict: $verdict,
		mode: "stop-advisory",
		session_files: $session_files,
		foreign_dirty_files: $foreign_dirty
	}' > "${STOP_DIR}/stop-${SAFE_SESSION_ID}.json" 2>/dev/null || true

_done
