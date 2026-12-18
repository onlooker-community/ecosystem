#!/usr/bin/env bash
# Reading a Bash command line into simple commands, word by word.
#
# Canonical copy. Vendored byte for byte into plugins that need it (customs,
# for its destructive gate) by scripts/sync-shared-libs.sh --adopt; edit this
# one and re-run the sync. shared-lib-vendoring.bats fails on a copy that drifts.
#
# Moved here from customs-destructive.sh (ONL-378) so the substrate's shell
# command classifier reads lines the same way customs' gate does, rather than
# with a third splitter. Behavior is pinned by customs-destructive-parse.bats.
#
# A pure-bash character walk with a quote state; no subprocess. Nothing is
# expanded: `$`, `~` and backticks stay in the words literally.
#
# Code that runs from inside a command is read too, and its commands come out
# before the command that holds them, because they run first: `$( … )`,
# backticks, `( … )` subshells, the string given to `bash|sh|zsh -c`, the
# arguments of `eval`, and a heredoc or here-string fed to a shell. Strings
# are read one level deep. Any other heredoc body is text, so a commit message
# that quotes `rm -rf /` is not a command.
#
# Each command's leading assignments (`CI=1`), `sudo`, `env`, `command`,
# `builtin`, `exec`, `nohup`, `time` (with their options) and shell keywords
# are dropped, and its command word loses a leading backslash or directory.
#
# Exposes:
#   onlooker_shell_parse <text>   fills ONLOOKER_SH_CMDS, one element per
#                                 simple command in execution order, its words
#                                 joined by ONLOOKER_SH_SEP, and
#                                 ONLOOKER_SH_DEPTHS beside it: 1 for a command
#                                 read from inside a string, and
#                                 ONLOOKER_SH_SCOPES: the shell the command runs
#                                 in; always 0

ONLOOKER_SH_SEP=$'\x1f'
ONLOOKER_SH_CMDS=()
ONLOOKER_SH_DEPTHS=()
# A scope is a path: 0 is the line's own shell, and each ( ), $( ), backtick,
# <( ) and script handed to a shell (-c, a heredoc) is a child shell, written
# as its parent's path, a slash and a number no other scope on the line has.
# A `cd` or `git checkout` in a child never reaches its parent. `{ }` and
# eval run in the shell they are in, so they open none.
ONLOOKER_SH_SCOPES=()

_ONLOOKER_SH_ASSIGN_RE='^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?='
# A shell option word that holds -c, alone or bundled: -c, -lc, -ec.
_ONLOOKER_SH_DASH_C_RE='^-[A-Za-z]*c[A-Za-z]*$'
_ONLOOKER_SH_FD_RE='^[0-9]+$'

onlooker_shell_parse() {
	# Walk bytes, not characters. In a UTF-8 locale bash finds ${text:i:1} by
	# counting from the start, which made a 24KB commit message take 10s on
	# bash 3.2. Every character the walk tests for is ASCII, and the bytes of
	# a multibyte character are copied through in order. The local is undone
	# when the function returns.
	local LC_ALL=C
	ONLOOKER_SH_CMDS=()
	ONLOOKER_SH_DEPTHS=()
	ONLOOKER_SH_SCOPES=()
	_ONLOOKER_SH_SCOPE=0
	_ONLOOKER_SH_NSCOPE=0
	_onlooker_sh_walk "${1-}" 0 '' 0
	return 0
}

# _onlooker_sh_walk <text> <start> <closer> <strdepth> [H]
# Reads <text> from <start> until an unquoted <closer> (`)` or a backtick; empty
# reads to the end), appending each command it finishes to ONLOOKER_SH_CMDS.
# Leaves _ONLOOKER_SH_POS just past the closer, or at the end of the text when
# the closer never comes. <strdepth> is 1 inside a -c, eval or heredoc string,
# where strings are no longer opened. With H, <text> is the body of a heredoc
# whose delimiter is unquoted: only its `$( … )` and backticks are commands.
#
# The quote state q is empty, ' or " as written, $ inside $'…', or H.
#
# The helpers below it read and change this function's locals through bash's
# dynamic scope, so they only make sense called from here.
_onlooker_sh_walk() {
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
					_onlooker_sh_nest "$i" $((i + 2)) ')'
				else
					w+=$c
				fi
				;;
			'`') _onlooker_sh_nest "$i" $((i + 1)) '`' ;;
			*) w+=$c ;;
			esac
		else
			case $c in
			' ' | $'\t') _onlooker_sh_word ;;
			$'\n')
				_onlooker_sh_word
				_onlooker_sh_emit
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
					_onlooker_sh_nest "$i" $((i + 2)) ')'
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
					_onlooker_sh_finish
					return 0
				fi
				_onlooker_sh_nest "$i" $((i + 1)) '`'
				;;
			'(')
				_onlooker_sh_word
				_onlooker_sh_scoped "$text" $((i + 1)) ')' "$strdepth"
				i=$((_ONLOOKER_SH_POS - 1))
				;;
			')')
				if [[ $closer == ')' ]]; then
					_onlooker_sh_finish
					return 0
				fi
				# Unbalanced: end the command here, as a separator would.
				_onlooker_sh_word
				_onlooker_sh_emit
				;;
			';')
				_onlooker_sh_word
				_onlooker_sh_emit
				;;
			'&')
				_onlooker_sh_word
				if [[ $next == '>' ]]; then
					# &> and &>> redirect both streams; they don't end a command.
					i=$((i + 1))
					[[ ${text:i+1:1} == '>' ]] && i=$((i + 1))
					redir=1
				else
					_onlooker_sh_emit
					[[ $next == '&' ]] && i=$((i + 1))
				fi
				;;
			'|')
				_onlooker_sh_word
				_onlooker_sh_emit
				[[ $next == '|' || $next == '&' ]] && i=$((i + 1))
				;;
			'<' | '>') _onlooker_sh_redirect ;;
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
	_onlooker_sh_finish
	_ONLOOKER_SH_POS=$n
}

# The closer, or the end of the text: finish the last command.
_onlooker_sh_finish() {
	_onlooker_sh_word
	_onlooker_sh_emit
	_ONLOOKER_SH_POS=$((i + 1))
}

# _onlooker_sh_scoped <walk argument>...
# _onlooker_sh_walk in a child scope: what it reads runs in a shell of its own.
_onlooker_sh_scoped() {
	local _dx_parent=$_ONLOOKER_SH_SCOPE
	_ONLOOKER_SH_NSCOPE=$((_ONLOOKER_SH_NSCOPE + 1))
	_ONLOOKER_SH_SCOPE=$_dx_parent/$_ONLOOKER_SH_NSCOPE
	_onlooker_sh_walk "$@"
	_ONLOOKER_SH_SCOPE=$_dx_parent
}

# _onlooker_sh_nest <open> <from> <closer>
# Reads a `$( … )` or backtick body as commands, then keeps its text, opener
# and closer included, in the current word.
_onlooker_sh_nest() {
	_onlooker_sh_scoped "$text" "$2" "$3" "$strdepth"
	w+=${text:$1:_ONLOOKER_SH_POS-$1}
	inword=1
	i=$((_ONLOOKER_SH_POS - 1))
}

# An unquoted < or > at i. Redirections are not words: the operator, a file
# descriptor written before it (`2>`) and the target after it are all dropped,
# so `rm -rf x 2>/dev/null` names one target and `2>&1` splits nothing.
_onlooker_sh_redirect() {
	if [[ $next == '(' ]]; then
		# <( … ) and >( … ) run a command, like $( … ).
		_onlooker_sh_nest "$i" $((i + 2)) ')'
		return 0
	fi
	if ((inword)) && [[ $w =~ $_ONLOOKER_SH_FD_RE ]]; then
		w=''
		inword=0
	else
		_onlooker_sh_word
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
_onlooker_sh_word() {
	((inword)) || return 0
	if ((redir)); then
		redir=0
	elif ((hd)); then
		hd=0
		_onlooker_sh_heredoc "$w" "$wquoted"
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

# _onlooker_sh_heredoc <delimiter> <quoted>
# Finds the heredoc's body, which starts after the line's next unquoted newline,
# or after an earlier heredoc's body on the same line. Keeps it in hd_body and
# marks it to be skipped when the walk reaches that newline. When no part of
# the delimiter was quoted, bash runs the body's substitutions, so the body
# also goes to hd_subst.
_onlooker_sh_heredoc() {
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

# _onlooker_sh_base <word>
# Sets name to the word as a command name: without a leading backslash (`\rm`)
# or a directory prefix (`/bin/rm`, `./rm`).
_onlooker_sh_base() {
	name=${1#\\}
	[[ $name == */* && -n ${name##*/} ]] && name=${name##*/}
	return 0
}

# Finish the current command: find its command word, read any code it was
# given as a string, then append it to ONLOOKER_SH_CMDS.
_onlooker_sh_emit() {
	local m=${#words[@]} k=0 j s name flag=0 joined=''
	while ((k < m)); do
		s=${words[k]}
		if [[ $s =~ $_ONLOOKER_SH_ASSIGN_RE ]]; then
			k=$((k + 1))
			continue
		fi
		_onlooker_sh_base "$s"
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
	((k < m)) && _onlooker_sh_base "${words[k]}"
	if [[ -n $hd_subst ]] && ! [[ $strdepth == 0 && $name =~ ^(bash|sh|zsh)$ ]]; then
		_onlooker_sh_walk "$hd_subst" 0 '' "$strdepth" H
	fi

	if ((k < m)); then
		if ((strdepth == 0)); then
			case $name in
			bash | sh | zsh)
				j=$((k + 1))
				while ((j < m)); do
					s=${words[j]}
					if [[ $s =~ $_ONLOOKER_SH_DASH_C_RE ]]; then
						flag=1
					elif [[ $s == -o || $s == +o ]]; then
						j=$((j + 1))
					elif [[ $s != [-+]* ]]; then
						((flag)) && _onlooker_sh_scoped "$s" 0 '' 1
						break
					fi
					j=$((j + 1))
				done
				[[ -n $hd_body ]] && _onlooker_sh_scoped "$hd_body" 0 '' 1
				;;
			eval)
				j=$((k + 1))
				while ((j < m)); do
					joined+="${joined:+ }${words[j]}"
					j=$((j + 1))
				done
				_onlooker_sh_walk "$joined" 0 '' 1
				;;
			esac
		fi
		s=$name
		j=$((k + 1))
		while ((j < m)); do
			s+=$ONLOOKER_SH_SEP${words[j]}
			j=$((j + 1))
		done
		ONLOOKER_SH_CMDS+=("$s")
		ONLOOKER_SH_DEPTHS+=("$strdepth")
		ONLOOKER_SH_SCOPES+=("$_ONLOOKER_SH_SCOPE")
	fi

	words=()
	hd_body=''
	hd_subst=''
	redir=0
	hd=0
	hs=0
}
