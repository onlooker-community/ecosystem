#!/usr/bin/env bash
# What kind of command a Bash line ran: test, lint, typecheck, build, install
# or other (ONL-378, docs/superpowers/specs/2026-12-18-shell-command-kind-design.md).
#
# Canonical copy; vendored like onlooker-shell-parse.sh, which it reads lines
# with, so a line is split the same way here as in customs' destructive gate.
#
# Pure bash and bash 3.2 safe: no associative arrays, no subprocess on the
# classify path. It runs on every Bash call, so a line that names no tool,
# runner or wrapper this file knows leaves at a single [[ =~ ]] without being
# parsed.
#
# A line gets a list: one entry per distinct kind, in order of first
# appearance, `other` only when nothing else matched. Every simple command
# counts, including those inside $( ), a subshell, `bash -c` or a heredoc fed
# to a shell. Quoted text, comments and heredoc bodies that are only text are
# never commands, so `echo "pnpm test"` is other.
#
# Exposes:
#   onlooker_shell_kinds <line>
#       prints the kinds comma-separated, at least one, and leaves the same
#       value in ONLOOKER_SHELL_KINDS_RESULT for a caller that cannot afford
#       the fork of $( ); always exits 0
#   onlooker_shell_kinds_overrides <json>
#       {"tasks": {name: kind}, "commands": {basename: kind}} from config.
#       A kind outside the set, or a name with unexpected characters, is
#       dropped here rather than used. Anything that is not an object clears
#       the overrides. One jq call; call it once, not per line.

# The parser is sourced on the first line that passes the prefilter, not here:
# most lines never need it, and it is the larger file. The directory is found
# by parameter expansion, not $(cd "$(dirname …)" && pwd): those two forks
# cost ~4ms, more than classifying a line, on every Bash call.
_ONLOOKER_SK_DIR=${BASH_SOURCE[0]%/*}
[[ $_ONLOOKER_SK_DIR == "${BASH_SOURCE[0]}" ]] && _ONLOOKER_SK_DIR=.
[[ $_ONLOOKER_SK_DIR == /* ]] || _ONLOOKER_SK_DIR="${PWD}/${_ONLOOKER_SK_DIR}"

# Overrides, as newline-separated "name<TAB>kind" lines: bash 3.2 has no
# associative arrays, and a pattern match over one string needs no loop.
_ONLOOKER_SK_TASKS=''
_ONLOOKER_SK_COMMANDS=''
_ONLOOKER_SK_EXTRA_WORDS=''

# Every command word the classifier acts on: tools, runners and wrappers. A
# line containing none of them as a word is other without being parsed.
_ONLOOKER_SK_WORDS='jest|vitest|mocha|ava|tap|bats|pytest|py\.test|tox|nox|rspec|phpunit|playwright|cypress|node|bun|bunx|deno|go|cargo|swift|dotnet|mix|ctest|gradle|gradlew|mvn|mvnw|bazel|bazelisk|python[0-9.]*|eslint|oxlint|biome|ruff|flake8|pylint|shellcheck|golangci-lint|staticcheck|rubocop|stylelint|markdownlint|markdownlint-cli2|hadolint|actionlint|prettier|gofmt|tsc|vue-tsc|mypy|dmypy|pyright|basedpyright|flow|srb|tsup|esbuild|rollup|webpack|parcel|vite|next|astro|nuxt|nuxi|docker|npm|npx|pnpm|pnpx|yarn|pip|pip3|uv|poetry|pipenv|bundle|gem|composer|brew|mise|apt|apt-get|make|gmake|just|task|turbo|nx|rake|timeout|nice|xvfb-run|dotenv'

_onlooker_sk_build_prefilter() {
	local alts=$_ONLOOKER_SK_WORDS
	[[ -n $_ONLOOKER_SK_EXTRA_WORDS ]] && alts+="|${_ONLOOKER_SK_EXTRA_WORDS}"
	_ONLOOKER_SK_PREFILTER_RE="(^|[^A-Za-z0-9_.-])(${alts})([^A-Za-z0-9_-]|\$)"
}
_onlooker_sk_build_prefilter

onlooker_shell_kinds_overrides() {
	local json=${1-} out line kind name word
	_ONLOOKER_SK_TASKS=''
	_ONLOOKER_SK_COMMANDS=''
	_ONLOOKER_SK_EXTRA_WORDS=''
	if [[ -n $json ]]; then
		out=$(printf '%s' "$json" | jq -r '
			def ok_kind: . as $v | ["test","lint","typecheck","build","install","other"] | any(. == $v);
			def pairs($k):
				if type == "object" and ((.[$k] // null) | type) == "object"
				then .[$k] | to_entries[]
					| select((.value | type) == "string" and (.value | ok_kind)
						and (.key | test("^[A-Za-z0-9_.:+@-]{1,128}$")))
				else empty end;
			(pairs("tasks") | "t\t\(.key)\t\(.value)"),
			(pairs("commands") | "c\t\(.key)\t\(.value)")
		' 2>/dev/null) || out=''
		while IFS= read -r line; do
			[[ -z $line ]] && continue
			kind=${line##*$'\t'}
			name=${line#?$'\t'}
			name=${name%$'\t'*}
			case $line in
			t*) _ONLOOKER_SK_TASKS+="${name}"$'\t'"${kind}"$'\n' ;;
			c*)
				_ONLOOKER_SK_COMMANDS+="${name}"$'\t'"${kind}"$'\n'
				word=${name//./\\.}
				word=${word//+/\\+}
				_ONLOOKER_SK_EXTRA_WORDS+="${_ONLOOKER_SK_EXTRA_WORDS:+|}${word}"
				;;
			esac
		done <<<"$out"
	fi
	_onlooker_sk_build_prefilter
	return 0
}

# _onlooker_sk_lookup <list> <name>: sets _OSK_FOUND and returns 0 when the
# name has an entry.
_onlooker_sk_lookup() {
	local list=$'\n'"$1" rest
	[[ $list == *$'\n'"$2"$'\t'* ]] || return 1
	rest=${list#*$'\n'"$2"$'\t'}
	_OSK_FOUND=${rest%%$'\n'*}
	return 0
}

# The kind of a task given to a runner (npm run X, make X, ...). Sets _OSK_K.
_onlooker_sk_task_kind() {
	local t=$1
	if _onlooker_sk_lookup "$_ONLOOKER_SK_TASKS" "$t"; then
		_OSK_K=$_OSK_FOUND
		return 0
	fi
	case $t in
	test | tests | spec | specs | e2e | unit | test[:._-]* | tests[:._-]* | spec[:._-]* | e2e[:._-]* | unit[:._-]*)
		_OSK_K='test'
		;;
	lint | lint[:._-]* | eslint | stylelint | check-format | format:check | fmt:check | format-check)
		_OSK_K=lint
		;;
	typecheck | type-check | types | tsc | check-types | typecheck[:._-]* | type-check[:._-]*)
		_OSK_K=typecheck
		;;
	build | build[:._-]* | compile)
		_OSK_K=build
		;;
	*) _OSK_K=other ;;
	esac
}

# The helpers below read and change _onlooker_sk_command's locals (w, m, i,
# kinds) through bash's dynamic scope, as onlooker-shell-parse.sh's do.

# _onlooker_sk_skip <from> <argopts>: sets j to the first word at or after
# <from> that is not an option. <argopts> is a space-padded list of options
# that take the next word as their value. A `--` ends the options.
_onlooker_sk_skip() {
	local s
	j=$1
	while ((j < m)); do
		s=${w[j]}
		case $s in
		--)
			j=$((j + 1))
			return 0
			;;
		--*=* | -) ;;
		-*) [[ $2 == *" $s "* ]] && j=$((j + 1)) ;;
		*) return 0 ;;
		esac
		j=$((j + 1))
	done
}

# Adds a kind for the command being read.
_onlooker_sk_add() {
	kinds+=" $1"
}

# Adds the kind of every task name from word <from> on: make lint test.
# Words that are options, or assignments (make CC=clang), are skipped.
_onlooker_sk_tasks_from() {
	local from=$1 argopts=$2 s found=0
	_onlooker_sk_skip "$from" "$argopts"
	while ((j < m)); do
		s=${w[j]}
		case $s in
		-*)
			[[ $argopts == *" $s "* ]] && j=$((j + 1))
			;;
		*=*) ;;
		*)
			_onlooker_sk_task_kind "${s%%\[*}"
			_onlooker_sk_add "$_OSK_K"
			found=1
			;;
		esac
		j=$((j + 1))
	done
	return $((found ? 0 : 1))
}

# One task name: the first non-option word from <from>.
_onlooker_sk_task_at() {
	_onlooker_sk_skip "$1" "$2"
	if ((j < m)); then
		_onlooker_sk_task_kind "${w[j]}"
		_onlooker_sk_add "$_OSK_K"
	else
		_onlooker_sk_add other
	fi
}

# 0 when any word from <from> to the end equals one of the space-padded <set>.
_onlooker_sk_has() {
	local k=$1
	while ((k < m)); do
		[[ $2 == *" ${w[k]} "* ]] && return 0
		k=$((k + 1))
	done
	return 1
}

# Classifies one simple command (its words joined by ONLOOKER_SH_SEP),
# appending its kinds to the caller's `kinds`.
_onlooker_sk_command() {
	local rest=$1 name sub j
	local -a w=()
	while [[ $rest == *"$ONLOOKER_SH_SEP"* ]]; do
		w+=("${rest%%"$ONLOOKER_SH_SEP"*}")
		rest=${rest#*"$ONLOOKER_SH_SEP"}
	done
	w+=("$rest")
	local m=${#w[@]} i=0

	# Unwrap: a wrapper is classified by the command it runs.
	while ((i < m)); do
		name=${w[i]#\\}
		[[ $name == */* && -n ${name##*/} ]] && name=${name##*/}
		w[i]=$name
		if _onlooker_sk_lookup "$_ONLOOKER_SK_COMMANDS" "$name"; then
			_onlooker_sk_add "$_OSK_FOUND"
			return 0
		fi
		case $name in
		timeout)
			_onlooker_sk_skip $((i + 1)) ' -s --signal -k --kill-after '
			i=$((j + 1))
			;;
		nice)
			_onlooker_sk_skip $((i + 1)) ' -n --adjustment '
			i=$j
			;;
		xvfb-run)
			_onlooker_sk_skip $((i + 1)) ' -s -n -e -f -p -w --server-args --server-num --error-file --auth-file --xauth-protocol --wait '
			i=$j
			;;
		dotenv)
			j=$((i + 1))
			while ((j < m)) && [[ ${w[j]} != -- ]]; do j=$((j + 1)); done
			((j < m)) || break
			i=$((j + 1))
			;;
		npx | pnpx | bunx)
			_onlooker_sk_skip $((i + 1)) ' -p --package -c --call '
			i=$j
			;;
		npm | pnpm | yarn | bun)
			_onlooker_sk_skip $((i + 1)) ' -w --workspace --prefix --loglevel --filter -F -C --dir --reporter --cwd '
			case ${w[j]-} in
			exec | x | dlx)
				_onlooker_sk_skip $((j + 1)) ' -p --package -c --call '
				i=$j
				;;
			*) break ;;
			esac
			;;
		uv)
			case ${w[i + 1]-} in
			run)
				_onlooker_sk_skip $((i + 2)) ' --with --with-requirements --with-editable --python -p --project --directory --package --extra --group --env-file --index --index-url '
				i=$j
				;;
			*) break ;;
			esac
			;;
		poetry | pipenv)
			[[ ${w[i + 1]-} == run ]] || break
			_onlooker_sk_skip $((i + 2)) ' -C --directory -P --project '
			i=$j
			;;
		bundle)
			[[ ${w[i + 1]-} == exec ]] || break
			_onlooker_sk_skip $((i + 2)) ' --gemfile '
			i=$j
			;;
		mise)
			case ${w[i + 1]-} in
			exec | x)
				j=$((i + 2))
				while ((j < m)) && [[ ${w[j]} != -- ]]; do j=$((j + 1)); done
				((j < m)) || break
				i=$((j + 1))
				;;
			*) break ;;
			esac
			;;
		python | python[0-9]*)
			j=$((i + 1))
			while ((j < m)); do
				case ${w[j]} in
				-m)
					break
					;;
				-X | -W | -Q) j=$((j + 1)) ;;
				-*) ;;
				*)
					# A script, not a module: python runs it.
					_onlooker_sk_add other
					return 0
					;;
				esac
				j=$((j + 1))
			done
			((j + 1 < m)) || break
			i=$((j + 1))
			;;
		*) break ;;
		esac
	done

	if ((i >= m)); then
		_onlooker_sk_add other
		return 0
	fi
	name=${w[i]}
	_onlooker_sk_skip $((i + 1)) ''
	sub=${w[j]-}

	case $name in
	# --- test runners --------------------------------------------------------
	jest | mocha | ava | tap | bats | pytest | py.test | tox | nox | rspec | phpunit | ctest | unittest)
		_onlooker_sk_add test
		;;
	vitest) [[ $sub == bench ]] && _onlooker_sk_add other || _onlooker_sk_add test ;;
	playwright)
		case $sub in
		test) _onlooker_sk_add test ;;
		install) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	cypress) [[ $sub == run ]] && _onlooker_sk_add test || _onlooker_sk_add other ;;
	node)
		# --test among node's own options, before the script.
		j=$((i + 1))
		while ((j < m)) && [[ ${w[j]} == -* ]]; do
			if [[ ${w[j]} == --test || ${w[j]} == --test=* ]]; then
				_onlooker_sk_add test
				return 0
			fi
			j=$((j + 1))
		done
		_onlooker_sk_add other
		;;

	# --- toolchains with subcommands -----------------------------------------
	go)
		case $sub in
		test) _onlooker_sk_add test ;;
		vet) _onlooker_sk_add lint ;;
		build) _onlooker_sk_add build ;;
		get | install) _onlooker_sk_add install ;;
		mod) [[ ${w[j + 1]-} == download ]] && _onlooker_sk_add install || _onlooker_sk_add other ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	cargo)
		# cargo +nightly test
		[[ $sub == +* ]] && sub=${w[j + 1]-}
		case $sub in
		test | t | nextest) _onlooker_sk_add test ;;
		clippy) _onlooker_sk_add lint ;;
		fmt) _onlooker_sk_has $((j + 1)) ' --check ' && _onlooker_sk_add lint || _onlooker_sk_add other ;;
		check | c) _onlooker_sk_add typecheck ;;
		build | b) _onlooker_sk_add build ;;
		install | fetch) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	swift)
		case $sub in
		test) _onlooker_sk_add test ;;
		build) _onlooker_sk_add build ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	dotnet)
		case $sub in
		test) _onlooker_sk_add test ;;
		build | publish) _onlooker_sk_add build ;;
		restore) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	mix)
		case $sub in
		test) _onlooker_sk_add test ;;
		compile) _onlooker_sk_add build ;;
		deps.get) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	bazel | bazelisk)
		case $sub in
		test) _onlooker_sk_add test ;;
		build) _onlooker_sk_add build ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	gradle | gradlew)
		local s found=0
		_onlooker_sk_skip $((i + 1)) ' -p --project-dir -x --exclude-task '
		while ((j < m)); do
			s=${w[j]}
			case $s in
			-p | --project-dir | -x | --exclude-task) j=$((j + 1)) ;;
			-*) ;;
			test | check | connectedCheck | *:test | *:check) _onlooker_sk_add test; found=1 ;;
			build | assemble | jar | bootJar | *:build | *:assemble) _onlooker_sk_add build; found=1 ;;
			lint | ktlintCheck | detekt | spotlessCheck) _onlooker_sk_add lint; found=1 ;;
			*) _onlooker_sk_task_kind "$s"; _onlooker_sk_add "$_OSK_K"; found=1 ;;
			esac
			j=$((j + 1))
		done
		((found)) || _onlooker_sk_add other
		;;
	mvn | mvnw)
		local s
		j=$((i + 1))
		while ((j < m)); do
			s=${w[j]}
			case $s in
			-f | --file | -pl | --projects | -s | --settings) j=$((j + 1)) ;;
			test | verify | integration-test) _onlooker_sk_add test ;;
			package | compile | install) _onlooker_sk_add build ;;
			esac
			j=$((j + 1))
		done
		_onlooker_sk_add other
		;;

	# --- linters, typecheckers, builders -------------------------------------
	eslint | oxlint | flake8 | pylint | shellcheck | golangci-lint | staticcheck | rubocop | stylelint | markdownlint | markdownlint-cli2 | hadolint | actionlint)
		_onlooker_sk_add lint
		;;
	biome)
		case $sub in
		lint | check | ci) _onlooker_sk_add lint ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	ruff)
		case $sub in
		'' | check) _onlooker_sk_add lint ;;
		format) _onlooker_sk_has $((j + 1)) ' --check ' && _onlooker_sk_add lint || _onlooker_sk_add other ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	prettier) _onlooker_sk_has $((i + 1)) ' -c --check -l --list-different ' && _onlooker_sk_add lint || _onlooker_sk_add other ;;
	gofmt) _onlooker_sk_has $((i + 1)) ' -l ' && _onlooker_sk_add lint || _onlooker_sk_add other ;;
	tsc | vue-tsc)
		# The same word is one repo's build and another's typecheck; --noEmit
		# is what tells them apart.
		_onlooker_sk_has $((i + 1)) ' --noEmit -noEmit ' && _onlooker_sk_add typecheck || _onlooker_sk_add build
		;;
	mypy | dmypy | pyright | basedpyright) _onlooker_sk_add typecheck ;;
	flow) [[ -z $sub || $sub == check ]] && _onlooker_sk_add typecheck || _onlooker_sk_add other ;;
	srb) [[ $sub == tc ]] && _onlooker_sk_add typecheck || _onlooker_sk_add other ;;
	tsup | esbuild | rollup) _onlooker_sk_add build ;;
	webpack) [[ $sub == serve ]] && _onlooker_sk_add other || _onlooker_sk_add build ;;
	parcel | vite | next | astro | nuxt | nuxi)
		[[ $sub == build ]] && _onlooker_sk_add build || _onlooker_sk_add other
		;;
	docker)
		case $sub in
		build) _onlooker_sk_add build ;;
		buildx | image) [[ ${w[j + 1]-} == build ]] && _onlooker_sk_add build || _onlooker_sk_add other ;;
		*) _onlooker_sk_add other ;;
		esac
		;;

	# --- installers ----------------------------------------------------------
	pip | pip3 | gem | apt | apt-get) [[ $sub == install ]] && _onlooker_sk_add install || _onlooker_sk_add other ;;
	composer)
		case $sub in
		install | require | update) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	brew)
		case $sub in
		install | bundle) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	uv)
		case $sub in
		sync | add) _onlooker_sk_add install ;;
		pip) [[ ${w[j + 1]-} == install ]] && _onlooker_sk_add install || _onlooker_sk_add other ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	poetry | pipenv)
		case $sub in
		install | add) _onlooker_sk_add install ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	bundle) [[ -z $sub || $sub == install ]] && _onlooker_sk_add install || _onlooker_sk_add other ;;

	# --- package managers and task runners -----------------------------------
	npm)
		_onlooker_sk_skip $((i + 1)) ' -w --workspace --prefix --loglevel '
		case ${w[j]-} in
		test | t | tst) _onlooker_sk_add test ;;
		install | i | in | add | ci | clean-install | install-clean | ic | isntall) _onlooker_sk_add install ;;
		run | run-script | rum | urn) _onlooker_sk_task_at $((j + 1)) ' -w --workspace --prefix --loglevel ' ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	pnpm)
		local popts=' --filter -F -C --dir --reporter --loglevel --workspace-concurrency '
		_onlooker_sk_skip $((i + 1)) "$popts"
		case ${w[j]-} in
		'') _onlooker_sk_add other ;;
		install | i | add) _onlooker_sk_add install ;;
		test | t | tst) _onlooker_sk_add test ;;
		run | run-script) _onlooker_sk_task_at $((j + 1)) "$popts" ;;
		# pnpm runs a package script by its bare name.
		*) _onlooker_sk_task_kind "${w[j]}"; _onlooker_sk_add "$_OSK_K" ;;
		esac
		;;
	yarn)
		_onlooker_sk_skip $((i + 1)) ' --cwd '
		# yarn workspace <pkg> <command>
		[[ ${w[j]-} == workspace ]] && _onlooker_sk_skip $((j + 2)) ' --cwd '
		case ${w[j]-} in
		'' | install | add) _onlooker_sk_add install ;;
		test) _onlooker_sk_add test ;;
		run) _onlooker_sk_task_at $((j + 1)) ' --cwd ' ;;
		*) _onlooker_sk_task_kind "${w[j]}"; _onlooker_sk_add "$_OSK_K" ;;
		esac
		;;
	bun)
		case $sub in
		test) _onlooker_sk_add test ;;
		install | i | add) _onlooker_sk_add install ;;
		build) _onlooker_sk_add build ;;
		run)
			_onlooker_sk_skip $((j + 1)) ''
			case ${w[j]-} in
			'' | */* | *.ts | *.js | *.mjs | *.cjs | *.tsx | *.jsx) _onlooker_sk_add other ;;
			*) _onlooker_sk_task_kind "${w[j]}"; _onlooker_sk_add "$_OSK_K" ;;
			esac
			;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	deno)
		case $sub in
		test) _onlooker_sk_add test ;;
		lint) _onlooker_sk_add lint ;;
		check) _onlooker_sk_add typecheck ;;
		fmt) _onlooker_sk_has $((j + 1)) ' --check ' && _onlooker_sk_add lint || _onlooker_sk_add other ;;
		compile) _onlooker_sk_add build ;;
		install | add) _onlooker_sk_add install ;;
		task) _onlooker_sk_task_at $((j + 1)) '' ;;
		*) _onlooker_sk_add other ;;
		esac
		;;
	mise)
		case $sub in
		install | i | use | u) _onlooker_sk_add install ;;
		run | r) _onlooker_sk_task_at $((j + 1)) ' -C --cd -j --jobs ' ;;
		'') _onlooker_sk_add other ;;
		*) _onlooker_sk_task_kind "$sub"; _onlooker_sk_add "$_OSK_K" ;;
		esac
		;;
	make | gmake)
		# Bare make builds the default target.
		_onlooker_sk_tasks_from $((i + 1)) ' -C -f -I -o -W --directory --file --makefile --include-dir --old-file --what-if ' ||
			_onlooker_sk_add build
		;;
	just)
		_onlooker_sk_task_at $((i + 1)) ' -f --justfile -d --working-directory '
		;;
	task)
		_onlooker_sk_tasks_from $((i + 1)) ' -d --dir -t --taskfile ' || _onlooker_sk_add other
		;;
	rake)
		_onlooker_sk_tasks_from $((i + 1)) ' -f --rakefile -C --directory -I --libdir -r --require ' || _onlooker_sk_add other
		;;
	turbo)
		local topts=' --filter -F --concurrency --cache-dir --output-logs --log-order --log-prefix --env-mode --scope --ignore --since --graph --summarize '
		_onlooker_sk_skip $((i + 1)) "$topts"
		[[ ${w[j]-} == run ]] && j=$((j + 1))
		_onlooker_sk_tasks_from "$j" "$topts" || _onlooker_sk_add other
		;;
	nx)
		local s t
		case $sub in
		run)
			# nx run project:target[:configuration]
			s=${w[j + 1]-}
			t=${s#*:}
			_onlooker_sk_task_kind "${t%%:*}"
			_onlooker_sk_add "$_OSK_K"
			;;
		run-many | affected)
			j=$((j + 1))
			while ((j < m)); do
				s=${w[j]}
				case $s in
				-t | --target | --targets) t=${w[j + 1]-}; j=$((j + 1)) ;;
				--target=* | --targets=*) t=${s#*=} ;;
				esac
				j=$((j + 1))
			done
			if [[ -n ${t-} ]]; then
				local -a ts=()
				local IFS=,
				read -r -a ts <<<"$t"
				for s in "${ts[@]}"; do
					_onlooker_sk_task_kind "$s"
					_onlooker_sk_add "$_OSK_K"
				done
			else
				_onlooker_sk_add other
			fi
			;;
		'') _onlooker_sk_add other ;;
		*) _onlooker_sk_task_kind "$sub"; _onlooker_sk_add "$_OSK_K" ;;
		esac
		;;
	*) _onlooker_sk_add other ;;
	esac
}

onlooker_shell_kinds() {
	local line=${1-} out='' k n c
	local kinds=''
	ONLOOKER_SHELL_KINDS_RESULT=other
	if [[ -n $line && $line =~ $_ONLOOKER_SK_PREFILTER_RE ]]; then
		if ! declare -F onlooker_shell_parse >/dev/null; then
			# shellcheck source=scripts/lib/onlooker-shell-parse.sh
			source "${_ONLOOKER_SK_DIR}/onlooker-shell-parse.sh" 2>/dev/null
		fi
		if declare -F onlooker_shell_parse >/dev/null && onlooker_shell_parse "$line"; then
			n=${#ONLOOKER_SH_CMDS[@]}
			for ((c = 0; c < n; c++)); do
				_onlooker_sk_command "${ONLOOKER_SH_CMDS[c]}"
			done
			for k in $kinds; do
				[[ $k == other ]] && continue
				[[ ",${out}," == *",${k},"* ]] || out+="${out:+,}${k}"
			done
			ONLOOKER_SHELL_KINDS_RESULT=${out:-other}
		fi
	fi
	printf '%s\n' "$ONLOOKER_SHELL_KINDS_RESULT"
	return 0
}
