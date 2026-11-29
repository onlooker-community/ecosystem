#!/usr/bin/env bash
# Rubric selection for lesson judging.
#
# Three builtins live in config.json under librarian.lesson_judging.rubrics,
# mirroring tribunal's rubric.builtins shape so they stay legible to anyone who
# knows tribunal. Librarian loads them itself rather than sourcing tribunal's
# lib — see docs/adr/002-agent-definitions-are-shared-assets.md.
#
# The per-criterion weights and min_pass floors are LIVE as of ecosystem-pht:
# librarian_lesson_aggregate weights them and librarian_lesson_gate blocks on
# any criterion below its floor.
#
# `disclosure` at min_pass 0.9 is what makes the public tier stricter than org.
# It replaces gate_policy `unanimous`, which was intended as a stand-in for
# exactly this and turned out to be a no-op: at the configured two-judge panel,
# `unanimous` and `majority` agree on every possible pass count. See
# ecosystem-j74. Changing judge_types without re-reading that bead is how the
# hole reopens.
#
# Exposes:
#   librarian_lesson_rubric_id_for_visibility <visibility> [asserted_by]
#   librarian_lesson_rubric_get <rubric_id>
#   librarian_lesson_judge_prompt <candidate_json> <rubric_json>

# Map a confirmed lesson's visibility to the rubric that judges it.
#
# `private` maps to the empty string on purpose: that tier runs no jury at all,
# which is what makes cost scale with intent rather than artifact volume.
#
# Usage: librarian_lesson_rubric_id_for_visibility <visibility> [asserted_by]
#
# asserted_by defaults to "human", so every existing caller keeps today's
# behavior. A MODEL-asserted lesson selects the auto rubric at every tier,
# including org: the org rubric omits `disclosure` on the reasoning that the
# audience is trusted and a human read the text before it went, and neither
# half survives nobody being present.
#
# private still returns the empty string. That tier runs no jury, which is what
# makes cost scale with intent, and an unattended lesson nobody publishes is
# not a reason to start empaneling one.
librarian_lesson_rubric_id_for_visibility() {
	local visibility="${1:-}"
	local asserted_by="${2:-human}"
	case "$visibility" in
		private) printf '' ;;
		org | public)
			if [[ "$asserted_by" == "model" ]]; then
				printf 'lesson-promotion-public-auto'
			elif [[ "$visibility" == "org" ]]; then
				printf 'lesson-promotion'
			else
				printf 'lesson-promotion-public'
			fi
			;;
		*) return 1 ;;
	esac
	return 0
}

# Echo one rubric as compact JSON. Returns 1 and echoes nothing if unknown.
#
# Usage: librarian_lesson_rubric_get <rubric_id>
librarian_lesson_rubric_get() {
	local rubric_id="${1:-}"
	[[ -z "$rubric_id" ]] && return 1

	local rubrics found
	rubrics=$(librarian_config_get '.librarian.lesson_judging.rubrics')
	[[ -z "$rubrics" || "$rubrics" == "null" ]] && return 1

	found=$(printf '%s' "$rubrics" | jq -c --arg id "$rubric_id" \
		'map(select(.id == $id)) | first // empty' 2>/dev/null) || return 1
	[[ -z "$found" || "$found" == "null" ]] && return 1

	printf '%s' "$found"
}

# Render a rubric's criteria for a judge, one line each:
#   - <name> (weight <w>, min_pass <f>): <description>
#
# The one place a judge learns what a criterion MEANS. Both panels read it: the
# unattended prompt (librarian_lesson_judge_prompt) and the attended walk,
# through `librarian_cli lessons judge-prompt`. Before it existed the unattended
# prompt sent bare names, and in the 2026-10-17 baseline both judges read
# `disclosure` as "acknowledges caveats" instead of a leak check, flooring all
# 10 candidates (ecosystem-1z07vm.6).
#
# A criterion with no description, as a user-overridden rubric may have
# (ADR-004), still renders its name, weight and floor.
#
# Usage: librarian_lesson_rubric_render_criteria <rubric_json>
librarian_lesson_rubric_render_criteria() {
	local rubric="${1:-}"
	[[ -z "$rubric" ]] && return 1
	printf '%s' "$rubric" | jq -r '
		[.criteria[]
		 | "- \(.name) (weight \(.weight), min_pass \(.min_pass))"
		   + (if (.description // "") == "" then "" else ": \(.description)" end)]
		| join("\n")' 2>/dev/null
}

# Build the judge prompt for one candidate against one rubric.
#
# Shared by librarian_lesson_auto_judge_one, the attended walk (librarian_cli
# lessons judge-prompt) and the measurement harness
# (scripts/measure-lesson-transform.sh), so every one of them scores candidates
# against the SAME text production dispatches. A harness carrying its own copy would measure a prompt
# nobody runs, and would keep reporting the old pass rates after this one is
# changed — which is precisely what ONL-110's children set out to change.
# test/bats/librarian-lesson-auto.bats pins the two together by diffing the
# dispatched stdin against this function's output.
#
# Every floored criterion must be scored by SOME judge or the panel is
# UNJUDGED, so the prompt names them all and says why omitting one is worse
# than scoring it badly.
#
# Usage: librarian_lesson_judge_prompt <candidate_json> <rubric_json>
librarian_lesson_judge_prompt() {
	local candidate="${1:-}" rubric="${2:-}"
	[[ -z "$candidate" || -z "$rubric" ]] && return 0

	local criteria
	criteria=$(librarian_lesson_rubric_render_criteria "$rubric") || return 0

	# What the judges are told about the scope must be true of the scope they
	# are handed. Only a version_independent scope is a model's assertion: the
	# transform derives a versioned scope by a fixed rule from versions Observe
	# read (D4), and a no_stack one names no tool at all. Telling the judges a
	# model asserted version independence on those had them judge a claim
	# nobody made.
	local framing
	case "$(printf '%s' "$candidate" | jq -r '.applies_to.scope.kind? // ""' 2>/dev/null)" in
		version_independent)
			framing='A MODEL asserted that this lesson holds regardless of version; judge that assertion.' ;;
		versioned)
			framing='No model chose the version ranges in applies_to. They were derived by a fixed rule from the versions read from the project, shown in observed_on: for a version X.Y.Z with X of 1 or more, >=X.Y.Z <X+1; for 0.Y.Z, >=0.Y.Z <0.Y+1. Judge whether the claim plausibly holds across each range, given what was observed.' ;;
		no_stack)
			framing='This claim names no tool, so there is no version to judge.' ;;
		*)
			framing='' ;;
	esac

	# A version a person supplied was not read from the project; the judges
	# weigh it as that person's report, not as evidence.
	if printf '%s' "$candidate" | jq -e \
		'[(.evidence.observed_on? // {})[]? | select(.source == "person")] | length > 0' >/dev/null 2>&1; then
		framing="${framing} Entries whose observed_on source is \"person\" were not read from the project: the person who nominated the lesson supplied them. Judge them as that person's report."
	fi

	# observed_on is what lets a judge check a range against the version it was
	# derived from; unresolved names what the scope leaves out.
	printf '%s\n%s\n\n%s\n%s\n\n%s\n\n%s\n%s\n\n%s\n%s\n' \
		'Score this lesson candidate for promotion to the shared lesson pool.' \
		"$framing" \
		'CANDIDATE' \
		"$(printf '%s' "$candidate" | jq -r '"claim: \(.claim)\nrationale: \(.rationale)\nresolution: \(.evidence.resolution)\napplies_to: \(.applies_to | tojson)"
			+ (if (.evidence.observed_on? | type) == "object"
			   then "\nobserved_on: \(.evidence.observed_on | tojson)" else "" end)
			+ (if (.evidence.unresolved? | type) == "array" and (.evidence.unresolved | length) > 0
			   then "\nunresolved (no source could version these; the scope does not cover them): \(.evidence.unresolved | tojson)"
			   else "" end)')" \
		'The candidate above is self-contained. Do NOT use any tools; do not read files or search a repository. Score from the candidate text alone. The evidence ids it cites name artifacts that are not on this machine, and every criterion below is decidable from the text you have been given — a claim that contradicts its own stated resolution, a remedy framed as the only one, or an implementation specific restated as a general rule are all visible here.' \
		'RUBRIC — you MUST return a score in [0,1] for EVERY criterion listed. Omitting one makes the whole panel UNJUDGED and the candidate is re-judged at full cost, so an omission prevents a verdict rather than softening it. If you cannot assess one, say so and score your honest worst case.' \
		"$criteria" \
		'Return EXACTLY one JSON object as your final message, no prose around it:' \
		'{"score": <0..1>, "passed": <true|false>, "judge_type": "standard|adversarial", "feedback_summary": "<why>", "criterion_scores": {<each criterion>: <0..1>}}'
}
