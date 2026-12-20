#!/usr/bin/env bash
# Bash wrappers for canonical Onlooker events (@onlooker-community/schema).
# Requires validate-path.sh to be sourced first.

_ONLOOKER_EVENT_JS="${_ONLOOKER_EVENT_JS:-${CLAUDE_PLUGIN_ROOT:-}/scripts/lib/onlooker-event.mjs}"

# Resolved from this file's OWN location, never from a caller-supplied
# PLUGIN_ROOT and never by climbing to a repo root — both of those resolve in
# one checkout and nowhere else, and both fail by leaving every accessor
# undefined while the script still exits 0 (CLAUDE.md step 8). This lib is
# substrate-only (it is in neither SHARED_LIBS nor ON_DEMAND_LIBS), so its
# sibling is always the canonical copy.
# shellcheck source=onlooker-project-key.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/onlooker-project-key.sh"
# shellcheck source=event-append.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/event-append.sh"

# Export the project dimension for one hook payload's emission.
#
# Kept in one place because three chokepoints need it and each needs the same
# two things: the cwd the hook reported, and a resolve that does not pay for
# git on every event. Fails soft to an unset dimension — the emitter omits both
# fields when either is empty, which is the documented value for "not
# attributable".
_onlooker_resolve_project_for_hook() {
	local hook_input="${1:-}"
	local cwd=""
	if [[ -n "$hook_input" ]]; then
		cwd=$(printf '%s' "$hook_input" | jq -r '.cwd // empty' 2>/dev/null) || cwd=""
	fi
	onlooker_project_resolve_cached "$cwd"
}

_ONLOOKER_BASH_TOOL_RE='"tool_name"[[:space:]]*:[[:space:]]*"Bash"'

# The kinds of command a Bash hook payload ran (ONL-378), for the mapper to put
# on tool.shell.exec. Sets _ONLOOKER_HOOK_SHELL_KINDS to a comma-separated list,
# or empty for any other tool, an empty command, or `shell_kinds.enabled: false`.
#
# The classifier and the config loader are sourced here, on the first Bash
# payload, rather than at the top of this file: the other hooks that build
# records through this file never need them. Every failure leaves the value
# empty and the event goes out without the field (ADR-005).
#
# This runs on every Bash call, so each step was measured (ONL-378): the jq
# that reads the command also reads cwd for the project key, the overrides jq
# runs only when a project sets overrides, and the classifier hands its answer
# back in a variable rather than through the fork of $( ).
#
# 0 when a settings file the config loader could read for <cwd> mentions
# shell_kinds; 1 when none does, so the shipped defaults are the answer.
#
# Loading config costs ~17ms on a hook's first call (ONL-378), most of a Bash
# event's added time, and nearly no project sets shell_kinds. So this reads a
# superset of the loader's layers as text, without a process: the user files,
# .claude/settings*.json in cwd and every directory above it, and, for a
# worktree, its main checkout's, found through the worktree's .git file. Any
# mention sends the caller to the full loader, so a false positive costs only
# the load. A .git file this does not recognize (a submodule's) counts as a
# mention for the same reason.
_onlooker_shell_kinds_configured() {
	local d="${1:-}" f txt gitdir
	local claude_dir="${CLAUDE_HOME:-${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}}"
	local -a files=("${claude_dir}/settings.json" "${claude_dir}/settings.local.json")
	while [[ $d == /* ]]; do
		files+=("${d}/.claude/settings.json" "${d}/.claude/settings.local.json")
		if [[ -f "${d}/.git" ]]; then
			gitdir=''
			IFS= read -r gitdir <"${d}/.git" || true
			gitdir=${gitdir#gitdir: }
			[[ $gitdir == /*"/.git/worktrees/"* ]] || return 0
			gitdir=${gitdir%%/.git/worktrees/*}
			files+=("${gitdir}/.claude/settings.json" "${gitdir}/.claude/settings.local.json")
		fi
		[[ $d == / ]] && break
		d=${d%/*}
		[[ -z $d ]] && d=/
	done
	for f in "${files[@]}"; do
		[[ -f $f ]] || continue
		txt=''
		IFS= read -r -d '' txt <"$f" || true
		[[ $txt == *shell_kinds* ]] && return 0
	done
	return 1
}

# Takes the cwd and command already read from the payload.
_onlooker_shell_kinds_for_hook() {
	local cwd="${1:-}" command="${2:-}" lib_dir enabled
	_ONLOOKER_HOOK_SHELL_KINDS=''
	[[ -n $command ]] || return 0

	# Parameter expansion, not $(cd "$(dirname …)" && pwd): ~4ms of forks.
	lib_dir=${BASH_SOURCE[0]%/*}
	[[ $lib_dir == "${BASH_SOURCE[0]}" ]] && lib_dir=.
	[[ $lib_dir == /* ]] || lib_dir="${PWD}/${lib_dir}"
	if ! declare -F onlooker_shell_kinds >/dev/null; then
		# shellcheck source=scripts/lib/onlooker-shell-kind.sh
		source "${lib_dir}/onlooker-shell-kind.sh" 2>/dev/null || return 0
	fi
	if ! _onlooker_shell_kinds_configured "$cwd"; then
		# Shipped defaults: enabled, no overrides.
		onlooker_shell_kinds_overrides ''
		onlooker_shell_kinds "$command" >/dev/null
		_ONLOOKER_HOOK_SHELL_KINDS=$ONLOOKER_SHELL_KINDS_RESULT
		return 0
	fi
	if ! declare -F config_load_plugin >/dev/null; then
		# shellcheck source=scripts/lib/config-loader.sh
		source "${lib_dir}/config-loader.sh" 2>/dev/null || return 0
	fi

	config_load_plugin "shell_kinds" "$cwd" "_ONLOOKER_SHELL_KINDS_CONFIG"
	enabled=$(config_get "_ONLOOKER_SHELL_KINDS_CONFIG" '.shell_kinds.enabled')
	[[ $enabled == "false" ]] && return 0
	# Shipped defaults leave both maps empty. The merged config is jq's
	# pretty-printed output, top-level keys two spaces in, so the shell_kinds
	# section can be cut out of the text without a process, and only a project
	# that names tasks or commands pays for the jq that reads them. When the
	# cut does not find the section as expected, the jq runs.
	local section=$_ONLOOKER_SHELL_KINDS_CONFIG
	if [[ $section == *$'\n  "shell_kinds": {'* ]]; then
		section=${section#*$'\n  "shell_kinds": {'}
		section=${section%%$'\n  }'*}
	else
		section=''
	fi
	if [[ -n $section && $section == *'"tasks": {}'* && $section == *'"commands": {}'* ]]; then
		onlooker_shell_kinds_overrides ''
	else
		onlooker_shell_kinds_overrides "$(config_get_json "_ONLOOKER_SHELL_KINDS_CONFIG" '.shell_kinds')"
	fi
	onlooker_shell_kinds "$command" >/dev/null
	_ONLOOKER_HOOK_SHELL_KINDS=$ONLOOKER_SHELL_KINDS_RESULT
	return 0
}

# Append a validated canonical event JSON line to the global events log.
# Usage: onlooker_append_event "$event_json"
onlooker_append_event() {
	local event_json="${1:-}"
	[[ -z "$event_json" ]] && return 0

	ensure_dir_exists "$(dirname "$ONLOOKER_EVENTS_LOG")" || return 1
	onlooker_append_line "$ONLOOKER_EVENTS_LOG" "$event_json" 2>/dev/null
}

# Build a canonical event from Claude Code hook stdin JSON (prints event or empty).
# Usage: event=$(onlooker_event_from_hook "$INPUT")
onlooker_event_from_hook() {
	local hook_input="${1:-}"
	[[ -z "$hook_input" ]] && return 0

	if [[ ! -f "$_ONLOOKER_EVENT_JS" ]]; then
		return 1
	fi

	# The project dimension for every event that reaches the log through a hook
	# record: tool.*, skill.invoked, task.*, and the worktree events all funnel
	# through here (tool-history.sh, skill-usage.sh, task-tracker.sh and
	# worktree-tracker.sh each build their record with this one function). That
	# is the 79% of events ONL-129 exists for, and resolving HERE rather than in
	# each of those hooks is what keeps a future hook from silently joining the
	# 79% — the invisible-divergence risk the design names.
	#
	# `.cwd` from the hook payload, not $(pwd): the hook process's own directory
	# is not guaranteed to be the session's, which is exactly why Claude Code
	# puts cwd on the wire. Resolution is cached, so this costs ~1ms after the
	# first hook of a session.
	#
	# A Bash payload also needs its command classified (ONL-378), so there one
	# jq reads both the cwd and the command rather than two reading one each.
	_ONLOOKER_HOOK_SHELL_KINDS=''
	if [[ $hook_input =~ $_ONLOOKER_BASH_TOOL_RE ]]; then
		local out cwd command
		out=$(printf '%s' "$hook_input" | jq -r '(.cwd // ""), (.tool_input.command // "")' 2>/dev/null) || out=''
		cwd=${out%%$'\n'*}
		command=''
		[[ $out == *$'\n'* ]] && command=${out#*$'\n'}
		onlooker_project_resolve_cached "$cwd"
		_onlooker_shell_kinds_for_hook "$cwd" "$command"
	else
		_onlooker_resolve_project_for_hook "$hook_input"
	fi
	# ONLOOKER_SHELL_KINDS is always passed, empty included: a value left in
	# the environment must never be read as this call's answer.

	printf '%s' "$hook_input" | ONLOOKER_DIR="$ONLOOKER_DIR" ONLOOKER_PLUGIN_NAME="$ONLOOKER_PLUGIN_NAME" \
		ONLOOKER_TURN_NUMBER="${ONLOOKER_TURN_NUMBER:-}" \
		ONLOOKER_SHELL_KINDS="${_ONLOOKER_HOOK_SHELL_KINDS:-}" \
		ONLOOKER_TASK_DURATION_MS="${ONLOOKER_TASK_DURATION_MS:-}" \
		ONLOOKER_WORKTREE_DURATION_MS="${ONLOOKER_WORKTREE_DURATION_MS:-}" \
		node "$_ONLOOKER_EVENT_JS" emit-from-hook 2>/dev/null
}

# Emit canonical event: validate via schema and append to events log.
# Usage: onlooker_emit_from_hook "$INPUT"
onlooker_emit_from_hook() {
	local event
	event=$(onlooker_event_from_hook "${1:-}")
	[[ -z "$event" ]] && return 0
	onlooker_append_event "$event"
}

# Validate stdin JSON against the canonical envelope; exit 0/1.
# Usage: echo "$event" | onlooker_validate_event
onlooker_validate_event() {
	[[ -f "$_ONLOOKER_EVENT_JS" ]] || return 1
	node "$_ONLOOKER_EVENT_JS" validate
}
