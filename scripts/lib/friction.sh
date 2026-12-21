#!/usr/bin/env bash
# friction.sh - permission prompts, denials and interrupts (ONL-381).
#
# None of these events carries tool input, a command, a path, a URL or a
# reason string. Tool names are bucketed onto the schema's fixed list, so an
# MCP server's name never reaches the log.
#
# Claude Code 2.1.309 fires no hook when the person rejects a permission
# dialog, so a rejection is inferred. PermissionRequest appends one line per
# prompt to $ONLOOKER_DIR/permission-pending/<session_id>: a 12-hex hash of
# [tool_name, tool_input] and the tool bucket, never the input itself. When
# the call goes on to run, PostToolUse appends a tombstone for the same key.
# The next UserPromptSubmit, or SessionEnd, turns each prompt with no
# tombstone into permission.denied with evidence "unanswered".
#
# The file is append-only, so no step needs a lock. A rewrite would: a prompt
# appended while another hook rewrote the file would be lost. The lock cost
# 12-15ms on PermissionRequest, which the person waits on before the dialog.
#
#   <key>\t<bucket>   a prompt
#   <key>\t-          the call ran, or the prompt was answered; clears the
#                     earliest open prompt with that key
#
# Callers source validate-path.sh, onlooker-schema.sh, tool-history.sh and
# session-tracker.sh first.

# shellcheck source=event-append.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/event-append.sh"

# The canonical form the pairing key hashes. Object keys are sorted at every
# depth, so key order in tool_input can't split one call into two keys.
# permission-tracker.sh folds this into its own jq pass, so both sides must
# use this expression.
# shellcheck disable=SC2016
FRICTION_CANONICAL_JQ='[.tool_name, (.tool_input // {})] | walk(if type == "object" then to_entries | sort_by(.key) | from_entries else . end) | tojson'

# Map a raw tool name onto the schema's enum.
friction_tool_bucket() {
	case "${1:-}" in
	Bash | Read | Write | Edit | MultiEdit | NotebookEdit | WebFetch | WebSearch | Glob | Grep | Task | Agent | Skill)
		printf '%s\n' "$1"
		;;
	mcp__*) printf '%s\n' '(mcp)' ;;
	*) printf '%s\n' '(other)' ;;
	esac
}

# Print VALUE when it is one of the allowed values, FALLBACK otherwise.
# Usage: friction_enum VALUE FALLBACK allowed...
friction_enum() {
	local value="${1:-}" fallback="$2" allowed
	shift 2
	for allowed in "$@"; do
		if [[ "$value" == "$allowed" ]]; then
			printf '%s\n' "$value"
			return 0
		fi
	done
	printf '%s\n' "$fallback"
}

friction_pending_file() {
	printf '%s\n' "${ONLOOKER_DIR}/permission-pending/${1:-unknown}"
}

# Usage: friction_pending_key_of CANONICAL
friction_pending_key_of() {
	[[ -n "${1:-}" ]] || return 1
	_onlooker_sha256_first12 "$1"
}

# Usage: friction_pending_key HOOK_INPUT
friction_pending_key() {
	local canonical
	canonical=$(printf '%s' "${1:-}" | jq -r "$FRICTION_CANONICAL_JQ" 2>/dev/null) || return 1
	friction_pending_key_of "$canonical"
}

# Usage: friction_pending_add SESSION_ID KEY BUCKET
friction_pending_add() {
	local file
	file=$(friction_pending_file "$1")
	mkdir -p "${file%/*}" 2>/dev/null || return 1
	onlooker_append_line "$file" "$2"$'\t'"$3"
}

# Print the open prompts in FILE, oldest first, as <key>\t<bucket>.
_friction_open_prompts() {
	awk -F '\t' '
		$2 == "-" {
			for (i = 1; i <= n; i++) if (!gone[i] && key[i] == $1) { gone[i] = 1; break }
			next
		}
		{ n++; key[n] = $1; bucket[n] = $2 }
		END { for (i = 1; i <= n; i++) if (!gone[i]) print key[i] "\t" bucket[i] }
	' "$1"
}

# Clear the prompt this tool call answered. A cheap no-op when the session has
# nothing pending, which is nearly every call.
# Usage: friction_pending_resolve SESSION_ID HOOK_INPUT
friction_pending_resolve() {
	local file key
	file=$(friction_pending_file "$1")
	[[ -s "$file" ]] || return 0
	key=$(friction_pending_key "$2") || return 0
	# A call that was never prompted leaves no tombstone behind.
	grep -q "^${key}"$'\t' "$file" || return 0
	onlooker_append_line "$file" "$key"$'\t-'
}

# Clear the newest open prompt and print its bucket. Interrupt carries no tool
# input, so the prompt it answered is taken to be the latest one.
# Usage: friction_pending_pop SESSION_ID
friction_pending_pop() {
	local file last
	file=$(friction_pending_file "$1")
	[[ -s "$file" ]] || return 1
	last=$(_friction_open_prompts "$file" | tail -n 1)
	[[ -n "$last" ]] || return 1
	onlooker_append_line "$file" "${last%%$'\t'*}"$'\t-' || return 1
	printf '%s\n' "${last#*$'\t'}"
}

# Take every open prompt and print its bucket, one per line. The file is
# renamed first, so a prompt appended meanwhile starts a fresh file.
# Usage: friction_pending_drain SESSION_ID
friction_pending_drain() {
	local file drain
	file=$(friction_pending_file "$1")
	[[ -s "$file" ]] || return 0
	drain="${file}.drain.$$"
	mv "$file" "$drain" 2>/dev/null || return 0
	_friction_open_prompts "$drain" | cut -f2
	rm -f "$drain"
}

# Emit permission.denied for a rejection.
# Usage: friction_emit_denied SESSION_ID BUCKET OUTCOME EVIDENCE HOOK_INPUT
friction_emit_denied() {
	local payload
	payload=$(jq -cn --arg tool "$2" --arg outcome "$3" --arg evidence "$4" \
		'{tool: $tool, outcome: $outcome, evidence: $evidence}') || return 1
	session_tracker_emit "$1" "permission.denied" "$payload" "${5:-}"
}

# Turn every prompt still open into an inferred rejection. Returns 1 when
# nothing was pending.
# Usage: friction_emit_unanswered SESSION_ID HOOK_INPUT
friction_emit_unanswered() {
	local session_id="$1" input="${2:-}" buckets bucket
	buckets=$(friction_pending_drain "$session_id")
	[[ -n "$buckets" ]] || return 1
	while IFS= read -r bucket; do
		[[ -n "$bucket" ]] || continue
		friction_emit_denied "$session_id" "$bucket" "user_rejected" "unanswered" "$input"
	done <<<"$buckets"
}
