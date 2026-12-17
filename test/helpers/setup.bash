#!/usr/bin/env bash
# Shared setup for Onlooker ecosystem bats tests.

# Repo root: test/helpers -> test -> repo
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export REPO_ROOT

# BATS_TEST_TMPDIR may be unset during setup_file on some runners; ensure a temp base.
#
# mktemp, not a name derived from BATS_SUITE_TEST_NUMBER (ONL-61). Under `-j`
# two files run concurrently in separate processes, and nothing stops them
# computing the same suite test number. This directory becomes TEST_HOME,
# ONLOOKER_DIR and every artifact path a test asserts on, so a collision means
# one file counting another's leftovers. That is what made
# librarian-session-end.bats:181 fail intermittently in CI and nowhere else:
# `[ "${#proposals[@]}" -eq 2 ]` saw a proposals directory it did not own.
#
# The flake never reproduced locally because bats only leaves BATS_TEST_TMPDIR
# unset on some runners, so the fallback -- the whole bug -- was unreachable
# here. test/bats/setup-helper-isolation.bats forces it and pins this.
if [[ -z "${BATS_TEST_TMPDIR:-}" ]]; then
  BATS_TEST_TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/onlooker-bats-XXXXXXXX" 2>/dev/null)" \
    || BATS_TEST_TMPDIR="${TMPDIR:-/tmp}/onlooker-bats-$$-${BATS_SUITE_TEST_NUMBER:-0}"
  export BATS_TEST_TMPDIR
  mkdir -p "$BATS_TEST_TMPDIR"
fi

# Isolate all filesystem side effects under BATS_TEST_TMPDIR.
setup_test_env() {
  export TEST_HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "$TEST_HOME"

  export HOME="$TEST_HOME"
  export ONLOOKER_DIR="${TEST_HOME}/.onlooker"
  export CLAUDE_HOME="${TEST_HOME}/.claude"
  export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}"

  # Sever git from the developer's global config. Otherwise XDG_CONFIG_HOME
  # (which is exported by the parent shell and not affected by reassigning
  # HOME) leaks `commit.gpgsign = true` and the per-test signingkey path
  # into git-driven tests like worktree-tracker, where there's no SSH key
  # in the isolated $TEST_HOME and `git worktree add` fails to sign.
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_SYSTEM=/dev/null
  unset XDG_CONFIG_HOME

  # validate-path.sh derives these from ONLOOKER_DIR but lets an explicit value
  # win (ecosystem-449.6). Clear them so a value inherited from the developer's
  # shell cannot outlive the temp home we just built — without this, an isolated
  # test could write into the real ~/.onlooker and nothing would fail.
  unset ONLOOKER_SESSION_TRACKERS_DIR ONLOOKER_SESSION_HISTORY_DIR \
        ONLOOKER_SESSION_SUMMARIES_DIR ONLOOKER_COMPACT_TRACKERS_DIR \
        ONLOOKER_METRICS_DIR ONLOOKER_EVENTS_LOG ONLOOKER_HOOK_HEALTH_LOG

  # Same reasoning for the config dir. CLAUDE_HOME is set above so the
  # fallback chain in validate-path.sh short-circuits before reaching this,
  # but a test that unsets CLAUDE_HOME would otherwise inherit the developer's
  # real CLAUDE_CONFIG_DIR and read their actual memory store.
  unset CLAUDE_CONFIG_DIR

  # Nested `claude -p` calls run the binary Claude Code names here (ONL-330).
  # Tests stub `claude` on PATH, so a suite run inside a Claude session would
  # otherwise call the real model.
  unset CLAUDE_CODE_EXECPATH
}

# Produce an ISO-8601 UTC timestamp offset from "now" by N days into the past.
# Positive N = N days ago, 0 = now, negative N = N days in the future.
#
# Use this for any fixture whose date must fall inside a relative window the
# code computes from "now" (e.g. a "now - lookback_days" scan window). A
# hardcoded ISO date silently ages out of such a window and turns the test
# into a time bomb that passes today and fails on some future date. Always
# date those fixtures relative to now.
#
# Uses python3 (already a hook dependency) for portable date math — `date -d`
# vs `date -v` diverges between GNU and BSD/macOS.
#
# Usage: created_at=$(relative_iso_days_ago 1)   # yesterday, UTC
relative_iso_days_ago() {
  local days="${1:-0}"
  python3 -c '
import datetime, sys
delta = datetime.timedelta(days=int(sys.argv[1]))
now = datetime.datetime.now(datetime.timezone.utc)
print((now - delta).strftime("%Y-%m-%dT%H:%M:%SZ"))
' "$days"
}

# Source validate-path.sh with test env vars already set.
load_validate_path() {
  setup_test_env
  # shellcheck disable=SC1091
  source "${REPO_ROOT}/scripts/lib/validate-path.sh"

  mkdir -p \
    "$(dirname "$ONLOOKER_EVENTS_LOG")" \
    "$ONLOOKER_SESSION_TRACKERS_DIR" \
    "$ONLOOKER_SESSION_HISTORY_DIR" \
    "$ONLOOKER_SESSION_SUMMARIES_DIR" \
    "$ONLOOKER_COMPACT_TRACKERS_DIR" \
    "$ONLOOKER_METRICS_DIR"
}

# Run a command that is expected to fail schema validation, without recording
# the deliberate rejection in the suite-wide emission report.
#
# The report exists so a payload that drifts from the schema turns CI red. A
# test that deliberately emits an invalid payload would otherwise write a
# valid:false line indistinguishable from real drift, making the gate
# permanently red from intentional tests. Unsetting the report directory for
# the duration keeps the negative test honest — it still asserts the emitter
# rejects — without polluting the gate.
#
# It also turns validation on for the call. The emitter validates only under
# ONLOOKER_VALIDATE=1 (ADR-005), which scripts/test/run-bats.sh sets for the
# suite; a file run with bare `bats` while iterating had it off, so every
# rejection these tests assert went unasserted and failed as if the change
# under work had broken it (ONL-205).
#
# Sets $status and $output exactly as bats' `run` does.
#
# Usage: expect_emission_rejected <command> [args...]
expect_emission_rejected() {
  local saved="${ONLOOKER_TEST_REPORT_DIR:-}"
  local saved_validate="${ONLOOKER_VALIDATE-__unset__}"
  unset ONLOOKER_TEST_REPORT_DIR
  export ONLOOKER_VALIDATE=1
  run "$@"
  if [ -n "$saved" ]; then
    export ONLOOKER_TEST_REPORT_DIR="$saved"
  fi
  if [ "$saved_validate" = "__unset__" ]; then
    unset ONLOOKER_VALIDATE
  else
    export ONLOOKER_VALIDATE="$saved_validate"
  fi
}

# Wait until at least <want> events of <event_type> are in $ONLOOKER_EVENTS_LOG.
#
# For events a hook emits from a detached process, which can land after the hook
# returns -- librarian's candidate.dropped, for one (ONL-225). Polling for the
# event itself, rather than for the process, asserts the side effect a consumer
# would see. Before asserting an event's ABSENCE, wait for a sibling the same
# process emits, or an empty log passes the check without testing anything.
#
# Returns 1 after <timeout_s> seconds (default 30).
#
# Usage: await_events <event_type> <want> [timeout_s]
await_events() {
  local type="$1" want="$2" timeout_s="${3:-30}" i n
  for ((i = 0; i < timeout_s * 10; i++)); do
    n=$(grep -c "\"event_type\":\"${type}\"" "$ONLOOKER_EVENTS_LOG" 2>/dev/null || true)
    [ "${n:-0}" -ge "$want" ] && return 0
    sleep 0.1
  done
  echo "await_events: wanted ${want} ${type}, saw ${n:-0} after ${timeout_s}s" >&2
  return 1
}

# Make a `claude` stub that prints plain text answer the way the real CLI does
# under --output-format json, which every plugin call now passes through
# onlooker_llm_call (ONL-375).
#
# The text stub keeps its own logic: it moves to <stub>.text, and <stub> runs
# it with the same arguments and stdin, then wraps what it printed in a result
# object -- is_error when it exited non-zero, and its exit code kept. Called
# without --output-format json, the wrapper passes the text through unchanged.
# Token counts are zero; a test about tokens writes its own JSON instead.
#
# Usage: stub_claude_json <stub_path>
stub_claude_json() {
  local stub="$1"
  [ -f "$stub" ] || { echo "stub_claude_json: no stub at ${stub}" >&2; return 1; }
  mv "$stub" "${stub}.text"
  cat > "$stub" <<'WRAP'
#!/usr/bin/env bash
json=0 prev=""
for arg in "$@"; do
  [ "$prev" = "--output-format" ] && [ "$arg" = "json" ] && json=1
  prev="$arg"
done
out=$("${BASH_SOURCE[0]}.text" "$@")
rc=$?
if [ "$json" -eq 0 ]; then
  printf '%s' "$out"
  exit "$rc"
fi
jq -cn --arg r "$out" --argjson rc "$rc" '{
  type: "result", subtype: "success", is_error: ($rc != 0), num_turns: 1,
  result: $r,
  usage: {input_tokens: 0, cache_creation_input_tokens: 0, cache_read_input_tokens: 0,
          output_tokens: 0,
          cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 0}},
  modelUsage: {}
}'
exit "$rc"
WRAP
  chmod +x "$stub" "${stub}.text"
}
