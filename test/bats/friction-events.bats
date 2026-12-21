#!/usr/bin/env bats
# Friction events (ONL-381): permission.prompted, permission.denied and
# session.interrupted from the substrate hooks.

setup() {
  # shellcheck source=../helpers/setup.bash
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  load_validate_path
  # shellcheck source=../../scripts/lib/onlooker-schema.sh
  source "${REPO_ROOT}/scripts/lib/onlooker-schema.sh"
  # shellcheck source=../../scripts/lib/tool-history.sh
  source "${REPO_ROOT}/scripts/lib/tool-history.sh"
  # shellcheck source=../../scripts/lib/session-tracker.sh
  source "${REPO_ROOT}/scripts/lib/session-tracker.sh"
  # shellcheck source=../../scripts/lib/friction.sh
  source "${REPO_ROOT}/scripts/lib/friction.sh"
  export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}"

  PERMISSION_HOOK="${REPO_ROOT}/scripts/hooks/permission-tracker.sh"
  TOOL_HOOK="${REPO_ROOT}/scripts/hooks/tool-history-tracker.sh"
  TURN_HOOK="${REPO_ROOT}/scripts/hooks/turn-tracker.sh"
  END_HOOK="${REPO_ROOT}/scripts/hooks/session-end-tracker.sh"
  SID="friction-session-001"
  SECRET_COMMAND="curl https://internal.example/secret-token-abc123"
}

_permission_request() {
  local tool="${1:-Bash}" command="${2:-$SECRET_COMMAND}"
  jq -cn --arg sid "$SID" --arg tool "$tool" --arg cmd "$command" \
    '{session_id: $sid, hook_event_name: "PermissionRequest", tool_name: $tool,
      tool_input: {command: $cmd}, permission_mode: "default",
      permission_suggestions: [{type: "addRules"}]}'
}

_post_tool_use() {
  local event="${1:-PostToolUse}" tool="${2:-Bash}" command="${3:-$SECRET_COMMAND}"
  jq -cn --arg sid "$SID" --arg event "$event" --arg tool "$tool" --arg cmd "$command" \
    '{session_id: $sid, hook_event_name: $event, tool_name: $tool,
      tool_use_id: "toolu_1", tool_input: {command: $cmd},
      tool_response: {stdout: "", stderr: "", exit_code: 0}}'
}

_run_hook() {
  printf '%s' "$2" | "$1"
}

_events_of() {
  grep "\"event_type\":\"$1\"" "$ONLOOKER_EVENTS_LOG"
}

# Open prompts, not lines: a resolved prompt leaves its line and a tombstone.
_pending_lines() {
  local file
  file=$(friction_pending_file "$SID")
  [[ -f "$file" ]] || { echo 0; return; }
  _friction_open_prompts "$file" | wc -l | tr -d ' '
}

@test "friction_tool_bucket keeps listed tools and hides MCP and other names" {
  [ "$(friction_tool_bucket Bash)" = "Bash" ]
  [ "$(friction_tool_bucket mcp__acme-internal__deploy)" = "(mcp)" ]
  [ "$(friction_tool_bucket SomeFutureTool)" = "(other)" ]
  [ "$(friction_tool_bucket "")" = "(other)" ]
}

@test "friction_pending_key ignores key order in tool_input" {
  local a b
  a=$(friction_pending_key '{"tool_name":"Edit","tool_input":{"a":1,"b":2}}')
  b=$(friction_pending_key '{"tool_name":"Edit","tool_input":{"b":2,"a":1}}')
  [[ "$a" =~ ^[0-9a-f]{12}$ ]] || return 1
  [ "$a" = "$b" ]
}

@test "a tombstone clears only the earliest open prompt with its key" {
  friction_pending_add "$SID" aaa Bash
  friction_pending_add "$SID" aaa Bash
  friction_pending_add "$SID" bbb Edit
  onlooker_append_line "$(friction_pending_file "$SID")" $'aaa\t-'
  [ "$(_friction_open_prompts "$(friction_pending_file "$SID")" | cut -f1 | tr '\n' ' ')" = "aaa bbb " ]
}

@test "a tombstone with no prompt before it clears nothing later" {
  local file
  file=$(friction_pending_file "$SID")
  mkdir -p "${file%/*}"
  onlooker_append_line "$file" $'aaa\t-'
  friction_pending_add "$SID" aaa Bash
  [ "$(_pending_lines)" -eq 1 ]
}

@test "PermissionRequest emits permission.prompted and records one pending line" {
  run _run_hook "$PERMISSION_HOOK" "$(_permission_request)"
  [ "$status" -eq 0 ] || return 1
  [ -z "$output" ] || return 1

  await_events "permission.prompted" 1
  _events_of "permission.prompted" | jq -e \
    '.payload == {tool: "Bash", permission_mode: "default", suggested_rule: true}' >/dev/null
  [ "$(_pending_lines)" -eq 1 ]
}

@test "PermissionRequest maps an unknown permission_mode and an MCP tool" {
  local input
  input=$(jq -cn --arg sid "$SID" '{session_id: $sid, hook_event_name: "PermissionRequest",
    tool_name: "mcp__acme-internal__deploy", tool_input: {}, permission_mode: "brandNewMode"}')
  run _run_hook "$PERMISSION_HOOK" "$input"
  [ "$status" -eq 0 ] || return 1

  await_events "permission.prompted" 1
  _events_of "permission.prompted" | jq -e \
    '.payload == {tool: "(mcp)", permission_mode: "(other)", suggested_rule: false}' >/dev/null
}

@test "a prompt the call then ran clears its pending line and infers nothing" {
  _run_hook "$PERMISSION_HOOK" "$(_permission_request)"
  _run_hook "$TOOL_HOOK" "$(_post_tool_use)"
  [ "$(_pending_lines)" -eq 0 ] || return 1

  _run_hook "$TURN_HOOK" "$(jq -cn --arg sid "$SID" '{session_id: $sid, hook_event_name: "UserPromptSubmit", prompt: "next"}')"
  await_events "session.prompt" 1
  await_events "permission.prompted" 1
  ! _events_of "permission.denied"
}

@test "the call that ran clears only its own prompt" {
  _run_hook "$PERMISSION_HOOK" "$(_permission_request Bash "ls")"
  _run_hook "$PERMISSION_HOOK" "$(_permission_request Bash "rm -rf build")"
  _run_hook "$TOOL_HOOK" "$(_post_tool_use PostToolUse Bash "ls")"
  [ "$(_pending_lines)" -eq 1 ]
}

@test "a prompt still pending at the next UserPromptSubmit becomes an unanswered rejection" {
  _run_hook "$PERMISSION_HOOK" "$(_permission_request)"
  _run_hook "$TURN_HOOK" "$(jq -cn --arg sid "$SID" '{session_id: $sid, hook_event_name: "UserPromptSubmit", prompt: "no, do it differently"}')"

  await_events "permission.denied" 1
  _events_of "permission.denied" | jq -e \
    '.payload == {tool: "Bash", outcome: "user_rejected", evidence: "unanswered"}' >/dev/null || return 1
  [ ! -s "$(friction_pending_file "$SID")" ]
}

@test "a prompt still pending at SessionEnd becomes an unanswered rejection" {
  _run_hook "$PERMISSION_HOOK" "$(_permission_request Write)"
  _run_hook "$END_HOOK" "$(jq -cn --arg sid "$SID" '{session_id: $sid, hook_event_name: "SessionEnd", reason: "other"}')"

  await_events "permission.denied" 1
  _events_of "permission.denied" | jq -e \
    '.payload == {tool: "Write", outcome: "user_rejected", evidence: "unanswered"}' >/dev/null
}

@test "PermissionDenied emits an auto_denied permission.denied" {
  local input
  input=$(jq -cn --arg sid "$SID" --arg cmd "$SECRET_COMMAND" '{session_id: $sid,
    hook_event_name: "PermissionDenied", tool_name: "Bash", tool_use_id: "toolu_2",
    tool_input: {command: $cmd}, reason: "classifier said no"}')
  run _run_hook "$PERMISSION_HOOK" "$input"
  [ "$status" -eq 0 ] || return 1

  await_events "permission.denied" 1
  _events_of "permission.denied" | jq -e \
    '.payload == {tool: "Bash", outcome: "auto_denied", evidence: "permission_denied_hook"}' >/dev/null
}

@test "Interrupt with reason permission_denied answers the pending prompt" {
  _run_hook "$PERMISSION_HOOK" "$(_permission_request Edit)"
  _run_hook "$PERMISSION_HOOK" "$(jq -cn --arg sid "$SID" '{session_id: $sid,
    hook_event_name: "Interrupt", source: "user", reason: "permission_denied", via: "terminal"}')"

  await_events "permission.denied" 1
  _events_of "permission.denied" | jq -e \
    '.payload == {tool: "Edit", outcome: "user_rejected", evidence: "interrupt_hook"}' >/dev/null || return 1
  [ "$(_pending_lines)" -eq 0 ] || return 1
  ! _events_of "session.interrupted"
}

@test "any other Interrupt emits a turn-scoped session.interrupted with enums mapped" {
  _run_hook "$PERMISSION_HOOK" "$(jq -cn --arg sid "$SID" '{session_id: $sid,
    hook_event_name: "Interrupt", source: "user", reason: "something_new", via: "ide"}')"

  await_events "session.interrupted" 1
  _events_of "session.interrupted" | jq -e \
    '.payload == {scope: "turn", source: "user", reason: "other", via: "other"}' >/dev/null
}

@test "an interrupted tool call emits a tool-scoped session.interrupted" {
  local input
  input=$(_post_tool_use PostToolUseFailure Bash | jq -c '. + {is_interrupt: true, error: "interrupted"}')
  run _run_hook "$TOOL_HOOK" "$input"
  [ "$status" -eq 0 ] || return 1

  await_events "session.interrupted" 1
  _events_of "session.interrupted" | jq -e '.payload == {scope: "tool", tool: "Bash"}' >/dev/null || return 1
  _events_of "tool.shell.exec" >/dev/null
}

@test "a failed call that was not interrupted emits no session.interrupted" {
  run _run_hook "$TOOL_HOOK" "$(_post_tool_use PostToolUseFailure Bash | jq -c '. + {error: "exit 1"}')"
  [ "$status" -eq 0 ] || return 1
  _events_of "tool.shell.exec" >/dev/null || return 1
  # The emit would be detached; give it the time a real one takes to land.
  sleep 1
  ! _events_of "session.interrupted"
}

@test "no tool input, command or MCP server name reaches the log or the pending file" {
  local mcp_input
  mcp_input=$(jq -cn --arg sid "$SID" '{session_id: $sid, hook_event_name: "PermissionRequest",
    tool_name: "mcp__acme-internal__deploy", tool_input: {target: "prod-secret-cluster"}}')
  _run_hook "$PERMISSION_HOOK" "$(_permission_request)"
  _run_hook "$PERMISSION_HOOK" "$mcp_input"
  await_events "permission.prompted" 2

  local pending
  pending=$(friction_pending_file "$SID")
  ! grep -q "secret-token-abc123\|prod-secret-cluster\|acme-internal" "$pending" || return 1

  _run_hook "$TURN_HOOK" "$(jq -cn --arg sid "$SID" '{session_id: $sid, hook_event_name: "UserPromptSubmit", prompt: "stop"}')"
  await_events "permission.denied" 2
  ! _events_of "permission\\." | grep -q "secret-token-abc123\|prod-secret-cluster\|acme-internal"
}

@test "hooks.json routes PermissionRequest, PermissionDenied and Interrupt to permission-tracker" {
  local event
  for event in PermissionRequest PermissionDenied Interrupt; do
    jq -e --arg e "$event" \
      '.hooks[$e][0].hooks[0].command | endswith("/scripts/hooks/permission-tracker.sh")' \
      "${REPO_ROOT}/hooks/hooks.json" >/dev/null || return 1
  done
}
