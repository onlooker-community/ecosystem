# Lesson Recurrence (Rollout Step 6) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a lesson candidate whose claim recurs in a different project reach the unattended jury, with the match threshold set by measurement and not by guess.

**Architecture:** This ships as two PRs, the second gated on the first. **PR A** embeds every stored candidate's claim with the embedder historian already uses (ollama `nomic-embed-text`), has Meagan hand-label the cross-project pairs above a floor, and picks the lowest threshold with no false matches. **PR B**, built only if PR A finds a usable threshold, adds `librarian_lesson_recur` behind `librarian.lesson_recur.enabled`. It runs at the end of the detached transform. On a match it confirms only the new candidate (`asserted_by: "recurrence"`, `visibility: "org"` by default), and the existing unattended stage juries and holds it as it does a model-asserted lesson.

**Tech Stack:** bash and jq (libs and hooks), node ESM (`.mjs`) for the vector math, ollama `/api/embeddings`, bats, and `node --test`.

**Spec:** `docs/superpowers/specs/2026-11-26-evidenced-lesson-portability-design.md`, D7 and the "Recurrence" component. ADR: `plugins/librarian/docs/adr/005-evidence-not-argument-makes-a-lesson-portable.md`.

## Global Constraints

- The flag is `librarian.lesson_recur.enabled` and defaults to `false`. `librarian.lesson_recur.threshold` defaults to `null`. Enabled with a null threshold is a **no-op**, because "a match … has no default until a measurement sets one" (spec).
- Only the **new** candidate of a match is confirmed. The partner only gets the match recorded. If the partner is already `confirmed` or `approved`, the new one is a duplicate and is **not** confirmed (decision, 2026-12-02).
- The visibility of a recurrence-confirmed lesson is `librarian.lesson_recur.visibility`, default `"org"`. Only `private` and `org` are accepted. Anything else, `public` included, falls back to `org` (decision, 2026-12-02).
- "Provided both resolve fully" (D7): a candidate or partner with a non-empty `evidence.unresolved` is never confirmed by recurrence.
- "It is still held for the veto window" (D7): `recurrence` is unattended everywhere `model` is today. That means the stricter `lesson-promotion-public-auto` rubric and the `approved_held/` hold.
- Nothing runs at SessionEnd. Recurrence runs inside the detached transform (ADR-003).
- Fail-soft, but say why. A failed embed leaves the candidate without a vector and does not fail the transform. `lessons embed` backfills it later.
- `ONLOOKER_DIR` is always used, never `~/.onlooker` directly.
- This repo is public. **No claim or rationale text from the store is committed.** The measurement commits ids, project keys, similarities and labels only.
- American English. Commits go through `/git-workflow:commit`, and PRs through `/git-workflow:pr`. Branch from `origin/main`.
- Bats runs through `scripts/test/run-bats.sh <file>`, not bare `bats`, so schema validation is on.

## File Structure

**PR A (measurement)**
- Create: `plugins/librarian/scripts/lib/librarian-lesson-recur.mjs`, the pure vector math: `cosine`, `crossProjectPairs`, `sweep`, `pickThreshold`. PR B adds `bestMatch` and a CLI entry point.
- Create: `test/node/librarian-lesson-recur.test.mjs`
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/run.mjs`, which embeds the claims and writes the pairs to label, outside the repo
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/label.mjs`, an interactive labeler
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/reduce.mjs`, which writes the committed `labels.jsonl` and `results.json` and prints the sweep
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/README.md`

**PR B0 (schema repo, `../schema`)**
- Modify: `schemas/event.v1.json`, `schemas/payload/plugins-memory.json`, `src/event-types.ts`, `src/event-roles.ts`, `src/types.ts`, `src/validate.test.ts`

**PR B (recurrence)**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-storage.sh` to add `librarian_lesson_is_unattended`
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-rubric.sh:47`, `librarian-lesson-promote.sh:202,285`, `librarian-lesson-auto.sh:103-106,206` to use it
- Create: `plugins/librarian/scripts/lib/librarian-lesson-embed.sh`, a thin ollama client
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-recur.mjs` to add `bestMatch` and the `match` CLI
- Create: `plugins/librarian/scripts/lib/librarian-lesson-recur.sh`, `librarian_lesson_recur` and its config helpers
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-transform.sh` (after `write_proposal`, ~L360), `librarian-classify-worker.sh` (sources), `librarian-cli.sh` (sources, plus `lessons embed`)
- Modify: `plugins/librarian/config.json`, `test/bus-coverage.json`, `plugins/librarian/skills/librarian/SKILL.md`, `plugins/librarian/README.md`
- Create: `test/bats/librarian-lesson-unattended.bats`, `test/bats/librarian-lesson-embed.bats`, `test/bats/librarian-lesson-recur.bats`

---

## PR A: Threshold measurement

Branch: `meagan/onl-320-recurrence-threshold` (ONL-320, bead ecosystem-6lwp6j).

### Task A1: Vector math, tested

**Files:**
- Create: `plugins/librarian/scripts/lib/librarian-lesson-recur.mjs`
- Test: `test/node/librarian-lesson-recur.test.mjs`

**Interfaces:**
- Produces:
  - `cosine(a: number[], b: number[]): number | null`. Null on a length mismatch, an empty vector, or a zero norm.
  - `crossProjectPairs(items: {id, key, vector}[], floor: number): {a, b, a_key, b_key, similarity}[]`. Pairs from different keys only, `similarity >= floor`, sorted by descending similarity, each unordered pair once.
  - `sweep(labeled: {similarity, label: "same"|"different"}[], thresholds: number[]): {threshold, matched, same, different}[]`
  - `pickThreshold(rows): number | null`. The lowest `threshold` with `different === 0 && same > 0`, or null. `rows` must be in ascending threshold order.

- [ ] **Step 1: Write the failing test**

```js
// test/node/librarian-lesson-recur.test.mjs
// The vector math behind lesson recurrence (rollout step 6): which candidates
// in different projects make the same claim, and the threshold that says so.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  cosine,
  crossProjectPairs,
  sweep,
  pickThreshold,
} from '../../plugins/librarian/scripts/lib/librarian-lesson-recur.mjs';

test('cosine of identical vectors is 1 and of orthogonal ones is 0', () => {
  assert.equal(cosine([1, 2, 3], [1, 2, 3]).toFixed(6), '1.000000');
  assert.equal(cosine([1, 0], [0, 1]), 0);
});

test('cosine refuses vectors it cannot compare', () => {
  assert.equal(cosine([1, 2], [1, 2, 3]), null);
  assert.equal(cosine([], []), null);
  assert.equal(cosine([0, 0], [1, 1]), null);
  assert.equal(cosine(null, [1]), null);
});

test('crossProjectPairs skips same-project pairs and pairs below the floor', () => {
  const items = [
    { id: 'a1', key: 'A', vector: [1, 0] },
    { id: 'a2', key: 'A', vector: [1, 0] },
    { id: 'b1', key: 'B', vector: [1, 0.1] },
    { id: 'b2', key: 'B', vector: [0, 1] },
  ];
  const pairs = crossProjectPairs(items, 0.9);
  assert.deepEqual(
    pairs.map((p) => [p.a, p.b]),
    [
      ['a1', 'b1'],
      ['a2', 'b1'],
    ],
  );
  assert.ok(pairs.every((p) => p.a_key !== p.b_key));
  assert.ok(pairs[0].similarity >= pairs[1].similarity);
});

test('sweep counts same and different at or above each threshold', () => {
  const labeled = [
    { similarity: 0.95, label: 'same' },
    { similarity: 0.9, label: 'different' },
    { similarity: 0.85, label: 'same' },
  ];
  assert.deepEqual(sweep(labeled, [0.85, 0.91]), [
    { threshold: 0.85, matched: 3, same: 2, different: 1 },
    { threshold: 0.91, matched: 1, same: 1, different: 0 },
  ]);
});

test('pickThreshold is the lowest with no false match and at least one true one', () => {
  const rows = [
    { threshold: 0.8, matched: 3, same: 2, different: 1 },
    { threshold: 0.9, matched: 1, same: 1, different: 0 },
    { threshold: 0.95, matched: 0, same: 0, different: 0 },
  ];
  assert.equal(pickThreshold(rows), 0.9);
});

test('pickThreshold is null when no threshold separates the labels', () => {
  const rows = [
    { threshold: 0.8, matched: 2, same: 1, different: 1 },
    { threshold: 0.9, matched: 0, same: 0, different: 0 },
  ];
  assert.equal(pickThreshold(rows), null);
});
```

- [ ] **Step 2: Run the test and confirm it fails**

Run: `node --test test/node/librarian-lesson-recur.test.mjs`
Expected: FAIL with `Cannot find module …librarian-lesson-recur.mjs`.

- [ ] **Step 3: Write the minimal implementation**

```js
// plugins/librarian/scripts/lib/librarian-lesson-recur.mjs
// Recurrence (rollout step 6): a lesson candidate whose claim matches one in a
// different project is evidence the lesson travels (ADR-005, D7). This file is
// the vector math. The threshold it is compared against comes from the
// measurement in docs/measurements/2026-12-02-recur-threshold/, never a guess.

// Cosine similarity, or null when the two cannot be compared: different
// lengths, empty, or a zero vector. Vectors from different embedding models
// also cannot be compared, but that is the caller's check, since a vector
// carries no model of its own.
export function cosine(a, b) {
  if (!Array.isArray(a) || !Array.isArray(b)) return null;
  if (a.length === 0 || a.length !== b.length) return null;
  let dot = 0;
  let na = 0;
  let nb = 0;
  for (let i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  if (na === 0 || nb === 0) return null;
  return dot / Math.sqrt(na * nb);
}

// Every unordered pair from different projects at or above floor, most
// similar first. Same-project pairs are skipped: a claim repeated inside one
// project says nothing about whether it travels.
export function crossProjectPairs(items, floor) {
  const pairs = [];
  for (let i = 0; i < items.length; i++) {
    for (let j = i + 1; j < items.length; j++) {
      const x = items[i];
      const y = items[j];
      if (x.key === y.key) continue;
      const similarity = cosine(x.vector, y.vector);
      if (similarity === null || similarity < floor) continue;
      pairs.push({ a: x.id, b: y.id, a_key: x.key, b_key: y.key, similarity });
    }
  }
  return pairs.sort((p, q) => q.similarity - p.similarity);
}

// How many labeled pairs each threshold would call a match, split by label.
export function sweep(labeled, thresholds) {
  return thresholds.map((threshold) => {
    const hits = labeled.filter((p) => p.similarity >= threshold);
    return {
      threshold,
      matched: hits.length,
      same: hits.filter((p) => p.label === 'same').length,
      different: hits.filter((p) => p.label === 'different').length,
    };
  });
}

// The spec's rule: the lowest threshold with no false match among the labeled
// pairs. A threshold that matches nothing at all is no threshold, so at least
// one true match is required too. Null means the embedder cannot separate the
// two, and recurrence is not viable with it.
export function pickThreshold(rows) {
  const ok = rows.find((r) => r.different === 0 && r.same > 0);
  return ok ? ok.threshold : null;
}
```

- [ ] **Step 4: Run the test and confirm it passes**

Run: `node --test test/node/librarian-lesson-recur.test.mjs`
Expected: PASS, 6 tests.

- [ ] **Step 5: Commit** with `/git-workflow:commit` (`test/node/librarian-lesson-recur.test.mjs`, `plugins/librarian/scripts/lib/librarian-lesson-recur.mjs`).

### Task A2: Embed the store and write the pairs to label

**Files:**
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/run.mjs`

**Interfaces:**
- Consumes: `crossProjectPairs` from A1.
- Produces: a JSONL file outside the repo, by default `$TMPDIR/recur-threshold/to-label.jsonl`. Each row is `{a, b, a_key, b_key, similarity, a_claim, b_claim, label: null}`. `label.mjs` and `reduce.mjs` read it.

There is no unit test for this one: it is a measurement script over the real store, as `2026-11-26-observe-resolution/run.mjs` is. Its logic is in A1's tested functions.

- [ ] **Step 1: Write `run.mjs`**

```js
#!/usr/bin/env node
// Rollout step 6's measurement: embed every stored candidate's claim and list
// the cross-project pairs above a floor, for a person to label. Reads the
// lesson store and calls the local embedder; makes no model call and writes
// nothing into the store or this repo. The pairs carry claim text, so they go
// to a scratch directory, never beside this file.
//
// Usage: node run.mjs [onlooker_dir]
// Env:
//   OUT_DIR   where vectors.jsonl and to-label.jsonl go (default $TMPDIR/recur-threshold)
//   FLOOR     lowest similarity listed for labeling (default 0.70)
//   PREFIX    text prepended to each claim before embedding (default none,
//             matching historian; nomic documents "clustering: ")
//   OLLAMA_HOST, OLLAMA_MODEL  default http://127.0.0.1:11434, nomic-embed-text

import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { crossProjectPairs } from '../../../scripts/lib/librarian-lesson-recur.mjs';

const onlookerDir = process.argv[2] ?? path.join(os.homedir(), '.onlooker');
const outDir = process.env.OUT_DIR ?? path.join(os.tmpdir(), 'recur-threshold');
const floor = Number(process.env.FLOOR ?? '0.70');
const prefix = process.env.PREFIX ?? '';
const host = process.env.OLLAMA_HOST ?? 'http://127.0.0.1:11434';
const model = process.env.OLLAMA_MODEL ?? 'nomic-embed-text';
const store = path.join(onlookerDir, 'librarian');
mkdirSync(outDir, { recursive: true });

// Every candidate in every project, whatever its status: a passed or rejected
// candidate still says what a claim in that project looked like.
const candidates = [];
for (const key of readdirSync(store)) {
  const dir = path.join(store, key, 'lessons', 'proposals');
  if (!existsSync(dir)) continue;
  for (const f of readdirSync(dir).filter((n) => n.endsWith('.json'))) {
    const p = JSON.parse(readFileSync(path.join(dir, f), 'utf8'));
    const claim = p?.candidate?.claim;
    if (typeof claim === 'string' && claim.length > 0) {
      candidates.push({ id: p.id, key, claim, status: p.status });
    }
  }
}

// Cached by id, model and prefix, so a rerun with a different FLOOR costs nothing.
const cacheFile = path.join(outDir, 'vectors.jsonl');
const cache = new Map();
if (existsSync(cacheFile)) {
  for (const line of readFileSync(cacheFile, 'utf8').split('\n').filter(Boolean)) {
    const r = JSON.parse(line);
    cache.set(`${r.id}\t${r.model}\t${r.prefix}`, r.vector);
  }
}

async function embed(text) {
  const res = await fetch(`${host}/api/embeddings`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ model, prompt: prefix + text, keep_alive: '30m' }),
  });
  if (!res.ok) throw new Error(`embed HTTP ${res.status}`);
  const body = await res.json();
  if (!Array.isArray(body.embedding) || body.embedding.length === 0) throw new Error('no embedding');
  return body.embedding;
}

const fresh = [];
for (const c of candidates) {
  const k = `${c.id}\t${model}\t${prefix}`;
  if (!cache.has(k)) {
    const vector = await embed(c.claim);
    cache.set(k, vector);
    fresh.push(JSON.stringify({ id: c.id, model, prefix, vector }));
  }
  c.vector = cache.get(k);
}
if (fresh.length) writeFileSync(cacheFile, fresh.join('\n') + '\n', { flag: 'a' });

const byId = new Map(candidates.map((c) => [c.id, c]));
const pairs = crossProjectPairs(candidates, floor).map((p) => ({
  ...p,
  similarity: Number(p.similarity.toFixed(4)),
  a_claim: byId.get(p.a).claim,
  b_claim: byId.get(p.b).claim,
  label: null,
}));
const toLabel = path.join(outDir, 'to-label.jsonl');
writeFileSync(toLabel, pairs.map((p) => JSON.stringify(p)).join('\n') + (pairs.length ? '\n' : ''));

const keys = new Set(candidates.map((c) => c.key));
console.log(JSON.stringify({
  candidates: candidates.length,
  projects: keys.size,
  embedded_now: fresh.length,
  model,
  prefix,
  floor,
  pairs_to_label: pairs.length,
  to_label: toLabel,
}, null, 2));
```

- [ ] **Step 2: Run it against the real store**

Run: `node plugins/librarian/docs/measurements/2026-12-02-recur-threshold/run.mjs`
Expected: a JSON summary with `candidates` ≥ 235 (on 2026-12-02 the store held 235 across 10 keys) and `pairs_to_label` > 0. If `pairs_to_label` is over about 300, rerun with `FLOOR=0.75` (vectors are cached) so the labeling stays doable, and record both floors in the README.

- [ ] **Step 3: Commit** `run.mjs` with `/git-workflow:commit`. Never commit `to-label.jsonl` or `vectors.jsonl`.

### Task A2b: Amendment after the first run (2026-12-02)

The first run found the cross-project tail too thin to set a threshold on. Of 15,783 cross-project pairs, 6 reach 0.70, 2 reach 0.75, and the max is 0.859. 62 reach 0.65. Same-project pairs run higher: 86 reach 0.70 and 13 reach 0.80. **Decision (Meagan):** label cross-project pairs at or above 0.65, **plus** same-project pairs at or above 0.70. A same-project pair is not evidence of recurrence. But what counts as "the same lesson" doesn't depend on which project a claim came from, and those pairs fill the 0.70–0.85 band where the threshold will land.

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-recur.mjs`
- Modify: `test/node/librarian-lesson-recur.test.mjs`
- Modify: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/run.mjs`

**Interfaces:**
- Produces: `labelingPairs(items: {id, key, vector}[], crossFloor: number, sameFloor: number): {a, b, a_key, b_key, similarity, kind: "cross"|"same"}[]`, sorted by descending similarity, each unordered pair once. `crossProjectPairs(items, floor)` keeps its exact contract and output (no `kind` key). Both are built on one shared internal pair loop, not two copies of it.
- `to-label.jsonl` rows gain `kind`. run.mjs reads `SAME_FLOOR` (default `0.70`) next to `FLOOR`, whose default becomes `0.65`. The summary reports `pairs_to_label` plus `cross_pairs` and `same_pairs`.

Requirements:
- [ ] Tests first for `labelingPairs`. It includes a same-project pair only at or above `sameFloor`, a cross-project pair only at or above `crossFloor`, and tags each pair's `kind`. Order is descending. The existing `crossProjectPairs` tests pass unchanged.
- [ ] run.mjs uses `labelingPairs(candidates, floor, sameFloor)`.
- [ ] **Privacy hardening:** a proposal file or cache line that fails `JSON.parse` must not echo its contents. Catch the error, write only the file path (or `vectors.jsonl line N`) to stderr, and skip it.
- [ ] Rerun with `OUT_DIR` set to the same scratchpad path. Only the vectors that aren't cached yet get embedded, which should be none. Report the summary.

### Task A3: Label the pairs (Meagan, not an agent)

The labeler shows each pair's `kind` (`cross` or `same`) beside its similarity (A2b).

**Files:**
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/label.mjs`

The labels are what set the threshold. An agent labeling them would be grading its own measurement. **This step is Meagan's.** An executing agent writes `label.mjs`, then stops and hands over.

**The labeling rule, printed by the tool:** `same` means a person following either claim would do the same thing in the same situation. `different` covers same topic with different advice, one claim being a special case the other doesn't imply, or anything unsure.

- [ ] **Step 1: Write `label.mjs`**

```js
#!/usr/bin/env node
// Walk the unlabeled pairs in to-label.jsonl one at a time and record a label.
// Saves after every answer, so it can be quit and resumed.
//
// Usage: node label.mjs [to_label_path]   (default $TMPDIR/recur-threshold/to-label.jsonl)
import { readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline/promises';

const file = process.argv[2] ?? path.join(os.tmpdir(), 'recur-threshold', 'to-label.jsonl');
const rows = readFileSync(file, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l));
const save = () => writeFileSync(file, rows.map((r) => JSON.stringify(r)).join('\n') + '\n');

console.log(`same      = following either claim, a person would do the same thing in the same situation
different = same topic but different advice, one is a special case, or unsure
keys: s same, d different, k skip, q quit\n`);

const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
const todo = rows.filter((r) => r.label === null);
let n = 0;
for (const r of todo) {
  n += 1;
  console.log(`\n[${n}/${todo.length}] similarity ${r.similarity}  (${r.a_key} / ${r.b_key})`);
  console.log(`A: ${r.a_claim}`);
  console.log(`B: ${r.b_claim}`);
  const ans = (await rl.question('> ')).trim().toLowerCase();
  if (ans === 'q') break;
  if (ans === 's') r.label = 'same';
  else if (ans === 'd') r.label = 'different';
  else continue;
  save();
}
rl.close();
const done = rows.filter((r) => r.label !== null).length;
console.log(`\nlabeled ${done} of ${rows.length}`);
```

- [ ] **Step 2: Commit** `label.mjs` with `/git-workflow:commit`.

- [ ] **Step 3: Hand over to Meagan.** She runs `! node plugins/librarian/docs/measurements/2026-12-02-recur-threshold/label.mjs` and labels every pair. Skipped pairs stay unlabeled and are left out of the sweep. Wait for her to say it's done.

### Task A4: Reduce, decide, write up

**Files:**
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/reduce.mjs`
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/labels.jsonl` (generated, committed: no claim text)
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/results.json` (generated, committed)
- Create: `plugins/librarian/docs/measurements/2026-12-02-recur-threshold/README.md`

**Interfaces:**
- Consumes: `sweep` and `pickThreshold` from A1, and the labeled `to-label.jsonl` from A3.
- Produces: `results.json`, as `{model, prefix, floor, pairs_listed, pairs_labeled, same, different, sweep: [...], threshold: number|null}`. PR B's config default is `results.json`'s `threshold`.

- [ ] **Step 1: Write `reduce.mjs`**

```js
#!/usr/bin/env node
// Reduce the labeled pairs to the threshold. Writes labels.jsonl and
// results.json beside this file, carrying ids, keys, similarities and labels
// only: this repo is public and the claims stay on the machine they came from.
//
// Usage: node reduce.mjs [to_label_path]
// Env: MODEL, PREFIX, FLOOR: recorded in results.json; pass what run.mjs used.
import { readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { sweep, pickThreshold } from '../../../scripts/lib/librarian-lesson-recur.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const file = process.argv[2] ?? path.join(os.tmpdir(), 'recur-threshold', 'to-label.jsonl');
const floor = Number(process.env.FLOOR ?? '0.70');
const rows = readFileSync(file, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l));
const labeled = rows
  .filter((r) => r.label === 'same' || r.label === 'different')
  .map(({ a, b, a_key, b_key, similarity, label }) => ({ a, b, a_key, b_key, similarity, label }));

const thresholds = [];
for (let t = Math.round(floor * 100); t <= 99; t++) thresholds.push(t / 100);
const table = sweep(labeled, thresholds);
const threshold = pickThreshold(table);

writeFileSync(path.join(here, 'labels.jsonl'), labeled.map((r) => JSON.stringify(r)).join('\n') + '\n');
const results = {
  model: process.env.MODEL ?? 'nomic-embed-text',
  prefix: process.env.PREFIX ?? '',
  floor,
  pairs_listed: rows.length,
  pairs_labeled: labeled.length,
  same: labeled.filter((r) => r.label === 'same').length,
  different: labeled.filter((r) => r.label === 'different').length,
  sweep: table,
  threshold,
};
writeFileSync(path.join(here, 'results.json'), JSON.stringify(results, null, 2) + '\n');

console.log('threshold  matched  same  different');
for (const r of table) {
  console.log(`${r.threshold.toFixed(2).padStart(9)}  ${String(r.matched).padStart(7)}  ${String(r.same).padStart(4)}  ${String(r.different).padStart(9)}`);
}
console.log(`\nthreshold: ${threshold ?? 'none, recurrence is not viable with this embedder'}`);
```

- [ ] **Step 2: Run it**

Run: `node plugins/librarian/docs/measurements/2026-12-02-recur-threshold/reduce.mjs`
Expected: the sweep table and a `threshold:` line. Then `git diff --stat` shows only `labels.jsonl` and `results.json` in the measurement directory. Grep them to make sure no claim text leaked: `grep -c claim plugins/librarian/docs/measurements/2026-12-02-recur-threshold/{labels.jsonl,results.json}` must print `0` for both.

- [ ] **Step 3: Write `README.md`**, in the shape of `2026-11-26-observe-resolution/README.md`:
  - **What was run:** the date, the ecosystem commit, the store (candidates and projects from run.mjs's summary), the model and prefix, the floor, and the reproduce commands (`run.mjs`, `label.mjs`, `reduce.mjs`). Note that the labels were Meagan's, under the rule from A3.
  - **Result:** the sweep table from `reduce.mjs`, verbatim, and the picked threshold.
  - **What it means for PR B:** exactly one of these:
    - **Threshold found:** PR B ships with `lesson_recur.threshold` set to it, and states how many true matches the store holds at it. That number is the expected inflow, and is what the ONL-198 review will wait on.
    - **No threshold:** recurrence as designed isn't viable with `nomic-embed-text` on claims alone. PR B is **not** built. Record that and stop. The next move (another embedder, embedding claim plus resolution, or a judge on top) is a new Linear decision, not part of this plan.
  - **Limits:** labeled pairs are only those at or above the floor, so recall below it is unmeasured. The store is one person's projects.

- [ ] **Step 4: Run the gates and commit**

Run: `npm run test:schema && npm run lint:check`
Expected: PASS. Commit `reduce.mjs`, `labels.jsonl`, `results.json` and `README.md` with `/git-workflow:commit`, then open PR A with `/git-workflow:pr`.

**Gate:** PR B starts only after PR A merges with a non-null threshold.

---

## PR B0: Schema (in `../schema`)

### Task B0: Register `librarian.lesson.recurred` and the `recurrence` asserter

**Files (schema repo):**
- Modify: `schemas/event.v1.json`: add `"librarian.lesson.recurred"` to the event-type enum, after `"librarian.lesson.kept_local"`
- Modify: `schemas/payload/plugins-memory.json`: add the payload below, and add `"recurrence"` to `librarian.lesson.judged`'s `asserted_by` enum (it is `["model", "human"]` at L542)
- Modify: `src/event-types.ts`, `src/event-roles.ts` (`"output"`), `src/types.ts`
- Test: `src/validate.test.ts`

Follow the pattern `librarian.lesson.kept_local` used (schema commit for ONL-315).

- [ ] **Step 1: Write the failing tests** in `src/validate.test.ts`:

```ts
// A candidate whose claim matched one in a different project (rollout step 6).
describe("librarian.lesson.recurred", () => {
	beforeEach(() => {
		_resetSequence();
	});

	function recurred(payload: unknown) {
		return createEvent({
			runtime: "claude-code",
			plugin: "librarian",
			machine_id: MACHINE_ID,
			session_id: "session-recur-1",
			event_type: LIBRARIAN_LESSON_RECURRED,
			payload: payload as never,
		});
	}

	const base = {
		lesson_id: "01M8WGMWXH63D128BN5K5BNPCY",
		partner_id: "01M6FJ2S6P2M9EAAEB2VD8SWMG",
		partner_project_key: "6a7678979e31",
		similarity: 0.91,
	};

	it("validates each outcome", () => {
		for (const outcome of ["confirmed", "duplicate", "unresolved", "not_pending"] as const) {
			expect(validate(recurred({ ...base, outcome })).valid).toBe(true);
		}
	});

	it("rejects an unknown outcome", () => {
		expect(validate(recurred({ ...base, outcome: "judged" })).valid).toBe(false);
	});

	it("rejects a similarity above 1", () => {
		expect(validate(recurred({ ...base, outcome: "confirmed", similarity: 1.2 })).valid).toBe(false);
	});

	it("rejects claim text", () => {
		expect(validate(recurred({ ...base, outcome: "confirmed", claim: "leaks" })).valid).toBe(false);
	});
});

describe("librarian.lesson.judged asserted_by recurrence", () => {
	it("accepts recurrence", () => {
		_resetSequence();
		const ev = createEvent({
			runtime: "claude-code",
			plugin: "librarian",
			machine_id: MACHINE_ID,
			session_id: "session-recur-1",
			event_type: LIBRARIAN_LESSON_JUDGED,
			payload: { lesson_id: "x", outcome: "approved", asserted_by: "recurrence", juried: true } as never,
		});
		expect(validate(ev).valid).toBe(true);
	});
});
```

- [ ] **Step 2: Run them and confirm they fail.** `./node_modules/.bin/vitest run src/validate.test.ts -t "recurre"` fails on the unknown constant or event type.

- [ ] **Step 3: Add the schema.** In `plugins-memory.json`, before `"librarian.autojury.complete"`:

```json
"librarian.lesson.recurred": {
	"type": "object",
	"additionalProperties": false,
	"required": ["lesson_id", "partner_id", "partner_project_key", "similarity", "outcome"],
	"properties": {
		"lesson_id": { "type": "string", "description": "The candidate just transformed." },
		"partner_id": { "type": "string", "description": "The most similar candidate in a different project, at or above the threshold." },
		"partner_project_key": { "type": "string" },
		"similarity": { "type": "number", "minimum": 0, "maximum": 1 },
		"outcome": {
			"type": "string",
			"enum": ["confirmed", "duplicate", "unresolved", "not_pending"],
			"description": "confirmed: the new candidate went to the unattended jury's queue. duplicate: the partner is already confirmed or approved, so the new one was not. unresolved: either side has unresolved stack entries (D6). not_pending: the new candidate had already left pending."
		}
	}
},
```

Then `export const LIBRARIAN_LESSON_RECURRED = "librarian.lesson.recurred" as const;` and its list entry in `event-types.ts`; `"librarian.lesson.recurred": "output"` in `event-roles.ts`; and in `types.ts`, a `LibrarianLessonRecurredPayload` interface with those five fields, registered in the payload map. Add `"recurrence"` to the `asserted_by` enum and union.

- [ ] **Step 4: Run the gates.** `npm test && npm run lint && npm run typecheck && npm run validate-schemas` all pass.

- [ ] **Step 5: Commit, open the PR, merge, and release** (release-please). PR B's CI validates against the published schema, so B needs this release out first.

---

## PR B: Recurrence behind its flag

Branch from `origin/main` after PR A and B0 have merged: `meagan/onl-320-lesson-recurrence`.

### Task B1: One definition of "unattended"

Four sites test `asserted_by == "model"` to mean "nobody was present": the stage filter, the rubric choice, the promote hold, and the shippable stamp. Recurrence must take all four. A data-driven predicate keeps a fifth asserter from missing one.

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-storage.sh` (add the function at the end)
- Modify: `librarian-lesson-rubric.sh:47`, `librarian-lesson-promote.sh:202` and `:285`, `librarian-lesson-auto.sh:103-106` and `:206`
- Test: `test/bats/librarian-lesson-unattended.bats`

**Interfaces:**
- Produces: `librarian_lesson_is_unattended <asserted_by>`, which returns 0 for `model` or `recurrence` and 1 otherwise, empty included.

- [ ] **Step 1: Write the failing test**

```bash
#!/usr/bin/env bats
# Who counts as "nobody present": a model's assertion (the legacy unattended
# path) and recurrence (rollout step 6). Both get the stricter rubric, the
# veto hold and the unattended jury; a person's confirmation gets none of them.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env
	PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	for lib in librarian-config librarian-ulid librarian-lesson-storage librarian-lesson-rubric; do
		# shellcheck disable=SC1091
		source "${PLUGIN_ROOT}/scripts/lib/${lib}.sh"
	done
}

@test "model and recurrence are unattended" {
	run librarian_lesson_is_unattended model
	[ "$status" -eq 0 ]
	run librarian_lesson_is_unattended recurrence
	[ "$status" -eq 0 ]
}

@test "human and empty are attended" {
	run librarian_lesson_is_unattended human
	[ "$status" -eq 1 ]
	run librarian_lesson_is_unattended ""
	[ "$status" -eq 1 ]
}

@test "a recurrence-confirmed org lesson is judged on the auto rubric" {
	run librarian_lesson_rubric_id_for_visibility org recurrence
	[ "$status" -eq 0 ]
	[ "$output" = "lesson-promotion-public-auto" ]
}

@test "a human-confirmed org lesson keeps the org rubric" {
	run librarian_lesson_rubric_id_for_visibility org human
	[ "$output" = "lesson-promotion" ]
}
```

Add two tests to `test/bats/librarian-lesson-auto-hold.bats`, cloning the setup of its existing model-asserted hold test with `asserted_by: "recurrence"`:
- An approved `recurrence` lesson is written to `approved_held/`, not `approved/`, and gets a `shippable_at`.
- The stage juries a `confirmed` `recurrence` lesson. Reuse the file's stubbed judges, and assert one `librarian.lesson.judged` event whose `payload.asserted_by == "recurrence"`, using `await_events` from `test/helpers/setup.bash`.

- [ ] **Step 2: Run the tests and confirm they fail.** `scripts/test/run-bats.sh test/bats/librarian-lesson-unattended.bats test/bats/librarian-lesson-auto-hold.bats` fails with `librarian_lesson_is_unattended: command not found`, and with the hold and jury cases treating `recurrence` as human.

- [ ] **Step 3: Implement.** Append to `librarian-lesson-storage.sh`:

```bash
# Whether a lesson was confirmed with nobody present: a model's assertion
# (the legacy unattended path, ONL-318) or a match in another project
# (recurrence, rollout step 6). Every unattended lesson gets the stricter
# rubric, the veto hold and the unattended jury. Decide it here, not at each
# site: four sites once tested for "model" alone, and a new asserter would
# have slipped past whichever one was missed.
#
# Usage: librarian_lesson_is_unattended <asserted_by>
librarian_lesson_is_unattended() {
	case "${1:-}" in
		model | recurrence) return 0 ;;
		*) return 1 ;;
	esac
}
```

Then replace each site:
- `librarian-lesson-rubric.sh:47`: `if [[ "$asserted_by" == "model" ]]; then` → `if librarian_lesson_is_unattended "$asserted_by"; then`. Update the comment above the function: "A MODEL-asserted lesson" → "An unattended lesson (model or recurrence)".
- `librarian-lesson-promote.sh:202` and `:285`: the same replacement. Change the comment at 199 to "An unattended lesson is held".
- `librarian-lesson-auto.sh:206`: `[[ "$asserted_by" != "model" ]] && continue` → `librarian_lesson_is_unattended "$asserted_by" || continue`. Change the comment block at 186 to "Filtered to unattended asserters ONLY (librarian_lesson_is_unattended)".
- `librarian-lesson-auto.sh:103-106`: stop hardcoding the asserter. Read `asserted_by=$(jq -r '.asserted_by // "human"' "$path" 2>/dev/null)` next to `visibility`, pass `"$asserted_by"` to `librarian_lesson_rubric_id_for_visibility`, and delete the "Hardcoded `model`" comment.

Make sure each file that now calls the predicate has `librarian-lesson-storage.sh` sourced on every path into it (`grep -n 'librarian-lesson-storage' plugins/librarian/scripts/lib/*.sh plugins/librarian/scripts/hooks/*.sh`). `test/bats/skill-blocks-source-what-they-call.bats` guards the skill side.

- [ ] **Step 4: Run the tests and confirm they pass.** `scripts/test/run-bats.sh test/bats/librarian-lesson-unattended.bats test/bats/librarian-lesson-auto-hold.bats test/bats/librarian-lesson-auto.bats test/bats/librarian-lesson-promote.bats test/bats/librarian-lesson-judge.bats` all pass.

- [ ] **Step 5: Commit** with `/git-workflow:commit` (a refactor that keeps current behavior for `model` and `human`).

### Task B2: A thin embed client

librarian can't source historian's embedder, because plugins don't depend on each other. This client sends the same request historian sends, with its own config under `librarian.lesson_recur.embedder`.

**Files:**
- Create: `plugins/librarian/scripts/lib/librarian-lesson-embed.sh`
- Modify: `plugins/librarian/config.json` (adds the whole `lesson_recur` block, used from here on)
- Test: `test/bats/librarian-lesson-embed.bats`

**Interfaces:**
- Produces: `librarian_lesson_embed <text>`, which prints a compact JSON array of numbers on success, and nothing on any failure, always exiting 0. Also `librarian_lesson_embed_model`, which prints the configured model name. B3 stores it beside the vector so vectors from different models are never compared.

- [ ] **Step 1: Add the config block.** In `plugins/librarian/config.json`, after `lesson_auto`:

```json
"lesson_recur": {
  "enabled": false,
  "threshold": null,
  "visibility": "org",
  "embedder": {
    "host": "http://127.0.0.1:11434",
    "model": "nomic-embed-text",
    "timeout_seconds": 30,
    "keep_alive": "30m"
  }
},
```

Set `threshold` to `null` here even though PR A found one. Flipping it to the measured value is Task B5's last step, with the README cited in the commit.

- [ ] **Step 2: Write the failing test**

```bash
#!/usr/bin/env bats
# librarian_lesson_embed: a claim to a vector through the local ollama, the
# same request historian makes. Fail-soft: any failure prints nothing.

setup() {
	source "${BATS_TEST_DIRNAME}/../helpers/setup.bash"
	setup_test_env
	PLUGIN_ROOT="${REPO_ROOT}/plugins/librarian"
	export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
	STUB_BIN="${BATS_TEST_TMPDIR}/bin"
	mkdir -p "$STUB_BIN"
	export PATH="${STUB_BIN}:${PATH}"
	source "${PLUGIN_ROOT}/scripts/lib/librarian-config.sh"
	source "${PLUGIN_ROOT}/scripts/lib/librarian-lesson-embed.sh"
	librarian_config_load "$BATS_TEST_TMPDIR"
}

# Records the request body, then answers with a fixed vector or fails with rc.
_install_curl_stub() {
	local rc="${1:-0}"
	cat >"${STUB_BIN}/curl" <<STUB
#!/usr/bin/env bash
while [[ \$# -gt 0 ]]; do
  [[ "\$1" == "-d" ]] && { printf '%s' "\$2" > "${BATS_TEST_TMPDIR}/body.json"; shift; }
  shift
done
[[ "${rc}" -ne 0 ]] && exit ${rc}
printf '%s' '{"embedding":[0.1,0.2,0.3]}'
STUB
	chmod +x "${STUB_BIN}/curl"
}

@test "prints the vector ollama returns" {
	_install_curl_stub 0
	run librarian_lesson_embed "pin vitest to 3.x"
	[ "$status" -eq 0 ]
	[ "$output" = "[0.1,0.2,0.3]" ]
}

@test "sends the configured model and the text as prompt" {
	_install_curl_stub 0
	librarian_lesson_embed "pin vitest to 3.x" >/dev/null
	run jq -r '[.model, .prompt] | @tsv' "${BATS_TEST_TMPDIR}/body.json"
	[ "$output" = $'nomic-embed-text\tpin vitest to 3.x' ]
}

@test "a timeout prints nothing and exits 0" {
	_install_curl_stub 28
	run librarian_lesson_embed "pin vitest to 3.x"
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "empty text prints nothing and makes no request" {
	_install_curl_stub 0
	run librarian_lesson_embed ""
	[ -z "$output" ]
	[ ! -f "${BATS_TEST_TMPDIR}/body.json" ]
}

@test "the model accessor reads config" {
	run librarian_lesson_embed_model
	[ "$output" = "nomic-embed-text" ]
}
```

- [ ] **Step 3: Run it and confirm it fails.** `scripts/test/run-bats.sh test/bats/librarian-lesson-embed.bats` fails because `librarian-lesson-embed.sh` does not exist.

- [ ] **Step 4: Implement**

```bash
#!/usr/bin/env bash
# librarian-lesson-embed.sh: a lesson claim to a vector, for recurrence
# (rollout step 6). The same ollama request historian's embedder makes, kept
# separate because a plugin never sources another plugin. Config lives under
# librarian.lesson_recur.embedder.
#
# Fail-soft: any failure prints nothing and exits 0, and the caller stores the
# candidate without a vector for `lessons embed` to backfill. Needs
# librarian-config.sh sourced and loaded.

librarian_lesson_embed_model() {
	local model
	model=$(librarian_config_get '.librarian.lesson_recur.embedder.model' 2>/dev/null)
	case "$model" in ''|null) model="nomic-embed-text" ;; esac
	printf '%s' "$model"
}

# Usage: librarian_lesson_embed <text>
librarian_lesson_embed() {
	local text="${1:-}"
	[[ -z "$text" ]] && return 0
	command -v curl >/dev/null 2>&1 || return 0

	local host model timeout keep_alive payload response
	host=$(librarian_config_get '.librarian.lesson_recur.embedder.host' 2>/dev/null)
	case "$host" in ''|null) host="http://127.0.0.1:11434" ;; esac
	model=$(librarian_lesson_embed_model)
	timeout=$(librarian_config_int '.librarian.lesson_recur.embedder.timeout_seconds' 30 2>/dev/null)
	keep_alive=$(librarian_config_get '.librarian.lesson_recur.embedder.keep_alive' 2>/dev/null)
	case "$keep_alive" in ''|null) keep_alive="30m" ;; esac

	payload=$(jq -cn --arg model "$model" --arg prompt "$text" --arg ka "$keep_alive" \
		'{model: $model, prompt: $prompt, keep_alive: $ka}') || return 0
	response=$(curl -fsS --max-time "$timeout" -H 'Content-Type: application/json' \
		-d "$payload" "${host}/api/embeddings" 2>/dev/null) || return 0

	printf '%s' "$response" \
		| jq -c 'select((.embedding | type) == "array" and (.embedding | length) > 0) | .embedding' 2>/dev/null \
		|| true
	return 0
}
```

- [ ] **Step 5: Run it and confirm it passes**, then run `npm run test:shellcheck`. Both pass.

- [ ] **Step 6: Commit** with `/git-workflow:commit`.

### Task B3: Find the best cross-project match

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-recur.mjs`
- Test: `test/node/librarian-lesson-recur.test.mjs`

**Interfaces:**
- Consumes: `cosine` (A1).
- Produces:
  - `bestMatch(own: {key, vector, model}, others: {id, key, status, unresolved, vector, model}[], threshold: number): {partner_id, partner_key, partner_status, partner_unresolved, similarity} | null`. Skips its own key and any other model. Returns the highest similarity at or above `threshold`, ties going to the first seen.
  - CLI: `node librarian-lesson-recur.mjs match <onlooker_dir> <key> <id> <threshold>` prints `bestMatch`'s result as compact JSON, or nothing. It reads `<onlooker_dir>/librarian/*/lessons/proposals/*.json`, where a proposal's vector is `.embedding.vector` and its model `.embedding.model`.

- [ ] **Step 1: Write the failing tests.** Append to `test/node/librarian-lesson-recur.test.mjs`, adding `bestMatch` to the import:

```js
test('bestMatch takes the most similar candidate from another project', () => {
  const own = { key: 'A', vector: [1, 0], model: 'm' };
  const others = [
    { id: 'a2', key: 'A', status: 'pending', unresolved: [], vector: [1, 0], model: 'm' },
    { id: 'b1', key: 'B', status: 'pending', unresolved: [], vector: [1, 0.5], model: 'm' },
    { id: 'c1', key: 'C', status: 'approved', unresolved: ['x'], vector: [1, 0.1], model: 'm' },
  ];
  const m = bestMatch(own, others, 0.8);
  assert.equal(m.partner_id, 'c1');
  assert.equal(m.partner_key, 'C');
  assert.equal(m.partner_status, 'approved');
  assert.equal(m.partner_unresolved, 1);
});

test('bestMatch ignores other models and anything below the threshold', () => {
  const own = { key: 'A', vector: [1, 0], model: 'm' };
  const others = [
    { id: 'b1', key: 'B', status: 'pending', unresolved: [], vector: [1, 0], model: 'other' },
    { id: 'b2', key: 'B', status: 'pending', unresolved: [], vector: [0, 1], model: 'm' },
  ];
  assert.equal(bestMatch(own, others, 0.5), null);
});
```

Add a CLI test that builds a two-key fixture store in `mkdtempSync(path.join(os.tmpdir(), 'recur-'))`, runs `execFileSync('node', [libPath, 'match', dir, 'A', 'a1', '0.9'])`, and asserts the JSON's `partner_id`. Also check that an unknown `<id>` prints the empty string.

- [ ] **Step 2: Run the tests and confirm they fail.** `node --test test/node/librarian-lesson-recur.test.mjs` fails with `bestMatch is not a function`.

- [ ] **Step 3: Implement.** Append to `librarian-lesson-recur.mjs`:

```js
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// The most similar candidate in a different project, at or above threshold,
// or null. Vectors from another embedding model are never compared: their
// similarities mean nothing against this threshold.
export function bestMatch(own, others, threshold) {
  let best = null;
  for (const o of others) {
    if (o.key === own.key || o.model !== own.model) continue;
    const similarity = cosine(own.vector, o.vector);
    if (similarity === null || similarity < threshold) continue;
    if (best === null || similarity > best.similarity) {
      best = {
        partner_id: o.id,
        partner_key: o.key,
        partner_status: o.status,
        partner_unresolved: Array.isArray(o.unresolved) ? o.unresolved.length : 0,
        similarity: Number(similarity.toFixed(4)),
      };
    }
  }
  return best;
}

function loadProposal(file) {
  try {
    return JSON.parse(readFileSync(file, 'utf8'));
  } catch {
    return null;
  }
}

// Usage: node librarian-lesson-recur.mjs match <onlooker_dir> <key> <id> <threshold>
function main(argv) {
  const [cmd, onlookerDir, key, id, thresholdArg] = argv;
  if (cmd !== 'match') return;
  const threshold = Number(thresholdArg);
  if (!onlookerDir || !key || !id || !(threshold > 0 && threshold <= 1)) return;
  const store = path.join(onlookerDir, 'librarian');
  const own = loadProposal(path.join(store, key, 'lessons', 'proposals', `${id}.json`));
  if (!own?.embedding?.vector) return;
  const others = [];
  for (const k of readdirSync(store)) {
    if (k === key) continue;
    const dir = path.join(store, k, 'lessons', 'proposals');
    if (!existsSync(dir)) continue;
    for (const f of readdirSync(dir).filter((n) => n.endsWith('.json'))) {
      const p = loadProposal(path.join(dir, f));
      if (!p?.embedding?.vector) continue;
      others.push({
        id: p.id,
        key: k,
        status: p.status,
        unresolved: p.candidate?.evidence?.unresolved ?? [],
        vector: p.embedding.vector,
        model: p.embedding.model,
      });
    }
  }
  const m = bestMatch({ key, vector: own.embedding.vector, model: own.embedding.model }, others, threshold);
  if (m) process.stdout.write(JSON.stringify(m));
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch {
    // Fail-soft: the caller treats no output as no match.
  }
}
```

Move the new `import` lines to the top of the file with the others.

- [ ] **Step 4: Run the tests and confirm they pass.** `node --test test/node/librarian-lesson-recur.test.mjs`, all pass.

- [ ] **Step 5: Commit** with `/git-workflow:commit`.

### Task B4: `librarian_lesson_recur`

**Files:**
- Create: `plugins/librarian/scripts/lib/librarian-lesson-recur.sh`
- Test: `test/bats/librarian-lesson-recur.bats`

**Interfaces:**
- Consumes: `librarian_lesson_embed` and `librarian_lesson_embed_model` (B2), the `match` CLI (B3), and `librarian_lessons_dir`, `librarian_lesson_write_atomic` and `librarian_lesson_emit` (storage).
- Produces:
  - `librarian_lesson_recur <key> <lesson_id>`, which always returns 0 and prints nothing.
  - `librarian_lesson_recur_threshold`, which prints the configured threshold if it is a number in (0, 1], else nothing.
  - `librarian_lesson_recur_visibility`, which prints `private` or `org` (default `org`).
  - Side effects, on a match only: the new proposal gains `embedding: {model, vector}` and `recurred_in: [partner_key…]`. One row `{lesson_id, partner_project_key, partner_id, similarity, at}` is appended to the **partner's** `lessons/recurred.jsonl`. `librarian.lesson.recurred` is emitted. If the outcome is `confirmed`, the new proposal is set to `status: "confirmed"`, `asserted_by: "recurrence"`, `visibility`, `confirmed_at`.

**Why the partner gets an append rather than a rewrite:** the partner may be mid-review in its own project. Rewriting its proposal could clobber a person's `nominate` that landed between the read and the write. An append-only file next to it can't lose anyone's edit. This departs from the spec's "records `recurred_in` on both proposals". Note it in the PR description.

- [ ] **Step 1: Write the failing tests.** `test/bats/librarian-lesson-recur.bats` gets the B2 setup, with the curl stub returning `{"embedding":[1,0]}`, plus `librarian-lesson-storage.sh`, `librarian-ulid.sh` and `librarian-lesson-recur.sh` sourced. Before each test it sets threshold and enabled through a project `.claude/settings.json` (ADR-004 overrides) and reloads config:

```bash
_settings() { # <enabled> <threshold> [visibility]
	mkdir -p "${BATS_TEST_TMPDIR}/.claude"
	jq -n --argjson e "$1" --argjson t "$2" --arg v "${3:-org}" \
		'{librarian: {lesson_recur: {enabled: $e, threshold: $t, visibility: $v}}}' \
		> "${BATS_TEST_TMPDIR}/.claude/settings.json"
	librarian_config_load "$BATS_TEST_TMPDIR"
}

# <key> <id> <status> <vector_json|""> [unresolved_json]
_proposal() {
	local dir="${ONLOOKER_DIR}/librarian/$1/lessons/proposals"
	mkdir -p "$dir"
	jq -n --arg id "$2" --arg s "$3" --arg v "$4" --argjson u "${5:-[]}" '
		{id: $id, status: $s, created_at: "2026-12-02T00:00:00Z",
		 candidate: {claim: "Pin vitest to 3.x when vite is 5.x.", rationale: "r",
		   evidence: {project_key: "k", unresolved: $u},
		   applies_to: {stack: ["vitest"], topics: [], file_patterns: [], task_kinds: [],
		     scope: {kind: "versioned", versions: {vitest: ">=3 <4"}}}}}
		| if $v == "" then . else .embedding = {model: "nomic-embed-text", vector: ($v | fromjson)} end' \
		> "${dir}/$2.json"
}
```

The tests, each asserting one thing:
1. **Flag off does nothing.** `_settings false 0.9`. New `A/n1` pending with no vector, partner `B/p1` pending `[1,0]`. Expect `n1` unchanged (no `.embedding`), no `B/lessons/recurred.jsonl`, and no `librarian.lesson.recurred` in `$ONLOOKER_EVENTS_LOG`.
2. **On with a null threshold does nothing.** `_settings true null`. Same assertions.
3. **A match confirms the new candidate.** `_settings true 0.9`. `n1` gets `status == "confirmed"`, `asserted_by == "recurrence"`, `visibility == "org"`, `recurred_in == ["B"]`, and `.embedding.model == "nomic-embed-text"`. `B/lessons/recurred.jsonl` has one row with `lesson_id == "p1"` and `partner_id == "n1"`. `p1.json` is byte-identical to before (`cmp`). One `librarian.lesson.recurred` event has `payload.outcome == "confirmed"` and `payload.partner_id == "p1"`.
4. **A confirmed or approved partner makes it a duplicate.** `p1` is `approved`. `n1` stays `pending`, and the event's outcome is `duplicate`.
5. **Unresolved on either side blocks confirmation.** Run it twice, once with `n1`'s `unresolved` as `["bsd-awk"]` and once with `p1`'s. `n1` stays `pending` and the outcome is `unresolved`.
6. **No partner above the threshold.** `p1` vector `[0,1]`. `n1` stores its embedding, has no `recurred_in`, and nothing is emitted.
7. **A failed embed is fail-soft.** curl stub rc 7. `n1` is unchanged and the exit is 0.
8. **Visibility is never public.** `_settings true 0.9 public`. After a match, `n1.visibility == "org"`.
9. **Private is honored.** `_settings true 0.9 private` gives `n1.visibility == "private"`.

Use `await_events` only if the emit turns out to be detached. In this design it is synchronous, so read the log directly with `jq`.

- [ ] **Step 2: Run them and confirm they fail.** `scripts/test/run-bats.sh test/bats/librarian-lesson-recur.bats` fails because the lib does not exist.

- [ ] **Step 3: Implement**

```bash
#!/usr/bin/env bash
# librarian-lesson-recur.sh: recurrence, rollout step 6 (ADR-005, D7). A
# candidate whose claim matches one in a different project is evidence the
# lesson travels, and is confirmed for the unattended jury. It is still judged
# on the stricter rubric and held for the veto window, because nobody was
# present (librarian_lesson_is_unattended).
#
# Off unless librarian.lesson_recur.enabled is true AND a threshold is set. The
# threshold has no default: it comes from
# docs/measurements/2026-12-02-recur-threshold/.
#
# Only the NEW candidate is ever confirmed. The partner may be mid-review in
# its own project, so it is never rewritten: the match is appended to its
# project's lessons/recurred.jsonl instead, which cannot clobber a person's
# nominate.
#
# Runs inside the detached transform, never at SessionEnd (ADR-003). Needs
# librarian-config.sh, librarian-lesson-storage.sh and librarian-lesson-embed.sh
# sourced.

_LIBRARIAN_LESSON_RECUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# A number in (0, 1], or nothing.
librarian_lesson_recur_threshold() {
	local t
	t=$(librarian_config_get '.librarian.lesson_recur.threshold' 2>/dev/null)
	jq -en --arg t "$t" '$t | tonumber | select(. > 0 and . <= 1)' 2>/dev/null || true
}

# private or org. public is refused: recurrence across one person's projects
# is evidence a lesson travels between them, not that it holds for everyone.
librarian_lesson_recur_visibility() {
	local v
	v=$(librarian_config_get '.librarian.lesson_recur.visibility' 2>/dev/null)
	case "$v" in private) printf 'private' ;; *) printf 'org' ;; esac
}

# Usage: librarian_lesson_recur <key> <lesson_id>
librarian_lesson_recur() {
	local key="${1:-}" id="${2:-}"
	[[ -z "$key" || -z "$id" ]] && return 0
	[[ "$(librarian_config_get '.librarian.lesson_recur.enabled' 2>/dev/null)" == "true" ]] || return 0
	local threshold
	threshold=$(librarian_lesson_recur_threshold)
	[[ -z "$threshold" ]] && return 0
	command -v node >/dev/null 2>&1 || return 0

	local path claim vector model updated
	path="$(librarian_lessons_dir "$key")/proposals/${id}.json"
	[[ -f "$path" ]] || return 0
	claim=$(jq -r '.candidate.claim // ""' "$path" 2>/dev/null)
	vector=$(librarian_lesson_embed "$claim")
	[[ -z "$vector" ]] && return 0
	model=$(librarian_lesson_embed_model)
	updated=$(jq -c --arg m "$model" --argjson v "$vector" '.embedding = {model: $m, vector: $v}' "$path" 2>/dev/null) || return 0
	librarian_lesson_write_atomic "$path" "$updated" || return 0

	local match
	match=$(node "${_LIBRARIAN_LESSON_RECUR_DIR}/librarian-lesson-recur.mjs" match \
		"${ONLOOKER_DIR:-$HOME/.onlooker}" "$key" "$id" "$threshold" 2>/dev/null) || match=""
	[[ -z "$match" ]] && return 0

	local partner_key partner_id partner_status partner_unresolved similarity own_status own_unresolved
	IFS=$'\t' read -r partner_key partner_id partner_status partner_unresolved similarity < <(
		printf '%s' "$match" | jq -r '[.partner_key, .partner_id, .partner_status, .partner_unresolved, .similarity] | @tsv')
	own_status=$(jq -r '.status // ""' "$path" 2>/dev/null)
	own_unresolved=$(jq -r '(.candidate.evidence.unresolved // []) | length' "$path" 2>/dev/null)

	local outcome
	if [[ "$own_status" != "pending" ]]; then
		outcome=not_pending
	elif [[ "$partner_status" == "confirmed" || "$partner_status" == "approved" ]]; then
		outcome=duplicate
	elif [[ "$own_unresolved" != "0" || "$partner_unresolved" != "0" ]]; then
		outcome=unresolved
	else
		outcome=confirmed
	fi

	local now visibility
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	visibility=$(librarian_lesson_recur_visibility)
	updated=$(jq -c --arg pk "$partner_key" --arg o "$outcome" --arg vis "$visibility" --arg t "$now" '
		.recurred_in = ((.recurred_in // []) + [$pk] | unique)
		| if $o == "confirmed"
		  then . + {status: "confirmed", asserted_by: "recurrence", visibility: $vis, confirmed_at: $t}
		  else . end' "$path" 2>/dev/null) || return 0
	librarian_lesson_write_atomic "$path" "$updated" || return 0

	# One line per printf, so a concurrent appender cannot interleave it.
	local partner_log
	partner_log="$(librarian_lessons_dir "$partner_key")/recurred.jsonl"
	printf '%s\n' "$(jq -cn --arg l "$partner_id" --arg k "$key" --arg p "$id" \
		--argjson s "$similarity" --arg t "$now" \
		'{lesson_id: $l, partner_project_key: $k, partner_id: $p, similarity: $s, at: $t}')" \
		>> "$partner_log" 2>/dev/null || true

	librarian_lesson_emit "librarian.lesson.recurred" "$(jq -cn \
		--arg l "$id" --arg p "$partner_id" --arg k "$partner_key" \
		--argjson s "$similarity" --arg o "$outcome" \
		'{lesson_id: $l, partner_id: $p, partner_project_key: $k, similarity: $s, outcome: $o}')"
	return 0
}
```

- [ ] **Step 4: Run the tests and confirm they pass**, then `npm run test:shellcheck`. All pass.

- [ ] **Step 5: Commit** with `/git-workflow:commit`.

### Task B5: Wire into the transform, register the event, turn on the threshold

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-lesson-transform.sh` (~L360, after `write_proposal`)
- Modify: `plugins/librarian/scripts/lib/librarian-classify-worker.sh` and `librarian-cli.sh`: source `librarian-lesson-embed.sh` and `librarian-lesson-recur.sh` beside their transform source
- Modify: `test/bus-coverage.json`: add `librarian.lesson.recurred` to `expected`
- Modify: `plugins/librarian/config.json`: set `threshold` from PR A
- Test: `test/bats/librarian-lesson-transform.bats`

- [ ] **Step 1: Write the failing test.** In `librarian-lesson-transform.bats`, with the file's existing stubbed `claude`, add a partner proposal in another key with vector `[1,0]`, the curl stub from B2 returning `[1,0]`, and settings `enabled: true, threshold: 0.9`. Assert that the transformed proposal comes back `confirmed` with `asserted_by == "recurrence"`, and that `transform_one`'s stdout is still exactly `proposed:<id>`. Add a second test where the flag is off and the proposal stays `pending`.

- [ ] **Step 2: Run it and confirm it fails.** `scripts/test/run-bats.sh test/bats/librarian-lesson-transform.bats`, and the new test fails with status `pending`.

- [ ] **Step 3: Implement.** In `librarian_lesson_transform_one`, right after the `write_proposal` block:

```bash
	# Rollout step 6: a claim that recurs in another project is confirmed for
	# the unattended jury. A no-op unless librarian.lesson_recur is enabled with
	# a measured threshold. Never changes this function's route on stdout.
	if declare -F librarian_lesson_recur >/dev/null 2>&1; then
		librarian_lesson_recur "$key" "$id" >/dev/null 2>&1 || true
	fi
```

`declare -F` keeps a caller that hasn't sourced the lib working as it does today, which is the transform's existing fail-soft habit. Then add the two `source` lines, each with its `# shellcheck source=` comment, in `librarian-classify-worker.sh` (after `librarian-lesson-transform.sh`'s) and in `librarian-cli.sh` (where it sources the transform; see its L30 comment). Add `"librarian.lesson.recurred"` to `expected` in `test/bus-coverage.json`, keeping it alphabetical.

- [ ] **Step 4: Run the tests and confirm they pass.** `scripts/test/run-bats.sh test/bats/librarian-lesson-transform.bats test/bats/librarian-lesson-recur.bats` then `npm run test:bus`, all pass.

- [ ] **Step 5: Set the measured threshold.** In `config.json`, set `"threshold": <results.json threshold>`. Leave `enabled` `false`: turning it on in this repo is a separate decision, made in `.claude/settings.json` (next to `lesson_auto.enabled`), not a shipped default.

- [ ] **Step 6: Commit** the wiring, then the threshold separately with `/git-workflow:commit`, citing `docs/measurements/2026-12-02-recur-threshold/README.md` in the threshold commit's body.

### Task B6: Backfill vectors and document it

Turning recurrence on with an empty vector corpus means nothing matches until two new candidates land in different projects. `lessons embed` gives the existing store vectors. It **only embeds**: it never runs the match, because confirming the whole backlog at once is exactly the unattended mass confirmation ADR-005 removed.

**Files:**
- Modify: `plugins/librarian/scripts/lib/librarian-cli.sh`: add `librarian_cli_lessons_embed`, its usage line in the header, and the dispatch case next to `reobserve)` (~L1262)
- Modify: `plugins/librarian/skills/librarian/SKILL.md`: add `embed` to the `lessons <…>` usage line and a short paragraph
- Modify: `plugins/librarian/README.md`: a "Recurrence" section covering the flag, the threshold and its measurement, org visibility, `lessons embed`, and the partner's `recurred.jsonl`
- Test: `test/bats/librarian-lesson-recur.bats`

**Interfaces:**
- Produces: `librarian_cli lessons embed [--all-projects]`. It embeds every proposal in the current project (or in every project under `$ONLOOKER_DIR/librarian`) whose `.embedding.model` isn't the configured model, then prints `embedded <n>, failed <m>`. It works with the flag off, since it only prepares the corpus.

- [ ] **Step 1: Write the failing tests.** Two pending proposals without vectors, one with a current-model vector, and the curl stub returning `[1,0]`. `librarian_cli lessons embed` prints `embedded 2, failed 0`, leaves the third proposal byte-identical, and changes no `status`. With the curl stub failing, it prints `embedded 0, failed 2`.

- [ ] **Step 2: Run them and confirm they fail.** Unknown subcommand.

- [ ] **Step 3: Implement**

```bash
# Give stored candidates a vector, so recurrence has something to match a new
# candidate against. Embeds only: it never matches or confirms, because
# confirming the whole backlog at once is the unattended mass confirmation
# ADR-005 removed. Works with recurrence off.
#
# Usage: librarian_cli_lessons_embed [--all-projects] [cwd]
librarian_cli_lessons_embed() {
	local scope="${1:-}" cwd="${2:-$(pwd)}"
	[[ "$scope" != "--all-projects" ]] && { cwd="${1:-$cwd}"; scope=""; }
	librarian_config_load "$cwd"
	local model dirs=() n=0 failed=0
	model=$(librarian_lesson_embed_model)
	if [[ "$scope" == "--all-projects" ]]; then
		local d
		for d in "${ONLOOKER_DIR:-$HOME/.onlooker}"/librarian/*/lessons/proposals; do
			[[ -d "$d" ]] && dirs+=("$d")
		done
	else
		# A nameref, never $(...): see the reobserve neighbor and the handoff.
		local key
		_librarian_cli_project_key key "$cwd"
		[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
		dirs+=("$(librarian_lessons_dir "$key")/proposals")
	fi
	local dir f claim vector updated
	for dir in "${dirs[@]}"; do
		for f in "$dir"/*.json; do
			[[ -f "$f" ]] || continue
			[[ "$(jq -r '.embedding.model // ""' "$f" 2>/dev/null)" == "$model" ]] && continue
			claim=$(jq -r '.candidate.claim // ""' "$f" 2>/dev/null)
			vector=$(librarian_lesson_embed "$claim")
			if [[ -z "$vector" ]]; then failed=$((failed + 1)); continue; fi
			updated=$(jq -c --arg m "$model" --argjson v "$vector" '.embedding = {model: $m, vector: $v}' "$f") \
				&& librarian_lesson_write_atomic "$f" "$updated" \
				&& n=$((n + 1)) || failed=$((failed + 1))
		done
	done
	printf 'embedded %s, failed %s\n' "$n" "$failed"
}
```

Then add `embed) librarian_cli_lessons_embed "$@" ;;` to the dispatch.

- [ ] **Step 4: Run the tests and confirm they pass**, then run the full gate: `npm run test:ci`. Everything passes, except the ACL-only grant test that already fails on `main` (test 1127 on 2026-12-02). If that one fails, confirm it also fails on `origin/main` and say so in the PR.

- [ ] **Step 5: Docs.** In `SKILL.md`, add `|embed [--all-projects]` to the usage line and one paragraph saying it prepares vectors for recurrence, changes no status, and is safe to run anytime. In the README, add the "Recurrence" section. In `plugins/librarian/docs/adr/005-…md`, if it has a rollout or status section, mark step 6 shipped behind its flag.

- [ ] **Step 6: Commit, then open PR B** with `/git-workflow:pr`. In the description, state the deviation from the spec (the partner gets an append, not a rewrite) and that `enabled` stays `false`.

---

## After PR B merges (not tasks, decisions)

- Turning it on here means `librarian.lesson_recur.enabled: true` in `.claude/settings.json`, then `librarian_cli lessons embed --all-projects` once.
- ONL-198 becomes the review of recurrence-fed verdicts. It counts `librarian.lesson.judged` with `asserted_by == "recurrence"`, and no longer the `autojury.complete` sum, which still includes the leftover model-asserted lessons.
- The 8 leftover `confirmed`, model-asserted lessons in this project stay in the unattended queue (B1 keeps `model` unattended). Whether to keep jurying them is a separate call, recorded on ONL-198.
