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

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-evaluator.sh"

	# On by default from bash 5.2; on 3.2 the option doesn't exist.
	shopt -s patsub_replacement 2>/dev/null || true
}

@test "an & in a command reaches the prompt as written" {
	run _compass_build_prompt "" "git add a && git commit -m 'x & y'" Bash "" bash_write
	[[ "$output" == *"git add a && git commit -m 'x & y'"* ]] || return 1
	[[ "$output" != *"PLACEHOLDER"* ]]
}

@test "an & in every slot reaches the prompt as written" {
	run _compass_build_prompt "prior & turn" "content & more" Write "/tmp/a&b" write "ask & answer"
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
