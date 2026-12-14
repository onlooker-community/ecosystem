#!/usr/bin/env bash
# Read a rotated log as one stream (ONL-349).
#
# The store prune splits logs/onlooker-events.jsonl and logs/hook-health.jsonl
# into one gzip segment per month (scripts/lib/onlooker-log-rotate.mjs):
#
#   onlooker-events.2026-11.jsonl.gz       November's lines
#   onlooker-events.rotating-<pid>.jsonl   a rotation in progress, or one that
#                                          crashed and waits for the next GC
#   onlooker-events.jsonl                  live, appended to by every hook
#
# A reader that opens only the live file sees almost nothing right after a
# rotation, so anything that needs history reads through this instead.
#
# This lib is VENDORED into the plugins that read history by
# scripts/sync-shared-libs.sh. Edit the canonical copy at scripts/lib/, run the
# sync script, commit both. It depends on nothing but bash, coreutils and gzip.

# Usage: onlooker_log_cat <live-path> [since-days]
# Prints the segments (oldest first), any rotation in progress, then the live
# file. With since-days, skips segments whose whole month ended before then;
# callers still filter lines by timestamp. Prints nothing when there is no log.
# Returns 1 when a file that exists could not be read, so a caller can tell an
# unreadable log from an empty one; it still prints every file it could read.
onlooker_log_cat() {
	local live="$1" since_days="${2:-}"
	local dir base cutoff_month="" f month rc=0
	dir=$(dirname "$live")
	base=$(basename "$live" .jsonl)

	if [[ -n "$since_days" ]]; then
		cutoff_month=$(date -u -v "-${since_days}d" '+%Y-%m' 2>/dev/null \
			|| date -u -d "-${since_days} days" '+%Y-%m' 2>/dev/null) || cutoff_month=""
	fi

	# Glob expansion is sorted, and YYYY-MM sorts chronologically.
	for f in "${dir}/${base}".[0-9][0-9][0-9][0-9]-[0-9][0-9].jsonl.gz; do
		[[ -f "$f" ]] || continue
		month="${f#"${dir}/${base}".}"
		month="${month%.jsonl.gz}"
		if [[ -n "$cutoff_month" && "$month" < "$cutoff_month" ]]; then
			continue
		fi
		gzip -dc "$f" 2>/dev/null || rc=1
	done
	for f in "${dir}/${base}".rotating-*.jsonl "$live"; do
		[[ -f "$f" ]] || continue
		cat "$f" 2>/dev/null || rc=1
	done
	return "$rc"
}
