#!/usr/bin/env bash
# The unattended lesson jury: judges confirmed lessons with nobody present.
#
# Everything here makes LLM calls, so it runs ONLY from the detached classify
# worker — never on the SessionEnd path (ADR-003).
#
# It confirms nothing. Since step 5 (ONL-318) the only way into the portable
# tier is a person's nominate or, from step 6, recurrence (ADR-005 D7). It
# juries only lessons recorded asserted_by "model", which are judged on the
# harder rubric (librarian_lesson_rubric_id_for_visibility) and held for the
# veto window (librarian_lesson_promote). A human-confirmed lesson waits for
# the attended walk.

# Record why promote refused a lesson the jury just judged (ONL-220). The
# verdict is already on disk, so the lesson is stranded until someone runs
# `lessons promote <id>`, and promote's stderr is the only account of why. No
# person is present to read it, so it goes on the envelope, where `lessons
# show` prints it. Promote's stamp clears it on a later success. Best effort,
# like any record written here: a failed write leaves the lesson stranded
# exactly as before, and still counted at SessionStart.
#
# Usage: _librarian_lesson_auto_record_promote_error <proposal_path> <stderr>
_librarian_lesson_auto_record_promote_error() {
	local path="$1" reason="${2:-}"
	local now updated
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	updated=$(jq --arg r "$reason" --arg at "$now" \
		'.promote_error = {reason: (if $r == "" then null else $r end), refused_at: $at}' \
		"$path" 2>/dev/null) || return 0
	librarian_lesson_write_atomic "$path" "$updated" >/dev/null 2>&1 || true
}

# Turns allowed to a dispatched judge (ONL-168).
#
# NOT 1. tribunal-judge-standard holds Read/Grep/Glob and the adversarial judge
# also holds Bash, so a judge handed a candidate that cites artifact_ids and a
# project_key spends its turns hunting that evidence on disk and never reaches a
# final message. Measured on a real 1708-byte candidate against
# claude-haiku-4-5-20251001: `--max-turns 1` answered `Reached max turns (1)`
# and `--max-turns 8` answered `Reached max turns (8)` — raising the ceiling
# alone does not fix it, because an exploring judge will spend whatever it is
# given. What fixes it is telling the judge the candidate is self-contained
# (librarian_lesson_judge_prompt does), after which 2 turns returned a
# full four-criterion verdict in 40s.
#
# 4 is that working value plus headroom for one stray tool call, not a tuning
# knob: a higher number cannot rescue a judge that has decided to go reading,
# and the instruction is what keeps it from deciding that. A trivial prompt
# needing no tools DOES answer in one turn, which is why this dispatch looked
# correct in isolation and failed on every real candidate.
_LIBRARIAN_LESSON_JUDGE_MAX_TURNS=4

# Dispatch one judge by NAME and print its raw verdict JSON.
#
# `claude -p --agent <name>` resolves a plugin-provided agent, which is what
# lets an unattended jury reuse tribunal's published definitions instead of
# inlining copies of their prompts. ADR-002 forbids sourcing anything under
# plugins/tribunal/ — dispatching by name is explicitly allowed, and this is
# the bash equivalent of the Task-tool dispatch the skill walk performs.
#
# NOT equivalent in one respect that matters: the attended walk's judges have
# the repo, these do not. See ONL-168 before assuming a verdict from here
# matches one from there.
#
# The prompt has to be the judge's whole input (ONL-255): no CLAUDE.md,
# MEMORY.md, MCP servers or inherited thinking budget. An empty
# --setting-sources also drops the user's enabledPlugins, and then `--agent`
# fails with "not found", so tribunal is enabled here on its own. Its plugin id
# is the one this marketplace publishes.
#
# Usage: _librarian_lesson_auto_judge <agent_name> <prompt> [model]
_librarian_lesson_auto_judge() {
	local agent="$1" prompt="$2" model="${3:-}"
	# The claude running this session, not whatever PATH finds (ONL-330).
	local claude_bin="claude"
	[[ -n "${CLAUDE_CODE_EXECPATH:-}" && -x "$CLAUDE_CODE_EXECPATH" ]] && claude_bin="$CLAUDE_CODE_EXECPATH"
	command -v "$claude_bin" >/dev/null 2>&1 || return 0

	local args=(-p --max-turns "$_LIBRARIAN_LESSON_JUDGE_MAX_TURNS" --agent "$agent" --settings '{"disableAllHooks":true,"autoMemoryEnabled":false,"enabledPlugins":{"tribunal@onlooker-community":true}}'
		--setting-sources '' --strict-mcp-config --mcp-config '{"mcpServers":{}}')
	[[ -n "$model" ]] && args+=(--model "$model")

	local timeout_seconds response=""
	timeout_seconds=$(librarian_config_get '.librarian.lesson_transform.timeout_seconds' 2>/dev/null)
	case "$timeout_seconds" in ''|null) timeout_seconds=120 ;; esac

	if command -v timeout >/dev/null 2>&1; then
		response=$(printf '%s' "$prompt" | MAX_THINKING_TOKENS=0 timeout "$timeout_seconds" "$claude_bin" "${args[@]}" 2>/dev/null) || response=""
	elif command -v gtimeout >/dev/null 2>&1; then
		response=$(printf '%s' "$prompt" | MAX_THINKING_TOKENS=0 gtimeout "$timeout_seconds" "$claude_bin" "${args[@]}" 2>/dev/null) || response=""
	else
		response=$(printf '%s' "$prompt" | MAX_THINKING_TOKENS=0 "$claude_bin" "${args[@]}" 2>/dev/null) || response=""
	fi

	# Reuse the transform's prose-tolerant extractor: a judge that wrapped its
	# JSON in a sentence is a formatting slip, not a refusal.
	_librarian_lesson_extract_json_object "$response" 2>/dev/null
}

# Judge one confirmed candidate with both judges and record the verdict.
# Prints judged:<id>, skipped:unjudged, or unavailable.
#
# Usage: librarian_lesson_auto_judge_one <key> <lesson_id>
librarian_lesson_auto_judge_one() {
	local key="$1" lesson_id="$2"
	[[ -z "$key" || -z "$lesson_id" ]] && { printf 'unavailable'; return 0; }

	local path candidate visibility rubric_id rubric
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'unavailable'; return 0; }
	candidate=$(jq -c '.candidate' "$path" 2>/dev/null) || { printf 'unavailable'; return 0; }
	visibility=$(jq -r '.visibility // ""' "$path" 2>/dev/null)
	# Hardcoded `model`: the caller passes only asserted_by == "model" lessons. A
	# new caller must resolve asserted_by from the proposal, as
	# _librarian_cli_lesson_rubric does.
	rubric_id=$(librarian_lesson_rubric_id_for_visibility "$visibility" model) || { printf 'unavailable'; return 0; }
	[[ -z "$rubric_id" ]] && { printf 'unavailable'; return 0; }
	rubric=$(librarian_lesson_rubric_get "$rubric_id") || { printf 'unavailable'; return 0; }

	local prompt model
	prompt=$(librarian_lesson_judge_prompt "$candidate" "$rubric")
	[[ -z "$prompt" ]] && { printf 'unavailable'; return 0; }
	model=$(librarian_config_get '.librarian.lesson_auto.judge_model' 2>/dev/null)
	case "$model" in ''|null) model="claude-haiku-4-5-20251001" ;; esac

	local std adv verdicts
	std=$(_librarian_lesson_auto_judge tribunal-judge-standard "$prompt" "$model")
	adv=$(_librarian_lesson_auto_judge tribunal-judge-adversarial "$prompt" "$model")
	[[ -z "$std" || -z "$adv" ]] && { printf 'unavailable'; return 0; }

	# Stamp judge_type from the dispatched agent name rather than trusting the
	# model's self-report inside the verdict JSON. We already know which agent
	# we called; librarian_lesson_judge checks the panel's judge_type multiset
	# against the rubric's judge_types EXACTLY, so one slip in the model's own
	# output (echoing the "standard|adversarial" literal from the prompt
	# template, or both agents answering "standard") makes the panel
	# permanently UNJUDGED — the candidate stays confirmed and both agent
	# calls are re-billed every later scan, forever, with no backoff. Only
	# this one field is overwritten; every other field in each verdict passes
	# through verbatim.
	std=$(printf '%s' "$std" | jq -c '.judge_type = "standard"' 2>/dev/null) \
		|| { printf 'unavailable'; return 0; }
	adv=$(printf '%s' "$adv" | jq -c '.judge_type = "adversarial"' 2>/dev/null) \
		|| { printf 'unavailable'; return 0; }

	verdicts=$(jq -cn --argjson a "$std" --argjson b "$adv" '[$a, $b]' 2>/dev/null) \
		|| { printf 'unavailable'; return 0; }

	librarian_lesson_judge "$key" "$lesson_id" "$verdicts" >/dev/null 2>&1
	local rc=$?
	local promote_err
	case "$rc" in
		0) promote_err=$(librarian_lesson_promote "$key" "$lesson_id" 2>&1 >/dev/null) \
		   	|| _librarian_lesson_auto_record_promote_error \
		   		"$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json" "$promote_err"
		   printf 'judged:%s' "$lesson_id" ;;
		2) printf 'skipped:unjudged' ;;
		*) printf 'unavailable' ;;
	esac
}

# Jury as many model-asserted confirmed lessons as the cap allows. The stage
# confirms nothing: no model decides that a lesson should leave its project
# (ADR-005 D7), and recurrence (step 6) is what will feed this jury. Until
# then a scan juries nothing. A no-op unless lesson_auto.enabled is true, and
# then it emits nothing, so a scan with no librarian.autojury.complete is a
# scan where the stage was off.
#
# session_id attributes every event the stage causes, including the verdicts
# and promotions emitted deeper down. LIBRARIAN_SESSION_ID is declared local
# here, so bash's dynamic scope hands it to every callee and nothing leaks
# past the stage.
#
# Usage: librarian_lesson_auto_stage <key> [session_id]
librarian_lesson_auto_stage() {
	local key="$1"
	[[ -z "$key" ]] && return 0
	local LIBRARIAN_SESSION_ID="${2:-${LIBRARIAN_SESSION_ID:-}}"

	local enabled
	enabled=$(librarian_config_get '.librarian.lesson_auto.enabled' 2>/dev/null)
	[[ "$enabled" != "true" ]] && return 0

	local cap
	# Was a `case ''|null)` fallback -- a fourth spelling of the same idiom,
	# and just as blind to a non-numeric value (ONL-132).
	cap=$(librarian_config_int '.librarian.lesson_auto.max_juries_per_scan' 1 2>/dev/null)

	local started_ms
	started_ms=$(_librarian_lesson_now_ms)

	# The jury is the expensive step, so it is capped. An over-cap candidate
	# stays `confirmed` and is judged on the next scan — never declined, since
	# a decline is terminal.
	#
	# Filtered to asserted_by == "model" ONLY. `confirmed` is the same queue
	# the attended `/librarian lessons judge` walk reads, and its SKILL.md
	# makes "never dispatch judges without reporting the batch and getting the
	# user's go-ahead" a hard invariant — a human-confirmed candidate can sit
	# `confirmed` across sessions on purpose, waiting on that go-ahead. Without
	# this filter, an unattended run would jury it anyway, and because a
	# human-asserted pass is not held (unlike a model-asserted one), it would
	# land straight in approved/ — the live sync directory — with no veto
	# window at all. Read the envelope's asserted_by, not the candidate's
	# scope kind: the scope says nothing about who confirmed it.
	#
	# The loop runs past the cap instead of breaking, only to count what the
	# cap deferred: a backlog the cap keeps growing is the cost signal ONL-115
	# has to see.
	local id juried=0 deferred=0
	while IFS= read -r id; do
		[[ -z "$id" ]] && continue
		local proposal_path asserted_by
		proposal_path="$(librarian_lessons_dir "$key")/proposals/${id}.json"
		asserted_by=$(jq -r '.asserted_by // "human"' "$proposal_path" 2>/dev/null)
		[[ "$asserted_by" != "model" ]] && continue
		if [[ "$juried" -ge "$cap" ]]; then
			deferred=$((deferred + 1))
			continue
		fi
		librarian_lesson_auto_judge_one "$key" "$id" >/dev/null
		juried=$((juried + 1))
	done < <(librarian_lesson_list_by_status "$key" confirmed | jq -r '.[].id' 2>/dev/null)

	local duration_ms
	duration_ms=$(( $(_librarian_lesson_now_ms) - started_ms ))
	[[ "$duration_ms" -ge 0 ]] || duration_ms=0
	# asserted, refused and unavailable counted what the stage's confirm step
	# did, and step 5 (ONL-318) removed that step. They stay, always 0, only
	# because the schema requires them; step 6 drops or repurposes them when
	# recurrence feeds this stage.
	librarian_lesson_emit "librarian.autojury.complete" "$(jq -cn \
		--argjson juried "$juried" --argjson deferred "$deferred" \
		--argjson duration_ms "$duration_ms" \
		'{asserted: 0, refused: 0, unavailable: 0,
		  juried: $juried, deferred_by_cap: $deferred, duration_ms: $duration_ms}')"

	return 0
}
