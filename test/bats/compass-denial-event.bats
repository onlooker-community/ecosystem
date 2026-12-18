#!/usr/bin/env bats

# A block must not be reported as a skip (ecosystem-449.45 defect 3).
#
# When the evaluator errored, the gate emitted compass.check.skipped with reason
# "sampler_error" and THEN decided whether to allow or block. So on the
# fail-closed path the bus said compass declined to act when in fact it had
# denied the tool call — anyone reading the log concluded compass did nothing.
#
# It could not say otherwise: compass.check.failed required confidence and
# stddev as numbers, and an evaluator that failed has neither. Emitting 0/0
# would assert a measured zero rather than an absent measurement, which is a
# different and worse claim. Schema 2.21.0 makes both nullable and adds a
# reason (ecosystem-449.52 gap 2), so the denial now has a truthful event.
#
# ONL-192 moved both shapes again. Whether the error policy allowed or denied
# the call, the evaluator failed, and a consumer that keeps only event types
# read the old pair as a skip or a verdict. Both are now compass.check.errored,
# and `blocked` records what the policy did. compass.check.failed is left to
# mean what it says: the evaluator measured the write and found it unclear.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	load_validate_path

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-config.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-events.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-sanitizer.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-transcript.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-evaluator.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/compass-gate.sh"

	compass_config_load ""

	export SESSION_ID="test-session-denial"
	STATE_FILE="${ONLOOKER_DIR}/compass/sessions/${SESSION_ID}.json"

	# Long enough to clear min_context_chars (80).
	LONG_CONTEXT="$(printf 'z%.0s' {1..200})"
}

_seed_state() {
	local failures="${1:-0}"
	mkdir -p "${ONLOOKER_DIR}/compass/sessions"
	jq -n --arg sid "$SESSION_ID" --argjson f "$failures" \
		'{
			session_id: $sid,
			turn_check_count: 0,
			cooldown: [],
			circuit_breaker: {state: "closed", consecutive_failures: $f, opened_at: null}
		}' > "$STATE_FILE"
}

_stub_evaluator_error() {
	compass_evaluate() {
		printf '{"decision":"error","confidence":null,"stddev":null,"primary_concern":"none","rationale":"stub error","sample_count":0}'
		return 1
	}
	export -f compass_evaluate
}

_stub_evaluator_low_confidence() {
	compass_evaluate() {
		printf '{"decision":"fail","confidence":0.2,"stddev":0.05,"primary_concern":"scope","rationale":"unclear","sample_count":5}'
		return 0
	}
	export -f compass_evaluate
}

# Last event of a given type, or empty.
_last_event() {
	grep "\"event_type\":\"$1\"" "$ONLOOKER_EVENTS_LOG" 2>/dev/null | tail -n 1
}

@test "an evaluator error that denies emits errored, not failed or skipped" {
	# The headline. Below the breaker threshold, so error_policy closed blocks.
	_seed_state 0
	_stub_evaluator_error

	run compass_run_gate "Write" "/tmp/denial-a.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1

	# It really did deny — otherwise this test proves nothing about denials.
	printf '%s' "$output" | jq -e \
		'.hookSpecificOutput.permissionDecision == "deny"' >/dev/null || return 1

	[[ -n "$(_last_event compass.check.errored)" ]] || return 1
	[[ -z "$(_last_event compass.check.failed)" ]] || return 1
	[[ -z "$(_last_event compass.check.skipped)" ]] || return 1
}

@test "the denial says it blocked" {
	_seed_state 0
	_stub_evaluator_error

	run compass_run_gate "Write" "/tmp/denial-b.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1

	local ev
	ev=$(_last_event compass.check.errored)
	[[ -n "$ev" ]] || return 1
	printf '%s' "$ev" | jq -e '.payload.blocked == true' >/dev/null || return 1
	printf '%s' "$ev" | jq -e '.payload.reason == "sampler_error"' >/dev/null
}

@test "an evaluator error that allows is errored, and says it did not block" {
	# The breaker trips on this call and open_behavior is fail_open, so the
	# write proceeds. The fix must not relabel an allowed call as a denial.
	_seed_state 2
	_stub_evaluator_error

	run compass_run_gate "Write" "/tmp/denial-c.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1
	# Allow is signaled by empty stdout.
	[ -z "$output" ] || return 1

	[[ -z "$(_last_event compass.check.skipped)" ]] || return 1
	[[ -z "$(_last_event compass.check.failed)" ]] || return 1
	_last_event compass.check.errored | jq -e '.payload.blocked == false' >/dev/null
}

@test "a measured denial still carries its numbers and no reason of its own" {
	# Regression pin. Existing emitters send numbers; the schema change is
	# additive and must not disturb them.
	_seed_state 0
	_stub_evaluator_low_confidence

	run compass_run_gate "Write" "/tmp/denial-d.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1

	local ev
	ev=$(_last_event compass.check.failed)
	[[ -n "$ev" ]] || return 1
	printf '%s' "$ev" | jq -e '.payload.confidence == 0.2' >/dev/null || return 1
	printf '%s' "$ev" | jq -e '.payload.stddev == 0.05' >/dev/null
}

# --- ONL-310: the real evaluator behind the gate ------------------------------
#
# The tests above stub compass_evaluate. These run the real one against a
# `claude` stub, because the evaluator itself turned "too few samples" into a
# pass under error_policy open, and a stubbed evaluator cannot show that.

# _stub_claude <body>: put a `claude` on PATH that runs <body> after reading
# the prompt.
_stub_claude() {
	local bin="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$bin"
	printf '#!/usr/bin/env bash\ncat >/dev/null\n%s\n' "$1" > "${bin}/claude"
	chmod +x "${bin}/claude"
	stub_claude_json "${bin}/claude"
	PATH="${bin}:${PATH}"
}

# _settings <json>: user-level compass settings, then reload.
_settings() {
	mkdir -p "$CLAUDE_HOME"
	printf '%s\n' "$1" > "${CLAUDE_HOME}/settings.json"
	compass_config_load ""
}

@test "an evaluator error that error_policy open allows is errored, never passed" {
	_seed_state 0
	_settings '{"compass":{"error_policy":"open"}}'
	_stub_claude 'echo "I cannot evaluate this."'

	run compass_run_gate "Write" "/tmp/denial-e.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1
	[ -z "$output" ] || return 1

	[[ -z "$(_last_event compass.check.passed)" ]] || return 1
	_last_event compass.check.errored | jq -e '.payload.blocked == false' >/dev/null
}

@test "a sample that outlives its time limit counts as an error, and closed blocks" {
	_seed_state 0
	_settings '{"compass":{"error_policy":"closed","evaluator":{"sample_timeout_seconds":1}}}'
	_stub_claude 'sleep 5; echo "{\"score\": 0.9, \"primary_concern\": \"none\", \"one_line_rationale\": \"late\"}"'

	SECONDS=0
	run compass_run_gate "Write" "/tmp/denial-f.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1
	# The samples run in parallel, so the whole check is bounded by one limit.
	# Five samples one after another would take 5s or more, and an unenforced
	# limit 5s for the stub's sleep, so < 5 still catches both. It was < 4,
	# which a loaded CI runner crossed at about 1.7s of real work (ONL-375).
	(( SECONDS < 5 )) || { echo "check took ${SECONDS}s"; return 1; }

	printf '%s' "$output" | jq -e \
		'.hookSpecificOutput.permissionDecision == "deny"' >/dev/null || return 1
	_last_event compass.check.errored | jq -e '.payload.blocked == true' >/dev/null
}

# --- ONL-330: what the block says when the evaluator could not run ------------

_block_reason() { printf '%s' "$output" | jq -r '.hookSpecificOutput.permissionDecisionReason'; }

@test "a block from an evaluator that could not run says why, and is no verdict" {
	# 2026-12-08: the nested call failed right after a /login, and the block
	# said "low confidence and high evaluator disagreement" with no numbers.
	_seed_state 0
	_settings '{"compass":{"error_policy":"closed"}}'
	# As the real CLI fails when logged out: the reason on stdout, exit 1.
	_stub_claude 'echo "Not logged in · Please run /login"; exit 1'

	run compass_run_gate "Bash" "" "bash_write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1
	printf '%s' "$output" | jq -e \
		'.hookSpecificOutput.permissionDecision == "deny"' >/dev/null || return 1

	local reason
	reason=$(_block_reason)
	[[ "$reason" == *"evaluator could not run"* ]] || return 1
	[[ "$reason" == *"Not logged in · Please run /login"* ]] || return 1
	[[ "$reason" == *"compass: proceed"* ]] || return 1
	[[ "$reason" != *"disagreement"* ]] || return 1
	[[ "$reason" != *"Confidence:"* ]] || return 1
}

@test "a block from a timed-out evaluator says it timed out" {
	_seed_state 0
	_settings '{"compass":{"error_policy":"closed","evaluator":{"sample_timeout_seconds":1}}}'
	_stub_claude 'sleep 5'

	run compass_run_gate "Write" "/tmp/denial-h.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1
	[[ "$(_block_reason)" == *"timed out after 1s"* ]]
}

@test "a sample that outlives its time limit under error_policy open is errored, not blocked" {
	_seed_state 0
	_settings '{"compass":{"error_policy":"open","evaluator":{"sample_timeout_seconds":1}}}'
	_stub_claude 'sleep 5; echo "{\"score\": 0.9, \"primary_concern\": \"none\", \"one_line_rationale\": \"late\"}"'

	run compass_run_gate "Write" "/tmp/denial-g.txt" "write" \
		"$LONG_CONTEXT" "$SESSION_ID" "" ""
	[ "$status" -eq 0 ] || return 1
	[ -z "$output" ] || return 1

	[[ -z "$(_last_event compass.check.passed)" ]] || return 1
	_last_event compass.check.errored | jq -e '.payload.blocked == false' >/dev/null
}
