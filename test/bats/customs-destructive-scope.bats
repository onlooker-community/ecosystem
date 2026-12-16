#!/usr/bin/env bats

# Where customs' destructive gate judges a command from, end to end through the
# real PreToolUse hook: a `cd` or a `git checkout` inside a subshell or a
# substitution stays there, and a literal checkout or switch earlier in the
# line moves the branch a later push or reset is judged on (customs
# destructive spec, "When it asks").
#
# The fixture repository sits on `feature`, pushed; main is the remote's
# default branch.

# Commands are written in single quotes so `$` reaches the hook literally.
# shellcheck disable=SC2016

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env
	unset CLAUDE_PROJECT_DIR

	export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}/plugins/customs"
	HOOK="${CLAUDE_PLUGIN_ROOT}/scripts/hooks/customs-pre-tool-use.sh"
	export ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
	mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"
	export _ONLOOKER_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
	export ONLOOKER_VALIDATE=1

	R="$BATS_TEST_TMPDIR/work/repo"
	_fixture_repo "$R"
}

# _fixture_repo <dir>
# A bare <dir>.git remote with main as its default branch, cloned to <dir>,
# with main and feature pushed and feature checked out.
_fixture_repo() {
	local d=$1
	mkdir -p "$(dirname "$d")"
	git init -q --bare -b main "$d.git"
	git clone -q "$d.git" "$d" 2>/dev/null
	git -C "$d" config user.email t@example.com
	git -C "$d" config user.name Test
	git -C "$d" symbolic-ref HEAD refs/heads/main
	echo one >"$d/file"
	git -C "$d" add file
	git -C "$d" commit -q -m one
	git -C "$d" push -q -u origin main 2>/dev/null
	git -C "$d" remote set-head origin main
	git -C "$d" switch -q -c feature
	git -C "$d" push -q -u origin feature 2>/dev/null
}

# Local main gains a commit no remote has; feature stays checked out.
_unpushed_main() {
	git -C "$R" switch -q main
	echo two >"$R/main-only"
	git -C "$R" add main-only
	git -C "$R" commit -q -m two
	git -C "$R" switch -q feature
}

_bash() { jq -cn --arg c "$1" --arg d "${2:-$R}" '{session_id:"bats-customs", cwd:$d, tool_name:"Bash", tool_input:{command:$c}}'; }
_decision() { printf '%s' "$output" | jq -r '.hookSpecificOutput.permissionDecision'; }
_last() { tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -c "$1"; }
_event_count() { [ -f "$ONLOOKER_EVENTS_LOG" ] && wc -l <"$ONLOOKER_EVENTS_LOG" | tr -d ' ' || echo 0; }

# Runs the hook and checks it asked, with the given action and reason recorded.
_asks() {
	run "$HOOK" <<<"$(_bash "$1")"
	[ "$status" -eq 0 ] || return 1
	[ "$(_decision)" = ask ] || { echo "no ask for: $1 -> $output"; return 1; }
	[ "$(_last '.event_type')" = '"customs.destructive.flagged"' ] || return 1
	[ "$(_last '.payload.action')" = "\"$2\"" ] || { echo "action for: $1 -> $(_last .payload)"; return 1; }
	[ "$(_last '.payload.reason')" = "\"$3\"" ] || { echo "reason for: $1 -> $(_last .payload)"; return 1; }
}

# Runs the hook and checks it wrote nothing and recorded a pass for the action.
_passes() {
	run "$HOOK" <<<"$(_bash "$1")"
	[ "$status" -eq 0 ] || return 1
	[ -z "$output" ] || { echo "asked for: $1 -> $output"; return 1; }
	[ "$(_last '.event_type')" = '"customs.destructive.passed"' ] || { echo "no pass event for: $1"; return 1; }
	[ "$(_last '.payload')" = "{\"action\":\"$2\"}" ]
}

@test "a cd inside a substitution or subshell does not reach later commands" {
	mkdir -p "$R/src"
	_asks 'ROOT=$(cd .. && pwd); git push -f origin main' force_push default_branch
	_asks '(cd /tmp && echo hi) && git push --force origin main' force_push default_branch
	_asks '(cd src && make) && rm -rf ../sibling' rm_rf outside_project
	_asks 'echo `cd src` && rm -rf ../sibling' rm_rf outside_project
	_asks 'cat <(cd src) && rm -rf ../sibling' rm_rf outside_project
	_asks "sh -c 'cd src' && rm -rf ../sibling" rm_rf outside_project
}

@test "a cd still applies inside its own scope, and a { } group carries on" {
	mkdir -p "$R/src"
	_asks '(cd / && rm -rf tmp)' rm_rf outside_project
	_asks 'echo $(cd src && cd .. && rm -rf ../sibling)' rm_rf outside_project
	_passes '{ cd src; } && rm -rf ../build' rm_rf
	_passes 'eval "cd src" && rm -rf ../build' rm_rf
}

@test "a literal checkout or switch earlier in the line moves the branch judged" {
	_unpushed_main
	_asks 'git checkout main && git reset --hard origin/main' reset_hard unpushed_commits
	_asks 'git switch main && git push -f origin HEAD' force_push default_branch
	_asks 'git switch -q main; git push -f' force_push default_branch
	_asks 'git checkout main && git reset --hard HEAD~1' reset_hard unpushed_commits
	_passes 'git checkout feature && git reset --hard' reset_hard
}

@test "a checkout that restores files leaves the branch alone" {
	_unpushed_main
	_passes 'git checkout -- file && git reset --hard' reset_hard
	_passes 'git checkout main -- file && git reset --hard' reset_hard
	_passes 'git checkout main file && git reset --hard' reset_hard
}

@test "a branch checkout customs can't follow makes a later push or reset ask" {
	_asks 'git checkout "$B" && git reset --hard' reset_hard unknown_target
	_asks 'git checkout - && git reset --hard' reset_hard unknown_target
	_asks 'git checkout --orphan x && git reset --hard' reset_hard unknown_target
	_asks 'git switch --detach main && git push -f' force_push unknown_target
	git -C "$R" tag v1
	_asks 'git checkout v1 && git reset --hard' reset_hard unknown_target
}

@test "a new branch is judged from its start point" {
	_unpushed_main
	_asks 'git checkout -b tmp main && git reset --hard origin/main' reset_hard unpushed_commits
	_passes 'git switch -c tmp && git reset --hard' reset_hard
	_passes 'git checkout -B tmp origin/main && git push -f origin HEAD' force_push
	_asks 'git checkout main && git switch -c tmp && git reset --hard origin/main' reset_hard unpushed_commits
}

@test "a checkout is scoped like cd and keyed to the repository it ran in" {
	_unpushed_main
	_passes '(git checkout main) && git reset --hard origin/feature' reset_hard
	_fixture_repo "$BATS_TEST_TMPDIR/work/other"
	_passes 'git -C ../other checkout main && git reset --hard origin/feature' reset_hard
	_asks 'git -C ../other checkout "$B" && git -C ../other reset --hard' reset_hard unknown_target
	mkdir -p "$R/sub"
	_asks 'git checkout main && cd sub && git reset --hard origin/main' reset_hard unpushed_commits
}

# The shape Claude Code writes every commit message in. The heredoc body names
# destructive commands, and its quote and parentheses must not leak out of it.
@test "Claude Code's commit shape writes nothing and records nothing" {
	local msg
	msg=$'git commit -m "$(cat <<\'EOF\'\nfix: it\'s done (see rm -rf / note)\n\nrm -rf / is mentioned here; so is git push --force origin main\nEOF\n)"'
	run "$HOOK" <<<"$(_bash "$msg")"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	[ "$(_event_count)" -eq 0 ]
}

# HEAD is not a branch to switch to: checking it out leaves the branch where
# it was. It must not resolve to origin/HEAD through git's remote lookup.
@test "checking out HEAD leaves a later reset judged on the current branch" {
	_unpushed_main
	git -C "$R" switch -q main
	_asks 'git checkout HEAD && git reset --hard origin/main' reset_hard unpushed_commits
	_asks 'git switch @ && git reset --hard origin/main' reset_hard unpushed_commits
}

@test "checking out HEAD leaves a later push judged on the current branch" {
	_unpushed_main
	git -C "$R" switch -q main
	_asks 'git checkout HEAD && git push -f origin HEAD' force_push default_branch
}
