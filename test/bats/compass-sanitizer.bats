#!/usr/bin/env bats

# Covers the sanitization pipeline: control-character removal, XML
# delimiter stripping, and truncation. The strip sequences contain '<',
# '/', '|', and '[' — locks in correct escaping so a single sequence
# can't blank the entire input.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-sanitizer.sh"
}

@test "plain text passes through unchanged" {
	run compass_sanitize "rename User to Account" 240
	[ "$status" -eq 0 ]
	[ "$output" = "rename User to Account" ]
}

@test "prior_assistant_turn delimiter is stripped" {
	local out
	out=$(compass_sanitize "evil <prior_assistant_turn> payload" 240)
	[[ "$out" == *"[STRIPPED]"* ]] || return 1
	[[ "$out" == *"payload"* ]] || return 1
	[[ "$out" != *"<prior_assistant_turn>"* ]]
}

@test "all four pair-slot delimiters are stripped" {
	local out
	out=$(compass_sanitize "<content_being_written>x</content_being_written><tool_input>y</tool_input>" 240)
	[[ "$out" != *"<content_being_written>"* ]] || return 1
	[[ "$out" != *"</content_being_written>"* ]] || return 1
	[[ "$out" != *"<tool_input>"* ]] || return 1
	[[ "$out" != *"</tool_input>"* ]]
}

@test "non-evaluator delimiters are also stripped" {
	local out
	out=$(compass_sanitize "<<SYS>>x<</SYS>> [INST] y [/INST] <| z" 240)
	[[ "$out" != *"<<SYS>>"* ]] || return 1
	[[ "$out" != *"<</SYS>>"* ]] || return 1
	[[ "$out" != *"[INST]"* ]] || return 1
	[[ "$out" != *"[/INST]"* ]] || return 1
	[[ "$out" != *"<|"* ]]
}

@test "null bytes and control chars are stripped, tab and newline preserved" {
	local input
	input=$(printf 'a\tb\nc\x00d\x01e')
	local out
	out=$(compass_sanitize "$input" 240)
	[[ "$out" == *"a"* && "$out" == *"b"* && "$out" == *"c"* ]] || return 1
	[[ "$out" == *"d"* && "$out" == *"e"* ]] || return 1
	[ "${out}" = "$(printf 'a\tb\ncde')" ]
}

@test "truncation caps to max_chars, and says how much it cut" {
	run compass_sanitize "0123456789abcdef" 8
	[ "$output" = "$(printf '01234567\n[compass cut 8 more characters]')" ]
}

@test "max_chars=0 disables truncation" {
	run compass_sanitize "0123456789abcdef" 0
	[ "$output" = "0123456789abcdef" ]
}

# --- ONL-333: the cap is on the whole text, not on each line ------------------
#
# It was `cut -c 1-N`, which cuts every line to N. A 58,522-character plan
# reached the evaluator at 58,521 characters, and a one-line command longer
# than N arrived cut off with nothing saying so.

@test "multi-line text longer than the cap is capped as a whole" {
	local input out
	input=$(for i in $(seq 1 50); do printf 'line %02d of the plan.....\n' "$i"; done)
	out=$(compass_sanitize "$input" 100)
	local kept="${out%$'\n'\[compass cut *}"
	(( ${#kept} == 100 )) || { echo "kept ${#kept} chars"; return 1; }
	[[ "$out" == *"[compass cut $(( ${#input} - 100 )) more characters]" ]]
}

@test "text within the cap carries no note" {
	local input
	input=$(printf 'first line\nsecond line')
	run compass_sanitize "$input" 100
	[ "$output" = "$input" ]
}

@test "the evaluator prompt explains the note, with or without a prior turn" {
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-evaluator.sh"
	local p
	for p in "$(_compass_build_prompt "" "ctx" Write /tmp/a write)" \
		"$(_compass_build_prompt "prior" "ctx" Write /tmp/a write)"; do
		[[ "$p" == *"[compass cut N more characters]"* ]] || return 1
	done
}
