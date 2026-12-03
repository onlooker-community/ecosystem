// The vector math behind lesson recurrence (rollout step 6): which candidates
// in different projects make the same claim, and the threshold that says so.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  cosine,
  crossProjectPairs,
  pickThreshold,
  sweep,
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
