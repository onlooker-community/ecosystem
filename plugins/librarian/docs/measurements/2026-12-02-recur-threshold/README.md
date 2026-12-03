# Where lesson recurrence should match — 2026-12-02

ONL-320 proposes confirming a lesson candidate when a near-identical one
already exists. "Near-identical" needs a cutoff, and the spec says the cutoff
has no default until a measurement sets one. This measures it: embed the stored
claims, list the closest pairs, have the owner label each pair `same` or
`different`, and take the lowest threshold with no `different` at or above it.

No claim text is committed. This repo is public, so the files here hold ids,
project keys, similarities, kinds and labels only.

## What was run

| | |
| --- | --- |
| date | 2026-12-02 |
| ecosystem checkout | `50686263` on `meagan/onl-320-recurrence-threshold` |
| store | `~/.onlooker/librarian`, 235 lesson candidates |
| embedder | `nomic-embed-text` via ollama, no prefix |
| cross-project floor | 0.65 |
| same-project floor | 0.70 |
| pairs listed | 148: 62 cross-project, 86 same-project |
| pairs labeled | 47: 29 `same`, 18 `different` |
| pairs left unlabeled | 101 |
| labels | Meagan's, by hand, with `label.mjs` |

Reproduce, from this directory:

```bash
FLOOR=0.65 SAME_FLOOR=0.70 OLLAMA_MODEL=nomic-embed-text PREFIX= node run.mjs
node label.mjs
FLOOR=0.65 SAME_FLOOR=0.70 OLLAMA_MODEL=nomic-embed-text PREFIX= node reduce.mjs <to-label.jsonl>
```

`run.mjs` and `label.mjs` work on `to-label.jsonl`, which holds the claims and
stays outside the repo. Only `reduce.mjs` output is committed, so a rerun of
the last step needs the original file.

### First-run distribution

Before any labeling, for context:

- Cross-project: 15,783 pairs. 6 reach 0.70, 2 reach 0.75, and the max is 0.859.
- Same-project: 11,712 pairs. 86 reach 0.70 and 13 reach 0.80.

Same-project pairs are in the label set because what counts as "the same
lesson" does not depend on the project (decision, 2026-12-02). The
cross-project tail alone had only 6 pairs at or above 0.70.

### How the labeling went

Meagan labeled top-down in similarity order and stopped after a run of
`different` answers. Every listed pair at or above 0.7408 is labeled. The 101
unlabeled pairs all sit below that, with a highest of 0.7406.

That is sound for picking the threshold. The pick is the lowest threshold with
no `different` at or above it, so labels below the highest `different` cannot
change it. The unlabeled pairs only leave recall below that point unmeasured.

| kind | labeled `same` | labeled `different` |
| --- | ---: | ---: |
| cross-project | 1 | 1 |
| same-project | 28 | 17 |

## Result

Columns are the pairs a threshold would call a match, split by label. Rows
below 0.75 are identical because nothing labeled lies between 0.7408 and 0.75.

```
threshold  matched  same  different
     0.65       47    29         18
     0.66       47    29         18
     0.67       47    29         18
     0.68       47    29         18
     0.69       47    29         18
     0.70       47    29         18
     0.71       47    29         18
     0.72       47    29         18
     0.73       47    29         18
     0.74       47    29         18
     0.75       41    28         13
     0.76       34    26          8
     0.77       27    24          3
     0.78       24    23          1
     0.79       19    18          1
     0.80       14    14          0
     0.81       13    13          0
     0.82       12    12          0
     0.83       11    11          0
     0.84        9     9          0
     0.85        7     7          0
     0.86        6     6          0
     0.87        5     5          0
     0.88        5     5          0
     0.89        5     5          0
     0.90        3     3          0
     0.91        3     3          0
     0.92        3     3          0
     0.93        3     3          0
     0.94        1     1          0
     0.95        1     1          0
     0.96        0     0          0
     0.97        0     0          0
     0.98        0     0          0
     0.99        0     0          0

threshold: 0.8
```

**Threshold: 0.80.** At 0.80 the sweep matches 14 labeled pairs, all `same`.
The highest `different` pair is a same-project pair at 0.7964, so the next
row down, 0.79, is the first to take a false match.

## What it means for PR B

If PR B is built, it ships with `lesson_recur.threshold` set to `0.80`, from
`results.json`.

Expected inflow: under PR B's design (task B6), `lessons embed` only embeds and
never matches. Recurrence runs only at transform, for new candidates. So the
one historical cross-project match, a `same` pair at 0.8586, would not be
confirmed: both its candidates already exist. The other 13 pairs at or above
0.80 are same-project. The forward expectation is about 1 cross-project match
per 2.5 months of new candidates, possibly 0. That figure comes from a store of
235 candidates over about 2.5 months, not a rate per week. The ONL-198 review
can weigh the inflow against that.

The cross-project margin is wider than the pick. The only labeled cross pairs
are one `same` at 0.8586 and one `different` at 0.7517, so a cross-only cutoff
lies somewhere in 0.7517-0.8586 and is not measured any finer.

Two things about how firmly 0.80 holds:

- It rests on one `different` pair just below it, at 0.7964. That errs
  conservative, because the threshold lands higher than a looser cutoff would.
- One mislabel on that pair would move the threshold. It is the only
  `different` at or above 0.78, so if it were really `same` the pick would fall
  to 0.78. The 0.77 row would still hold two `different` (0.7739 and 0.7722),
  so it would stop there.

The owner decides whether to build PR B.

## Limits

- Labeled pairs are only those at or above the floors. Recall below them is
  unmeasured: a true recurrence under 0.65 (cross) or 0.70 (same) is invisible
  here.
- Labeling stopped after a run of `different`. Pairs below 0.7408 are
  unlabeled, so recall under that point is unmeasured too. This does not move
  the pick.
- The label set mixes the two kinds, and the threshold is picked over both. The
  cross-project evidence is thin: 2 labeled pairs, 1 `same` and 1 `different`.
  The 0.80 cutoff is mostly a same-project result.
- All 47 labeled pairs come from two project keys: 36 inside `ee2c...`, 9
  inside `6a76...` and 2 across them. The pairs also overlap: 54 distinct
  candidates make up the 94 pair slots, and one candidate appears in 7 pairs.
  There is less independent evidence than the pair count suggests.
- One labeler, one pass. There is no second opinion on any pair.
- The store is one person's projects, 235 candidates over about 2.5 months.
- Similarities are rounded to four places by `run.mjs`.
