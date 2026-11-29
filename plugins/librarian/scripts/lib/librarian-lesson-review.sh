#!/usr/bin/env bash
# Lesson confirmation — the human intent filter.
#
# The human picks which candidates go to the jury and their visibility, before
# any expensive tokens are spent. Intent is cheap and only a human can supply
# it; quality is expensive and only the jury can judge it. Splitting them here
# means cost scales with intent rather than artifact volume.
#
# NOTHING in this file may invoke a model. That is what makes "no tokens spent
# on unselected candidates" a property of the code rather than a promise.
#
# Requires librarian-lesson-storage.sh and librarian-lesson-validate.sh.

librarian_lesson_passed_path() {
	local key="$1"
	printf '%s/passed.jsonl' "$(librarian_lessons_dir "$key")"
}
# Run a jq filter over every proposal object, oldest first, and print what it
# yields. Each caller's filter receives the whole array, so a caller that needs
# several answers gets them from one read.
#
# A malformed or racing file must shrink the result, never erase it: a
# truncated write, a bare-value file, or a confirm/pass rewriting the file
# mid-read all read as "that entry is missing" here, not as an error that
# discards every proposal already gathered. `select(type == "object")` is the
# parse guard, the same shape librarian_lesson_seen uses for the same reason.
#
# One jq reads every file, because one jq per file cost ~2s at 82 lessons
# (ONL-238). jq reads each file as text and parses it under `try`, since a
# parse error in an input would end the run. The one failure that can't be
# caught there is a file jq can't open, which fails the whole call before the
# filter runs, so that case re-reads file by file.
#
# Output is -r: string results print raw, arrays and numbers are unaffected.
#
# Usage: _librarian_lesson_query <key> <filter> [jq args...]
_librarian_lesson_query() {
	local key="$1" filter="$2"
	shift 2

	local dir=""
	[[ -n "$key" ]] && dir="$(librarian_lessons_dir "$key")/proposals"

	local f n=0 rawfiles=() files=()
	if [[ -n "$dir" && -d "$dir" ]]; then
		for f in "$dir"/*.json; do
			[[ -f "$f" ]] || continue
			files+=("$f")
			rawfiles+=(--rawfile "f${n}" "$f")
			n=$((n + 1))
		done
	fi
	# The filter still runs on an empty set, so a count prints 0 and a list
	# prints [] rather than the caller special-casing nothing.
	[[ "$n" -eq 0 ]] && { jq -rcn "$@" "[] | ${filter}"; return 0; }

	jq -rcn --argjson n "$n" "$@" "${rawfiles[@]}" "
		[range(\$n) as \$i | \$ARGS.named[\"f\\(\$i)\"] | try fromjson catch empty
			| select(type == \"object\")]
		| sort_by(.created_at)
		| ${filter}
	" 2>/dev/null && return 0

	for f in "${files[@]}"; do
		jq -cRs 'try fromjson catch empty | select(type == "object")' "$f" 2>/dev/null
	done | jq -rcs "$@" "sort_by(.created_at) | ${filter}"
}

# Print proposals in the given status as a JSON array, oldest first. Prints []
# when none.
#
# Usage: librarian_lesson_list_by_status <key> <status>
librarian_lesson_list_by_status() {
	local key="$1"
	local status="$2"
	[[ -z "$key" || -z "$status" ]] && { printf '[]'; return 0; }
	_librarian_lesson_query "$key" 'map(select(.status == $s))' --arg s "$status"
}

# Pending is the queue the review walk drives, so it keeps its own name.
#
# Usage: librarian_lesson_list_pending <key>
librarian_lesson_list_pending() {
	librarian_lesson_list_by_status "${1:-}" "pending"
}

# A terminal verdict whose promote() never stamped: the pool entry or declined
# row has not landed, or landed without its stamp. promote() stamps
# promoted_at LAST, so the missing stamp is exactly that state, and a held
# lesson is stamped before it waits out its window, so it is never counted
# here. `lessons promote <id>` reconciles every case.
#
# The filter is data both readers use, `lessons status` through
# librarian_lesson_list_awaiting_promotion and SessionStart through
# librarian_lesson_surface_counts, so the two cannot disagree (ONL-117).
# Approved before rejected, then a stable sort, as the per-status lists it
# replaced produced.
_LIBRARIAN_LESSON_AWAITING_PROMOTION='(map(select(.status == "approved")) + map(select(.status == "rejected")))
	| sort_by(.created_at) | .[] | select(has("promoted_at") | not) | .id'

# Prints the ids, one per line, oldest first.
#
# Usage: librarian_lesson_list_awaiting_promotion <key>
librarian_lesson_list_awaiting_promotion() {
	[[ -z "${1:-}" ]] && return 0
	_librarian_lesson_query "$1" "$_LIBRARIAN_LESSON_AWAITING_PROMOTION"
}

# What SessionStart surfaces, from one read of the proposals: the pending
# count on the first line, then the ids awaiting promotion, one per line.
# SessionStart used to read every proposal three times for these (pending,
# approved, rejected) plus a jq to merge two of them: ~53ms of a ~270ms hook,
# against ~15ms for this (ONL-269).
#
# Usage: librarian_lesson_surface_counts <key>
librarian_lesson_surface_counts() {
	[[ -z "${1:-}" ]] && { printf '0\n'; return 0; }
	_librarian_lesson_query "$1" \
		"(map(select(.status == \"pending\")) | length), (${_LIBRARIAN_LESSON_AWAITING_PROMOTION})"
}

_librarian_lesson_valid_visibility() {
	case "${1:-}" in
		private | org | public) return 0 ;;
		*) return 1 ;;
	esac
}

# Confirm a candidate for the jury.
#
# Usage: librarian_lesson_confirm <key> <lesson_id> <visibility> [justification] [asserted_by] [claim] [rationale]
#
# With a justification, the candidate's scope is rewritten to
# version_independent. That branch is refused at private visibility: private
# lessons run no jury, so the justification would reach the pool with nothing
# checking it — the same hole the transform closes by refusing the branch
# outright. Requiring org or public means scope_accuracy actually tests it.
#
# asserted_by records WHO is vouching for this scope — "human" (default) or
# "model" — so downstream (rubric selection, the promotion hold) can hold a
# model's assertion to a stricter standard than a human's. Anything else is
# refused rather than written through: an unrecognized value here would
# silently fall back to whatever the readers default to, and that default is
# "human" — the least scrutiny, not the most.
#
# A claim or rationale replaces the transform's text before the jury reads it
# (ONL-307). The transform writes both from the source artifact, and a person
# who catches a factual error in them otherwise has nowhere to fix it: the
# jury judges the text as written and fails it on grounding. Only a human may
# edit — the unattended path's text is what ADR-004's review of lesson_auto
# measures. The edit is snapshotted like a justification, so withdraw puts
# the transform's text back, and .confirm_edits names the fields changed so a
# reviewer can tell an edited lesson from one the transform wrote alone.
librarian_lesson_confirm() {
	local key="$1"
	local lesson_id="$2"
	local visibility="${3:-}"
	local justification="${4:-}"
	local asserted_by="${5:-human}"
	local new_claim="${6:-}"
	local new_rationale="${7:-}"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1

	_librarian_lesson_valid_visibility "$visibility" || {
		printf 'visibility must be one of: private, org, public\n' >&2
		return 1
	}

	case "$asserted_by" in
		human | model) ;;
		*)
			printf 'asserted_by must be human or model\n' >&2
			return 1
			;;
	esac

	if [[ "$asserted_by" == "model" ]] && [[ -n "$new_claim" || -n "$new_rationale" ]]; then
		printf 'only a human may edit a claim or rationale at confirm: the unattended path is measured on the text the transform wrote\n' >&2
		return 1
	fi

	if [[ -n "$justification" && "$visibility" == "private" ]]; then
		printf 'version_independent requires org or public visibility: a private lesson runs no jury, so its justification would go unchecked and the lesson would never expire\n' >&2
		return 1
	fi

	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local proposal candidate
	proposal=$(jq '.' "$path" 2>/dev/null) || return 1
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate' 2>/dev/null) || return 1

	# A parked candidate carries no scope of its own. Confirming it without a
	# justification would write a lesson asserting nothing, which
	# librarian_lesson_validate_confirmed refuses anyway — but it refuses with a
	# bare schema_invalid. Refuse here instead, where the message can say what is
	# actually required.
	if [[ -z "$justification" ]] && printf '%s' "$candidate" \
		| jq -e '.applies_to.scope.kind == "unscoped"' >/dev/null 2>&1; then
		printf 'this lesson has no version scope: confirming it requires a justification (why it holds regardless of version), at org or public visibility so a jury checks the claim\n' >&2
		return 1
	fi

	# The converse: a no_stack candidate names no tool, so there is no version
	# for a justification to be about. Refused here for the same reason as
	# above, so the message says what to do instead of a bare schema_invalid.
	if [[ -n "$justification" ]] && printf '%s' "$candidate" \
		| jq -e '.applies_to.scope.kind == "no_stack"' >/dev/null 2>&1; then
		printf 'this lesson names no tool, so it has no version to justify: confirm it without --justification\n' >&2
		return 1
	fi

	# Snapshot the candidate before the rewrite, so withdraw can put it back.
	# Only when we actually rewrite: a plain confirm never touches .candidate,
	# so a snapshot there would be dead weight that withdraw has to reason
	# about. Absence of the field means "nothing was mutated".
	local candidate_before="" edited_fields="[]"
	if [[ -n "$justification" || -n "$new_claim" || -n "$new_rationale" ]]; then
		candidate_before="$candidate"
	fi
	if [[ -n "$justification" ]]; then
		candidate=$(printf '%s' "$candidate" | jq -c \
			--arg j "$justification" \
			'.applies_to.scope = {kind: "version_independent", justification: $j}' 2>/dev/null) || return 1
	fi
	if [[ -n "$new_claim" || -n "$new_rationale" ]]; then
		candidate=$(printf '%s' "$candidate" | jq -c \
			--arg c "$new_claim" --arg r "$new_rationale" '
			(if $c != "" then .claim = $c else . end)
			| (if $r != "" then .rationale = $r else . end)' 2>/dev/null) || return 1
		edited_fields=$(jq -cn --arg c "$new_claim" --arg r "$new_rationale" \
			'[(if $c != "" then "claim" else empty end), (if $r != "" then "rationale" else empty end)]')
	fi

	# Authoritative guard: check the RESULTING state, not just this call's
	# input. The check above only catches a justification supplied on THIS
	# invocation; a candidate that already carries version_independent scope
	# (proposed that way, or confirmed non-private earlier and now being
	# reconfirmed at private) would sail past it and write with no jury ever
	# validating the justification. This check is the one that actually holds
	# the invariant — the input check above is only a fast path that avoids
	# reading the file for the common case.
	if [[ "$visibility" == "private" ]] && printf '%s' "$candidate" \
		| jq -e '.applies_to.scope.kind == "version_independent"' >/dev/null 2>&1; then
		printf 'version_independent requires org or public visibility: a private lesson runs no jury, so its justification would go unchecked and the lesson would never expire\n' >&2
		return 1
	fi

	_librarian_lesson_confirm_write "$path" "$proposal" "$lesson_id" "$visibility" "$asserted_by" \
		"$candidate" "$candidate_before" "$edited_fields"
}

# The confirm transition and write, shared by confirm and nominate. The caller
# has already built the candidate as it should be confirmed. candidate_before
# is "" when the caller changed nothing. edited_fields is a JSON array, [] for
# none.
#
# Usage: _librarian_lesson_confirm_write <path> <proposal> <lesson_id> <visibility> <asserted_by> <candidate> <candidate_before> <edited_fields>
_librarian_lesson_confirm_write() {
	local path="$1" proposal="$2" lesson_id="$3" visibility="$4" asserted_by="$5"
	local candidate="$6" candidate_before="$7" edited_fields="${8:-[]}"
	local current_status
	current_status=$(printf '%s' "$proposal" | jq -r '.status // ""' 2>/dev/null)

	# Guard the transition, not just the write. Each write below is already
	# atomic (one merged jq expression, one write), but an unguarded SEQUENCE
	# is where a passed candidate could be flipped back to confirmed while
	# passed.jsonl still asserts the human declined it — the durable record
	# of intent disagreeing with the candidate it describes.
	case "$current_status" in
		pending) ;;
		confirmed)
			# Idempotent only when the repeat asks for exactly what is
			# already recorded; anything else is a contradictory flip.
			if printf '%s' "$proposal" | jq -e \
				--arg v "$visibility" --argjson c "$candidate" \
				'.visibility == $v and .candidate == $c' >/dev/null 2>&1; then
				return 0
			fi
			printf 'Lesson %s is already confirmed; visibility or scope differs from the request.\n' \
				"$lesson_id" >&2
			return 1
			;;
		passed)
			printf 'Lesson %s was passed on; it cannot be confirmed.\n' "$lesson_id" >&2
			return 1
			;;
		kept_local)
			printf 'Lesson %s was kept local as a memory; it is no longer a candidate.\n' "$lesson_id" >&2
			return 1
			;;
		*)
			printf 'Lesson %s has an unrecognized status: %s\n' "$lesson_id" "$current_status" >&2
			return 1
			;;
	esac

	librarian_lesson_validate_confirmed "$candidate" 2>/dev/null || {
		printf 'Candidate does not validate; not confirmed.\n' >&2
		return 1
	}

	local now updated
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	# `.candidate` is assigned, not merged into with `*`: `*` is a recursive
	# merge, and merging the fresh candidate over the stored one leaves stale
	# keys behind — a version_independent rewrite would keep the old
	# versioned scope's `versions` key alongside the new `justification`,
	# producing a candidate that fails its own validator's
	# additionalProperties check on the way out the door.
	if [[ -n "$candidate_before" ]]; then
		updated=$(printf '%s' "$proposal" | jq \
			--arg v "$visibility" --arg t "$now" --arg ab "$asserted_by" \
			--argjson c "$candidate" --argjson cb "$candidate_before" \
			--argjson ef "$edited_fields" \
			'. * {status: "confirmed", visibility: $v, confirmed_at: $t}
			 | .candidate = $c
			 | .candidate_before_confirm = $cb
			 | .asserted_by = $ab
			 | (if ($ef | length) > 0 then .confirm_edits = {fields: $ef, at: $t} else del(.confirm_edits) end)
			 | del(.auto_hold)' 2>/dev/null) || return 1
	else
		# No rewrite happened, so there is nothing to snapshot — and any field
		# already on the proposal is stale by definition. Deleting it holds the
		# invariant withdraw relies on ("absence means the candidate was never
		# mutated") from both ends: without this, a proposal that arrives
		# carrying the field keeps it through a plain confirm, and the next
		# withdraw silently replaces .candidate with a snapshot describing a
		# rewrite this confirm never performed.
		updated=$(printf '%s' "$proposal" | jq \
			--arg v "$visibility" --arg t "$now" --arg ab "$asserted_by" --argjson c "$candidate" \
			'. * {status: "confirmed", visibility: $v, confirmed_at: $t}
			 | .candidate = $c
			 | del(.candidate_before_confirm, .confirm_edits, .auto_hold)
			 | .asserted_by = $ab' 2>/dev/null) || return 1
	fi
	[[ -z "$updated" || "$updated" == "null" ]] && return 1
	librarian_lesson_write_atomic "$path" "$updated"
}

# Nominate a candidate for the attended jury (D7). Replaces a person's
# confirm: there is no justification to write, because nothing here asserts
# version independence. The scope is the one D4 and D5 derive from what was
# observed, and an unresolved entry must be settled first (D6), either with a
# version the person supplies or by moving the entry to topics, which is
# where a concept the transform misfiled as a tool belongs (D3).
#
# A person's version is recorded as source "person" and only for an entry no
# source could read: an observed version is evidence, and a person
# overriding it would turn evidence back into a claim.
#
# A dropped entry leaves the lesson entirely: stack, observed_on and
# unresolved. It is for something the lesson does not depend on at all, such
# as the shell a session happened to run in, which is not a concept for
# topics either. Any stack entry can be dropped, observed or not: a misread
# entry's version is not evidence for the claim. withdraw restores it.
#
# Usage: librarian_lesson_nominate <key> <lesson_id> <visibility> <versions_json> <topics_json> [claim] [rationale] [drops_json]
librarian_lesson_nominate() {
	local key="$1" lesson_id="$2" visibility="${3:-}"
	local versions="${4:-}" topics="${5:-}" new_claim="${6:-}" new_rationale="${7:-}" drops="${8:-}"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1
	[[ -z "$versions" ]] && versions='{}'
	[[ -z "$topics" ]] && topics='[]'
	[[ -z "$drops" ]] && drops='[]'

	_librarian_lesson_valid_visibility "$visibility" || {
		printf 'visibility must be one of: private, org, public\n' >&2
		return 1
	}

	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local proposal candidate
	proposal=$(jq '.' "$path" 2>/dev/null) || return 1
	if [[ "$(printf '%s' "$proposal" | jq -r '.status // ""')" == "kept_local" ]]; then
		printf 'Lesson %s was kept local as a memory; it is no longer a candidate.\n' "$lesson_id" >&2
		return 1
	fi
	# The shared writer treats a repeat at the same visibility and candidate as
	# done, which would leave a model's assertion standing under a person's
	# nomination. asserted_by picks the rubric and the promote hold, so the
	# person has to take the confirmation back first.
	if printf '%s' "$proposal" | jq -e '.status == "confirmed" and (.asserted_by // "") != "human"' >/dev/null 2>&1; then
		printf 'Lesson %s is already confirmed by the unattended path; withdraw it, then nominate it.\n' "$lesson_id" >&2
		return 1
	fi
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate' 2>/dev/null) || return 1

	# A stack nothing has read yet has no evidence to derive a scope from.
	if printf '%s' "$candidate" | jq -e \
		'(.applies_to.stack | length) > 0 and ((.evidence.observed_on | type) != "object")' >/dev/null 2>&1; then
		printf 'Lesson %s has never had its versions read; run `lessons reobserve %s` first.\n' "$lesson_id" "$lesson_id" >&2
		return 1
	fi

	# Each request must name a stack entry, and a version only an unresolved one.
	local bad
	bad=$(printf '%s' "$candidate" | jq -r --argjson v "$versions" --argjson t "$topics" --argjson d "$drops" '
		. as $c | (.applies_to.stack) as $s
		| ((.evidence.observed_on // {}) | keys) as $o
		| (.evidence.unresolved // []) as $u
		| ([$t[] | select(IN($s[]) | not) | "\(.) is not in the stack"]
		   + [$v | keys[] | select(IN($s[]) | not) | "\(.) is not in the stack"]
		   + [$v | to_entries[] | select(.key | IN($s[]) and IN($o[]))
		      | "\(.key) " + (if (($c.evidence.observed_on // {})[.key].source) == "person"
		          then "was already supplied by a person; withdraw to change it"
		          else "was read by Observe; its version is evidence and is not replaced" end)]
		   + [$v | keys[] | select(IN($s[]) and (IN($o[]) | not) and (IN($u[]) | not)) | "\(.) has no unresolved version to supply"]
		   + [$v | keys[] | select(IN($t[])) | "\(.) cannot both get a version and move to topics"]
		   + [$d[] | select(IN($s[]) | not) | "\(.) is not in the stack"]
		   + [$d[] | select(IN($t[])) | "\(.) cannot both be dropped and move to topics"]
		   + [$v | keys[] | select(IN($d[])) | "\(.) cannot both get a version and be dropped"]
		   + [$v | to_entries[] | select((.value | type) != "string" or (.value | test("^\\s*$"))) | "\(.key) has a blank version"])
		| .[]') || return 1
	if [[ -n "$bad" ]]; then
		printf '%s\n' "$bad" >&2
		return 1
	fi

	# Keys are added only when there is something to put in them, so a plain
	# nominate leaves the candidate byte-for-byte what was stored.
	local before="$candidate" edited='[]'
	candidate=$(printf '%s' "$candidate" | jq -c --argjson v "$versions" --argjson t "$topics" --argjson d "$drops" '
		($t + $d) as $gone
		| .applies_to.stack -= $gone
		| (if ($t | length) > 0 then .applies_to.topics = (((.applies_to.topics // []) + $t) | unique) else . end)
		| (if has("evidence") and (($gone | length) > 0 or ($v | length) > 0) then
			.evidence.observed_on = ((.evidence.observed_on // {})
				| with_entries(select(.key | IN($gone[]) | not))
				+ ($v | with_entries(.value = {version: .value, source: "person", basis: "machine"})))
		   else . end)
		| (if (.evidence | has("unresolved")) then
			.evidence.unresolved = [.evidence.unresolved[] | select(IN($gone[]) | not) | select(IN($v | keys[]) | not)]
		   else . end)') || return 1

	# Unresolved, plus any stack entry nothing recorded a version for.
	local left
	left=$(printf '%s' "$candidate" | jq -r '
		((.evidence.unresolved // []) + (.applies_to.stack - ((.evidence.observed_on // {}) | keys)))
		| unique | join(", ")')
	if [[ -n "$left" ]]; then
		printf 'No source could read a version for: %s. Give each one with --version ENTRY=VERSION, move it to topics with --topic ENTRY if it is a concept rather than a tool, or drop it with --drop ENTRY if the lesson does not depend on it.\n' "$left" >&2
		return 1
	fi

	local stack observation scope
	stack=$(printf '%s' "$candidate" | jq -c '.applies_to.stack')
	observation=$(printf '%s' "$candidate" | jq -c '{observed_on: (.evidence.observed_on // {}), unresolved: (.evidence.unresolved // [])}')
	scope=$(librarian_lesson_scope_from_observation "$stack" "$observation")
	if printf '%s' "$scope" | jq -e '.kind == "unscoped"' >/dev/null 2>&1; then
		printf 'No version in this lesson gives a range: a date or other non-semver version is kept as evidence but cannot scope it (D4). Give an X.Y version with --version, move the entry to topics with --topic, or drop it with --drop if the lesson does not depend on it.\n' >&2
		return 1
	fi
	candidate=$(printf '%s' "$candidate" | jq -c --argjson sc "$scope" '.applies_to.scope = $sc') || return 1

	if [[ -n "$new_claim" || -n "$new_rationale" ]]; then
		candidate=$(printf '%s' "$candidate" | jq -c --arg c "$new_claim" --arg r "$new_rationale" '
			(if $c != "" then .claim = $c else . end)
			| (if $r != "" then .rationale = $r else . end)') || return 1
	fi

	edited=$(jq -cn --argjson a "$before" --argjson b "$candidate" '
		[ (if $a.claim != $b.claim then "claim" else empty end),
		  (if $a.rationale != $b.rationale then "rationale" else empty end),
		  (if $a.applies_to.stack != $b.applies_to.stack then "stack" else empty end),
		  (if ($a.evidence.observed_on // {}) != ($b.evidence.observed_on // {}) then "observed_on" else empty end) ]')
	# Compared as values, not text: a re-derived scope can reorder keys
	# without changing anything.
	local candidate_before=""
	jq -en --argjson a "$before" --argjson b "$candidate" '$a == $b' >/dev/null 2>&1 \
		|| candidate_before="$before"

	librarian_lesson_validate_confirmed "$candidate" 2>/dev/null || {
		printf 'Candidate does not validate; not nominated.\n' >&2
		return 1
	}
	_librarian_lesson_confirm_write "$path" "$proposal" "$lesson_id" "$visibility" human \
		"$candidate" "$candidate_before" "$edited"
}

# Hold a pending candidate against the unattended stage (ONL-112).
#
# The stage auto-confirms every parked pending candidate it finds, so a
# person's "not now" or "take that back" left a candidate exactly where the
# next scan would assert it again. .auto_hold is the marker the stage skips.
# It names the verb so `lessons show` can say why the candidate is waiting.
# A human confirm clears it; pass is terminal and needs nothing.
#
# Usage: librarian_lesson_hold <key> <lesson_id> <defer|withdraw>
librarian_lesson_hold() {
	local key="$1" lesson_id="$2" by="${3:-}"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1
	case "$by" in defer | withdraw) ;; *) return 1 ;; esac

	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local current_status
	current_status=$(jq -r '.status // ""' "$path" 2>/dev/null)
	if [[ "$current_status" != "pending" ]]; then
		if [[ "$current_status" == "confirmed" ]]; then
			printf 'Lesson %s is confirmed, not pending; withdraw takes it back and holds it.\n' "$lesson_id" >&2
		elif [[ "$current_status" == "kept_local" ]]; then
			printf 'Lesson %s was kept local as a memory; it is no longer a candidate.\n' "$lesson_id" >&2
		else
			printf 'Lesson %s is %s, not pending; there is nothing to hold.\n' "$lesson_id" "${current_status:-unreadable}" >&2
		fi
		return 1
	fi

	local now updated
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	updated=$(jq --arg by "$by" --arg t "$now" '.auto_hold = {by: $by, at: $t}' "$path" 2>/dev/null) || return 1
	[[ -z "$updated" || "$updated" == "null" ]] && return 1
	librarian_lesson_write_atomic "$path" "$updated"
}

# Withdraw a nomination, before the jury has seen the lesson.
#
# `confirmed` is otherwise terminal: confirm refuses a differing repeat and
# pass refuses a confirmed lesson. Those guards are correct — they are what
# keeps passed.jsonl from contradicting the proposal it describes — but they
# left no way back from confirming at the wrong visibility, and `public` is
# the tier that leaves this machine.
#
# Proceeds ONLY from `confirmed`. Every other status is refused, which is also
# what makes this forward-safe: when the jury stage introduces a status of its
# own, this verb refuses it through the catch-all with no change here.
#
# The lesson it returns to pending is held against the unattended stage, in
# the same write: a person taking a confirmation back has said "not like
# this", and the next scan must not confirm it again on a model's word
# (ONL-112).
#
# Usage: librarian_lesson_unconfirm <key> <lesson_id>
librarian_lesson_unconfirm() {
	local key="$1"
	local lesson_id="$2"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1

	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local current_status
	current_status=$(jq -r '.status // ""' "$path" 2>/dev/null)

	case "$current_status" in
		confirmed) ;;
		pending) return 0 ;;
		passed)
			# Passing is a different decision with its own durable record.
			# Silently moving it back to pending would leave passed.jsonl
			# asserting a decision the proposal contradicts.
			printf 'Lesson %s was passed on, not confirmed; withdraw does not undo that.\n' "$lesson_id" >&2
			return 1
			;;
		kept_local)
			printf 'Lesson %s was kept local as a memory; it is no longer a candidate.\n' "$lesson_id" >&2
			return 1
			;;
		*)
			printf 'Lesson %s has an unrecognized status: %s\n' "$lesson_id" "$current_status" >&2
			return 1
			;;
	esac

	# Restore the pre-confirm candidate when one was snapshotted, and delete
	# the snapshot either way. A stale snapshot left on a pending proposal is
	# indistinguishable from a live one at the next confirm, and would
	# silently revert a later legitimate rewrite. asserted_by is confirm-only
	# state too — a pending proposal never carries it — and so is
	# .confirm_edits, which describes an edit the restored candidate no longer
	# has. Both come off here for the same reason: leaving either behind would
	# make a pending lesson reached only through withdraw indistinguishable
	# from one that was always pending.
	local updated
	local now
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	updated=$(jq --arg t "$now" '
		(if has("candidate_before_confirm") then .candidate = .candidate_before_confirm else . end)
		| del(.candidate_before_confirm, .confirm_edits, .visibility, .confirmed_at, .asserted_by)
		| .status = "pending"
		| .auto_hold = {by: "withdraw", at: $t}
	' "$path" 2>/dev/null) || return 1
	[[ -z "$updated" || "$updated" == "null" ]] && return 1
	librarian_lesson_write_atomic "$path" "$updated"
}

# Decline to share a candidate.
#
# The file is KEPT. librarian_lesson_seen scans proposals/ by artifact_id, so
# leaving it in place is what stops the artifact being re-proposed on the next
# scan and re-paying for a transform whose answer the human already gave.
#
# The ledger is separate from declined.jsonl on purpose: that file records
# machine verdicts and feeds rubric tuning, and folding human intent into it
# would corrupt the signal it exists to carry.
#
# Usage: librarian_lesson_pass <key> <lesson_id> [reason]
librarian_lesson_pass() {
	local key="$1"
	local lesson_id="$2"
	local reason="${3:-}"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1

	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local current_status
	current_status=$(jq -r '.status // ""' "$path" 2>/dev/null)

	# Same reasoning as confirm: guard the transition. Passing twice must not
	# append a second ledger line, and a confirmed candidate must not be
	# silently un-confirmed — that would leave stale visibility/confirmed_at
	# behind and send a contradictory signal to the stages that select on
	# status downstream.
	case "$current_status" in
		pending) ;;
		passed) return 0 ;;
		confirmed)
			printf 'Lesson %s is confirmed for the jury; it cannot be passed on now.\n' "$lesson_id" >&2
			return 1
			;;
		kept_local)
			printf 'Lesson %s was kept local as a memory; it is no longer a candidate.\n' "$lesson_id" >&2
			return 1
			;;
		*)
			printf 'Lesson %s has an unrecognized status: %s\n' "$lesson_id" "$current_status" >&2
			return 1
			;;
	esac

	local artifact_id now updated
	artifact_id=$(jq -r '.artifact_id // ""' "$path" 2>/dev/null)
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

	updated=$(jq --arg t "$now" '. * {status: "passed", passed_at: $t}' "$path" 2>/dev/null) || return 1
	[[ -z "$updated" || "$updated" == "null" ]] && return 1
	librarian_lesson_write_atomic "$path" "$updated" || return 1

	local line
	line=$(jq -cn \
		--arg lesson_id "$lesson_id" \
		--arg artifact_id "$artifact_id" \
		--arg reason "$reason" \
		--arg at "$now" \
		'{lesson_id: $lesson_id, artifact_id: $artifact_id,
		  reason: (if $reason == "" then null else $reason end), passed_at: $at}') || return 1

	printf '%s\n' "$line" >> "$(librarian_lesson_passed_path "$key")"
}

# Re-read a pending candidate's versions and re-derive its scope (D2, D4, D5).
# For candidates proposed before the transform read versions itself: their
# scope came from the model, or they were parked unscoped. The stack is left
# as written, topics and all, since moving one is a person's call at
# nominate. Only pending candidates: a confirmed one is what a person
# nominated, and changing it under them would change what the jury judges.
#
# Usage: librarian_lesson_reobserve <key> <lesson_id>
librarian_lesson_reobserve() {
	local key="$1" lesson_id="$2"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1
	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local proposal status candidate
	proposal=$(jq '.' "$path" 2>/dev/null) || return 1
	status=$(printf '%s' "$proposal" | jq -r '.status // ""')
	[[ "$status" == "kept_local" ]] && {
		printf 'Lesson %s was kept local as a memory; it is no longer a candidate.\n' "$lesson_id" >&2
		return 1
	}
	[[ "$status" == "pending" ]] || {
		printf 'Lesson %s is %s, not pending; reobserve only re-reads pending candidates.\n' "$lesson_id" "${status:-unreadable}" >&2
		return 1
	}
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate')
	candidate=$(librarian_lesson_apply_observation "$candidate") || {
		printf 'Lesson %s has a stack that is not a list of tool names; it was not re-read.\n' "$lesson_id" >&2
		return 1
	}
	librarian_lesson_validate_candidate "$candidate" 2>/dev/null || {
		printf 'Lesson %s does not validate after re-reading; left as it was.\n' "$lesson_id" >&2
		return 1
	}

	local updated
	updated=$(printf '%s' "$proposal" | jq --argjson c "$candidate" '.candidate = $c') || return 1
	librarian_lesson_write_atomic "$path" "$updated" || return 1
	printf '%s' "$candidate" | jq -r '
		.applies_to.scope.kind + (if (.evidence.unresolved | length) > 0 then ":unresolved" else "" end)'
}
