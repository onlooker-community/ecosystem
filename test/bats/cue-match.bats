#!/usr/bin/env bats
# The cue matcher (plugins/cue/scripts/lib/cue-match.jq) against the vendored
# vectors, which onlooker also runs in JavaScript. Every property loops over
# the whole vector file and prints the names of the cases that fail, so one
# red run says which vector broke rather than that "something" did.

setup() {
  source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
  setup_test_env
  LIB="${REPO_ROOT}/plugins/cue/scripts/lib"
  VECTORS="${REPO_ROOT}/plugins/cue/vectors/trigger-match.json"
  ARMED="${BATS_TEST_TMPDIR}/armed.json"
}

# A 26-character id from the ULID alphabet, distinct per number.
ulid() { printf '01H%023d' "$1"; }

# Writes a lesson with one trigger per "kind:regex" argument.
#   lesson <n> <claim> kind:regex...
lesson_json() {
  local n="$1" claim="$2"
  shift 2
  local triggers="" t=0 spec
  for spec in "$@"; do
    t=$((t + 1))
    triggers+="${triggers:+,}{\"id\":\"$(ulid $((n * 10 + t)))\",\"revision\":$t,\"kind\":\"${spec%%:*}\",\"regex\":\"${spec#*:}\"}"
  done
  printf '{"id":"%s","claim":"%s","triggers":[%s]}' "$(ulid "$n")" "$claim" "$triggers"
}

write_armed() {
  local joined="" l
  for l in "$@"; do joined+="${joined:+,}${l}"; done
  printf '{"armed_version":1,"repo_root":"/repo","lessons":[%s]}\n' "$joined" >"$ARMED"
}

# cue_pick <kind> <input> <shown-json>
pick() {
  jq -L "$LIB" -n -c --slurpfile armed "$ARMED" --arg kind "$1" --arg input "$2" --argjson shown "${3:-[]}" \
    'include "cue-match"; $armed[0] | cue_pick($kind; $input; $shown)'
}

@test "the vendored vector file has cases of both kinds" {
  run jq -r '[.cases[].kind] | unique | join(",")' "$VECTORS"
  [ "$status" -eq 0 ]
  [ "$output" = "command,file" ]
}

@test "splits every command vector into its expected segments" {
  run jq -L "$LIB" -r '
    include "cue-match";
    .cases[] | select(.kind == "command")
    | select((.command | cue_segments) != .segments) | .name' "$VECTORS"
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "segments differ for: $output" >&2; return 1; }
}

@test "jq agrees with every vector's match" {
  run jq -L "$LIB" -r '
    include "cue-match";
    .cases[]
    | . as $c
    | (if .kind == "file"
       then (.path | test($c.regex))
       else any(.command | cue_segments[]; test($c.regex))
       end) as $got
    | select($got != .matches) | .name' "$VECTORS"
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "match differs for: $output" >&2; return 1; }
}

@test "the first quote to open wins, so a double quote inside single quotes is text" {
  run jq -L "$LIB" -c -n 'include "cue-match"; "echo '"'"'a \"b'"'"' c \"d\"; pnpm test" | cue_segments'
  [ "$status" -eq 0 ]
  [ "$output" = '["echo  c","pnpm test"]' ]
}

@test "a segment longer than 512 characters is cut before matching" {
  # 600 characters of padding, so the word after it sits beyond the cut.
  run jq -L "$LIB" -n -r '
    include "cue-match";
    ("a" * 600 + " pnpm test") | cue_segments
    | [length, (.[0] | length), any(.[]; test("pnpm test"))] | @csv'
  [ "$status" -eq 0 ]
  [ "$output" = "1,512,false" ]
}

@test "cue_relative rejects a path outside the root, the root itself, and a path with a newline" {
  run jq -L "$LIB" -n -c '
    include "cue-match";
    ["/repo/src/a.ts", "/repo/a.ts", "/elsewhere/a.ts", "/repo", "/repo/", "/repository/a.ts", "/repo/a\nb.ts"]
    | map(cue_relative("/repo"))'
  [ "$status" -eq 0 ]
  [ "$output" = '["src/a.ts","a.ts",null,null,null,null,null]' ]
}

@test "cue_relative cuts a long path to 512 characters" {
  run jq -L "$LIB" -n -r '
    include "cue-match";
    ("/repo/" + ("d" * 700)) | cue_relative("/repo") | length'
  [ "$status" -eq 0 ]
  [ "$output" = "512" ]
}

@test "cue_pick returns at most two lessons" {
  write_armed \
    "$(lesson_json 1 one 'file:^src/.*\\.ts$')" \
    "$(lesson_json 2 two 'file:^src/.*\\.ts$')" \
    "$(lesson_json 3 three 'file:^src/.*\\.ts$')"
  run pick file /repo/src/a.ts
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" = "2" ]
  [ "$(printf '%s\n' "$output" | jq -r '.claim' | paste -sd, -)" = "one,two" ]
}

@test "cue_pick emits the documented object, with a repo-relative path for a file match" {
  write_armed "$(lesson_json 1 one 'file:^src/.*\\.ts$')"
  run pick file /repo/src/a.ts
  [ "$status" -eq 0 ]
  [ "$output" = "{\"lesson_id\":\"$(ulid 1)\",\"claim\":\"one\",\"trigger_id\":\"$(ulid 11)\",\"trigger_revision\":1,\"path\":\"src/a.ts\"}" ]
}

@test "cue_pick gives a null path for a command match" {
  write_armed "$(lesson_json 1 one 'command:^pnpm\\s+test(?:\\s|$)')"
  run pick command 'cd x && pnpm test'
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | jq -c '.path')" = "null" ]
  [ "$(printf '%s' "$output" | jq -r '.lesson_id')" = "$(ulid 1)" ]
}

@test "cue_pick matches nothing for a file outside the repo root" {
  write_armed "$(lesson_json 1 one 'file:.*')"
  run pick file /elsewhere/a.ts
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "cue_pick skips a shown lesson and takes the next" {
  write_armed \
    "$(lesson_json 1 one 'file:^src/.*\\.ts$')" \
    "$(lesson_json 2 two 'file:^src/.*\\.ts$')" \
    "$(lesson_json 3 three 'file:^src/.*\\.ts$')"
  run pick file /repo/src/a.ts "[\"$(ulid 1)\"]"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | jq -r '.claim' | paste -sd, -)" = "two,three" ]
}

@test "cue_pick drops a lesson whose id is not a ULID" {
  local bad
  bad=$(lesson_json 1 bad 'file:.*' | jq -c '.id = "../../etc"')
  write_armed "$bad" "$(lesson_json 2 two 'file:.*')"
  run pick file /repo/src/a.ts
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | jq -r '.claim')" = "two" ]
}

@test "cue_pick drops a trigger whose id is not a ULID" {
  local bad
  bad=$(lesson_json 1 bad 'file:.*' | jq -c '.triggers[0].id = "nope"')
  write_armed "$bad" "$(lesson_json 2 two 'file:.*')"
  run pick file /repo/src/a.ts
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | jq -r '.claim')" = "two" ]
}

@test "cue_pick ignores triggers of the other kind" {
  write_armed "$(lesson_json 1 one 'command:.*')" "$(lesson_json 2 two 'file:.*')"
  run pick file /repo/src/a.ts
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | jq -r '.claim')" = "two" ]
}

@test "cue_pick splits no command when no lesson has a command trigger" {
  # Splitting 100 KB takes about 3 s (jq's global regexes are quadratic), so a
  # session armed with file triggers only must never pay it on a Bash call.
  write_armed "$(lesson_json 1 one 'file:.*')"
  big="$(yes 'echo hello world; ls -la | grep foo && true' | head -c 100000)"
  start="$(jq -n 'now * 1000 | floor')"
  run pick command "$big"
  elapsed=$(($(jq -n 'now * 1000 | floor') - start))
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$elapsed" -lt 500 ]
}

@test "cue_pick takes only the first matching trigger of a lesson" {
  write_armed "$(lesson_json 1 one 'file:^src/' 'file:\\.ts$')"
  run pick file /repo/src/a.ts
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" = "1" ]
  [ "$(printf '%s' "$output" | jq -r '.trigger_id')" = "$(ulid 11)" ]
}

# cue_rematch <kind> <input> <open-json>: the open lessons this call matches
# again (ONL-383), one id per line.
rematch() {
  jq -L "$LIB" -n -r --slurpfile armed "$ARMED" --arg kind "$1" --arg input "$2" --argjson open "${3:-[]}" \
    'include "cue-match"; $armed[0] | cue_rematch($kind; $input; $open)'
}

@test "cue_rematch agrees with cue_pick and with every vector's match" {
  # Each vector as a one-lesson playbook: a rematch of the open lesson must be
  # exactly a call that would have shown it, had it not been shown yet.
  run jq -L "$LIB" -r '
    include "cue-match";
    .cases[]
    | . as $c
    | { repo_root: "/repo",
        lessons: [{ id: "01H00000000000000000000001", claim: "c",
                    triggers: [{ id: "01H00000000000000000000011", revision: 1,
                                 kind: $c.kind, regex: $c.regex }] }] } as $a
    | (if $c.kind == "file" then "/repo/" + $c.path else $c.command end) as $input
    | ([$a | cue_pick($c.kind; $input; [])] | length > 0) as $picked
    | ([$a | cue_rematch($c.kind; $input; ["01H00000000000000000000001"])] | length > 0) as $rematched
    | select($picked != $rematched or $rematched != $c.matches) | .name' "$VECTORS"
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "rematch differs for: $output" >&2; return 1; }
}

@test "cue_rematch matches an open lesson through any of its triggers" {
  write_armed "$(lesson_json 1 one 'file:^src/' 'command:\\bpnpm test\\b')"
  run rematch command "cd x && pnpm test" "[\"$(ulid 1)\"]"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ulid 1)" ]
}

@test "cue_rematch returns every open lesson that matches, with no limit" {
  write_armed "$(lesson_json 1 one 'file:^src/')" "$(lesson_json 2 two 'file:\\.ts$')" "$(lesson_json 3 three 'file:^src/a')"
  run rematch file /repo/src/a.ts "[\"$(ulid 1)\",\"$(ulid 2)\",\"$(ulid 3)\"]"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n%s\n%s' "$(ulid 1)" "$(ulid 2)" "$(ulid 3)")" ]
}

@test "cue_rematch ignores a matching lesson whose window is not open" {
  write_armed "$(lesson_json 1 one 'file:^src/')" "$(lesson_json 2 two 'file:^src/')"
  run rematch file /repo/src/a.ts "[\"$(ulid 2)\"]"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ulid 2)" ]
}

@test "cue_rematch ignores triggers of the other kind, and a quoted command" {
  write_armed "$(lesson_json 1 one 'command:\\bpnpm test\\b')"
  run rematch file "/repo/pnpm test" "[\"$(ulid 1)\"]"
  [ "$status" -eq 0 ] || return 1
  [ -z "$output" ] || return 1
  run rematch command 'echo "pnpm test"' "[\"$(ulid 1)\"]"
  [ "$status" -eq 0 ] || return 1
  [ -z "$output" ]
}

@test "cue_rematch with no open window builds no subjects and returns nothing" {
  write_armed "$(lesson_json 1 one 'command:\\bpnpm test\\b')"
  run rematch command "pnpm test" "[]"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
