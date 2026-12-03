#!/usr/bin/env node
// Reduce the labeled pairs to the threshold. Writes labels.jsonl and
// results.json beside this file, carrying ids, keys, similarities, kinds and
// labels only: this repo is public and the claims stay on the machine they
// came from.
//
// Usage: node reduce.mjs [to_label_path]
// Env: OLLAMA_MODEL, PREFIX, FLOOR, SAME_FLOOR: recorded in results.json; pass what
// run.mjs used. FLOOR is the cross-project floor, SAME_FLOOR the same-project one.
import { readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pickThreshold, sweep } from '../../../scripts/lib/librarian-lesson-recur.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const file = process.argv[2] ?? path.join(os.tmpdir(), 'recur-threshold', 'to-label.jsonl');
const floor = Number(process.env.FLOOR ?? '0.65');
const sameFloor = Number(process.env.SAME_FLOOR ?? '0.70');
const rows = readFileSync(file, 'utf8')
  .split('\n')
  .filter(Boolean)
  .map((l) => JSON.parse(l));
const labeled = rows
  .filter((r) => r.label === 'same' || r.label === 'different')
  .map(({ a, b, a_key, b_key, kind, similarity, label }) => ({ a, b, a_key, b_key, kind, similarity, label }));

// The sweep starts at the lowest floor: below it no pair was listed at all.
const thresholds = [];
for (let t = Math.round(Math.min(floor, sameFloor) * 100); t <= 99; t++) thresholds.push(t / 100);
const table = sweep(labeled, thresholds);
const threshold = pickThreshold(table);

const count = (kind, label) => labeled.filter((r) => r.kind === kind && r.label === label).length;

writeFileSync(path.join(here, 'labels.jsonl'), labeled.map((r) => JSON.stringify(r)).join('\n') + '\n');
const results = {
  model: process.env.OLLAMA_MODEL ?? 'nomic-embed-text',
  prefix: process.env.PREFIX ?? '',
  floor,
  same_floor: sameFloor,
  pairs_listed: rows.length,
  pairs_labeled: labeled.length,
  same: labeled.filter((r) => r.label === 'same').length,
  different: labeled.filter((r) => r.label === 'different').length,
  same_by_kind: { cross: count('cross', 'same'), same: count('same', 'same') },
  different_by_kind: { cross: count('cross', 'different'), same: count('same', 'different') },
  sweep: table,
  threshold,
};
writeFileSync(path.join(here, 'results.json'), JSON.stringify(results, null, 2) + '\n');

console.log('threshold  matched  same  different');
for (const r of table) {
  console.log(
    `${r.threshold.toFixed(2).padStart(9)}  ${String(r.matched).padStart(7)}  ${String(r.same).padStart(4)}  ${String(r.different).padStart(9)}`,
  );
}
console.log(`\nthreshold: ${threshold ?? 'none, recurrence is not viable with this embedder'}`);
