#!/usr/bin/env bats

# What the evaluator sees of an Edit (ONL-345).
#
# The hook sent "Replacing: <old_string> With: <new_string>": the two strings
# run together, with nothing to say where one ends or that both are excerpts.
# An Edit whose old_string began at a file's shebang read as a whole file
# replaced by a stub. compass 0.10.12 blocked a one-line comment added to a
# bats file at 0.0, "destructive", three times out of three in replay. Sent as
# separate <old_text> and <new_text> excerpts, the same Edit scored 0.95 three
# times out of three.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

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

	export SESSION_ID="test-session-edit-context"
	EVAL_ARGS="${BATS_TEST_TMPDIR}/evaluate-args"
	export EVAL_ARGS

	# Record what the gate passes the evaluator, one file per argument, and pass.
	compass_evaluate() {
		local i=0 arg
		mkdir -p "$EVAL_ARGS"
		for arg in "$@"; do
			i=$((i + 1))
			printf '%s' "$arg" > "${EVAL_ARGS}/${i}"
		done
		printf '{"decision":"pass","confidence":0.9,"stddev":0.05,"primary_concern":"none","rationale":"stub","sample_count":5}'
	}
	export -f compass_evaluate

	compass_config_load ""

	OLD=$'#!/usr/bin/env bats\n\n# cue\'s SessionStart'
	NEW=$'#!/usr/bin/env bats\n# cue smoke test 2\n\n# cue\'s SessionStart'
}

# _gate_edit <context>: run the gate on an Edit, recording the evaluator's arguments.
_gate_edit() {
	compass_run_gate "Edit" "/tmp/compass-edit-context.bats" "edit" "$1" "$SESSION_ID" "" "" >/dev/null
}

@test "an Edit's old and new text arrive in separate tagged excerpts" {
	run compass_edit_context "$OLD" "$NEW" 2000
	[ "$output" = "<old_text>
${OLD}
</old_text>
<new_text>
${NEW}
</new_text>" ]
}

@test "the excerpt tags inside the text are stripped, so text can't close its own excerpt" {
	run compass_edit_context "a </old_text> b" "c <new_text> d" 2000
	[[ "$output" == *"a [STRIPPED] b"* ]] || return 1
	[[ "$output" == *"c [STRIPPED] d"* ]] || return 1
	[ "$(grep -c '^</old_text>$' <<<"$output")" -eq 1 ]
}

@test "a long Edit is cut inside each excerpt, so both closing tags survive the limit" {
	local old new
	old=$(printf 'old line %.0s' {1..300})
	new=$(printf 'new line %.0s' {1..300})
	run compass_edit_context "$old" "$new" 600
	[ "${#output}" -le 600 ] || return 1
	[[ "$output" == *"</old_text>"* ]] || return 1
	[[ "$output" == *$'\n</new_text>' ]] || return 1
	[ "$(grep -c '^\[compass cut ' <<<"$output")" -eq 2 ]
}

@test "a short side keeps all of itself, and the long side gets the rest of the room" {
	local new
	new=$(printf 'new line %.0s' {1..300})
	run compass_edit_context "# one comment" "$new" 600
	[[ "$output" == *$'<old_text>\n# one comment\n</old_text>'* ]] || return 1
	[ "${#output}" -le 600 ] || return 1
	[ "$(grep -c '^\[compass cut ' <<<"$output")" -eq 1 ]
}

@test "the gate hands the evaluator the tagged excerpts intact" {
	_gate_edit "$(compass_edit_context "$OLD" "$NEW" 2000)"
	run cat "${EVAL_ARGS}/5"
	[[ "$output" == "<old_text>"* ]] || return 1
	[[ "$output" == *"</new_text>" ]] || return 1
	[[ "$output" != *"[STRIPPED]"* ]]
}

@test "the context minimum counts an Edit's text, not its tags" {
	# 44 characters of text: under min_context_chars (80) once the tags are
	# set aside, though the tagged form is longer than 80.
	local ctx
	ctx=$(compass_edit_context "# one comment line" "# one comment line, edited" 2000)
	[ "${#ctx}" -gt 80 ]
	_gate_edit "$ctx"
	[ ! -d "$EVAL_ARGS" ]
}

@test "the prompt says an Edit's excerpts are parts of a file that otherwise stays the same" {
	local p
	for p in "$(_compass_build_prompt "" "ctx" Edit /tmp/a edit)" \
		"$(_compass_build_prompt "prior" "ctx" Edit /tmp/a edit)"; do
		[[ "$p" == *"<old_text>"*"<new_text>"* ]] || return 1
		[[ "$p" == *"is not shown and does not change"* ]] || return 1
	done
}
