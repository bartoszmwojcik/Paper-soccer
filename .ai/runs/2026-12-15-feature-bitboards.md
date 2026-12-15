# Execution plan: the learned evaluation's features on the bitboards (#257, E48-S05)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (phase 2, features)
Issue: #257 (epic #252)
Depends on: E48-S01 (#253, PR #262: `bot-tune bench`, the corpus, the references); built on E48-S04 (#256, PR #265, merged)
Claim-Run: e48s05-56ed7eae-2289120

## Goal

A class-1 speedup of the feature computation of the learned evaluation
(20% of level 5's time in the profile: `goalAccess` 5%, `Eval.features`
13% with `reachableEnds` 7%). `Eval.features` builds the reachable end
points as a list of points (`reachableEnds`, then `map`, `maximum`, `sum`,
`length`, `all`), counts the legal passes through a list, and counts each
goal-area density point by point (45 `onField`/`onSide`/`isOccupied` calls
per goal). The new code computes the same integers on the bitboards: the
end points by one flood fill on 128-bit sets summarised in one pass over
their bits, the mobility by a population count of the legal mask, each
density by one masked population count. The features are integers, so
"bit-identical" is plain equality; the search result (move, score, depth,
nodes) is unchanged on every benchmark position at all three reference
levels.

## Why the values are equal

- Every reply feature depends only on the set of end points (count, sum,
  maximum, "all below half"), and "all below half" holds exactly when the
  maximum is below half. The bitboard flood fill finds the same set: the
  undrawn segments the geometry allows (`openEdges`) are the same from both
  ends between two field points (`isSideSegment` is symmetric), goal points
  are dropped before they can end or continue a move, occupied points not
  yet seen are bounced on, free ones are end points.
- `length (legalPasses p) == popCount (legalMask p)` by construction.
- The density mask is the old point set (rows `line - 2 .. line + 2` on the
  field, sides excluded), fixed per board size.

## Scope

- `src/PaperSoccer/Bitboard.hs`: `reachableEndRows` (the summary),
  `goalAreaDensity` and its two masks in `Tables`.
- `src/PaperSoccer/Eval.hs`: `features` uses them.
- `test/FeatureBitboardSpec.hs`: the old computation as the reference;
  exact equality on random positions (every position on the way, finished
  games included) and along bot games, for `E.features`, the summary, the
  densities and the full `featureVector`.

## Non-goals

No other speedup (the leaf pre-check, `escapeFeatures`, `noStuckReply`,
the generator and the table keep their code). No change to the feature
definitions, the model, its file format or its training. No clock, cap or
runtime-setting change; no deploy; no pod hours. `goalAccess` changes only
if a quick unprofiled measurement shows the change moves nodes/s.

## Decision after the quick measurement

An unprofiled check on the first 60 corpus positions (`-N`, 2 runs each)
gave 220 237 / 231 122 nodes/s before and 254 792 / 270 398 after, about
+12 … +17%, with an unchanged checksum. `goalAccess` stays as it is: its two
searches per leaf (own goal, goal attacked) share only their first
breadth-first layer, and a shared search would change the code that
decides k and d for a small share; that is left for a later story.

## Risks

- A different end-point set on some geometry (goal mouth, corners): guarded
  by the exact-equality property and the identity checksum.
- Timing noise on prodesk1: before and after interleaved, 3 runs each, the
  machine checked idle (no other build) before every run.

## Implementation Plan

### Phase 1: the features

1.1 End-point summary, densities and mobility on the bitboards in `Eval.features`
1.2 Property test against the old computation, exact equality

### Phase 2: evidence

2.1 Identity: `bot-tune bench --check` at `search-learned-mlp:250000`, `search-access:250000`, `search-learned-g3:250000`
2.2 Speed: before and after, 3 runs each, interleaved, `+RTS -N` and `+RTS -N -A64m`

## Progress

PR: #270

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the features

- [x] 1.1 End-point summary, densities and mobility on the bitboards in `Eval.features` — 87c15cc
- [x] 1.2 Property test against the old computation, exact equality — ac0fd55 (`test/FeatureBitboardSpec.hs`), review fixes 35fd0b0 (a failed replay fails, a goal-mouth case)

### Phase 2: evidence

- [x] 2.1 Identity at the three reference levels — byte-identical: mlp `b91caeb2cb8e9026` in all 12 timed runs, access `ae3b6f51132c9d18`, g3 `669223ac8b4225ea`; repeated on the final head after the review fixes
- [x] 2.2 Speed, before and after, both runtime settings — total nodes/s, median of 3: `-N` 254 338 → 297 364 (+16.9%), `-N -A64m` 298 802 → 351 192 (+17.5%); spread ≤ 0.92%
