#!/usr/bin/env bats

# What kind of command a Bash line ran (ONL-378,
# docs/superpowers/specs/2026-12-18-shell-command-kind-design.md).
#
# One table, one loop. Each row is the kinds a line must come out as, in
# order of first appearance, and the line. A failure names every row that
# disagreed, not just the first.

# Command lines are written in single quotes so `$` and backticks reach the
# classifier unexpanded, which is the point.
# shellcheck disable=SC2016

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env
	source "${REPO_ROOT}/scripts/lib/onlooker-shell-kind.sh"
}

ROWS_EXPECTED=()
ROWS_COMMAND=()
row() {
	ROWS_EXPECTED+=("$1")
	ROWS_COMMAND+=("$2")
}

# Runs every row and fails once, listing each row that came out wrong.
check_rows() {
	local i got bad=''
	for ((i = 0; i < ${#ROWS_COMMAND[@]}; i++)); do
		got=$(onlooker_shell_kinds "${ROWS_COMMAND[i]}")
		if [[ $got != "${ROWS_EXPECTED[i]}" ]]; then
			bad+=$'\n'"  want ${ROWS_EXPECTED[i]}, got ${got:-<nothing>}: ${ROWS_COMMAND[i]}"
		fi
	done
	if [[ -n $bad ]]; then
		printf 'rows that disagreed:%s\n' "$bad" >&2
		return 1
	fi
}

@test "the kinds table" {
	# Direct tools.
	row test 'pytest -k smoke'
	row test 'jest --runInBand'
	row test 'vitest run src/foo.test.ts'
	row other 'vitest bench'
	row test 'bats test/bats/foo.bats'
	row test 'node --test test/node/*.test.mjs'
	row other 'node server.js'
	row test 'go test ./...'
	row lint 'go vet ./...'
	row build 'go build -o bin/app .'
	row install 'go mod download'
	row test 'cargo test --workspace'
	row lint 'cargo clippy -- -D warnings'
	row typecheck 'cargo check'
	row lint 'cargo fmt --check'
	row other 'cargo fmt'
	row lint 'ruff check .'
	row lint 'eslint --fix src'
	row lint 'shellcheck -S error scripts/*.sh'
	row lint 'biome check src'
	row other 'biome format --write src'
	row lint 'prettier --check .'
	row other 'prettier --write .'
	row typecheck 'mypy src'
	row typecheck 'tsc --noEmit'
	row build 'tsc -p tsconfig.build.json'
	row build 'docker build -t app .'
	row test 'playwright test'
	row install 'pip install -r requirements.txt'
	row install 'brew install jq'
	row build 'mvn clean install'
	row test './gradlew test'

	# Package managers and task runners.
	row test 'npm test'
	row test 'npm t'
	row install 'npm ci'
	row install 'npm install --save-dev vitest'
	row test 'npm run test:unit'
	row lint 'npm run lint -- --fix'
	row other 'npm run testing-utils'
	row other 'npm run dev'
	row other 'npm run ci'
	row test 'pnpm test'
	row test 'pnpm run test:e2e'
	row build 'pnpm --filter web build'
	row test 'pnpm -r test'
	row install 'pnpm add -D tsx'
	row install 'yarn'
	row lint 'yarn lint'
	row typecheck 'bun run typecheck'
	row test 'bun test'
	row build 'make'
	row lint,test 'make lint test'
	row other 'make clean'
	row build 'make -C web build'
	row typecheck 'mise run typecheck'
	row install 'mise install'
	row build 'turbo run build --filter=web'
	row test 'nx run api:test'
	row test 'deno task test'
	row test 'just test unit'

	# Wrappers and prefixes.
	row test 'CI=1 timeout 300 pnpm exec vitest run'
	row typecheck 'npx tsc --noEmit'
	row build 'npx --yes tsc'
	row test 'uv run --with pytest-xdist pytest -n 4'
	row typecheck 'python -m mypy src'
	row test 'python3 -m pytest -q'
	row test 'poetry run pytest'
	row test 'bundle exec rspec'
	row test 'mise exec -- bats test/bats'
	row lint 'env FOO=1 eslint .'
	row test 'nice -n 10 cargo test'
	row other 'sudo -E make install'

	# Chains, pipes and nesting.
	row install,build 'cd web && pnpm install && pnpm build'
	row test 'pnpm test 2>&1 | tail -40'
	row install,test 'rm -rf node_modules; npm ci && npm test'
	row lint,typecheck,test 'pnpm lint && pnpm typecheck && pnpm test'
	row lint 'bash -c "pnpm lint"'
	row test $'bash <<\'EOF\'\npytest\nEOF'
	row test 'echo $(go test ./...)'
	row test '(cd api && cargo test)'

	# False positives: quoted text, comments, heredoc bodies and look-alikes.
	row other 'echo "pnpm test"'
	row other 'git commit -m "make the tests pass"'
	row other 'grep -rn "pytest" .'
	row other 'ls test/'
	row other 'cat package.json | jq .scripts.test'
	row other $'cat <<EOF > notes.md\nrun pnpm test\nEOF'
	row other '# pnpm test'
	row other 'NODE_ENV=test node server.js'
	row other 'vim test.sh'
	row other 'git status'
	row other 'echo build && echo lint'

	check_rows
}

@test "the table has at least 40 rows" {
	# Guards the floor the spec sets: a table pruned to a handful would still
	# pass the test above.
	local n
	n=$(grep -c "^	row " "${BATS_TEST_FILENAME}")
	[ "$n" -ge 40 ]
}

@test "a project can name a task's kind" {
	onlooker_shell_kinds_overrides '{"tasks":{"ci":"test","check":"typecheck"}}'
	row test 'npm run ci'
	row typecheck 'pnpm check'
	row test 'make ci'
	check_rows
}

@test "a project can demote a task to other" {
	onlooker_shell_kinds_overrides '{"tasks":{"build":"other"}}'
	row other 'make build'
	row test 'make test'
	check_rows
}

@test "a project can name a command's kind by its basename" {
	onlooker_shell_kinds_overrides '{"commands":{"test.sh":"test","deploy":"other"}}'
	row test './scripts/test.sh --fast'
	row test 'cd api && scripts/test.sh'
	row other 'deploy --prod'
	check_rows
}

@test "an override with a kind outside the set is dropped, not used" {
	onlooker_shell_kinds_overrides '{"tasks":{"ci":"tests","lint":"banana"}}'
	row other 'npm run ci'
	row lint 'npm run lint'
	check_rows
}

@test "overrides that are not an object leave the built-in table alone" {
	onlooker_shell_kinds_overrides 'not json'
	row test 'npm test'
	onlooker_shell_kinds_overrides '[]'
	row lint 'pnpm lint'
	check_rows
}

@test "a line no tool could appear in is other without being parsed" {
	# Most Bash calls are ls, git, cat and grep; the prefilter lets them
	# leave before the parser runs.
	onlooker_shell_parse() {
		echo "parser was called" >&2
		return 1
	}
	run --separate-stderr onlooker_shell_kinds 'git status --short'
	[ "$status" -eq 0 ]
	[ "$output" = "other" ]
	[ -z "$stderr" ]
}

@test "an empty line is other" {
	run onlooker_shell_kinds ''
	[ "$status" -eq 0 ]
	[ "$output" = "other" ]
}

# A ceiling, not a benchmark: whole seconds on a loaded runner are coarse, and
# what this catches is the 10s-per-line behavior customs' parser once had.
@test "a 24KB commit message classifies in a few seconds at most" {
	local msg
	msg=$(head -c 24000 /dev/zero | tr '\0' 'x')
	local start end
	start=$(date +%s)
	run onlooker_shell_kinds "git commit -m \"pnpm test ${msg}\" && pnpm test"
	end=$(date +%s)
	[ "$status" -eq 0 ]
	[ "$output" = "test" ]
	[ $((end - start)) -le 3 ]
}
