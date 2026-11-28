#!/usr/bin/env bash
# librarian-lesson-observe.sh: the versions a lesson's stack entries were
# observed on, read from the project rather than claimed by a model.
#
# The work is in librarian-lesson-observe.mjs, beside this file. Manifest
# parsing is JSON, YAML and TOML, which is node's job, not jq's. The path is
# resolved from this file, never from a caller's $PLUGIN_ROOT, so a sub-shell
# that loses PLUGIN_ROOT still finds it.
#
# Fail-soft: on a missing argument, no node, or any error, it prints nothing
# and the caller treats every entry as unresolved.

_LIBRARIAN_LESSON_OBSERVE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Usage: librarian_lesson_observe <project_key> <observed_at> <stack_json>
librarian_lesson_observe() {
	local key="${1:-}" observed_at="${2:-}" stack="${3:-}"
	[[ -z "$key" || -z "$observed_at" || -z "$stack" ]] && return 0
	command -v node >/dev/null 2>&1 || return 0
	node "${_LIBRARIAN_LESSON_OBSERVE_DIR}/librarian-lesson-observe.mjs" \
		"${ONLOOKER_DIR:-$HOME/.onlooker}" "$key" "$observed_at" "$stack" 2>/dev/null || true
}

# Read a candidate's stack versions from its project and derive its scope from
# them (D2, D4, D5). Shared by the transform and by reobserve, so a pending
# candidate re-read later gets exactly the scope a fresh transform would.
# Needs librarian-lesson-scope.sh sourced. Observe printing nothing, or
# printing a partial shape, makes every entry unresolved (D6).
#
# Usage: librarian_lesson_apply_observation <candidate_json>
librarian_lesson_apply_observation() {
	local candidate="${1:-}" stack project_key observed_at observation scope
	printf '%s' "$candidate" | jq -e '
		(.applies_to.stack | type == "array")
		and (.applies_to.stack | all(.[]; type == "string" and length > 0))' >/dev/null 2>&1 \
		|| return 1
	stack=$(printf '%s' "$candidate" | jq -c '.applies_to.stack')
	project_key=$(printf '%s' "$candidate" | jq -r '.evidence.project_key // ""')
	observed_at=$(printf '%s' "$candidate" | jq -r '.evidence.observed_at // ""')
	observation=$(librarian_lesson_observe "$project_key" "$observed_at" "$stack")
	printf '%s' "$observation" \
		| jq -e '(.observed_on | type == "object") and (.unresolved | type == "array")' >/dev/null 2>&1 \
		|| observation=$(jq -cn --argjson s "$stack" '{observed_on: {}, unresolved: $s}')
	scope=$(librarian_lesson_scope_from_observation "$stack" "$observation")
	printf '%s' "$candidate" | jq -c --argjson o "$observation" --argjson sc "$scope" '
		.evidence.observed_on = $o.observed_on
		| .evidence.unresolved = [$o.unresolved[]? | strings]
		| .applies_to.scope = $sc' 2>/dev/null
}
