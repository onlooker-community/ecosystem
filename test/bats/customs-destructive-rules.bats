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

# --- git push --force and git reset --hard -----------------------------------
#
# Spec, "`git push --force`" and "`git reset --hard`". Each test builds its own
# repositories, because CI checks PRs out at a detached HEAD.

# A bare remote.git with main as its default branch, cloned to repo, which has
# main and feature pushed with upstreams and feature checked out.
_fixture_repo() {
	R="$BATS_TEST_TMPDIR/repo"
	git init -q --bare -b main "$BATS_TEST_TMPDIR/remote.git"
	git clone -q "$BATS_TEST_TMPDIR/remote.git" "$R" 2>/dev/null
	git -C "$R" config user.email t@example.com
	git -C "$R" config user.name Test
	git -C "$R" symbolic-ref HEAD refs/heads/main
	echo one >"$R/file"
	git -C "$R" add file
	git -C "$R" commit -q -m one
	git -C "$R" push -q -u origin main 2>/dev/null
	git -C "$R" remote set-head origin main
	git -C "$R" switch -q -c feature
	git -C "$R" push -q -u origin feature 2>/dev/null
}

_push_reason() {
	local out
	out=$(customs_destructive_push "$@") || return $?
	printf '%s' "${out%%$'\t'*}"
}

_reset_reason() {
	local out
	out=$(customs_destructive_reset "$@") || return $?
	printf '%s' "${out%%$'\t'*}"
}

@test "a force push to a branch that isn't the default passes" {
	_fixture_repo
	run _push_reason "$R" origin feature -f
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _push_reason "$R" -f
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _push_reason "$R" -f origin main-fix
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _push_reason "$R" --force-with-lease=main:abc123 origin feature
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "a push that isn't forced is not a force push" {
	_fixture_repo
	run _push_reason "$R" origin main
	[ "$status" -eq 1 ]
	run _push_reason "$R" -o ci.skip origin feature
	[ "$status" -eq 1 ]
}

@test "a force push to the default branch is default_branch" {
	_fixture_repo
	run _push_reason "$R" -f origin main
	[ "$output" = default_branch ]
	run _push_reason "$R" origin +main
	[ "$output" = default_branch ]
	run _push_reason "$R" -f origin feature:main
	[ "$output" = default_branch ]
	run _push_reason "$R" -f origin HEAD:refs/heads/main
	[ "$output" = default_branch ]
	run _push_reason "$R" --force-with-lease origin main
	[ "$output" = default_branch ]
	run _push_reason "$R" --force-if-includes origin main
	[ "$output" = default_branch ]
	run _push_reason "$R" -uf origin main
	[ "$output" = default_branch ]
	git -C "$R" switch -q main
	run _push_reason "$R" --force origin HEAD
	[ "$output" = default_branch ]
	run _push_reason "$R" -f
	[ "$output" = default_branch ]
}

@test "any refspec that reaches the default branch asks" {
	_fixture_repo
	run _push_reason "$R" -f origin feature main
	[ "$output" = default_branch ]
	run _push_reason "$R" -f -o ci.skip origin feature main
	[ "$output" = default_branch ]
}

@test "with no default branch, main, master and release/* are protected_branch" {
	_fixture_repo
	git -C "$R" remote set-head origin -d
	run _push_reason "$R" -f origin master
	[ "$output" = protected_branch ]
	run _push_reason "$R" -f origin release/1.2
	[ "$output" = protected_branch ]
	run _push_reason "$R" -f origin main
	[ "$output" = protected_branch ]
	run _push_reason "$R" -f origin feature
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "a force push whose target can't be told is unknown_target" {
	_fixture_repo
	run _push_reason "$R" -f --all origin
	[ "$output" = unknown_target ]
	run _push_reason "$R" -f --mirror
	[ "$output" = unknown_target ]
	run _push_reason "$R" -f --branches origin
	[ "$output" = unknown_target ]
	run _push_reason '' -f origin feature
	[ "$output" = unknown_target ]
	git -C "$R" switch -q --detach
	run _push_reason "$R" -f
	[ "$output" = unknown_target ]
}

@test "the push prompt text names the branch after a tab" {
	_fixture_repo
	run customs_destructive_push "$R" -f origin main
	[ "$status" -eq 0 ]
	[[ $output == default_branch$'\t'"customs: \`git push --force\` "*main* ]]
}

@test "a hard reset of a clean, pushed branch passes" {
	_fixture_repo
	run _reset_reason "$R" --hard
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	run _reset_reason "$R" --hard origin/feature
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "a reset without --hard is not a hard reset" {
	_fixture_repo
	run _reset_reason "$R" --soft HEAD~1
	[ "$status" -eq 1 ]
	run _reset_reason "$R" HEAD~1
	[ "$status" -eq 1 ]
}

@test "a hard reset over changed tracked files is dirty_tree" {
	_fixture_repo
	echo untracked >"$R/new"
	run _reset_reason "$R" --hard
	[ "$status" -eq 0 ] || return 1
	[ -z "$output" ] || return 1
	echo two >"$R/file"
	run _reset_reason "$R" --hard
	[ "$output" = dirty_tree ]
}

@test "a hard reset that drops commits no remote has is unpushed_commits" {
	_fixture_repo
	echo two >"$R/file"
	git -C "$R" commit -q -am two
	run _reset_reason "$R" --hard origin/main
	[ "$output" = unpushed_commits ]

	local L="$BATS_TEST_TMPDIR/local"
	git init -q -b main "$L"
	git -C "$L" config user.email t@example.com
	git -C "$L" config user.name Test
	git -C "$L" commit -q --allow-empty -m one
	git -C "$L" commit -q --allow-empty -m two
	run _reset_reason "$L" --hard HEAD~1
	[ "$output" = unpushed_commits ]
}

@test "a hard reset to a ref that doesn't resolve is unknown_target" {
	_fixture_repo
	run _reset_reason "$R" --hard no-such-ref
	[ "$output" = unknown_target ]
	run _reset_reason '' --hard
	[ "$output" = unknown_target ]
}

@test "the reset prompt text follows the reason after a tab" {
	_fixture_repo
	echo two >"$R/file"
	run customs_destructive_reset "$R" --hard
	[ "$status" -eq 0 ]
	[[ $output == dirty_tree$'\t'"customs: \`git reset --hard\` "* ]]
}

# Each option in a short bundle is one character, and -o takes the next word
# only when it ends the bundle; otherwise the rest of the bundle is its value.
@test "a short option bundle is read one character at a time" {
	_fixture_repo
	run _push_reason "$R" -f -ofoo origin main
	[ "$output" = default_branch ] || return 1
	run _push_reason "$R" -oci.skip=false origin main
	[ "$status" -eq 1 ] || return 1
	run _push_reason "$R" -fo ci.skip origin main
	[ "$output" = default_branch ]
}
