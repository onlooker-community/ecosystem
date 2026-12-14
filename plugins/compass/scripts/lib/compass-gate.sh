#!/usr/bin/env bash
# Shared evaluation pipeline for Compass.
#
# Called by compass-pre-tool-use.sh (Write/Edit/MultiEdit) and
# compass-bash-gate.sh (Bash write commands). Contains all gate logic:
#   1. Skip-glob filter
#   2. Dir+stem cooldown check
#   3. Turn budget check
#   4. Context minimum check
#   5. Skip sentinel check
#   6. Symbolic skip layer (reply-to-question pattern)
#   7. Input sanitization
#   8. Prior-turn transcript read
#   9. N=5 parallel evaluator
#  10. Intervention UX on block
#
# Exposes:
#   compass_run_gate <tool_name> <file_path> <operation> \
#                   <context_or_command> <session_id> <cwd>
#
# Hook contract (Claude Code PreToolUse protocol):
#   - Always exits 0.
#   - To block: write a hookSpecificOutput deny payload to stdout before
#     returning, with hookEventName "PreToolUse" and permissionDecision
#     "deny". This is the only documented way to deny a PreToolUse call; the
#     legacy top-level {"decision":"block"} shape also works today but is
#     undocumented, so it could be dropped without notice and silently turn
#     this gate into a no-op. Pinned by test/bats/gate-block-contract.bats.
#   - To allow: write nothing to stdout.

# A user message this short or shorter is a reply, and goes to the evaluator
# with the assistant message it answers. "yes please", "go ahead with option
# 2" and "sounds good, do it" fit; a request that explains itself rarely does.
_COMPASS_SHORT_REPLY_CHARS=200

# -----------------------------------------------------------------------
# Helper: update session state (turn_check_count, circuit_breaker).
# -----------------------------------------------------------------------

_compass_state_file() {
	local session_id="$1"
	local onlooker_dir="${ONLOOKER_DIR:-${HOME}/.onlooker}"
	printf '%s' "${onlooker_dir}/compass/sessions/${session_id}.json"
}

_compass_state_get() {
	local session_id="$1"
	local jq_path="$2"
	local state_file
	state_file=$(_compass_state_file "$session_id")
	[[ -f "$state_file" ]] || { printf ''; return 1; }
	jq -r "${jq_path} // empty" "$state_file" 2>/dev/null
}

# The default state document for the create-on-demand path below. It mirrors the
# one compass-session-start.sh writes; the two are separate because SessionStart
# does not source this lib. test/bats/compass-state-on-demand.bats pins them to
# the same shape so the copies cannot drift.
_compass_state_default() {
	local session_id="$1"
	jq -n --arg sid "$session_id" \
		'{
			session_id: $sid,
			turn_check_count: 0,
			cooldown: [],
			circuit_breaker: {state: "closed", consecutive_failures: 0, opened_at: null}
		}' 2>/dev/null
}

_compass_state_update() {
	local session_id="$1"
	local jq_expr="$2"
	local state_file
	state_file=$(_compass_state_file "$session_id")
	# Create on demand rather than refusing. compass-session-start seeds this
	# file, but a session already running when compass is enabled never ran it —
	# and this rollout enables plugins mid-session as a matter of course. Every
	# caller swallowed the old `return 1`, so failures could not accumulate and
	# the turn count could not rise: the circuit breaker and the turn budget
	# were both disabled at once, which is what turned one evaluator outage into
	# a session locked out of every write-class tool (ecosystem-449.45 defect 1).
	# scribe-capture.sh:66-73 is the same pattern for the same reason.
	if [[ ! -f "$state_file" ]]; then
		mkdir -p "${state_file%/*}" 2>/dev/null || return 1
		_compass_state_default "$session_id" > "$state_file" 2>/dev/null || return 1
		[[ -s "$state_file" ]] || return 1
	fi
	local updated
	updated=$(jq "$jq_expr" "$state_file" 2>/dev/null) || return 1
	[[ -n "$updated" ]] && printf '%s' "$updated" > "$state_file"
}

_compass_increment_turn_count() {
	local session_id="$1"
	_compass_state_update "$session_id" '.turn_check_count += 1'
}

_compass_record_failure() {
	local session_id="$1"
	_compass_state_update "$session_id" '
		.circuit_breaker.consecutive_failures += 1
	'
}

_compass_reset_failures() {
	local session_id="$1"
	_compass_state_update "$session_id" '
		.circuit_breaker.consecutive_failures = 0
	'
}

_compass_open_circuit() {
	local session_id="$1"
	local now
	now=$(date +%s 2>/dev/null) || now=0
	_compass_state_update "$session_id" \
		--argjson now "$now" \
		'.circuit_breaker.state = "open" | .circuit_breaker.opened_at = $now' \
		2>/dev/null || \
	_compass_state_update "$session_id" \
		".circuit_breaker.state = \"open\" | .circuit_breaker.opened_at = ${now}"
}

# -----------------------------------------------------------------------
# Helper: glob matching for skip_globs.
# -----------------------------------------------------------------------
_compass_matches_skip_glob() {
	local file_path="$1"
	local globs_json="$2"
	[[ -z "$file_path" || -z "$globs_json" ]] && return 1

	# Bash 3.2 (macOS) lacks mapfile, so stream via read-while.
	local glob pattern
	while IFS= read -r glob; do
		[[ -z "$glob" ]] && continue
		# Translate ** → .*  and *  → [^/]* for simple prefix/suffix matching.
		pattern="${glob//\*\*/DOUBLE_STAR}"
		pattern="${pattern//\*/[^/]*}"
		pattern="${pattern//DOUBLE_STAR/.*}"
		if [[ "$file_path" =~ $pattern ]]; then
			return 0
		fi
	done < <(printf '%s' "$globs_json" | jq -r '.[]' 2>/dev/null)
	return 1
}

# -----------------------------------------------------------------------
# Helper: dir+stem identity (same as compass-record-write.sh).
# -----------------------------------------------------------------------
_compass_gate_dir_plus_stem() {
	local path="$1"
	[[ -z "$path" ]] && return 1
	local dir base stem
	dir=$(dirname "$path" 2>/dev/null) || dir="."
	base=$(basename "$path" 2>/dev/null) || base="$path"
	stem="${base%%.*}"
	[[ -z "$stem" ]] && stem="$base"
	printf '%s/%s' "$dir" "$stem"
}

# -----------------------------------------------------------------------
# Helper: cooldown check.
# -----------------------------------------------------------------------
_compass_in_cooldown() {
	local file_path="$1"
	local session_id="$2"
	local cooldown_seconds="$3"

	[[ -z "$file_path" ]] && return 1

	local identity
	identity=$(_compass_gate_dir_plus_stem "$file_path") || return 1

	local state_file
	state_file=$(_compass_state_file "$session_id")
	[[ -f "$state_file" ]] || return 1

	local now
	now=$(date +%s 2>/dev/null) || now=0

	local entry_ts
	entry_ts=$(jq -r \
		--arg identity "$identity" \
		'.cooldown[] | select(.identity == $identity) | .ts' \
		"$state_file" 2>/dev/null | tail -1) || entry_ts=""

	[[ -z "$entry_ts" ]] && return 1

	local age=$(( now - entry_ts ))
	[[ "$age" -le "$cooldown_seconds" ]] && return 0
	return 1
}

# -----------------------------------------------------------------------
# Helper: symbolic skip layer (reply-to-question pattern).
# -----------------------------------------------------------------------
_compass_symbolic_skip() {
	local prior_turn="$1"
	local context_excerpt="$2"

	[[ -z "$prior_turn" ]] && return 1

	# Condition 1: prior turn contains a numbered list and a question mark.
	local has_numbered_list has_question
	has_numbered_list=$(printf '%s' "$prior_turn" \
		| grep -cE '^\s*[0-9]+[.)]\s+' 2>/dev/null) || has_numbered_list=0
	has_question=$(printf '%s' "$prior_turn" | grep -c '?' 2>/dev/null) || has_question=0

	[[ "$has_numbered_list" -eq 0 || "$has_question" -eq 0 ]] && return 1

	# Condition 2: context excerpt looks like an option reference or affirmation.
	local trimmed_context
	trimmed_context=$(printf '%s' "$context_excerpt" | tr -s ' \t\n' ' ' | sed 's/^ *//;s/ *$//' 2>/dev/null) \
		|| trimmed_context="$context_excerpt"

	if printf '%s' "$trimmed_context" | grep -qiE \
		'^(yes|no|both|all|none|either|ok|okay|sure|the (first|second|third|fourth|fifth)|option [0-9]|[0-9]+[.)]?$)' \
		2>/dev/null; then
		return 0
	fi

	return 1
}

# -----------------------------------------------------------------------
# Intervention output — block with structured message.
# -----------------------------------------------------------------------
_compass_intervention() {
	local tool_name="$1"
	local file_path="$2"
	local confidence="$3"
	local stddev="$4"
	local primary_concern="$5"
	local rationale="$6"
	local session_id="$7"
	local confidence_threshold="$8"
	local stddev_threshold="$9"

	local block_reason=""
	local passed_conf passed_std
	passed_conf=$(awk -v c="${confidence:-0}" -v t="${confidence_threshold:-0.65}" 'BEGIN { exit !(c >= t) }' 2>/dev/null && echo true || echo false)
	passed_std=$(awk -v sd="${stddev:-1}" -v t="${stddev_threshold:-0.20}" 'BEGIN { exit !(sd <= t) }' 2>/dev/null && echo true || echo false)

	if [[ "$passed_conf" != "true" && "$passed_std" != "true" ]]; then
		block_reason="low confidence and high evaluator disagreement"
	elif [[ "$passed_conf" != "true" ]]; then
		block_reason="low confidence (${confidence} < ${confidence_threshold})"
	else
		block_reason="high evaluator disagreement (stddev ${stddev} > ${stddev_threshold})"
	fi

	local message
	message=$(printf \
'Compass blocked this write — %s.

  File: %s
  Tool: %s
  Confidence: %s  Stddev: %s  Concern: %s
  Evaluator rationale: %s

Choose a path:
  • Type compass: proceed  — override and allow this write
  • Provide more context   — compass will re-evaluate once with your clarification
  • Type compass: cancel   — abandon this write' \
		"$block_reason" "$file_path" "$tool_name" \
		"${confidence:-n/a}" "${stddev:-n/a}" "${primary_concern:-none}" \
		"${rationale:-(none)}")

	jq -n \
		--arg message "$message" \
		'{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $message}}' 2>/dev/null \
		|| printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Compass blocked this write — intent unclear."}}'
}

# Block for an evaluator that could not run. Not a verdict: no evaluator
# scored the call, so this names the failure instead of a disagreement it
# never measured (ONL-330).
_compass_error_intervention() {
	local tool_name="$1"
	local file_path="$2"
	local detail="${3:-unknown error}"

	local message
	message=$(printf \
'Compass blocked this call — its evaluator could not run, so nothing judged it.

  File: %s
  Tool: %s
  Evaluator error: %s

Compass fails closed when it cannot evaluate. Choose a path:
  • Fix the cause and retry  — an auth error clears with /login
  • Type compass: proceed    — allow this one call
  • Type compass: cancel     — abandon it' \
		"${file_path:-(none)}" "$tool_name" "$detail")

	jq -n \
		--arg message "$message" \
		'{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $message}}' 2>/dev/null \
		|| printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Compass blocked this call — its evaluator could not run."}}'
}

# -----------------------------------------------------------------------
# Main gate function.
# $1 — tool_name      (Write | Edit | MultiEdit | Bash)
# $2 — file_path      (may be empty for Bash)
# $3 — operation      (write | edit | multi_edit | bash_write)
# $4 — context        (context excerpt or bash command string)
# $5 — session_id
# $6 — cwd
# $7 — transcript_path (from hook JSON; may be empty)
# -----------------------------------------------------------------------
compass_run_gate() {
	local tool_name="$1"
	local file_path="$2"
	local operation="$3"
	local context="$4"
	local session_id="${5:-unknown}"
	local cwd="${6:-}"
	local transcript_path="${7:-}"

	local _allow_exit=0
	local _block_exit=0

	# ---- Rule 1: skip sentinel ----------------------------------------
	if printf '%s' "${context}${file_path}" | grep -qF '[compass:skip]' 2>/dev/null; then
		compass_emit_event "compass.check.skipped" \
			"$(jq -n --arg r "skip_sentinel" --arg f "$file_path" \
			'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Rule 2: skip_globs -------------------------------------------
	local skip_globs_json
	skip_globs_json=$(compass_config_get_json '.compass.skip_globs') || skip_globs_json="[]"
	if [[ -n "$file_path" ]] && _compass_matches_skip_glob "$file_path" "$skip_globs_json"; then
		compass_emit_event "compass.check.skipped" \
			"$(jq -n --arg r "skip_glob" --arg f "$file_path" \
			'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Rule 3: dir+stem cooldown ------------------------------------
	local cooldown_seconds
	cooldown_seconds=$(compass_config_int '.compass.cooldown.seconds' 120)
	if [[ -n "$file_path" ]] && _compass_in_cooldown "$file_path" "$session_id" "$cooldown_seconds"; then
		compass_emit_event "compass.check.skipped" \
			"$(jq -n --arg r "dir_plus_stem_cooldown" --arg f "$file_path" \
			'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Rule 3.5: user override -------------------------------------
	# `compass: proceed` is advertised in the deny message, so something has to
	# read it. It is taken from the last HUMAN user message: a gate that can
	# deny every write-class tool needs an escape hatch inside the session, and
	# before this the only recovery was disabling the plugin
	# (ecosystem-449.45 defect 2). The line is also the turn identifier used by
	# Rule 4, so it is read once here and reused.
	local user_turn_line="" user_turn_text="" turn_id=""
	if [[ -n "$transcript_path" ]]; then
		user_turn_line=$(compass_read_user_turn_line "$transcript_path") \
			|| user_turn_line=""
	fi
	if [[ -n "$user_turn_line" ]]; then
		user_turn_text=$(_compass_transcript_extract_text "$user_turn_line") \
			|| user_turn_text=""
		# What the person typed, without the system-reminders Claude Code puts
		# ahead of it, for both the override and the user request (ONL-345).
		user_turn_text=$(compass_strip_system_reminders "$user_turn_text")
		turn_id=$(printf '%s' "$user_turn_line" | jq -r '.uuid // empty' 2>/dev/null) \
			|| turn_id=""
	fi
	if [[ -n "$user_turn_text" ]] \
		&& printf '%s' "$user_turn_text" | grep -qiF 'compass: proceed' 2>/dev/null; then
		compass_emit_event "compass.check.overridden" \
			"$(jq -n --arg f "$file_path" \
			'{file_path:$f,user_acknowledgment:true}' 2>/dev/null || echo '{}')" \
			2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Rule 4: turn budget ------------------------------------------
	# A turn boundary resets the budget first. Without this the counter only
	# ever increased, so max_checks_per_turn was really max-checks-per-SESSION:
	# compass evaluated three writes and then waved everything else through for
	# the rest of the session. 249 of its 306 lifetime events were
	# turn_budget_exhausted skips (ecosystem-449.51).
	#
	# The identifier is the last human user message's uuid, which is stable for
	# the whole turn. The prior assistant turn is NOT — the assistant speaks
	# again between writes, so fingerprinting that would reset the budget on
	# nearly every write and disable the brake a second way.
	#
	# Interpolated into the jq expression rather than passed as --argjson
	# because _compass_state_update takes only an expression; the shape guard
	# is what makes that safe, and a turn_id of any other shape is skipped
	# rather than trusted.
	if [[ -n "$turn_id" ]] && [[ "$turn_id" =~ ^[A-Za-z0-9_-]+$ ]]; then
		local recorded_turn
		recorded_turn=$(_compass_state_get "$session_id" '.turn_id') || recorded_turn=""
		if [[ "$turn_id" != "$recorded_turn" ]]; then
			_compass_state_update "$session_id" \
				".turn_id = \"${turn_id}\" | .turn_check_count = 0" \
				2>/dev/null || true
		fi
	fi

	local max_checks
	max_checks=$(compass_config_int '.compass.max_checks_per_turn' 3)
	local current_count
	current_count=$(_compass_state_get "$session_id" '.turn_check_count') || current_count=0
	current_count="${current_count:-0}"
	if (( current_count >= max_checks )); then
		compass_emit_event "compass.check.skipped" \
			"$(jq -n --arg r "turn_budget_exhausted" --arg f "$file_path" \
			'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Rule 5: context minimum -------------------------------------
	local min_context_chars
	min_context_chars=$(compass_config_int '.compass.min_context_chars' 80)
	# An Edit's context is framed in <old_text>/<new_text> tags (ONL-345). The
	# minimum is about how much is being written, so the frame doesn't count.
	local measured="$context" tag
	if [[ "$operation" == "edit" ]]; then
		for tag in "${_COMPASS_EDIT_TAGS[@]}"; do
			measured="${measured//"$tag"/}"
		done
	fi
	local context_len="${#measured}"
	if (( context_len < min_context_chars )); then
		compass_emit_event "compass.check.skipped" \
			"$(jq -n --arg r "insufficient_context" --arg f "$file_path" \
			'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Rule 6: circuit breaker -------------------------------------
	local cb_enabled cb_state cb_failures cb_threshold cb_open_duration
	cb_enabled=$(compass_config_get '.compass.circuit_breaker.enabled')
	cb_enabled="${cb_enabled:-true}"
	if [[ "$cb_enabled" == "true" ]]; then
		cb_state=$(_compass_state_get "$session_id" '.circuit_breaker.state') || cb_state="closed"
		cb_state="${cb_state:-closed}"
		if [[ "$cb_state" == "open" ]]; then
			cb_open_duration=$(compass_config_int '.compass.circuit_breaker.open_duration_seconds' 300)
			local opened_at
			opened_at=$(_compass_state_get "$session_id" '.circuit_breaker.opened_at') || opened_at=0
			opened_at="${opened_at:-0}"
			local now
			now=$(date +%s 2>/dev/null) || now=0
			local open_age=$(( now - opened_at ))
			if (( open_age < cb_open_duration )); then
				compass_emit_event "compass.check.skipped" \
					"$(jq -n --arg r "circuit_open" --arg f "$file_path" \
					'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
				return $_allow_exit
			else
				# TTL expired — close the circuit and proceed.
				_compass_state_update "$session_id" \
					'.circuit_breaker.state = "closed" | .circuit_breaker.opened_at = null' \
					2>/dev/null || true
			fi
		fi
	fi

	# ---- Increment turn check count ----------------------------------
	_compass_increment_turn_count "$session_id" 2>/dev/null || true

	# ---- Read prior assistant turn -----------------------------------
	# Each *_chars_max limit is 0 to send nothing of that field. To the
	# sanitizer 0 means "no limit", and the gate passed it straight through, so
	# the README's near-zero-egress setting sent the whole prior turn and the
	# whole write (ONL-341). The prior turn is still read at 0, because the
	# symbolic skip below runs on this machine; it just isn't sent.
	local prior_turn_chars_max
	prior_turn_chars_max=$(compass_config_int '.compass.transcript.prior_turn_chars_max' 800)

	local prior_turn=""
	prior_turn=$(compass_read_prior_turn "$transcript_path" \
		"$(( prior_turn_chars_max > 0 ? prior_turn_chars_max : 800 ))") \
		|| prior_turn=""
	local sent_prior_turn=""
	(( prior_turn_chars_max > 0 )) && sent_prior_turn="$prior_turn"

	# The user's latest message, read for the override above. Off by default:
	# it is data egress the plugin did not do before (ONL-341).
	local user_turn_chars_max user_request=""
	user_turn_chars_max=$(compass_config_int '.compass.transcript.user_turn_chars_max' 0)
	if (( user_turn_chars_max > 0 )) && [[ -n "$user_turn_text" ]]; then
		user_request=$(compass_sanitize_ends "$user_turn_text" "$user_turn_chars_max")
	fi

	# A short reply goes with the assistant message it answers: "yes please"
	# says nothing on its own, and by the time a write runs the prior turn is
	# narration, not the question (ONL-345). Cut like the prior turn, and not
	# sent when it is the prior turn.
	local answered_turn=""
	if [[ -n "$user_request" ]] && (( prior_turn_chars_max > 0 )) \
		&& (( ${#user_turn_text} <= _COMPASS_SHORT_REPLY_CHARS )); then
		answered_turn=$(compass_read_answered_turn "$transcript_path")
		[[ -n "$answered_turn" ]] \
			&& answered_turn=$(compass_sanitize "$answered_turn" "$prior_turn_chars_max")
		[[ "$answered_turn" == "$sent_prior_turn" ]] && answered_turn=""
	fi

	# ---- Symbolic skip layer -----------------------------------------
	local skip_reply_enabled
	skip_reply_enabled=$(compass_config_get '.compass.skip_patterns.reply_to_question.enabled')
	skip_reply_enabled="${skip_reply_enabled:-true}"
	if [[ "$skip_reply_enabled" == "true" ]] && _compass_symbolic_skip "$prior_turn" "$context"; then
		compass_emit_event "compass.check.skipped" \
			"$(jq -n --arg r "reply_to_question_pattern" --arg f "$file_path" \
			'{reason:$r,file_path:$f}' 2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# ---- Sanitize context excerpt ------------------------------------
	# 2000, from 600: a third of one session's 572 Edits ran past 600, and the
	# evaluator scored the cut as a broken write, note or no note. Replayed at
	# 2000, two long Edits that scored 0.0-0.2 at 600 scored 0.9-0.95 (ONL-334).
	local context_chars_max
	context_chars_max=$(compass_config_int '.compass.context_chars_max' 2000)
	# At 0 a Write's or Edit's content is not sent. A Bash command still is, at
	# the default limit: it is the tool input, as the path is for a Write, and
	# without it the evaluator has nothing to judge.
	local sanitized_context=""
	if (( context_chars_max > 0 )); then
		sanitized_context=$(compass_sanitize "$context" "$context_chars_max")
	elif [[ "$tool_name" == "Bash" ]]; then
		sanitized_context=$(compass_sanitize "$context" 2000)
	fi

	local sanitized_path
	sanitized_path=$(compass_sanitize "$file_path" 0)

	# ---- Run evaluator -----------------------------------------------
	local eval_result eval_exit
	eval_result=$(compass_evaluate \
		"$tool_name" "$sanitized_path" "$operation" \
		"$sent_prior_turn" "$sanitized_context" "$session_id" "$user_request" \
		"$answered_turn")
	eval_exit=$?

	local decision confidence stddev primary_concern rationale
	decision=$(printf '%s' "$eval_result" | jq -r '.decision // "error"' 2>/dev/null) || decision="error"
	confidence=$(printf '%s' "$eval_result" | jq -r '.confidence // ""' 2>/dev/null) || confidence=""
	stddev=$(printf '%s' "$eval_result" | jq -r '.stddev // ""' 2>/dev/null) || stddev=""
	primary_concern=$(printf '%s' "$eval_result" | jq -r '.primary_concern // "none"' 2>/dev/null) || primary_concern="none"
	rationale=$(printf '%s' "$eval_result" | jq -r '.rationale // ""' 2>/dev/null) || rationale=""

	local had_prior_turn="false"
	[[ -n "$sent_prior_turn" ]] && had_prior_turn="true"

	local confidence_threshold stddev_threshold
	confidence_threshold=$(compass_config_get '.compass.confidence_threshold')
	confidence_threshold="${confidence_threshold:-0.65}"
	stddev_threshold=$(compass_config_get '.compass.stddev_threshold')
	stddev_threshold="${stddev_threshold:-0.20}"

	if [[ "$decision" == "error" ]]; then
		local error_policy
		error_policy=$(compass_config_get '.compass.error_policy')
		error_policy="${error_policy:-closed}"

		_compass_record_failure "$session_id" 2>/dev/null || true

		cb_failures=$(_compass_state_get "$session_id" '.circuit_breaker.consecutive_failures') \
			|| cb_failures=0
		cb_failures="${cb_failures:-0}"
		cb_threshold=$(compass_config_int '.compass.circuit_breaker.consecutive_failures_to_open' 3)
		local cb_opened="false"
		if [[ "$cb_enabled" == "true" ]] && (( cb_failures >= cb_threshold )); then
			_compass_open_circuit "$session_id" 2>/dev/null || true
			cb_opened="true"
		fi

		# The event has to FOLLOW the decision, not precede it. This used to
		# emit compass.check.skipped here and then decide, so every fail-closed
		# denial was reported to the bus as "compass declined to act" when it
		# had in fact denied the tool call (ecosystem-449.45 defect 3). Work out
		# what happens first, then say what happened.
		#
		# Opening the breaker has to take effect on THIS call. Recording the
		# open state and then falling through to the fail-closed block denied
		# the very call that tripped the breaker, so the escape hatch only
		# existed for a later call that fail-closed had already prevented —
		# which is how one session lost every write-class tool for its whole
		# life (ecosystem-449.45). Honor open_behavior here, where it is armed.
		local cb_open_behavior
		cb_open_behavior=$(compass_config_get '.compass.circuit_breaker.open_behavior')
		cb_open_behavior="${cb_open_behavior:-fail_open}"

		local error_allows="false"
		if [[ "$error_policy" == "open" ]]; then
			error_allows="true"
		elif [[ "$cb_opened" == "true" && "$cb_open_behavior" == "fail_open" ]]; then
			error_allows="true"
		fi

		# Either way the evaluator failed, so this is compass.check.errored and
		# `blocked` records what the policy did with it. It used to be .skipped
		# when allowed and .failed when denied, which a consumer that keeps
		# only event types read as a skip or a verdict; .failed is left to mean
		# the evaluator measured the write and found it unclear (ONL-192).
		compass_emit_event "compass.check.errored" \
			"$(jq -n --arg f "$file_path" --arg t "$tool_name" \
				--argjson blocked "$([[ "$error_allows" == "true" ]] && echo false || echo true)" \
				'{reason:"sampler_error",file_path:$f,tool_name:$t,blocked:$blocked}
				 | if .tool_name == "" then del(.tool_name) else . end' \
				2>/dev/null || echo '{}')" 2>/dev/null || true

		if [[ "$error_allows" == "true" ]]; then
			return $_allow_exit
		fi

		# fail-closed: block
		local eval_detail
		eval_detail=$(printf '%s' "$eval_result" | jq -r '.detail // empty' 2>/dev/null) || eval_detail=""
		_compass_error_intervention "$tool_name" "$file_path" "${eval_detail:-unknown error}"
		return $_block_exit
	fi

	# ---- Emit result event -------------------------------------------
	if [[ "$decision" == "pass" ]]; then
		_compass_reset_failures "$session_id" 2>/dev/null || true
		compass_emit_event "compass.check.passed" \
			"$(jq -n \
				--arg f "$file_path" \
				--arg t "$tool_name" \
				--arg hpt "$had_prior_turn" \
				--argjson conf "${confidence:-0}" \
				--argjson std "${stddev:-0}" \
				'{confidence:$conf,stddev:$std,file_path:$f,tool_name:$t,had_prior_turn:($hpt=="true")}' \
				2>/dev/null || echo '{}')" 2>/dev/null || true
		return $_allow_exit
	fi

	# decision == fail
	compass_emit_event "compass.check.failed" \
		"$(jq -n \
			--arg f "$file_path" \
			--arg concern "$primary_concern" \
			--argjson conf "${confidence:-0}" \
			--argjson std "${stddev:-0}" \
			'{confidence:$conf,stddev:$std,primary_concern:$concern,file_path:$f}' \
			2>/dev/null || echo '{}')" 2>/dev/null || true

	_compass_intervention \
		"$tool_name" "$file_path" \
		"${confidence:-0}" "${stddev:-0}" \
		"$primary_concern" "$rationale" \
		"$session_id" "$confidence_threshold" "$stddev_threshold"
	return $_block_exit
}
