#!/usr/bin/env bash
# onlooker-llm.sh — the one way a plugin starts a nested `claude -p` (ONL-375).
#
# This file is VENDORED into the plugins that call a model. Edit this canonical
# copy and run scripts/sync-shared-libs.sh to propagate it; drift is caught by
# test/bats/shared-lib-vendoring.bats.
#
# Every plugin used to build its own call, and each copy repeated the same
# binary lookup, the same flags and the same timeout ladder. None of them
# reported what a call used: the nested sessions run with hooks disabled, so
# they emit no session.start, and `onlooker sync` reads token usage only for
# sessions in the event log. A plugin's spend was invisible.
#
# onlooker_llm_call runs the call with --output-format json, prints only the
# reply text, and emits one onlooker.llm.* event with the tokens by category.
#
# Usage:
#   onlooker_llm_call <plugin> <purpose> <model> <timeout_s> <prompt_file> \
#     [--cwd DIR] [--agent NAME] [--max-turns N] [--settings-extra JSON] \
#     [--emit FN]
#
#   model        may be empty, and then no --model is passed.
#   prompt_file  is the call's stdin, so ingested text never reaches argv.
#   --emit FN    the plugin's emitter, called as `FN <event_type> <payload>`.
#
# Stdout: the reply text (`.result`), and only when the call succeeded.
# Stderr: one line, at most 200 characters, when it did not.
# Exit:   0 ok, 124 timed out, 1 failed, 2 skipped (no claude binary).
#
# Avoid associative arrays and ${var,,} so bash 3.2 (macOS default) works.

# On since @onlooker-community/schema 3.17.0 registered the onlooker.llm.*
# types. Set to 0 to make calls without recording them.
_ONLOOKER_LLM_EMIT="${_ONLOOKER_LLM_EMIT:-1}"

# Milliseconds since the epoch. Prefers hook-health's clock, which every
# adopting plugin vendors; perl is the fallback it measured at 6.9ms.
_onlooker_llm_now_ms() {
	if declare -F _hook_health_now_ms >/dev/null 2>&1; then
		_hook_health_now_ms
		return 0
	fi
	perl -MTime::HiRes -e 'printf "%d", Time::HiRes::time() * 1000' 2>/dev/null \
		|| printf '%s000' "$(date +%s 2>/dev/null || printf 0)"
}

# _onlooker_llm_payload <outcome> <purpose> <requested_model> <duration_ms> [result_json]
# The event payload. Tokens come from the CLI's result JSON and are null when
# it gave none, because 0 would read as free. The model is the one the CLI
# reports using, else the requested one if it is a model id, else "unknown".
_onlooker_llm_payload() {
	local outcome="$1" purpose="$2" requested="$3" duration_ms="$4" result_json="${5:-}"
	[[ "$requested" =~ ^claude-[a-z0-9.-]+$ ]] || requested="unknown"
	[[ "$duration_ms" =~ ^[0-9]+$ ]] || duration_ms=0
	[[ -n "$result_json" ]] || result_json='{}'
	printf '%s' "$result_json" | jq -c \
		--arg outcome "$outcome" \
		--arg purpose "$purpose" \
		--arg requested "$requested" \
		--argjson duration_ms "$duration_ms" \
		'def count: if type == "number" and . >= 0 then floor else null end;
		 (.usage // {}) as $u
		 | ((.modelUsage // {}) | keys) as $models
		 | {
			purpose: $purpose,
			outcome: $outcome,
			model: (if ($models | length) == 1 then $models[0]
			        elif ($models | length) > 1 then "mixed"
			        else $requested end),
			input: ($u.input_tokens | count),
			cache_write_5m: ($u.cache_creation.ephemeral_5m_input_tokens | count),
			cache_write_1h: ($u.cache_creation.ephemeral_1h_input_tokens | count),
			cache_read: ($u.cache_read_input_tokens | count),
			output: ($u.output_tokens | count),
			turns: (.num_turns | count),
			duration_ms: $duration_ms
		 }
		 | if $outcome == "skipped" then
			.input = null | .cache_write_5m = null | .cache_write_1h = null
			| .cache_read = null | .output = null | .turns = null
		   else . end' 2>/dev/null
}

# _onlooker_llm_emit <emit_fn> <outcome> <payload>
# Detached, with every stream closed: the caller runs onlooker_llm_call inside
# $(...), and a child holding that stdout open would make the substitution wait
# for node. Same shape as session.start's emit (ONL-363).
_onlooker_llm_emit() {
	local emit_fn="$1" outcome="$2" payload="$3" event_type
	[[ "$_ONLOOKER_LLM_EMIT" == "1" && -n "$emit_fn" && -n "$payload" ]] || return 0
	declare -F "$emit_fn" >/dev/null 2>&1 || return 0
	case "$outcome" in
		ok) event_type="onlooker.llm.completed" ;;
		skipped) event_type="onlooker.llm.skipped" ;;
		*) event_type="onlooker.llm.failed" ;;
	esac
	"$emit_fn" "$event_type" "$payload" </dev/null >/dev/null 2>&1 3>&- &
	disown 2>/dev/null || true
}

onlooker_llm_call() {
	local plugin="${1:-}" purpose="${2:-}" model="${3:-}" timeout_s="${4:-}" prompt_file="${5:-}"
	if [[ $# -ge 5 ]]; then shift 5; else shift $#; fi
	local cwd="" agent="" max_turns=1 settings_extra="" emit_fn=""
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--cwd) cwd="${2:-}"; shift 2 || shift $# ;;
			--agent) agent="${2:-}"; shift 2 || shift $# ;;
			--max-turns) max_turns="${2:-1}"; shift 2 || shift $# ;;
			--settings-extra) settings_extra="${2:-}"; shift 2 || shift $# ;;
			--emit) emit_fn="${2:-}"; shift 2 || shift $# ;;
			*) shift ;;
		esac
	done
	[[ "$timeout_s" =~ ^[0-9]+$ ]] || timeout_s=60
	[[ "$max_turns" =~ ^[0-9]+$ ]] || max_turns=1
	[[ -n "$plugin" && -n "$purpose" && -f "$prompt_file" ]] || {
		printf 'onlooker_llm_call: missing plugin, purpose or prompt file\n' >&2
		return 1
	}

	local start_ms
	start_ms=$(_onlooker_llm_now_ms)

	# The claude running this session, not whatever PATH finds (ONL-330).
	local claude_bin="claude"
	[[ -n "${CLAUDE_CODE_EXECPATH:-}" && -x "$CLAUDE_CODE_EXECPATH" ]] && claude_bin="$CLAUDE_CODE_EXECPATH"
	if ! command -v "$claude_bin" >/dev/null 2>&1; then
		printf 'claude CLI not found\n' >&2
		_onlooker_llm_emit "$emit_fn" skipped \
			"$(_onlooker_llm_payload skipped "$purpose" "$model" 0)"
		return 2
	fi

	# The prompt has to be the call's whole input (ONL-255): no hooks
	# (ONL-195), no CLAUDE.md, no MEMORY.md, no MCP servers, and no inherited
	# thinking budget (ONL-310). --output-format json is what carries usage.
	local args=(-p --max-turns "$max_turns" --settings '{"disableAllHooks":true,"autoMemoryEnabled":false}'
		--setting-sources '' --strict-mcp-config --mcp-config '{"mcpServers":{}}' --output-format json)
	# Extra settings are merged into the one --settings, and can't switch
	# hooks or auto-memory back on: the base keys win.
	if [[ -n "$settings_extra" ]]; then
		local merged
		merged=$(jq -cn --argjson base "${args[4]}" --argjson extra "$settings_extra" \
			'$extra + $base' 2>/dev/null) && args[4]="$merged"
	fi
	[[ -n "$model" ]] && args+=(--model "$model")
	[[ -n "$agent" ]] && args+=(--agent "$agent")

	local out_file err_file
	out_file=$(mktemp -t onlooker-llm-out.XXXXXX 2>/dev/null) || out_file="${TMPDIR:-/tmp}/onlooker-llm-out.$$.${RANDOM}"
	err_file=$(mktemp -t onlooker-llm-err.XXXXXX 2>/dev/null) || err_file="${TMPDIR:-/tmp}/onlooker-llm-err.$$.${RANDOM}"

	# `command` keeps a shell function named claude, such as an account
	# picker, from shadowing the binary when the fallback name is used.
	local rc=0
	(
		if [[ -n "$cwd" ]]; then cd "$cwd" || exit 1; fi
		if command -v timeout >/dev/null 2>&1; then
			MAX_THINKING_TOKENS=0 timeout "$timeout_s" "$claude_bin" "${args[@]}" <"$prompt_file" >"$out_file" 2>"$err_file"
		elif command -v gtimeout >/dev/null 2>&1; then
			MAX_THINKING_TOKENS=0 gtimeout "$timeout_s" "$claude_bin" "${args[@]}" <"$prompt_file" >"$out_file" 2>"$err_file"
		else
			MAX_THINKING_TOKENS=0 command "$claude_bin" "${args[@]}" <"$prompt_file" >"$out_file" 2>"$err_file"
		fi
	) || rc=$?

	local duration_ms end_ms
	end_ms=$(_onlooker_llm_now_ms)
	duration_ms=$((end_ms - start_ms))
	[[ "$duration_ms" -ge 0 ]] || duration_ms=0

	# The result object. A failed call still prints one (is_error true, with
	# rc 1), and a call killed by timeout prints none. Lines that aren't JSON
	# are skipped, not fatal.
	local result_json
	result_json=$(jq -cRn '[inputs | fromjson? | select(type == "object" and .type == "result")] | last // empty' \
		"$out_file" 2>/dev/null) || result_json=""

	local outcome="ok"
	if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
		outcome="timed_out"
	elif [[ -z "$result_json" || "$rc" -ne 0 ]]; then
		outcome="failed"
	elif [[ "$(printf '%s' "$result_json" | jq -r '.is_error == true' 2>/dev/null)" == "true" ]]; then
		outcome="failed"
	fi

	if [[ "$outcome" == "ok" ]]; then
		printf '%s' "$result_json" | jq -j '.result // ""' 2>/dev/null
	else
		local reason=""
		if [[ "$outcome" == "timed_out" ]]; then
			reason="timed out after ${timeout_s}s"
		else
			reason=$(grep -m1 -v '^[[:space:]]*$' "$err_file" 2>/dev/null) || reason=""
			if [[ -z "$reason" && -n "$result_json" ]]; then
				reason=$(printf '%s' "$result_json" | jq -r '(.result // "") | tostring | split("\n")[0]' 2>/dev/null) || reason=""
			fi
			[[ -n "$reason" ]] || reason=$(grep -m1 -v '^[[:space:]]*$' "$out_file" 2>/dev/null) || reason=""
			[[ -n "$reason" ]] || reason="no output (exit ${rc})"
		fi
		printf '%s\n' "${reason:0:200}" >&2
	fi
	rm -f "$out_file" "$err_file" 2>/dev/null || true

	_onlooker_llm_emit "$emit_fn" "$outcome" \
		"$(_onlooker_llm_payload "$outcome" "$purpose" "$model" "$duration_ms" "$result_json")"

	case "$outcome" in
		ok) return 0 ;;
		timed_out) return 124 ;;
		*) return 1 ;;
	esac
}
