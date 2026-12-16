# Execution plan: the move generator with less allocation, in the same order (#258, E48-S06)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (phase 2, generator)
Issue: #258 (epic #252)
Depends on: E48-S01 (#253, PR #262: `bot-tune bench`, the corpus, the references); built on E48-S05 (#257, PR #270, merged)
Claim-Run: e48s06-1797365997

## Goal

A class-1 speedup of the move generator's own work (`movesUntilCap` in
`src/PaperSoccer/Search.hs`; its lists, `IntSet` and `IntMap` dedupe were
13% of level 5's time in the profile, before S03–S05). Each expansion built
three lists over the kids (`kids`, `done`, `open`) plus a fourth for the
win check, appended `open ++ rest` and `done ++ acc`, and at the end
reversed the whole list of finished moves, duplicates included, into
`IM.fromListWith`; the queued hashes sat in an `IntSet`. The new code walks
the legal-pass bits of each position once, keeps the open positions on a
strict stack, the queued hashes in an unboxed open-addressing table, and
puts each finished move straight into the result map, the first one
generated kept. The pass calls (`passUnchecked`, `legalMask`) are
untouched.

## Why the result is the same

- The kids are visited in `directionIndex` order, the order of
  `legalPasses` (one step per set bit of `legalMask`).
- The first finished kid that satisfies the stop predicate still ends the
  generation with that move alone and `n + 1` expansions.
- Open kids are checked against the set of hashes queued before the
  expansion and only then added to it; they go on the stack with the first
  pass on top, as `open ++ rest` did.
- The old `dedupe` kept, per end hash, the first entry of `reverse acc`:
  expansions in generation order, within one expansion the passes in
  reverse order, and at the cap the greedily finished branches after all
  finished moves, the bottom of the stack first. The new code inserts in
  exactly that order with "keep if present", so every end hash keeps the
  same move. The list is the map's elements, ascending by the hash as an
  `Int`, as before.

## Scope

- `src/PaperSoccer/Search.hs`: `movesUntilCap` (exported for the test), a
  strict `Stack`, the `Seen` table.
- `test/MoveGenSpec.hs`: the old generator as the reference; exact equality
  of the move list (passes, end positions, order), the expansion count and
  the flags, for four stop predicates at small caps and a cap of 5000 on
  random positions (a random prefix of a random game, 1 000 cases), and for
  two predicates at the safety cap and two small caps at every position
  along the bot games. The module runs in about 15 s on prodesk1.

## Non-goals

No other speedup: `passUnchecked`, `legalMask`, `orderMoves`,
`goalMaybeReachable` and the transposition table (E48-S07) keep their code.
No change to the move order, the cap, the clock or the runtime settings; no
deploy; no pod hours.

## Decision after the quick measurement

An unprofiled check on the first 60 corpus positions (`-N`, 2 runs each,
interleaved, prodesk1 idle) compared three builds, all with the same
results file:

| build | total nodes/s |
|---|---|
| before (#270 head) | 272 061 / 272 305 |
| A: bits, strict stack, map without list dedupe, `IntSet` kept | 294 177 / 293 256 (+8%) |
| B: A with the unboxed seen-set | 312 181 / 311 319 (+14.6%) |
| C: B with the result dedupe in a second table, the map built once at the end | 297 434 (slower than B) |

B is the change. The result map stays an `IntMap` (its elements give the
order); C showed a second table does not pay.

## Risks

- A different keeper for a duplicate end position (a different move string
  for the same end): guarded by the exact-equality property, which compares
  the passes, and by the identity checksum, which records the move.
- Timing noise on prodesk1: before and after interleaved, 3 runs each, the
  machine checked idle (no other build) before every run.

## Implementation Plan

### Phase 1: the generator

1.1 `movesUntilCap` over the legal-pass bits, a strict stack, an unboxed seen-set, finished moves straight into the map
1.2 Property test against the old generator, exact equality

### Phase 2: evidence

2.1 Identity: `bot-tune bench --check` at `search-learned-mlp:250000`, `search-access:250000`, `search-learned-g3:250000`
2.2 Speed: before and after, 3 runs each, interleaved, `+RTS -N` and `+RTS -N -A64m`

## Progress

PR: #272

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the generator

- [x] 1.1 `movesUntilCap` over the legal-pass bits, a strict stack, an unboxed seen-set, finished moves straight into the map — 78bb44f
- [x] 1.2 Property test against the old generator, exact equality — bc57fca (`test/MoveGenSpec.hs`)

### Phase 2: evidence

- [x] 2.1 Identity at the three reference levels — byte-identical: mlp `b91caeb2cb8e9026` in all 12 timed runs, access `ae3b6f51132c9d18`, g3 `669223ac8b4225ea`; repeated on the final head after the review fixes
- [x] 2.2 Speed, before and after, both runtime settings — total nodes/s, median of 3: `-N` 296 521 → 346 889 (+17.0%), `-N -A64m` 350 478 → 405 075 (+15.6%); spread ≤ 0.32%
