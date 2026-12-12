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
