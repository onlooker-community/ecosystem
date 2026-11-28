#!/usr/bin/env bats
#
# reobserve: re-read a pending candidate's versions from its project and
# re-derive its scope, the way a fresh transform would. No model call. Only
# pending candidates; anything a person already acted on is left alone.

setup() {
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env
  PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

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
  git -C "$PROJECT_REPO" remote add origin git@github.com:org/lesson-reobserve.git
  PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
  [ -n "$PROJECT_KEY" ]
  LESSONS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/lessons"
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_config_load "$PROJECT_REPO"

  # Register the repo so Observe can find it, then commit a manifest that
  # pins vite before the candidates' observed_at.
  jq -n --arg k "$PROJECT_KEY" --arg r "$PROJECT_REPO" '{project_key: $k, repo_root: $r}' \
    > "${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/manifest.json"
  printf '%s' '{"name":"fixture","dependencies":{"vite":"5.4.21"}}' > "${PROJECT_REPO}/package.json"
  git -C "$PROJECT_REPO" add package.json
  local when
  when=$(relative_iso_days_ago 3)
  GIT_AUTHOR_DATE="$when" GIT_COMMITTER_DATE="$when" git -C "$PROJECT_REPO" commit -q -m pin
}

# A candidate as the transform wrote it before it read versions itself.
# $1 stack JSON, $2 scope JSON.
_candidate() {
  jq -cn --argjson stack "$1" --argjson scope "$2" --arg k "$PROJECT_KEY" --arg at "$(relative_iso_days_ago 0)" '{
    claim: "Vitest 4 cannot import vite/module-runner on Vite 5",
    rationale: "vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.",
    evidence: {
      artifact_ids: ["01KZ45MKAM734ZS7JK24D2DK0R"],
      session_ids: ["sess-1"],
      project_key: $k,
      observed_at: $at,
      resolution: "Pin vitest to 3.x until Vite 6 lands."
    },
    applies_to: {stack: $stack, topics: [], scope: $scope, file_patterns: [], task_kinds: []}
  }'
}

# Seed a pending proposal. $1 stack JSON, $2 scope JSON; prints the id.
_seed() {
  librarian_lesson_write_proposal "$PROJECT_KEY" "$(_candidate "$1" "$2")" "art-$RANDOM$RANDOM"
}

_file() { printf '%s/proposals/%s.json' "$LESSONS_DIR" "$1"; }

_set_status() {
  local f
  f=$(_file "$1")
  jq --arg s "$2" '.status = $s' "$f" > "${f}.tmp" && mv "${f}.tmp" "$f"
}

@test "a candidate proposed before versions were read becomes versioned" {
  id=$(_seed '["vite"]' '{"kind":"unscoped"}')
  run librarian_lesson_reobserve "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "versioned" ] || return 1
  jq -e '.candidate.applies_to.scope == {kind: "versioned", versions: {vite: ">=5.4.21 <6"}}
     and .candidate.evidence.observed_on.vite.source == "manifest"
     and .candidate.evidence.observed_on.vite.version == "5.4.21"
     and .candidate.evidence.unresolved == []' "$(_file "$id")"
}

@test "an entry Observe cannot read stays unresolved and is reported" {
  id=$(_seed '["vite","Sentry"]' '{"kind":"unscoped"}')
  run librarian_lesson_reobserve "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "versioned:unresolved" ] || return 1
  jq -e '.candidate.evidence.unresolved == ["Sentry"]' "$(_file "$id")"
}

@test "an empty stack reports no_stack" {
  id=$(_seed '[]' '{"kind":"unscoped"}')
  run librarian_lesson_reobserve "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "no_stack" ]
}

@test "a confirmed lesson is refused and its file is untouched" {
  id=$(_seed '["vite"]' '{"kind":"unscoped"}')
  _set_status "$id" confirmed
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_reobserve "$PROJECT_KEY" "$id"
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"confirmed"* ]] || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "a missing id is refused" {
  run librarian_lesson_reobserve "$PROJECT_KEY" "01NOSUCHLESSON"
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"not found"* ]]
}

@test "a model-written range Observe contradicts is replaced by the derived one" {
  id=$(_seed '["vite"]' '{"kind":"versioned","versions":{"vite":">=4 <5"}}')
  run librarian_lesson_reobserve "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.scope.versions == {vite: ">=5.4.21 <6"}' "$(_file "$id")"
}

@test "lessons reobserve --all walks pending candidates and leaves a passed one alone" {
  a=$(_seed '["vite"]' '{"kind":"unscoped"}')
  b=$(_seed '["vite","Sentry"]' '{"kind":"unscoped"}')
  c=$(_seed '[]' '{"kind":"unscoped"}')
  d=$(_seed '["vite"]' '{"kind":"unscoped"}')
  _set_status "$d" passed
  cp "$(_file "$d")" "${BATS_TEST_TMPDIR}/passed.json"

  run librarian_cli_lessons_reobserve --all "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"${a}  versioned"* ]] || return 1
  [[ "$output" == *"${b}  versioned:unresolved"* ]] || return 1
  [[ "$output" == *"${c}  no_stack"* ]] || return 1
  [[ "$output" != *"${d}"* ]] || return 1
  [[ "$output" == *"reobserved 3 pending candidates"* ]] || return 1
  cmp "${BATS_TEST_TMPDIR}/passed.json" "$(_file "$d")"
}

@test "lessons reobserve dispatches from librarian_cli" {
  id=$(_seed '["vite"]' '{"kind":"unscoped"}')
  cd "$PROJECT_REPO"
  run librarian_cli lessons reobserve "$id"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "${id}  versioned" ]
}
