#!/usr/bin/env bats

# How customs' destructive gate reads a Bash command line (customs destructive
# spec, "Reading the command line"). Patterns apply to one simple command at a
# time, so a separator can never join two commands into one match (ONL-362).

# Command lines are written in single quotes so `$` and backticks reach the
# parser unexpanded, which is the point.
# shellcheck disable=SC2016

bats_require_minimum_version 1.5.0

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env
	source "${REPO_ROOT}/plugins/customs/scripts/lib/customs-destructive.sh"
}

# No `local IFS=$'\n'` here: bash 3.2 joins the elements of a quoted
# "${a[@]//x/y}" into one word whenever IFS is not the default.
_cmds() {
	customs_destructive_parse "$1"
	printf '%s\n' "${CUSTOMS_DX_CMDS[@]//$CUSTOMS_DX_SEP/ }"
}

# The first word of the only command the line holds.
_only_word() {
	customs_destructive_parse "$1"
	[ "${#CUSTOMS_DX_CMDS[@]}" -eq 1 ] || return 1
	printf '%s\n' "${CUSTOMS_DX_CMDS[0]%%"$CUSTOMS_DX_SEP"*}"
}

@test "separators split a line into simple commands" {
	run _cmds "echo hi; rm -rf ../x"
	[ "$status" -eq 0 ]
	[ "$output" = $'echo hi\nrm -rf ../x' ]
}

@test "every separator ends a command" {
	run _cmds "a && b || c | d & e"
	[ "$output" = $'a\nb\nc\nd\ne' ]
}

@test "a newline ends a command" {
	run _cmds $'echo hi\nrm -rf x'
	[ "$output" = $'echo hi\nrm -rf x' ]
}

@test "the ONL-362 shape stays two commands and does not pass the prefilter" {
	run _cmds "ls -r; grep -f pats file"
	[ "$output" = $'ls -r\ngrep -f pats file' ]
	run ! customs_destructive_maybe "ls -r; grep -f pats file"
}

@test "a quoted separator stays inside its word" {
	customs_destructive_parse 'git commit -m "fix; rm -rf /"'
	[ "${#CUSTOMS_DX_CMDS[@]}" -eq 1 ] || return 1
	[ "${CUSTOMS_DX_CMDS[0]}" = "git${CUSTOMS_DX_SEP}commit${CUSTOMS_DX_SEP}-m${CUSTOMS_DX_SEP}fix; rm -rf /" ]
}

@test "a single-quoted && is one command" {
	run _cmds "echo 'a && git push -f origin main'"
	[ "$output" = "echo a && git push -f origin main" ]
}

@test "wrappers, assignments, a backslash and a directory prefix fall away" {
	run _only_word "sudo -u root rm -rf /"
	[ "$output" = rm ] || return 1
	run _only_word '\rm -rf ~'
	[ "$output" = rm ] || return 1
	run _only_word "/bin/rm -rf /"
	[ "$output" = rm ] || return 1
	run _only_word "FOO=1 env -i BAR=2 nohup rm -rf x"
	[ "$output" = rm ] || return 1
	run _only_word "command builtin exec time sudo -E -g wheel -- rm x"
	[ "$output" = rm ]
}

@test "the wrapped command keeps its arguments" {
	run _cmds "sudo -u root rm -rf /"
	[ "$output" = "rm -rf /" ]
}

@test "a bash -c string is split, and its commands come first" {
	run _cmds "bash -c 'rm -rf ~'"
	[ "$output" = $'rm -rf ~\nbash -c rm -rf ~' ]
}

@test "sh -c, zsh -c, combined flags and eval are looked inside" {
	run _cmds "sh -c 'ls; rm -rf x'"
	[ "$output" = $'ls\nrm -rf x\nsh -c ls; rm -rf x' ] || return 1
	run _cmds "zsh -lc 'git push -f'"
	[ "${lines[0]}" = "git push -f" ] || return 1
	run _cmds "eval rm -rf '\$X'"
	[ "$output" = $'rm -rf $X\neval rm -rf $X' ]
}

@test "code passed as a string is read one level deep" {
	run _cmds "bash -c \"bash -c 'rm -rf x'\""
	[ "$output" = $'bash -c rm -rf x\nbash -c bash -c \'rm -rf x\'' ]
}

@test "command substitution runs before the command that holds it" {
	run _cmds 'echo $(rm -rf /tmp/a)'
	[ "$output" = $'rm -rf /tmp/a\necho $(rm -rf /tmp/a)' ]
}

@test "backticks run before the command that holds them" {
	run _cmds 'echo `git push -f`'
	[ "$output" = $'git push -f\necho `git push -f`' ]
}

@test "command substitution inside double quotes is read too" {
	run _cmds 'echo "$(rm -rf x; ls)"'
	[ "$output" = $'rm -rf x\nls\necho $(rm -rf x; ls)' ]
}

@test "a subshell's commands come out in order" {
	run _cmds "(cd / && rm -rf tmp)"
	[ "$output" = $'cd /\nrm -rf tmp' ]
}

@test "an unbalanced ) is a separator" {
	run _cmds "echo a) rm -rf x"
	[ "$output" = $'echo a\nrm -rf x' ]
}

@test "a heredoc body is text, not commands" {
	run _cmds $'cat <<\'EOF\'\nrm -rf /\nEOF'
	[ "$output" = cat ] || return 1
	run _cmds $'cat <<-EOF > notes\n\trm -rf /\n\tEOF\nls'
	[ "$output" = $'cat\nls' ]
}

@test "a heredoc fed to a shell is read as a script" {
	run _cmds $'bash <<\'EOF\'\nrm -rf /\nEOF'
	[ "$output" = $'rm -rf /\nbash' ] || return 1
	run _cmds $'bash <<EOF | tee log\ngit push -f\nEOF\nls'
	[ "$output" = $'git push -f\nbash\ntee log\nls' ]
}

@test "an unquoted heredoc delimiter still runs the body's substitutions" {
	run _cmds $'cat <<EOF > f\n$(rm -rf /)\nEOF'
	[ "$output" = $'rm -rf /\ncat' ] || return 1
	run _cmds $'cat <<EOF\n"`git push -f`" \\$(not this)\nEOF\nls'
	[ "$output" = $'git push -f\ncat\nls' ]
}

@test "a quoted heredoc delimiter keeps the body as text" {
	run _cmds $'cat <<\'EOF\'\n$(rm -rf /)\nEOF'
	[ "$output" = cat ] || return 1
	run _cmds $'cat <<"EOF"\n$(rm -rf /)\nEOF'
	[ "$output" = cat ] || return 1
	run _cmds $'cat <<\\EOF\n$(rm -rf /)\nEOF'
	[ "$output" = cat ] || return 1
	run _cmds $'cat <<E\'O\'F\n`rm -rf /`\nEOF'
	[ "$output" = cat ]
}

@test "an escaped quote inside \$'…' does not end it" {
	run _cmds "echo \$'it\\'s'; rm -rf x"
	[ "$output" = $'echo it\'s\nrm -rf x' ] || return 1
	run _cmds "echo \$'a\\\\'; rm -rf x"
	[ "${lines[1]}" = "rm -rf x" ]
}

@test "a heredoc line with \$'…' or a comment still finds its body" {
	run _cmds $'cat <<EOF $\'it\\\'s\'\nrm -rf /\nEOF\nls'
	[ "$output" = $'cat it\'s\nls' ] || return 1
	run _cmds $'cat <<EOF # don\'t\nrm -rf /\nEOF\nls'
	[ "$output" = $'cat\nls' ]
}

@test "an unterminated quote makes the rest of the text one word" {
	run _cmds "rm -rf 'build"
	[ "$status" -eq 0 ] || return 1
	[ "$output" = "rm -rf build" ] || return 1
	run _cmds 'echo "a; rm -rf x'
	[ "$output" = "echo a; rm -rf x" ]
}

@test "dollar signs, tildes and backslash escapes" {
	customs_destructive_parse 'rm -rf "$HOME"/x ~/y a\ b'
	[ "${CUSTOMS_DX_CMDS[0]}" = "rm${CUSTOMS_DX_SEP}-rf${CUSTOMS_DX_SEP}\$HOME/x${CUSTOMS_DX_SEP}~/y${CUSTOMS_DX_SEP}a b" ]
}

@test "redirections are not words, and 2>&1 does not split the command" {
	run _cmds "rm -rf x 2>&1 | tee log"
	[ "$output" = $'rm -rf x\ntee log' ] || return 1
	run _cmds "git push -f >/dev/null 2>/dev/null &> out"
	[ "$output" = "git push -f" ]
}

@test "a comment is not a command" {
	run _cmds $'echo hi # rm -rf /\nls'
	[ "$output" = $'echo hi\nls' ]
}

@test "shell keywords before a command fall away" {
	run _cmds 'for d in a b; do rm -rf "$d"; done'
	[ "${lines[1]}" = 'rm -rf $d' ] || return 1
	run _cmds "if git push -f; then { rm -rf x; }; fi"
	[ "${lines[0]}" = "git push -f" ] || return 1
	[ "${lines[1]}" = "rm -rf x" ]
}

@test "each parse starts from an empty list" {
	customs_destructive_parse "a; b"
	customs_destructive_parse ""
	[ "${#CUSTOMS_DX_CMDS[@]}" -eq 0 ]
}

@test "parsing works under set -u and starts no subprocess" {
	run bash -c 'set -u; source "$1"; PATH=/nonexistent
		customs_destructive_parse "(echo \$(rm -rf x)) | bash -c \"ls\"" || exit 1
		customs_destructive_parse "" || exit 1
		customs_destructive_maybe "rm x" || exit 1
		printf "%s\n" "${#CUSTOMS_DX_CMDS[@]}"' _ \
		"${REPO_ROOT}/plugins/customs/scripts/lib/customs-destructive.sh"
	[ "$status" -eq 0 ] || return 1
	[ "$output" = 0 ]
}

@test "the prefilter finds rm and git as words" {
	customs_destructive_maybe "rm -rf x"
	customs_destructive_maybe "x;git push"
	customs_destructive_maybe "/bin/rm"
	customs_destructive_maybe '\rm -rf ~'
	customs_destructive_maybe "echo \$(git push)"
	customs_destructive_maybe "bash -c 'rm -rf x'"
}

@test "the prefilter ignores rm and git inside other words" {
	run ! customs_destructive_maybe "grep -rf"
	run ! customs_destructive_maybe "form"
	run ! customs_destructive_maybe "digit"
	run ! customs_destructive_maybe "ls -la"
	run ! customs_destructive_maybe "github"
}

@test "the prefilter finds rm next to a redirection or a brace" {
	customs_destructive_maybe "rm>/dev/null -rf x"
	customs_destructive_maybe "x<rm"
	customs_destructive_maybe "{rm"
	customs_destructive_maybe "{ rm -rf x; }"
}

@test "a redirection glued to rm is not part of the command word" {
	run _cmds "rm>/dev/null -rf x"
	[ "$output" = "rm -rf x" ]
}

# CUSTOMS_DX_SCOPES names the shell each command runs in: 0 is the line's own,
# and each ( ), $( ), backtick, <( ) and -c or heredoc script opens a child,
# written as its parent's path, a slash and a fresh number. A substitution
# standing alone is itself a command, of the scope that holds it.
@test "every command records the scope it runs in" {
	customs_destructive_parse 'a; (b; $(c)); `d`; e'
	[ "${#CUSTOMS_DX_SCOPES[@]}" -eq "${#CUSTOMS_DX_CMDS[@]}" ] || return 1
	# a, b, c, $(c), d, `d`, e
	[ "${CUSTOMS_DX_SCOPES[*]}" = "0 0/1 0/1/2 0/1 0/3 0 0" ]
}

@test "-c strings and heredocs fed to a shell open a scope; { } and eval do not" {
	customs_destructive_parse "sh -c 'a' <(b); { c; }; eval d"
	[ "${CUSTOMS_DX_SCOPES[*]}" = "0/1 0/2 0 0 0 0" ] || return 1
	customs_destructive_parse $'bash <<EOF\na\nEOF'
	[ "${CUSTOMS_DX_SCOPES[*]}" = "0/1 0" ]
}
