#!/usr/bin/env bash
# Where cue keeps a session's state.
#
# Exposes:
#   cue_valid_session_id <id>   # 0 when the id is safe to use as a directory name
#   cue_session_dir <id>        # prints ${ONLOOKER_DIR:-$HOME/.onlooker}/cue/<id>
#
# The id comes from the hook input and becomes a path, so it is validated
# before anything is built from it: no slash, no dot-dot.

cue_valid_session_id() {
	[[ "${1:-}" =~ ^[A-Za-z0-9_-]{1,128}$ ]]
}

cue_session_dir() {
	printf '%s/cue/%s\n' "${ONLOOKER_DIR:-$HOME/.onlooker}" "${1:-}"
}
