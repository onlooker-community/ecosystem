#!/usr/bin/env bash
# Warden UserPromptSubmit hook — the user's way to reopen a closed gate (ONL-328).
#
# `/warden clear` used to clear the gate through a Bash call, and while the
# gate is closed the PreToolUse hook denies every Bash call, so the clear that
# the block message tells you to run was blocked too. Letting that Bash call
# through would hand the gated model the key instead: the model makes the call
# whether the user asked or an injected instruction did, so the PreToolUse
# hook cannot tell the two apart. Measured 2026-12-06, a plugin command marked
# disable-model-invocation was still run by the model through the Skill tool,
# inline `!` execution included, so that is no way out either.
#
# UserPromptSubmit fires only for prompts the user sends. The same measurement
# showed a model invoking the skill through the Skill tool fires none. So the
# clear happens here, on the user's own prompt, before the model sees it.
#
# The match is the whole prompt, not a substring: a prompt that only mentions
# "/warden clear" reaches this hook too, and must not clear anything.
#
# Acts on, for this session only:
#   /warden clear | reopen | override | unblock   → clear the gate
#   /warden | /warden status                      → report the gate
# also spelled /warden:warden. Anything else, including a prompt that names a
# session id, passes through untouched for the skill to handle.
#
# Hook contract (Claude Code UserPromptSubmit protocol):
#   - Always exits 0. Never blocks the prompt.
#   - When it acts, writes hookSpecificOutput.additionalContext carrying
#     warden_cli's output, so the skill can report it without a tool call.
#   - Otherwise writes nothing to stdout.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "warden-prompt-submit"

# shellcheck source=../lib/warden-config.sh
source "${PLUGIN_ROOT}/scripts/lib/warden-config.sh"
# shellcheck source=../lib/warden-events.sh
source "${PLUGIN_ROOT}/scripts/lib/warden-events.sh"
# shellcheck source=../lib/warden-gate-state.sh
source "${PLUGIN_ROOT}/scripts/lib/warden-gate-state.sh"
# shellcheck source=../lib/warden-cli.sh
source "${PLUGIN_ROOT}/scripts/lib/warden-cli.sh"

# Prints the warden_cli action a prompt asks for, or returns 1 if the prompt is
# not exactly a warden command.
_warden_prompt_action() {
	local prompt="$1"
	# Trim surrounding whitespace; the inside must match exactly.
	prompt="${prompt#"${prompt%%[![:space:]]*}"}"
	prompt="${prompt%"${prompt##*[![:space:]]}"}"
	[[ "$prompt" =~ ^/warden(:warden)?([[:space:]]+([a-z]+))?$ ]] || return 1
	case "${BASH_REMATCH[3]}" in
		'' | status) printf 'status' ;;
		clear | reopen | override | unblock) printf 'clear' ;;
		*) return 1 ;;
	esac
}

INPUT=$(cat)
hook_health_context "$INPUT"
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // ""' 2>/dev/null) || SESSION_ID=""
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // ""' 2>/dev/null) || CWD=""
PROMPT=$(printf '%s' "$INPUT" | jq -r '.prompt // ""' 2>/dev/null) || PROMPT=""

export _HOOK_SESSION_ID="$SESSION_ID"

[[ -z "$SESSION_ID" ]] && hook_health_exit 0

ACTION=$(_warden_prompt_action "$PROMPT") || hook_health_exit 0

warden_config_load "$CWD"

# Pass this session's id explicitly. Left to resolve itself, warden_cli falls
# back to the only closed gate on the machine, which may be another session's.
RESULT=$(CLAUDE_SESSION_ID="$SESSION_ID" warden_cli "$ACTION" "$SESSION_ID" 2>&1)

CONTEXT=$(printf 'Warden ran `/warden %s` for this session when the user sent the prompt. Its output:\n\n%s' \
	"$ACTION" "$RESULT")

jq -n --arg ctx "$CONTEXT" \
	'{hookSpecificOutput:{hookEventName:"UserPromptSubmit", additionalContext:$ctx}}' 2>/dev/null || true

hook_health_exit 0
