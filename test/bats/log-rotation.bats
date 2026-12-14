#!/usr/bin/env bats
# logs/ rotation in the store prune (ONL-349): the live event and hook-health
# logs are split into monthly gzip segments, and segments past
# --logs-retention-days are deleted.

setup() {
  # shellcheck source=../helpers/setup.bash
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env

  PRUNE="${REPO_ROOT}/scripts/onlooker-store-prune.mjs"
  LOGS="${ONLOOKER_DIR}/logs"
  EVENTS="${LOGS}/onlooker-events.jsonl"
  HEALTH="${LOGS}/hook-health.jsonl"
  mkdir -p "$LOGS"

  # 60 days apart, so OLD and MID never share a month; MID is 40 days back, so
  # it never shares one with now either.
  OLD_TS=$(relative_iso_days_ago 100)
  MID_TS=$(relative_iso_days_ago 40)
  NOW_TS=$(relative_iso_days_ago 0)
  OLD_MONTH="${OLD_TS:0:7}"
  MID_MONTH="${MID_TS:0:7}"
  NOW_MONTH="${NOW_TS:0:7}"
}

_line() {
  jq -cn --arg ts "$1" --arg id "$2" '{timestamp: $ts, event_type: "test.line.written", id: $id}'
}

_prune() {
  run node "$PRUNE" --dir "$ONLOOKER_DIR" --log-settle-ms 0 "$@"
}

_segment() {
  printf '%s/%s.%s.jsonl.gz' "$LOGS" "$1" "$2"
}

@test "splits a live log holding past months into monthly gzip segments" {
  {
    _line "$OLD_TS" a
    _line "$OLD_TS" b
    _line "$MID_TS" c
    _line "$NOW_TS" d
  } > "$EVENTS"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | jq -r .id | tr -d '\n')" = "ab" ] || return 1
  [ "$(gzip -dc "$(_segment onlooker-events "$MID_MONTH")" | jq -r .id)" = "c" ] || return 1
  [ "$(gzip -dc "$(_segment onlooker-events "$NOW_MONTH")" | jq -r .id)" = "d" ] || return 1
  [ ! -s "$EVENTS" ]
}

@test "leaves a live log alone while it holds only the current month" {
  _line "$NOW_TS" a > "$EVENTS"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(jq -r .id "$EVENTS")" = "a" ] || return 1
  [ -z "$(find "$LOGS" -name '*.gz')" ]
}

@test "rotates hook-health.jsonl the same way" {
  {
    _line "$OLD_TS" a
    _line "$NOW_TS" b
  } > "$HEALTH"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment hook-health "$OLD_MONTH")" | jq -r .id)" = "a" ] || return 1
  [ "$(gzip -dc "$(_segment hook-health "$NOW_MONTH")" | jq -r .id)" = "b" ]
}

@test "keeps a torn line with its neighbor instead of dropping it" {
  {
    _line "$OLD_TS" a
    printf '%s\n' '{"timestamp":"broken'
    _line "$NOW_TS" b
  } > "$EVENTS"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | wc -l | tr -d ' ')" -eq 2 ] || return 1
  gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | grep -qF '{"timestamp":"broken'
}

@test "adds to a month's existing segment instead of replacing it" {
  _line "$OLD_TS" first | gzip -c > "$(_segment onlooker-events "$OLD_MONTH")"
  _line "$OLD_TS" second > "$EVENTS"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | jq -r .id | tr '\n' ' ')" = "first second " ]
}

@test "finishes a rotation a crashed run left behind" {
  _line "$OLD_TS" orphan > "${LOGS}/onlooker-events.rotating-99999.jsonl"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | jq -r .id)" = "orphan" ] || return 1
  [ ! -f "${LOGS}/onlooker-events.rotating-99999.jsonl" ]
}

@test "deletes segments whose month ended before the logs retention window" {
  local ancient_month recent_month
  ancient_month=$(relative_iso_days_ago 200); ancient_month="${ancient_month:0:7}"
  recent_month="$MID_MONTH"
  printf 'x\n' | gzip -c > "$(_segment onlooker-events "$ancient_month")"
  printf 'x\n' | gzip -c > "$(_segment hook-health "$ancient_month")"
  printf 'x\n' | gzip -c > "$(_segment onlooker-events "$recent_month")"

  _prune --logs-retention-days 90
  [ "$status" -eq 0 ] || return 1

  [ ! -f "$(_segment onlooker-events "$ancient_month")" ] || return 1
  [ ! -f "$(_segment hook-health "$ancient_month")" ] || return 1
  [ -f "$(_segment onlooker-events "$recent_month")" ]
}

@test "never rotates a log whose lines carry no timestamp" {
  printf '{}\n{}\n' > "$EVENTS"

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(wc -l < "$EVENTS" | tr -d ' ')" -eq 2 ] || return 1
  [ -z "$(find "$LOGS" -name '*.gz')" ]
}

@test "dry run neither rotates nor deletes, but reports both" {
  local ancient_month
  ancient_month=$(relative_iso_days_ago 200); ancient_month="${ancient_month:0:7}"
  _line "$OLD_TS" a > "$EVENTS"
  printf 'x\n' | gzip -c > "$(_segment onlooker-events "$ancient_month")"

  _prune --dry-run --json
  [ "$status" -eq 0 ] || return 1

  [ "$(jq -r .id "$EVENTS")" = "a" ] || return 1
  [ -f "$(_segment onlooker-events "$ancient_month")" ] || return 1
  printf '%s' "$output" | jq -e '
    (.logs[] | select(.name == "onlooker-events") | .rotated == true and .segmentsDeleted == 1)
  ' >/dev/null
}

@test "reports rotation and retention in the JSON report" {
  _line "$OLD_TS" a > "$EVENTS"

  _prune --json
  [ "$status" -eq 0 ] || return 1

  printf '%s' "$output" | jq -e --arg m "$OLD_MONTH" '
    .logs | map(select(.name == "onlooker-events"))[0]
    | .rotated == true and .linesRotated == 1 and (.months == [$m])
  ' >/dev/null
}

# The scrub reads only the live log, so a secret written before redaction
# shipped would otherwise be sealed into a segment it never reaches.
@test "scrubs secrets out of event lines as it rotates them" {
  local token="ghp_$(printf 'a%.0s' {1..36})"
  jq -cn --arg ts "$OLD_TS" --arg cmd "git push https://${token}@github.com/o/r" \
    '{timestamp: $ts, event_type: "tool.bash.run", payload: {command: $cmd}}' > "$EVENTS"

  _prune
  [ "$status" -eq 0 ] || return 1

  ! gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | grep -qF "$token" || return 1
  gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | grep -qF '[REDACTED'
}

# Node's readline also ends a line at U+2028 and U+2029, which JSON allows raw
# inside a string. The real log has one: it came out as two broken lines.
@test "moves a line holding a raw U+2028 or U+2029 byte for byte" {
  printf '{"timestamp":"%s","payload":{"src":"a\xe2\x80\xa8b\xe2\x80\xa9c"}}\n' "$OLD_TS" > "$EVENTS"
  local want
  want=$(od -An -tx1 "$EVENTS")

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | od -An -tx1)" = "$want" ]
}

@test "moves a line that is not valid UTF-8 byte for byte" {
  printf '{"timestamp":"%s","payload":{"src":"\xff\xfe"}}\n' "$OLD_TS" > "$EVENTS"
  local want
  want=$(od -An -tx1 "$EVENTS")

  _prune
  [ "$status" -eq 0 ] || return 1

  [ "$(gzip -dc "$(_segment onlooker-events "$OLD_MONTH")" | od -An -tx1)" = "$want" ]
}
