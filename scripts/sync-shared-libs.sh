#!/usr/bin/env bash
# Propagate the shared libs into every plugin's scripts/lib/.
#
# These libs are vendored rather than shared. Each plugin publishes rooted at
# ./plugins/<name>, so an installed plugin is its own tree with no ecosystem
# checkout above it and cannot reach a repo-root path — it would source
# nothing, define no functions, and fail in silence (ecosystem-ber).
# Edit the canonical copy, run this, commit the result.
#
# Two policies. SHARED_LIBS land in every plugin, because every hook uses
# them. ON_DEMAND_LIBS land only where a copy already exists, because only a
# few plugins lock and a copy nobody sources is noise that still has to be
# kept in sync. The cost of that policy is that adopting one means copying it
# in by hand first; shared-lib-vendoring.bats fails the build if a plugin
# sources a lib it has not vendored, so the mistake cannot be silent.
#
# Drift is caught by test/bats/shared-lib-vendoring.bats and
# test/bats/config-lib-self-locating.bats.
#
# Usage:
#   scripts/sync-shared-libs.sh           # write the copies
#   scripts/sync-shared-libs.sh --check   # report drift, write nothing
#   scripts/sync-shared-libs.sh --adopt <lib> <plugin>...
#                                         # first copy of an on-demand lib
#
# --adopt exists because on-demand libs are never created by a plain sync, so
# the first copy used to be made by hand. That copy now comes from the same
# script as every later one (ONL-375).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib-fingerprint.sh
source "${REPO_ROOT}/scripts/lib-fingerprint.sh"
SHARED_LIBS=(config-loader.sh hook-health.sh substrate-resolve.sh event-append.sh)
ON_DEMAND_LIBS=(portable-lock.sh watch-unmatched.sh onlooker-project-key.sh onlooker-secret-patterns.sh onlooker-secret-patterns.json log-segments.sh onlooker-llm.sh onlooker-shell-parse.sh onlooker-shell-kind.sh)

if [[ "${1:-}" == "--adopt" ]]; then
	lib="${2:-}"
	[[ $# -ge 3 ]] || {
		printf 'usage: %s --adopt <lib> <plugin>...\n' "$0" >&2
		exit 2
	}
	shift 2
	known=0
	for od in "${ON_DEMAND_LIBS[@]}"; do
		[[ "$lib" == "$od" ]] && known=1
	done
	[[ "$known" -eq 1 ]] || {
		printf '%s is not in ON_DEMAND_LIBS; shared libs are already in every plugin\n' "$lib" >&2
		exit 2
	}
	canonical="${REPO_ROOT}/scripts/lib/${lib}"
	for plugin in "$@"; do
		lib_dir="${REPO_ROOT}/plugins/${plugin}/scripts/lib"
		[[ -d "$lib_dir" ]] || {
			printf 'no such plugin lib directory: %s\n' "${lib_dir#"${REPO_ROOT}/"}" >&2
			exit 2
		}
		cmp -s "$canonical" "${lib_dir}/${lib}" 2>/dev/null && continue
		cp "$canonical" "${lib_dir}/${lib}"
		printf 'adopted %s\n' "plugins/${plugin}/scripts/lib/${lib}"
	done
	exit 0
fi

check_only=0
[[ "${1:-}" == "--check" ]] && check_only=1

drift=0

for lib in "${SHARED_LIBS[@]}" "${ON_DEMAND_LIBS[@]}"; do
	canonical="${REPO_ROOT}/scripts/lib/${lib}"
	[[ -f "$canonical" ]] || {
		printf 'missing canonical lib: %s\n' "$canonical" >&2
		exit 1
	}

	# Stamp the canonical copy with its own content fingerprint before
	# propagating, so every vendored copy carries a value that matches its
	# bytes (ecosystem-449.31). Done here rather than by hand because a
	# fingerprint someone has to remember to update is just another label that
	# can lie about the file it labels.
	if grep -q "^${LIB_FINGERPRINT_MARKER}" "$canonical"; then
		if [[ "$check_only" -eq 1 ]]; then
			if [[ "$(lib_fingerprint "$canonical")" != "$(lib_fingerprint_stamped "$canonical")" ]]; then
				printf 'stale fingerprint: %s\n' "${canonical#"${REPO_ROOT}/"}" >&2
				drift=$((drift + 1))
			fi
		elif lib_fingerprint_stamp "$canonical"; then
			printf 'stamped %s (%s)\n' "${canonical#"${REPO_ROOT}/"}" "$(lib_fingerprint_stamped "$canonical")"
		fi
	fi

	on_demand=0
	for od in "${ON_DEMAND_LIBS[@]}"; do
		[[ "$lib" == "$od" ]] && on_demand=1
	done

	while IFS= read -r plugin_dir; do
		dest="${plugin_dir}/scripts/lib/${lib}"
		[[ -d "${plugin_dir}/scripts/lib" ]] || continue
		# On-demand libs are never created, only refreshed where vendored.
		[[ "$on_demand" -eq 1 && ! -f "$dest" ]] && continue
		cmp -s "$canonical" "$dest" 2>/dev/null && continue
		drift=$((drift + 1))
		if [[ "$check_only" -eq 1 ]]; then
			printf 'out of sync: %s\n' "${dest#"${REPO_ROOT}/"}" >&2
		else
			cp "$canonical" "$dest"
			printf 'synced %s\n' "${dest#"${REPO_ROOT}/"}"
		fi
	done < <(find "${REPO_ROOT}/plugins" -maxdepth 1 -mindepth 1 -type d | sort)
done

if [[ "$check_only" -eq 1 ]]; then
	[[ "$drift" -eq 0 ]] || {
		printf '%d copy/copies out of sync — run scripts/sync-shared-libs.sh\n' "$drift" >&2
		exit 1
	}
	printf 'all vendored copies match their canonical libs\n'
	exit 0
fi

printf '%d copy/copies updated\n' "$drift"
