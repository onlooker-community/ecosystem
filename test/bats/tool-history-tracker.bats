#!/usr/bin/env bats

setup() {
  # shellcheck source=../helpers/setup.bash
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  load_validate_path
  # shellcheck source=../../scripts/lib/onlooker-schema.sh
  source "${REPO_ROOT}/scripts/lib/onlooker-schema.sh"
  # shellcheck source=../../scripts/lib/tool-history.sh
  source "${REPO_ROOT}/scripts/lib/tool-history.sh"
  export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}"
}

@test "tool_history_build_record returns canonical tool.file.read event" {
  local fixture="${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-read.json"
  local record
  record=$(tool_history_build_record "$(cat "$fixture")")
  echo "$record" | jq -e \
    '.schema_version == "1.0"
     and .event_type == "tool.file.read"
     and .payload.path == "/project/src/main.ts"
     and .payload.read_mode == "full"
     and .session_id == "history-session-001"' \
    >/dev/null
  echo "$record" | onlooker_validate_event
}

@test "tool_history_build_record returns canonical tool.shell.exec on failure" {
  local fixture="${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-failure-bash.json"
  local record
  record=$(tool_history_build_record "$(cat "$fixture")")
  echo "$record" | jq -e \
    '.event_type == "tool.shell.exec"
     and .payload.command == "npm test"
     and .payload.blocked == true' \
    >/dev/null
  echo "$record" | onlooker_validate_event
}

@test "tool-history-tracker appends canonical PostToolUse event to session JSONL" {
  local fixture="${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-read.json"
  local history_file="${ONLOOKER_SESSION_HISTORY_DIR}/history-session-001.jsonl"
  rm -f "$history_file" "${history_file}.lock"

  run bash -c "cat '${fixture}' | '${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh' 2>/dev/null"
  [ "$status" -eq 0 ]
  [ -f "$history_file" ]
  tail -n 1 "$history_file" | jq -e '.event_type == "tool.file.read"' >/dev/null
  tail -n 1 "$history_file" | onlooker_validate_event
}

@test "a token in a Bash command reaches neither the event log nor session history" {
  # ONL-348: the command used to be written exactly as typed, to both stores.
  local secret="k""kkkkkkkkkkkkkkkkkkk"
  local session_id="history-redact-001"
  local history_file="${ONLOOKER_SESSION_HISTORY_DIR}/${session_id}.jsonl"
  rm -f "$history_file" "${history_file}.lock"
  : >"$ONLOOKER_EVENTS_LOG"

  local input
  input=$(jq -cn --arg sid "$session_id" --arg cmd "export API_KEY=${secret} && npm test" \
    '{session_id: $sid, hook_event_name: "PostToolUse", tool_name: "Bash",
      tool_input: {command: $cmd}, tool_response: {exit_code: 0}}')

  run bash -c "printf '%s' '${input}' | '${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh' 2>/dev/null"
  [ "$status" -eq 0 ]

  [ -s "$history_file" ]
  [ -s "$ONLOOKER_EVENTS_LOG" ]
  run grep -F "$secret" "$history_file" "$ONLOOKER_EVENTS_LOG"
  [ "$status" -eq 1 ]
  tail -n 1 "$history_file" | jq -e '.redacted == true
    and .payload.command == "export API_KEY=[REDACTED:secret] && npm test"' >/dev/null
  tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -e '.redacted == true' >/dev/null
  tail -n 1 "$history_file" | onlooker_validate_event
}

@test "tool-history-tracker mirrors event to global onlooker-events log" {
  local fixture="${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-read.json"
  : >"$ONLOOKER_EVENTS_LOG"

  cat "$fixture" | "${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh" >/dev/null 2>&1

  tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -e '.event_type == "tool.file.read"' >/dev/null
  tail -n 1 "$ONLOOKER_EVENTS_LOG" | onlooker_validate_event
}

@test "tool-history-tracker appends multiple canonical records for same session" {
  local read_fixture="${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-read.json"
  local fail_fixture="${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-failure-bash.json"
  local history_file="${ONLOOKER_SESSION_HISTORY_DIR}/history-session-001.jsonl"
  rm -f "$history_file" "${history_file}.lock"

  cat "$read_fixture" | "${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh" >/dev/null 2>&1
  cat "$fail_fixture" | "${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh" >/dev/null 2>&1

  run wc -l <"$history_file"
  [ "$output" -eq 2 ]
}

# ONL-378: the record for a Bash call says what kind of command it ran.
_bash_input() {
  jq -cn --arg cmd "$1" --arg cwd "${2:-$BATS_TEST_TMPDIR}" \
    '{session_id: "kinds-001", hook_event_name: "PostToolUse", tool_name: "Bash",
      cwd: $cwd, tool_input: {command: $cmd}, tool_response: {exit_code: 0}}'
}

@test "a Bash record carries the kinds of command the line ran" {
  local record
  record=$(tool_history_build_record "$(_bash_input 'cd web && pnpm install && pnpm build')")
  echo "$record" | jq -e '.payload.kinds == ["install", "build"]' >/dev/null
  echo "$record" | onlooker_validate_event
}

@test "a quoted mention of a test runner is other, not test" {
  local record
  record=$(tool_history_build_record "$(_bash_input 'echo "pnpm test"')")
  echo "$record" | jq -e '.payload.kinds == ["other"]' >/dev/null
  echo "$record" | onlooker_validate_event
}

@test "the tracker hook writes kinds to the event log" {
  : >"$ONLOOKER_EVENTS_LOG"
  run bash -c "printf '%s' '$(_bash_input 'pytest -q')' | '${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh' 2>/dev/null"
  [ "$status" -eq 0 ]
  tail -n 1 "$ONLOOKER_EVENTS_LOG" | jq -e '.event_type == "tool.shell.exec" and .payload.kinds == ["test"]' >/dev/null
}

@test "shell_kinds.enabled false leaves kinds off, even with a stale value in the environment" {
  mkdir -p "$CLAUDE_HOME"
  printf '%s' '{"shell_kinds": {"enabled": false}}' >"${CLAUDE_HOME}/settings.json"
  local record
  record=$(ONLOOKER_SHELL_KINDS=lint tool_history_build_record "$(_bash_input 'pnpm test')")
  echo "$record" | jq -e '.event_type == "tool.shell.exec" and (.payload | has("kinds") | not)' >/dev/null
  echo "$record" | onlooker_validate_event
}

@test "a project's settings name its own tasks" {
  local repo="${BATS_TEST_TMPDIR}/proj"
  mkdir -p "${repo}/.claude"
  git -C "$repo" init -q
  printf '%s' '{"shell_kinds": {"tasks": {"ci": "test"}}}' >"${repo}/.claude/settings.json"
  local record
  record=$(tool_history_build_record "$(_bash_input 'npm run ci' "$repo")")
  echo "$record" | jq -e '.payload.kinds == ["test"]' >/dev/null
  # The same line elsewhere keeps the built-in answer.
  record=$(tool_history_build_record "$(_bash_input 'npm run ci')")
  echo "$record" | jq -e '.payload.kinds == ["other"]' >/dev/null
}

@test "a Read record never carries kinds" {
  local record
  record=$(ONLOOKER_SHELL_KINDS=test tool_history_build_record "$(cat "${REPO_ROOT}/test/fixtures/hook-inputs/post-tool-use-read.json")")
  echo "$record" | jq -e '.event_type == "tool.file.read" and (.payload | has("kinds") | not)' >/dev/null
}

@test "a worktree honors shell_kinds from the main checkout's settings.local.json" {
  # Layer 5 lives only in the main checkout, never in the worktree, and is the
  # layer a cheap "does any settings file mention shell_kinds" check would
  # miss if it only walked up from the worktree.
  local main="${BATS_TEST_TMPDIR}/main" wt="${BATS_TEST_TMPDIR}/wt"
  mkdir -p "${main}/.claude"
  git -C "$main" init -q
  git -C "$main" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  git -C "$main" worktree add -q "$wt"
  printf '%s' '{"shell_kinds": {"tasks": {"ci": "test"}}}' >"${main}/.claude/settings.local.json"
  local record
  record=$(tool_history_build_record "$(_bash_input 'npm run ci' "$wt")")
  echo "$record" | jq -e '.payload.kinds == ["test"]' >/dev/null
}

@test "user-level settings.local.json can turn kinds off" {
  mkdir -p "$CLAUDE_HOME"
  printf '%s' '{"shell_kinds": {"enabled": false}}' >"${CLAUDE_HOME}/settings.local.json"
  local record
  record=$(tool_history_build_record "$(_bash_input 'pnpm test')")
  echo "$record" | jq -e '.payload | has("kinds") | not' >/dev/null
}
