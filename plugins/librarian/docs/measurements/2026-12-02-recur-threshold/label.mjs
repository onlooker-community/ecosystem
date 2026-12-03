#!/usr/bin/env node
// Walk the unlabeled pairs in to-label.jsonl one at a time and record a label.
// Saves after every answer, so it can be quit and resumed.
//
// Usage: node label.mjs [to_label_path]   (default $TMPDIR/recur-threshold/to-label.jsonl)
import { readFileSync, renameSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';

const file = process.argv[2] ?? path.join(os.tmpdir(), 'recur-threshold', 'to-label.jsonl');
const rows = readFileSync(file, 'utf8')
  .split('\n')
  .filter(Boolean)
  .map((l) => JSON.parse(l));

// Write to a temp file, then rename over the original, so a kill mid-write
// cannot truncate the file that holds every label so far.
const save = () => {
  const tmp = `${file}.tmp`;
  writeFileSync(tmp, `${rows.map((r) => JSON.stringify(r)).join('\n')}\n`);
  renameSync(tmp, file);
};

const todo = rows.filter((r) => r.label === null);

const show = (i) => {
  const r = todo[i];
  console.log(`\n[${i + 1}/${todo.length}] ${r.kind} · similarity ${r.similarity}  (${r.a_key} / ${r.b_key})`);
  console.log(`A: ${r.a_claim}`);
  console.log(`B: ${r.b_claim}`);
};

console.log(`same      = following either claim, a person would do the same thing in the same situation
different = same topic but different advice, one is a special case, or unsure
keys: s same, d different, k skip, q quit\n`);

// Every line maps to exactly one pair, in order. The async iterator buffers
// lines that arrive before the loop is ready to read them, so a burst of
// typed, pasted or piped answers is never dropped.
const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
rl.setPrompt('> ');
// Ctrl-C closes the interface: the loop ends, the summary prints, exit 0.
rl.on('SIGINT', () => rl.close());

let i = 0;
if (todo.length > 0) {
  show(i);
  rl.prompt();
  for await (const line of rl) {
    const ans = line.trim().toLowerCase();
    if (ans === 'q') break;
    if (ans === 's' || ans === 'd') {
      todo[i].label = ans === 's' ? 'same' : 'different';
      save();
      i += 1;
    } else if (ans === 'k') {
      i += 1;
    } else {
      console.log('invalid key, use s/d/k/q');
      show(i);
      rl.prompt();
      continue;
    }
    if (i >= todo.length) break;
    show(i);
    rl.prompt();
  }
}
rl.close();
const done = rows.filter((r) => r.label !== null).length;
console.log(`\nlabeled ${done} of ${rows.length}`);
