#!/usr/bin/env bats

# How the evaluator prompt's slots are filled (ONL-345).
#
# _compass_build_prompt filled each slot with ${template/PLACEHOLDER/$value}.
# From bash 5.2 an & in the replacement stands for the matched text, so a
# command "a && b" reached the evaluator as
# "a CONTEXT_EXCERPT_PLACEHOLDERCONTEXT_EXCERPT_PLACEHOLDER b". Quoting the
# replacement fixes 5.2 but not 3.2, macOS's /bin/bash, which keeps the
# quotes: the user section, filled that way, reached the evaluator wrapped in
# them.
#
# The & bug does not exist on bash 3.2, which is /bin/bash on macOS and what
# bats resolves there. These tests used to set `shopt -s patsub_replacement`
# instead, but 3.2 has no such option, so on a Mac they passed against the
# unfixed code and only CI's bash 5 tested anything. The & tests now build the
# prompt under a resolved bash 5.2+, as warden-prompt-fill.bats does (ONL-357).
# The quote test stays on bats' own bash: 3.2 is the bash it is about.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-evaluator.sh"

	MODERN_BASH=""
	local candidate
	for candidate in /opt/homebrew/bin/bash /usr/local/bin/bash "$(command -v bash)"; do
		[[ -x "$candidate" ]] || continue
		if [[ "$("$candidate" -c 'printf %s "${BASH_VERSINFO[0]}${BASH_VERSINFO[1]}"')" -ge 52 ]]; then
			MODERN_BASH="$candidate"
			break
		fi
	done
}

# Build the prompt under bash 5.2+, where & in a replacement is special.
_build() {
	[[ -n "$MODERN_BASH" ]] || skip "no bash 5.2+ available"
	run "$MODERN_BASH" -c '
		source "$1/scripts/lib/compass-evaluator.sh"
		shift
		_compass_build_prompt "$@"
	' _ "$PLUGIN_ROOT" "$@"
}

@test "the & hazard is real on this machine's bash 5.2+" {
	[[ -n "$MODERN_BASH" ]] || skip "no bash 5.2+ available"
	run "$MODERN_BASH" -c 't="<X>"; v="a && b"; printf %s "${t/X/$v}"'
	[ "$output" = "<a XX b>" ]
}

@test "an & in a command reaches the prompt as written" {
	_build "" "git add a && git commit -m 'x & y'" Bash "" bash_write
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"git add a && git commit -m 'x & y'"* ]] || return 1
	[[ "$output" != *"PLACEHOLDER"* ]]
}

@test "an & in every slot reaches the prompt as written" {
	_build "prior & turn" "content & more" Write "/tmp/a&b" write "ask & answer"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"prior & turn"* ]] || return 1
	[[ "$output" == *"content & more"* ]] || return 1
	[[ "$output" == *"path: /tmp/a&b"* ]] || return 1
	[[ "$output" == *"ask & answer"* ]] || return 1
	[[ "$output" != *"PLACEHOLDER"* ]]
}

@test "the user section arrives without quote marks around it" {
	run _compass_build_prompt "" "content" Write /tmp/a write "do the thing"
	[[ "$output" == *$'</user_request>\n\n<content_being_written>'* ]] || return 1
	[[ "$output" != *'"The person'* ]]
}

@test "a placeholder name inside the content is not filled, and the real slot is" {
	run _compass_build_prompt "" "echo TOOL_NAME_PLACEHOLDER OPERATION_PLACEHOLDER" Bash "" bash_write
	[[ "$output" == *"echo TOOL_NAME_PLACEHOLDER OPERATION_PLACEHOLDER"* ]] || return 1
	[[ "$output" == *$'tool: Bash\n'* ]] || return 1
	[[ "$output" == *"operation: bash_write"* ]]
}
