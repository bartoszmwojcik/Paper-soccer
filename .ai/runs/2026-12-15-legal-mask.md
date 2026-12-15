# Execution plan: the legal mask of a point in one step (#255, E48-S03)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (phase 2, item 1)
Issue: #255 (epic #252)
Depends on: E48-S01 (#253, PR #262: `bot-tune bench`, the corpus, the references); stacked on PR #263 (E48-S02)
Claim-Run: e48s03-76bd7cce-2238841

## Goal

A class-1 speedup: `Bitboard.usedMaskAt` reads a point's used directions in
one step from the four direction bitboards (the point's own bit for E, SE, S,
SW; the neighbour's forward bit for W, NW, N, NE) instead of looking each
direction up through `segmentUsed`. `legalMask`, the stuck check of
`passUnchecked` and `legalPasses` stop looping over directions. The search
result (move, score, depth, nodes) is unchanged on every benchmark position
at all three reference levels.

## Scope

- `src/PaperSoccer/Bitboard.hs`: `usedMaskAt` in one step; `legalPasses` walks
  the set bits of the mask; the old direction-by-direction mask kept as
  `usedMaskByDirectionAt`, exported as `usedMaskByDirection` (with `usedMask`)
  for the property test only.
- `test/LegalMaskSpec.hs`: the new mask against the old on random positions
  and along bot games, at every field point, plus the legal mask, the legal
  passes and the stuck check.

## Non-goals

No other speedup (the MLP, the features, the generator's lists, the table
are later stories). No model, clock, cap or runtime-setting change; no
deploy; no pod hours.

## Risks

- A backward lookup off the grid (index below 0, at the first column or
  row): guarded, read as unused, and masked by the geometry as before.
- Timing noise on prodesk1: before and after interleaved, 3 runs each, the
  machine checked idle before every run.

## Implementation Plan

### Phase 1: the mask

1.1 `usedMaskAt` in one step, `legalPasses` over set bits, the old mask kept as the test reference
1.2 `LegalMaskSpec`: property test against the reference

### Phase 2: evidence

2.1 Identity: `bot-tune bench --check` at `search-learned-mlp:250000`, `search-access:250000`, `search-learned-g3:250000`
2.2 Speed: before and after, 3 runs each, interleaved, `+RTS -N` and `+RTS -N -A64m`

## Progress
