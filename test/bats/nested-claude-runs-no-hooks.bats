#!/usr/bin/env bats
#
# Every `claude -p` a plugin starts must run with hooks disabled (ONL-195).
#
# `claude -p` starts a full Claude Code session, and every installed plugin's
# hooks fire inside it. Each plugin's *_NESTED guard only stops that plugin
# re-entering itself, so a librarian call also ran cartographer, counsel and
# assayer, which made model calls of their own, up to three levels deep. In
# ONL-115's measured run those nested hook sessions were 59-66% of the spend,
# and 226 of them in one week showed up as sessions in their own right.
#
# `--settings '{"disableAllHooks":true}'` stops all of it: a measured session
# with the flag wrote no events and no hook-health records, against 46 and 22
# without it, and `--agent` dispatch still resolves plugin agents.
#
# This guard is textual on purpose. The flag has to be on the same line that
# starts the invocation or builds its `-p` argument array, so a new call site
# that forgets it fails here instead of in somebody's bill.
#
# The prompt also has to be the call's whole input (ONL-255). Without
# `--setting-sources ''` the nested session loads the ending session's
# CLAUDE.md and the user's; without `"autoMemoryEnabled":false` it loads the
# project's MEMORY.md; `--strict-mcp-config` skips starting the user's MCP
# servers. And a hook inherits the user's MAX_THINKING_TOKENS, which made
# compass's Haiku calls take 11-17s instead of about 3s (ONL-310), so every
# invocation sets it to 0. These may sit on the line after the one that starts
# the argument array, since the array usually wraps there.
#
# And the binary has to be the one running the session (ONL-330). A bare
# `claude` is whatever PATH finds; on the dogfood machine that name is an
# account picker in a shell and ~/.claude is logged out. Each site runs
# "$claude_bin" (or "$CLAUDE_BIN"), set from CLAUDE_CODE_EXECPATH.
#
# Since ONL-375 there is one site: scripts/lib/onlooker-llm.sh, vendored into
# each plugin that calls a model. Every check below still reads every
# vendored copy, and the canonical one too. The last two tests keep it one
# site: no plugin may build its own `claude -p`, and every purpose a call
# site names must be one the schema registers.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
}

# How a site names the binary: the resolved variable, or a bare `claude`.
_CLAUDE_CMD='(\bclaude|"\$\{?(claude_bin|CLAUDE_BIN)\}?")'

# Prints file:line for every line under plugins/*/scripts, or in the canonical
# wrapper, that starts a `claude -p` invocation or a `-p` argument array.
# Comments, and messages that only mention `claude -p`, are excluded.
_nested_claude_sites() {
	grep -rnE --include='*.sh' \
		"(${_CLAUDE_CMD} -p\\b|=\\( *-p\\b)" \
		"${REPO_ROOT}"/plugins/*/scripts "${REPO_ROOT}/scripts/lib/onlooker-llm.sh" \
		| grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|printf |echo )'
}

# The plugins that call a model, all through the wrapper.
_MODEL_PLUGINS="archivist assayer cartographer compass counsel echo librarian scribe tribunal warden"

# Prints each call site joined with the line after it, where a wrapped argument
# array continues.
_nested_claude_site_args() {
	local site file line
	while IFS= read -r site; do
		file=${site%%:*}
		line=${site#*:}
		line=${line%%:*}
		printf '%s:%s: %s\n' "$file" "$line" "$(sed -n "${line},$((line + 1))p" "$file" | tr '\n' ' ')"
	done < <(_nested_claude_sites)
}

# Prints file:line for every line that runs the claude binary with arguments,
# directly or through timeout.
_nested_claude_invocations() {
	grep -rnE --include='*.sh' \
		"${_CLAUDE_CMD} (\"\\\$\\{|-p\\b)" \
		"${REPO_ROOT}"/plugins/*/scripts "${REPO_ROOT}/scripts/lib/onlooker-llm.sh" \
		| grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|printf |echo )'
}

@test "the guard finds the call sites it is meant to cover" {
	# A guard that matches nothing passes vacuously. Every plugin that calls a
	# model vendors the wrapper, whose argument array the guard finds, and
	# calls it.
	local sites plugin
	sites=$(_nested_claude_sites)
	printf '%s\n' "$sites" | grep -q "/scripts/lib/onlooker-llm.sh:" || {
		printf 'no claude -p call site found in the canonical wrapper\n' >&2
		return 1
	}
	for plugin in $_MODEL_PLUGINS; do
		printf '%s\n' "$sites" | grep -q "/plugins/${plugin}/scripts/lib/onlooker-llm.sh:" || {
			printf 'no vendored wrapper in %s\n' "$plugin" >&2
			return 1
		}
		grep -rqE '(^|[[:space:]=(])onlooker_llm_call ' "${REPO_ROOT}/plugins/${plugin}/scripts" || {
			printf '%s vendors the wrapper but never calls it\n' "$plugin" >&2
			return 1
		}
	done
}

@test "every claude -p a plugin starts disables hooks" {
	missing=$(_nested_claude_sites | grep -v '"disableAllHooks":true' || true)
	if [[ -n "$missing" ]]; then
		printf 'claude -p without --settings {"disableAllHooks":true}:\n%s\n' "$missing" >&2
		return 1
	fi
}

@test "every claude -p a plugin starts gets only its prompt as context" {
	local site missing=""
	while IFS= read -r site; do
		[[ "$site" == *"--setting-sources ''"* \
			&& "$site" == *'"autoMemoryEnabled":false'* \
			&& "$site" == *"--strict-mcp-config"* ]] || missing+="${site}"$'\n'
	done < <(_nested_claude_site_args)
	if [[ -n "$missing" ]]; then
		printf "claude -p without --setting-sources '', autoMemoryEnabled:false and --strict-mcp-config:\n%s" "$missing" >&2
		return 1
	fi
}

@test "every nested claude call turns thinking off" {
	local sites site file line missing=""
	sites=$(_nested_claude_invocations)
	# Non-vacuous: every plugin with a call site has an invocation too.
	[[ $(printf '%s\n' "$sites" | grep -c .) -ge 8 ]] || {
		printf 'found only these invocations:\n%s\n' "$sites" >&2
		return 1
	}
	while IFS= read -r site; do
		file=${site%%:*}
		line=${site#*:}
		line=${line%%:*}
		# The variable may sit on the line before, when timeout wraps.
		sed -n "$((line > 1 ? line - 1 : 1)),${line}p" "$file" | grep -q 'MAX_THINKING_TOKENS=0' \
			|| missing+="${site}"$'\n'
	done <<< "$sites"
	if [[ -n "$missing" ]]; then
		printf 'claude invoked without MAX_THINKING_TOKENS=0:\n%s' "$missing" >&2
		return 1
	fi
}

@test "every nested claude call runs the binary that is running the session" {
	local sites bare file missing=""
	sites=$(_nested_claude_invocations)
	[[ $(printf '%s\n' "$sites" | grep -c .) -ge 8 ]] || return 1
	bare=$(printf '%s\n' "$sites" | grep -E '\bclaude ("\$\{|-p\b)' || true)
	if [[ -n "$bare" ]]; then
		printf 'claude run by bare name, not the session binary:\n%s\n' "$bare" >&2
		return 1
	fi
	# And each file that runs it takes the binary from CLAUDE_CODE_EXECPATH.
	while IFS= read -r file; do
		grep -q 'CLAUDE_CODE_EXECPATH' "$file" || missing+="${file}"$'\n'
	done < <(printf '%s\n' "$sites" | cut -d: -f1 | sort -u)
	if [[ -n "$missing" ]]; then
		printf 'runs claude without reading CLAUDE_CODE_EXECPATH:\n%s' "$missing" >&2
		return 1
	fi
}

@test "no plugin builds its own claude -p outside the shared wrapper" {
	# ONL-375. A call site of its own reports no tokens, so its spend is
	# invisible again, which is the defect the wrapper exists to close.
	local outside
	outside=$(_nested_claude_sites | grep -v '/scripts/lib/onlooker-llm.sh:' || true)
	if [[ -n "$outside" ]]; then
		printf 'claude -p built outside onlooker-llm.sh; call onlooker_llm_call instead:\n%s\n' "$outside" >&2
		return 1
	fi
}

# Every literal purpose a call site passes: onlooker_llm_call's second
# argument, and the purpose cartographer hands its one helper.
_call_site_purposes() {
	{
		grep -rhE 'onlooker_llm_call [a-z]+ [a-z_]+' "${REPO_ROOT}"/plugins/*/scripts \
			| grep -vE '^[[:space:]]*#' \
			| grep -oE 'onlooker_llm_call [a-z]+ [a-z_]+' | awk '{print $3}'
		grep -rhoE '_cartographer_run_cli "\$full_prompt" "\$model" "\$timeout_s" [a-z_]+' \
			"${REPO_ROOT}/plugins/cartographer/scripts" | awk '{print $NF}'
	} | sort -u
}

@test "every purpose a call site names is the schema's purpose enum, and the reverse" {
	local schema_file="${REPO_ROOT}/node_modules/@onlooker-community/schema/schemas/payload/plugins-ops.json"
	[ -f "$schema_file" ] || skip "@onlooker-community/schema is not installed"
	jq -e '."$defs"["onlooker.llm.completed"]' "$schema_file" >/dev/null 2>&1 \
		|| skip "the installed @onlooker-community/schema predates onlooker.llm.* (ONL-375)"

	local registered used
	registered=$(jq -r '."$defs"["onlooker.llm.completed"].properties.purpose.enum[]' "$schema_file" | sort -u)
	used=$(_call_site_purposes)
	[ -n "$used" ] || { echo "found no call-site purposes"; return 1; }
	[ "$used" = "$registered" ] || {
		diff <(printf '%s\n' "$registered") <(printf '%s\n' "$used") >&2
		return 1
	}
}

@test "call sites name every purpose the ONL-375 design lists" {
	# Runs until the schema test above can: the same set, written here, so a
	# call site that loses its purpose is caught before the schema ships.
	local expected
	expected=$(printf '%s\n' transcript_extract claim_extract contradiction_scan \
		stale_ref_scan scope_collision_scan intent_eval brief_synthesis \
		memory_classify lesson_transform lesson_judge intent_document stop_judge \
		injection_eval judge_spread_measure pairwise_measure | sort -u)
	[ "$(_call_site_purposes)" = "$expected" ]
}

@test "no plugin checks for a bare claude before running the session binary" {
	local bare
	bare=$(grep -rnE --include='*.sh' 'command -v claude\b' "${REPO_ROOT}"/plugins/*/scripts \
		| grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' || true)
	if [[ -n "$bare" ]]; then
		printf 'checks for claude on PATH instead of the session binary:\n%s\n' "$bare" >&2
		return 1
	fi
}
