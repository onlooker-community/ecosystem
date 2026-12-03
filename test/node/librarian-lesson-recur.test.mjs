// The vector math behind lesson recurrence (rollout step 6): which candidates
// in different projects make the same claim, and the threshold that says so.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  cosine,
  crossProjectPairs,
  labelingPairs,
  pickThreshold,
  sweep,
} from '../../plugins/librarian/scripts/lib/librarian-lesson-recur.mjs';

test('cosine of identical vectors is 1 and of orthogonal ones is 0', () => {
  assert.equal(cosine([1, 2, 3], [1, 2, 3]).toFixed(6), '1.000000');
  assert.equal(cosine([1, 0], [0, 1]), 0);
});

test('cosine returns null for a non-finite element', () => {
  assert.equal(cosine([NaN, 1], [1, 1]), null);
  assert.equal(cosine([Infinity, 1], [1, 1]), null);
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

// Five candidates in three projects. Similarities, by pair:
//   A1-A2 same 0.6   A1-A3 same 0.8   A2-A3 same 0.96
//   A1-B1 cross 1    A2-B1 cross 0.6  A3-B1 cross 0.8
//   A1-C1 cross 0.6  A2-C1 cross 1    A3-C1 cross 0.96   B1-C1 cross 0.6
const labelItems = [
  { id: 'A1', key: 'A', vector: [1, 0] },
  { id: 'A2', key: 'A', vector: [0.6, 0.8] },
  { id: 'A3', key: 'A', vector: [0.8, 0.6] },
  { id: 'B1', key: 'B', vector: [1, 0] },
  { id: 'C1', key: 'C', vector: [0.6, 0.8] },
];

test('labelingPairs keeps same-project pairs only at or above sameFloor', () => {
  const pairs = labelingPairs(labelItems, 0.65, 0.7).filter((p) => p.kind === 'same');
  assert.deepEqual(pairs.map((p) => [p.a, p.b].sort().join('-')).sort(), ['A1-A3', 'A2-A3']);
});

test('labelingPairs keeps cross-project pairs only at or above crossFloor', () => {
  const pairs = labelingPairs(labelItems, 0.65, 0.7).filter((p) => p.kind === 'cross');
  assert.deepEqual(pairs.map((p) => [p.a, p.b].sort().join('-')).sort(), ['A2-C1', 'A1-B1', 'A3-B1', 'A3-C1'].sort());
  assert.ok(pairs.every((p) => p.a_key !== p.b_key));
});

test('labelingPairs tags kind, lists each unordered pair once, most similar first', () => {
  const pairs = labelingPairs(labelItems, 0.65, 0.7);
  assert.equal(pairs.length, 6);
  const ids = pairs.map((p) => [p.a, p.b].sort().join('-'));
  assert.equal(new Set(ids).size, ids.length);
  for (let i = 1; i < pairs.length; i++) {
    assert.ok(pairs[i - 1].similarity >= pairs[i].similarity);
  }
  for (const p of pairs) {
    assert.equal(p.kind, p.a_key === p.b_key ? 'same' : 'cross');
  }
});

test('crossProjectPairs output has no kind key', () => {
  const pairs = crossProjectPairs(labelItems, 0.65);
  assert.ok(pairs.every((p) => !('kind' in p)));
  assert.ok(pairs.every((p) => p.a_key !== p.b_key));
});
