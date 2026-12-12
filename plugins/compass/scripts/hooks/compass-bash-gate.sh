#!/usr/bin/env bash
# Compass PreToolUse hook — Bash write-pattern filter.
#
# Fires before every Bash tool call. Exits 0 immediately if the command
# doesn't match a write pattern. When a write pattern is detected,
# delegates to the shared compass-gate.sh pipeline.
#
# Hook contract (Claude Code PreToolUse protocol):
#   - Always exits 0.
#   - To block: compass_run_gate writes the documented hookSpecificOutput
#     deny payload to stdout (see compass-gate.sh for the contract).
#   - To allow: nothing written to stdout.
#   - Errors are written to stderr only.

set -uo pipefail

# Recursion guard — must be first.
# When the evaluator shells out to `claude -p`, that subprocess can
# trigger its own Bash hooks, which would re-enter Compass.
[[ "${COMPASS_NESTED:-}" == "1" ]] && exit 0
export COMPASS_NESTED=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
# shellcheck source=../lib/hook-health.sh
source "${PLUGIN_ROOT}/scripts/lib/hook-health.sh"
hook_health_register "compass-bash-gate"

# shellcheck source=../lib/compass-config.sh
source "${PLUGIN_ROOT}/scripts/lib/compass-config.sh"
# shellcheck source=../lib/compass-events.sh
source "${PLUGIN_ROOT}/scripts/lib/compass-events.sh"
# shellcheck source=../lib/compass-sanitizer.sh
source "${PLUGIN_ROOT}/scripts/lib/compass-sanitizer.sh"
# shellcheck source=../lib/compass-transcript.sh
source "${PLUGIN_ROOT}/scripts/lib/compass-transcript.sh"
# shellcheck source=../lib/compass-evaluator.sh
source "${PLUGIN_ROOT}/scripts/lib/compass-evaluator.sh"
# shellcheck source=../lib/compass-gate.sh
source "${PLUGIN_ROOT}/scripts/lib/compass-gate.sh"

INPUT=$(cat)
hook_health_context "$INPUT"
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // ""' 2>/dev/null) || SESSION_ID=""
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // ""' 2>/dev/null) || CWD=""
COMMAND=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // ""' 2>/dev/null) || COMMAND=""
TRANSCRIPT_PATH=$(printf '%s' "$INPUT" | jq -r '.transcript_path // ""' 2>/dev/null) || TRANSCRIPT_PATH=""

export _HOOK_SESSION_ID="$SESSION_ID"

compass_config_load "$CWD"

[[ -z "$COMMAND" ]] && hook_health_exit 0

# -----------------------------------------------------------------------
# Write-pattern detection — exit 0 immediately for read-only commands.
# -----------------------------------------------------------------------

# Echo the command with the text inside each quoted string removed, keeping
# the quotes themselves, so `> "out.txt"` still reads as a redirect. Quoted text
# is an argument, not shell: checking it sent `jq 'select(.t > "x")'` and
# `grep -E 'a|>>?'` to the evaluator as writes, and blocked them (ONL-339).
# A backslash escapes the next character outside single quotes. An unclosed
# quote prints nothing and returns 1, and the caller checks the raw command
# instead. (No awk `exit` for that: the hook-health lint reads any `exit` after
# registration as a bare shell exit.)
#
# awk, not a bash loop: bash 3.2 rescans the string for every ${cmd:i:1}, so a
# loop took 2.0s on an 8KB heredoc commit, and this runs on every Bash call.
_compass_unquote() {
	local out
	out=$(printf '%s' "$1" | awk '
		BEGIN { RS = "\001"; sq = sprintf("%c", 39) }
		{
			n = length($0); out = ""; q = ""
			for (i = 1; i <= n; i++) {
				c = substr($0, i, 1)
				if (q == sq) {
					if (c == sq) { q = ""; out = out c }
				} else if (q == "\"") {
					if (c == "\\") i++
					else if (c == "\"") { q = ""; out = out c }
				} else if (c == "\\") {
					out = out substr($0, i, 2); i++
				} else if (c == sq || c == "\"") {
					q = c; out = out c
				} else {
					out = out c
				}
			}
			if (q == "") printf "%s", out
		}')
	[[ -n "$out" ]] || return 1
	printf '%s' "$out"
}

_is_write_command() {
	local cmd="$1"

	# Judge the command as the shell reads it. A command that runs its quoted
	# text as shell (bash -c, sh -c, eval, ssh) keeps that text, since a write
	# inside it is a real write.
	if ! printf '%s' "$cmd" | grep -qE '(^|[;&|({[:space:]])((ba|z|da|k)?sh[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*c|eval|ssh)([[:space:]]|$)' 2>/dev/null; then
		cmd=$(_compass_unquote "$cmd") || cmd="$1"
	fi

	# Redirect operators: >, >>, 2>, &>, |&
	# Discarding a stream (>/dev/null, 2>/dev/null, &>/dev/null) or merging one
	# into another (2>&1) writes nothing. Matching them sent read-only calls
	# like `gh pr list ... 2>/dev/null` to the evaluator (ONL-310).
	local redirects
	redirects=$(printf '%s' "$cmd" | sed -E \
		-e 's#[0-9]*>&[0-9-]+##g' \
		-e 's#(&|[0-9]*)>>?[[:space:]]*/dev/null([[:space:];|&)]|$)#\2#g' 2>/dev/null) || redirects="$cmd"
	if printf '%s' "$redirects" | grep -qE '(^|[[:space:]]|;|\|)(>>?|2>|&>|\|&)' 2>/dev/null; then
		return 0
	fi

	local write_patterns=(
		'\brm\b'
		'\bmv\b'
		'\bcp\b'
		'\bgit\s+commit\b'
		'\bgit\s+push\b'
		'\bsed\s+.*-i\b'
		'\bsed\s+-i\b'
		'\bawk\s+.*-i\b'
		'\bperl\s+.*-i\b'
		'\bdd\b'
		'\btruncate\b'
		'\btee\b'
		'\binstall\b'
		'\bchmod\b'
		'\bchown\b'
		'\bmkdir\b'
		'\btouch\b'
	)

	local pat
	for pat in "${write_patterns[@]}"; do
		if printf '%s' "$cmd" | grep -qE "$pat" 2>/dev/null; then
			return 0
		fi
	done

	return 1
}

if ! _is_write_command "$COMMAND"; then
	hook_health_exit 0
fi

compass_run_gate "Bash" "" "bash_write" "$COMMAND" "$SESSION_ID" "$CWD" "$TRANSCRIPT_PATH"
hook_health_exit $?
