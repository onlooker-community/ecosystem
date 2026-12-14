#!/usr/bin/env bats

# cue's SessionStart hook arms the session: it asks the onlooker CLI for the
# armed playbook and stores it where the PostToolUse hook will read it.

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env

	export CLAUDE_PLUGIN_ROOT="${REPO_ROOT}/plugins/cue"
	HOOK="${CLAUDE_PLUGIN_ROOT}/scripts/hooks/cue-session-start.sh"
	export CUE_ARM_FOREGROUND=1

	# A stub onlooker on PATH: prints $STUB_ARMED, exits $STUB_STATUS.
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	printf '#!/usr/bin/env bash\nprintf "%%s" "${STUB_ARMED:-}"\nexit "${STUB_STATUS:-0}"\n' >"${STUB_BIN}/onlooker"
	chmod +x "${STUB_BIN}/onlooker"
	export PATH="${STUB_BIN}:${PATH}"

	REPO="${BATS_TEST_TMPDIR}/repo"
	mkdir -p "$REPO"
	git -C "$REPO" init -q
	LESSON_ID="01HZZZZZZZZZZZZZZZZZZZZZZZ"
	_fixture "$REPO" 1
	CUE_DIR="${ONLOOKER_DIR}/cue"
}

# $1 repo_root, $2 armed_version
_fixture() {
	STUB_ARMED=$(jq -cn --arg r "$1" --argjson v "$2" --arg id "01HZZZZZZZZZZZZZZZZZZZZZZZ" \
		'{armed_version: $v, repo_root: $r, lessons: [{id: $id, claim: "Run the thing first.",
		  triggers: [{id: $id, revision: 1, kind: "file", regex: "^src/.*$"}]}]}')
	export STUB_ARMED
}

_input() { jq -cn --arg s "$1" --arg c "$REPO" '{session_id: $s, cwd: $c, hook_event_name: "SessionStart"}'; }

@test "arms the session: armed.json holds the CLI's lessons" {
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ "$(jq '.lessons|length' "${CUE_DIR}/s1/armed.json")" = "1" ]
	[ "$(jq '.armed_version' "${CUE_DIR}/s1/armed.json")" = "1" ]
}

@test "prints nothing at SessionStart" {
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "repo_root is stored resolved" {
	mkdir -p "${BATS_TEST_TMPDIR}/real"
	ln -s "${BATS_TEST_TMPDIR}/real" "${BATS_TEST_TMPDIR}/link"
	mkdir -p "${BATS_TEST_TMPDIR}/link/proj"
	git -C "${BATS_TEST_TMPDIR}/link/proj" init -q
	_fixture "${BATS_TEST_TMPDIR}/link/proj" 1
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	want=$(realpath "${BATS_TEST_TMPDIR}/link/proj")
	[ "$(jq -r '.repo_root' "${CUE_DIR}/s1/armed.json")" = "$want" ]
	[ "$want" != "${BATS_TEST_TMPDIR}/link/proj" ]
}

@test "no onlooker on PATH arms nothing and exits 0" {
	rm "${STUB_BIN}/onlooker"
	# Keep jq, git and the coreutils reachable without any onlooker.
	export PATH="${STUB_BIN}:/usr/bin:/bin:$(dirname "$(command -v jq)"):$(dirname "$(command -v git)")"
	run command -v onlooker
	[ "$status" -ne 0 ]
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ ! -f "${CUE_DIR}/s1/armed.json" ]
	log="${ONLOOKER_DIR}/logs/hook-health.jsonl"
	[ -f "$log" ]
	[ "$(jq -s '[.[] | select(.hook == "cue-session-start" and .status == "failure")] | length' "$log")" = "1" ]
}

@test "a failing CLI arms nothing" {
	mkdir -p "${CUE_DIR}/s1"
	printf '{"stale":true}' >"${CUE_DIR}/s1/armed.json"
	export STUB_STATUS=1
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ ! -f "${CUE_DIR}/s1/armed.json" ]
}

@test "a newer armed_version arms nothing" {
	_fixture "$REPO" 2
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ ! -f "${CUE_DIR}/s1/armed.json" ]
}

@test "an empty lesson list leaves no armed file" {
	STUB_ARMED=$(jq -cn --arg r "$REPO" '{armed_version: 1, repo_root: $r, lessons: []}')
	export STUB_ARMED
	mkdir -p "${CUE_DIR}/s1"
	printf '{"stale":true}' >"${CUE_DIR}/s1/armed.json"
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ ! -f "${CUE_DIR}/s1/armed.json" ]
}

@test "a session id with a slash arms nothing" {
	run "$HOOK" <<<"$(_input '../x')"
	[ "$status" -eq 0 ]
	[ ! -e "${ONLOOKER_DIR}/x" ]
	[ ! -e "${CUE_DIR}/../x" ]
	if [ -d "$CUE_DIR" ]; then
		[ -z "$(find "$CUE_DIR" -name armed.json)" ]
	fi
}

@test "the current session's directory survives even when it is old" {
	mkdir -p "${CUE_DIR}/s1"
	# A marker the worker never writes: a pruned-then-rearmed directory would
	# still hold a fresh armed.json, so armed.json alone cannot tell.
	touch "${CUE_DIR}/s1/marker"
	touch -t "$(date -v-8d +%Y%m%d%H%M 2>/dev/null || date -d '8 days ago' +%Y%m%d%H%M)" "${CUE_DIR}/s1"
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ -f "${CUE_DIR}/s1/marker" ]
	[ -f "${CUE_DIR}/s1/armed.json" ]
}

@test "old session directories are pruned" {
	mkdir -p "${CUE_DIR}/old" "${CUE_DIR}/fresh"
	touch -t "$(date -v-8d +%Y%m%d%H%M 2>/dev/null || date -d '8 days ago' +%Y%m%d%H%M)" "${CUE_DIR}/old"
	run "$HOOK" <<<"$(_input s1)"
	[ "$status" -eq 0 ]
	[ ! -d "${CUE_DIR}/old" ]
	[ -d "${CUE_DIR}/fresh" ]
}
