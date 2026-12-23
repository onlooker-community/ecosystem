#!/usr/bin/env bats

# The survival scan (ONL-385): does a change's added text survive on the default
# branch? Driven through the SessionStart hook in the foreground, the way
# hooks.json calls it, against a fixture repository whose commit dates and
# ledger timestamps are set relative to now. Nothing here is a fixed date.
#
# Spec: docs/superpowers/specs/2026-12-22-code-survival-design.md

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/lineage"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	HOOK="${PLUGIN_ROOT}/scripts/hooks/lineage-session-start.sh"
	export _ONLOOKER_EVENT_JS="${REPO_ROOT}/scripts/lib/onlooker-event.mjs"
	export ONLOOKER_EVENTS_LOG="${ONLOOKER_DIR}/logs/onlooker-events.jsonl"
	mkdir -p "$(dirname "$ONLOOKER_EVENTS_LOG")"
	export LINEAGE_SURVIVAL_FOREGROUND=1

	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/onlooker-project-key.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/portable-lock.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/lineage-redact.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/lineage-record.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/lineage-ulid.sh"

	REPO="${BATS_TEST_TMPDIR}/proj"
	mkdir -p "$REPO"
	git init -q -b main "$REPO"
	git -C "$REPO" config user.email t@example.com
	git -C "$REPO" config user.name Test
	git -C "$REPO" config commit.gpgsign false
	git -C "$REPO" remote add origin https://example.com/onlooker/survival-test.git
	REPO_REAL=$(cd "$REPO" && pwd -P)
	KEY=$(onlooker_project_key "$REPO")
	DIR="${ONLOOKER_DIR}/lineage/${KEY}"
	NOW=$(date +%s)

	# Every run may scan; the throttle has its own test.
	_settings '{"lineage":{"survival":{"min_interval_minutes":0}}}'
}

# _settings <json>: user-scope settings, the layer a user override lives in.
_settings() {
	mkdir -p "${HOME}/.claude"
	printf '%s' "$1" > "${HOME}/.claude/settings.json"
}

# _ago <days, fractional allowed>: epoch seconds that many days before NOW.
_ago() { awk -v now="$NOW" -v d="$1" 'BEGIN { printf "%d", now - d * 86400 }'; }

# _commit <days_ago> <message>: commit everything, dated days_ago.
_commit() {
	local when
	when="@$(_ago "$1")"
	git -C "$REPO" add -A
	GIT_AUTHOR_DATE="$when" GIT_COMMITTER_DATE="$when" \
		git -C "$REPO" commit -q --allow-empty -m "$2"
}

# _write <rel> <content>: put a file in the working tree.
_write() {
	mkdir -p "$(dirname "${REPO}/$1")"
	printf '%s\n' "$2" > "${REPO}/$1"
}

# _record <days_ago> <tool> <rel> <added> [jq filter]: append a ledger record
# built by lineage's own builder, as the PostToolUse hook would. Records must
# be added in time order: change_id is a ULID, minted now.
_record() {
	local ago="$1" tool="$2" rel="$3" added="$4" filter="${5:-.}"
	local ts ti rec
	ts=$(_ago "$ago")
	case "$tool" in
		Edit) ti=$(jq -nc --arg s "$added" '{new_string: $s, old_string: ""}') ;;
		Write) ti=$(jq -nc --arg s "$added" '{content: $s}') ;;
		*) ti='{}' ;;
	esac
	if [[ "$tool" == "Bash" ]]; then
		rec=$(lineage_build_record "$(lineage_ulid)" "x" "$ts" "sess-1" "1" "Bash" \
			"${REPO_REAL}/${rel}" '{}' 4000 true "" "$added" "authored" "delta")
	else
		rec=$(lineage_build_record "$(lineage_ulid)" "x" "$ts" "sess-1" "1" "$tool" \
			"${REPO_REAL}/${rel}" "$ti" 4000 true "")
	fi
	rec=$(printf '%s' "$rec" | jq -c "$filter")
	lineage_append "$KEY" "$rec"
	sleep 0.002 # keep ULIDs strictly ordered
}

_scan() {
	jq -nc --arg cwd "$REPO" '{session_id:"sess-scan", cwd:$cwd, hook_event_name:"SessionStart"}' \
		> "${BATS_TEST_TMPDIR}/in.json"
	run "$HOOK" < "${BATS_TEST_TMPDIR}/in.json"
}

_measured() { grep '"event_type":"lineage.survival.measured"' "$ONLOOKER_EVENTS_LOG" 2>/dev/null | jq -c '.payload'; }
_scanned() { grep '"event_type":"lineage.survival.scanned"' "$ONLOOKER_EVENTS_LOG" 2>/dev/null | tail -1 | jq -c '.payload'; }

# A base file, committed 12 days ago, that later changes edit.
_base() {
	_write src/app.txt "$(printf 'base_line_alpha\nbase_line_beta')"
	_commit 12 base
}

@test "a landed Edit counts its new lines, and its context lines as preexisting" {
	_base
	_record 10 Edit src/app.txt "$(printf 'base_line_beta\nadded_line_kept\nadded_line_dropped')"
	_write src/app.txt "$(printf 'base_line_alpha\nbase_line_beta\nadded_line_kept')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	local m
	m=$(_measured)
	[ "$(printf '%s\n' "$m" | grep -c .)" -eq 1 ] || return 1
	printf '%s' "$m" | jq -e '
		.outcome == "measured" and .tool == "Edit" and .scope == "exact"
		and .reference == "default_branch" and .days_elapsed == 10
		and .lines_measured == 2 and .lines_surviving == 1
		and .lines_excluded.preexisting == 1 and .snippet_truncated == false' >/dev/null
}

@test "a cumulative Bash record does not count the earlier record's lines again" {
	_base
	_record 10 Bash src/app.txt "first_shell_line"
	_record 9.5 Bash src/app.txt "$(printf 'first_shell_line\nsecond_shell_line')" '.content_scope = "cumulative"'
	_write src/app.txt "$(printf 'base_line_alpha\nbase_line_beta\nfirst_shell_line\nsecond_shell_line')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	_measured | jq -se '
		length == 2
		and (.[1].scope == "cumulative" and .[1].lines_measured == 1
		     and .[1].lines_excluded.repeated == 1 and .[1].lines_surviving == 1)' >/dev/null
}

@test "trivial, redacted and truncated lines are excluded, and truncation is flagged" {
	_base
	_record 10 Edit src/app.txt "x" \
		'.added_snippets = ["kept_line_value\n}\nkey = [REDACTED:secret]\npartial_lin… [truncated 80 chars]"] | .lines_added = 9'
	_write src/app.txt "$(printf 'base_line_alpha\nkept_line_value\n}')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	_measured | jq -e '
		.lines_added == 9 and .lines_measured == 1 and .lines_surviving == 1
		and .lines_excluded.trivial == 1 and .lines_excluded.redacted == 1
		and .snippet_truncated == true' >/dev/null
}

@test "a file renamed across directories is followed to its new path" {
	_base
	_record 10 Edit src/app.txt "moved_line_survives"
	_write src/app.txt "$(printf 'base_line_alpha\nmoved_line_survives')"
	_commit 9 land
	mkdir -p "${REPO}/lib/deep"
	git -C "$REPO" mv src/app.txt lib/deep/renamed.txt
	_commit 8 move

	_scan
	[ "$status" -eq 0 ] || return 1
	_measured | jq -e '.outcome == "measured" and .lines_measured == 1 and .lines_surviving == 1' >/dev/null
}

@test "a landed file that was later deleted is file_deleted, at zero" {
	_base
	_record 10 Edit src/app.txt "doomed_line_here"
	_write src/app.txt "$(printf 'base_line_alpha\ndoomed_line_here')"
	_commit 9 land
	git -C "$REPO" rm -q src/app.txt
	_commit 8 delete

	_scan
	[ "$status" -eq 0 ] || return 1
	_measured | jq -e '.outcome == "file_deleted" and .lines_measured == 1 and .lines_surviving == 0' >/dev/null
}

@test "a change that has not landed is held, then measured once it lands" {
	_base
	_record 10 Write notes/plan.txt "late_branch_line"

	_scan
	[ "$status" -eq 0 ] || return 1
	[ -z "$(_measured)" ] || return 1
	_scanned | jq -e '.held == 1 and .measured == 0' >/dev/null || return 1
	jq -e '.held | length == 1' "${DIR}/survival.json" >/dev/null || return 1

	# The branch merges today.
	_write notes/plan.txt "late_branch_line"
	_commit 0 merge

	_scan
	[ "$status" -eq 0 ] || return 1
	_scanned | jq -e '.held == 0 and .released == 1 and .measured == 1' >/dev/null || return 1
	_measured | jq -e '.outcome == "measured" and .lines_surviving == 1 and .days_elapsed == 10' >/dev/null
}

@test "an existing file edited on a branch that has not merged is held, not measured at zero" {
	_base
	_record 10 Edit src/app.txt "unmerged_branch_line"

	_scan
	[ "$status" -eq 0 ] || return 1
	[ -z "$(_measured)" ] || return 1
	_scanned | jq -e '.held == 1' >/dev/null
}

@test "a change still unlanded when the landing window closes is not_landed" {
	_settings '{"lineage":{"survival":{"min_interval_minutes":0,"backfill_max_age_days":0}}}'
	_base
	_record 40 Write scratch/idea.txt "$(printf 'never_merged_one\nnever_merged_two')"

	_scan
	[ "$status" -eq 0 ] || return 1
	_measured | jq -e '.outcome == "not_landed" and .lines_measured == 2 and .lines_surviving == 0' >/dev/null || return 1
	_scanned | jq -e '.held == 0' >/dev/null
}

@test "unknown-author, tool-generated and linguist-generated changes are counted, not measured" {
	_write .gitattributes "gen/* linguist-generated"
	_write gen/out.txt "generated_line_value"
	_base
	_record 10 Edit src/app.txt "unknown_author_line" '.authorship = "unknown" | del(.session_id)'
	_record 10 Bash src/app.txt "formatter_line_value" '.provenance_kind = "tool_generated"'
	_record 10 Edit gen/out.txt "generated_line_value2"
	_write gen/out.txt "$(printf 'generated_line_value\ngenerated_line_value2')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	[ -z "$(_measured)" ] || return 1
	_scanned | jq -e '
		.skipped.unknown_author == 1 and .skipped.tool_generated == 1
		and .skipped.generated_file == 1 and .records_considered == 3' >/dev/null
}

@test "a deleted worktree's path resolves by suffix, a bare filename does not, and rel_path wins" {
	_write src/deep/c.txt "suffix_line_kept"
	_write README.md "readme_line_kept"
	_base
	_record 10 Edit src/deep/c.txt "suffix_line_kept2" ".file_path = \"/gone/worktree/src/deep/c.txt\""
	_record 10 Edit README.md "readme_line_kept2" '.file_path = "/gone/worktree/README.md"'
	_record 10 Edit src/deep/c.txt "relpath_line_kept" '.file_path = "/elsewhere/x.txt" | .rel_path = "src/deep/c.txt"'
	_write src/deep/c.txt "$(printf 'suffix_line_kept\nsuffix_line_kept2\nrelpath_line_kept')"
	_write README.md "$(printf 'readme_line_kept\nreadme_line_kept2')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	_measured | jq -se '
		map(.outcome) == ["measured", "path_unresolved", "measured"]
		and .[0].lines_surviving == 1 and .[2].lines_surviving == 1' >/dev/null
}

@test "a change is measured once: a second run emits no measured events" {
	_base
	_record 10 Edit src/app.txt "once_only_line"
	_write src/app.txt "$(printf 'base_line_alpha\nonce_only_line')"
	_commit 9 land

	_scan
	_scan
	[ "$status" -eq 0 ] || return 1
	[ "$(_measured | grep -c .)" -eq 1 ] || return 1
	_scanned | jq -e '.measured == 0 and .stop_reason == "caught_up"' >/dev/null
}

@test "the event cap stops a run and the backlog finishes on later runs, without duplicates" {
	_settings '{"lineage":{"survival":{"min_interval_minutes":0,"max_events_per_run":1}}}'
	_base
	_record 10 Edit src/app.txt "capped_line_one"
	_record 10 Edit src/app.txt "capped_line_two"
	_record 10 Edit src/app.txt "capped_line_three"
	_write src/app.txt "$(printf 'capped_line_one\ncapped_line_two\ncapped_line_three')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	_scanned | jq -e '.stop_reason == "event_cap" and .measured == 1 and .backlog_remaining == 2' >/dev/null || return 1
	_scan
	_scan
	_scanned | jq -e '.stop_reason == "caught_up" and .backlog_remaining == 0' >/dev/null || return 1
	_measured | jq -se 'length == 3 and (map(.change_id) | unique | length) == 3' >/dev/null
}

@test "a run past its budget stops before measuring and leaves the backlog" {
	_settings '{"lineage":{"survival":{"min_interval_minutes":0,"budget_ms":0}}}'
	_base
	_record 10 Edit src/app.txt "budget_line_value"
	_write src/app.txt "budget_line_value"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	_scanned | jq -e '.stop_reason == "budget" and .records_considered == 0 and .backlog_remaining == 1' >/dev/null || return 1

	_settings '{"lineage":{"survival":{"min_interval_minutes":0}}}'
	_scan
	_measured | jq -se 'length == 1' >/dev/null
}

@test "the first scan skips changes older than the backfill window" {
	_base
	_record 40 Edit src/app.txt "ancient_line_value"
	_record 10 Edit src/app.txt "recent_line_value"
	_write src/app.txt "$(printf 'ancient_line_value\nrecent_line_value')"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	_scanned | jq -e '.skipped.backfill == 1 and .measured == 1' >/dev/null || return 1
	jq -e '.backfill_before_epoch > 0' "${DIR}/survival.json" >/dev/null
}

@test "every event of a run goes through one emit-batch process" {
	local real_node shim="${BATS_TEST_TMPDIR}/shim"
	real_node=$(command -v node)
	mkdir -p "$shim"
	cat > "${shim}/node" <<SHIM
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "${BATS_TEST_TMPDIR}/node-calls"
exec "$real_node" "\$@"
SHIM
	chmod +x "${shim}/node"
	_base
	_record 10 Edit src/app.txt "batch_line_one"
	_record 10 Edit src/app.txt "batch_line_two"
	_write src/app.txt "$(printf 'batch_line_one\nbatch_line_two')"
	_commit 9 land

	PATH="${shim}:${PATH}" _scan
	[ "$status" -eq 0 ] || return 1
	[ "$(_measured | grep -c .)" -eq 2 ] || return 1
	[ "$(grep -c 'emit-batch' "${BATS_TEST_TMPDIR}/node-calls")" -eq 1 ] || return 1
	[ "$(grep -c ' emit$' "${BATS_TEST_TMPDIR}/node-calls")" -eq 0 ]
}

@test "events carry no path and no line text" {
	_base
	_record 10 Edit src/app.txt "secretive_line_text"
	_write src/app.txt "secretive_line_text"
	_commit 9 land

	_scan
	[ "$status" -eq 0 ] || return 1
	[ -n "$(_measured)" ] || return 1
	! grep 'lineage.survival' "$ONLOOKER_EVENTS_LOG" | grep -q -e 'secretive_line_text' -e 'src/app.txt' -e "$REPO_REAL" || return 1
	# The exact key set: a new field is a deliberate schema change, never a leak.
	_measured | jq -e 'keys == ["change_id","days_elapsed","lines_added","lines_excluded",
		"lines_measured","lines_surviving","outcome","project_key","reference",
		"scope","snippet_truncated","tool"]' >/dev/null
}

@test "a repository with no commits ends the scan with no_reference" {
	_record 10 Edit src/app.txt "orphan_line_value"

	_scan
	[ "$status" -eq 0 ] || return 1
	_scanned | jq -e '.stop_reason == "no_reference" and .measured == 0' >/dev/null
}

@test "without a ledger the hook starts nothing" {
	_base
	_scan
	[ "$status" -eq 0 ] || return 1
	[ -z "$(_scanned)" ] || return 1
	[ ! -f "${DIR}/survival.json" ]
}

@test "disabled in settings, the hook starts nothing" {
	_settings '{"lineage":{"survival":{"enabled":false}}}'
	_base
	_record 10 Edit src/app.txt "disabled_line_value"
	_scan
	[ "$status" -eq 0 ] || return 1
	[ -z "$(_scanned)" ]
}

@test "a scan within min_interval_minutes of the last one is skipped" {
	_settings '{"lineage":{"survival":{"min_interval_minutes":60}}}'
	_base
	_record 10 Edit src/app.txt "throttle_line_value"
	_scan
	_scan
	[ "$status" -eq 0 ] || return 1
	[ "$(grep -c '"event_type":"lineage.survival.scanned"' "$ONLOOKER_EVENTS_LOG")" -eq 1 ]
}

@test "a failing node leaves the session alone and emits nothing" {
	local shim="${BATS_TEST_TMPDIR}/shim"
	mkdir -p "$shim"
	printf '#!/usr/bin/env bash\nexit 1\n' > "${shim}/node"
	chmod +x "${shim}/node"
	_base
	_record 10 Edit src/app.txt "broken_node_line"

	PATH="${shim}:${PATH}" _scan
	[ "$status" -eq 0 ] || return 1
	[ -z "$(_scanned)" ]
}

@test "the PostToolUse hook writes rel_path on new records" {
	local post="${PLUGIN_ROOT}/scripts/hooks/lineage-post-tool-use.sh"
	mkdir -p "${REPO}/src"
	jq -nc --arg cwd "$REPO" --arg f "${REPO}/src/new.txt" \
		'{session_id:"sess-1", cwd:$cwd, tool_name:"Write", tool_use_id:"toolu_x", transcript_path:"",
		  tool_input:{file_path:$f, content:"hello_rel_path"}}' > "${BATS_TEST_TMPDIR}/post.json"
	run "$post" < "${BATS_TEST_TMPDIR}/post.json"
	[ "$status" -eq 0 ] || return 1
	[ "$(jq -rs '.[0].rel_path' "${DIR}/changes.jsonl")" = "src/new.txt" ]
}
