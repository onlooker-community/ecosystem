#!/usr/bin/env bats

# Cartographer's three analyzers call the model through the shared wrapper
# (ONL-375), each under its own purpose, so an audit's spend can be split by
# analyzer.
#
# run-audit.sh runs each analyzer in a fresh `bash -c` that sources only
# cartographer-analyze.sh, so that lib has to bring the wrapper and the
# emitter with it. The driver below does the same. cartographer_emit_event is
# then replaced with a recorder, so each case reads exactly what the analyzer
# handed its emitter.

setup() {
	# shellcheck source=../helpers/setup.bash
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	PLUGIN_ROOT="${REPO_ROOT}/plugins/cartographer"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	export ONLOOKER_EVENTS_LOG="${BATS_TEST_TMPDIR}/llm-events.jsonl"
	: > "$ONLOOKER_EVENTS_LOG"

	FILES_DIR="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$FILES_DIR"
	# The missing path gives stale_ref a candidate; with none it makes no call.
	printf '# Rules\nAlways use tabs.\nRun ./scripts/gone.sh first.\n' > "${FILES_DIR}/CLAUDE.md"
	printf '# Global\nAlways use spaces.\n' > "${BATS_TEST_TMPDIR}/global.md"
	export FILES_JSON
	FILES_JSON=$(jq -cn --arg f "${FILES_DIR}/CLAUDE.md" '[$f]')
	export GLOBAL_JSON
	GLOBAL_JSON=$(jq -cn --arg f "${BATS_TEST_TMPDIR}/global.md" '[$f]')

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<-'STUB'
		#!/usr/bin/env bash
		cat >/dev/null
		jq -cn '{type: "result", is_error: false, num_turns: 1, result: "[]",
			usage: {input_tokens: 2, cache_read_input_tokens: 15799, output_tokens: 3,
				cache_creation: {ephemeral_5m_input_tokens: 0, ephemeral_1h_input_tokens: 500}},
			modelUsage: {"claude-haiku-4-5-20251001": {}}}'
	STUB
	chmod +x "${STUB_BIN}/claude"

	DRIVER="${BATS_TEST_TMPDIR}/drive.sh"
	cat > "$DRIVER" <<-'DRV'
		#!/usr/bin/env bash
		set -uo pipefail
		source "${CLAUDE_PLUGIN_ROOT}/scripts/lib/cartographer-analyze.sh"
		declare -F onlooker_llm_call >/dev/null || { echo "wrapper not sourced"; exit 9; }
		declare -F cartographer_emit_event >/dev/null || { echo "emitter not sourced"; exit 9; }
		cartographer_emit_event() {
			jq -cn --arg t "$1" --argjson p "$2" \
				'{plugin: "cartographer", event_type: $t, payload: $p}' >> "$ONLOOKER_EVENTS_LOG"
		}
		case "$1" in
		contradiction) cartographer_analyze_contradiction "$FILES_JSON" claude-haiku-4-5-20251001 30 ;;
		stale_ref) cartographer_analyze_stale_ref "$FILES_JSON" "$FILES_DIR" claude-haiku-4-5-20251001 30 ;;
		scope_collision) cartographer_analyze_scope_collision "$GLOBAL_JSON" "$FILES_JSON" claude-haiku-4-5-20251001 30 ;;
		esac
	DRV
	chmod +x "$DRIVER"
}

_analyze() {
	run env PATH="${STUB_BIN}:${PATH}" CLAUDE_CODE_EXECPATH="" \
		ONLOOKER_EVENTS_LOG="$ONLOOKER_EVENTS_LOG" \
		FILES_JSON="$FILES_JSON" GLOBAL_JSON="$GLOBAL_JSON" FILES_DIR="$FILES_DIR" \
		bash "$DRIVER" "$1"
}

@test "sourcing the analyze lib alone brings the wrapper and the emitter" {
	_analyze contradiction
	[ "$status" -ne 9 ] || { echo "$output"; return 1; }
	[ "$output" = "[]" ]
}

@test "each analyzer records its call under its own purpose" {
	local analyzer purpose
	for analyzer in contradiction stale_ref scope_collision; do
		_analyze "$analyzer"
		[ "$status" -eq 0 ] || { echo "${analyzer}: ${output}"; return 1; }
	done
	await_events onlooker.llm.completed 3 10 || return 1
	for purpose in contradiction_scan stale_ref_scan scope_collision_scan; do
		jq -s -e --arg p "$purpose" \
			'map(select(.payload.purpose == $p and .plugin == "cartographer"
				and .payload.cache_write_1h == 500)) | length == 1' \
			"$ONLOOKER_EVENTS_LOG" >/dev/null || { echo "no event for ${purpose}"; return 1; }
	done
}
