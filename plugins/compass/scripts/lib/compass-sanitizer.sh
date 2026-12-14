#!/usr/bin/env bash
# Input sanitization for Compass evaluator-bound fields.
#
# Applied before any user-supplied content is interpolated into the
# evaluator prompt. Prevents prompt injection via crafted file names,
# file contents, or conversation text.
#
# Exposes:
#   compass_sanitize <string> <max_chars>   # echoes sanitized, truncated string
#   compass_sanitize_field <field> <string> # echoes sanitized string for a named field
#   compass_edit_context <old> <new> <max_chars> # an Edit's text as tagged excerpts
#
# Sanitization steps (applied in order):
#   1. Null-byte removal
#   2. Control-character removal (0x00–0x1F and 0x7F, except \t and \n)
#   3. XML delimiter stripping (evaluator prompt tag sequences → [STRIPPED])
#   4. Truncation to max_chars

# Tags that, if present in user-supplied data, would inject into the evaluator prompt.
_COMPASS_STRIP_SEQUENCES=(
	"<prior_assistant_turn>"
	"</prior_assistant_turn>"
	"<content_being_written>"
	"</content_being_written>"
	"<tool_input>"
	"</tool_input>"
	"<user_request>"
	"</user_request>"
	"<answered_turn>"
	"</answered_turn>"
	"<instructions>"
	"</instructions>"
	"<|"
	"[INST]"
	"[/INST]"
	"<<SYS>>"
	"<</SYS>>"
)

# Remove null bytes and ASCII control characters except \t (0x09) and \n (0x0A).
_compass_strip_control_chars() {
	local input="$1"
	# tr: delete bytes 0x00-0x08, 0x0B-0x1F, 0x7F
	printf '%s' "$input" \
		| tr -d '\000-\010\013-\037\177' \
		2>/dev/null
}

# Replace all occurrences of a literal string with [STRIPPED].
# Uses bash native parameter expansion to avoid the sed delimiter trap —
# needles like </prior_assistant_turn> contain '/' which breaks sed s///.
_compass_strip_literal() {
	local input="$1"
	local needle="$2"
	[[ -z "$needle" ]] && { printf '%s' "$input"; return; }
	printf '%s' "${input//"$needle"/[STRIPPED]}"
}

# Truncate a string to at most max_chars characters, and say how many were cut.
#
# The cap is on the whole string. It was `cut -c 1-N`, which cuts each LINE to
# N, so a 58,522-character plan reached the evaluator whole and a one-line
# command longer than N arrived cut off mid-word, which the evaluator scored as
# a suspicious command (ONL-333). The note tells it the cut is compass's; the
# evaluator prompt explains it.
_compass_truncate() {
	local input="$1"
	local max_chars="${2:-0}"
	if [[ "$max_chars" -le 0 || "${#input}" -le "$max_chars" ]]; then
		printf '%s' "$input"
		return
	fi
	printf '%s\n[compass cut %d more characters]' \
		"${input:0:max_chars}" "$(( ${#input} - max_chars ))"
}

# Full sanitization pipeline. Echoes the sanitized string.
#   $1 — raw input string
#   $2 — max chars (0 = no truncation)
compass_sanitize() {
	local input="$1"
	local max_chars="${2:-0}"

	local s
	s=$(_compass_strip_control_chars "$input")

	local seq
	for seq in "${_COMPASS_STRIP_SEQUENCES[@]}"; do
		s=$(_compass_strip_literal "$s" "$seq")
	done

	s=$(_compass_truncate "$s" "$max_chars")
	printf '%s' "$s"
}

# Like compass_sanitize, but a cut keeps both ends: the first quarter and the
# last three quarters of max_chars, with a note where the middle was.
#
# For the user's message. A pasted report, log or spec followed by "do this"
# puts the request at the end, where a head cut lands; a request followed by a
# paste puts it at the start (ONL-345).
compass_sanitize_ends() {
	local input="$1"
	local max_chars="${2:-0}"

	local s
	s=$(compass_sanitize "$input" 0)
	if [[ "$max_chars" -le 0 || "${#s}" -le "$max_chars" ]]; then
		printf '%s' "$s"
		return
	fi
	local head=$(( max_chars / 4 ))
	local tail=$(( max_chars - head ))
	printf '%s\n[compass cut %d characters here]\n%s' \
		"${s:0:head}" "$(( ${#s} - max_chars ))" "${s:${#s}-tail}"
}

# The tags that frame an Edit's two excerpts. They stay off
# _COMPASS_STRIP_SEQUENCES, because the gate sanitizes the framed context and
# would strip the frame; compass_edit_context strips them from the text itself.
_COMPASS_EDIT_TAGS=(
	"<old_text>"
	"</old_text>"
	"<new_text>"
	"</new_text>"
)

# Characters the frame adds around the two excerpts, and the room kept for a
# "[compass cut N more characters]" note on each.
_COMPASS_EDIT_FRAME_CHARS=47
_COMPASS_EDIT_NOTE_CHARS=40

# Echo an Edit's old and new text as two tagged excerpts.
#   $1 — old_string
#   $2 — new_string
#   $3 — max chars for the whole result (0 = no limit)
#
# The hook sent "Replacing: <old> With: <new>", which says neither where the
# old text ends nor that both are excerpts. An Edit starting at a file's
# shebang read as the whole file replaced by a stub, and compass blocked a
# one-line comment at 0.0 (ONL-345). Each excerpt is cut on its own, a short
# one kept whole, so a cut never takes a closing tag with it.
compass_edit_context() {
	local old="$1"
	local new="$2"
	local max_chars="${3:-0}"

	local tag
	for tag in "${_COMPASS_EDIT_TAGS[@]}"; do
		old=$(_compass_strip_literal "$old" "$tag")
		new=$(_compass_strip_literal "$new" "$tag")
	done

	if (( max_chars > 0 )); then
		local room=$(( max_chars - _COMPASS_EDIT_FRAME_CHARS - 2 * _COMPASS_EDIT_NOTE_CHARS ))
		(( room < 2 )) && room=2
		if (( ${#old} + ${#new} > room )); then
			local half=$(( room / 2 )) old_max new_max
			if (( ${#old} <= half )); then
				old_max=${#old}
				new_max=$(( room - ${#old} ))
			elif (( ${#new} <= half )); then
				new_max=${#new}
				old_max=$(( room - ${#new} ))
			else
				old_max=$half
				new_max=$(( room - half ))
			fi
			old=$(_compass_truncate "$old" "$old_max")
			new=$(_compass_truncate "$new" "$new_max")
		fi
	fi

	printf '<old_text>\n%s\n</old_text>\n<new_text>\n%s\n</new_text>' "$old" "$new"
}
