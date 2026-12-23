#!/usr/bin/env bash
# Config resolution for lineage.
#
# Uses the vendored config loader (scripts/lib/config-loader.sh is canonical).
# Reads five layers, latest wins:
#   1. plugins/lineage/config.json (defaults shipped with the plugin)
#   2. <claude_dir>/settings.json
#   3. <claude_dir>/settings.local.json (local overrides user)
#   4. <worktree>/.claude/settings.json
#   5. <parent>/.claude/settings.local.json (local overrides project)
#
# Layers 4 and 5 resolve against DIFFERENT roots. settings.json is committed and
# therefore branch-scoped; settings.local.json is gitignored, so git worktree add
# never copies it and it lives only in the main checkout. config_load_plugin
# takes a session cwd and derives both roots itself (ecosystem-449.37).
#
# Exposes:
#   lineage_config_load <cwd>    # populates _lineage_CONFIG (JSON)
#   lineage_config_get <jq-path>       # echoes string value (empty if unset)
#   lineage_config_get_json <jq-path>  # echoes JSON value (null if unset)

# BASH_SOURCE is empty outside bash, which would point the loader lookup at the
# working directory and blame the package. Say what is actually wrong (ONL-230).
if [ -z "${BASH_VERSION:-}" ]; then
	printf 'lineage: needs bash, but this shell is not bash; run it with bash\n' >&2
	exit 1
fi

# Resolve the vendored loader from this file's own location. $PLUGIN_ROOT is
# whatever the sourcing scope happened to set, so a sub-shell that inherits
# CLAUDE_PLUGIN_ROOT but not PLUGIN_ROOT would lose every accessor silently.
# The loader is a sibling rather than a path up to the repo root, because an
# installed plugin is its own tree with no ecosystem checkout above it.
_LINEAGE_CONFIG_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_LINEAGE_CONFIG_LOADER="${_LINEAGE_CONFIG_LIB_DIR}/config-loader.sh"
if [[ ! -f "$_LINEAGE_CONFIG_LOADER" ]]; then
	printf 'lineage: missing %s — plugin package is incomplete\n' \
		"$_LINEAGE_CONFIG_LOADER" >&2
	exit 1
fi
# shellcheck source=plugins/lineage/scripts/lib/config-loader.sh
source "$_LINEAGE_CONFIG_LOADER"

_lineage_CONFIG="{}"

lineage_config_load() {
	local cwd="${1:-}"
	config_load_plugin "lineage" "$cwd" "_lineage_CONFIG"
	return 0
}

lineage_config_get() {
	local path="$1"
	config_get "_lineage_CONFIG" "${path}"
}

lineage_config_get_json() {
	local path="$1"
	config_get_json "_lineage_CONFIG" "${path}"
}

lineage_config_max_snippet_chars() {
	local v
	v=$(lineage_config_get '.lineage.max_snippet_chars')
	printf '%s' "${v:-4000}"
}

lineage_config_redact_enabled() {
	local v
	v=$(lineage_config_get '.lineage.redact_secrets')
	[[ "$v" != "false" ]]
}

# Seconds subtracted from a Bash call's start bound before an mtime counts as
# predating it (lineage_call_start_bound). A non-integer override falls back
# to the default rather than reaching arithmetic.
lineage_config_attribution_slack_seconds() {
	config_get_int "_lineage_CONFIG" '.lineage.attribution_slack_seconds' 2
}

lineage_config_prompt_source() {
	local v
	v=$(lineage_config_get '.lineage.prompt_source')
	printf '%s' "${v:-historian_then_transcript}"
}

lineage_config_ignore_globs() {
	lineage_config_get_json '.lineage.ignore_globs // ["**/.git/**","**/node_modules/**","**/dist/**","**/*.lock","**/package-lock.json","**/pnpm-lock.yaml","**/yarn.lock","**/bun.lockb"]' | jq -r '.[]'
}

# Survival scan (ONL-385). Off only when explicitly false.
lineage_config_survival_enabled() {
	local v
	v=$(lineage_config_get '.lineage.survival.enabled')
	[[ "$v" != "false" ]]
}

# A numeric survival setting, checked at read time: anything that is not a
# non-negative integer falls back to the shipped default, so a typo in
# settings.json can never reach arithmetic or zero out a window.
# Usage: lineage_config_survival_int <key>
lineage_config_survival_int() {
	local key="$1" dflt
	case "$key" in
		days) dflt=7 ;;
		landing_window_days) dflt=30 ;;
		budget_ms) dflt=5000 ;;
		max_events_per_run) dflt=200 ;;
		min_interval_minutes) dflt=60 ;;
		backfill_max_age_days) dflt=30 ;;
		min_line_chars) dflt=4 ;;
		*) return 1 ;;
	esac
	config_get_int "_lineage_CONFIG" ".lineage.survival.${key}" "$dflt"
}
