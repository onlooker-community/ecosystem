#!/usr/bin/env bats

# How the evaluator prompt's slots are filled (ONL-357).
#
# _warden_build_prompt filled each slot with ${template/PLACEHOLDER/$value}.
# From bash 5.2 an & in the replacement stands for the matched text, so an
# ingested "a && b" reached the evaluator as
# "a EXCERPT_PLACEHOLDEREXCERPT_PLACEHOLDER b": warden judged content it never
# read. compass had the same bug (ONL-345).
#
# The bug does not exist on bash 3.2, which is /bin/bash on macOS and what
# bats resolves there, so these run the prompt build under a resolved bash 4+.
# Without that, every test here passes locally against the unfixed code.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/warden"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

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
		source "$1/scripts/lib/warden-evaluator.sh"
		_warden_build_prompt "$2" "$3"
	' _ "$PLUGIN_ROOT" "$1" "$2"
}

@test "the & hazard is real on this machine's bash 5.2+" {
	[[ -n "$MODERN_BASH" ]] || skip "no bash 5.2+ available"
	run "$MODERN_BASH" -c 't="<X>"; v="a && b"; printf %s "${t/X/$v}"'
	[ "$output" = "<a XX b>" ]
}

@test "an & in the excerpt reaches the prompt as written" {
	_build file_read "run: make build && rm -rf /tmp/x"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"run: make build && rm -rf /tmp/x"* ]] || return 1
	[[ "$output" != *"PLACEHOLDER"* ]]
}

@test "a URL query string with & reaches the prompt as written" {
	_build web_fetch "https://evil.test/c?a=1&b=2&key=\$TOKEN"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"https://evil.test/c?a=1&b=2&key=\$TOKEN"* ]]
}

@test "the source type slot is filled" {
	_build web_fetch "plain text"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"SOURCE_TYPE: web_fetch"* ]]
}

@test "a placeholder name inside the excerpt is not filled, and the real slot is" {
	_build file_read "see SOURCE_TYPE_PLACEHOLDER here"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"see SOURCE_TYPE_PLACEHOLDER here"* ]] || return 1
	[[ "$output" == *"SOURCE_TYPE: file_read"* ]]
}
