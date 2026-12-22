#!/usr/bin/env bash
# cue's observation window: the hooked calls that follow a showing (ONL-383).
#
# A window lives inside the showing's claim directory, so finding the open
# ones costs no glob beyond the one the PostToolUse hook already runs:
#
#   <session>/shown/<lesson_id>/window   "<trigger_id> <revision> <K>", written at the showing
#   <session>/shown/<lesson_id>/calls    one code per later hooked call, appended
#   <session>/shown/<lesson_id>/closed/  mkdir'd by whoever closes it; one emitter wins
#
# Codes: m rematch, M failed rematch, f failed non-matching call, - other.
# Nothing in these files is a path, a command or text from the call.
#
# The counts are observations, not the lesson's effect: a rematch is
# re-exposure, often the agent following the lesson, and there is no unshown
# comparison group. See docs/superpowers/specs/2026-12-21-lesson-outcome-design.md.
#
# Callers source cue-events.sh for cue_emit_event.
#
# Exposes:
#   cue_window_open <lesson_dir> <trigger_id> <revision> <K>
#   cue_window_is_open <lesson_dir>
#   cue_window_record <lesson_dir> <code>     # appends; prints the call count so far
#   cue_window_claim <lesson_dir>             # 0 for the one caller that closes it
#   cue_window_emit <lesson_dir> <reason>     # emits cue.window.closed; reads first K codes
#   cue_window_sweep <cue_root> <current_session_id>

# K's bounds, the schema's. A configured value outside them falls back to 20.
CUE_WINDOW_DEFAULT_CALLS=20
CUE_WINDOW_MAX_CALLS=200
# A window untouched for this long in another session was left by a session
# that never ended cleanly. Long enough that a live session running beside
# this one is never swept.
CUE_WINDOW_SWEEP_IDLE_MINUTES=1440

cue_window_open() {
	local dir="$1" tid="$2" rev="$3" k="$4" tmp
	tmp="${dir}/.window.$$"
	printf '%s %s %s\n' "$tid" "$rev" "$k" >"$tmp" 2>/dev/null || return 1
	mv -f "$tmp" "${dir}/window" 2>/dev/null || { rm -f "$tmp"; return 1; }
}

cue_window_is_open() {
	[[ -f "${1}/window" && ! -d "${1}/closed" ]]
}

# The window's K, from its window file. Empty when the file is not what
# cue_window_open writes.
_cue_window_k() {
	local tid rev k
	read -r tid rev k <"${1}/window" 2>/dev/null || return 1
	[[ "$tid" =~ ^[0-9A-HJKMNP-TV-Z]{26}$ && "$rev" =~ ^[1-9][0-9]*$ && "$k" =~ ^[1-9][0-9]*$ ]] || return 1
	[ "$k" -le "$CUE_WINDOW_MAX_CALLS" ] || return 1
	printf '%s' "$k"
}

# Appends one code and prints how many codes the file holds, counted no
# further than K: past K the window is due to close and the exact excess,
# from parallel hooks, does not matter. O_APPEND keeps concurrent one-line
# writes whole. bash 3.2 has no mapfile, so it is a read loop over <= K lines.
cue_window_record() {
	local dir="$1" code="$2" k n=0 _line
	k=$(_cue_window_k "$dir") || return 1
	printf '%s\n' "$code" >>"${dir}/calls" 2>/dev/null || return 1
	while [ "$n" -lt "$k" ] && IFS= read -r _line; do
		n=$((n + 1))
	done <"${dir}/calls"
	printf '%s' "$n"
}

cue_window_claim() {
	mkdir "${1}/closed" 2>/dev/null
}

# Builds and emits the event from the window file and the first K codes.
# Taking the first K keeps the counts deterministic, and inside the schema's
# bounds, when parallel hooks pushed the file past K.
cue_window_emit() {
	local dir="$1" reason="$2" tid rev k lid
	lid="${dir##*/}"
	[[ "$lid" =~ ^[0-9A-HJKMNP-TV-Z]{26}$ ]] || return 1
	k=$(_cue_window_k "$dir") || return 1
	read -r tid rev _ <"${dir}/window" || return 1

	local n=0 m=0 mf=0 f=0 c
	if [[ -f "${dir}/calls" ]]; then
		while [ "$n" -lt "$k" ] && IFS= read -r c; do
			n=$((n + 1))
			case "$c" in
				m) m=$((m + 1)) ;;
				M) m=$((m + 1)); mf=$((mf + 1)); f=$((f + 1)) ;;
				f) f=$((f + 1)) ;;
			esac
		done <"${dir}/calls"
	fi

	local payload
	payload=$(jq -cn --arg l "$lid" --arg t "$tid" --argjson r "$rev" --argjson k "$k" \
		--argjson n "$n" --argjson m "$m" --argjson mf "$mf" --argjson f "$f" --arg why "$reason" \
		'{lesson_id: $l, trigger_id: $t, trigger_revision: $r, window_calls: $k,
		  calls_observed: $n, rematches: $m, rematch_failures: $mf, failures: $f,
		  close_reason: $why}' 2>/dev/null) || return 1
	cue_emit_event "cue.window.closed" "$payload" >/dev/null 2>&1
}

# Closes, as "swept", every open window in another session's directory that
# has not been touched for CUE_WINDOW_SWEEP_IDLE_MINUTES. Each is emitted with
# its own session's id. Runs in the detached arming worker.
cue_window_sweep() {
	local root="$1" current="$2" sdir sid ldir
	[[ -d "$root" ]] || return 0
	for sdir in "$root"/*/; do
		sdir="${sdir%/}"
		sid="${sdir##*/}"
		[[ "$sid" == "$current" ]] && continue
		[[ "$sid" =~ ^[A-Za-z0-9_-]{1,128}$ ]] || continue
		for ldir in "$sdir"/shown/*; do
			cue_window_is_open "$ldir" || continue
			# Anything in the window touched recently: a session still running.
			[[ -z "$(find "$ldir" -maxdepth 1 -type f -mmin -"$CUE_WINDOW_SWEEP_IDLE_MINUTES" 2>/dev/null)" ]] || continue
			cue_window_claim "$ldir" || continue
			_HOOK_SESSION_ID="$sid" cue_window_emit "$ldir" "swept" || true
		done
	done
	return 0
}
