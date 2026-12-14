# Matching for cue: split a Bash command into segments, make a file path
# repo-relative, and pick the lessons whose triggers match.
#
# Loaded with `jq -L <this dir> 'include "cue-match"; ...'`. The rules are the
# ones onlooker's JavaScript matcher follows, and
# plugins/cue/vectors/trigger-match.json pins both.
#
# Oniguruma notes, because they bite here: `$` also matches before a newline
# and `.` never matches one. So "to the end of the string" is `[\s\S]*\z`, an
# anchor is `\A`/`\z`, and a path with a newline is rejected outright instead
# of trusting the anchors in a trigger's regex.

# A command, cut into the segments a trigger's regex is tried against.
#   1. Remove quoted spans, scanning left to right so whichever quote opens
#      first wins: in  echo 'a "b' c  the single-quoted span holds the ".
#      Double quotes honor backslash escapes as bash does; single quotes
#      take none. One alternation does it; two passes would not.
#   2. An unmatched quote left over removes everything to the end.
#   3. Split on && || ; | and newline (longest alternative first).
#   4. Trim, drop empty segments, cut each to 512 characters.
#   5. After quote removal and before splitting, a `<<` (a heredoc) drops
#      everything from the next newline to the end of the string.
#   6. After quote removal, a `#` at the start of a word (the start of the
#      string, or after whitespace) drops everything up to, not including,
#      the end of its line. Applied before rule 5, so a `<<` inside a comment
#      opens nothing, as in bash.
# ANSI-C $'...' quoting is not handled: a known limit.
def cue_segments:
  gsub("\"(?:[^\"\\\\]|\\\\.)*\"|'[^']*'"; "")
  | sub("[\"'][\\s\\S]*\\z"; "")
  | gsub("(?<p>\\A|\\s)#[^\n]*"; .p)
  | sub("(?<h><<[^\n]*)\n[\\s\\S]*\\z"; .h)
  | [ splits("&&|\\|\\||;|\\||\n")
      | sub("\\A\\s+"; "")
      | sub("\\s+\\z"; "")
      | select(length > 0)
      | .[0:512] ];

# An absolute, resolved path made relative to $root. null when it is outside
# $root, is $root itself, or contains a newline. Cut to 512 characters.
def cue_relative($root):
  ($root | rtrimstr("/")) as $r
  | if contains("\n") then null
    elif startswith($r + "/") and length > ($r | length) + 1
    then .[($r | length) + 1:] | .[0:512]
    else null
    end;

def cue_ulid:
  type == "string" and test("\\A[0-9A-HJKMNP-TV-Z]{26}\\z");

# A trigger's regex against one subject. A regex jq cannot compile is a
# non-match, never an error that would take the hook down.
def cue_test($subject; $regex):
  try ($subject | test($regex)) catch false;

# The main program, run over armed.json. Emits at most two objects, in
# armed.json lesson order, for lessons not already in $shown. Each lesson gives
# its first trigger of $kind that matches. `path` is the repo-relative path for
# a file match and null for a command match.
def cue_pick($kind; $input; $shown):
  (.repo_root // "") as $root
  | (any(.lessons[]?; any((.triggers // [])[]?; .kind == $kind))) as $armed_kind
  # No subjects are built unless some trigger can use them: splitting a large
  # command is the one expensive step.
  | (if ($armed_kind | not) then []
     elif $kind == "file"
     then [$input | cue_relative($root)] | map(select(. != null))
     else ($input | cue_segments)
     end) as $subjects
  | limit(2;
      .lessons[]?
      | select((.id | cue_ulid) and ((.id | IN($shown[])) | not))
      | . as $lesson
      | first(
          ($lesson.triggers // [])[]
          | select(.kind == $kind and (.id | cue_ulid) and (.regex | type == "string"))
          | . as $t
          | select(any($subjects[]; cue_test(.; $t.regex)))
          | { lesson_id: $lesson.id,
              claim: $lesson.claim,
              trigger_id: $t.id,
              trigger_revision: $t.revision,
              path: (if $kind == "file" then $subjects[0] else null end) }
        )
    );
