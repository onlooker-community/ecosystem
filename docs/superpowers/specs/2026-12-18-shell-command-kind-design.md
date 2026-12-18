# Shell command kind: design

Status: proposed, awaiting approval. Phase 1 only — nothing here is built yet.

## Problem

`tool.shell.exec` carries `command`, `exit_code`, `duration_ms`,
`working_directory` and `blocked`. Nothing says what kind of command ran, so
every consumer that cares re-derives it from the raw string, each its own way:

- assayer (`plugins/assayer/scripts/lib/assayer-verify.sh`) lowercases the
  command and does a substring `contains` for `test`, `build`, `lint`, `tsc`,
  `typecheck`, `types`. `echo "tests pass"`, `ls test/` and
  `git commit -m "fix build"` all match; `pytest`, `vitest`, `cargo clippy`
  and `ruff check` match only by accident of spelling, or not at all.
- inspector never classifies a command. Its Bash path asks git which files
  moved and lints those; its `checks` config names the commands it runs
  itself, per file extension, all as `kind: "lint"`.
- The hosted feed and counsel see only event types and counts, so "the agent
  ran the tests four times" is not answerable from a session summary.

There is no shared classifier. This designs one.

## What already exists to reuse

Two shell-line splitters exist. The brief is to reuse one, not write a third.

| | cue (`plugins/cue/scripts/lib/cue-match.jq`) | customs (`plugins/customs/scripts/lib/customs-destructive.sh`) |
|---|---|---|
| Language | jq, one `jq` process per call | pure bash, no subprocess |
| Output | text segments | the **words** of each simple command, in execution order |
| Quotes | quoted spans are deleted | quotes removed, quoted text kept as one word |
| `bash -c "…"`, `eval`, heredoc fed to a shell | lost (quoted text is deleted) | read as commands, depth 1 |
| `$( … )`, backticks, `( … )` | left in the segment text | read as commands, before the command holding them |
| Heredoc body that is not fed to a shell | dropped | text, not a command |
| Env prefixes, `sudo`, `env`, `command`, `exec`, `nohup`, `time`, `\rm`, `/bin/rm`, `{ if do !` | not handled | stripped to the real command word (`_customs_dx_emit`) |
| Contract | shared vectors with onlooker's JS matcher (`plugins/cue/vectors/trigger-match.json`, drift-tested) | `customs-destructive-parse.bats` and friends |
| Cost on large input | jq regex | byte walk; a 24KB commit message was the measured case |

**Decision: reuse customs' parser.** Classification is a question about the
command word and its arguments, which is exactly what customs produces and
cue does not. Cue deletes quoted spans, so `npm run "test"` becomes `npm run`
and `bash -c "pnpm test"` becomes `bash`. Cue's vectors are a cross-repo
contract for trigger regexes; bending them to suit classification would put
onlooker's JS matcher in scope. And customs already strips the wrappers that
would otherwise be the classifier's job.

### Making customs' parser shareable

The parser lives inside customs, and the substrate cannot source a plugin.
Phase 2 moves the parsing half of `customs-destructive.sh` (the walk, its
helpers and `_customs_dx_emit`, roughly lines 1–538) into a canonical
`scripts/lib/onlooker-shell-parse.sh`, added to `ON_DEMAND_LIBS` and vendored
into customs with `scripts/sync-shared-libs.sh --adopt`. Customs' rm/git
rules stay in `customs-destructive.sh` and source the vendored parser.

- Public names become neutral: `onlooker_shell_parse <text>` fills
  `ONLOOKER_SH_CMDS`, `ONLOOKER_SH_DEPTHS` and `ONLOOKER_SH_SCOPES`, words
  joined by `ONLOOKER_SH_SEP` (`\x1f`). Customs' call sites are renamed in the
  same change.
- Behavior must not move. The existing `customs-destructive-*.bats` files are
  the pin: they keep passing with only the function and variable names
  changed. A diff of those test files in review should show renames only.
- `shared-lib-vendoring.bats` then keeps the two copies byte-identical.

This is a change to customs. It is the price of not writing a third splitter,
and it is called out here so it is approved, not discovered.

## The classifier

`scripts/lib/onlooker-shell-kind.sh`, pure bash, also in `ON_DEMAND_LIBS`
(substrate is the first user; assayer and inspector can adopt it later).

```
onlooker_shell_kinds <command>
    prints the kinds, comma-separated, in order of first appearance
    always prints at least one kind; exits 0
onlooker_shell_kinds_overrides <json>
    loads the project's `shell_kinds` overrides, once per process
```

(Changed during Phase 2: the first draft passed the overrides as JSON on
every call. bash 3.2, which is `/bin/bash` on macOS, has no associative
arrays, so reading JSON per call would cost a `jq` process on every Bash call.
The overrides are read once into plain strings instead, and the classify
path stays free of subprocesses.)

### Kinds

A fixed enum: `test`, `lint`, `typecheck`, `build`, `install`, `other`.
Formatting, deploys, dev servers, git and everything else are `other`. A fixer
(`eslint --fix`, `ruff check --fix`, `npm run lint -- --fix`) is still `lint`:
it ran the linter.

### A chain gets a list

`cd web && pnpm install && pnpm build` ran an install and a build; a single
kind would have to drop one of them. So the result is a list:

- one entry per distinct kind, in order of first appearance;
- `other` appears only when no command in the line has another kind. `cd x &&
  pnpm test` is `[test]`, not `[other, test]`: listing the `cd` says nothing a
  consumer can use, and "did a test run" stays a membership check;
- never empty.

Known limit, stated rather than solved: `exit_code` belongs to the whole line,
so for `pnpm lint && pnpm test` a failure cannot be pinned on one of the two.
A consumer that needs that must run commands separately; the field does not
pretend otherwise.

### Algorithm

1. **Prefilter.** A single bash `[[ =~ ]]` over the raw line for any word
   from the tool and wrapper tables below (plus configured names). No match:
   print `other` without parsing. Most Bash calls (`ls`, `git status`, `cat`,
   `grep`) leave here, which is the same trick `customs_destructive_maybe`
   uses and for the same reason: this runs on every Bash call.
2. **Parse** with `onlooker_shell_parse`. Every simple command counts,
   including those at depth 1 (`bash -c`, `eval`, a heredoc fed to a shell)
   and inside `$( … )`, because they run. Heredoc bodies that are only text,
   quoted strings and comments are never commands, which is what makes
   `echo "pnpm test"` and `git commit -m "make test pass"` come out `other`.
3. **Unwrap** each command. The parser has already removed assignments
   (`CI=1`), `sudo`, `env`, `command`, `exec`, `nohup`, `time`, path prefixes
   and shell keywords. The classifier additionally skips:
   - `timeout [opts] <duration>`, `nice [-n N]`, `xvfb-run [opts]`,
     `dotenv [opts] --`;
   - exec-style runners, classifying the command they run: `npx`, `pnpx`,
     `bunx`, `npm exec`, `pnpm exec`, `pnpm dlx`, `yarn dlx`, `yarn exec`,
     `uv run`, `poetry run`, `pipenv run`, `bundle exec`, `mise exec --`,
     `mise x --`, `python -m` / `python3 -m` (the module is the tool:
     `python -m pytest`).
   Options before the inner command are skipped (`npx --yes vitest`,
   `uv run --with x pytest`).
4. **Task runners**, where the task name decides:
   `npm run X` / `npm X` for npm's own lifecycle aliases (`test`, `t`, `ci`
   → see table), `pnpm [run] X`, `yarn [run] X`, `bun run X`, `deno task X`,
   `mise run X` / `mise r X`, `make [X…]`, `just X`, `task X`, `turbo [run] X`,
   `nx run proj:X` / `nx X proj`, `rake X`. Workspace and filter options are
   skipped (`pnpm --filter web build`, `pnpm -r test`, `npm run -w api lint`,
   `turbo run build --filter=web`). Several targets (`make lint test`) give
   each its kind.
5. **Name rules** for a task name, after `overrides.tasks` (exact match) is
   consulted:
   - `test`, `tests`, `spec`, `e2e`, `unit`, or any of those followed by
     `:` `.` `_` `-` (`test:unit`, `test-e2e`) → test. `testing-utils` is not
     (`test` must end at a separator).
   - `lint`, `lint:*`, `eslint`, `stylelint`, `check-format`, `format:check`
     → lint.
   - `typecheck`, `type-check`, `types`, `tsc`, `check-types`,
     `typecheck:*` → typecheck.
   - `build`, `build:*`, `compile` → build.
   - bare `make` with no target → build.
   - anything else → other (`dev`, `start`, `ci`, `check`, `clean`).
   `check` and `ci` are deliberately `other`: projects use them for
   everything from typecheck to the full pipeline. Config can say which.
6. **Direct tools**, looked up by command word (after `overrides.commands`,
   exact match):

   | Kind | Command word, and the subcommand or flag where it matters |
   |---|---|
   | test | `jest`, `vitest` (not `vitest bench`), `mocha`, `ava`, `tap`, `bats`, `pytest`, `py.test`, `tox`, `nox`, `rspec`, `phpunit`, `playwright test`, `cypress run`, `node --test`, `bun test`, `deno test`, `go test`, `cargo test`, `cargo nextest`, `swift test`, `dotnet test`, `mix test`, `ctest`, `gradle test`/`check`, `./gradlew test`, `mvn test`/`verify`, `python -m unittest` |
   | lint | `eslint`, `oxlint`, `biome lint`/`check`/`ci`, `ruff check`, `ruff` (bare), `flake8`, `pylint`, `shellcheck`, `golangci-lint`, `go vet`, `staticcheck`, `rubocop`, `stylelint`, `markdownlint`, `hadolint`, `actionlint`, `cargo clippy`, `prettier --check`/`--list-different`, `cargo fmt --check`, `gofmt -l` |
   | typecheck | `tsc --noEmit`/`-noEmit`, `vue-tsc --noEmit`, `mypy`, `pyright`, `basedpyright`, `cargo check`, `flow check`, `srb tc` |
   | build | `tsc` (any other form), `tsup`, `esbuild`, `rollup`, `webpack`, `vite build`, `next build`, `astro build`, `nuxt build`, `cargo build`, `go build`, `swift build`, `dotnet build`, `gradle build`/`assemble`, `mvn package`/`compile`/`install`, `docker build`, `docker buildx build`, `bazel build` |
   | install | `npm install`/`i`/`ci`/`add`, `pnpm install`/`i`/`add`, `yarn` (bare) /`install`/`add`, `bun install`/`add`, `pip install`, `pip3 install`, `uv pip install`, `uv sync`, `uv add`, `poetry install`/`add`, `pipenv install`, `bundle install`, `bundle` (bare), `gem install`, `cargo install`, `cargo fetch`, `go mod download`, `go get`, `composer install`/`require`, `brew install`/`bundle`, `mise install`, `mise use`, `apt install`, `apt-get install` |

   `tsc` is split on `--noEmit` because the same word is a project's build in
   one repo and a typecheck in another; the flag is what tells them apart.
   `npm ci` is install, not a CI run.

### Per-project extension

Defaults ship in the substrate's `config.json` under a new top-level key, and
a project overrides them through `.claude/settings.json` like any other
substrate setting (ADR-004's layering, so a worktree sees its branch's copy):

```json
"shell_kinds": {
  "enabled": true,
  "tasks": { "ci": "test", "check": "typecheck", "verify": "test" },
  "commands": { "test.sh": "test", "rspec-all": "test", "deploy": "other" }
}
```

- `tasks` maps a task name given to any task runner in step 4 to a kind.
  Consulted before the name rules, so it can also demote one (`"build":
  "other"` in a repo where `make build` deploys).
- `commands` maps a command word, as a basename (the parser strips paths:
  `./scripts/test.sh` is `test.sh`), to a kind. Consulted before the tool
  table.
- Values must be one of the six kinds. Anything else is dropped when the
  config is read, not used: a typo must not become a new enum value on the
  bus.
- Shipped defaults are empty maps; `enabled: false` emits no field at all.
- Configured names join the prefilter, or a configured `./ci.sh` would never
  be parsed.

Open question for Phase 2: the substrate does not use `config_load_plugin`
today (prompt rules have their own files), and one more jq pass on every Bash
call is not free. Phase 2 measures the hook before and after against
`hook-health.jsonl`, and caches the merged `shell_kinds` per project the way
`onlooker_project_resolve_cached` caches the project key if the pass shows up.

## Where it runs

`tool.shell.exec` is built in Node (`mapHookInputToCanonical`, `case 'Bash'`
in `scripts/lib/onlooker-event.mjs`), called from bash by
`onlooker_event_from_hook` (`scripts/lib/onlooker-schema.sh`) for
`tool-history-tracker.sh`. The classifier is bash, so it runs in
`onlooker_event_from_hook` when `tool_name` is `Bash`, and hands its result to
Node the way `ONLOOKER_TURN_NUMBER` already goes: an environment variable,
`ONLOOKER_SHELL_KINDS=test,build`. The mapper splits it, keeps only enum
members, and sets `payload.kinds` when the list is non-empty. A classifier
failure leaves the variable unset and the event goes out without the field:
fail soft, never block (ADR-005).

Not a JS port. Two implementations of the same table would drift, and the
bats table is the contract the brief asks for. If the Node side ever needs to
classify on its own, it gets a vector file shared with the bats test, the way
cue's matcher shares its vectors.

## Schema change (for the schema package, not emitted until published)

Proposed pull request text for `onlooker-community/onlooker`,
`packages/schema`:

> **feat(schema): say what kind of command a `tool.shell.exec` ran**
>
> `tool.shell.exec` gains an optional `kinds` field: the kinds of command the
> line ran, from a fixed set, so consumers stop re-deriving "was that a test
> run?" from the raw command with substring matches.
>
> - `schemas/payload/tool.json`, `tool.shell.exec.properties`:
>   ```json
>   "kinds": {
>     "type": "array",
>     "minItems": 1,
>     "uniqueItems": true,
>     "items": { "type": "string", "enum": ["test", "lint", "typecheck", "build", "install", "other"] }
>   }
>   ```
> - `src/types.ts`: `export type ShellCommandKind = "test" | "lint" |
>   "typecheck" | "build" | "install" | "other";` and `kinds?:
>   ShellCommandKind[]` on `ToolShellExecPayload`; export the type from
>   `index.ts`.
> - Tests: a payload with `kinds: ["install", "build"]` validates; empty
>   array, a duplicate, and an unknown kind are each rejected; a payload
>   without `kinds` still validates.
> - Optional and additive, so a **minor** release. The event's role does not
>   change (`observed`).
> - Order is first appearance in the command line; `other` appears only
>   alone. Both are documented on the field.

Sequencing: that release must be published, and the ecosystem's
`@onlooker-community/schema` dependency bumped to it, before the mapper sets
`kinds`. Until then `tool.shell.exec` payloads are `additionalProperties:
false`, so `test:bus` would reject every Bash event. ONL-193's 4.0.0 is ahead
of it in the queue, so this lands as 4.1.0 at the earliest.

## Testing (Phase 2)

`test/bats/onlooker-shell-kind.bats`, table-driven: one array of
`command<TAB>expected` rows, one loop, a failure names the row. At least 40
rows across these groups (examples, not the full table):

| Group | Command | Expected |
|---|---|---|
| direct | `pytest -k smoke` | test |
| direct | `cargo clippy -- -D warnings` | lint |
| direct | `npx tsc --noEmit` | typecheck |
| direct | `npx tsc -p tsconfig.build.json` | build |
| direct | `pip install -r requirements.txt` | install |
| runner | `npm test` | test |
| runner | `pnpm run test:unit` | test |
| runner | `pnpm --filter web build` | build |
| runner | `make` | build |
| runner | `make lint test` | lint,test |
| runner | `mise run typecheck` | typecheck |
| runner | `npm run testing-utils` | other |
| runner | `npm ci` | install |
| wrapper | `CI=1 timeout 300 pnpm exec vitest run` | test |
| wrapper | `uv run --with pytest-xdist pytest -n 4` | test |
| wrapper | `python -m mypy src` | typecheck |
| wrapper | `sudo -E make install` | other |
| chain | `cd web && pnpm install && pnpm build` | install,build |
| chain | `pnpm test 2>&1 \| tail -40` | test |
| chain | `rm -rf node_modules; npm ci && npm test` | install,test |
| nested | `bash -c "pnpm lint"` | lint |
| nested | `bash <<'EOF'` / `pytest` / `EOF` | test |
| nested | `echo $(go test ./...)` | test |
| false positive | `echo "pnpm test"` | other |
| false positive | `git commit -m "make the tests pass"` | other |
| false positive | `grep -rn "pytest" .` | other |
| false positive | `ls test/` | other |
| false positive | `cat <<EOF > notes.md` / `run pnpm test` / `EOF` | other |
| false positive | `# pnpm test` | other |
| false positive | `NODE_ENV=test node server.js` | other |
| false positive | `vim test.sh` | other |
| config | `npm run ci` with `tasks: {ci: test}` | test |
| config | `./scripts/test.sh` with `commands: {test.sh: test}` | test |
| config | `make build` with `tasks: {build: other}` | other |
| config | `npm run ci` with `tasks: {ci: tests}` (invalid kind) | other |

Plus, outside the table: the prefilter returns `other` without calling the
parser (asserted by stubbing it); the mapper sets `kinds` from
`ONLOOKER_SHELL_KINDS`, drops unknown members, and omits the field when the
variable is empty or unset; the customs parse tests still pass after the
extraction; `shared-lib-vendoring.bats` covers the new libs; a latency check
on a 24KB heredoc commit message.

Bus coverage: `tool.shell.exec` is already `expected`; nothing is added to
the manifest. `docs/data-and-cost.md` gains a line under the ecosystem row's
"What's stored": the kind of each shell command, derived locally, never the
output.

## Where assayer and inspector could adopt it (not changed here)

- **assayer**: `assayer_classify_claim`'s `keywords` substring match becomes a
  kind match: `tests_pass` → commands whose kinds contain `test`,
  `lint_clean` → `lint`, `types_check` → `typecheck`, `build_succeeds` →
  `build`. Removes the `echo "tests pass"` and `ls test/` false
  corroborations. `command_keyword` from the model stays as a fallback for
  `generic` claims. It could read `kinds` from the events or call the lib on
  `assayer_collect_commands`' output.
- **inspector**: its Bash pre-check could skip the git diff when the kinds are
  `test`, `typecheck` or `lint` only, since those do not change source files
  (an install or a build can, through lockfiles and generated code). And its
  per-extension `checks` entries, which hardcode `kind: "lint"` for bare argv
  arrays, could derive the kind from the argv with the same lib, so a
  configured `mypy` check reports as typecheck.

## Phase 2 order

1. Schema PR (text above), released.
2. Extract `onlooker-shell-parse.sh` from customs, vendor it back; customs
   tests unchanged apart from names.
3. `onlooker-shell-kind.sh` and its bats table, red first.
4. Wire `onlooker_event_from_hook` and the mapper; bump the schema
   dependency; `docs/data-and-cost.md`.
5. Measure the tracker hook before and after in `hook-health.jsonl`.

## Decisions for approval

1. Reuse customs' parser by extracting it to `scripts/lib`, which renames its
   functions inside customs.
2. `kinds` is a list in order of first appearance, with `other` only alone.
3. `check` and `ci` are `other` by default, left to project config.
4. `tsc` is typecheck with `--noEmit` and build without.
5. Bash classifier in the hook with an env-var hand-off to Node, not a JS
   port.
