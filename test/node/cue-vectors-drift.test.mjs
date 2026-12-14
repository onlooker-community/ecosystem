import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

// plugins/cue/vectors/trigger-match.json is a byte copy of onlooker's file.
// onlooker runs its cases in JavaScript and cue runs them in jq; if the copy
// drifts, the two matchers stop being tested against the same truth and
// nothing says so. This compares the copy with onlooker main.
//
// Network-resilient in the way schema-published.test.mjs is: unreachable
// skips, an HTTP error fails. A 404 here means the vectors are not on main
// yet, or were moved, and either deserves a red run.
//
// CUE_VECTORS_DRIFT_SOURCE=<path> compares against a local file instead of
// fetching, so the pass path can be shown before onlooker's PR is on main.
// CI never sets it.

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const VECTORS = join(ROOT, 'plugins/cue/vectors/trigger-match.json');
const PROVENANCE = join(ROOT, 'plugins/cue/vectors/PROVENANCE.json');

/** The request never got a response: no network, DNS failure, or timeout. */
class Unreachable extends Error {}

async function fetchBytes(url) {
  let res;
  try {
    res = await fetch(url, { signal: AbortSignal.timeout(8000) });
  } catch (err) {
    throw new Unreachable(`${url}: ${err.cause?.message ?? err.message}`);
  }
  if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
  return Buffer.from(await res.arrayBuffer());
}

test('the vendored trigger vectors are byte-identical to onlooker main', async (t) => {
  const provenance = JSON.parse(readFileSync(PROVENANCE, 'utf8'));
  const repo = provenance.source_repo.replace('https://github.com/', '');
  const url = `https://raw.githubusercontent.com/${repo}/${provenance.source_ref}/${provenance.source_path}`;

  let upstream;
  const override = process.env.CUE_VECTORS_DRIFT_SOURCE;
  if (override) {
    upstream = readFileSync(override);
  } else {
    try {
      upstream = await fetchBytes(url);
    } catch (err) {
      if (!(err instanceof Unreachable)) throw err;
      t.skip(`onlooker main unreachable (${err.message}); skipping drift check`);
      return;
    }
  }

  assert.ok(
    readFileSync(VECTORS).equals(upstream),
    `plugins/cue/vectors/trigger-match.json differs from ${override ?? url}; copy the upstream file over it`,
  );
});

test('every vendored vector case has a unique name', () => {
  const { cases } = JSON.parse(readFileSync(VECTORS, 'utf8'));
  assert.ok(cases.length > 0, 'the vector file has no cases');
  const names = cases.map((c) => c.name);
  const dupes = names.filter((n, i) => names.indexOf(n) !== i);
  assert.deepEqual(dupes, [], `duplicate case names: ${dupes.join(', ')}`);
});
