#!/usr/bin/env node
// Rollout step 6's measurement: embed every stored candidate's claim and list
// the cross-project pairs above a floor, plus same-project pairs above a second
// floor, for a person to label. Reads the
// lesson store and calls the local embedder; makes no model call and writes
// nothing into the store or this repo. The pairs carry claim text, so they go
// to a scratch directory, never beside this file.
//
// Usage: node run.mjs [onlooker_dir]
// Env:
//   OUT_DIR   where vectors.jsonl and to-label.jsonl go (default $TMPDIR/recur-threshold)
//   FLOOR     lowest similarity listed for a cross-project pair (default 0.65)
//   SAME_FLOOR lowest similarity listed for a same-project pair (default 0.70)
//   PREFIX    text prepended to each claim before embedding (default none,
//             matching historian; nomic documents "clustering: ")
//   OLLAMA_HOST, OLLAMA_MODEL  default http://127.0.0.1:11434, nomic-embed-text

import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { labelingPairs } from '../../../scripts/lib/librarian-lesson-recur.mjs';

const onlookerDir = process.argv[2] ?? path.join(os.homedir(), '.onlooker');
const outDir = process.env.OUT_DIR ?? path.join(os.tmpdir(), 'recur-threshold');
const floor = Number(process.env.FLOOR ?? '0.65');
const sameFloor = Number(process.env.SAME_FLOOR ?? '0.70');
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
    const file = path.join(dir, f);
    let p;
    try {
      p = JSON.parse(readFileSync(file, 'utf8'));
    } catch {
      // Name the file only: a parse error can echo the bytes it tripped on.
      console.error(`skipped unparsable proposal: ${file}`);
      continue;
    }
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
  const lines = readFileSync(cacheFile, 'utf8').split('\n');
  for (const [n, line] of lines.entries()) {
    if (!line) continue;
    let r;
    try {
      r = JSON.parse(line);
    } catch {
      // Name the line only, for the same reason as the proposal files above.
      console.error(`skipped unparsable vectors.jsonl line ${n + 1}`);
      continue;
    }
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
if (fresh.length) writeFileSync(cacheFile, `${fresh.join('\n')}\n`, { flag: 'a' });

const byId = new Map(candidates.map((c) => [c.id, c]));
const pairs = labelingPairs(candidates, floor, sameFloor).map((p) => ({
  ...p,
  similarity: Number(p.similarity.toFixed(4)),
  a_claim: byId.get(p.a).claim,
  b_claim: byId.get(p.b).claim,
  label: null,
}));
const toLabel = path.join(outDir, 'to-label.jsonl');
writeFileSync(toLabel, pairs.map((p) => JSON.stringify(p)).join('\n') + (pairs.length ? '\n' : ''));

const keys = new Set(candidates.map((c) => c.key));
console.log(
  JSON.stringify(
    {
      candidates: candidates.length,
      projects: keys.size,
      embedded_now: fresh.length,
      model,
      prefix,
      floor,
      same_floor: sameFloor,
      pairs_to_label: pairs.length,
      cross_pairs: pairs.filter((p) => p.kind === 'cross').length,
      same_pairs: pairs.filter((p) => p.kind === 'same').length,
      to_label: toLabel,
    },
    null,
    2,
  ),
);
