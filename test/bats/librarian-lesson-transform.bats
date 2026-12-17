#!/usr/bin/env bats
#
# Pure validation rules for the lesson transform. No I/O, no CLI, no project
# key — these are the rules every candidate must satisfy before it is written.

setup() {
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env
  PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-validate.sh"
}

_artifact() {
  jq -cn --arg s "$1" --arg d "$2" '{summary: $s, detail: $d}'
}

@test "valid_range accepts the four comparator forms and a two-sided range" {
  for r in "<6" "<=6" "=6" ">4" ">=4" ">=4 <6"; do
    run librarian_lesson_valid_range "$r"
    [ "$status" -eq 0 ]
  done
}

@test "valid_range rejects npm-style ranges a model reaches for by default" {
  for r in "^5.4.21" "~5" "5.x" "5.4.21" "" "latest"; do
    run librarian_lesson_valid_range "$r"
    [ "$status" -eq 1 ]
  done
}

@test "valid_range rejects unbounded lower bounds that would never expire" {
  for r in ">=0" ">=0.0" ">=0.0.0" ">0"; do
    run librarian_lesson_valid_range "$r"
    [ "$status" -eq 1 ]
  done
}

@test "valid_range rejects a string with an embedded newline containing a valid line" {
  # grep's ^/$ anchor to line boundaries, not string boundaries; a naive
  # grep-based check would let a compound string like this slip through
  # because its second line ("<6") is independently valid.
  run librarian_lesson_valid_range "$(printf '>=999\n<6')"
  [ "$status" -eq 1 ]
}

_candidate() {
  jq -cn --argjson versions "$1" --argjson stack "$2" '{
    claim: "Vitest 4 cannot import vite/module-runner on Vite 5",
    rationale: "vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.",
    evidence: {
      artifact_ids: ["01KZ45MKAM734ZS7JK24D2DK0R"],
      session_ids: ["sess-1"],
      project_key: "6a7678979e31",
      observed_at: "2026-08-03T15:59:48Z",
      resolution: "Pin vitest to 3.x until Vite 6 lands."
    },
    applies_to: {
      stack: $stack,
      scope: {kind: "versioned", versions: $versions},
      file_patterns: [],
      task_kinds: []
    }
  }'
}

@test "validate_candidate accepts a well-formed versioned candidate" {
  run librarian_lesson_validate_candidate \
    "$(_candidate '{"vite":"<6","vitest":">=4"}' '["vite","vitest"]')"
  [ "$status" -eq 0 ]
}

@test "validate_candidate accepts a candidate that names no session" {
  run librarian_lesson_validate_candidate \
    "$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c '.evidence.session_ids = []')"
  [ "$status" -eq 0 ]
}

@test "validate_candidate rejects an empty session id" {
  run librarian_lesson_validate_candidate \
    "$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c '.evidence.session_ids = [""]')"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects a versions key absent from stack" {
  run librarian_lesson_validate_candidate \
    "$(_candidate '{"vite":"<6","vitest":">=4"}' '["vite"]')"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects an invalid range inside an otherwise valid candidate" {
  run librarian_lesson_validate_candidate \
    "$(_candidate '{"vite":"^5.4.21"}' '["vite"]')"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects an empty versions object" {
  run librarian_lesson_validate_candidate "$(_candidate '{}' '["vite"]')"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects a missing resolution" {
  candidate=$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c 'del(.evidence.resolution)')
  run librarian_lesson_validate_candidate "$candidate"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects an empty resolution" {
  candidate=$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c '.evidence.resolution = ""')
  run librarian_lesson_validate_candidate "$candidate"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects version_independent even when well-formed" {
  candidate=$(_candidate '{"vite":"<6"}' '["vite"]' \
    | jq -c '.applies_to.scope = {kind: "version_independent", justification: "git behavior is stable"}')
  run librarian_lesson_validate_candidate "$candidate"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects an empty-string range" {
  run librarian_lesson_validate_candidate \
    "$(_candidate '{"vite":""}' '["vite"]')"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects a versions value with an embedded newline" {
  # A single value like ">=999\n<6" must not be split by a newline-delimited
  # read into two lines that each pass individually.
  local newline_range
  newline_range=$(printf '>=999\n<6')
  run librarian_lesson_validate_candidate \
    "$(_candidate "$(jq -cn --arg v "$newline_range" '{vite: $v}')" '["vite"]')"
  [ "$status" -eq 1 ]
}

_no_stack_candidate() {
  jq -cn '{
    claim: "Name a test for what it asserts",
    rationale: "A reader trusts the name before the body.",
    evidence: {
      artifact_ids: ["01KZ45MKAM734ZS7JK24D2DK0R"], session_ids: ["sess-1"],
      project_key: "6a7678979e31", observed_at: "2026-08-03T15:59:48Z",
      resolution: "Renamed the tests.", observed_on: {}, unresolved: []
    },
    applies_to: {stack: [], scope: {kind: "no_stack"}, file_patterns: [],
      task_kinds: [], topics: ["testing"]}
  }'
}

@test "validate_candidate accepts a no_stack candidate with topics" {
  run librarian_lesson_validate_candidate "$(_no_stack_candidate)"
  [ "$status" -eq 0 ]
}

@test "validate_confirmed accepts a no_stack candidate" {
  run librarian_lesson_validate_confirmed "$(_no_stack_candidate)"
  [ "$status" -eq 0 ]
}

@test "validate_candidate rejects no_stack carrying a stack entry" {
  run librarian_lesson_validate_candidate "$(_no_stack_candidate | jq -c '.applies_to.stack = ["vite"]')"
  [ "$status" -eq 1 ]
}

@test "validate_candidate rejects an observed key that is not in stack" {
  run librarian_lesson_validate_candidate "$(_no_stack_candidate \
    | jq -c '.evidence.observed_on = {vite: {version: "5.4.21", source: "lockfile", basis: "head"}}')"
  [ "$status" -eq 1 ]
}

# ----------------------------------------------------------------------------
# Storage: the lessons/ subtree, proposal writes, the declined ledger, and
# artifact-keyed idempotency.
# ----------------------------------------------------------------------------

_storage_setup() {
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-ulid.sh"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-storage.sh"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-storage.sh"

  PROJECT_REPO="${BATS_TEST_TMPDIR}/repo"
  mkdir -p "$PROJECT_REPO"
  git -C "$PROJECT_REPO" init -q
  git -C "$PROJECT_REPO" config user.email t@example.com
  git -C "$PROJECT_REPO" config user.name "Test"
  git -C "$PROJECT_REPO" remote add origin git@github.com:org/lesson-fixture.git
  PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
  [ -n "$PROJECT_KEY" ]
  LESSONS_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/lessons"
}

@test "storage_init creates the proposals and approved directories" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  [ -d "${LESSONS_DIR}/proposals" ]
  [ -d "${LESSONS_DIR}/approved" ]
}

@test "write_proposal lands a ULID-keyed file carrying its artifact_id" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  candidate=$(jq -cn '{claim: "c", rationale: "r"}')
  id=$(librarian_lesson_write_proposal "$PROJECT_KEY" "$candidate" "01KZ45MKAM734ZS7JK24D2DK0R")
  [ -n "$id" ]
  [ -f "${LESSONS_DIR}/proposals/${id}.json" ]
  jq -e '.artifact_id == "01KZ45MKAM734ZS7JK24D2DK0R" and .candidate.claim == "c"' \
    "${LESSONS_DIR}/proposals/${id}.json"
}

@test "append_declined writes one JSONL line per decline" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R" "no_resolution"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZEAF9EY4C6TTR0V7YFN9VYJ" "no_versions"
  [ "$(wc -l < "${LESSONS_DIR}/declined.jsonl")" -eq 2 ]
  head -n 1 "${LESSONS_DIR}/declined.jsonl" \
    | jq -e '.artifact_id == "01KZ45MKAM734ZS7JK24D2DK0R" and .reason == "no_resolution"'
}

@test "seen reports a fresh artifact as new" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R"
  [ "$status" -eq 1 ]
}

@test "seen finds an artifact recorded in declined.jsonl" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R" "no_resolution"
  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R"
  [ "$status" -eq 0 ]
}

@test "seen finds an artifact already sitting in proposals" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_lesson_write_proposal "$PROJECT_KEY" "$(jq -cn '{claim: "c"}')" "01KZ45MKAM734ZS7JK24D2DK0R"
  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R"
  [ "$status" -eq 0 ]
}

@test "seen ignores the approved pool, which cannot identify an artifact" {
  # This replaces a test that wrote {artifact_id: ...} into approved/ and
  # asserted seen found it. That shape is unreachable — a pool entry is
  # ZLesson, a strictObject with no artifact_id — so the old test fed the scan
  # a file promote could never produce and reported coverage for a branch that
  # never matched anything real. It was the reason the dead scan survived.
  #
  # ecosystem-d0m settled this: proposals/ is the sole dedup source. The
  # end-to-end tripwire lives in librarian-lesson-promote.bats, against a real
  # promoted entry; this one pins that a pool-shaped file is simply not
  # consulted.
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  jq -n '{id: "01KZ45MKGQ7QZWMABQ4H12SHSV", schema_version: 2, claim: "c",
          rationale: "r", evidence: [], applies_to: [], visibility: "public",
          consensus: {judges: 2, agreed: 2, decided_at: "2026-01-01T00:00:00Z"},
          status: "active", superseded_by: null, source: "s",
          author_key: "k", promoted_at: "2026-01-01T00:00:00Z"}' \
    > "${LESSONS_DIR}/approved/01KZ45MKGQ7QZWMABQ4H12SHSV.json"
  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R"
  [ "$status" -eq 1 ]
}

@test "seen still finds a declined artifact when declined.jsonl has a truncated trailing line" {
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R" "no_resolution"
  # Simulate a process killed mid-append: a trailing line that never closed.
  printf '{"artifact_id":"01KZEAF9EY4C6TTR0V7YFN9VYJ","reason":"trunc' \
    >> "${LESSONS_DIR}/declined.jsonl"
  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R"
  [ "$status" -eq 0 ]
}

@test "seen does not poison its scan on a valid-JSON non-object ledger line" {
  # fromjson? only guards the *parse* — a line that is valid JSON but not an
  # object (a bare 123) parses cleanly, then errors on `.artifact_id`
  # indexing, which aborts the whole jq invocation unless `objects` filters
  # it out first. That failure mode reads every previously-declined artifact
  # as unseen, so both directions matter here: a real decline must still be
  # found despite the poison line, and a genuinely new artifact must not be
  # swept up as a false match by whatever mechanism tolerates that line.
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R" "no_resolution"
  printf '123\n' >> "${LESSONS_DIR}/declined.jsonl"

  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R"
  [ "$status" -eq 0 ]

  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKGQ7QZWMABQ4H12SHSV"
  [ "$status" -eq 1 ]
}

@test "seen reports a genuinely absent artifact as new, not merely 'the ledger has entries'" {
  # This is deliberately NOT just "seen returns 1 for an absent id with a
  # truncated line present" — that formulation cannot discriminate a correct
  # implementation from a broken one. Whether the truncated line makes jq
  # error out entirely or jq completes and simply finds no match, the
  # calling code treats both as "not found" and falls through to the same
  # answer either way, so a standalone not-found assertion there passes
  # regardless of which code path produced it.
  #
  # What a not-found assertion CAN catch is a false-positive implementation:
  # one that treats "the ledger is non-empty" or "contains any well-formed
  # entry" as "seen", instead of checking whether an entry actually matches
  # this artifact_id. The ledger below carries two genuine, well-formed,
  # non-matching declines plus the same truncated trailing line, so the only
  # way this test fails is a false match.
  _storage_setup
  librarian_lesson_storage_init "$PROJECT_KEY"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R" "no_resolution"
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZEAF9EY4C6TTR0V7YFN9VYJ" "no_versions"
  printf '{"artifact_id":"01KZ45MKS84KPZQNWC02Z8FE0K","reason":"trunc' \
    >> "${LESSONS_DIR}/declined.jsonl"
  run librarian_lesson_seen "$PROJECT_KEY" "01KZ45MKGQ7QZWMABQ4H12SHSV"
  [ "$status" -eq 1 ]
}

# ----------------------------------------------------------------------------
# Transform: prompt building, the `claude -p` call, and orchestration. A
# stubbed `claude` on PATH stands in for the model.
# ----------------------------------------------------------------------------

_transform_setup() {
  _storage_setup
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-validate.sh"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-config.sh"
  librarian_config_load "$PROJECT_REPO"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-observe.sh"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-scope.sh"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-transform.sh"
  librarian_lesson_storage_init "$PROJECT_KEY"

  STUB_BIN="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$STUB_BIN"
  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
prompt=$(cat)
# The CLASSIFIER prompt is answered first, before any lesson branch. Since
# ecosystem-449.72 both stages run in the same worker against the same stub,
# and the classifier runs first — so a fixture whose detail contains
# "module-runner" would otherwise be handed lesson-shaped JSON for its
# classifier call, fail validation, and count as an unanswered call. Zero
# answered calls is how the worker recognizes an unreachable classifier, and it
# stops there rather than reaching stage 5 at all.
#
# Real claude serves both stages or neither, so answering only one is a shape
# no production run takes.
if [[ "$prompt" == *"classifying a session artifact"* ]]; then
  printf '%s' '{"type":"project","title":"Pin vitest until Vite 6","body":"Vitest 4 cannot import vite/module-runner on Vite 5.\n\n**Why:** vite/module-runner ships in Vite 6.\n**How to apply:** Pin vitest to 3.x until Vite 6 lands.","confidence":0.88}'
# Stub-selector markers are checked before the generic "module-runner"
# content match: several fixtures embed real vitest/vite prose (which
# contains "module-runner") alongside their marker, and the marker names
# the intended stub behavior.
elif [[ "$prompt" == *"no-resolution-stub"* ]]; then
  printf '%s' '{"eligible":false,"reason":"no_resolution"}'
elif [[ "$prompt" == *"no-versions-stub"* ]]; then
  printf '%s' '{"eligible":false,"reason":"no_versions"}'
elif [[ "$prompt" == *"release-please-stub"* ]]; then
  printf '%s' '{"claim":"A bare Release-As footer bumps every component","rationale":"release-please applies an unscoped footer to the whole manifest.","evidence":{"resolution":"Scope the bump in the manifest instead."},"applies_to":{"stack":["release-please"],"topics":["release management"],"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"no-stack-stub"* ]]; then
  printf '%s' '{"claim":"Name tests for what they assert","rationale":"A name that states the assertion tells a reader what broke.","evidence":{"resolution":"Rename the test after its assertion."},"applies_to":{"stack":[],"topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"stack-missing-stub"* ]]; then
  printf '%s' '{"claim":"c","rationale":"r","evidence":{"resolution":"fix"},"applies_to":{"topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"stack-string-stub"* ]]; then
  printf '%s' '{"claim":"c","rationale":"r","evidence":{"resolution":"fix"},"applies_to":{"stack":"vite","topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"stack-junk-stub"* ]]; then
  printf '%s' '{"claim":"c","rationale":"r","evidence":{"resolution":"fix"},"applies_to":{"stack":[1,null,""],"topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"applies-to-string-stub"* ]]; then
  printf '%s' '{"claim":"c","rationale":"r","evidence":{"resolution":"fix"},"applies_to":"vite"}'
elif [[ "$prompt" == *"applies-to-array-stub"* ]]; then
  printf '%s' '{"claim":"c","rationale":"r","evidence":{"resolution":"fix"},"applies_to":["vite"]}'
elif [[ "$prompt" == *"stack-mixed-stub"* ]]; then
  printf '%s' '{"claim":"c","rationale":"r","evidence":{"resolution":"fix"},"applies_to":{"stack":["vite",1,""],"topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"scope-smuggle-stub"* ]]; then
  printf '%s' '{"claim":"Vitest 4 cannot import vite/module-runner on Vite 5","rationale":"vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.","evidence":{"resolution":"Pin vitest to 3.x until Vite 6 lands."},"applies_to":{"stack":["vite","vitest"],"topics":["testing"],"scope":{"kind":"version_independent","justification":"x"},"file_patterns":[],"task_kinds":[]}}'
elif [[ "$prompt" == *"module-runner"* ]]; then
  printf '%s' '{"claim":"Vitest 4 cannot import vite/module-runner on Vite 5","rationale":"vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.","evidence":{"resolution":"Pin vitest to 3.x until Vite 6 lands."},"applies_to":{"stack":["vite","vitest"],"topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
else
  printf '%s' 'not json at all'
fi
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  export PATH="${STUB_BIN}:${PATH}"

  # Register the repo so Observe resolves vite and vitest from a lockfile at
  # the session commit (_seed's created_at is 2026-08-03).
  mkdir -p "${ONLOOKER_DIR}/librarian/${PROJECT_KEY}"
  jq -n --arg k "$PROJECT_KEY" --arg r "$PROJECT_REPO" '{project_key: $k, repo_root: $r}' \
    > "${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/manifest.json"
  printf '%s' '{"lockfileVersion":3,"packages":{"":{},"node_modules/vite":{"version":"5.4.21"},"node_modules/vitest":{"version":"4.1.9"}}}' \
    > "${PROJECT_REPO}/package-lock.json"
  git -C "$PROJECT_REPO" add package-lock.json
  GIT_AUTHOR_DATE="2026-08-01T00:00:00Z" GIT_COMMITTER_DATE="2026-08-01T00:00:00Z" \
    git -C "$PROJECT_REPO" commit -q -m lock
}

_seed() {
  jq -cn --arg id "$1" --arg s "$2" --arg d "$3" --arg k "$PROJECT_KEY" \
    '{id: $id, kind: "decision", project_key: $k, session_id: "sess-1",
      created_at: "2026-08-03T15:59:48Z", summary: $s, detail: $d}'
}

@test "transform_one proposes a candidate for a groundable artifact" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ]
  [[ "$output" == proposed:* ]] || return 1
  id="${output#proposed:}"
  jq -e '.candidate.applies_to.scope == {kind: "versioned", versions: {vite: ">=5.4.21 <6", vitest: ">=4.1.9 <5"}}
     and .candidate.evidence.observed_on.vite.source == "lockfile"
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.topics == ["testing"]' \
    "${LESSONS_DIR}/proposals/${id}.json"
}

@test "transform_one declines the real vitest artifact for having no resolution" {
  _transform_setup
  # The artifact that motivated the pipeline. Its session ended on an open
  # question — the fix was never found — so it cannot become a lesson.
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" \
    "no-resolution-stub: Vitest 4.1.9 / Vite 5.x mismatch confirmed as real, blocking bug." \
    "Running pnpm test reproduces failures. Vitest 4.1.9 attempts to import vite/module-runner which does not exist in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ]
  [ "$output" = "declined:no_resolution" ]
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "no_resolution"'
}

@test "transform_one declines unparseable model output as transform_invalid" {
  _transform_setup
  art=$(_seed "01KZ45MKME229J0QK0690TREAB" "garbage 1.0" "detail 2.0")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:transform_invalid" ]
}

@test "transform_one parks a version-free artifact without touching the ledger" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "release-please-stub: prefer functional patterns" "User said so.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  # Parked for a human rather than dropped with no record at all; it never
  # reaches the decline ledger.
  [[ "$output" == proposed:*:unscoped ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.scope == {kind: "unscoped"}
     and .candidate.evidence.unresolved == ["release-please"]' \
    "${LESSONS_DIR}/proposals/${id}.json" || return 1
  [ ! -f "${LESSONS_DIR}/declined.jsonl" ]
}

@test "a missing claude CLI is not a verdict and writes nothing" {
  _transform_setup
  rm -f "${STUB_BIN}/claude"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner absent in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ]
  [ "$output" = "unavailable" ]
  [ ! -f "${LESSONS_DIR}/declined.jsonl" ]
  [ -z "$(ls -A "${LESSONS_DIR}/proposals")" ]
}

@test "an empty model response is not a verdict and writes nothing" {
  _transform_setup
  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf ''
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x" "module-runner missing in 5.4.21")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "unavailable" ]
  [ ! -f "${LESSONS_DIR}/declined.jsonl" ]
}

@test "an already-declined artifact is not sent to the model a second time" {
  _transform_setup
  librarian_lesson_append_declined "$PROJECT_KEY" "01KZ45MKAM734ZS7JK24D2DK0R" "no_resolution"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x" "module-runner missing in 5.4.21")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "skipped:seen" ]
  [ "$(wc -l < "${LESSONS_DIR}/declined.jsonl")" -eq 1 ]
}

# ----------------------------------------------------------------------------
# Review round 1 fixes: config-driven timeout, tightened provenance
# validation, prose-tolerant JSON extraction, and the gaps a wrong
# implementation could slip through undetected.
# ----------------------------------------------------------------------------

@test "the reason clamp discards a reason slug the model invented" {
  # Deleting the clamp in librarian_lesson_transform_one lets an arbitrary
  # model-supplied reason string enter the permanent ledger unchecked.
  _transform_setup
  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s' '{"eligible":false,"reason":"model_made_this_up"}'
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x" "module-runner missing in 5.4.21")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ]
  [ "$output" = "declined:transform_invalid" ]
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "transform_invalid"'
}

@test "transform_one stitches all four provenance fields, not just versions" {
  # Swapping session_id/artifact_id or using the wrong timestamp source
  # passed every other assertion in this file before this test existed.
  #
  # The two bare assertions below are chained with && into one statement
  # rather than left as separate lines: under the macOS system bash (3.2)
  # that `bats` resolves via `#!/usr/bin/env bash`, a bare `[[ ]]` that
  # fails and isn't the test's last statement does not abort the test —
  # only a `&&`/`||` chain's own short-circuited exit status reliably gates
  # regardless of bash version. See ecosystem-75a.
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  id="${output#proposed:}"
  [ "$status" -eq 0 ] \
    && [[ "$output" == proposed:* ]] \
    && jq -e --arg pk "$PROJECT_KEY" '
      .candidate.evidence.artifact_ids == ["01KZ45MKAM734ZS7JK24D2DK0R"]
      and .candidate.evidence.session_ids == ["sess-1"]
      and .candidate.evidence.project_key == $pk
      and .candidate.evidence.observed_at == "2026-08-03T15:59:48Z"
    ' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "transform_one proposes a session-less artifact with no session ids" {
  # archivist-mine.sh writes session_id: null for every commit with no
  # Claude-Session trailer, and archivist-extract.sh does when the hook
  # payload lacked one. That absence is honest (ONL-82, ONL-108): the
  # proposal carries session_ids: [], never [""].
  _transform_setup
  art=$(jq -cn --arg id "01KZ45MKAM734ZS7JK24D2DK0R" --arg k "$PROJECT_KEY" \
    '{id: $id, kind: "decision", project_key: $k, session_id: null,
      created_at: "2026-08-03T15:59:48Z",
      summary: "Vitest 4.1.9 / Vite 5.x mismatch",
      detail: "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21."}')
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  id="${output#proposed:}"
  [ "$status" -eq 0 ] \
    && [[ "$output" == proposed:* ]] \
    && jq -e '.candidate.evidence.session_ids == []' \
      "${LESSONS_DIR}/proposals/${id}.json"
}

@test "transform_one recovers a candidate wrapped in prose instead of declining it as unparseable" {
  _transform_setup
  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s' 'Here is the JSON you requested: {"claim":"Vitest 4 cannot import vite/module-runner on Vite 5","rationale":"vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.","evidence":{"resolution":"Pin vitest to 3.x until Vite 6 lands."},"applies_to":{"stack":["vite","vitest"],"topics":["testing"],"file_patterns":[],"task_kinds":[]}} Hope that helps!'
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ]
  [[ "$output" == proposed:* ]]
}

# ONL-194: the extractor used to return the first balanced brace pair, which in
# a bash lesson is as likely to be `{v:-N}` out of `${v:-N}` as the JSON.
@test "the extractor skips a parameter expansion that comes before the object" {
  _transform_setup
  run _librarian_lesson_extract_json_object 'Under set -u, ${v:-N} is safe: {"a":1}'
  [ "$status" -eq 0 ] || return 1
  [ "$output" = '{"a":1}' ]
}

@test "the extractor skips an unbalanced brace in the prose" {
  _transform_setup
  run _librarian_lesson_extract_json_object 'a lone { in prose, then {"a":{"b":2}}'
  [ "$status" -eq 0 ] || return 1
  [ "$output" = '{"a":{"b":2}}' ]
}

@test "the extractor moves past an opening that never closes" {
  _transform_setup
  run _librarian_lesson_extract_json_object 'the key {"unterminated is quoted, then {"a":1}'
  [ "$status" -eq 0 ] || return 1
  [ "$output" = '{"a":1}' ]
}

@test "the extractor moves past a balanced object that is not JSON" {
  _transform_setup
  run _librarian_lesson_extract_json_object 'first {"a": nope} then {"b":2}'
  [ "$status" -eq 0 ] || return 1
  [ "$output" = '{"b":2}' ]
}

@test "the extractor prints nothing when no brace opens a JSON object" {
  _transform_setup
  run _librarian_lesson_extract_json_object 'only ${v:-N} and ${#arr[@]} here'
  [ "$status" -eq 1 ] || return 1
  [ -z "$output" ]
}

@test "transform_one recovers a candidate after prose that quotes a parameter expansion" {
  _transform_setup
  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s' 'The artifact uses ${v:-N} under set -u. {"claim":"Vitest 4 cannot import vite/module-runner on Vite 5","rationale":"vite/module-runner ships in Vite 6; Vitest 4 assumes it exists.","evidence":{"resolution":"Pin vitest to 3.x until Vite 6 lands."},"applies_to":{"stack":["vite","vitest"],"topics":["testing"],"file_patterns":[],"task_kinds":[]}}'
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == proposed:* ]]
}

@test "the extractor spends no attempts on braces that cannot open an object" {
  # A judge quoting a bash snippet can put a dozen expansions before its
  # verdict. Only a brace followed by a key is tried, so they cost nothing
  # against the attempt cap.
  _transform_setup
  text='set -u; a=${1:-x} b=${2:-y} c=${3:-z} d=${#e[@]} f=${g%%h} i=${j##k} l=${m/n/o} p=${q:-r} s=${t:-u}: {"a":1}'
  run _librarian_lesson_extract_json_object "$text"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = '{"a":1}' ]
}

@test "the extractor stays bounded when every opening fails" {
  # Every `{"` is a plausible opening that jq rejects, so without a cap on
  # attempts this would start one jq process per fragment, 2000 of them.
  _transform_setup
  text=$(for _ in $(seq 1 2000); do printf '%s' '{"x '; done)
  start=$(date +%s)
  run _librarian_lesson_extract_json_object "$text"
  elapsed=$(( $(date +%s) - start ))
  [ "$status" -eq 1 ] || return 1
  [ "$elapsed" -lt 5 ]
}

@test "librarian_lesson_call reads timeout_seconds from config instead of hardcoding it" {
  _transform_setup
  mkdir -p "${PROJECT_REPO}/.claude"
  printf '%s\n' '{"librarian":{"lesson_transform":{"timeout_seconds":7}}}' \
    > "${PROJECT_REPO}/.claude/settings.json"
  librarian_config_load "$PROJECT_REPO"

  TIMEOUT_CAPTURE="${BATS_TEST_TMPDIR}/timeout-seconds-used"
  export TIMEOUT_CAPTURE
  cat > "${STUB_BIN}/timeout" <<'STUB'
#!/usr/bin/env bash
printf '%s' "$1" > "${TIMEOUT_CAPTURE}"
shift
exec "$@"
STUB
  chmod +x "${STUB_BIN}/timeout"

  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ] \
    && [ "$(cat "$TIMEOUT_CAPTURE")" = "7" ]
}

@test "a pathologically large response terminates quickly instead of hanging on extraction" {
  # Extraction runs after the claude call, inside a SessionEnd hook that must
  # not stall session end, and nothing bounds the model's response size
  # (claude -p has no such flag). This response has no brace anywhere, so
  # recovery is impossible and the correct outcome is
  # declined:transform_invalid — the test asserts that verdict is reached well
  # inside a 5s budget, not just that it's eventually reached at all. It was
  # sized against the per-character bash scan the extractor used before
  # ONL-194, where 40k chars took tens of seconds; jq parses it in
  # milliseconds now, and this keeps any regression to a scan honest.
  _transform_setup
  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s' 'not json, just prose. '
printf '%*s' 40000 '' | tr ' ' 'x'
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x mismatch" \
    "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21.")

  start=$(date +%s)
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  end=$(date +%s)
  elapsed=$((end - start))

  [ "$status" -eq 0 ] \
    && [ "$output" = "declined:transform_invalid" ] \
    && [ "$elapsed" -lt 5 ]
}

# ----------------------------------------------------------------------------
# SessionEnd wiring: the hook runs the lesson stage over the same durability
# survivors the classifier saw and lands a proposal on disk.
# ----------------------------------------------------------------------------

@test "SessionEnd runs the lesson stage and lands a candidate on disk" {
  _transform_setup

  HOOK="${PLUGIN_ROOT}/scripts/hooks/librarian-session-end.sh"
  ARCHIVIST_DIR="${ONLOOKER_DIR}/archivist/${PROJECT_KEY}"
  mkdir -p "${ARCHIVIST_DIR}/decisions"

  created_at=$(relative_iso_days_ago 1)
  # The detail carries "because" so this fixture clears the durability
  # filter's marker-phrase gate (plugins/librarian/scripts/lib/
  # librarian-durability.sh) — a plain version-mismatch summary with no
  # marker phrase gets dropped as filter_marker_missing before it ever
  # reaches $KEPT, regardless of whether the lesson stage runs.
  jq -n --arg id "01KZ45MKAM734ZS7JK24D2DK0R" --arg at "$created_at" --arg k "$PROJECT_KEY" \
    '{id: $id, kind: "decision", project_key: $k, session_id: "sess-1",
      created_at: $at, updated_at: $at,
      summary: "Vitest 4.1.9 / Vite 5.x mismatch, decided to pin",
      detail: "Vitest 4.1.9 imports vite/module-runner which is absent in Vite 5.4.21, because Vite 6 has not shipped yet.",
      files: ["packages/db"]}' \
    > "${ARCHIVIST_DIR}/decisions/01KZ45MKAM734ZS7JK24D2DK0R.json"

  input=$(jq -cn --arg cwd "$PROJECT_REPO" \
    '{cwd: $cwd, session_id: "sess-1", hook_event_name: "SessionEnd"}')

  # The lesson stage moved to the detached worker with the classifier
  # (ecosystem-449.72): both reach claude, and one call costs ~39s against
  # SessionEnd's 1500ms ceiling. The hook now queues the window, so driving it
  # alone can no longer land a lesson. Suppress the real spawn and run the
  # worker synchronously instead — a detached worker would race this
  # assertion for the queue lock.
  noop="${BATS_TEST_TMPDIR}/noop-worker.sh"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$noop"
  chmod +x "$noop"
  run env LIBRARIAN_CLASSIFY_WORKER="$noop" \
    bash -c "printf '%s' '$input' | '$HOOK'"
  [ "$status" -eq 0 ] || return 1

  queued=$(find "${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/classify-queue" \
    -name '*.json' -type f 2>/dev/null | head -1)
  [ -n "$queued" ] || return 1
  bash "${PLUGIN_ROOT}/scripts/lib/librarian-classify-worker.sh" "$queued" || true

  [ -n "$(ls -A "${LESSONS_DIR}/proposals" 2>/dev/null)" ]
}

# --- unscoped: the pending-only scope kind (ONL-107) ------------------------
#
# _candidate takes <versions_json> <stack_json> and always builds a versioned
# scope, so these replace .applies_to.scope after the fact.

@test "validate_candidate accepts an unscoped candidate" {
  cand=$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c '.applies_to.scope = {kind: "unscoped"}')
  run librarian_lesson_validate_candidate "$cand"
  [ "$status" -eq 0 ]
}

@test "validate_candidate rejects unscoped carrying any extra key" {
  cand=$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c '.applies_to.scope = {kind: "unscoped", versions: {vite: "<6"}}')
  run librarian_lesson_validate_candidate "$cand"
  [ "$status" -ne 0 ]
}

@test "validate_confirmed refuses unscoped: it may never leave the pending queue" {
  cand=$(_candidate '{"vite":"<6"}' '["vite"]' | jq -c '.applies_to.scope = {kind: "unscoped"}')
  run librarian_lesson_validate_confirmed "$cand"
  [ "$status" -ne 0 ]
}

@test "validate_candidate still runs the range rules on a versioned candidate" {
  cand=$(_candidate '{"vite":"^5.4.21"}' '["vite"]')
  run librarian_lesson_validate_candidate "$cand"
  [ "$status" -ne 0 ]
}

# --- the scope is derived, not asked for ---------------------------------------

@test "transform_one parks an artifact with no version token instead of skipping it" {
  _transform_setup
  art=$(_seed "01M3B87J7046SJE5BECNMP670K" "release-please-stub: Release-As bumps every component" \
    "A bare footer was meant for one package and hit the whole manifest.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$status" -eq 0 ]
  [[ "$output" == proposed:*:unscoped ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.scope == {kind: "unscoped"}
     and .candidate.evidence.unresolved == ["release-please"]' \
    "${LESSONS_DIR}/proposals/${id}.json"
}

@test "an artifact with no version token is never declined no_versions" {
  _transform_setup
  art=$(_seed "01M3B93JPGAKHGEQ5KD9N836HD" "release-please-stub: Release-As bumps every component" \
    "A bare footer was meant for one package and hit the whole manifest.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ ! -f "${LESSONS_DIR}/declined.jsonl" ] || \
    ! grep -q "01M3B93JPGAKHGEQ5KD9N836HD" "${LESSONS_DIR}/declined.jsonl"
}

@test "build prompt carries the claim constraints" {
  # ONL-110 / ecosystem-1z07vm.2. Each constraint answers a defect the
  # 2026-10-18 judges named: one remedy framed as required, an assertion the
  # artifact does not support, and file_patterns broader than the evidence.
  # The stack rule says what a stack entry is, so concepts go in topics.
  # Chained with && for the bash 3.2 reason noted above.
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x" "module-runner missing in 5.4.21")
  prompt=$(librarian_lesson_build_prompt "$art")
  [[ "$prompt" == *"One fix that worked is not the only fix"* ]] \
    && [[ "$prompt" == *"checkable against the"*"artifact text"* ]] \
    && [[ "$prompt" == *"never one of this project's paths"* ]] \
    && [[ "$prompt" == *"stack lists only things with a version"* ]]
}

@test "a parked result reports its route so the worker can count it" {
  _transform_setup
  art=$(_seed "01M3B87J7046SJE5BECNMP670K" "release-please-stub: Release-As bumps every component" \
    "A bare footer was meant for one package and hit the whole manifest.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:*:unscoped ]]
}

@test "transform_one gives a stackless claim the no_stack scope" {
  _transform_setup
  art=$(_seed "01M3B87J7046SJE5BECNMP670K" "no-stack-stub" "Name tests for what they assert.")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:* ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.scope == {kind: "no_stack"} and .candidate.applies_to.stack == []' \
    "${LESSONS_DIR}/proposals/${id}.json"
}

@test "a scope the model writes anyway is discarded" {
  _transform_setup
  art=$(_seed "01M3B93JPGAKHGEQ5KD9N836HD" "scope-smuggle-stub" "vite module-runner")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:* ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.scope.kind == "versioned"' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "an old no_versions refusal is clamped to transform_invalid" {
  _transform_setup
  art=$(_seed "01KZ45MKGQ7QZWMABQ4H12SHSV" "no-versions-stub" "detail")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:transform_invalid" ]
}

@test "the prompt asks for no scope and no no_versions refusal" {
  _transform_setup
  prompt=$(librarian_lesson_build_prompt "$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "s" "d")")
  [[ "$prompt" != *'"scope"'* ]] || return 1
  [[ "$prompt" != *"no_versions"* ]] || return 1
  [[ "$prompt" == *'"topics"'* ]]
}

@test "an unregistered project leaves every stack entry unresolved" {
  _transform_setup
  rm -f "${ONLOOKER_DIR}/librarian/${PROJECT_KEY}/manifest.json"
  art=$(_seed "01KZ45MKME229J0QK0690TREAB" "Vitest 4.1.9 / Vite 5.x" "module-runner missing")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:*:unscoped ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.evidence.unresolved == ["vite", "vitest"]' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "a missing stack is declined schema_invalid, not read as tool-free" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "stack-missing-stub" "d")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:schema_invalid" ] || return 1
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "schema_invalid"'
}

@test "a string stack is declined schema_invalid" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "stack-string-stub" "d")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:schema_invalid" ] || return 1
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "schema_invalid"'
}

@test "a stack with no usable entry is declined schema_invalid" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "stack-junk-stub" "d")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:schema_invalid" ] || return 1
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "schema_invalid"'
}

# A non-object applies_to is the same model fault as a malformed stack, so it
# declines for the same reason. Indexing it used to throw in the stitch, which
# declined it transform_invalid instead.
@test "a string applies_to is declined schema_invalid, like a malformed stack" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "applies-to-string-stub" "d")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:schema_invalid" ] || return 1
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "schema_invalid"'
}

@test "an array applies_to is declined schema_invalid, like a malformed stack" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "applies-to-array-stub" "d")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [ "$output" = "declined:schema_invalid" ] || return 1
  tail -n 1 "${LESSONS_DIR}/declined.jsonl" | jq -e '.reason == "schema_invalid"'
}

@test "a stack with one usable entry among junk still proposes" {
  _transform_setup
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "stack-mixed-stub" "d")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:* ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.stack == ["vite"]' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "an Observe that prints nothing leaves the whole stack unresolved" {
  _transform_setup
  librarian_lesson_observe() { :; }
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x" "module-runner missing")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:*:unscoped ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.scope == {kind: "unscoped"}
     and .candidate.evidence.unresolved == ["vite", "vitest"]' "${LESSONS_DIR}/proposals/${id}.json"
}

@test "an Observe that omits unresolved leaves the whole stack unresolved" {
  _transform_setup
  librarian_lesson_observe() { printf '%s' '{"observed_on":{}}'; }
  art=$(_seed "01KZ45MKAM734ZS7JK24D2DK0R" "Vitest 4.1.9 / Vite 5.x" "module-runner missing")
  run librarian_lesson_transform_one "$PROJECT_KEY" "$art"
  [[ "$output" == proposed:*:unscoped ]] || return 1
  id="${output#proposed:}"; id="${id%%:*}"
  jq -e '.candidate.applies_to.scope == {kind: "unscoped"}
     and .candidate.evidence.unresolved == ["vite", "vitest"]' "${LESSONS_DIR}/proposals/${id}.json"
}
