#!/usr/bin/env bats
#
# Exercises the librarian SessionEnd scan pipeline end-to-end with a stub
# `claude` CLI. Verifies:
#   - Disabled config: no proposals, no events.
#   - Empty archivist dir: scan.started + scan.complete{outcome: skipped,
#     skip_reason: no_new_artifacts} emitted, watermark advances.
#   - Synthetic artifacts that pass durability filter and classifier:
#     proposals land on disk with the expected provenance and scan events
#     report the correct counts.
#   - Durability-filtered artifacts (no marker phrase) emit
#     candidate.dropped events.

setup() {
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env

  PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export ONLOOKER_ECOSYSTEM_ROOT="$REPO_ROOT"

  # Stand up a fake project repo so project-key resolution succeeds.
  PROJECT_REPO="${BATS_TEST_TMPDIR}/repo"
  mkdir -p "$PROJECT_REPO"
  git -C "$PROJECT_REPO" init -q
  git -C "$PROJECT_REPO" config user.email t@example.com
  git -C "$PROJECT_REPO" config user.name "Test"
  git -C "$PROJECT_REPO" remote add origin git@github.com:org/librarian-scan-test.git

  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
  PROJECT_KEY=$(onlooker_project_key "$PROJECT_REPO")
  [ -n "$PROJECT_KEY" ]

  ARCHIVIST_DIR="${ONLOOKER_DIR}/archivist/${PROJECT_KEY}"
  LIBRARIAN_DIR="${ONLOOKER_DIR}/librarian/${PROJECT_KEY}"
  ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"

  mkdir -p "${PROJECT_REPO}/.claude"

  LIBRARIAN_TEST_BASE_SETTINGS='{}'
  printf '%s' "$LIBRARIAN_TEST_BASE_SETTINGS" > "${PROJECT_REPO}/.claude/settings.json"

  # Stub `claude` CLI on PATH. Returns a deterministic classifier response
  # based on the artifact's summary contents.
  STUB_BIN="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$STUB_BIN"
  # Every invocation is recorded so budget tests can assert on how many model
  # calls a scan actually made — the only evidence that distinguishes an
  # analyzer skipped by the budget from one that ran and produced nothing.
  export CLAUDE_CALL_LOG="${BATS_TEST_TMPDIR}/claude-calls"
  : > "$CLAUDE_CALL_LOG"

  cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
# Read the prompt from stdin and decide which classifier response to emit.
prompt=$(cat)
[[ -n "${CLAUDE_CALL_LOG:-}" ]] && echo call >> "$CLAUDE_CALL_LOG"
if [[ "$prompt" == *"prefer-functional-stub"* ]]; then
  printf '%s' '{"type":"feedback","title":"Prefer functional patterns","body":"User prefers functional patterns over class-based.\n\n**Why:** Stated explicitly during code review.\n**How to apply:** Default to plain functions and composition.","confidence":0.84}'
elif [[ "$prompt" == *"compliance-stub"* ]]; then
  printf '%s' '{"type":"project","title":"Auth rewrite is compliance driven","body":"Auth middleware rewrite is driven by legal/compliance requirements around session token storage.\n\n**Why:** Compliance ask, not tech debt cleanup.\n**How to apply:** Favor compliance posture over ergonomics when scoping.","confidence":0.91}'
elif [[ "$prompt" == *"low-conf-stub"* ]]; then
  printf '%s' '{"type":"user","title":"User edits","body":"User edits files.","confidence":0.4}'
else
  printf '%s' '{"type":null,"title":"","body":"","confidence":0.2}'
fi
STUB
  chmod +x "${STUB_BIN}/claude"; stub_claude_json "${STUB_BIN}/claude"
  export PATH="${STUB_BIN}:${PATH}"

  HOOK="${PLUGIN_ROOT}/scripts/hooks/librarian-session-end.sh"

  # On its first scan the hook has no watermark and falls back to a relative
  # "now - bootstrap_lookback_days" window (default 14 days). Fixtures must be
  # dated inside that window or the scan sees nothing, so date them relative to
  # now — one day back keeps a wide margin. See relative_iso_days_ago in
  # test/helpers/setup.bash for why a hardcoded date is a time bomb here.
  FIXTURE_CREATED_AT=$(relative_iso_days_ago 1)
}

# Helper: write an archivist artifact for the project.
_seed_artifact() {
  local kind="$1" id="$2" summary="$3" detail="$4" created_at="${5:-$FIXTURE_CREATED_AT}"
  local dir="${ARCHIVIST_DIR}/${kind}"
  mkdir -p "$dir"
  jq -n \
    --arg id "$id" --arg kind "${kind%s}" \
    --arg project_key "$PROJECT_KEY" \
    --arg summary "$summary" --arg detail "$detail" \
    --arg created_at "$created_at" --arg session_id "sess-1" \
    '{ id: $id, kind: $kind, project_key: $project_key, source: "local",
       created_at: $created_at, updated_at: $created_at,
       summary: $summary, detail: $detail, files: [], session_id: $session_id }' \
    > "${dir}/${id}.json"
}

_hook_input() {
  jq -cn --arg cwd "$PROJECT_REPO" --arg sid "sess-end-test" \
    '{cwd: $cwd, session_id: $sid, hook_event_name: "SessionEnd"}'
}

# Run the whole scan: the hook, then the worker it queued.
#
# ecosystem-449.72 split the scan across two processes. Classification used to
# happen inline in the hook, but one claude call costs ~39s against SessionEnd's
# 1500ms ceiling, so the window is handed to a detached worker instead. The
# tests below assert on what a scan PRODUCES -- proposals, counts, outcomes --
# and that is still the right thing to assert; it just takes both halves now.
#
# The worker runs synchronously here on purpose. In production it is detached,
# and waiting for it is what makes these assertions deterministic rather than a
# race against a background process.
_run_scan() {
  # Suppress the hook's own detached spawn. Letting it run would race the
  # synchronous drain below for the queue lock, and whichever lost would exit
  # without classifying — so the assertions would depend on which process won.
  local noop="${BATS_TEST_TMPDIR}/noop-worker.sh"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$noop"
  chmod +x "$noop"

  run env LIBRARIAN_CLASSIFY_WORKER="$noop" \
    bash -c "printf '%s' '$(_hook_input)' | '$HOOK'"
  local hook_status="$status"
  local hook_output="$output"

  local queue_dir="${LIBRARIAN_DIR}/classify-queue"
  if [ -d "$queue_dir" ]; then
    local q
    while IFS= read -r q; do
      [ -n "$q" ] || continue
      bash "${PLUGIN_ROOT}/scripts/lib/librarian-classify-worker.sh" "$q" || true
    done < <(find "$queue_dir" -name '*.json' -type f 2>/dev/null)
  fi

  # Re-expose the hook's result: `run` inside the worker loop above would
  # otherwise have clobbered $status and $output for the caller.
  status="$hook_status"
  output="$hook_output"
}


@test "session-end emits a skipped scan when archivist has nothing" {
  _run_scan
  [ "$status" -eq 0 ]

  # scan.started fired with artifact_count_in_window = 0.
  grep -q '"event_type":"librarian.scan.started"' "$ONLOOKER_EVENTS_LOG"
  grep '"event_type":"librarian.scan.started"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.artifact_count_in_window == 0' >/dev/null

  # scan.complete reports a SKIP naming its reason, not an empty result.
  # This scan never reached classification, so it was never a chance to
  # write - which is a different claim from the full pipeline running and
  # proposing nothing, and that path keeps "empty" to itself.
  grep -q '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG"
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.outcome == "skipped" and .payload.skip_reason == "no_new_artifacts" and .payload.candidates_proposed == 0 and .payload.candidates_dropped == 0' >/dev/null

  # Watermark advanced for next scan.
  [ -f "${LIBRARIAN_DIR}/last_scan.json" ]
  jq -e '.scanned_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")' "${LIBRARIAN_DIR}/last_scan.json" >/dev/null
}

@test "an artifact archivist writes after a scan's read is in the next scan's window" {
  # ONL-200. archivist-mine and this hook start in the same millisecond at
  # SessionEnd. When the hook reads first it sees nothing; archivist then
  # writes a mined commit whose created_at is the COMMIT time, older than the
  # watermark the hook just wrote. Under a created_at window that artifact was
  # excluded from every later scan -- which is how the lesson_auto commit
  # (decision 008G32CMFJAW5JHGV886RMXTA8) never reached the classifier.
  _run_scan
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.skip_reason == "no_new_artifacts"' >/dev/null || return 1

  # Archivist lands late: written now, dated by a commit from an hour ago.
  local commit_time
  commit_time=$(jq -rn 'now - 3600 | floor | todate')
  _seed_artifact decisions 01JLATEMINEDCOMMIT00000000 \
    "The scan watermark tracks when archivist wrote" \
    "We decided the watermark keys on write time, because created_at is the commit time." \
    "$commit_time"
  : > "$ONLOOKER_EVENTS_LOG"

  _run_scan
  [ "$status" -eq 0 ] || return 1
  grep '"event_type":"librarian.scan.started"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.artifact_count_in_window == 1' >/dev/null
}

@test "session-end proposes promotion for marker-phrase + classifier success" {
  # Seed two promotable artifacts and one filter-rejected one.
  _seed_artifact "decisions" "01PROPOSEEFEEDBACK00000000" \
    "User prefers functional patterns prefer-functional-stub" \
    "User explicitly said: always prefer plain functions over classes when adding new code in the api layer."

  _seed_artifact "decisions" "01PROPOSEEPROJECT000000000" \
    "Compliance-driven auth rewrite compliance-stub" \
    "The reason for the auth middleware rewrite is legal compliance, not tech debt; remember this when sizing scope."

  _seed_artifact "open_questions" "01FILTERREJECTED000000000" \
    "ad hoc question" \
    "this short text contains no marker phrase and should be filtered out before the classifier runs"

  _run_scan
  [ "$status" -eq 0 ]

  # Two proposals on disk.
  # nullglob, or an unmatched pattern stays in the array and a scan that wrote
  # nothing reports 1 instead of 0 -- which reads like a partial write and sent
  # the ONL-104 investigation looking for one.
  shopt -s nullglob
  proposals=("${LIBRARIAN_DIR}/proposals"/*.json)
  shopt -u nullglob
  [ "${#proposals[@]}" -eq 2 ]

  # Both carry provenance back to their source artifact.
  for p in "${proposals[@]}"; do
    jq -e '.status == "pending" and .conflict_state == "none"' "$p" >/dev/null
    jq -e '.proposed.type | IN("user", "feedback", "project", "reference")' "$p" >/dev/null
    jq -e '.proposed.classifier_confidence >= 0.6' "$p" >/dev/null
    jq -e '(.source_artifact_ids | length) > 0' "$p" >/dev/null
  done

  # scan.started reported the right window size (2 marker matches + 1 filtered = 3).
  grep '"event_type":"librarian.scan.started"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.artifact_count_in_window == 3' >/dev/null

  # candidate.proposed fired twice with correct types.
  proposed_types=$(grep '"event_type":"librarian.candidate.proposed"' "$ONLOOKER_EVENTS_LOG" \
    | jq -r '.payload.memory_type' | sort | paste -sd, -)
  [ "$proposed_types" = "feedback,project" ]

  # candidate.dropped fired for the marker-missing artifact. The hook emits it
  # from a detached process (ONL-225), so wait for it to land.
  await_events "librarian.candidate.dropped" 1
  grep '"event_type":"librarian.candidate.dropped"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e 'select(.payload.reason == "filter_marker_missing")' >/dev/null

  # scan.complete with ok outcome and accurate counts.
  scan_complete=$(grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG")
  echo "$scan_complete" | jq -e '.payload.outcome == "ok" and .payload.candidates_proposed == 2 and .payload.candidates_dropped >= 1' >/dev/null
}

@test "session-end drops candidates below confidence floor" {
  _seed_artifact "decisions" "01LOWCONFCANDIDATE0000000" \
    "low-conf-stub trigger" \
    "always prefer some thing because reasons that show a marker phrase but the stub returns low confidence"

  _run_scan
  [ "$status" -eq 0 ]

  # No proposal written.
  [ ! -d "${LIBRARIAN_DIR}/proposals" ] || [ -z "$(ls -A "${LIBRARIAN_DIR}/proposals" 2>/dev/null)" ]

  # candidate.dropped fired with low_confidence reason.
  grep '"event_type":"librarian.candidate.dropped"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e 'select(.payload.reason == "low_confidence")' >/dev/null

  # scan.complete reports empty outcome (zero proposals).
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.outcome == "empty" and .payload.candidates_proposed == 0 and .payload.candidates_dropped >= 1' >/dev/null
}

# ---------------------------------------------------------------------------
# Stage 5 aggregate budget (ecosystem-qwi).
#
# Each lesson transform carries a 20s ceiling of its own, but nothing bounded
# KEPT_COUNT of them end to end, so a backlog could hold SessionEnd open for
# minutes. These assert on model call counts, because that is what separates
# "the budget skipped the loop" from "the loop ran and found nothing".
# ---------------------------------------------------------------------------

_llm_calls() {
  wc -l < "$CLAUDE_CALL_LOG" | tr -d ' '
}

# Merges the caller's settings over the pinned base instead of replacing it.
# A bare overwrite would silently re-arm the wall-clock scan budget that setup
# pinned out of reach, which is the flake ONL-104 fixed -- and it would do so
# only in the tests that configure something, which is the worst possible
# distribution for a race. A test that wants the gate still overrides it,
# because the overlay wins on conflicting keys.
_settings() {
  jq -n --argjson base "$LIBRARIAN_TEST_BASE_SETTINGS" --argjson overlay "$(cat)" \
    '$base * $overlay' > "${PROJECT_REPO}/.claude/settings.json"
}

# Carries the marker phrase the durability filter wants AND a version token, so
# the budget tests can tell a lesson that reaches the model from one the
# filter drops.
_seed_lessonable() {
  _seed_artifact "decisions" "01LESSONBUDGETARTIFACT000" \
    "User prefers functional patterns prefer-functional-stub" \
    "User explicitly said: always prefer plain functions over classes. Pinned vite 5.4.21 to avoid the regression."
}

@test "stage 5 runs a lesson transform when the budget allows" {
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  # One classifier call plus one lesson call.
  [ "$(_llm_calls)" -ge 2 ]
}

# A zero budget trips on the first iteration, so stage 5 spends nothing. The
# classifier call still happens, which is what makes this a measurement of the
# stage 5 guard rather than of the scan being disabled.
@test "a zero budget skips stage 5 entirely" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  [ "$(_llm_calls)" = "1" ]
}

# The guard must fail toward skipping stage 5, never toward skipping the
# watermark advance — an unadvanced watermark re-scans the same backlog every
# session, turning a one-time cost into a permanent one.
@test "the watermark still advances when the budget trips" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  [ -f "${LIBRARIAN_DIR}/last_scan.json" ] || return 1
  jq -e '.scanned_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")' "${LIBRARIAN_DIR}/last_scan.json" >/dev/null
}

@test "scan.complete is still emitted when the budget trips" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.outcome == "ok" or .payload.outcome == "empty"' >/dev/null
}

# Classification is upstream of stage 5, so a tripped lesson budget must not
# cost the user their proposals.
@test "a tripped lesson budget does not discard classifier proposals" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.candidates_proposed >= 1' >/dev/null
}

@test "the hook still exits 0 when the budget trips" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ]
}

# ---------------------------------------------------------------------------
# Budget telemetry reaches the bus (ecosystem-1p1).
#
# librarian_emit swallows a validation failure and returns 0, appending to the
# log only when the emitter accepted the payload. So presence on the bus is
# proof the event validated — which is exactly the property that was missing:
# the classifier gate's outcome:"budget_exceeded" was rejected by the schema
# and silently dropped for as long as the gate has existed.
# ---------------------------------------------------------------------------

_scan_complete() {
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" | tail -1
}

@test "a truncated stage 5 reports how many artifacts it skipped" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  _scan_complete | jq -e '.payload.lessons_skipped >= 1' >/dev/null
}

# lessons_skipped accompanies a healthy outcome rather than replacing it: the
# scan completed, only the one stage stopped early.
@test "the skip count rides alongside a normal outcome" {
  echo '{"librarian":{"lesson_transform":{"total_budget_ms":0}}}' | _settings
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  _scan_complete | jq -e '.payload.outcome == "ok" or .payload.outcome == "empty"' >/dev/null
}

@test "an untruncated scan reports zero skipped" {
  _seed_lessonable
  _run_scan
  [ "$status" -eq 0 ] || return 1
  _scan_complete | jq -e '.payload.lessons_skipped == 0' >/dev/null
}

# The regression guard for the original bug. This payload is what the classifier
# gate builds verbatim; before schema 2.14.0 it failed validation and never
# appeared on the bus at all.
@test "the classifier gate's budget_exceeded payload reaches the bus" {
  # shellcheck disable=SC1091
  export _LIBRARIAN_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
  source "${PLUGIN_ROOT}/scripts/lib/librarian-emit.sh"
  mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"

  librarian_emit "librarian.scan.complete" "sess-budget" "$(jq -cn \
    '{ outcome: "budget_exceeded", duration_ms: 1200, candidates_proposed: 0,
       candidates_dropped: 3, artifact_count_in_window: 5 }')"

  _scan_complete | jq -e '.payload.outcome == "budget_exceeded"' >/dev/null
}

@test "an outcome outside the enum is still refused" {
  export _LIBRARIAN_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
  # shellcheck disable=SC1091
  source "${PLUGIN_ROOT}/scripts/lib/librarian-emit.sh"
  mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"

  expect_emission_rejected librarian_emit "librarian.scan.complete" "sess-bad" \
    '{"outcome":"gave_up","duration_ms":5}'

  # A refused payload never reaches the log, so the file may not exist at all.
  # grep on a missing file errors rather than printing 0, which is why this
  # asserts absence directly instead of comparing a count.
  ! grep -q '"outcome":"gave_up"' "$ONLOOKER_EVENTS_LOG" 2>/dev/null
}

# ONL-85. SessionEnd used to bail when the scan had run past
# budget_threshold_ms, and it advanced the watermark on the way out, so every
# artifact the filter had kept fell behind it unclassified and was never offered
# again. The bail dated from inline classification, which had to leave time for
# scan.complete inside the 1500ms ceiling. Since ecosystem-449.72 the hook only
# writes a queue file, so the bail now saved milliseconds and lost the window.
#
# The bail and its key are gone. The key is still set here so that a bail
# reintroduced on the same knob fails this test.
@test "a scan past the old budget still hands its window to the worker" {
  echo '{"librarian":{"scan":{"budget_threshold_ms":0}}}' | _settings

  _seed_artifact "decisions" "01PROPOSEEFEEDBACK00000000" \
    "User prefers functional patterns prefer-functional-stub" \
    "User explicitly said: always prefer plain functions over classes when adding new code in the api layer."

  _run_scan
  [ "$status" -eq 0 ] || return 1

  ! grep -q '"outcome":"budget_exceeded"' "$ONLOOKER_EVENTS_LOG" || return 1
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.outcome == "ok" and .payload.candidates_proposed == 1' >/dev/null
}


# ONL-225. Each librarian_emit starts a node process, about 53ms in production.
# The hook emitted one candidate.dropped per filtered artifact, up to 20, inline
# and ahead of the watermark write, so a window of ~17 dropped artifacts was
# enough to run past SessionEnd's 1500ms abort. The kill landed before the
# watermark moved, so the window only grew and every later scan died the same
# way. In this repo that was 35, 49 and 76 artifacts, all terminated.
#
# A node that stalls on drop events makes the cost visible without timing the
# real one: inline, 20 drops at 0.4s each is 8s before the watermark is even
# written.
@test "dropped-candidate events stay off SessionEnd's critical path" {
  local real_node slow_bin
  real_node=$(command -v node)
  slow_bin="${BATS_TEST_TMPDIR}/slow-node-bin"
  mkdir -p "$slow_bin"
  cat > "${slow_bin}/node" <<STUB
#!/usr/bin/env bash
params=\$(cat)
[[ "\$params" == *'"librarian.candidate.dropped"'* ]] && sleep 0.4
printf '%s' "\$params" | exec "$real_node" "\$@"
STUB
  chmod +x "${slow_bin}/node"

  local i
  for i in $(seq -w 1 25); do
    _seed_artifact "decisions" "01DROPWINDOW00000000000${i}" \
      "Routine session note ${i}" \
      "Touched a few files and ran the suite again; nothing in here says why or what to keep."
  done

  local started=$SECONDS
  PATH="${slow_bin}:${PATH}" _run_scan
  local elapsed=$(( SECONDS - started ))
  [ "$status" -eq 0 ] || return 1

  # The decisions the next scan depends on were made before the drops landed.
  [ "$elapsed" -lt 5 ] || { echo "hook took ${elapsed}s" >&2; return 1; }
  jq -e '.scanned_at' "${LIBRARIAN_DIR}/last_scan.json" >/dev/null || return 1
  grep '"event_type":"librarian.scan.complete"' "$ONLOOKER_EVENTS_LOG" \
    | jq -e '.payload.candidates_dropped == 25' >/dev/null || return 1

  # And the drops still arrive, capped at 20 as before.
  await_events "librarian.candidate.dropped" 20
}
