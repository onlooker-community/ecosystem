#!/usr/bin/env bats
#
# keep-local: a person decides a pending candidate is useful but not portable.
# Its claim becomes an accepted typed memory in this project and the candidate
# is retired, so local knowledge reaches memory instead of being passed. No
# model call: the person picks the type. Seeds are written directly.

setup() {
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env
  PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"

  for lib in onlooker-project-key librarian-ulid librarian-storage \
    librarian-lesson-storage librarian-lesson-validate librarian-config \
    librarian-lesson-observe librarian-lesson-scope librarian-lesson-review \
    librarian-emit librarian-cli; do
    # shellcheck disable=SC1091
    source "${PLUGIN_ROOT}/scripts/lib/${lib}.sh"
  done

  PROJECT_REPO="${BATS_TEST_TMPDIR}/repo"
  mkdir -p "$PROJECT_REPO"
  git -C "$PROJECT_REPO" init -q
  git -C "$PROJECT_REPO" config user.email t@example.com
  git -C "$PROJECT_REPO" config user.name "Test"
  git -C "$PROJECT_REPO" remote add origin git@github.com:org/lesson-keep-local.git
  PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
  [ -n "$PROJECT_KEY" ]
  LESSONS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/lessons"
  PROPOSALS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/proposals"
  librarian_storage_init "$PROJECT_KEY"
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_config_load "$PROJECT_REPO"

  ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
  export ONLOOKER_EVENTS_LOG

  # Where librarian_cli_accept writes typed memory: Claude Code's encoding of
  # the project path, which replaces both separators and dots.
  ABS_CWD=$(cd "$PROJECT_REPO" && pwd -P)
  ENCODED=$(printf '%s' "$ABS_CWD" | sed -E 's#[/.]#-#g')
  MEM_DIR="${TEST_HOME}/.claude/projects/${ENCODED}/memory"
  ERR="${BATS_TEST_TMPDIR}/err"
}

_CLAIM='Export CLAUDE_SESSION_ID in skill Setup blocks.'
_RATIONALE='The Bash tool does not inherit it.'

# A pending lesson; prints the id.
_seed() {
  local candidate
  candidate=$(jq -cn --arg k "$PROJECT_KEY" --arg c "$_CLAIM" --arg r "$_RATIONALE" '{
    claim: $c, rationale: $r,
    evidence: {artifact_ids: ["01KZ45MKAM734ZS7JK24D2DK0R"], session_ids: ["sess-1"],
               project_key: $k, observed_at: "2026-08-03T15:59:48Z",
               resolution: "Export it in Setup."},
    applies_to: {stack: [], topics: [], scope: {kind: "unscoped"}, file_patterns: [], task_kinds: []}
  }')
  librarian_lesson_write_proposal "$PROJECT_KEY" "$candidate" "art-$RANDOM$RANDOM"
}

_file() { printf '%s/proposals/%s.json' "$LESSONS_DIR" "$1"; }

_kept_events() {
  [ -f "$ONLOOKER_EVENTS_LOG" ] || { printf 0; return 0; }
  grep -c '"event_type":"librarian.lesson.kept_local"' "$ONLOOKER_EVENTS_LOG" || true
}

@test "keep-local writes the claim as an accepted project memory and retires the lesson" {
  id=$(_seed)
  run librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO"
  [ "$status" -eq 0 ]
  fname="project_export_claude_session_id_in_skill_setup_blocks.md"
  [ "$output" = "Kept ${id} local as project memory ${fname}." ]

  [ -f "${MEM_DIR}/${fname}" ]
  grep -q '^type: project$' "${MEM_DIR}/${fname}" || return 1
  body=$(tail -n 3 "${MEM_DIR}/${fname}")
  [ "$body" = "$(printf '%s\n\n**Why:** %s' "$_CLAIM" "$_RATIONALE")" ]
  grep -q "$fname" "${MEM_DIR}/MEMORY.md" || return 1

  [ "$(jq -r .status "$(_file "$id")")" = "kept_local" ]
  [ -n "$(jq -r '.kept_local_at // empty' "$(_file "$id")")" ]
  pid=$(jq -r .memory_proposal_id "$(_file "$id")")
  [ -n "$pid" ]
  [ "$(jq -r .status "${PROPOSALS_DIR}/${pid}.json")" = "accepted" ]

  [ "$(_kept_events)" -eq 1 ]
  jq -e -s 'map(select(.event_type == "librarian.lesson.kept_local")) | .[0].payload
    | .memory_type == "project" and .lesson_id == "'"$id"'" and .proposal_id == "'"$pid"'"' \
    "$ONLOOKER_EVENTS_LOG" >/dev/null
}

@test "keep-local takes the type and a title that names the file" {
  id=$(_seed)
  run librarian_cli_lessons_keep_local "$id" feedback --title "Skill setup exports the session id" "$PROJECT_REPO"
  [ "$status" -eq 0 ]
  fname="feedback_skill_setup_exports_the_session_id.md"
  [ "$output" = "Kept ${id} local as feedback memory ${fname}." ]
  [ -f "${MEM_DIR}/${fname}" ]
  grep -q '^type: feedback$' "${MEM_DIR}/${fname}" || return 1
}

@test "keep-local refuses an unknown memory type and writes nothing" {
  id=$(_seed)
  run librarian_cli_lessons_keep_local "$id" lesson "$PROJECT_REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"user, feedback, project, reference"* ]] || return 1
  [ -z "$(ls "$PROPOSALS_DIR" 2>/dev/null)" ]
  [ ! -d "$MEM_DIR" ]
  [ "$(jq -r .status "$(_file "$id")")" = "pending" ]
  [ "$(_kept_events)" -eq 0 ]
}

@test "keep-local refuses a filename that already exists and leaves it alone" {
  id=$(_seed)
  fname="project_export_claude_session_id_in_skill_setup_blocks.md"
  mkdir -p "$MEM_DIR"
  printf 'precious\n' >"${MEM_DIR}/${fname}"
  run librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists"* ]] || return 1
  [[ "$output" == *"--title"* ]] || return 1
  [ "$(cat "${MEM_DIR}/${fname}")" = "precious" ]
  [ "$(jq -r .status "$(_file "$id")")" = "pending" ]
  [ "$(_kept_events)" -eq 0 ]
}

@test "keep-local refuses a nominated lesson and says to withdraw first" {
  id=$(_seed)
  jq '.status = "confirmed"' "$(_file "$id")" >"${BATS_TEST_TMPDIR}/c" && mv "${BATS_TEST_TMPDIR}/c" "$(_file "$id")"
  run librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"withdraw"* ]] || return 1
  [ ! -d "$MEM_DIR" ]
}

@test "keep-local refuses a lesson that was passed on" {
  id=$(_seed)
  librarian_lesson_pass "$PROJECT_KEY" "$id" "nope"
  run librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"passed"* ]] || return 1
  [ ! -d "$MEM_DIR" ]
}

@test "a kept-local lesson is terminal for pass, defer, nominate, withdraw and reobserve" {
  id=$(_seed)
  librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO" >/dev/null
  run librarian_cli_lessons_pass "$id" "" "$PROJECT_REPO"
  [ "$status" -eq 1 ] || { echo "pass returned $status: $output" >&2; return 1; }
  [[ "$output" == *"kept local"* ]] || { echo "pass: $output" >&2; return 1; }
  for verb in defer withdraw reobserve; do
    run "librarian_cli_lessons_${verb}" "$id" "$PROJECT_REPO"
    [ "$status" -eq 1 ] || { echo "$verb returned $status: $output" >&2; return 1; }
    [[ "$output" == *"kept local"* ]] || { echo "$verb: $output" >&2; return 1; }
  done
  run librarian_cli_lessons_nominate "$id" private "$PROJECT_REPO"
  [ "$status" -eq 1 ] || { echo "nominate returned $status: $output" >&2; return 1; }
  [[ "$output" == *"kept local"* ]] || { echo "nominate: $output" >&2; return 1; }
  [ "$(jq -r .status "$(_file "$id")")" = "kept_local" ]
}

@test "a kept-local lesson no longer appears in lessons list" {
  id=$(_seed)
  librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO" >/dev/null
  run librarian_cli_lessons_list "$PROJECT_REPO"
  [[ "$output" != *"$id"* ]] || return 1
}

@test "a kept-local lesson's artifact still reads as seen" {
  id=$(_seed)
  librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO" >/dev/null
  librarian_lesson_seen "$PROJECT_KEY" "$(jq -r .artifact_id "$(_file "$id")")"
}

@test "lessons status counts kept local lessons" {
  id=$(_seed)
  librarian_cli_lessons_keep_local "$id" "$PROJECT_REPO" >/dev/null
  run librarian_cli_lessons_status "$PROJECT_REPO"
  [[ "$output" == *"kept local: 1"* ]] || return 1
}
