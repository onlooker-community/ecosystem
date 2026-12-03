// Recurrence (rollout step 6): a lesson candidate whose claim matches one in a
// different project is evidence the lesson travels (ADR-005, D7). This file is
// the vector math. The threshold it is compared against comes from the
// measurement in docs/measurements/2026-12-02-recur-threshold/, never a guess.

// Cosine similarity, or null when the two cannot be compared: different
// lengths, empty, a zero vector, or a non-finite element (NaN, Infinity). Vectors from different embedding models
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
  const s = dot / Math.sqrt(na * nb);
  return Number.isFinite(s) ? s : null;
}

// The one pair loop behind both exports. floorFor(kind) gives the floor for a
// "cross" (different project) or "same" (same project) pair, or undefined to
// skip that kind. Each unordered pair is visited once, most similar first.
function scanPairs(items, floorFor) {
  const pairs = [];
  for (let i = 0; i < items.length; i++) {
    for (let j = i + 1; j < items.length; j++) {
      const x = items[i];
      const y = items[j];
      const kind = x.key === y.key ? 'same' : 'cross';
      const floor = floorFor(kind);
      if (floor === undefined) continue;
      const similarity = cosine(x.vector, y.vector);
      if (similarity === null || similarity < floor) continue;
      pairs.push({ a: x.id, b: y.id, a_key: x.key, b_key: y.key, similarity, kind });
    }
  }
  return pairs.sort((p, q) => q.similarity - p.similarity);
}

// Every unordered pair from different projects at or above floor, most
// similar first. Same-project pairs are skipped: a claim repeated inside one
// project says nothing about whether it travels.
export function crossProjectPairs(items, floor) {
  return scanPairs(items, (kind) => (kind === 'cross' ? floor : undefined)).map(({ kind, ...pair }) => pair);
}

// The pairs a person labels: cross-project pairs at or above crossFloor, plus
// same-project pairs at or above sameFloor. A same-project pair is not evidence
// of recurrence, but the same-project band fills in where the threshold lands.
// Each row carries its kind.
export function labelingPairs(items, crossFloor, sameFloor) {
  return scanPairs(items, (kind) => (kind === 'cross' ? crossFloor : sameFloor));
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
// two, and recurrence is not viable with it. `rows` must be in ascending
// threshold order: find() returns the first, so the lowest, passing row.
export function pickThreshold(rows) {
  const ok = rows.find((r) => r.different === 0 && r.same > 0);
  return ok ? ok.threshold : null;
}
