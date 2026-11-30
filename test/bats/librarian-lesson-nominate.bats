#!/usr/bin/env bats
#
# nominate: a person puts a pending candidate before the attended jury. It
# asks for a visibility, settles each unresolved entry with a version the
# person reports or a move to topics, and derives the scope from what was
# observed. withdraw takes it back. Seeds are written directly; no Observe.

setup() {
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  source "${BATS_TEST_DIRNAME}/../helpers/librarian-lesson.bash"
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
  git -C "$PROJECT_REPO" remote add origin git@github.com:org/lesson-nominate.git
  PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
  [ -n "$PROJECT_KEY" ]
  LESSONS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/lessons"
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_config_load "$PROJECT_REPO"
  ERR="${BATS_TEST_TMPDIR}/err"
}

# A candidate as Observe leaves it. $1 stack, $2 observed_on, $3 unresolved,
# $4 scope (all JSON).
_candidate() {
  jq -cn --argjson stack "$1" --argjson obs "$2" --argjson unres "$3" \
    --argjson scope "$4" --arg k "$PROJECT_KEY" '{
    claim: "Vitest 4 cannot import vite/module-runner on Vite 5",
    rationale: "vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.",
    evidence: {
      artifact_ids: ["01KZ45MKAM734ZS7JK24D2DK0R"],
      session_ids: ["sess-1"],
      project_key: $k,
      observed_at: "2026-08-03T15:59:48Z",
      resolution: "Pin vitest to 3.x until Vite 6 lands.",
      observed_on: $obs,
      unresolved: $unres
    },
    applies_to: {stack: $stack, topics: [], scope: $scope, file_patterns: [], task_kinds: []}
  }'
}

_VITE='{"vite":{"version":"5.4.21","source":"manifest","basis":"head"}}'
_VITE_SCOPE='{"kind":"versioned","versions":{"vite":">=5.4.21 <6"}}'

# Seed a pending proposal; prints the id.
_seed() {
  librarian_lesson_write_proposal "$PROJECT_KEY" "$(_candidate "$1" "$2" "$3" "$4")" "art-$RANDOM$RANDOM"
}

# vite observed, Sentry left unresolved.
_seed_sentry() {
  _seed '["vite","Sentry"]' "$_VITE" '["Sentry"]' "$_VITE_SCOPE"
}

# vite and Bash both observed; Bash is the shell the session ran in, not a
# tool the claim depends on.
_BASH_OBS='{"vite":{"version":"5.4.21","source":"manifest","basis":"head"},"Bash":{"version":"5.2.37","source":"manifest","basis":"head"}}'
_seed_bash() {
  _seed '["vite","Bash"]' "$_BASH_OBS" '[]' \
    '{"kind":"versioned","versions":{"vite":">=5.4.21 <6","Bash":">=5.2.37 <6"}}'
}

_file() { printf '%s/proposals/%s.json' "$LESSONS_DIR" "$1"; }

@test "nominate confirms a versioned candidate with nothing unresolved, unchanged" {
  id=$(_seed '["vite"]' "$_VITE" '[]' "$_VITE_SCOPE")
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.status == "confirmed" and .visibility == "org" and .asserted_by == "human"
     and (has("candidate_before_confirm") | not)
     and .candidate.applies_to.scope == {kind: "versioned", versions: {vite: ">=5.4.21 <6"}}' "$(_file "$id")"
}

@test "nominate refuses an unresolved entry and names every way out" {
  id=$(_seed_sentry)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Sentry" "$ERR" || return 1
  grep -qF -e "--version" "$ERR" || return 1
  grep -qF -e "--topic" "$ERR" || return 1
  grep -qF -e "--drop" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "a person's version is recorded as source person and scopes the entry" {
  id=$(_seed_sentry)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Sentry":"8.1.0"}' '[]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.evidence.observed_on.Sentry == {version: "8.1.0", source: "person", basis: "machine"}
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.scope.versions.Sentry == ">=8.1.0 <9"
     and .candidate.applies_to.scope.versions.vite == ">=5.4.21 <6"
     and (.confirm_edits.fields | index("observed_on") != null)' "$(_file "$id")"
}

@test "moving an unresolved entry to topics leaves the scope on the rest" {
  id=$(_seed_sentry)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '["Sentry"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and (.candidate.applies_to.topics | index("Sentry") != null)
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.scope == {kind: "versioned", versions: {vite: ">=5.4.21 <6"}}
     and (.confirm_edits.fields | index("stack") != null)' "$(_file "$id")"
}

@test "moving the only entry to topics leaves a no_stack lesson" {
  id=$(_seed '["CSS"]' '{}' '["CSS"]' '{"kind":"unscoped"}')
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" private '{}' '["CSS"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == []
     and .candidate.applies_to.scope == {kind: "no_stack"}
     and (.candidate.applies_to.topics | index("CSS") != null)' "$(_file "$id")"
}

@test "a version for an entry Observe already read is refused, file untouched" {
  id=$(_seed '["vite"]' "$_VITE" '[]' "$_VITE_SCOPE")
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"vite":"9.0.0"}' '[]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "read by Observe" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "a version or topic for an entry outside the stack is refused" {
  id=$(_seed_sentry)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Nope":"1.0.0"}' '[]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Nope is not in the stack" "$ERR" || return 1
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '["Nope"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Nope is not in the stack" "$ERR"
}

@test "a date version gives no range, so nominate refuses and points at topics" {
  id=$(_seed '["workers"]' '{}' '["workers"]' '{"kind":"unscoped"}')
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"workers":"2024-09-23"}' '[]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "non-semver" "$ERR" || return 1
  grep -qF -e "--topic" "$ERR" || return 1
  grep -qF -e "--drop" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "a candidate that was never observed is sent to reobserve" {
  id=$(_seed '["vite"]' '{}' '[]' '{"kind":"unscoped"}')
  jq 'del(.candidate.evidence.observed_on, .candidate.evidence.unresolved)' "$(_file "$id")" > "${BATS_TEST_TMPDIR}/n.json"
  mv "${BATS_TEST_TMPDIR}/n.json" "$(_file "$id")"
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "lessons reobserve" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "nominate edits the claim, and withdraw restores the stored candidate and holds it" {
  id=$(_seed_sentry)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '["Sentry"]' "A better claim"
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.claim == "A better claim"
     and (.confirm_edits.fields | index("claim") != null)' "$(_file "$id")" || return 1
  run librarian_lesson_unconfirm "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  jq -e '.status == "pending" and .auto_hold.by == "withdraw"' "$(_file "$id")" || return 1
  [ "$(jq -S '.candidate' "$(_file "$id")")" = "$(jq -S '.candidate' "${BATS_TEST_TMPDIR}/before.json")" ]
}

@test "lessons nominate parses repeated --version and --topic flags" {
  id=$(_seed '["a","b","c"]' '{}' '["a","b","c"]' '{"kind":"unscoped"}')
  run librarian_cli_lessons_nominate "$id" org --version a=1.0.0 --version b=2.0.0 --topic c "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"Nominated ${id} at org visibility."* ]] || return 1
  jq -e '.candidate.evidence.observed_on.a.version == "1.0.0"
     and .candidate.evidence.observed_on.b.version == "2.0.0"
     and .candidate.applies_to.stack == ["a","b"]
     and .candidate.applies_to.topics == ["c"]' "$(_file "$id")"
}

@test "lessons nominate refuses a malformed, blank or unknown flag" {
  id=$(_seed_sentry)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_cli_lessons_nominate "$id" org --version Sentry "$PROJECT_REPO"
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"ENTRY=VERSION"* ]] || return 1
  run librarian_cli_lessons_nominate "$id" org --version Sentry= "$PROJECT_REPO"
  [ "$status" -eq 1 ] || return 1
  run librarian_cli_lessons_nominate "$id" org --bogus x "$PROJECT_REPO"
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"unknown option: --bogus"* ]] || return 1
  run librarian_cli_lessons_nominate "$id" org --claim "  " "$PROJECT_REPO"
  [ "$status" -eq 1 ] || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "lessons withdraw takes a nomination back, and says so for a pending one" {
  id=$(_seed '["vite"]' "$_VITE" '[]' "$_VITE_SCOPE")
  run librarian_cli_lessons_nominate "$id" org "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  run librarian_cli_lessons_withdraw "$id" "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"Withdrew ${id}; it is pending again."* ]] || return 1
  run librarian_cli_lessons_withdraw "$id" "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"was already pending; nothing to withdraw."* ]]
}

@test "lessons confirm is gone" {
  cd "$PROJECT_REPO"
  run librarian_cli lessons confirm abc org
  [ "$status" -eq 2 ] || return 1
  [ "$output" = "unknown lessons action: confirm" ]
}

@test "lessons status reports nominated, not confirmed" {
  run librarian_cli lessons status "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"nominated: 0"* ]] || return 1
  [[ "$output" != *"confirmed:"* ]]
}

@test "lessons show says which version a person supplied, and list --nominated finds it" {
  id=$(_seed_sentry)
  run librarian_cli_lessons_nominate "$id" org --version Sentry=8.1.0 "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  run librarian_cli lessons show "$id" "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"supplied:    Sentry 8.1.0, by a person"* ]] || return 1
  [[ "$output" == *"edited:      observed_on, by a person at nominate"* ]] || return 1
  run librarian_cli lessons list --nominated "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"$id"* ]]
}

@test "nominate refuses a lesson the unattended path already confirmed, and says to withdraw" {
  id=$(_seed '["vite"]' "$_VITE" '[]' "$_VITE_SCOPE")
  seed_confirmed_lesson "$PROJECT_KEY" "$id" org model || return 1
  jq -e '.status == "confirmed" and .asserted_by == "model"' "$(_file "$id")" || return 1
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]'
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"withdraw"* ]] || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "a version for an entry that was never unresolved is refused" {
  id=$(_seed '["vite","Other"]' '{"vite":{"version":"5.4.21","source":"manifest","basis":"head"},"Other":{"version":"1.2.0","source":"lockfile","basis":"head"}}' '[]' "$_VITE_SCOPE")
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Other":"2.0.0"}' '[]'
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"read by Observe"* ]] || return 1
  id=$(_seed '["vite","Gap"]' "$_VITE" '[]' "$_VITE_SCOPE")
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Gap":"2.0.0"}' '[]'
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"no unresolved version to supply"* ]]
}

@test "a stack entry in neither observed_on nor unresolved blocks nomination" {
  id=$(_seed '["vite","Gap"]' "$_VITE" '[]' "$_VITE_SCOPE")
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]'
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"Gap"* ]]
}

@test "repeating a person's version says a person supplied it, not Observe" {
  id=$(_seed_sentry)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Sentry":"8.1.0"}' '[]'
  [ "$status" -eq 0 ] || return 1
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Sentry":"8.1.0"}' '[]'
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"already supplied by a person"* ]] || return 1
  [[ "$output" != *"read by Observe"* ]]
}

@test "--drop removes an observed entry everywhere and does not make it a topic" {
  id=$(_seed_bash)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Bash"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and .candidate.applies_to.topics == []
     and (.candidate.evidence.observed_on | has("Bash") | not)
     and .candidate.evidence.observed_on.vite.version == "5.4.21"
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.scope == {kind: "versioned", versions: {vite: ">=5.4.21 <6"}}
     and (.confirm_edits.fields | index("stack") != null)
     and (.confirm_edits.fields | index("observed_on") != null)' "$(_file "$id")"
}

@test "--drop settles an unresolved entry without touching observed_on" {
  id=$(_seed_sentry)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Sentry"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.topics == []
     and (.confirm_edits.fields | index("stack") != null)
     and (.confirm_edits.fields | index("observed_on") == null)' "$(_file "$id")"
}

@test "dropping the only entry leaves a no_stack lesson" {
  id=$(_seed '["Bash"]' '{"Bash":{"version":"5.2.37","source":"manifest","basis":"head"}}' '[]' \
    '{"kind":"versioned","versions":{"Bash":">=5.2.37 <6"}}')
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" private '{}' '[]' "" "" '["Bash"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == []
     and .candidate.applies_to.topics == []
     and .candidate.applies_to.scope == {kind: "no_stack"}' "$(_file "$id")"
}

@test "--drop of an entry outside the stack is refused, file untouched" {
  id=$(_seed_bash)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Nope"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Nope is not in the stack" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "--drop with --topic or --version on the same entry is refused" {
  id=$(_seed_sentry)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '["Sentry"]' "" "" '["Sentry"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Sentry cannot both be dropped and move to topics" "$ERR" || return 1
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Sentry":"8.1.0"}' '[]' "" "" '["Sentry"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Sentry cannot both get a version and be dropped" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "withdraw after --drop restores the dropped entry exactly" {
  id=$(_seed_bash)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Bash"]'
  [ "$status" -eq 0 ] || return 1
  run librarian_lesson_unconfirm "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  [ "$(jq -S '.candidate' "$(_file "$id")")" = "$(jq -S '.candidate' "${BATS_TEST_TMPDIR}/before.json")" ]
}

@test "lessons nominate parses repeated --drop flags and refuses a bare one" {
  id=$(_seed '["vite","Bash","tribunal"]' \
    '{"vite":{"version":"5.4.21","source":"manifest","basis":"head"},"Bash":{"version":"5.2.37","source":"manifest","basis":"head"}}' \
    '["tribunal"]' '{"kind":"unscoped"}')
  run librarian_cli_lessons_nominate "$id" org --drop Bash "$PROJECT_REPO"
  # tribunal is still unresolved, so this one is refused...
  [ "$status" -eq 1 ] || return 1
  run librarian_cli_lessons_nominate "$id" org --drop Bash --drop tribunal "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"Nominated ${id} at org visibility."* ]] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and .candidate.applies_to.topics == []' "$(_file "$id")" || return 1
  run librarian_cli_lessons_nominate "$id" org --drop
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"--drop takes an entry"* ]]
}
