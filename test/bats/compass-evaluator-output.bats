#!/usr/bin/env bats
#
# What compass does with the model's reply. ONL-36 and ONL-143.
#
# The evaluator forwarded model output into two places that cannot take
# arbitrary strings, and neither was validated:
#
#   primary_concern -> a closed schema enum. An off-enum value makes the payload
#                      invalid, and the emitter fails open (ADR-005), so the
#                      event is SILENTLY DROPPED -- compass denies a write and
#                      the bus has no record it did.
#   score           -> awk. It was interpolated into awk SOURCE, so a crafted
#                      score executed as awk code; and because awk reads a bare
#                      word as an uninitialized variable worth 0, an
#                      unvalidated non-numeric score silently became a 0 sample
#                      and dragged the mean toward a block.
#
# These drive the evaluator through a driver script that sets the same
# `set -uo pipefail` compass's HOOKS set, because the libs carry no `set` line
# of their own -- a bats file that merely sources them runs without set -u. See
# compass-config-int.bats for the full reasoning; the same constraint applies
# here even though these particular defects are not set -u dependent.
#
# compass_evaluate is called with its output redirected to a file rather than
# captured in $(...), so its printed payload can be inspected directly.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/compass"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

	export SESSION_ID="test-session-evaluator-output"
	mkdir -p "${ONLOOKER_DIR}/compass/sessions"
	cat > "${ONLOOKER_DIR}/compass/sessions/${SESSION_ID}.json" <<-EOF
		{
		  "session_id": "${SESSION_ID}",
		  "turn_check_count": 0,
		  "cooldown": [],
		  "circuit_breaker": {"state":"closed","consecutive_failures":0,"opened_at":null}
		}
	EOF

	GATE_CWD="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "${GATE_CWD}/.claude"
	LONG_CONTEXT="$(printf 'x%.0s' {1..200})"
	EVAL_OUT="${BATS_TEST_TMPDIR}/eval.json"

	# Where an injected awk system() call would land. Its ABSENCE is the
	# assertion in the injection test.
	INJECTION_MARKER="${BATS_TEST_TMPDIR}/INJECTED"

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	# Emits whatever the test puts in STUB_SCORE / STUB_CONCERN, so each case
	# controls exactly what the "model" returned. STUB_SCORES gives each sample
	# its own score instead: the samples run in parallel, so each claims the
	# next index with mkdir, which only one of them can win. STUB_RAW replaces
	# the reply outright, and STUB_LOG records how the nested call was started,
	# one file per sample so the parallel samples' lines cannot interleave.
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		prompt=$(cat)
		if [[ -n "${STUB_LOG:-}" ]]; then
			{
				printf 'MAX_THINKING_TOKENS=%s\n' "${MAX_THINKING_TOKENS-<unset>}"
				printf 'ARG=%s\n' "$@"
				printf 'PWD=%s\n' "$PWD"
				printf 'PWD_ENTRIES=%s\n' "$(ls -A)"
				printf 'PROMPT=%s\n' "$prompt"
			} > "${STUB_LOG}.$$"
		fi
		if [[ -n "${STUB_SCORES:-}" ]]; then
			read -r -a all <<<"$STUB_SCORES"
			n=0
			until mkdir "${STUB_SEQ}/${n}" 2>/dev/null; do n=$((n + 1)); done
			STUB_SCORE="${all[$n]}"
		fi
		# A failed call, as the real CLI fails: logged out, it prints the reason
		# on stdout and exits 1. STUB_STDERR puts it on stderr instead.
		if [[ -n "${STUB_FAIL:-}" ]]; then
			printf '%s\n' "$STUB_FAIL"
			exit 1
		fi
		if [[ -n "${STUB_STDERR:-}" ]]; then
			printf '%s\n' "$STUB_STDERR" >&2
			exit 1
		fi
		if [[ -n "${STUB_RAW:-}" ]]; then
			printf '%s\n' "$STUB_RAW"
			exit 0
		fi
		jq -cn --arg s "${STUB_SCORE:-0.9}" --arg c "${STUB_CONCERN:-none}" \
			'{score: $s, primary_concern: $c, one_line_rationale: "stub"}'
	STUB
	chmod +x "${STUB_BIN}/claude"
	stub_claude_json "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive-eval.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		for lib in compass-config compass-events compass-sanitizer \
		           compass-transcript compass-evaluator; do
			# shellcheck disable=SC1090
			source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/${lib}.sh"
		done
		compass_config_load "${GATE_CWD:-}"
		# The hook runs in the session's directory.
		cd "$GATE_CWD" || exit 1
		compass_evaluate "${GATE_TOOL:-Write}" "${GATE_PATH-/tmp/subject.txt}" "${GATE_OP:-write}" \
			"shall I refactor the parser?" "$GATE_CTX" "$SESSION_ID" > "$EVAL_OUT" || true
		printf 'EVAL_REACHED_END\n'
	DRV
	chmod +x "$DRIVER"
}

_evaluate() {
	run env PATH="${STUB_BIN}:${PATH}" \
		CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" ONLOOKER_DIR="$ONLOOKER_DIR" HOME="$HOME" \
		SESSION_ID="$SESSION_ID" GATE_CWD="$GATE_CWD" GATE_CTX="${GATE_CTX:-$LONG_CONTEXT}" \
		EVAL_OUT="$EVAL_OUT" \
		STUB_SCORE="${1:-0.9}" STUB_CONCERN="${2:-none}" \
		STUB_RAW="${STUB_RAW:-}" STUB_LOG="${STUB_LOG:-}" STUB_STDERR="${STUB_STDERR:-}" \
		STUB_FAIL="${STUB_FAIL:-}" STUB_SCORES="${STUB_SCORES:-}" \
		STUB_SEQ="$(mktemp -d "${BATS_TEST_TMPDIR}/seq.XXXXXX")" \
		CLAUDE_CODE_EXECPATH="${CLAUDE_CODE_EXECPATH:-}" \
		GATE_TOOL="${GATE_TOOL:-Write}" GATE_PATH="${GATE_PATH-/tmp/subject.txt}" \
		GATE_OP="${GATE_OP:-write}" MAX_THINKING_TOKENS=128000 \
		bash "$DRIVER"
}

# --- sanity -----------------------------------------------------------------
# Without this, a driver or stub broken for any unrelated reason would make
# every test below fail and look exactly like a missing guard.
@test "a well-formed model reply still produces a usable evaluation" {
	_evaluate 0.9 scope
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.decision == "pass" and .confidence == 0.9 and .primary_concern == "scope"' \
		"$EVAL_OUT" >/dev/null
}

# --- ONL-36: the enum -------------------------------------------------------

@test "an off-enum primary_concern is clamped to none, not forwarded" {
	# "ambiguous_scope" is the value that surfaced this -- plausible-looking,
	# and not one of the five the schema allows. Forwarded, it makes the payload
	# invalid and the fail-open emitter drops the event entirely.
	_evaluate 0.9 ambiguous_scope
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.primary_concern == "none"' "$EVAL_OUT" >/dev/null
}

@test "each of the five allowed concerns still passes through unchanged" {
	local c
	for c in scope target context destructive none; do
		_evaluate 0.9 "$c"
		jq -e --arg c "$c" '.primary_concern == $c' "$EVAL_OUT" >/dev/null || {
			echo "concern $c was not preserved"
			return 1
		}
	done
}

# --- ONL-143: the score -----------------------------------------------------

@test "a non-numeric score is discarded, not silently read as zero" {
	# awk assigns a bare word the value 0, so unvalidated this became a 0 sample
	# and dragged the mean toward a block with nothing logged. Discarding is the
	# honest outcome: min_valid_samples already exists to say "too few usable
	# samples", whereas a coerced 0 would be invented data.
	_evaluate high none
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.error == "insufficient_valid_samples" and .sample_count == 0' \
		"$EVAL_OUT" >/dev/null
}

@test "an out-of-range score is discarded so confidence cannot leave 0..1" {
	# confidence IS the mean, and the schema constrains it to 0..1. A score of 5
	# produced confidence 5.0000, an invalid payload, and another silently
	# dropped event -- ONL-36's complaint by a second route.
	_evaluate 5 none
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.error == "insufficient_valid_samples"' "$EVAL_OUT" >/dev/null || return 1
	# And nothing out of range leaked into the payload.
	jq -e '.confidence == null or (.confidence >= 0 and .confidence <= 1)' \
		"$EVAL_OUT" >/dev/null
}

@test "a crafted score does not execute as awk code" {
	# The scores were interpolated into awk SOURCE, so this ran. awk offers
	# system(), which makes it command execution rather than stray output.
	# Measured before the fix: the marker file appeared.
	#
	# A harmless touch into the test's own tmpdir, asserted by ABSENCE.
	_evaluate "0; system(\"touch ${INJECTION_MARKER}\")" none
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1

	[ ! -f "$INJECTION_MARKER" ] || {
		echo "awk executed model-supplied text: $INJECTION_MARKER was created"
		return 1
	}

	# And the sample was refused rather than coerced to the leading 0.
	jq -e '.error == "insufficient_valid_samples"' "$EVAL_OUT" >/dev/null
}

@test "a decimal with no leading digit is accepted" {
	# ".5" is a plausible thing for a model to emit and is a valid 0..1 score.
	# Pinning it so the validating regex is not tightened into rejecting it.
	_evaluate .5 none
	jq -e '.confidence == 0.5' "$EVAL_OUT" >/dev/null
}

# --- ONL-310: the nested call and its reply ---------------------------------

@test "a reply with prose after the JSON is still a usable sample" {
	# Haiku often follows the object with a paragraph explaining its score.
	# Parsing the whole reply as JSON threw every such sample away.
	STUB_RAW=$'```json\n{\n  "score": 0.8,\n  "primary_concern": "none",\n  "one_line_rationale": "clear"\n}\n```\n\nThe prior turn states the intent plainly.' \
		_evaluate
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.decision == "pass" and .confidence == 0.8 and .sample_count == 5' \
		"$EVAL_OUT" >/dev/null
}

@test "a reply with no JSON object is still discarded" {
	STUB_RAW='I cannot evaluate this request.' _evaluate
	jq -e '.error == "insufficient_valid_samples"' "$EVAL_OUT" >/dev/null
}

@test "the nested call runs without thinking and without the user's settings" {
	# The user's settings export MAX_THINKING_TOKENS, which every hook
	# inherits, and the nested session reloads it from those settings. A
	# sample then spent 600-1,000 tokens thinking and took 11-17s against an
	# 8s limit, so no evaluation completed for a month.
	STUB_LOG="${BATS_TEST_TMPDIR}/stub.log" _evaluate 0.9 none
	local logs=("${BATS_TEST_TMPDIR}"/stub.log.*) log
	[ "${#logs[@]}" -eq 5 ] || return 1
	for log in "${logs[@]}"; do
		grep -qx 'MAX_THINKING_TOKENS=0' "$log" || return 1
		grep -A1 -x 'ARG=--setting-sources' "$log" | grep -qx 'ARG=' || return 1
		grep -qx 'ARG=--strict-mcp-config' "$log" || return 1
	done
}

@test "too few usable samples is an error even when error_policy is open" {
	# The policy is the gate's to apply. Answering "pass" here made the gate
	# log 705 evaluator failures as compass.check.passed with confidence 0.
	printf '%s\n' '{"compass":{"error_policy":"open"}}' > "${GATE_CWD}/.claude/settings.json"
	_evaluate high none
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.decision == "error" and .error == "insufficient_valid_samples"' \
		"$EVAL_OUT" >/dev/null
}

@test "a Bash check shows the evaluator the command as the tool input" {
	# The command only reached the context excerpt, and tool_input said
	# "path:" with nothing after it, so the model scored ordinary commands
	# 0.0 as a write with no target.
	GATE_TOOL=Bash GATE_PATH="" GATE_OP=bash_write \
		GATE_CTX='git commit -m "fix(warden): stop closing the gate on ordinary source files"' \
		STUB_LOG="${BATS_TEST_TMPDIR}/stub.log" _evaluate 0.9 none
	local logs=("${BATS_TEST_TMPDIR}"/stub.log.*)
	grep -q '^command: git commit -m "fix(warden)' "${logs[0]}" || return 1
	! grep -q '^path: *$' "${logs[0]}"
}

# --- ONL-330: which claude, and why it failed --------------------------------

# _running_claude: a second stub, off PATH, standing in for the binary Claude
# Code names in CLAUDE_CODE_EXECPATH. It answers a score the PATH stub never
# does, so the verdict shows which one ran.
_running_claude() {
	local bin="${BATS_TEST_TMPDIR}/running/claude"
	mkdir -p "${bin%/*}"
	printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' \
		'printf "%s\n" "{\"score\":0.77,\"primary_concern\":\"none\",\"one_line_rationale\":\"running\"}"' > "$bin"
	chmod +x "$bin"
	stub_claude_json "$bin"
	printf '%s' "$bin"
}

@test "the nested call runs the claude that is running this session" {
	# On this machine `claude` in a shell is an account picker, and ~/.claude is
	# logged out. A bare `claude` resolved through PATH works only by luck.
	CLAUDE_CODE_EXECPATH="$(_running_claude)" _evaluate 0.9 none
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.decision == "pass" and .confidence == 0.77' "$EVAL_OUT" >/dev/null
}

@test "without a usable CLAUDE_CODE_EXECPATH the nested call uses claude on PATH" {
	CLAUDE_CODE_EXECPATH="${BATS_TEST_TMPDIR}/no-such/claude" _evaluate 0.9 none
	jq -e '.decision == "pass" and .confidence == 0.9' "$EVAL_OUT" >/dev/null
}

@test "a failed nested call says why in the evaluator's error" {
	# On 2026-12-08 this was thrown away, and compass could only report
	# sampler_error while it blocked every Bash call. Measured against the
	# real CLI under a logged-out account: the reason is on stdout, exit 1.
	STUB_FAIL='Not logged in · Please run /login' _evaluate
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.decision == "error" and .detail == "Not logged in · Please run /login"' \
		"$EVAL_OUT" >/dev/null
}

@test "a failure reported on stderr is kept too" {
	STUB_STDERR="error: unknown option '--max-tokens'" _evaluate
	jq -e '.detail == "error: unknown option '"'"'--max-tokens'"'"'"' "$EVAL_OUT" >/dev/null
}

# --- ONL-334: what the evaluator is told, and where it runs -------------------
#
# Replaying a progress.md ledger write from the WebMaterials session scored 0.2
# on all 20 samples. Labeled as context, the write's content read as missing,
# and the nested claude judged the path against its own working directory,
# which it names in its system prompt. Labeled and run from an empty
# directory, the same write scored 0.8-0.95.

@test "the prompt labels the excerpt as what the tool call will write" {
	STUB_LOG="${BATS_TEST_TMPDIR}/stub.log" _evaluate 0.9 none
	local logs=("${BATS_TEST_TMPDIR}"/stub.log.*)
	grep -qx '<content_being_written>' "${logs[0]}" || return 1
	grep -qx '</content_being_written>' "${logs[0]}" || return 1
	! grep -q 'context_excerpt' "${logs[0]}"
}

@test "the nested call runs from an empty directory, not the session's" {
	: > "${GATE_CWD}/package.json"
	STUB_LOG="${BATS_TEST_TMPDIR}/stub.log" _evaluate 0.9 none
	local logs=("${BATS_TEST_TMPDIR}"/stub.log.*) log
	[ "${#logs[@]}" -eq 5 ] || return 1
	for log in "${logs[@]}"; do
		grep -qx 'PWD_ENTRIES=' "$log" || { cat "$log"; return 1; }
		! grep -qx "PWD=${GATE_CWD}" "$log" || return 1
	done
}

# --- ONL-334: one outlier among the samples ----------------------------------
#
# Compass blocks when the samples disagree, which is the point when they split.
# It also blocked when four agreed and one didn't: 0.95 x4 and 0.0 has a spread
# of 0.38. With four or more valid samples, the one farthest from the median is
# set aside before the average and spread are computed.

@test "one sample far from the rest does not block a passing result" {
	STUB_SCORES="0.95 0.95 0.0 0.95 0.95" _evaluate
	[[ "$output" == *"EVAL_REACHED_END"* ]] || return 1
	jq -e '.decision == "pass" and .confidence == 0.95 and .stddev == 0' \
		"$EVAL_OUT" >/dev/null || { cat "$EVAL_OUT"; return 1; }
}

@test "the replayed ledger write's split passes once its outlier is set aside" {
	# A real run of the labeled prompt, before the empty directory: one sample
	# still judged the path against the hook's repo.
	STUB_SCORES="0.95 0.95 0.95 0.6 0.2" _evaluate
	jq -e '.decision == "pass"' "$EVAL_OUT" >/dev/null || { cat "$EVAL_OUT"; return 1; }
}

@test "two samples against three still blocks" {
	STUB_SCORES="0.95 0.2 0.95 0.2 0.95" _evaluate
	jq -e '.decision == "fail"' "$EVAL_OUT" >/dev/null || { cat "$EVAL_OUT"; return 1; }
}

@test "with three samples, none is set aside" {
	printf '%s\n' '{"compass":{"evaluator":{"n":3}}}' > "${GATE_CWD}/.claude/settings.json"
	STUB_SCORES="0.95 0.0 0.95" _evaluate
	jq -e '.decision == "fail" and .sample_count == 3' "$EVAL_OUT" >/dev/null \
		|| { cat "$EVAL_OUT"; return 1; }
}

@test "a low outlier among low scores is set aside but still blocks" {
	# Leaving a sample out must not turn a block into a pass on its own.
	STUB_SCORES="0.3 0.3 0.95 0.3 0.3" _evaluate
	jq -e '.decision == "fail" and .confidence == 0.3' "$EVAL_OUT" >/dev/null \
		|| { cat "$EVAL_OUT"; return 1; }
}
