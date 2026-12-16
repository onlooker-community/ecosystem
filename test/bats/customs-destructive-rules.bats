#!/usr/bin/env bats

# When customs' destructive gate asks about an `rm -rf` target (customs
# destructive spec, "`rm -rf`"). Words arrive already parsed: quotes are gone,
# `$`, `~` and backticks are still literal.

# Targets are written in single quotes so `$` and backticks stay literal.
# shellcheck disable=SC2016,SC2088

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env
	source "${REPO_ROOT}/plugins/customs/scripts/lib/customs-destructive.sh"
	P="$BATS_TEST_TMPDIR/w/repo"
	export HOME="$BATS_TEST_TMPDIR/home"
}

# The reason a call asks with, or nothing when it passes.
_reason() {
	local out
	out=$(customs_destructive_rm "$@") || return $?
	printf '%s' "${out%%$'\t'*}"
}

@test "targets inside the project pass" {
	run _reason "$P" "$P" -rf node_modules dist
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _reason "$P" "$P" -r -f build
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _reason "$P" "$P" --recursive --force ./out
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _reason "$P" "$P" -rf -- -weird
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "a command without both recursive and force is not an rm -rf" {
	run _reason "$P" "$P" -r build
	[ "$status" -eq 1 ]
	run _reason "$P" "$P" -f build
	[ "$status" -eq 1 ]
	run _reason "$P" "$P" build
	[ "$status" -eq 1 ]
}

@test "no target passes" {
	run _reason "$P" "$P" -rf
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "a target the shell would expand is unexpanded" {
	run _reason "$P" "$P" -rf '$X'
	[ "$output" = unexpanded ]
	run _reason "$P" "$P" -rf '~'
	[ "$output" = unexpanded ]
	run _reason "$P" "$P" -rf '~/x'
	[ "$output" = unexpanded ]
	run _reason "$P" "$P" -rf '`pwd`'
	[ "$output" = unexpanded ]
}

@test "a relative target from an unknown directory is unknown_target" {
	run _reason '' "$P" -rf build
	[ "$output" = unknown_target ]
	run _reason '' "$P" -rf /etc
	[ "$output" = outside_project ]
}

@test "root and home are home_or_root" {
	run _reason "$P" "$P" -rf /
	[ "$output" = home_or_root ]
	run _reason "$P" "$P" -rf "$HOME"
	[ "$output" = home_or_root ]
	run _reason /a/b "$P" -rf ../..
	[ "$output" = home_or_root ]
}

@test "outside the project is a path-boundary check, not a prefix match" {
	run _reason "$P" "$P" -rf ../repo-old
	[ "$output" = outside_project ]
	run _reason "$P" "$P" -rf /tmp/x
	[ "$output" = outside_project ]
	run _reason / "$P" -rf tmp
	[ "$output" = outside_project ]
}

@test "the project folder itself, or all of it, is project_root" {
	run _reason "$P" "$P" -rf .
	[ "$output" = project_root ]
	run _reason "$P" "$P" -rf "$P/"
	[ "$output" = project_root ]
	run _reason "$P" "$P" -rf '*'
	[ "$output" = project_root ]
	run _reason "$P" "$P" -rf '.*'
	[ "$output" = project_root ]
	run _reason "$P" "$P" -rf './*'
	[ "$output" = project_root ]
	run _reason "$P" "$P" -rf src/..
	[ "$output" = project_root ]
}

@test "a glob that lists the whole project is project_root however it is written" {
	run _reason "$P" "$P" -rf "$P/*"
	[ "$output" = project_root ]
	run _reason "$P/src" "$P" -rf '../*'
	[ "$output" = project_root ]
	run _reason "$P/." "$P" -rf '*'
	[ "$output" = project_root ]
}

@test "a brace list that can reach elsewhere is unexpanded" {
	run _reason "$P" "$P" -rf '{dist,../sibling}'
	[ "$output" = unexpanded ]
	run _reason "$P" "$P" -rf 'a{b'
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "a glob below the top level is not project_root" {
	run _reason "$P/src" "$P" -rf '*'
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test ".git and what is inside it is git_dir" {
	run _reason "$P" "$P" -rf .git
	[ "$output" = git_dir ]
	run _reason "$P" "$P" -rf ./.git/hooks
	[ "$output" = git_dir ]
}

@test "the first target that asks names the reason" {
	run _reason "$P" "$P" -rf dist .git /
	[ "$output" = git_dir ]
}

@test "the prompt text follows the reason after a tab" {
	run customs_destructive_rm "$P" "$P" -rf ../repo-old
	[ "$status" -eq 0 ]
	[[ $output == outside_project$'\t'"customs: \`rm -rf\` "* ]]
}

@test "normalize collapses dots and repeated slashes" {
	run customs_destructive_normalize /a/b ../../../c
	[ "$output" = /c ]
	run customs_destructive_normalize /a ./b//c/.
	[ "$output" = /a/b/c ]
	run customs_destructive_normalize /a /x/../y
	[ "$output" = /y ]
	run customs_destructive_normalize /a ../..
	[ "$output" = / ]
}
