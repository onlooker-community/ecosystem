#!/usr/bin/env bash
# Confirms a pending lesson the way nominate does, for tests that need a
# confirmed lesson to start from. It goes through _librarian_lesson_confirm_write,
# nominate's own write, so the transition guard, the confirmed validator and the
# file it writes are production's. The candidate is confirmed as it stands:
# seed a pending proposal whose scope already validates as confirmed (versioned
# or no_stack).
#
# asserted_by is "human" unless a test needs the unattended jury's filter, which
# only juries "model".
#
# Usage: seed_confirmed_lesson <key> <lesson_id> <visibility> [asserted_by]
seed_confirmed_lesson() {
	local key="$1" lesson_id="$2" visibility="$3" asserted_by="${4:-human}"
	local path proposal candidate
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	proposal=$(jq '.' "$path") || return 1
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate') || return 1
	_librarian_lesson_confirm_write "$path" "$proposal" "$lesson_id" "$visibility" \
		"$asserted_by" "$candidate" "" "[]" >/dev/null
}
