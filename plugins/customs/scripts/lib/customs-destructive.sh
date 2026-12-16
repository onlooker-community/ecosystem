#!/usr/bin/env bash
# Reading a Bash command line for customs' destructive gate.
#
# The gate judges `rm -rf`, `git push --force` and `git reset --hard` one simple
# command at a time, never against the whole line. ONL-362 is what happens
# otherwise: compass's classifier let one pattern run across a `;` and read
# `grep -i` as `sed -i`. So the line is split on its unquoted separators first,
# and every later check sees the words of one command only.
#
# customs_destructive_maybe is a bash [[ =~ ]] with no subprocess, because it
# runs on every Bash call and most of them mention neither rm nor git. The
# parser is a character walk with a quote state, also in pure bash. Nothing is
# expanded: `$`, `~` and backticks stay in the words literally, which is what
# lets a later check ask about a target it cannot read.
#
# Code that runs from inside a command is read too, and its commands come out
# before the command that holds them, because they run first: `$( … )`,
# backticks, `( … )` subshells, the string given to `bash|sh|zsh -c`, the
# arguments of `eval`, and a heredoc or here-string fed to a shell. Strings
# are read one level deep. Any other heredoc body is text, so a commit message
# that quotes `rm -rf /` is not a command.
#
# Exposes:
#   customs_destructive_maybe <text>   exit 0 when rm or git appears as a word
#   customs_destructive_parse <text>   fills CUSTOMS_DX_CMDS, one element per
#                                      simple command in execution order, its
#                                      words joined by CUSTOMS_DX_SEP, and
#                                      CUSTOMS_DX_DEPTHS beside it: 1 for a
#                                      command read from inside a string,
#                                      and CUSTOMS_DX_SCOPES: the shell the
#                                      command runs in; always 0
#   customs_destructive_check <text> <cwd>
#                                      the gate's verdict on a whole line; see
#                                      its header at the end of this file

CUSTOMS_DX_SEP=$'\x1f'
CUSTOMS_DX_CMDS=()
CUSTOMS_DX_DEPTHS=()
# A scope is a path: 0 is the line's own shell, and each ( ), $( ), backtick,
# <( ) and script handed to a shell (-c, a heredoc) is a child shell, written
# as its parent's path, a slash and a number no other scope on the line has.
# A `cd` or `git checkout` in a child never reaches its parent. `{ }` and
# eval run in the shell they are in, so they open none.
CUSTOMS_DX_SCOPES=()

# rm or git, bounded by the ends of the text, whitespace, a separator, a
# subshell or backtick, a quote, a backslash (`\rm`), a slash (`/bin/rm`), a
# redirection (`rm>/dev/null`) or a brace. `grep -rf`, `form` and `digit`
# don't match.
_CUSTOMS_DX_BOUND="[[:space:];|&()\`'\"\\/<>{}]"
_CUSTOMS_DX_MAYBE_RE="(^|${_CUSTOMS_DX_BOUND})(rm|git)(${_CUSTOMS_DX_BOUND}|\$)"
_CUSTOMS_DX_ASSIGN_RE='^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?='
# A shell option word that holds -c, alone or bundled: -c, -lc, -ec.
_CUSTOMS_DX_DASH_C_RE='^-[A-Za-z]*c[A-Za-z]*$'
_CUSTOMS_DX_FD_RE='^[0-9]+$'

customs_destructive_maybe() {
	[[ ${1-} =~ $_CUSTOMS_DX_MAYBE_RE ]]
}

customs_destructive_parse() {
	# Walk bytes, not characters. In a UTF-8 locale bash finds ${text:i:1} by
	# counting from the start, which made a 24KB commit message take 10s on
	# bash 3.2. Every character the walk tests for is ASCII, and the bytes of
	# a multibyte character are copied through in order. The local is undone
	# when the function returns.
	local LC_ALL=C
	CUSTOMS_DX_CMDS=()
	CUSTOMS_DX_DEPTHS=()
	CUSTOMS_DX_SCOPES=()
	_CUSTOMS_DX_SCOPE=0
	_CUSTOMS_DX_NSCOPE=0
	_customs_dx_walk "${1-}" 0 '' 0
	return 0
}

# _customs_dx_walk <text> <start> <closer> <strdepth> [H]
# Reads <text> from <start> until an unquoted <closer> (`)` or a backtick; empty
# reads to the end), appending each command it finishes to CUSTOMS_DX_CMDS.
# Leaves _CUSTOMS_DX_POS just past the closer, or at the end of the text when
# the closer never comes. <strdepth> is 1 inside a -c, eval or heredoc string,
# where strings are no longer opened. With H, <text> is the body of a heredoc
# whose delimiter is unquoted: only its `$( … )` and backticks are commands.
#
# The quote state q is empty, ' or " as written, $ inside $'…', or H.
#
# The helpers below it read and change this function's locals through bash's
# dynamic scope, so they only make sense called from here.
_customs_dx_walk() {
	local text=$1 i=$2 closer=$3 strdepth=$4 q=${5-}
	local n=${#text} c next rest seg w='' inword=0 wquoted=0
	# Pending redirection target, heredoc delimiter and here-string word.
	local redir=0 hd=0 hd_strip=0 hs=0
	# Script text fed to the current command, the bodies of its heredocs with
	# an unquoted delimiter, and the heredoc body to skip: from the newline at
	# hd_at to just before hd_to.
	local hd_body='' hd_subst='' hd_at=-1 hd_to=-1
	local -a words=()

	while ((i < n)); do
		if [[ -n $q ]]; then
			# Inside quotes, copy a run of plain characters in one step. One
			# append per byte copies the word each time, and a quoted commit
			# message is one long word.
			rest=${text:i}
			case $q in
			"'") seg=${rest%%\'*} ;;
			'$') seg=${rest%%[\'\\]*} ;;
			H) seg=${rest%%[\\\$\`]*} ;;
			*) seg=${rest%%[\"\\\$\`]*} ;;
			esac
			if [[ -n $seg ]]; then
				w+=$seg
				i=$((i + ${#seg}))
				continue
			fi
		fi
		c=${text:i:1}
		next=${text:i+1:1}
		if [[ $q == "'" ]]; then
			if [[ $c == "'" ]]; then q=''; else w+=$c; fi
		elif [[ $q == '$' ]]; then
			# $'…': a backslash escapes the next character, so \' does not
			# close it. Other escapes are kept as written, not decoded.
			if [[ $c == "'" ]]; then
				q=''
			elif [[ $c == \\ ]]; then
				if [[ $next == "'" || $next == \\ ]]; then w+=$next; else w+="\\$next"; fi
				i=$((i + 1))
			else
				w+=$c
			fi
		elif [[ $q == '"' || $q == H ]]; then
			# A heredoc body is read like double-quoted text, except that a
			# " is an ordinary character there.
			case $c in
			'"')
				if [[ $q == H ]]; then w+=$c; else q=''; fi
				;;
			\\)
				if [[ $next == '$' || $next == '`' || $next == \\ ]] ||
					[[ $next == '"' && $q == '"' ]]; then
					w+=$next
				elif [[ $next != $'\n' ]]; then
					w+="\\$next"
				fi
				i=$((i + 1))
				;;
			'$')
				if [[ $next == '(' ]]; then
					_customs_dx_nest "$i" $((i + 2)) ')'
				else
					w+=$c
				fi
				;;
			'`') _customs_dx_nest "$i" $((i + 1)) '`' ;;
			*) w+=$c ;;
			esac
		else
			case $c in
			' ' | $'\t') _customs_dx_word ;;
			$'\n')
				_customs_dx_word
				_customs_dx_emit
				if ((i == hd_at)); then
					i=$((hd_to - 1))
					hd_at=-1
					hd_to=-1
				fi
				;;
			"'" | '"')
				q=$c
				inword=1
				wquoted=1
				;;
			\\)
				# A backslash-newline joins two lines; any other escape is the
				# escaped character itself.
				[[ $next == $'\n' ]] || {
					w+=$next
					inword=1
					wquoted=1
				}
				i=$((i + 1))
				;;
			'#')
				if ((inword)); then
					w+=$c
				else
					next=${text:i}
					next=${next%%$'\n'*}
					i=$((i + ${#next} - 1))
				fi
				;;
			'$')
				if [[ $next == '(' ]]; then
					_customs_dx_nest "$i" $((i + 2)) ')'
				elif [[ $next == "'" ]]; then
					q='$'
					inword=1
					wquoted=1
					i=$((i + 1))
				else
					w+=$c
					inword=1
				fi
				;;
			'`')
				if [[ $closer == '`' ]]; then
					_customs_dx_finish
					return 0
				fi
				_customs_dx_nest "$i" $((i + 1)) '`'
				;;
			'(')
				_customs_dx_word
				_customs_dx_scoped "$text" $((i + 1)) ')' "$strdepth"
				i=$((_CUSTOMS_DX_POS - 1))
				;;
			')')
				if [[ $closer == ')' ]]; then
					_customs_dx_finish
					return 0
				fi
				# Unbalanced: end the command here, as a separator would.
				_customs_dx_word
				_customs_dx_emit
				;;
			';')
				_customs_dx_word
				_customs_dx_emit
				;;
			'&')
				_customs_dx_word
				if [[ $next == '>' ]]; then
					# &> and &>> redirect both streams; they don't end a command.
					i=$((i + 1))
					[[ ${text:i+1:1} == '>' ]] && i=$((i + 1))
					redir=1
				else
					_customs_dx_emit
					[[ $next == '&' ]] && i=$((i + 1))
				fi
				;;
			'|')
				_customs_dx_word
				_customs_dx_emit
				[[ $next == '|' || $next == '&' ]] && i=$((i + 1))
				;;
			'<' | '>') _customs_dx_redirect ;;
			*)
				w+=$c
				inword=1
				;;
			esac
		fi
		i=$((i + 1))
	done
	# Out of text: an unterminated quote leaves the rest in w as one word. A
	# heredoc body's text is not a command, only what it substituted.
	if [[ $q == H ]]; then
		w=''
		inword=0
	fi
	_customs_dx_finish
	_CUSTOMS_DX_POS=$n
}

# The closer, or the end of the text: finish the last command.
_customs_dx_finish() {
	_customs_dx_word
	_customs_dx_emit
	_CUSTOMS_DX_POS=$((i + 1))
}

# _customs_dx_scoped <walk argument>...
# _customs_dx_walk in a child scope: what it reads runs in a shell of its own.
_customs_dx_scoped() {
	local _dx_parent=$_CUSTOMS_DX_SCOPE
	_CUSTOMS_DX_NSCOPE=$((_CUSTOMS_DX_NSCOPE + 1))
	_CUSTOMS_DX_SCOPE=$_dx_parent/$_CUSTOMS_DX_NSCOPE
	_customs_dx_walk "$@"
	_CUSTOMS_DX_SCOPE=$_dx_parent
}

# _customs_dx_nest <open> <from> <closer>
# Reads a `$( … )` or backtick body as commands, then keeps its text, opener
# and closer included, in the current word.
_customs_dx_nest() {
	_customs_dx_scoped "$text" "$2" "$3" "$strdepth"
	w+=${text:$1:_CUSTOMS_DX_POS-$1}
	inword=1
	i=$((_CUSTOMS_DX_POS - 1))
}

# An unquoted < or > at i. Redirections are not words: the operator, a file
# descriptor written before it (`2>`) and the target after it are all dropped,
# so `rm -rf x 2>/dev/null` names one target and `2>&1` splits nothing.
_customs_dx_redirect() {
	if [[ $next == '(' ]]; then
		# <( … ) and >( … ) run a command, like $( … ).
		_customs_dx_nest "$i" $((i + 2)) ')'
		return 0
	fi
	if ((inword)) && [[ $w =~ $_CUSTOMS_DX_FD_RE ]]; then
		w=''
		inword=0
	else
		_customs_dx_word
	fi
	if [[ ${text:i:3} == '<<<' ]]; then
		hs=1
		i=$((i + 2))
	elif [[ $c$next == '<<' ]]; then
		hd=1
		hd_strip=0
		i=$((i + 1))
		if [[ ${text:i+1:1} == '-' ]]; then
			hd_strip=1
			i=$((i + 1))
		fi
	else
		# >>, >&, >|, <& and <> are one operator.
		[[ $next == '>' || $next == '&' || $next == '|' ]] && i=$((i + 1))
		redir=1
	fi
}

# End the current word, routing it to a pending redirection, heredoc or
# here-string instead of the command when one is waiting for it.
_customs_dx_word() {
	((inword)) || return 0
	if ((redir)); then
		redir=0
	elif ((hd)); then
		hd=0
		_customs_dx_heredoc "$w" "$wquoted"
	elif ((hs)); then
		hs=0
		hd_body+=$w$'\n'
	else
		words+=("$w")
	fi
	w=''
	inword=0
	wquoted=0
}

# _customs_dx_heredoc <delimiter> <quoted>
# Finds the heredoc's body, which starts after the line's next unquoted newline,
# or after an earlier heredoc's body on the same line. Keeps it in hd_body and
# marks it to be skipped when the walk reaches that newline. When no part of
# the delimiter was quoted, bash runs the body's substitutions, so the body
# also goes to hd_subst.
_customs_dx_heredoc() {
	local p dq='' sq=0 ansi=0 cc line rest body=''
	if ((hd_to >= 0)); then
		p=$hd_to
	else
		# The same quote rules as the walk, so a quote in $'…' or in a
		# comment can't hide the newline.
		p=$i
		while ((p < n)); do
			cc=${text:p:1}
			if ((sq)); then
				if ((ansi)) && [[ $cc == \\ ]]; then
					p=$((p + 1))
				elif [[ $cc == "'" ]]; then
					sq=0
					ansi=0
				fi
			elif [[ $cc == \\ ]]; then
				p=$((p + 1))
			elif [[ $cc == '"' ]]; then
				if [[ -n $dq ]]; then dq=''; else dq=1; fi
			elif [[ -n $dq ]]; then
				:
			elif [[ $cc == "'" ]]; then
				sq=1
			elif [[ $cc == '$' && ${text:p+1:1} == "'" ]]; then
				sq=1
				ansi=1
				p=$((p + 1))
			elif [[ $cc == '#' && ${text:p-1:1} == [[:space:]\;\|\&\(\)] ]]; then
				rest=${text:p}
				rest=${rest%%$'\n'*}
				p=$((p + ${#rest}))
				continue
			elif [[ $cc == $'\n' ]]; then
				break
			fi
			p=$((p + 1))
		done
		hd_at=$p
		p=$((p + 1))
	fi
	while ((p < n)); do
		rest=${text:p}
		line=${rest%%$'\n'*}
		p=$((p + ${#line} + 1))
		if ((hd_strip)); then
			while [[ $line == $'\t'* ]]; do line=${line#$'\t'}; done
		fi
		[[ $line == "$1" ]] && break
		body+=$line$'\n'
	done
	((p > n)) && p=$n
	hd_to=$p
	hd_body+=$body
	(($2)) || hd_subst+=$body
}

# _customs_dx_base <word>
# Sets name to the word as a command name: without a leading backslash (`\rm`)
# or a directory prefix (`/bin/rm`, `./rm`).
_customs_dx_base() {
	name=${1#\\}
	[[ $name == */* && -n ${name##*/} ]] && name=${name##*/}
	return 0
}

# Finish the current command: find its command word, read any code it was
# given as a string, then append it to CUSTOMS_DX_CMDS.
_customs_dx_emit() {
	local m=${#words[@]} k=0 j s name flag=0 joined=''
	while ((k < m)); do
		s=${words[k]}
		if [[ $s =~ $_CUSTOMS_DX_ASSIGN_RE ]]; then
			k=$((k + 1))
			continue
		fi
		_customs_dx_base "$s"
		case $name in
		sudo)
			k=$((k + 1))
			while ((k < m)) && [[ ${words[k]} == -* ]]; do
				case ${words[k]} in
				--)
					k=$((k + 1))
					break
					;;
				--user | --group | --close-from | --chdir | --prompt | --other-user) k=$((k + 2)) ;;
				--*) k=$((k + 1)) ;;
				# -u, -g, -C, -D, -p and -U take the next word, also at
				# the end of a bundle (-Eu root).
				*[ugCDpU]) k=$((k + 2)) ;;
				*) k=$((k + 1)) ;;
				esac
			done
			;;
		env)
			k=$((k + 1))
			while ((k < m)) && [[ ${words[k]} == -* ]]; do
				case ${words[k]} in
				--)
					k=$((k + 1))
					break
					;;
				-u | -C | -S | --unset | --chdir | --split-string) k=$((k + 2)) ;;
				*) k=$((k + 1)) ;;
				esac
			done
			;;
		command | builtin | exec | nohup | time)
			k=$((k + 1))
			while ((k < m)) && [[ ${words[k]} == -* ]]; do
				case ${words[k]} in
				--)
					k=$((k + 1))
					break
					;;
				-a) k=$((k + 2)) ;;
				*) k=$((k + 1)) ;;
				esac
			done
			;;
		# Shell keywords that can stand before a command.
		'{' | '}' | '!' | if | then | else | elif | do | while | until) k=$((k + 1)) ;;
		*) break ;;
		esac
	done

	# A heredoc fed to a shell is read below as a script, which covers its
	# substitutions. Any other heredoc with an unquoted delimiter still runs
	# them before the command does.
	name=''
	((k < m)) && _customs_dx_base "${words[k]}"
	if [[ -n $hd_subst ]] && ! [[ $strdepth == 0 && $name =~ ^(bash|sh|zsh)$ ]]; then
		_customs_dx_walk "$hd_subst" 0 '' "$strdepth" H
	fi

	if ((k < m)); then
		if ((strdepth == 0)); then
			case $name in
			bash | sh | zsh)
				j=$((k + 1))
				while ((j < m)); do
					s=${words[j]}
					if [[ $s =~ $_CUSTOMS_DX_DASH_C_RE ]]; then
						flag=1
					elif [[ $s == -o || $s == +o ]]; then
						j=$((j + 1))
					elif [[ $s != [-+]* ]]; then
						((flag)) && _customs_dx_scoped "$s" 0 '' 1
						break
					fi
					j=$((j + 1))
				done
				[[ -n $hd_body ]] && _customs_dx_scoped "$hd_body" 0 '' 1
				;;
			eval)
				j=$((k + 1))
				while ((j < m)); do
					joined+="${joined:+ }${words[j]}"
					j=$((j + 1))
				done
				_customs_dx_walk "$joined" 0 '' 1
				;;
			esac
		fi
		s=$name
		j=$((k + 1))
		while ((j < m)); do
			s+=$CUSTOMS_DX_SEP${words[j]}
			j=$((j + 1))
		done
		CUSTOMS_DX_CMDS+=("$s")
		CUSTOMS_DX_DEPTHS+=("$strdepth")
		CUSTOMS_DX_SCOPES+=("$_CUSTOMS_DX_SCOPE")
	fi

	words=()
	hd_body=''
	hd_subst=''
	redir=0
	hd=0
	hs=0
}

# --- rm -rf ------------------------------------------------------------------
#
# These two judge the words after `rm`, already parsed, so a target that held
# `$X` or `~` arrives literally. Both are pure string math: no realpath, no cd,
# no subprocess. Symlinks are not resolved, by design (spec: "`rm -rf`").
#
# Exposes:
#   customs_destructive_normalize <base_dir> <path>
#       prints the lexical absolute path
#   customs_destructive_rm <from_dir> <project_dir> <word>...
#       1 when the words are not an `rm -rf`; otherwise 0, printing
#       `<reason>\t<prompt text>` for the first target that asks, else nothing

# Sets _CUSTOMS_DX_NORM instead of printing, so callers need no subshell.
_customs_dx_norm() {
	local full=$2 part
	[[ $2 == /* ]] || full="$1/$2"
	local -a stack=()
	local n=0 IFS=/ restore=0
	[[ $- == *f* ]] || restore=1
	set -f
	for part in $full; do
		case $part in
		'' | .) ;;
		..) ((n > 0)) && { n=$((n - 1)); unset "stack[$n]"; } ;;
		*) stack[n]=$part; n=$((n + 1)) ;;
		esac
	done
	((restore)) && set +f
	_CUSTOMS_DX_NORM="/${stack[*]-}"
}

customs_destructive_normalize() {
	_customs_dx_norm "${1-}" "${2-}"
	printf '%s\n' "$_CUSTOMS_DX_NORM"
}

# Succeeds when <target> ends in a glob that matches every entry (`*`, `.*`),
# setting _CUSTOMS_DX_PARENT to the directory it lists.
_customs_dx_glob_parent() {
	local tt=${1%/}
	[[ ${tt##*/} == '*' || ${tt##*/} == '.*' ]] || return 1
	if [[ $tt != */* ]]; then
		_CUSTOMS_DX_PARENT=.
	else
		_CUSTOMS_DX_PARENT=${tt%/*}
		[[ -n $_CUSTOMS_DX_PARENT ]] || _CUSTOMS_DX_PARENT=/
	fi
}

customs_destructive_rm() {
	local from=${1-} project=${2-}
	shift 2
	local recursive=0 force=0 endopts=0 w
	local -a targets=()
	for w in "$@"; do
		if ((!endopts)) && [[ $w == -?* ]]; then
			case $w in
			--) endopts=1 ;;
			--recursive) recursive=1 ;;
			--force) force=1 ;;
			--*) ;;
			*)
				[[ $w == *[rR]* ]] && recursive=1
				[[ $w == *f* ]] && force=1
				;;
			esac
		else
			targets+=("$w")
		fi
	done
	((recursive && force)) || return 1

	_customs_dx_norm / "$project"
	project=$_CUSTOMS_DX_NORM
	local home=''
	if [[ -n ${HOME-} ]]; then
		_customs_dx_norm / "$HOME"
		home=$_CUSTOMS_DX_NORM
	fi

	local t p reason what
	for t in "${targets[@]+"${targets[@]}"}"; do
		reason='' what=''
		if [[ $t == *'$'* || $t == *'`'* || $t == '~'* ||
			($t == *'{'* && ($t == *,* || $t == *..*)) ]]; then
			reason=unexpanded
			what="can't tell what it deletes ($t)"
		elif [[ $t != /* && -z $from ]]; then
			reason=unknown_target
			what="runs from a directory customs can't determine ($t)"
		else
			_customs_dx_norm "$from" "$t"
			p=$_CUSTOMS_DX_NORM
			if [[ $p == / || $p == "$home" ]]; then
				reason=home_or_root
				what="would delete your home folder or the filesystem root ($p)"
			elif [[ $p != "$project" && $p != "$project"/* ]]; then
				reason=outside_project
				what="reaches outside the project folder ($p)"
			elif [[ $p == "$project" ]]; then
				reason=project_root
				what="would delete the project folder itself"
			elif _customs_dx_glob_parent "$t" &&
				_customs_dx_norm "$from" "$_CUSTOMS_DX_PARENT" &&
				[[ $_CUSTOMS_DX_NORM == "$project" ]]; then
				reason=project_root
				what="would delete everything in the project folder"
			elif [[ $p == */.git || $p == */.git/* ]]; then
				reason=git_dir
				what="would delete the repository's .git directory ($p)"
			fi
		fi
		if [[ -n $reason ]]; then
			# shellcheck disable=SC2016
			printf '%s\tcustoms: `rm -rf` %s\n' "$reason" "$what"
			return 0
		fi
	done
	return 0
}

# --- git push --force and git reset --hard -----------------------------------
#
# These judge the words after `push` or `reset`, already parsed, in the
# repository at <repo_dir>. The caller handles git's global options (-C, -c)
# and only calls them inside a work tree; an empty <repo_dir> means the gate
# couldn't tell which repository, so a forced push or hard reset asks. A git
# read that fails asks too (spec: "Failure handling").
#
# Exposes:
#   customs_destructive_push <repo_dir> <word>...
#       1 when the push is not forced; otherwise 0, printing
#       `<reason>\t<prompt text>` for the first refspec that asks, else nothing
#   customs_destructive_reset <repo_dir> <word>...
#       1 without --hard; otherwise 0, printing `<reason>\t<prompt text>` or
#       nothing

# A literal `git checkout` or `git switch` earlier on the line changes which
# branch these judge. customs_destructive_check sets, before each call:
#   _CUSTOMS_DX_OV       empty: the repository's own HEAD; ?: a checkout
#                        customs couldn't follow, so the branch is unknown;
#                        set: the branch below
#   _CUSTOMS_DX_OV_NAME  that branch's name, for push
#   _CUSTOMS_DX_OV_TIP   the commit it points at, for reset
_CUSTOMS_DX_OV=''
_CUSTOMS_DX_OV_NAME=''
_CUSTOMS_DX_OV_TIP=''

# _customs_dx_push_target <refspec>
# Sets _CUSTOMS_DX_TARGET to the branch a refspec writes, or empty when it
# can't be told: `:` (matching branches), a wildcard, or HEAD on a detached
# HEAD. Reads the caller's `current`.
_customs_dx_push_target() {
	local dst=${1#+}
	[[ $dst == *:* ]] && dst=${dst#*:}
	[[ $dst == HEAD ]] && dst=$current
	dst=${dst#refs/heads/}
	[[ $dst == *'*'* ]] && dst=''
	_CUSTOMS_DX_TARGET=$dst
}

customs_destructive_push() {
	local repo=${1-}
	shift
	local forced=0 unknown=0 endopts=0 skip='' w j remote='' optrepo=''
	local -a refspecs=()
	for w in "$@"; do
		if [[ -n $skip ]]; then
			[[ $skip == repo ]] && optrepo=$w
			skip=''
			continue
		fi
		if ((!endopts)) && [[ $w == -?* ]]; then
			case $w in
			--) endopts=1 ;;
			--force | --force-with-lease | --force-with-lease=* | --force-if-includes) forced=1 ;;
			--all | --branches | --mirror) unknown=1 ;;
			--repo) skip=repo ;;
			--repo=*) optrepo=${w#--repo=} ;;
			-o | --push-option | --receive-pack | --exec) skip=1 ;;
			--*) ;;
			*)
				# Short options bundle (-uf). -o takes the rest of the bundle
				# as its value, or the next word when it ends the bundle.
				j=1
				while ((j < ${#w})); do
					case ${w:j:1} in
					f) forced=1 ;;
					o)
						((j == ${#w} - 1)) && skip=1
						break
						;;
					esac
					j=$((j + 1))
				done
				;;
			esac
		elif [[ -z $remote ]]; then
			remote=$w
		else
			refspecs+=("$w")
			[[ $w == +* ]] && forced=1
		fi
	done
	((forced)) || return 1
	[[ -n $remote ]] || remote=$optrepo

	local reason='' what='' t
	if ((unknown)) || [[ -z $repo || $_CUSTOMS_DX_OV == '?' ]]; then
		reason=unknown_target
	else
		local current upstream='' default='' branch=''
		if [[ $_CUSTOMS_DX_OV == set ]]; then
			current=$_CUSTOMS_DX_OV_NAME
			branch=$current
		else
			current=$(git -C "$repo" symbolic-ref -q --short HEAD 2>/dev/null) || current=''
		fi
		if [[ -z $remote || ${#refspecs[@]} -eq 0 ]]; then
			upstream=$(git -C "$repo" rev-parse -q --abbrev-ref --symbolic-full-name "$branch@{u}" 2>/dev/null) || upstream=''
		fi
		[[ -n $remote ]] || remote=${upstream%%/*}
		[[ -n $remote ]] || remote=origin
		default=$(git -C "$repo" symbolic-ref -q --short "refs/remotes/$remote/HEAD" 2>/dev/null) || default=''
		default=${default#"$remote"/}

		if ((${#refspecs[@]} == 0)); then
			if [[ -n $upstream ]]; then
				refspecs=("${upstream#*/}")
			else
				refspecs=("$current")
			fi
		fi
		for t in "${refspecs[@]}"; do
			_customs_dx_push_target "$t"
			t=$_CUSTOMS_DX_TARGET
			if [[ -n $t && $t == "$default" ]]; then
				reason=default_branch
				what="rewrites \`$t\`, the repo's default branch"
			elif [[ -z $default && ($t == main || $t == master || $t == release/*) ]]; then
				reason=protected_branch
				what="rewrites \`$t\`, and customs can't read the repo's default branch"
			elif [[ -z $t ]]; then
				reason=unknown_target
			fi
			[[ -n $reason ]] && break
		done
	fi
	if [[ -n $reason ]]; then
		[[ -n $what ]] || what="rewrites a branch customs can't determine"
		# shellcheck disable=SC2016
		printf '%s\tcustoms: `git push --force` %s\n' "$reason" "$what"
	fi
	return 0
}

customs_destructive_reset() {
	local repo=${1-}
	shift
	local hard=0 endopts=0 w target=''
	for w in "$@"; do
		if ((!endopts)) && [[ $w == -?* ]]; then
			case $w in
			--) endopts=1 ;;
			--hard) hard=1 ;;
			esac
		elif [[ -z $target ]]; then
			target=$w
		fi
	done
	((hard)) || return 1
	target=${target:-HEAD}

	local reason='' what='' sha='' dirty ahead tip=HEAD rev=$target
	if [[ $_CUSTOMS_DX_OV == set ]]; then
		# HEAD is the branch checked out earlier on the line, not the
		# repository's own.
		tip=$_CUSTOMS_DX_OV_TIP
		case $rev in
		HEAD@* | @\{*) rev='' ;;
		HEAD | HEAD[~^]*) rev=$tip${rev#HEAD} ;;
		@ | @[~^]*) rev=$tip${rev#@} ;;
		esac
	fi
	if [[ -z $repo || $_CUSTOMS_DX_OV == '?' ]]; then
		reason=unknown_target
	else
		[[ -n $rev ]] && sha=$(git -C "$repo" rev-parse -q --verify "$rev^{commit}" 2>/dev/null) || sha=''
		if ! dirty=$(git -C "$repo" status --porcelain --untracked-files=no 2>/dev/null); then
			reason=unknown_target
		elif [[ -n $dirty ]]; then
			reason=dirty_tree
			what="discards uncommitted changes to tracked files"
		elif [[ -z $sha ]]; then
			reason=unknown_target
		elif ! ahead=$(git -C "$repo" rev-list -n1 "$tip" --not "$sha" --remotes 2>/dev/null); then
			reason=unknown_target
		elif [[ -n $ahead ]]; then
			reason=unpushed_commits
			what="drops commits that aren't on any remote (moving to $target)"
		fi
	fi
	if [[ -n $reason ]]; then
		[[ -n $what ]] || what="moves to a commit customs can't resolve ($target)"
		# shellcheck disable=SC2016
		printf '%s\tcustoms: `git reset --hard` %s\n' "$reason" "$what"
	fi
	return 0
}

# --- The whole line ----------------------------------------------------------
#
# customs_destructive_check <text> <cwd>
#   Parses the line and judges each command in the order it runs. Sets
#   CUSTOMS_DX_ACTION (rm_rf, force_push, reset_hard), CUSTOMS_DX_REASON and
#   CUSTOMS_DX_TEXT, the prompt line. Returns
#     0  a command asks; the variables describe the first one
#     1  the line held a destructive command and none asked; CUSTOMS_DX_ACTION
#        is the first one's
#     2  the line held no destructive command
#     3  internal error
#
# Each command is judged from a directory that starts at <cwd> and follows
# the line's literal `cd` and `pushd`. A target customs can't read (`$X`, a
# backtick, `cd -`, `popd`) makes it unknown, and anything relative judged
# after that asks. A git push or reset is judged on the branch a literal
# `git checkout` or `git switch` earlier on the line moved to, in the same
# repository; one customs can't follow makes the branch unknown, so it asks.
#
# Both follow the shell they run in (CUSTOMS_DX_SCOPES): a `cd` or checkout
# inside ( ), $( ), backticks, <( ) or a script handed to a shell applies to
# the rest of that scope and is undone when it ends. One inside `{ }` or eval
# carries on, as it does in bash. So does one in a pipeline element or before
# `&`, although bash runs those in a shell of their own: a known gap.
#
# git is read only for a command already known to be destructive, so a line
# of `git status` and `git log` starts no git process here.

_CUSTOMS_DX_RM_WORD_RE="(^|${_CUSTOMS_DX_BOUND})rm(${_CUSTOMS_DX_BOUND}|\$)"
_CUSTOMS_DX_PUSH_WORD_RE="(^|${_CUSTOMS_DX_BOUND})push(${_CUSTOMS_DX_BOUND}|\$)"
_CUSTOMS_DX_RESET_WORD_RE="(^|${_CUSTOMS_DX_BOUND})reset(${_CUSTOMS_DX_BOUND}|\$)"
_CUSTOMS_DX_CD_OPT_RE='^-[LPe@]+$'

# _customs_dx_split <joined>
# Sets _CUSTOMS_DX_WORDS to one command's words, split on CUSTOMS_DX_SEP.
_customs_dx_split() {
	local rest=$1
	_CUSTOMS_DX_WORDS=()
	while [[ $rest == *"$CUSTOMS_DX_SEP"* ]]; do
		_CUSTOMS_DX_WORDS+=("${rest%%"$CUSTOMS_DX_SEP"*}")
		rest=${rest#*"$CUSTOMS_DX_SEP"}
	done
	_CUSTOMS_DX_WORDS+=("$rest")
}

# _customs_dx_resolve <base_dir> <target>
# Sets _CUSTOMS_DX_DIR to where <target> leads from <base_dir>, or empty when
# that can't be told. An empty <base_dir> is unknown.
_customs_dx_resolve() {
	local t=$2
	_CUSTOMS_DX_DIR=''
	[[ $t == *'$'* || $t == *'`'* ]] && return 0
	# shellcheck disable=SC2088 # the words hold ~ literally
	if [[ $t == '~' || $t == '~/'* ]]; then
		[[ -n ${HOME-} ]] || return 0
		t=$HOME${t#'~'}
	elif [[ $t == '~'* ]]; then
		return 0
	fi
	[[ $t == /* || -n $1 ]] || return 0
	_customs_dx_norm "${1:-/}" "$t"
	_CUSTOMS_DX_DIR=$_CUSTOMS_DX_NORM
}

# _customs_dx_cd <base_dir> <word>...
# Sets _CUSTOMS_DX_DIR to where a `cd` or `pushd` with these arguments leads.
_customs_dx_cd() {
	local base=$1
	shift
	while (($#)) && [[ $1 =~ $_CUSTOMS_DX_CD_OPT_RE ]]; do shift; done
	[[ ${1-} == -- ]] && shift
	if (($# == 0)); then
		# A bare cd or pushd goes home.
		_customs_dx_resolve "$base" '~'
	elif [[ $1 == -* || $1 == +* ]]; then
		_CUSTOMS_DX_DIR=''
	else
		_customs_dx_resolve "$base" "$1"
	fi
}

# The project folder: $CLAUDE_PROJECT_DIR, else the top of the work tree <cwd>
# is in, else <cwd>. git prints the top as a physical path, so where a parent
# is a symlink (macOS's /var) every target spelled from <cwd> would compare as
# outside the project. Climbing from <cwd> by --show-cdup keeps <cwd>'s
# spelling, but git counts that climb from the physical cwd: from a symlink
# into a nested directory it overshoots the repository. So the climbed path is
# used only when it is the same directory as the top; otherwise the physical
# top, which can only make a target ask.
_customs_dx_project() {
	local cwd=$1 out top cdup=''
	if [[ -n ${CLAUDE_PROJECT_DIR-} ]]; then
		_customs_dx_norm / "$CLAUDE_PROJECT_DIR"
	elif [[ $cwd == /* ]] && out=$(git -C "$cwd" rev-parse --show-toplevel --show-cdup 2>/dev/null) &&
		[[ -n $out ]]; then
		top=${out%%$'\n'*}
		[[ $out == *$'\n'* ]] && cdup=${out#*$'\n'}
		_customs_dx_norm "$cwd" "${cdup:-.}"
		[[ $_CUSTOMS_DX_NORM -ef $top ]] || _customs_dx_norm / "$top"
	else
		_customs_dx_norm / "$cwd"
	fi
	_CUSTOMS_DX_PROJECT=$_CUSTOMS_DX_NORM
}

# _customs_dx_label <action>
_customs_dx_label() {
	case $1 in
	rm_rf) _CUSTOMS_DX_LABEL='rm -rf' ;;
	force_push) _CUSTOMS_DX_LABEL='git push --force' ;;
	reset_hard) _CUSTOMS_DX_LABEL='git reset --hard' ;;
	esac
}

# _customs_dx_nested <word>...
# A `bash -c` or `eval` read from inside a string. The parser reads strings
# one level deep, so this one's code was never split: when it mentions a
# destructive command, ask. Sets _CUSTOMS_DX_NESTED to the action, or empty.
_customs_dx_nested() {
	local name=$1 s='' w flag=0
	shift
	_CUSTOMS_DX_NESTED=''
	case $name in
	bash | sh | zsh)
		while (($#)); do
			w=$1
			shift
			if [[ $w =~ $_CUSTOMS_DX_DASH_C_RE ]]; then
				flag=1
			elif [[ $w == -o || $w == +o ]]; then
				(($#)) && shift
			elif [[ $w != [-+]* ]]; then
				((flag)) && s=$w
				break
			fi
		done
		;;
	eval) s="$*" ;;
	*) return 0 ;;
	esac
	customs_destructive_maybe "$s" || return 0
	if [[ $s =~ $_CUSTOMS_DX_RM_WORD_RE ]]; then
		_CUSTOMS_DX_NESTED=rm_rf
	elif [[ $s =~ $_CUSTOMS_DX_PUSH_WORD_RE ]]; then
		_CUSTOMS_DX_NESTED=force_push
	elif [[ $s =~ $_CUSTOMS_DX_RESET_WORD_RE ]]; then
		_CUSTOMS_DX_NESTED=reset_hard
	fi
	return 0
}

_CUSTOMS_DX_GS=$'\x1d'
_CUSTOMS_DX_RS=$'\x1e'
# A branch or start point customs can't read: a variable, a substitution, a
# glob, or a reflog form like @{-1}.
_CUSTOMS_DX_UNREADABLE_REF_RE='[]$`*?[]|@\{|^-'

# _customs_dx_checkout <checkout|switch> <word>...
# Reads what a `git checkout` or `git switch` does to the branch. Sets
# _CUSTOMS_DX_CO_KIND to
#   none     it restores files or changes nothing (`checkout -- f`,
#            `checkout <commit> -- f`, `checkout <tree> f`, `checkout HEAD`)
#   switch   it switches to the branch _CUSTOMS_DX_CO_NAME
#   new      it makes _CUSTOMS_DX_CO_NAME at _CUSTOMS_DX_CO_START (empty: HEAD)
#   unknown  anything else: -, --detach, --orphan, an option customs doesn't
#            know, or a name it can't read
_customs_dx_checkout() {
	local sub=$1 w create=0 dashdash=0 kind=''
	local -a pos=()
	shift
	_CUSTOMS_DX_CO_NAME='' _CUSTOMS_DX_CO_START=''
	while (($#)); do
		w=$1
		shift
		((dashdash)) && continue
		case $w in
		--) dashdash=1 ;;
		-q | --quiet | -f | --force | -m | --merge | --progress | --no-progress | \
			--recurse-submodules | --no-recurse-submodules | --ignore-other-worktrees | \
			--no-track | --guess | --no-guess | --discard-changes) ;;
		-b | -B | -c | -C | --create | --force-create)
			if [[ $sub == checkout && ($w == -b || $w == -B) ]] ||
				[[ $sub == switch && $w != -b && $w != -B ]]; then
				create=1
				_CUSTOMS_DX_CO_NAME=${1-}
				(($#)) && shift
			else
				kind=unknown
			fi
			;;
		-*) kind=unknown ;;
		*) pos+=("$w") ;;
		esac
	done
	if [[ -z $kind ]]; then
		if ((create)); then
			if ((dashdash || ${#pos[@]} > 1)) || [[ -z $_CUSTOMS_DX_CO_NAME ]]; then
				kind=unknown
			else
				kind=new
				_CUSTOMS_DX_CO_START=${pos[0]-}
			fi
		elif [[ $sub == checkout ]] && ((dashdash || ${#pos[@]} != 1)); then
			kind=none
		elif ((dashdash || ${#pos[@]} != 1)); then
			kind=unknown
		elif [[ ${pos[0]} == HEAD || ${pos[0]} == @ ]]; then
			# Checking out HEAD stays where it is.
			kind=none
		else
			kind=switch
			_CUSTOMS_DX_CO_NAME=${pos[0]}
		fi
	fi
	if [[ $kind == new || $kind == switch ]] &&
		[[ $_CUSTOMS_DX_CO_NAME =~ $_CUSTOMS_DX_UNREADABLE_REF_RE ||
			$_CUSTOMS_DX_CO_START =~ $_CUSTOMS_DX_UNREADABLE_REF_RE ]]; then
		kind=unknown
	fi
	_CUSTOMS_DX_CO_KIND=$kind
}

# Checkouts are kept in the caller's `br`, one entry per checkout, each a GS,
# then the directory the git command ran in (empty when unknown), an RS, and
# either ? or the branch name, CUSTOMS_DX_SEP and where it points: b:<name>
# for a branch git looks up when it switches, r:<rev> for a start point.

# _customs_dx_br_find <repo_dir>
# Sets _CUSTOMS_DX_BRV to the last checkout recorded in <repo_dir>'s
# repository, or empty. An entry from a directory customs couldn't tell
# matches every repository. Reads git only to compare different directories.
_customs_dx_br_find() {
	local g=$1 rest=$br e key top='' topread=0 ktop
	_CUSTOMS_DX_BRV=''
	while [[ $rest == "$_CUSTOMS_DX_GS"* ]]; do
		rest=${rest#"$_CUSTOMS_DX_GS"}
		e=${rest%%"$_CUSTOMS_DX_GS"*}
		rest=${rest:${#e}}
		key=${e%%"$_CUSTOMS_DX_RS"*}
		if [[ -z $key || $key == "$g" ]]; then
			_CUSTOMS_DX_BRV=${e#*"$_CUSTOMS_DX_RS"}
			continue
		fi
		if ((!topread)); then
			top=$(git -C "$g" rev-parse --show-toplevel 2>/dev/null) || top=''
			topread=1
		fi
		[[ -n $top ]] || continue
		ktop=$(git -C "$key" rev-parse --show-toplevel 2>/dev/null) || continue
		[[ $ktop == "$top" ]] && _CUSTOMS_DX_BRV=${e#*"$_CUSTOMS_DX_RS"}
	done
	return 0
}

# _customs_dx_br_resolve <repo_dir> <entry value>
# Sets _CUSTOMS_DX_OV, _CUSTOMS_DX_OV_NAME and _CUSTOMS_DX_OV_TIP for the rules.
# A branch switched to is a local branch, else the one remote branch git
# would create it from; a tag, a commit or a path is not a branch.
_customs_dx_br_resolve() {
	local repo=$1 v=$2 spec ref refs line tip=''
	_CUSTOMS_DX_OV='' _CUSTOMS_DX_OV_NAME='' _CUSTOMS_DX_OV_TIP=''
	[[ -n $v ]] || return 0
	_CUSTOMS_DX_OV='?'
	[[ $v == '?' ]] && return 0
	_CUSTOMS_DX_OV_NAME=${v%%"$CUSTOMS_DX_SEP"*}
	spec=${v#*"$CUSTOMS_DX_SEP"}
	case $spec in
	b:*)
		ref=${spec#b:}
		if git -C "$repo" show-ref --verify -q "refs/heads/$ref" 2>/dev/null; then
			tip=refs/heads/$ref
		elif refs=$(git -C "$repo" for-each-ref --format='%(refname)' refs/remotes 2>/dev/null); then
			while IFS= read -r line; do
				# A remote's HEAD is its default-branch pointer, not a branch.
				[[ $line == refs/remotes/*/"$ref" && ${line#refs/remotes/} != */*/"$ref" &&
					$line != refs/remotes/*/HEAD ]] || continue
				if [[ -n $tip ]]; then
					tip=''
					break
				fi
				tip=$line
			done <<<"$refs"
		fi
		;;
	r:*)
		tip=$(git -C "$repo" rev-parse -q --verify "${spec#r:}^{commit}" 2>/dev/null) || tip=''
		;;
	esac
	[[ -n $tip ]] || return 0
	_CUSTOMS_DX_OV='set'
	_CUSTOMS_DX_OV_TIP=$tip
}

# _customs_dx_record_checkout <repo_dir> <checkout|switch> <word>...
# Adds what a checkout did to `br`.
_customs_dx_record_checkout() {
	local g=$1 v start
	shift
	_customs_dx_checkout "$@"
	case $_CUSTOMS_DX_CO_KIND in
	none) return 0 ;;
	switch) v=$_CUSTOMS_DX_CO_NAME$CUSTOMS_DX_SEP"b:$_CUSTOMS_DX_CO_NAME" ;;
	new)
		start=$_CUSTOMS_DX_CO_START
		_CUSTOMS_DX_BRV=''
		# From a directory customs can't tell, the entry is ? whatever it was.
		[[ -n $g ]] && _customs_dx_br_find "$g"
		if [[ -z $start || $start == HEAD || $start == @ ]]; then
			# HEAD here is wherever an earlier checkout left it.
			if [[ -z $_CUSTOMS_DX_BRV ]]; then
				v=r:HEAD
			elif [[ $_CUSTOMS_DX_BRV == '?' ]]; then
				v=''
			else
				v=${_CUSTOMS_DX_BRV#*"$CUSTOMS_DX_SEP"}
			fi
		elif [[ -n $_CUSTOMS_DX_BRV && ($start == HEAD* || $start == @*) ]]; then
			v=''
		else
			v=r:$start
		fi
		if [[ -n $v ]]; then v=$_CUSTOMS_DX_CO_NAME$CUSTOMS_DX_SEP$v; else v='?'; fi
		;;
	*) v='?' ;;
	esac
	[[ -n $g ]] || v='?'
	br+=$_CUSTOMS_DX_GS$g$_CUSTOMS_DX_RS$v
}

# The CUSTOMS_DX_* variables it sets are read by the hook.
# shellcheck disable=SC2034
customs_destructive_check() {
	local text=${1-} cwd=${2-}
	CUSTOMS_DX_ACTION='' CUSTOMS_DX_REASON='' CUSTOMS_DX_TEXT=''
	customs_destructive_parse "$text" || return 3

	local dir='' br='' project_known=0 first='' out='' action fn i m w gdir gunknown
	local k n=${#CUSTOMS_DX_CMDS[@]} sc seg t=0
	local -a words st_path st_dir st_br
	if [[ $cwd == /* ]]; then
		_customs_dx_norm / "$cwd"
		dir=$_CUSTOMS_DX_NORM
	fi
	# One entry per scope open around the current command, the line's own
	# first: its path, and the directory and checkouts in force there.
	st_path=(0) st_dir=("$dir") st_br=('')

	for ((k = 0; k < n; k++)); do
		# Leave the scopes this command is not in, undoing their cd and
		# checkouts, then enter the ones it is in with their parent's.
		sc=${CUSTOMS_DX_SCOPES[k]-0}
		while ((t > 0)) && [[ $sc != "${st_path[t]}" && $sc != "${st_path[t]}"/* ]]; do
			t=$((t - 1))
		done
		while [[ $sc == "${st_path[t]}"/* ]]; do
			seg=${sc#"${st_path[t]}"/}
			st_path[t + 1]=${st_path[t]}/${seg%%/*}
			st_dir[t + 1]=${st_dir[t]}
			st_br[t + 1]=${st_br[t]}
			t=$((t + 1))
		done
		dir=${st_dir[t]} br=${st_br[t]}

		_customs_dx_split "${CUSTOMS_DX_CMDS[k]}"
		words=("${_CUSTOMS_DX_WORDS[@]}")
		m=${#words[@]}
		action='' out=''
		_CUSTOMS_DX_OV=''
		case ${words[0]} in
		cd | pushd)
			_customs_dx_cd "$dir" "${words[@]:1}"
			st_dir[t]=$_CUSTOMS_DX_DIR
			continue
			;;
		popd)
			st_dir[t]=''
			continue
			;;
		rm)
			if ((!project_known)); then
				_customs_dx_project "$cwd"
				project_known=1
			fi
			out=$(customs_destructive_rm "$dir" "$_CUSTOMS_DX_PROJECT" "${words[@]:1}") || continue
			action=rm_rf
			;;
		git)
			# git's own options come before the subcommand. -C moves the
			# repository; --git-dir and --work-tree name one customs doesn't
			# follow, so the command is judged as if the directory were unknown.
			gdir=$dir gunknown=0 i=1
			while ((i < m)); do
				w=${words[i]}
				case $w in
				-C)
					_customs_dx_resolve "$gdir" "${words[i + 1]-}"
					gdir=$_CUSTOMS_DX_DIR
					i=$((i + 2))
					;;
				-c | --namespace | --config-env) i=$((i + 2)) ;;
				--git-dir | --work-tree)
					gunknown=1
					i=$((i + 2))
					;;
				--git-dir=* | --work-tree=*)
					gunknown=1
					i=$((i + 1))
					;;
				-*) i=$((i + 1)) ;;
				*) break ;;
				esac
			done
			((gunknown)) && gdir=''
			case ${words[i]-} in
			checkout | switch)
				_customs_dx_record_checkout "$gdir" "${words[@]:i}"
				st_br[t]=$br
				continue
				;;
			push) fn=customs_destructive_push action=force_push ;;
			reset) fn=customs_destructive_reset action=reset_hard ;;
			*) continue ;;
			esac
			# With an empty repository the rules read no git and ask
			# unknown_target for the destructive form, so they double as
			# the test for whether this is one.
			"$fn" '' "${words[@]:i+1}" >/dev/null || continue
			if [[ -z $gdir ]]; then
				out=$("$fn" '' "${words[@]:i+1}")
			elif [[ $(git -C "$gdir" rev-parse --is-inside-work-tree 2>/dev/null) == true ]]; then
				if [[ -n $br ]]; then
					_customs_dx_br_find "$gdir"
					_customs_dx_br_resolve "$gdir" "$_CUSTOMS_DX_BRV"
				fi
				out=$("$fn" "$gdir" "${words[@]:i+1}")
			fi
			# Outside any work tree git fails on its own: a pass.
			;;
		bash | sh | zsh | eval)
			((${CUSTOMS_DX_DEPTHS[k]-0})) || continue
			_customs_dx_nested "${words[@]}"
			action=$_CUSTOMS_DX_NESTED
			[[ -n $action ]] || continue
			_customs_dx_label "$action"
			# shellcheck disable=SC2016
			out="unknown_target"$'\t'"customs: \`$_CUSTOMS_DX_LABEL\` may run in shell code nested deeper than customs reads"
			;;
		*) continue ;;
		esac

		[[ -n $first ]] || first=$action
		if [[ -n $out ]]; then
			CUSTOMS_DX_ACTION=$action
			CUSTOMS_DX_REASON=${out%%$'\t'*}
			CUSTOMS_DX_TEXT=${out#*$'\t'}
			_customs_dx_br_resolve '' ''
			return 0
		fi
	done

	# A checkout on this line must not reach a later direct call to the rules.
	_customs_dx_br_resolve '' ''
	[[ -n $first ]] || return 2
	CUSTOMS_DX_ACTION=$first
	return 1
}
