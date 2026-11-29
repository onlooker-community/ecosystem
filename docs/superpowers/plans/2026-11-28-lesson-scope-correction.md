# Lesson Scope Correction Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the lesson jury judge scope the way ADR-005 D8 says, give both juries one prompt, and let a person drop a wrong stack entry at nominate.

**Architecture:** Three changes in the librarian plugin.
- The `scope_accuracy` text in `config.json` changes.
- The judge prompt builder moves into `librarian-lesson-rubric.sh`, which the skill already sources, and is exposed as `librarian_cli lessons judge-prompt <id>`. SKILL.md's judge walk then hands judges that text verbatim.
- `librarian_lesson_nominate` takes an eighth argument, the JSON array of entries to drop, which the CLI fills from repeated `--drop` flags.

**Tech Stack:** bash (3.2-compatible), jq, bats.

Spec: `docs/superpowers/specs/2026-11-28-lesson-scope-correction-design.md`

## Global Constraints

- Every path below is relative to the worktree, `/Users/meaganwaller/src/github.com/onlooker-community/ecosystem-onl316`. Run commands from there. Never use `git -C`.
- Run one bats file with `scripts/test/run-bats.sh test/bats/<file>.bats`, not bare `bats` and not `npm run test:bats -- <file>`.
- In bats, any `[[ ]]`, `(( ))` or `!` assertion that isn't a test's last line needs `|| return 1`.
- Code must stay bash 3.2-compatible: no namerefs, no `declare -A`, no `${var,,}`.
- Commits go through `/git-workflow:commit`. A subagent without that skill uses `<type>(librarian): <subject> :emoji:` with a why-focused body ending `Refs ONL-316`, in American English.
- The new `scope_accuracy` description, verbatim: `Does the claim stay within what applies_to, observed_on and the cited evidence show? A versioned range is derived by a fixed rule from the version observed, so a range narrower than the claim could hold is expected and is not a defect. Score low when the claim depends on behavior outside its range or its evidence, or when the stack names a tool the claim does not depend on. For a version_independent scope, judge whether it is TRUE that the lesson holds regardless of version.`
- Weights and `min_pass` floors don't change.
- The prompt builder's body doesn't change in Task 2. Only its name and file change.

---

### Task 1: D8 `scope_accuracy` wording

**Files:**
- Modify: `plugins/librarian/config.json`, lines 56, 82 and 114 (the three `scope_accuracy` descriptions)
- Test: `test/bats/librarian-lesson-judge.bats`

**Interfaces:**
- Consumes: nothing.
- Produces: the new description in all three rubrics (`lesson-promotion`, `lesson-promotion-public`, `lesson-promotion-public-auto`).

- [ ] **Step 1: Write the failing test.** Add it after the test `disclosure is defined as a leak check, not as acknowledging caveats` in `test/bats/librarian-lesson-judge.bats`:

```bash
@test "scope_accuracy says a narrow derived range is not a defect (ADR-005 D8)" {
	# A D4 range is derived from the one version observed, so it is narrower
	# than most claims hold. Asking for "neither broader nor narrower" failed
	# every such lesson on scope. The test that a criterion means the same thing
	# in every rubric keeps the other two copies identical to this one.
	local d
	d=$(librarian_lesson_rubric_get lesson-promotion-public \
		| jq -r '.criteria[] | select(.name == "scope_accuracy") | .description')
	[[ "$d" == *"observed_on"* ]] || return 1
	[[ "$d" == *"is not a defect"* ]] || return 1
	[[ "$d" == *"a tool the claim does not depend on"* ]] || return 1
	[[ "$d" != *"narrower than the lesson holds"* ]]
}
```

- [ ] **Step 2: Run it and confirm it fails.**

Run: `scripts/test/run-bats.sh test/bats/librarian-lesson-judge.bats`
Expected: the new test FAILS; every other test passes.

- [ ] **Step 3: Replace the description.** In `plugins/librarian/config.json`, replace each of the three occurrences of

```
Does applies_to bound the claim correctly, neither broader than the evidence supports nor narrower than the lesson holds? For a version_independent scope, judge whether it is TRUE that the lesson holds regardless of version.
```

with the description in Global Constraints. Use the Edit tool with `replace_all: true`. Then check:

Run: `grep -c "is not a defect" plugins/librarian/config.json && jq empty plugins/librarian/config.json`
Expected: `3`, and no jq error.

- [ ] **Step 4: Run the rubric and prompt suites.**

Run: `scripts/test/run-bats.sh test/bats/librarian-lesson-judge.bats && scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats`
Expected: all pass. That includes `a criterion name means the same thing in every lesson rubric` and `the judge prompt defines every criterion`.

- [ ] **Step 5: Commit.** Commit `plugins/librarian/config.json` and `test/bats/librarian-lesson-judge.bats` with a message like `fix(librarian): stop judging a derived range as too narrow :straight_ruler:`.

---

### Task 2: Move the judge prompt builder into the rubric lib

This is a pure move and rename, with no behavior change. The skill's Setup sources `librarian-lesson-rubric.sh` but not `librarian-lesson-auto.sh`, so the attended path can only reach the builder from the rubric lib.

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-auto.sh`. Remove the comment block starting `# Build the judge prompt for one candidate against one rubric.` and the whole `librarian_lesson_auto_judge_prompt()` function (about lines 404–463). Update the call in `librarian_lesson_auto_judge_one` and the mention in the turns comment (about line 357).
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-rubric.sh`. Append the comment block and function, renamed. Add it to the `# Exposes:` header. Update the mention in the `librarian_lesson_rubric_render_criteria` comment (line 81).
- Modify: `plugins/librarian/scripts/measure-lesson-transform.sh` (lines 28 and 327) and `plugins/librarian/scripts/rejudge-lesson-baseline.sh` (line 91), to the new name.
- Test: `test/bats/librarian-lesson-auto.bats`, where every `librarian_lesson_auto_judge_prompt` becomes `librarian_lesson_judge_prompt`.

**Interfaces:**
- Produces: `librarian_lesson_judge_prompt <candidate_json> <rubric_json>`, defined in `librarian-lesson-rubric.sh`. It prints the prompt, or nothing if either argument is empty. Its body is byte-identical to the old `librarian_lesson_auto_judge_prompt`.

- [ ] **Step 1: Rename in the tests first.**

Run: `sed -i '' 's/librarian_lesson_auto_judge_prompt/librarian_lesson_judge_prompt/g' test/bats/librarian-lesson-auto.bats && grep -c librarian_lesson_judge_prompt test/bats/librarian-lesson-auto.bats`
Expected: `13`.

- [ ] **Step 2: Run them and confirm they fail.**

Run: `scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats`
Expected: the judge prompt tests fail with `librarian_lesson_judge_prompt: command not found`.

- [ ] **Step 3: Move the function.**
  - Cut the comment block and function from `librarian-lesson-auto.sh` and append them to the end of `librarian-lesson-rubric.sh`.
  - Rename the function line to `librarian_lesson_judge_prompt() {` and its `# Usage:` line to `# Usage: librarian_lesson_judge_prompt <candidate_json> <rubric_json>`.
  - In the moved comment, change `Extracted from librarian_lesson_auto_judge_one so the measurement harness` to `Shared by librarian_lesson_auto_judge_one, the attended walk (librarian_cli lessons judge-prompt) and the measurement harness`. Change `(scripts/measure-lesson-transform.sh) scores candidates against the SAME text` to `(scripts/measure-lesson-transform.sh), so every one of them scores candidates against the SAME text`. Leave the rest of the comment as it is.
  - Add `#   librarian_lesson_judge_prompt <candidate_json> <rubric_json>` to the rubric lib's `# Exposes:` list.
  - In `librarian_lesson_auto_judge_one`, change `prompt=$(librarian_lesson_auto_judge_prompt "$candidate" "$rubric")` to `prompt=$(librarian_lesson_judge_prompt "$candidate" "$rubric")`.
  - Change the remaining mentions in comments to the new name:

```bash
grep -rln librarian_lesson_auto_judge_prompt plugins/librarian/scripts \
  | xargs sed -i '' 's/librarian_lesson_auto_judge_prompt/librarian_lesson_judge_prompt/g'
grep -rn librarian_lesson_auto_judge_prompt plugins test || echo "none left"
```

Expected: `none left`. Hits under `plugins/librarian/docs/measurements/` are recorded data: leave them alone if the grep shows any.

`librarian_lesson_judge_prompt` calls `librarian_lesson_rubric_render_criteria`, which lives in the same file now. Both measurement scripts already source `librarian-lesson-rubric.sh`. Their `JUDGE_SHA` hashes both files, so the moved code stays covered.

- [ ] **Step 4: Run the suites.**

Run: `scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats && scripts/test/run-bats.sh test/bats/librarian-measure-lesson-transform.bats && scripts/test/run-bats.sh test/bats/librarian-rejudge-lesson-baseline.bats && npm run test:shellcheck`
Expected: all pass. This includes `auto_judge_one dispatches exactly the prompt the builder returns`.

- [ ] **Step 5: Commit.** Commit the four scripts and the bats file with a message like `refactor(librarian): move the judge prompt beside the rubric it renders :package:`.

---

### Task 3: `lessons judge-prompt <id>`, and the attended walk uses it

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-cli.sh`. Extract `_librarian_cli_lesson_rubric` from `librarian_cli_lessons_rubric` (about line 1156), add `librarian_cli_lessons_judge_prompt`, and add `judge-prompt` to `librarian_cli_lessons`'s dispatch.
- Modify: `plugins/librarian/skills/librarian/SKILL.md`, the `lessons judge` step 3 (about lines 132–152).
- Test: `test/bats/librarian-cli-attended-judge.bats` and `test/bats/librarian-lesson-auto.bats`.

**Interfaces:**
- Consumes: `librarian_lesson_judge_prompt <candidate_json> <rubric_json>` from Task 2.
- Produces:
  - `_librarian_cli_lesson_rubric <lesson_id|org|public> [cwd]`. On success it prints the rubric JSON and returns 0. On failure it prints a one-line reason on stdout and returns 1.
  - `librarian_cli_lessons_judge_prompt <lesson_id> [cwd]`, reached as `librarian_cli lessons judge-prompt <id>`. It prints the prompt, or a reason and returns 1.

- [ ] **Step 1: Write the failing tests.** Add these after the test `lessons rubric <id> refuses a lesson that does not exist` in `test/bats/librarian-cli-attended-judge.bats`:

```bash
@test "lessons judge-prompt <id> carries the candidate and the rubric lessons rubric <id> renders" {
	# Run through the skill's own setup block, so this also proves the skill
	# sources the lib the prompt builder lives in.
	_seed_confirmed "jp01" "org" "model"
	run _cli lessons judge-prompt "jp01"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"claim: Prefer jq -c for compact output"* ]] || return 1
	[[ "$output" == *"Do NOT use any tools"* ]] || return 1
	[[ "$output" == *"- disclosure ("* ]] || return 1
	[[ "$output" == *"$(_cli lessons rubric "jp01")"* ]]
}

@test "lessons judge-prompt <id> gives a human-asserted org lesson the org rubric" {
	_seed_confirmed "jp02" "org" "human"
	run _cli lessons judge-prompt "jp02"
	[ "$status" -eq 0 ] || return 1
	[[ "$output" == *"- grounding ("* ]] || return 1
	[[ "$output" != *"- disclosure ("* ]]
}

@test "lessons judge-prompt refuses a private lesson, an unknown id and a visibility" {
	_seed_confirmed "jp03" "private"
	run _cli lessons judge-prompt "jp03"
	[ "$status" -ne 0 ] || return 1
	[[ "$output" == *"no jury"* ]] || return 1
	run _cli lessons judge-prompt "nosuch02"
	[ "$status" -ne 0 ] || return 1
	[[ "$output" == *"nosuch02"* ]] || return 1
	run _cli lessons judge-prompt org
	[ "$status" -ne 0 ] || return 1
	[[ "$output" == *"lesson id"* ]] || return 1
	run _cli lessons judge-prompt
	[ "$status" -ne 0 ] || return 1
	[[ "$output" == *"usage:"* ]]
}
```

Replace the body of the test `the walk asks for each lesson's rubric by id, not by visibility` with:

```bash
	# Asking by visibility always resolves the human rubric, which is the
	# wrong one for a model-asserted lesson; and a prompt built by hand left
	# out observed_on, so judges failed every narrow D4 range on scope.
	local skill="${PLUGIN_ROOT}/skills/librarian/SKILL.md"
	grep -q 'librarian_cli lessons judge-prompt <id>' "$skill" || return 1
	! grep -q 'librarian_cli lessons rubric <org|public>' "$skill"
```

Add this after the test `auto_judge_one dispatches exactly the prompt the builder returns` in `test/bats/librarian-lesson-auto.bats`:

```bash
@test "lessons judge-prompt <id> prints exactly what auto_judge_one dispatches" {
	# The attended walk hands its judges this command's output; the
	# unattended jury is dispatched by auto_judge_one. One text, two juries.
	_auto_setup
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/librarian-emit.sh"
	# shellcheck disable=SC1091
	source "${PLUGIN_ROOT}/scripts/lib/librarian-cli.sh"
	id=$(_seed_pending_unscoped)
	librarian_lesson_confirm "$PROJECT_KEY" "$id" public "holds regardless" model

	# Before the jury runs: recording a verdict moves the lesson on.
	librarian_cli_lessons_judge_prompt "$id" "$PROJECT_REPO" > "${BATS_TEST_TMPDIR}/attended-prompt.txt" || return 1

	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	cat > "${STUB_BIN}/claude" <<'STUB'
#!/usr/bin/env bash
cat > "${BATS_TEST_TMPDIR}/dispatched-prompt.txt"
printf '%s' '{"score":0.9,"passed":true,"judge_type":"standard","feedback_summary":"f","criterion_scores":{"grounding":0.9,"scope_accuracy":0.9,"generality":0.9,"disclosure":0.95}}'
STUB
	chmod +x "${STUB_BIN}/claude"
	export PATH="${STUB_BIN}:${PATH}"

	librarian_lesson_auto_judge_one "$PROJECT_KEY" "$id" >/dev/null

	[ -f "${BATS_TEST_TMPDIR}/dispatched-prompt.txt" ] || return 1
	# The CLI ends its output with a newline; the dispatch pipes it without one.
	diff <(printf '%s' "$(cat "${BATS_TEST_TMPDIR}/attended-prompt.txt")") "${BATS_TEST_TMPDIR}/dispatched-prompt.txt"
}
```

- [ ] **Step 2: Run them and confirm they fail.**

Run: `scripts/test/run-bats.sh test/bats/librarian-cli-attended-judge.bats; scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats`
Expected: the new tests and the edited `the walk asks…` test fail with `unknown lessons action: judge-prompt`, or `librarian_cli_lessons_judge_prompt: command not found`, or the grep failing.

- [ ] **Step 3: Implement the CLI.** In `librarian-cli.sh`, replace the whole `librarian_cli_lessons_rubric()` function with:

```bash
# The rubric a lesson's verdict will be recorded against, as JSON, or a
# one-line reason it has none (and exit 1). `lessons rubric` and `lessons
# judge-prompt` both resolve through here, so the criteria a judge is shown
# and the ones the recorder checks cannot come from two resolutions.
#
# Usage: _librarian_cli_lesson_rubric <lesson_id|org|public> [cwd]
_librarian_cli_lesson_rubric() {
	local target="${1:-}"
	local cwd="${2:-}"

	local visibility asserted_by="human"
	case "$target" in
		private | org | public) visibility="$target" ;;
		*)
			local key path
			_librarian_cli_project_key key "$cwd"
			[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
			path="$(librarian_lessons_dir "$key")/proposals/${target}.json"
			[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$target"; return 1; }
			visibility=$(jq -r '.visibility // ""' "$path" 2>/dev/null)
			asserted_by=$(jq -r '.asserted_by // "human"' "$path" 2>/dev/null)
			[[ -z "$asserted_by" || "$asserted_by" == "null" ]] && asserted_by="human"
			;;
	esac

	if [[ "$visibility" == "private" ]]; then
		printf 'private lessons run no jury, so there is no rubric to hand a judge.\n'
		return 1
	fi

	local rubric_id
	rubric_id=$(librarian_lesson_rubric_id_for_visibility "$visibility" "$asserted_by") || {
		printf 'Lesson %s has an unrecognized visibility: %s\n' "$target" "$visibility"
		return 1
	}
	librarian_lesson_rubric_get "$rubric_id" || {
		printf 'rubric %s is not defined in config.\n' "$rubric_id"
		return 1
	}
}

librarian_cli_lessons_rubric() {
	local target="${1:-}"
	local cwd="${2:-}"
	[[ -z "$target" ]] && { printf 'usage: librarian_cli lessons rubric <lesson_id|org|public>\n'; return 1; }

	local rubric
	rubric=$(_librarian_cli_lesson_rubric "$target" "$cwd") || { printf '%s\n' "$rubric"; return 1; }
	librarian_lesson_rubric_render_criteria "$rubric"
}

# The whole prompt a judge is handed for one lesson: the same text the
# unattended jury is dispatched with (librarian_lesson_judge_prompt), so the
# attended walk's judges also see observed_on, unresolved and what the scope
# kind means. A prompt the agent assembled itself left those out, and judges
# then scored a range derived by D4 as too narrow (ONL-316).
#
# Usage: librarian_cli_lessons_judge_prompt <lesson_id> [cwd]
librarian_cli_lessons_judge_prompt() {
	local lesson_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons judge-prompt <lesson_id>\n'; return 1; }
	case "$lesson_id" in
		private | org | public | --*)
			printf 'judge-prompt takes a lesson id; the prompt carries the lesson itself.\n'
			return 1
			;;
	esac

	local rubric
	rubric=$(_librarian_cli_lesson_rubric "$lesson_id" "$cwd") || { printf '%s\n' "$rubric"; return 1; }

	local key path candidate prompt
	_librarian_cli_project_key key "$cwd"
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	candidate=$(jq -c '.candidate // empty' "$path" 2>/dev/null)
	prompt=$(librarian_lesson_judge_prompt "$candidate" "$rubric")
	[[ -z "$prompt" ]] && { printf 'Lesson %s has no candidate to judge.\n' "$lesson_id"; return 1; }
	printf '%s\n' "$prompt"
}
```

In `librarian_cli_lessons()`, add this line after `rubric) librarian_cli_lessons_rubric "$@" ;;`:

```bash
		judge-prompt) librarian_cli_lessons_judge_prompt "$@" ;;
```

- [ ] **Step 4: Rewrite the SKILL.md judge step.** In `plugins/librarian/skills/librarian/SKILL.md`, find the step-3 bullet that starts `   - Otherwise spawn **both** \`tribunal-judge-standard\` and` and ends `the same text, so both panels score the same question.`. Replace the whole bullet with:

```markdown
   - Otherwise run `librarian_cli lessons judge-prompt <id>` and spawn **both**
     `tribunal-judge-standard` and `tribunal-judge-adversarial` with the Task
     tool. Hand each that output **verbatim** as its whole prompt, adding only
     which judge it is. It is the prompt the unattended jury is dispatched
     with: the candidate with its `observed_on` and `unresolved`, what its
     scope kind means (a versioned range is derived from the observed version
     by a fixed rule, D4), and every rubric criterion with its weight, floor
     and definition. Pass the **id**: `judge-prompt <id>` resolves the rubric
     the verdict will be recorded against, and a lesson the unattended path
     asserted (`asserted_by: model`) gets a stricter rubric that adds
     `disclosure` even at `org`. Don't assemble a prompt yourself from
     `lessons show` or `lessons rubric`. A hand-built prompt left out
     `observed_on`, and judges then scored a narrow D4 range as a scope
     defect. One without definitions had judges read **disclosure** as
     "acknowledges caveats" when it is a leak check, which floored every
     candidate in the 2026-10-17 baseline.
```

In the next bullet, replace `a map from **each rubric
     criterion name you gave it** to a score in \`[0,1]\`. **Tell each judge it
     must score every criterion you listed.**` with `a map from **each rubric
     criterion named in the prompt** to a score in \`[0,1]\`. The prompt tells
     each judge it must score every criterion.`. Match the actual line breaks in the file, and leave the rest of that bullet alone.

In the Setup block's `# or: lessons <…>` usage comment, add `|judge-prompt <id>` after `status`, before the closing `>`.

- [ ] **Step 5: Run the suites.**

Run: `scripts/test/run-bats.sh test/bats/librarian-cli-attended-judge.bats && scripts/test/run-bats.sh test/bats/librarian-lesson-auto.bats && scripts/test/run-bats.sh test/bats/librarian-lesson-judge.bats && scripts/test/run-bats.sh test/bats/skill-blocks-source-what-they-call.bats && scripts/test/run-bats.sh test/bats/skill-blocks-run-under-bash.bats`
Expected: all pass.

- [ ] **Step 6: Commit.** Commit `librarian-cli.sh`, `SKILL.md` and both bats files with a message like `feat(librarian): hand the attended jury the unattended jury's prompt :handshake:`.

---

### Task 4: `--drop ENTRY` on nominate

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-review.sh`, `librarian_lesson_nominate` (about lines 343–466).
- Modify: `plugins/librarian/scripts/lib/librarian-cli.sh`, `librarian_cli_lessons_nominate` (about line 530).
- Modify: `plugins/librarian/skills/librarian/SKILL.md`, the nominate route and the Setup usage comment.
- Test: `test/bats/librarian-lesson-nominate.bats`.

**Interfaces:**
- Produces: `librarian_lesson_nominate <key> <lesson_id> <visibility> <versions_json> <topics_json> [claim] [rationale] [drops_json]`, where `drops_json` is a JSON array of stack entries and defaults to `[]`. The CLI flag is `--drop ENTRY`, which can repeat.

- [ ] **Step 1: Write the failing tests.** In `test/bats/librarian-lesson-nominate.bats`, add this helper after `_seed_sentry`:

```bash
# vite and Bash both observed; Bash is the shell the session ran in, not a
# tool the claim depends on.
_BASH_OBS='{"vite":{"version":"5.4.21","source":"manifest","basis":"head"},"Bash":{"version":"5.2.37","source":"manifest","basis":"head"}}'
_seed_bash() {
  _seed '["vite","Bash"]' "$_BASH_OBS" '[]' \
    '{"kind":"versioned","versions":{"vite":">=5.4.21 <6","Bash":">=5.2.37 <6"}}'
}
```

In the test `nominate refuses an unresolved entry and names both ways out`, rename it to `nominate refuses an unresolved entry and names every way out`. Add `grep -qF -e "--drop" "$ERR" || return 1` after the `--topic` grep.

Add these tests at the end of the file:

```bash
@test "--drop removes an observed entry everywhere and does not make it a topic" {
  id=$(_seed_bash)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Bash"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and .candidate.applies_to.topics == []
     and (.candidate.evidence.observed_on | has("Bash") | not)
     and .candidate.evidence.observed_on.vite.version == "5.4.21"
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.scope == {kind: "versioned", versions: {vite: ">=5.4.21 <6"}}
     and (.confirm_edits.fields | index("stack") != null)
     and (.confirm_edits.fields | index("observed_on") != null)' "$(_file "$id")"
}

@test "--drop settles an unresolved entry without touching observed_on" {
  id=$(_seed_sentry)
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Sentry"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and .candidate.evidence.unresolved == []
     and .candidate.applies_to.topics == []
     and (.confirm_edits.fields | index("stack") != null)
     and (.confirm_edits.fields | index("observed_on") == null)' "$(_file "$id")"
}

@test "dropping the only entry leaves a no_stack lesson" {
  id=$(_seed '["Bash"]' '{"Bash":{"version":"5.2.37","source":"manifest","basis":"head"}}' '[]' \
    '{"kind":"versioned","versions":{"Bash":">=5.2.37 <6"}}')
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" private '{}' '[]' "" "" '["Bash"]'
  [ "$status" -eq 0 ] || return 1
  jq -e '.candidate.applies_to.stack == []
     and .candidate.applies_to.topics == []
     and .candidate.applies_to.scope == {kind: "no_stack"}' "$(_file "$id")"
}

@test "--drop of an entry outside the stack is refused, file untouched" {
  id=$(_seed_bash)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Nope"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Nope is not in the stack" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "--drop with --topic or --version on the same entry is refused" {
  id=$(_seed_sentry)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '["Sentry"]' "" "" '["Sentry"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Sentry cannot both be dropped and move to topics" "$ERR" || return 1
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{"Sentry":"8.1.0"}' '[]' "" "" '["Sentry"]'
  printf '%s' "$output" > "$ERR"
  [ "$status" -eq 1 ] || return 1
  grep -qF "Sentry cannot both get a version and be dropped" "$ERR" || return 1
  cmp "${BATS_TEST_TMPDIR}/before.json" "$(_file "$id")"
}

@test "withdraw after --drop restores the dropped entry exactly" {
  id=$(_seed_bash)
  cp "$(_file "$id")" "${BATS_TEST_TMPDIR}/before.json"
  run librarian_lesson_nominate "$PROJECT_KEY" "$id" org '{}' '[]' "" "" '["Bash"]'
  [ "$status" -eq 0 ] || return 1
  run librarian_lesson_unconfirm "$PROJECT_KEY" "$id"
  [ "$status" -eq 0 ] || return 1
  [ "$(jq -S '.candidate' "$(_file "$id")")" = "$(jq -S '.candidate' "${BATS_TEST_TMPDIR}/before.json")" ]
}

@test "lessons nominate parses repeated --drop flags and refuses a bare one" {
  id=$(_seed '["vite","Bash","tribunal"]' \
    '{"vite":{"version":"5.4.21","source":"manifest","basis":"head"},"Bash":{"version":"5.2.37","source":"manifest","basis":"head"}}' \
    '["tribunal"]' '{"kind":"unscoped"}')
  run librarian_cli_lessons_nominate "$id" org --drop Bash "$PROJECT_REPO"
  # tribunal is still unresolved, so this one is refused...
  [ "$status" -eq 1 ] || return 1
  run librarian_cli_lessons_nominate "$id" org --drop Bash --drop tribunal "$PROJECT_REPO"
  [ "$status" -eq 0 ] || return 1
  [[ "$output" == *"Nominated ${id} at org visibility."* ]] || return 1
  jq -e '.candidate.applies_to.stack == ["vite"]
     and .candidate.applies_to.topics == []' "$(_file "$id")" || return 1
  run librarian_cli_lessons_nominate "$id" org --drop
  [ "$status" -eq 1 ] || return 1
  [[ "$output" == *"--drop takes an entry"* ]]
}
```

- [ ] **Step 2: Run them and confirm they fail.**

Run: `scripts/test/run-bats.sh test/bats/librarian-lesson-nominate.bats`
Expected: the new tests and the renamed `names every way out` test fail. The positional `["Bash"]` is ignored, so the stack keeps Bash, the conflicts aren't refused, and `--drop` is an `unknown option`.

- [ ] **Step 3: Implement in the lib.** In `librarian_lesson_nominate`:

Change the header comment's `# Usage:` line to:

```bash
# Usage: librarian_lesson_nominate <key> <lesson_id> <visibility> <versions_json> <topics_json> [claim] [rationale] [drops_json]
```

Then add this paragraph to the comment above it, after the paragraph about a person's version:

```bash
# A dropped entry leaves the lesson entirely: stack, observed_on and
# unresolved. It is for something the lesson does not depend on at all, such
# as the shell a session happened to run in, which is not a concept for
# topics either. Any stack entry can be dropped, observed or not: a misread
# entry's version is not evidence for the claim. withdraw restores it.
```

Change the locals line and add a default after the topics default:

```bash
	local versions="${4:-}" topics="${5:-}" new_claim="${6:-}" new_rationale="${7:-}" drops="${8:-}"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1
	[[ -z "$versions" ]] && versions='{}'
	[[ -z "$topics" ]] && topics='[]'
	[[ -z "$drops" ]] && drops='[]'
```

In the validation `jq` call, add `--argjson d "$drops"` to its arguments. Then add these three arrays inside the `(` … `)` sum, after the `cannot both get a version and move to topics` line:

```jq
		   + [$d[] | select(IN($s[]) | not) | "\(.) is not in the stack"]
		   + [$d[] | select(IN($t[])) | "\(.) cannot both be dropped and move to topics"]
		   + [$v | keys[] | select(IN($d[])) | "\(.) cannot both get a version and be dropped"]
```

Replace the transform `jq` call (the one starting `candidate=$(printf '%s' "$candidate" | jq -c --argjson v "$versions" --argjson t "$topics" '`) with:

```bash
	candidate=$(printf '%s' "$candidate" | jq -c --argjson v "$versions" --argjson t "$topics" --argjson d "$drops" '
		($t + $d) as $gone
		| .applies_to.stack -= $gone
		| (if ($t | length) > 0 then .applies_to.topics = (((.applies_to.topics // []) + $t) | unique) else . end)
		| (if has("evidence") and (($gone | length) > 0 or ($v | length) > 0) then
			.evidence.observed_on = ((.evidence.observed_on // {})
				| with_entries(select(.key | IN($gone[]) | not))
				+ ($v | with_entries(.value = {version: .value, source: "person", basis: "machine"})))
		   else . end)
		| (if (.evidence | has("unresolved")) then
			.evidence.unresolved = [.evidence.unresolved[] | select(IN($gone[]) | not) | select(IN($v | keys[]) | not)]
		   else . end)') || return 1
```

Change the leftover refusal message to:

```bash
		printf 'No source could read a version for: %s. Give each one with --version ENTRY=VERSION, move it to topics with --topic ENTRY if it is a concept rather than a tool, or drop it with --drop ENTRY if the lesson does not depend on it.\n' "$left" >&2
```

The `edited` computation and `candidate_before` need no change. A dropped entry changes `applies_to.stack`, and a dropped observed entry also changes `observed_on`.

- [ ] **Step 4: Implement in the CLI.** In `librarian_cli_lessons_nominate`:
  - Change the usage string to `usage: librarian_cli lessons nominate <lesson_id> <private|org|public> [--version ENTRY=VERSION]... [--topic ENTRY]... [--drop ENTRY]... [--claim TEXT] [--rationale TEXT] [cwd]`.
  - Change `local cwd="" versions='{}' topics='[]'` to `local cwd="" versions='{}' topics='[]' drops='[]'`.
  - Add this case after the `--topic)` case:

```bash
			--drop)
				if [[ -z "${2:-}" ]]; then
					printf -- '--drop takes an entry from the stack.\n' >&2
					return 1
				fi
				drops=$(printf '%s' "$drops" | jq -c --arg e "$2" '. + [$e]') || return 1
				shift 2
				;;
```

  - Change the call to:

```bash
	librarian_lesson_nominate "$key" "$lesson_id" "$visibility" "$versions" "$topics" \
		"$claim" "$rationale" "$drops" || return 1
```

- [ ] **Step 5: Document it in SKILL.md.**
  - In the Setup block's `# or: lessons <…>` usage comment, add ` [--drop ENTRY]...` after `[--topic ENTRY]...`.
  - In the lesson walk's step 5 `**nominate**` bullet, add this after the sentence ending `or a concept that belongs in topics (\`--topic ENTRY\`)?`:

```markdown
 Check the whole stack too, not just the unresolved entries: Observe can name something the lesson doesn't depend on at all, such as `Bash` when it was only the shell the session ran in. Ask the user, and if they agree, drop it with `--drop ENTRY`. A concept the lesson is about goes to topics; something it doesn't depend on is dropped. Both work on any stack entry, observed or not, and `withdraw` restores either.
```

- [ ] **Step 6: Run the suites.**

Run: `scripts/test/run-bats.sh test/bats/librarian-lesson-nominate.bats && scripts/test/run-bats.sh test/bats/librarian-lesson-review.bats && scripts/test/run-bats.sh test/bats/skill-blocks-run-under-bash.bats`
Expected: all pass.

- [ ] **Step 7: Commit.** Commit `librarian-lesson-review.sh`, `librarian-cli.sh`, `SKILL.md` and `librarian-lesson-nominate.bats` with a message like `feat(librarian): let a person drop a stack entry a lesson doesn't use :scissors:`.

---

### Task 5: Full verification

- [ ] **Step 1: Run CI locally.**

Run: `npm run test:ci`
Expected: it passes. One test, librarian-author-key's "ACL-only grant", fails locally because of the environment, and did before this branch. Anything else that fails is a real failure.

- [ ] **Step 2: Bus coverage.**

Run: `npm run test:bus`
Expected: it passes. No new event types were added.
