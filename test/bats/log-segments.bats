#!/usr/bin/env bats
# onlooker_log_cat reads a log's monthly segments and then its live file, so a
# reader sees the same history before and after a rotation (ONL-349).

setup() {
  # shellcheck source=../helpers/setup.bash
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env

  # shellcheck source=../../scripts/lib/log-segments.sh
  source "${REPO_ROOT}/scripts/lib/log-segments.sh"
  LOGS="${ONLOOKER_DIR}/logs"
  LIVE="${LOGS}/onlooker-events.jsonl"
  mkdir -p "$LOGS"

  OLD_MONTH=$(relative_iso_days_ago 200); OLD_MONTH="${OLD_MONTH:0:7}"
  MID_MONTH=$(relative_iso_days_ago 40); MID_MONTH="${MID_MONTH:0:7}"
}

_segment() {
  printf '%s\n' "$2" | gzip -c > "${LOGS}/onlooker-events.$1.jsonl.gz"
}

@test "with no window, reads every segment oldest first, then the live file" {
  _segment "$MID_MONTH" mid
  _segment "$OLD_MONTH" old
  printf 'live\n' > "$LIVE"

  run onlooker_log_cat "$LIVE"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "$(printf 'old\nmid\nlive')" ]
}

@test "with a window, skips segments whose month ended before it" {
  _segment "$OLD_MONTH" old
  _segment "$MID_MONTH" mid
  printf 'live\n' > "$LIVE"

  run onlooker_log_cat "$LIVE" 30
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "$(printf 'mid\nlive')" ]
}

@test "reads segments when the live file does not exist yet" {
  _segment "$MID_MONTH" mid

  run onlooker_log_cat "$LIVE"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "mid" ]
}

@test "prints nothing and succeeds when there is no log at all" {
  run onlooker_log_cat "$LIVE" 30
  [ "$status" -eq 0 ] || return 1
  [ -z "$output" ]
}

@test "reads only the named log's segments" {
  _segment "$MID_MONTH" events
  printf 'health\n' | gzip -c > "${LOGS}/hook-health.${MID_MONTH}.jsonl.gz"

  run onlooker_log_cat "$LIVE"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "events" ]
}

# While a rotation runs, and after one crashes until the next GC, these lines
# are in no segment and not in the live file. Missing them is worse than the
# brief double count a reader can see while the split appends to segments.
@test "reads a rotation in progress between the segments and the live file" {
  _segment "$MID_MONTH" mid
  printf 'rotating\n' > "${LOGS}/onlooker-events.rotating-123.jsonl"
  printf 'live\n' > "$LIVE"

  run onlooker_log_cat "$LIVE"
  [ "$status" -eq 0 ] || return 1
  [ "$output" = "$(printf 'mid\nrotating\nlive')" ]
}
