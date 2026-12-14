#!/usr/bin/env bash
# Config resolution for cue.
#
# Uses the vendored config loader beside this file, so cue reads the same
# layers as every plugin: its own config.json, then user and project settings.
#
# Exposes:
#   cue_config_load <cwd>           # populates _cue_CONFIG (JSON)
#   cue_config_get <jq-path>        # echoes string value (empty if unset)
#   cue_config_get_json <jq-path>   # echoes JSON value (null if unset)

if [ -z "${BASH_VERSION:-}" ]; then
	printf 'cue: needs bash, but this shell is not bash; run it with bash\n' >&2
	exit 1
fi
_CUE_CONFIG_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_CUE_CONFIG_LOADER="${_CUE_CONFIG_LIB_DIR}/config-loader.sh"
if [[ ! -f "$_CUE_CONFIG_LOADER" ]]; then
	printf 'cue: missing %s — plugin package is incomplete\n' \
		"$_CUE_CONFIG_LOADER" >&2
	exit 1
fi
# shellcheck source=plugins/cue/scripts/lib/config-loader.sh
source "$_CUE_CONFIG_LOADER"

_cue_CONFIG="{}"

cue_config_load() {
	local cwd="${1:-}"
	config_load_plugin "cue" "$cwd" "_cue_CONFIG"
	return 0
}

cue_config_get() {
	config_get "_cue_CONFIG" "${1:-}"
}

cue_config_get_json() {
	config_get_json "_cue_CONFIG" "${1:-}"
}
