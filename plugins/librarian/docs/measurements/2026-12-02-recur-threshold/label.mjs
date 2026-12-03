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
const rows = readFileSync(file, 'utf8')
  .split('\n')
  .filter(Boolean)
  .map((l) => JSON.parse(l));
const save = () => writeFileSync(file, `${rows.map((r) => JSON.stringify(r)).join('\n')}\n`);

console.log(`same      = following either claim, a person would do the same thing in the same situation
different = same topic but different advice, one is a special case, or unsure
keys: s same, d different, k skip, q quit\n`);

const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
const todo = rows.filter((r) => r.label === null);
let n = 0;
for (const r of todo) {
  n += 1;
  console.log(`\n[${n}/${todo.length}] ${r.kind} · similarity ${r.similarity}  (${r.a_key} / ${r.b_key})`);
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
