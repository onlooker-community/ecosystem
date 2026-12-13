# Event Log Secret Redaction Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Values matching the shared secret pattern set are redacted from every string leaf of every event payload before it reaches `logs/onlooker-events.jsonl` or `session-history/`. People can also scrub what is already there. Known scope gap: matching looks only at each string value, never at the object key it sits under. In `{"api_key": "opaquevalue"}` the value matches no token shape and carries no `KEY=` context of its own, and the key that would flag it is never checked, so it reaches disk.

**Architecture:** The secret patterns move out of the python heredoc into `scripts/lib/onlooker-secret-patterns.json`. The python lib reads that file, and so does a new zero-dependency JS module that `buildCanonicalEvent` calls on every payload. Redacting at the envelope covers every writer at once: `emit-from-hook`, `emit`, `emit-batch`, assayer, and the prompt excerpt. A one-off script reuses the same module to rewrite the existing stores.

**Tech Stack:** Node 26 (ESM, no runtime deps), bash, python3 (existing lib), bats, `node --test`.

**Spec:** Linear ONL-348 (bead pulled via `bd linear pull ONL-348`). Decisions settled with Meagan on 2026-12-13: one JSON pattern file shared by both languages, and redaction of **every string leaf of every payload** (not a field allowlist).

## Global Constraints

- One pattern list. `scripts/lib/onlooker-secret-patterns.json` is the only place a pattern is written; python and JS both read it.
- The placeholder is `[REDACTED:secret]`, unchanged from the python lib.
- The emitter keeps zero runtime dependencies (`onlooker-event.mjs:10-16`). The new module is a sibling file under `scripts/lib/`, imported relatively.
- Only `payload` is redacted. Envelope fields (`session_id`, `machine_id`, `project`, …) are never touched.
- `redacted: true` on an event exactly when at least one substitution changed the payload bytes; otherwise `false`. See Design Decision 2 for what "changed" means.
- The scrub script defaults to a dry run. It writes only with `--apply`. Previews go to Meagan, not to a subagent (memory: irreversible-steps-need-human-eyes).
- Run bats through `npm run test:bats` or `scripts/test/run-bats.sh <file>` with `ONLOOKER_VALIDATE=1`, never bare `bats` (memory: bare-bats-skips-schema-validation).
- Commits go through `/git-workflow:commit`. Each vendored copy changes in the same commit as its canonical file.

## Design Decisions

These resolve five cross-cutting issues that must be settled before Task 2 can be implemented.

### Decision 1: Keep the KV closing-quote quirk; document parity

The existing Python KV pattern `([A-Za-z0-9_]*(?:KEY|SECRET|TOKEN|PASSWORD|PASSWD)[A-Za-z0-9_]*"?\s*[:=]\s*"?)\S+` eats the closing quote when input is a JSON-style pair like `"name": "value"` — the closing `"` is non-whitespace and therefore consumed by `\S+`, leaving the closing quote absent in the output. This is today's Python behavior.

**Decision:** The JS implementation keeps exact parity; `\S+` in the JS regex consumes the closing quote in the same way. `test/bats/onlooker-secret-patterns.bats:73-80` already tolerates this behavior with a trailing glob: `[[ "$out" == '"name": "[REDACTED:secret]'* ]]`. The parity test in Task 2 must use the same trailing-match tolerance for the JSON-style KV shape.

**Rationale for not fixing it:** The pattern is vendored into customs, lineage, and historian. Any fix changes the redacted output shape for every plugin that calls the lib, including their existing tests. The imperfect output is a cosmetic issue (a missing closing quote) not a secret-leakage issue. A behavioral fix is deferred until it can be coordinated across all three vendored plugins.

**Blast radius note:** Any future fix must update `onlooker-secret-patterns.json`, re-vendor it into the three plugins, and update the parity test.

### Decision 2: Count only real byte changes (idempotency)

When already-redacted text is processed a second time, the KV pattern can find a match whose replacement produces the same bytes as the input — no actual change — but the current Python `KV_PATTERN.finditer` path counts the match and increments `count`. That means a second redaction pass reports `count > 0` and would set `redacted: true` on an event that was already clean. The scrub's `lines_changed` counter has the same problem.

**Decision:** Count per match, not per call. The KV substitution uses a replacement function that adds 1 only when its replacement (`group(1) + placeholder`) differs from the matched text. So in `A_TOKEN=plain B_TOKEN=[REDACTED:secret]`, the count is 1, not 2. Token patterns keep counting every match, because the placeholder can't match any token shape (`[` is outside every token character class). Python and JS use the same rule. This makes redaction idempotent: running it twice on the same text yields `count === 0` on the second pass.

Add this invariant to the test suite as `@test "redacting already-redacted text reports zero count"` in both `onlooker-secret-patterns.bats` and `test/node/onlooker-redact.test.mjs`.

### Decision 3: Guard URL-parsing against Node < 18.17

`URL.canParse` was added in Node 18.17.0. `package.json` declares `"engines": {"node": ">=18"}` (`package.json:52`), which includes 18.0.0–18.16.x where `URL.canParse` is absent. The dev machine runs Node 26.1.0 (`mise.toml:2`), so a `URL.canParse` call would never throw locally but would throw on the floor the engines field allows. Under fail-closed, a thrown exception during redaction drops the event.

**Decision:** A string counts as a URL when it matches `^[A-Za-z][A-Za-z0-9+.-]*:\/\/\S+$` **and** `new URL(text)` does not throw. Requiring `://` matters because WHATWG parsing accepts `node:fs`, `npm:test` and `tmux:new-session` as URLs, which would put the encoded placeholder into ordinary commands. `new URL()` is available across all Node 18.x versions. Do not raise the engines floor; there is no other 18.17+ API in the new code. Record this in a code comment so a future author knows why the static method was not used.

### Decision 4: Acknowledge ADR-005 conflict; add ADR-007

ADR-005 (`docs/adr/005-runtime-emitter-fails-open.md`) makes fail-open the governing principle for the runtime emitter: "A telemetry pipeline that deletes everything when a dependency is missing is worse than one that records a slightly-off event." The secret redaction module inverts this for one specific failure mode — a missing or unreadable `onlooker-secret-patterns.json` drops the event rather than emitting it unredacted.

**Decision:** Add ADR-007 (`docs/adr/007-secret-redaction-fails-closed.md`) that carves a narrow exception. ADR-007's framing: fail-open is correct for schema drift (a slightly-off envelope is recoverable), but wrong for secret leakage (an unredacted secret in a log is not recoverable after the fact). When the pattern file is missing or unreadable, the emitter drops the event and prints a message to stderr. ADR-005 continues to govern all other emitter failures.

**Surfacing silent drops:** Hook stderr from the Node process passes through the calling bash function and is silently dropped by most hooks' `exit 0` path. From `docs/architecture.md:91`: "most hooks treat empty output as a skip rather than a hard error, so some validation failures may be silent unless the caller explicitly checks exit status." Therefore: (a) add a node test that the JSON file is present beside the emitter in the repo, so a missing JSON is a CI build failure before any release; and (b) ADR-007 notes that silent loss is real in production and mitigated by shipping the file with the emitter, not by any in-process signal.

### Decision 5: State the scrub's residual race window honestly

A file opened with `O_APPEND` by an active hook writer targets the inode, not the filename. After `rename(tmp, original)`, any writer with the old inode open continues appending to it; those bytes go to the orphaned inode and are lost. The `beforeRename` test covers only the window between the snapshot and the final tail copy, not the window after the final tail copy and rename.

**Decision:** The scrub accepts this residual window. It does not attempt to hold open a file descriptor to the old inode and re-read it after rename, because that loop adds significant complexity for a one-off migration tool. Instead: (a) `--apply` warns on stderr when any file under `$ONLOOKER_DIR/session-trackers/` was modified in the last 10 minutes. Trackers are pruned only after 48h (`onlooker-store-prune.mjs:31`), so a bare "any file exists" check would fire every time. (b) The docs and Task 4 state explicitly that `--apply` must be run when no session is writing to the log.

**Partial final lines:** The file is split on `\n`. A final fragment with no trailing `\n` can never be completed in the new file, because its writer holds the old inode. The scrub redacts it as text, terminates it with `\n` so the next append starts a fresh line, and counts it in the report as `partial_lines`.

---

## Review Focus

1. **A secret in a WebFetch URL's query string.** `tool.web.fetch.url` is `format: "uri"`, and brackets make it invalid. When the original string parses as an absolute URL (`://` plus a `new URL` that doesn't throw, per Decision 3), use `encodeURIComponent('[REDACTED:secret]')` as the placeholder. The event must still validate. Test in Task 2.
2. **The pattern file is missing or unreadable at emit time.** Redaction fails closed per Decision 4: the emitter writes nothing for that event and prints a reason to stderr. A bats test in Task 1 keeps the file vendored beside the `.sh`, and Task 2 adds a node test that the ecosystem copy sits beside the emitter. ADR-007 documents the design choice.
3. **Nested payloads and arrays.** Strings inside arrays and nested objects (e.g. `inspector` lint output, `command_args`) are redacted too. Numbers, booleans and null pass through unchanged. Test in Task 2.
4. **Torn or non-JSON lines in an existing log.** ONL-301 left torn lines on disk. The scrub runs string redaction over the raw line instead of skipping it, and leaves the line otherwise as it was. Test in Task 3.
5. **A hook appending while the scrub rewrites a file.** Appends take no lock. Before renaming, the scrub copies (and redacts) any bytes added after its snapshot. The residual window after the final tail copy is accepted per Decision 5. Test in Task 3.

Known and accepted: Python's `\b` is Unicode-aware and JS's is ASCII-only, so a key glued to a non-ASCII letter is redacted by JS and not by python. Since JS is the stricter of the two, the parity test covers ASCII input only.

---

### Task 1: Move the patterns into a shared JSON file

**Files:**
- Create: `scripts/lib/onlooker-secret-patterns.json`
- Modify: `scripts/lib/onlooker-secret-patterns.sh` (python reads the JSON; header comment says where the patterns live now; python `redact()` updated for Decision 2 idempotency)
- Modify: `scripts/sync-shared-libs.sh:30` (add `onlooker-secret-patterns.json` to `ON_DEMAND_LIBS`). Note: `sync-shared-libs.sh` checks for the `_ONLOOKER_LIB_FINGERPRINT=` marker before stamping a copy; JSON files will never have that marker, so the fingerprint-stamp step is silently skipped for `.json` entries. The file is still copied and drift-checked correctly — the stamp is advisory and not required.
- Vendored by the sync script: `plugins/{customs,lineage,historian}/scripts/lib/onlooker-secret-patterns.{sh,json}`. Customs sources the `.sh` via `${PLUGIN_ROOT}/scripts/lib/onlooker-secret-patterns.sh`; historian and lineage source it via a `${BASH_SOURCE[0]}`-relative path.
- Test: `test/bats/onlooker-secret-patterns.bats`, `test/bats/shared-lib-vendoring.bats`

**Interfaces:**
- Produces: the JSON shape every later task reads:
  ```json
  {
    "placeholder": "[REDACTED:secret]",
    "tokens": [{ "kind": "aws_access_key_id", "pattern": "\\bAKIA[0-9A-Z]{16}\\b", "flags": "" }, …],
    "kv": { "pattern": "([A-Za-z0-9_]*(?:KEY|SECRET|TOKEN|PASSWORD|PASSWD)[A-Za-z0-9_]*\"?\\s*[:=]\\s*\"?)\\S+", "flags": "i" }
  }
  ```
  `tokens` keeps today's order, since the order matters. `flags` is `""` or `"i"`. Bearer becomes `"Bearer\\s+[A-Za-z0-9._\\-+/=]{20,}"` with `"i"`. Its character class already covers both cases, so this is equivalent to today's `(?i:Bearer)` and portable to JS.
- The `.sh` interface (`onlooker_redact_secrets`, `onlooker_detect_secrets`) is unchanged.

- [ ] **Step 1: Write the failing tests**
  - In `onlooker-secret-patterns.bats`: `@test "fails closed when the pattern file is missing"`. Copy the `.sh` alone into `$BATS_TEST_TMPDIR`, source it, run `onlooker_redact_secrets` on a payload carrying a secret token, and assert empty stdout.
  - In `onlooker-secret-patterns.bats`: `@test "redacting already-redacted text reports zero count"` (Decision 2). Feed a string that has already been redacted (placeholder in place of the original secret) through `onlooker_redact_secrets` and assert `count === 0`. Test both a token-replaced string and a KV-replaced string. These tests fail today because the Python `KV_PATTERN.finditer` path counts the match even when bytes are identical.
  - In `shared-lib-vendoring.bats`: `@test "every plugin that vendors onlooker-secret-patterns.sh vendors its json"`, looping over `plugins/*/scripts/lib/onlooker-secret-patterns.sh` and asserting the sibling `.json` exists. A new explicit test is required because the existing `every plugin that sources an on-demand lib vendors a copy of it` guard only matches `source "$PLUGIN_ROOT/scripts/lib/..."` lines; no bash script ever `source`s a JSON file, so the existing guard would not catch a missing `.json` copy.
- [ ] **Step 2: Run and confirm both fail.** `scripts/test/run-bats.sh test/bats/onlooker-secret-patterns.bats test/bats/shared-lib-vendoring.bats` → the new tests FAIL. The redaction test fails because the patterns are still inline. The idempotency test fails because Python currently counts matched-but-unchanged substitutions.
- [ ] **Step 3: Implement.** Write the JSON. In the heredoc, load it from `"$(dirname "${BASH_SOURCE[0]}")/onlooker-secret-patterns.json"`, passed as a third argv. Compile with `re.IGNORECASE` when `flags == "i"`. Any load error leaves stdout empty, as the existing fail-closed path does. Apply Decision 2: Python's `redact()` does the KV sub with a replacement function that counts a match only when its replacement differs from the matched text. Add the JSON to `ON_DEMAND_LIBS`, copy it by hand into the three plugins that vendor the `.sh` (on-demand libs are never created by the sync), then run `scripts/sync-shared-libs.sh`.
- [ ] **Step 4: Run and confirm pass.** Same command → all PASS, including every existing shape and detection test, unchanged. `scripts/sync-shared-libs.sh --check` → `all vendored copies match`.
- [ ] **Step 5: Commit** (`refactor(ecosystem): …`, vendored copies included).

### Task 2: Redact every payload string in the emitter

**Files:**
- Create: `scripts/lib/onlooker-redact.mjs`
- Create: `docs/adr/007-secret-redaction-fails-closed.md` (Decision 4)
- Modify: `scripts/lib/onlooker-event.mjs` (`buildCanonicalEvent`, lines 102-152; remove the hardcoded `redacted: false` at :129)
- Test: `test/node/onlooker-redact.test.mjs` (new), `test/bats/tool-history-tracker.bats`, `test/bats/user-prompt-submit-tracker.bats` (drives `scripts/hooks/turn-tracker.sh`), `test/bats/assayer-events.bats`

**Interfaces:**
- Consumes: the Task 1 JSON, read from `new URL('./onlooker-secret-patterns.json', import.meta.url)`.
- Produces (exported from `onlooker-redact.mjs`):
  - `loadSecretPatterns(path?: string | URL) → { placeholder, tokens: RegExp[], kv: RegExp }`. Compiled with flags + `g`, cached per path, and throws on a missing or invalid file.
  - `redactString(text: string, patterns) → { text: string, count: number }`. Uses the same algorithm as python's `redact()`: tokens in order, then KV keeping group 1. Per Decision 2, the KV substitution increments `count` only when the string actually changes. Per Decision 3, a string gets the URL-safe placeholder only when it has a `scheme://` prefix and `new URL` accepts it. Not `URL.canParse`, which requires Node ≥18.17 while `engines.node` is `>=18` (`package.json:52`). A comment in the source explains why.
  - `redactPayload(payload: unknown, patterns?) → { payload: unknown, count: number }`. A deep copy, redacting string leaves only, never object keys.

- [ ] **Step 1: Write the failing tests** in `test/node/onlooker-redact.test.mjs`:
  - `parity with the python lib`: run the bats shape corpus (the 11 samples from `onlooker-secret-patterns.bats:_shape_samples`, plus one plain sentence) through `redactString`, and through `bash -c 'source …sh; onlooker_redact_secrets …'`. `deepStrictEqual` on both `text` and `count`. For the JSON-style KV shape, the parity test uses a trailing match (e.g. `assert.ok(result.startsWith(expectedPrefix))`) to match the same trailing-glob tolerance as `onlooker-secret-patterns.bats:78`.
  - `redacts nested strings and leaves non-strings alone`: a payload `{a: 'MY_KEY=x', b: [ {c: 'Bearer ' + 'h'.repeat(24)} ], n: 3, t: true, z: null}` → both strings redacted, `count === 2`, and `n/t/z` identical.
  - `a URL keeps a valid URI`: a URL with a secret query param → result contains the encoded placeholder, and `new URL(result)` does not throw.
  - `a scheme-like command is not a URL`: `node:fs MY_TOKEN=x` and `npm:test` style strings get the plain `[REDACTED:secret]` placeholder.
  - `mixed already-redacted and new values count once`: `A_TOKEN=plain B_TOKEN=[REDACTED:secret]` → `count === 1`.
  - `idempotent: second redaction reports zero count` (Decision 2): pass the output of `redactString` back through `redactString` a second time and assert `count === 0` and `text` unchanged. Test both a token case and a KV case with the placeholder already in place.
  - `buildCanonicalEvent sets redacted only when something changed`: with a `tool.shell.exec` payload carrying a bearer token, `redacted === true` and the raw token is absent from `JSON.stringify(event)`. A plain `ls` payload → `redacted === false`.
  - `a redacted web fetch event validates`: build a `tool.web.fetch` event with a keyed URL and `schema.validate(event).valid === true`.
  - `a missing pattern file throws`: `loadSecretPatterns('/nonexistent.json')` rejects.
  - `ecosystem json ships beside the emitter`: `existsSync(new URL('./onlooker-secret-patterns.json', import.meta.url))` is `true`. This is the CI guard from Decision 4 that makes a missing JSON a build failure.
- [ ] **Step 2: Bats end-to-end tests, failing.**
  - `tool-history-tracker.bats`: `@test "a token in a Bash command reaches neither the event log nor session history"`. Pipe PostToolUse Bash input with a secret value in the command, then assert the value is absent from both files and `redacted == true` in each.
  - `user-prompt-submit-tracker.bats`: a prompt containing a secret token → `input_summary` holds the placeholder. (Place the secret in the first 200 chars: `turn_tracker_summarize_prompt` truncates to 200 chars before building the payload, so `buildCanonicalEvent` only sees the truncated summary, never the full prompt.)
  - `assayer-events.bats`: `assayer_emit_event "assayer.claim.contradicted"` with an `evidence_command` carrying a GitHub token → absent from the log.
- [ ] **Step 3: Run and confirm failure.** `npm run test:schema` (new node tests fail: module missing) and `scripts/test/run-bats.sh <the three files>` → new tests FAIL.
- [ ] **Step 4: Implement** `onlooker-redact.mjs`, then in `buildCanonicalEvent` call `redactPayload(payload)` **before** `ensureMachineId`/`nextSequence`, so a load failure throws without consuming a sequence number. Set `event.redacted = count > 0`. Each subcommand's existing catch already reports and exits non-zero. Confirm `emit-from-hook` does the same (its top-level `main().catch`). Write `docs/adr/007-secret-redaction-fails-closed.md` covering: the conflict with ADR-005, the narrow exception for secret leakage, and the note that silent runtime drops are mitigated by shipping the JSON beside the emitter and by the CI test that guards it.
- [ ] **Step 5: Run and confirm pass.** Same commands → PASS. Then `npm run test:ci`. Nothing else should move, since no event types were added. If an existing test asserts `redacted: false` on a payload that now matches, read the payload before changing either side.
- [ ] **Step 6: Measure.** Time 200 `emit-from-hook` runs of a realistic Bash event (≈500-byte payload) on `origin/main` and on this branch, and report p50 and p95 of each. Expected cost is well under 1ms, since it is one JSON read and a regex pass in an already-running process. Record the numbers with `bd update <bead> --append-notes` and in the PR body.
- [ ] **Step 7: Commit** (`fix(ecosystem): …`).

### Task 3: Scrub what is already on disk

**Files:**
- Create: `scripts/onlooker-scrub-secrets.mjs`
- Test: `test/node/onlooker-scrub-secrets.test.mjs`

**Interfaces:**
- Consumes: `loadSecretPatterns`, `redactPayload`, `redactString` from Task 2.
- Produces: the CLI `node scripts/onlooker-scrub-secrets.mjs [--dir <onlooker dir>] [--apply] [--json]`. `--dir` defaults to `$ONLOOKER_DIR`, else `~/.onlooker`, matching `onlooker-store-prune.mjs`. It covers `logs/onlooker-events.jsonl` and `session-history/*.jsonl`. It reports, per file, `{path, lines, lines_changed, substitutions}`, and exits 0 unless a file could not be rewritten.

Per line: parse JSON. If it has a `payload`, redact it and set `redacted: true` when anything changed (Decision 2: `lines_changed` increments only when bytes actually changed). If it doesn't parse, `redactString` the raw line. Unchanged lines are written byte-for-byte. Rewrite each file by writing `<file>.scrub-<pid>` in the same directory, then appending (redacted) any bytes added after the size snapshotted at the start, then `rename`. Keep the original file mode.

**Tail splitting and partial lines:** see Decision 5. A `\n`-less final fragment is redacted, terminated with `\n`, and counted as `partial_lines`.

**Race residual window (Decision 5):** Writers with the old inode open may append bytes after the final tail read and before or after `rename`. Those bytes go to the orphaned inode and are lost. `--apply` warns when a session tracker was modified in the last 10 minutes. The user must stop active sessions before running `--apply`.

- [ ] **Step 1: Write the failing tests:**
  - `dry run reports and writes nothing`: a fixture dir with one event carrying a token → the report shows `lines_changed: 1`, and the file's bytes are unchanged.
  - `apply removes the secret and marks the event`: same fixture with `--apply` → token absent, `redacted === true`, other lines byte-identical.
  - `a torn line is redacted as text`: a fixture with a truncated (non-JSON) line → `--apply` replaces the token within that line, leaving the line otherwise unchanged.
  - `a line appended during the scrub survives (beforeRename window)`: call the exported `scrubFile(path, {apply: true, beforeRename})` with a test hook that appends a line before the rename, and assert that line is present in the result (redacted if it carried a secret).
  - `idempotent scrub: second run reports zero lines_changed` (Decision 2): run `--apply` twice on the same file; the second run reports `lines_changed: 0` and `substitutions: 0`, and the file bytes are identical.
  - `file mode is preserved`: fixture at `0600` → still `0600` after `--apply`.
  - `active session warning`: a tracker under `session-trackers/` touched just now → `--apply` warns on stderr. A tracker with an mtime an hour old → no warning.
  - `a partial final line is terminated`: a file whose last fragment lacks `\n` → after `--apply` the file ends with `\n` and the report has `partial_lines: 1`.
- [ ] **Step 2: Run and confirm failure.** `ONLOOKER_VALIDATE=1 node --test test/node/onlooker-scrub-secrets.test.mjs` → FAIL (module missing).
- [ ] **Step 3: Implement** the script, exporting `scrubFile` for the race and idempotency tests. Guard `main()` behind an `isMain` check, as `onlooker-event.mjs:756` does.
- [ ] **Step 4: Run and confirm pass.** Same command → PASS.
- [ ] **Step 5: Dry-run on the real store and hand the output to Meagan.** `node scripts/onlooker-scrub-secrets.mjs` (no `--apply`). She decides whether to run `--apply`.
- [ ] **Step 6: Commit** (`feat(ecosystem): …`).

### Task 4: Docs

**Files:**
- Modify: `docs/data-and-cost.md` ("The shared event log", lines 70-81; the ecosystem row at :18; the assayer row at :27)

- [ ] **Step 1:** Replace "Nothing in the log is redacted" with what is redacted now: values matching the shared pattern set, every payload string leaf, `redacted: true` on changed events, and that the patterns are shared with lineage, historian and customs. Say plainly what the patterns miss: an opaque value whose only clue is the object key it sits under (for example an `api_key` field), because keys are never checked. Say that events written before this release keep their secrets until the scrub runs; give the dry-run and `--apply` commands; note that `--apply` must run with no active sessions. Keep ONL-349's point that the log still grows without limit.
- [ ] **Step 2:** `npm run lint:references` (and `npm run test:ci` once more for the whole branch) → PASS.
- [ ] **Step 3: Commit** (`docs: …`), then open the PR with `/git-workflow:pr` from `meagan/onl-348-the-shared-event-log-stores-every-bash`, with the Task 2 measurements in the body.
