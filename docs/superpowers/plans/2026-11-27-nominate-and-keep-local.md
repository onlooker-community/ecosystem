# Nominate and Keep Local Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the `/librarian lessons` `confirm` action with `nominate`, `keep local`, `pass` and `defer`, add `reobserve` for the pending backlog, and record the decision as librarian ADR-005 (rollout step 4 of `docs/superpowers/specs/2026-11-26-evidenced-lesson-portability-design.md`, ONL-315).

**Architecture:** Two small upstream changes land first: onlooker's lesson contract gains an `observed_on` source of `person` (2.3.0), and `@onlooker-community/schema` registers `librarian.lesson.kept_local` (3.13.0). In ecosystem, the transform's observe-and-derive block becomes a shared function that `reobserve` reuses. `nominate` resolves unresolved entries (a person's version, or a move to topics), re-derives the scope by D4/D5 and confirms through the same core writer `librarian_lesson_confirm` uses. `keep local` writes and accepts a typed memory proposal and retires the candidate. The on-disk status `confirmed` is unchanged, because the jury, promote, lesson_auto and the measure scripts all read it. Only the person-facing verbs change.

**Tech Stack:** bash + jq (librarian), bats, TypeScript + zod + vitest + pnpm (onlooker), JSON Schema + vitest (schema).

## Global Constraints

- Step 5 retires the justify path. Until then `librarian_lesson_confirm` (lib) and `librarian_lesson_auto_*` keep working unchanged; only the CLI `confirm` verb is removed.
- The on-disk status stays `confirmed`. Person-facing words are "nominate" and "withdraw".
- D4: X≥1 → `>=X.Y.Z <X+1`; 0.x → `>=0.Y.Z <0.Y+1`; only `[^|v]X.Y[.Z]` gets a range. Use `librarian_lesson_scope_from_observation`; never re-implement it.
- D5: `no_stack` if and only if the stack is empty.
- D6: a candidate with any `unresolved` entry is never nominated or auto-confirmed.
- A version a person supplies is `{version, source: "person", basis: "machine"}`.
- A person may give a version only for an entry in `unresolved`. An entry Observe already versioned is never overwritten.
- Keep local asks for the memory type (`user`, `feedback`, `project`, `reference`, default `project`). It makes no model call.
- Event emission only through `librarian_emit`. Register `librarian.lesson.kept_local` in `test/bus-coverage.json` as expected.
- Every SKILL.md shell block runs inside `bash <<'ONLOOKER_SKILL'`, spells `${CLAUDE_PLUGIN_ROOT}` exactly, and sources every lib whose functions it calls (`skill-blocks-source-what-they-call.bats`).
- Hooks and libs use `hook_health_exit`, not a bare `exit`. The libs in this plan have no exits.
- Ungated non-final `[[ ]]`, `(( ))` and `!` in bats need `|| return 1`.
- Use `npm run test:bats -- <file>` (it sets `ONLOOKER_VALIDATE=1`). Bare `bats` skips schema validation.
- Commits go through `/git-workflow:commit`; each repo's PR through `/git-workflow:pr`. Branch from `origin/main`. Use American English.
- Tools come from mise. No npx, no brew.

---

### Task 1: onlooker lesson-contract 2.3.0 — `source: "person"`

Repo: onlooker. Work in a fresh worktree: `git -C ../onlooker fetch -q && git -C ../onlooker worktree add ../onlooker-onl-315 -b meagan/onl-315-person-source origin/main`, then `cd ../onlooker-onl-315 && pnpm install`.

**Files:**
- Modify: `packages/lesson-contract/src/evidence.ts` (the `ZObservation` source enum and its doc comment)
- Modify: `packages/lesson-contract/src/evidence.test.ts`
- Modify: `packages/lesson-contract/package.json` (version `2.2.0` → `2.3.0`)
- Regenerated: `packages/lesson-contract/schema/lesson.schema.json`

**Interfaces:**
- Produces: `ZObservation.source` accepts `"person"`. Task 4 vendors the regenerated JSON schema.

- [ ] **Step 1: Write the failing test.** Add these cases to the `describe("ZEvidence observations")` block:

```ts
	it("accepts a version a person supplied at nomination", () => {
		expect(
			ZObservation.safeParse({
				version: "2024-09-23",
				source: "person",
				basis: "machine",
			}).success,
		).toBe(true);
	});
```

- [ ] **Step 2: Run it.** `pnpm --filter @onlooker-community/lesson-contract test`. Expected: FAIL on the new case.

- [ ] **Step 3: Add the source.** In `ZObservation`, add `"person"` after `"probe"` in the `source` enum. Extend the doc comment's first paragraph with: `A person is the version a person supplied when nominating a lesson whose entry no source could read; it is never written over an observed one.`

- [ ] **Step 4: Bump, build, test.** Set `"version": "2.3.0"` in `packages/lesson-contract/package.json`. Then:

```bash
pnpm --filter @onlooker-community/lesson-contract build
pnpm --filter @onlooker-community/lesson-contract test
pnpm -r typecheck
```

Expected: PASS, including the committed-schema drift test. `git diff --stat` shows `schema/lesson.schema.json` changed. If it didn't, the build didn't rewrite it.

- [ ] **Step 5: Commit** with `/git-workflow:commit`:

```
feat(lesson-contract): let a person supply an unresolved version :package:

Nominating a lesson whose stack entry no source could version asks the
person for it. The observation needs a source that says so, so the jury can
tell a read version from a reported one. 2.3.0, since deploy.yml publishes
only on a version bump.

Refs ONL-315
```

- [ ] **Step 6: Open the PR** with `/git-workflow:pr`. Title: `feat(lesson-contract): accept a person as an observation source`. After it merges, confirm `npm view @onlooker-community/lesson-contract version` prints `2.3.0`.

---

### Task 2: schema 3.13.0 — `librarian.lesson.kept_local`

Repo: schema. Worktree: `git -C ../schema fetch -q && git -C ../schema worktree add ../schema-onl-315 -b meagan/onl-315-kept-local origin/main`, then `cd ../schema-onl-315 && npm ci`. Follow commit 9dc3851 (`librarian.lesson.self_checked`) as the pattern: it touches the same five files.

**Files:**
- Modify: `schemas/event.v1.json` (the event-type enum, after `librarian.lesson.vetoed`)
- Modify: `schemas/payload/plugins-memory.json`
- Modify: `src/event-types.ts` (the constant and `ALL_EVENT_TYPES`)
- Modify: `src/event-roles.ts` (role `output`)
- Modify: `src/types.ts` (the payload interface and payload map entry, as self_checked has)
- Test: `src/validate.test.ts`

**Interfaces:**
- Produces: event `librarian.lesson.kept_local` with payload `{lesson_id: string, proposal_id: string, memory_type: "user"|"feedback"|"project"|"reference"}`, all required, `additionalProperties: false`. Task 5 emits it.

- [ ] **Step 1: Write the failing tests** in `src/validate.test.ts`, beside the self_checked ones and in the same style (each rejection names the keyword that rejects it):
  - A valid payload `{lesson_id: "01J…", proposal_id: "01J…", memory_type: "project"}` validates.
  - `memory_type: "lesson"` is rejected by `enum`.
  - A missing `proposal_id` is rejected by `required`.
  - An extra `claim` key is rejected by `additionalProperties`.
- [ ] **Step 2: Run** `npm test`. Expected: FAIL.
- [ ] **Step 3: Register the payload** in `schemas/payload/plugins-memory.json`:

```json
		"librarian.lesson.kept_local": {
			"type": "object",
			"additionalProperties": false,
			"required": ["lesson_id", "proposal_id", "memory_type"],
			"properties": {
				"lesson_id": { "type": "string" },
				"proposal_id": {
					"type": "string",
					"description": "The memory proposal written from the lesson's claim and rationale, and accepted in the same step because a person chose it."
				},
				"memory_type": {
					"type": "string",
					"enum": ["user", "feedback", "project", "reference"]
				}
			}
		},
```

Add the type to `event.v1.json`, `LIBRARIAN_LESSON_KEPT_LOCAL` to `event-types.ts` and `ALL_EVENT_TYPES`, `"librarian.lesson.kept_local": "output"` to `event-roles.ts`, and `LibrarianLessonKeptLocalPayload` to `types.ts`, all mirroring self_checked.
- [ ] **Step 4: Run** `npm test && npm run lint` (or whatever lint the repo's CI runs; check `package.json`). Expected: PASS.
- [ ] **Step 5: Commit** with `/git-workflow:commit`:

```
feat(events): record a lesson a person kept local :house:

Keep local writes a lesson's claim to the typed memory store instead of
sharing it. The event is what the design's success measure counts: local
knowledge reaching memory instead of being passed or declined.

Refs ONL-315
```

- [ ] **Step 6: Open the PR** with `/git-workflow:pr` (`feat(events): add librarian.lesson.kept_local`). After the release PR merges, confirm `npm view @onlooker-community/schema version` prints `3.13.0`.

**Gate:** Tasks 4 and 5 need Tasks 1 and 2 merged and published. Task 3 doesn't, so it may run while those PRs wait.

---

### Task 3: `reobserve`, and the shared observe-and-derive step

Repo: ecosystem worktree `../ecosystem-step4` (branch `meagan/onl-315-a-person-nominates-or-keeps-local-a-lesson`). Run `npm ci` once first.

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-observe.sh` (add `librarian_lesson_apply_observation`)
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-transform.sh:340-362` (call it instead of the inline block)
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-review.sh` (add `librarian_lesson_reobserve`)
- Modify: `plugins/librarian/scripts/lib/librarian-cli.sh` (add `librarian_cli_lessons_reobserve` and dispatch; header "Depends on" comment)
- Test: `test/bats/librarian-lesson-reobserve.bats` (new)
- Test: `test/bats/librarian-lesson-transform.bats` must still pass unchanged

**Interfaces:**
- Produces: `librarian_lesson_apply_observation <candidate_json>` prints the candidate with `.evidence.observed_on`, `.evidence.unresolved` and `.applies_to.scope` replaced. It reads `.evidence.project_key`, `.evidence.observed_at` and `.applies_to.stack`. It prints nothing and returns 1 when the stack isn't an array of non-empty strings, or when jq fails. Callers must source `librarian-lesson-scope.sh`.
- Produces: `librarian_lesson_reobserve <key> <lesson_id>` prints `<scope kind>` on success, or `<scope kind>:unresolved` when entries stay unresolved, and returns 0. It returns 1 with a stderr message when the lesson is missing, isn't pending, or the result doesn't validate. Then the file is unchanged.
- Produces: CLI `librarian_cli lessons reobserve <lesson_id|--all> [cwd]`.

- [ ] **Step 1: Extract the shared function.** In `librarian-lesson-observe.sh`, add the block below. The jq is the transform's own, moved:

```bash
# Read a candidate's stack versions from its project and derive its scope from
# them (D2, D4, D5). Shared by the transform and by reobserve, so a pending
# candidate re-read later gets exactly the scope a fresh transform would.
# Needs librarian-lesson-scope.sh sourced. Observe printing nothing, or
# printing a partial shape, makes every entry unresolved (D6).
#
# Usage: librarian_lesson_apply_observation <candidate_json>
librarian_lesson_apply_observation() {
	local candidate="${1:-}" stack project_key observed_at observation scope
	printf '%s' "$candidate" | jq -e '
		(.applies_to.stack | type == "array")
		and (.applies_to.stack | all(.[]; type == "string" and length > 0))' >/dev/null 2>&1 \
		|| return 1
	stack=$(printf '%s' "$candidate" | jq -c '.applies_to.stack')
	project_key=$(printf '%s' "$candidate" | jq -r '.evidence.project_key // ""')
	observed_at=$(printf '%s' "$candidate" | jq -r '.evidence.observed_at // ""')
	observation=$(librarian_lesson_observe "$project_key" "$observed_at" "$stack")
	printf '%s' "$observation" \
		| jq -e '(.observed_on | type == "object") and (.unresolved | type == "array")' >/dev/null 2>&1 \
		|| observation=$(jq -cn --argjson s "$stack" '{observed_on: {}, unresolved: $s}')
	scope=$(librarian_lesson_scope_from_observation "$stack" "$observation")
	printf '%s' "$candidate" | jq -c --argjson o "$observation" --argjson sc "$scope" '
		.evidence.observed_on = $o.observed_on
		| .evidence.unresolved = [$o.unresolved[]? | strings]
		| .applies_to.scope = $sc' 2>/dev/null
}
```

- [ ] **Step 2: Use it in the transform.** Replace the inline block in `librarian_lesson_transform_one`, from `local stack observation scope` through the closing `fi` of the outer `if`, with:

```bash
	# Versions are read, not asked for (D2). A stack that is still malformed
	# here skips this and is declined by validation below.
	if printf '%s' "$candidate" | jq -e '.applies_to.stack | type == "array"' >/dev/null 2>&1 \
		&& printf '%s' "$candidate" | jq -e '.applies_to.stack | all(.[]; type == "string" and length > 0)' >/dev/null 2>&1; then
		candidate=$(librarian_lesson_apply_observation "$candidate") || candidate=""
		if [[ -z "$candidate" ]]; then
			librarian_lesson_append_declined "$key" "$artifact_id" "transform_invalid"
			printf 'declined:transform_invalid'
			return 0
		fi
	fi
```

Run `npm run test:bats -- test/bats/librarian-lesson-transform.bats test/bats/librarian-lesson-observe.bats`. Expected: PASS, unchanged.

- [ ] **Step 3: Write the failing reobserve tests** in `test/bats/librarian-lesson-reobserve.bats`. Set up the way `librarian-lesson-transform.bats` sets up an Observe fixture repo: `setup_test_env`, a git repo with `package.json` declaring `"vite": "5.4.21"` committed, and the project key from the vendored `onlooker-project-key.sh`. Seed pending proposals with `librarian_lesson_write_proposal`. The candidate's `evidence.project_key` is the fixture's key and `observed_at` is `$(relative_iso_days_ago 0)`. Cases:
  1. A pending candidate written before step 3 (stack `["vite"]`, scope `{"kind":"unscoped"}`, no `observed_on`): `librarian_lesson_reobserve` prints `versioned`. The file then has `.candidate.evidence.observed_on.vite.source == "manifest"` (or whatever source Observe reports for the fixture; assert the value Observe gives), `.candidate.applies_to.scope == {kind:"versioned", versions:{vite:">=5.4.21 <6"}}`, and `.candidate.evidence.unresolved == []`.
  2. A stack `["vite","Sentry"]`: it prints `versioned:unresolved`, and `.candidate.evidence.unresolved == ["Sentry"]`.
  3. A stack `[]`: it prints `no_stack`.
  4. A `confirmed` lesson: it returns 1, stderr names the status, and the file is byte-identical before and after (`cmp`).
  5. A missing id returns 1.
  6. CLI `lessons reobserve --all` over three pending candidates and one passed: it prints one `<id>  <outcome>` row per pending candidate, then `reobserved 3 pending candidates`. The passed one is untouched (`cmp`).
  7. A model-written `versioned` scope with a range Observe contradicts (`{"vite": ">=4 <5"}`) is replaced by the derived range.
- [ ] **Step 4: Run** `npm run test:bats -- test/bats/librarian-lesson-reobserve.bats`. Expected: FAIL (function not defined).
- [ ] **Step 5: Implement `librarian_lesson_reobserve`** in `librarian-lesson-review.sh`, after `librarian_lesson_pass`:

```bash
# Re-read a pending candidate's versions and re-derive its scope (D2, D4, D5).
# For candidates proposed before the transform read versions itself: their
# scope came from the model, or they were parked unscoped. The stack is left
# as written, topics and all, since moving one is a person's call at
# nominate. Only pending candidates: a confirmed one is what a person
# nominated, and changing it under them would change what the jury judges.
#
# Usage: librarian_lesson_reobserve <key> <lesson_id>
librarian_lesson_reobserve() {
	local key="$1" lesson_id="$2"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1
	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local proposal status candidate
	proposal=$(jq '.' "$path" 2>/dev/null) || return 1
	status=$(printf '%s' "$proposal" | jq -r '.status // ""')
	[[ "$status" == "pending" ]] || {
		printf 'Lesson %s is %s, not pending; reobserve only re-reads pending candidates.\n' "$lesson_id" "${status:-unreadable}" >&2
		return 1
	}
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate')
	candidate=$(librarian_lesson_apply_observation "$candidate") || {
		printf 'Lesson %s has a stack that is not a list of tool names; it was not re-read.\n' "$lesson_id" >&2
		return 1
	}
	librarian_lesson_validate_candidate "$candidate" 2>/dev/null || {
		printf 'Lesson %s does not validate after re-reading; left as it was.\n' "$lesson_id" >&2
		return 1
	}

	local updated
	updated=$(printf '%s' "$proposal" | jq --argjson c "$candidate" '.candidate = $c') || return 1
	librarian_lesson_write_atomic "$path" "$updated" || return 1
	printf '%s' "$candidate" | jq -r '
		.applies_to.scope.kind + (if (.evidence.unresolved | length) > 0 then ":unresolved" else "" end)'
}
```

- [ ] **Step 6: Add the CLI verb** in `librarian-cli.sh`, near `librarian_cli_lessons_defer`, and add `reobserve) librarian_cli_lessons_reobserve "$@" ;;` to `librarian_cli_lessons`:

```bash
# Re-read pending candidates' versions from their projects. Costs no model
# call. A candidate whose project can't be found comes out unresolved, as at
# transform (D6), and stays in the queue.
#
# Usage: librarian_cli_lessons_reobserve <lesson_id|--all> [cwd]
librarian_cli_lessons_reobserve() {
	local target="${1:-}" cwd="${2:-}"
	[[ -z "$target" ]] && { printf 'usage: librarian_cli lessons reobserve <lesson_id|--all> [cwd]\n'; return 1; }
	case "$cwd" in --*) printf 'unknown option: %s\n' "$cwd" >&2; return 1 ;; esac

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	if [[ "$target" != "--all" ]]; then
		case "$target" in --*) printf 'unknown option: %s\n' "$target" >&2; return 1 ;; esac
		local out
		out=$(librarian_lesson_reobserve "$key" "$target") || return 1
		printf '%s  %s\n' "$target" "$out"
		return 0
	fi

	local id out n=0
	while IFS= read -r id; do
		[[ -z "$id" ]] && continue
		if out=$(librarian_lesson_reobserve "$key" "$id" 2>&1); then
			n=$((n + 1))
		fi
		printf '%s  %s\n' "$id" "$out"
	done < <(librarian_lesson_list_pending "$key" | jq -r '.[].id')
	printf 'reobserved %s pending candidates\n' "$n"
}
```

Add `librarian_cli_lessons_reobserve` to the header's "Depends on" note: it needs `librarian-lesson-observe.sh` and `librarian-lesson-scope.sh`.

- [ ] **Step 7: Run** `npm run test:bats -- test/bats/librarian-lesson-reobserve.bats test/bats/librarian-lesson-transform.bats test/bats/librarian-lesson-review.bats`, then `npm run test:shellcheck`. Expected: PASS.
- [ ] **Step 8: Commit** with `/git-workflow:commit`:

```
feat(librarian): re-read a pending lesson's versions :mag:

The 53 candidates queued before the transform read versions carry a model's
scope or none. reobserve gives them the scope a fresh transform would,
without a model call, so they can be walked with nominate.

Refs ONL-315
```

---

### Task 4: `nominate` and `withdraw` replace `confirm` and `unconfirm`

Needs Task 1 merged.

**Files:**
- Modify: `plugins/librarian/schema/lesson-evidence.subschema.json`, `lesson-applies-to.subschema.json`, `PROVENANCE.json` (`contract_version` `2.3.0`), and the derived pending schema (`node scripts/lib/derive-pending-applies-to.mjs --write`)
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-validate.sh:84` (add `"person"` to the `source` `IN(...)`)
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-review.sh` (`librarian_lesson_nominate`; extract `_librarian_lesson_confirm_write`; `librarian_lesson_unconfirm` and `librarian_lesson_hold` store `withdraw`)
- Modify: `plugins/librarian/scripts/lib/librarian-cli.sh` (remove `librarian_cli_lessons_confirm` and `unconfirm`; add `nominate` and `withdraw`; `show` and `status` wording; `list --nominated`)
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-auto.sh:437-452` (jury framing for person-supplied versions)
- Test: `test/bats/librarian-lesson-review.bats` (migrate the 37 CLI `confirm`/`unconfirm` uses), `test/node/lesson-validate-agreement.test.mjs`, and a new `test/bats/librarian-lesson-nominate.bats`

**Interfaces:**
- Consumes: `librarian_lesson_apply_observation` is not used here. Nominate derives the scope from the candidate's stored `observed_on` with `librarian_lesson_scope_from_observation <stack> <observation>`, so a person's versions are kept.
- Produces: `librarian_lesson_nominate <key> <lesson_id> <visibility> <versions_json> <topics_json> [claim] [rationale]`. `versions_json` is an object `{entry: version}`; `topics_json` is an array of stack entries to move to topics. It returns 0 once the lesson is `confirmed` with `asserted_by: "human"`, and 1 with a stderr message otherwise.
- Produces: CLI `lessons nominate <id> <private|org|public> [--version ENTRY=VERSION]... [--topic ENTRY]... [--claim TEXT] [--rationale TEXT] [cwd]`, and `lessons withdraw <id> [cwd]`.
- Unchanged: `librarian_lesson_confirm`'s signature and behavior, which lesson_auto calls.

- [ ] **Step 1: Vendor 2.3.0.** Run `git -C ../onlooker fetch -q origin`, then the extraction:

```bash
CONTRACT=$(git -C ../onlooker show origin/main:packages/lesson-contract/schema/lesson.schema.json)
printf '%s' "$CONTRACT" | jq '.properties.applies_to' > plugins/librarian/schema/lesson-applies-to.subschema.json
printf '%s' "$CONTRACT" | jq '.properties.evidence' > plugins/librarian/schema/lesson-evidence.subschema.json
node scripts/lib/derive-pending-applies-to.mjs --write
biome format --write plugins/librarian/schema/
```

(`biome` comes from mise; `lint:check` runs `biome check .`, and the jq output fails it unformatted.) Set `"contract_version": "2.3.0"` in `PROVENANCE.json`. `git diff` should show only `"person"` added to the source enum, plus the doc text.

- [ ] **Step 2: Mirror it in jq.** In `librarian-lesson-validate.sh`, add `"person"` to the `IN("lockfile", …, "probe")` list. Add a case to `test/node/lesson-validate-agreement.test.mjs` with an observation `{version:"2024-09-23", source:"person", basis:"machine"}`. Run `npm run test:schema`. Expected: PASS.

- [ ] **Step 3: Write the failing nominate tests** in `test/bats/librarian-lesson-nominate.bats`. Set up like `librarian-lesson-review.bats`. Seed pending candidates directly with `librarian_lesson_write_proposal`; no Observe is needed. Cases:
  1. A versioned candidate with `unresolved: []`: `nominate <id> org` returns 0. Status is `confirmed`, visibility `org`, `asserted_by` `human`, and the candidate is unchanged with no `candidate_before_confirm`.
  2. Stack `["vite","Sentry"]`, observed vite, unresolved `["Sentry"]`: nominate with no flags returns 1, stderr names `Sentry` and both `--version` and `--topic`, and the file is unchanged (`cmp`).
  3. Same seed with `--version Sentry=8.1.0`: `observed_on.Sentry == {version:"8.1.0", source:"person", basis:"machine"}`, `unresolved == []`, `scope.versions.Sentry == ">=8.1.0 <9"`, vite's range is kept, and `confirm_edits.fields` contains `"observed_on"`.
  4. Same seed with `--topic Sentry`: Sentry leaves the stack, joins `topics`, and leaves `unresolved`; the scope is versioned on vite only, and `confirm_edits.fields` contains `"stack"`.
  5. Stack `["CSS"]`, unresolved `["CSS"]`, `--topic CSS`: the stack is `[]`, the scope is `{kind:"no_stack"}`, and `topics` contains `"CSS"`.
  6. `--version vite=9.0.0` where vite is already in `observed_on`: returns 1, stderr says Observe read it, and the file is unchanged.
  7. `--version Nope=1.0.0` and `--topic Nope` for an entry not in the stack: returns 1.
  8. Stack `["workers"]`, unresolved `["workers"]`, `--version workers=2024-09-23`: no range follows, so the scope would be unscoped. It returns 1, stderr says a date or non-semver version gives no range and names `--topic`, and the file is unchanged.
  9. A candidate with a non-empty stack and no `evidence.observed_on` (never observed): returns 1 and stderr names `lessons reobserve`.
  10. `--claim "…"` edits the claim. `withdraw` restores the stored candidate, including the stack, topics and observed_on, and sets `.auto_hold.by == "withdraw"`.
  11. The CLI parses repeated flags: `--version a=1.0.0 --version b=2.0.0`. A value without `=` is refused, an unknown flag is refused, and a blank value is refused.
  12. `lessons confirm` now prints `unknown lessons action: confirm` and returns 2.
  13. `lessons status` prints `nominated:` in place of `confirmed:`.
- [ ] **Step 4: Run** `npm run test:bats -- test/bats/librarian-lesson-nominate.bats`. Expected: FAIL.

- [ ] **Step 5: Extract the core writer.** Split `librarian_lesson_confirm` at the line `# Guard the transition, not just the write.`. Everything from there to the end becomes:

```bash
# The confirm transition and write, shared by confirm and nominate. The caller
# has already built the candidate as it should be confirmed. candidate_before
# is "" when the caller changed nothing. edited_fields is a JSON array, [] for
# none.
#
# Usage: _librarian_lesson_confirm_write <path> <proposal> <lesson_id> <visibility> <asserted_by> <candidate> <candidate_before> <edited_fields>
_librarian_lesson_confirm_write() {
	local path="$1" proposal="$2" lesson_id="$3" visibility="$4" asserted_by="$5"
	local candidate="$6" candidate_before="$7" edited_fields="${8:-[]}"
	local current_status
	current_status=$(printf '%s' "$proposal" | jq -r '.status // ""' 2>/dev/null)
	# …the existing body, from `case "$current_status" in` through
	# `librarian_lesson_write_atomic "$path" "$updated"`, moved unchanged…
}
```

`librarian_lesson_confirm` then ends with `_librarian_lesson_confirm_write "$path" "$proposal" "$lesson_id" "$visibility" "$asserted_by" "$candidate" "$candidate_before" "$edited_fields"`. Move the existing comments with their code. Run `npm run test:bats -- test/bats/librarian-lesson-review.bats test/bats/librarian-lesson-auto.bats`. Expected: PASS, unchanged. This is a pure refactor; commit it on its own (`refactor(librarian): share confirm's transition with nominate`).

- [ ] **Step 6: Implement `librarian_lesson_nominate`** in `librarian-lesson-review.sh`, after `librarian_lesson_confirm`:

```bash
# Nominate a candidate for the attended jury (D7). Replaces a person's
# confirm: there is no justification to write, because nothing here asserts
# version independence. The scope is the one D4 and D5 derive from what was
# observed, and an unresolved entry must be settled first (D6), either with a
# version the person supplies or by moving the entry to topics, which is
# where a concept the transform misfiled as a tool belongs (D3).
#
# A person's version is recorded as source "person" and only for an entry no
# source could read: an observed version is evidence, and a person
# overriding it would turn evidence back into a claim.
#
# Usage: librarian_lesson_nominate <key> <lesson_id> <visibility> <versions_json> <topics_json> [claim] [rationale]
librarian_lesson_nominate() {
	local key="$1" lesson_id="$2" visibility="${3:-}"
	local versions="${4:-}" topics="${5:-}" new_claim="${6:-}" new_rationale="${7:-}"
	[[ -z "$key" || -z "$lesson_id" ]] && return 1
	[[ -z "$versions" ]] && versions='{}'
	[[ -z "$topics" ]] && topics='[]'

	_librarian_lesson_valid_visibility "$visibility" || {
		printf 'visibility must be one of: private, org, public\n' >&2
		return 1
	}

	local path
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id" >&2; return 1; }

	local proposal candidate
	proposal=$(jq '.' "$path" 2>/dev/null) || return 1
	candidate=$(printf '%s' "$proposal" | jq -c '.candidate' 2>/dev/null) || return 1

	# A stack nothing has read yet has no evidence to derive a scope from.
	if printf '%s' "$candidate" | jq -e \
		'(.applies_to.stack | length) > 0 and ((.evidence.observed_on | type) != "object")' >/dev/null 2>&1; then
		printf 'Lesson %s has never had its versions read; run `lessons reobserve %s` first.\n' "$lesson_id" "$lesson_id" >&2
		return 1
	fi

	# Each request must name a stack entry, and a version only an unresolved one.
	local bad
	bad=$(printf '%s' "$candidate" | jq -r --argjson v "$versions" --argjson t "$topics" '
		(.applies_to.stack) as $s | ((.evidence.unresolved // []) ) as $u
		| ((.evidence.observed_on // {}) | keys) as $o
		| ([$t[] | select(IN($s[]) | not) | "\(.) is not in the stack"]
		   + [$v | keys[] | select(IN($s[]) | not) | "\(.) is not in the stack"]
		   + [$v | keys[] | select(IN($o[])) | "\(.) was read by Observe; its version is evidence and is not replaced"]
		   + [$v | keys[] | select(IN($t[])) | "\(.) cannot both get a version and move to topics"]
		   + [$v | to_entries[] | select((.value | type) != "string" or (.value | test("^\\s*$"))) | "\(.key) has a blank version"])
		| .[]')
	if [[ -n "$bad" ]]; then
		printf '%s\n' "$bad" >&2
		return 1
	fi

	local before="$candidate" edited='[]'
	candidate=$(printf '%s' "$candidate" | jq -c --argjson v "$versions" --argjson t "$topics" '
		.applies_to.stack -= $t
		| .applies_to.topics = (((.applies_to.topics // []) + $t) | unique)
		| .evidence.observed_on = ((.evidence.observed_on // {})
			| with_entries(select(.key | IN($t[]) | not))
			+ ($v | with_entries(.value = {version: .value, source: "person", basis: "machine"})))
		| .evidence.unresolved = [(.evidence.unresolved // [])[] | select(IN($t[]) | not) | select(IN($v | keys[]) | not)]') || return 1

	local left
	left=$(printf '%s' "$candidate" | jq -r '.evidence.unresolved | join(", ")')
	if [[ -n "$left" ]]; then
		printf 'No source could read a version for: %s. Give each one with --version ENTRY=VERSION, or move it to topics with --topic ENTRY if it is a concept rather than a tool.\n' "$left" >&2
		return 1
	fi

	local stack observation scope
	stack=$(printf '%s' "$candidate" | jq -c '.applies_to.stack')
	observation=$(printf '%s' "$candidate" | jq -c '{observed_on: .evidence.observed_on, unresolved: .evidence.unresolved}')
	scope=$(librarian_lesson_scope_from_observation "$stack" "$observation")
	if printf '%s' "$scope" | jq -e '.kind == "unscoped"' >/dev/null 2>&1; then
		printf 'No version in this lesson gives a range: a date or other non-semver version is kept as evidence but cannot scope it (D4). Give an X.Y version with --version, or move the entry to topics with --topic.\n' >&2
		return 1
	fi
	candidate=$(printf '%s' "$candidate" | jq -c --argjson sc "$scope" '.applies_to.scope = $sc') || return 1

	if [[ -n "$new_claim" || -n "$new_rationale" ]]; then
		candidate=$(printf '%s' "$candidate" | jq -c --arg c "$new_claim" --arg r "$new_rationale" '
			(if $c != "" then .claim = $c else . end)
			| (if $r != "" then .rationale = $r else . end)') || return 1
	fi

	edited=$(jq -cn --argjson a "$before" --argjson b "$candidate" '
		[ (if $a.claim != $b.claim then "claim" else empty end),
		  (if $a.rationale != $b.rationale then "rationale" else empty end),
		  (if $a.applies_to.stack != $b.applies_to.stack then "stack" else empty end),
		  (if ($a.evidence.observed_on // {}) != $b.evidence.observed_on then "observed_on" else empty end) ]')
	local candidate_before=""
	[[ "$before" != "$candidate" ]] && candidate_before="$before"

	librarian_lesson_validate_confirmed "$candidate" 2>/dev/null || {
		printf 'Candidate does not validate; not nominated.\n' >&2
		return 1
	}
	_librarian_lesson_confirm_write "$path" "$proposal" "$lesson_id" "$visibility" human \
		"$candidate" "$candidate_before" "$edited"
}
```

Note that a re-derived scope differs from the stored one only when a version or topic was supplied, so `candidate_before` is empty for a plain nominate (case 1). If `stack` and scope change but the `edited` list misses scope, that's fine: scope follows from the fields listed.

- [ ] **Step 7: `withdraw`.** In `librarian_lesson_unconfirm`, write `.auto_hold = {by: "withdraw", at: $t}`. In `librarian_lesson_hold`, accept `defer | withdraw` (`unconfirm` is no longer a caller; drop it). Update the comments that say "unconfirm" to "withdraw" where they mean the verb. Keep the function name `librarian_lesson_unconfirm`; lesson_auto doesn't call it, and renaming it isn't needed.

- [ ] **Step 8: The CLI.** In `librarian-cli.sh`:
  - Delete `librarian_cli_lessons_confirm` and `librarian_cli_lessons_unconfirm`, and their dispatch lines.
  - Add `librarian_cli_lessons_nominate`. Its flag loop follows the deleted confirm's: named flags only, `--*` unknown is refused, and blank `--claim`/`--rationale` is refused. It also handles repeated `--version ENTRY=VERSION`, which is refused unless the value matches `^[^=]+=.+$` and is accumulated with `jq -c --arg k --arg v '. + {($k): $v}'` from `{}`, and repeated `--topic ENTRY`, accumulated with `jq -c --arg e '. + [$e]'` from `[]`. It calls `librarian_lesson_nominate "$key" "$lesson_id" "$visibility" "$versions" "$topics" "$claim" "$rationale"` and prints `Nominated <id> at <visibility> visibility.`
  - Add `librarian_cli_lessons_withdraw`, which is the deleted unconfirm's body with messages `Withdrew <id>; it is pending again.` and `Lesson <id> was already pending; nothing to withdraw.`
  - `list`: accept `--nominated`, and keep `--confirmed` as an alias that does the same. Change the row marker `needs scope` to `needs versions`.
  - `show`: replace the `unscoped` suffix with `"   — needs versions before it can be nominated"`, drop the `no_stack` suffix's "needs no justification" wording in favor of `"   — names no tool"`, change `edited:` to `"…, by a person at nominate"`, and print each `observed_on` entry with `source == "person"` as `supplied:    <entry> <version>, by a person`.
  - `status`: label the `confirmed` count `nominated`.
  - Dispatch: `nominate)`, `withdraw)`, `reobserve)` (from Task 3). Remove `confirm)` and `unconfirm)`.
- [ ] **Step 9: Jury framing.** In `librarian-lesson-auto.sh` near line 437, where `framing` is set for a versioned scope, append this when the candidate has any `observed_on` value with `source == "person"`: `Entries whose observed_on source is "person" were not read from the project: the person who nominated the lesson supplied them. Judge them as that person's report.` Add a case to `test/bats/librarian-lesson-auto.bats` asserting that the rendered prompt contains the sentence for such a candidate and not for one without. Use the existing prompt-rendering test there as the model.
- [ ] **Step 10: Migrate `librarian-lesson-review.bats`.** For each of the 37 uses:
  - A test of the **justification** path (`--justification`, the version_independent and private refusals) calls `librarian_lesson_confirm "$KEY" <id> <vis> "<justification>" human` directly. That lib path still exists until step 5. Keep the assertions.
  - A test of **visibility, claim/rationale edits, idempotence or the transitions** uses `lessons nominate`.
  - A test of **unconfirm** uses `lessons withdraw` and expects `auto_hold.by == "withdraw"`.
  - Delete tests only of the CLI confirm's flag parsing for `--justification`; nominate's parsing is tested in Task 4's new file.
- [ ] **Step 11: Run** `npm run test:bats -- test/bats/librarian-lesson-nominate.bats test/bats/librarian-lesson-review.bats test/bats/librarian-lesson-auto.bats test/bats/librarian-lesson-promote.bats`, then `npm run test:shellcheck && npm run lint:bats-assertions`. Expected: PASS.
- [ ] **Step 12: Commit** with `/git-workflow:commit` (staging the vendoring, the validator and the agreement test as one commit first if you prefer):

```
feat(librarian): nominate a lesson instead of confirming it :ballot_box:

Confirm asked a person to argue that an unscoped lesson held regardless of
version, and that argument is where every failure came through. Nominate
asks for nothing but a visibility. It settles each unresolved entry with a
version the person reports, recorded as such, or by moving the entry to
topics, then derives the scope by the same rule the transform uses.

Refs ONL-315
```

---

### Task 5: `keep local`

Needs Task 2 published.

**Files:**
- Modify: `package.json` (`"@onlooker-community/schema": "^3.13.0"`) and `package-lock.json` (`npm install @onlooker-community/schema@^3.13.0`)
- Modify: `plugins/librarian/scripts/lib/librarian-cli.sh` (add `librarian_cli_lessons_keep_local`; dispatch `keep-local)`; `status` gains `kept local`)
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-review.sh` (the `kept_local` status is terminal in `confirm`, `pass`, `hold`, `unconfirm`, `reobserve` and `nominate`)
- Modify: `test/bus-coverage.json` (`librarian.lesson.kept_local` under `expected`)
- Test: `test/bats/librarian-lesson-keep-local.bats` (new)

**Interfaces:**
- Consumes: `librarian_classifier_filename <type> <title>` (`librarian-classifier.sh`); `librarian_storage_write_proposal <key> <id> <json>`; `librarian_cli_accept <proposal_id> [cwd]`; `librarian_ulid` (`librarian-ulid.sh`); `librarian_emit`.
- Produces: CLI `lessons keep-local <id> [user|feedback|project|reference] [--title TEXT] [cwd]`. The type defaults to `project`. On success the lesson proposal has `status: "kept_local"`, `kept_local_at` and `memory_proposal_id`; the memory proposal is `accepted`; the memory file and MEMORY.md line exist; and `librarian.lesson.kept_local` is emitted once.

- [ ] **Step 1: Write the failing tests** in `test/bats/librarian-lesson-keep-local.bats`. Use `librarian-lesson-review.bats`'s setup plus `CLAUDE_PROJECT_ENCODED` pointed at a temp memory dir; check how the existing accept tests in `test/bats/librarian-cli*.bats` set the memory dir, and copy that. Cases:
  1. `keep-local <id>` on a pending lesson with claim `Export CLAUDE_SESSION_ID in skill Setup blocks.` and rationale `The Bash tool does not inherit it.`:
     - It prints `Kept <id> local as project memory <filename>.`
     - The memory file `project_export_claude_session_id_in_skill_setup_blocks.md` exists, with frontmatter `type: project` and a body equal to the claim, a blank line, then `**Why:** The Bash tool does not inherit it.`
     - MEMORY.md has a line for it.
     - The lesson's `status == "kept_local"` and its `memory_proposal_id` names a proposal whose `status == "accepted"`.
     - Exactly one `librarian.lesson.kept_local` event with `memory_type == "project"`.
  2. `keep-local <id> feedback --title "Skill setup exports the session id"`: the filename comes from the title and the type is `feedback`.
  3. `keep-local <id> lesson`: returns 1, the error names the four types, and nothing is written (no proposals in the memory proposals dir, the lesson is still pending, no event).
  4. A memory file with the target filename already exists: returns 1, the error says so and suggests `--title`, and the existing file is unchanged.
  5. A `confirmed` lesson: returns 1 and says to withdraw first. A `passed` lesson: returns 1.
  6. After keep-local, `pass`, `defer`, `nominate`, `withdraw` and `reobserve` all return 1 with "kept local" in stderr, and `lessons list` doesn't show the row.
  7. `librarian_lesson_seen` still reports the artifact as seen (it isn't re-proposed).
  8. `lessons status` prints `kept local: 1`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement `librarian_cli_lessons_keep_local`** in `librarian-cli.sh`, after `librarian_cli_lessons_pass`:

```bash
# Keep a lesson local (D1): its claim becomes a typed memory in this project,
# accepted in the same step since the person deciding is present, and the
# candidate is retired. Local knowledge then reaches memory instead of being
# passed or declined. No model call: the person picks the type.
#
# Usage: librarian_cli_lessons_keep_local <lesson_id> [type] [--title TEXT] [cwd]
librarian_cli_lessons_keep_local() {
	local lesson_id="${1:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons keep-local <lesson_id> [user|feedback|project|reference] [--title TEXT] [cwd]\n'; return 1; }
	shift
	local type="project" title="" title_given=0 cwd=""
	case "${1:-}" in user | feedback | project | reference) type="$1"; shift ;; esac
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--title) title="${2:-}"; title_given=1; shift; [[ $# -gt 0 ]] && shift ;;
			--*) printf 'unknown option: %s\n' "$1" >&2; return 1 ;;
			*)
				if [[ -z "$cwd" && ! -d "$1" ]]; then
					printf 'memory type must be one of: user, feedback, project, reference\n' >&2
					return 1
				fi
				cwd="$1"; shift ;;
		esac
	done
	if [[ "$title_given" -eq 1 && "$title" =~ ^[[:space:]]*$ ]]; then
		printf 'title is blank after trimming whitespace; omit --title to use the claim.\n' >&2
		return 1
	fi

	local key path proposal status
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id"; return 1; }
	proposal=$(jq '.' "$path") || return 1
	status=$(printf '%s' "$proposal" | jq -r '.status // ""')
	case "$status" in
		pending) ;;
		confirmed) printf 'Lesson %s is nominated; withdraw it first.\n' "$lesson_id" >&2; return 1 ;;
		*) printf 'Lesson %s is %s; only a pending lesson can be kept local.\n' "$lesson_id" "$status" >&2; return 1 ;;
	esac

	local claim rationale body filename mem_dir
	claim=$(printf '%s' "$proposal" | jq -r '.candidate.claim')
	rationale=$(printf '%s' "$proposal" | jq -r '.candidate.rationale')
	[[ -z "$title" ]] && title="$claim"
	body=$(printf '%s\n\n**Why:** %s' "$claim" "$rationale")
	filename=$(librarian_classifier_filename "$type" "$title")
	mem_dir=$(_librarian_cli_memory_dir "$cwd")
	[[ -z "$mem_dir" ]] && { printf 'Could not resolve typed memory store path.\n'; return 1; }
	if [[ -e "${mem_dir}/${filename}" ]]; then
		printf 'A memory named %s already exists; give a different --title.\n' "$filename" >&2
		return 1
	fi

	local pid now mem_proposal
	pid=$(librarian_ulid)
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	mem_proposal=$(printf '%s' "$proposal" | jq -c \
		--arg id "$pid" --arg t "$now" --arg type "$type" --arg fn "$filename" \
		--arg title "$title" --arg body "$body" --arg lid "$lesson_id" '
		{id: $id, created_at: $t,
		 source_artifact_ids: (.candidate.evidence.artifact_ids // []),
		 source_session_ids: (.candidate.evidence.session_ids // []),
		 proposed: {type: $type, filename: $fn, title: $title, body: $body,
		            description: .candidate.claim, classifier_confidence: 1},
		 conflict_state: "none", conflict_with: [], status: "pending",
		 kept_from_lesson: $lid}') || return 1
	librarian_storage_write_proposal "$key" "$pid" "$mem_proposal" >/dev/null || return 1
	librarian_cli_accept "$pid" "$cwd" >/dev/null || {
		printf 'Wrote memory proposal %s but could not accept it; the lesson stays pending. Review it with /librarian review.\n' "$pid" >&2
		return 1
	}

	local updated
	updated=$(printf '%s' "$proposal" | jq --arg t "$now" --arg pid "$pid" \
		'.status = "kept_local" | .kept_local_at = $t | .memory_proposal_id = $pid') || return 1
	librarian_lesson_write_atomic "$path" "$updated" || return 1
	librarian_emit "librarian.lesson.kept_local" "${CLAUDE_SESSION_ID:-cli}" "$(jq -cn \
		--arg l "$lesson_id" --arg p "$pid" --arg m "$type" \
		'{lesson_id: $l, proposal_id: $p, memory_type: $m}')"
	printf 'Kept %s local as %s memory %s.\n' "$lesson_id" "$type" "$filename"
}
```

Check the real names before using them: `_librarian_cli_memory_dir`, `librarian_ulid` (grep `plugins/librarian/scripts/lib/librarian-ulid.sh`) and `conflict_with`'s type in existing proposals. Adjust to what exists; don't invent helpers. If `librarian_cli_accept` already has a filename-exists guard, drop the duplicate check here only if the message is equivalent.

- [ ] **Step 4: Make `kept_local` terminal.** In `librarian-lesson-review.sh`, add a `kept_local)` arm before the `*)` catch-all in the status `case` of `_librarian_lesson_confirm_write`, `librarian_lesson_pass`, `librarian_lesson_unconfirm` and `librarian_lesson_hold` (hold's check is an `if`; add an `elif`). Each prints `Lesson <id> was kept local as a memory; it is no longer a candidate.` and returns 1. `librarian_lesson_reobserve` and `librarian_lesson_nominate` already refuse anything not pending; give `kept_local` the same message in both. In `librarian_cli_lessons_status`, add a `kept_local` count printed as `kept local: N` before `awaiting promotion`.
- [ ] **Step 5: Bus coverage and schema.** Run `npm install @onlooker-community/schema@^3.13.0`. Add `"librarian.lesson.kept_local"` to `expected` in `test/bus-coverage.json`, next to the other lesson events.
- [ ] **Step 6: Run** `npm run test:bats -- test/bats/librarian-lesson-keep-local.bats test/bats/librarian-lesson-review.bats test/bats/librarian-lesson-nominate.bats`, then `npm run test:bus`. Expected: PASS, with no rejected emissions.
- [ ] **Step 7: Commit** with `/git-workflow:commit`:

```
feat(librarian): keep a lesson local as a typed memory :house_with_garden:

Most vetoed lessons were true in the project they came from and argued
into the pool anyway. Keep local writes the claim to this project's memory,
accepted on the spot since the person is present, and retires the
candidate so it is never re-proposed.

Refs ONL-315
```

---

### Task 6: The skill walk, ADR-005, and ADR-004 superseded

**Files:**
- Modify: `plugins/librarian/skills/librarian/SKILL.md`
- Create: `plugins/librarian/docs/adr/005-evidence-not-argument-makes-a-lesson-portable.md`
- Modify: `plugins/librarian/docs/adr/004-a-model-may-assert-version-independence.md` (status line only)
- Modify: `plugins/librarian/README.md`, if it lists the lesson verbs (grep `confirm`)
- Test: `test/bats/skill-blocks-run-under-bash.bats`, `test/bats/skill-blocks-source-what-they-call.bats`

- [ ] **Step 1: SKILL.md.**
  - Frontmatter `description`: replace "confirm (with a visibility), pass, or defer, with unconfirm to take back a confirmation before the jury sees it" with "nominate (with a visibility), keep local (as a typed memory), pass, or defer, with withdraw to take back a nomination before the jury sees it".
  - Setup block: add `source` lines for `librarian-classifier.sh`, `librarian-ulid.sh`, `librarian-lesson-observe.sh` and `librarian-lesson-scope.sh`, before `librarian-cli.sh`. Update the action comment line to list `nominate <id> <visibility> [--version ENTRY=VERSION]... [--topic ENTRY]... [--claim TEXT] [--rationale TEXT]`, `keep-local <id> [type] [--title TEXT]`, `withdraw <id>` and `reobserve <id|--all>`. Remove `confirm` and `unconfirm`.
  - Lesson walk step 3: drop the `refused:` paragraph's justification framing. A `refused:` line now only explains why an old candidate waited. Keep the `held:` and `unresolved:` guidance, and add that `supplied:` lines are versions a person gave.
  - Step 4: ask the user to route the candidate: **nominate** (with a visibility), **keep local** (with a memory type, default project), **pass** or **defer**. Say what each means in one line each: nominate sends it to the jury toward sharing; keep local makes it a memory in this project only; pass declines it for good; defer leaves it queued.
  - Step 5, rewritten:
    - **nominate** → `librarian_cli lessons nominate <id> <visibility>`. It requires a visibility. If `show` lists `unresolved:` entries, ask the user about each one before calling: is it a tool with a version they know (`--version ENTRY=VERSION`, in their words, never guessed), or a concept that belongs in topics (`--topic ENTRY`)? A date or other non-semver version is kept as evidence but gives no range; if every entry is like that, nominate refuses, and keep local is likely the better fit. If nominate says the versions were never read, run `librarian_cli lessons reobserve <id>` and show the candidate again.
    - `--claim` and `--rationale` keep the ONL-307 paragraph, with "confirm" changed to "nominate" and "unconfirm" to "withdraw".
    - **keep local** → `librarian_cli lessons keep-local <id> <type> [--title TEXT]`. Ask for the type (default `project`). Offer `--title` when the claim is long. It writes the memory file at once, so treat it like accepting a memory proposal: the user says yes first.
    - **pass** and **defer** are unchanged.
  - Add a short paragraph before the walk: if many rows say `needs versions` or the queue predates this release, offer `librarian_cli lessons reobserve --all` first. It is free and re-reads every pending candidate's versions.
  - Replace the `unconfirm` paragraph with `withdraw`. Replace `lessons list --confirmed` with `lessons list --nominated` throughout.
  - "Which decisions hold when the unattended path is on": replace "can confirm a parked candidate on a model's justification" with "can still confirm a versioned or no-tool candidate whose entries all resolved (the justify path is retired in a later release)". `defer` and `withdraw` hold a candidate, and a later `nominate` clears the hold.
  - The judge walk keeps its steps. Its wording "confirmed candidates" becomes "nominated candidates", but status values in commands and JSON stay `confirmed`. Say so once: "a nominated lesson's status reads `confirmed`".
  - Rules at the bottom: "Never confirm a lesson on the user's behalf without an explicit visibility" becomes "Never nominate…". Add: "Never keep a lesson local on the user's behalf: it writes a memory file loaded into every future session."
- [ ] **Step 2: ADR-005.** Use ADR-004's header format: Status Accepted, today's date, Deciders Meagan, Tags `librarian, lessons, evidence, reversal`, plus `Supersedes: ADR-004`. Sections: Context and Problem Statement (the store table and the ONL-311 attempts table from the spec's Problem section, summarized in about three paragraphs with the numbers kept), Decision (D1–D9, one short paragraph each, in the spec's words where they're already plain), Consequences (good: no version argument anywhere on the portable path, and local knowledge reaches memory; bad: a hosted service versioned only by date can't be nominated until the spec's open question 2 is settled; the justify path still runs until step 5; ONL-198's review changes subject), and Rollout (the six steps, marking 1–4 done). Link the spec. Keep it under about 150 lines.
- [ ] **Step 3: ADR-004.** Change `- Status: Accepted` to `- Status: Superseded by [ADR-005](005-evidence-not-argument-makes-a-lesson-portable.md)`. Change nothing else.
- [ ] **Step 4: Run** `npm run test:bats -- test/bats/skill-blocks-run-under-bash.bats test/bats/skill-blocks-source-what-they-call.bats`, then the full `npm run test:ci`. Expected: PASS, apart from the known macOS-only failure in `librarian-author-key.bats` ("ACL-only grant"). Report it; don't fix it.
- [ ] **Step 5: Commit** with `/git-workflow:commit`:

```
docs(librarian): walk lessons by nominate and keep local, and record why :scroll:

ADR-005 supersedes ADR-004: a lesson becomes portable because evidence
shows it travels, not because a model or a person argues that it does. The
skill walk drops confirm and its justification prompt for the actions that
need no argument.

Refs ONL-315
```

- [ ] **Step 6: Open the PR** with `/git-workflow:pr`. Title: `feat(librarian): nominate or keep local a lesson instead of confirming it`. The body names onlooker's 2.3.0 PR and the schema 3.13.0 PR as prerequisites, says the on-disk status is still `confirmed`, and says the 53-candidate walk follows the merge (`lessons reobserve --all`, then `/librarian lessons`). It uses `Closes ONL-315` and is checked after the merge, because auto-close is unreliable.
