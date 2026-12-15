# Where level 5's search spends its time (profile, 2026-12-15)

Evidence for `.ai/specs/briefs/2026-12-15-faster-search.md`. One profiled run, no decision rule: it ranks the work, the brief's measurements judge it.

- Build: main 30139ce, `cabal build bot-tune --enable-profiling --profiling-detail=toplevel-functions` (binary sha256 `69bbdc44…1443f1`), on prodesk1.
- Run: `bot-tune-prof tournament prof.csv --first 7002 --seeds 2 --with search-learned-mlp:250000 search-learned-mlp:250000 search-learned-mlp:250001 +RTS -N1 -p -s -RTS`: 4 games (43, 43, 31, 31 moves), 148 searched moves at 250 000 nodes, 500 s.
- Output: `level5-250k.prof` (this folder).

Garbage collection is small at `-N1`: 21 s of 508 s (productivity 95.8%), 432 GB allocated (about 890 MB per second of work), 7 MB maximum residency.

Inherited time, from the cost-centre tree:

| part | share of time | of which |
|---|---|---|
| Leaf evaluation (`leafValue` → `soEval`, 2.2M leaves) | 41% | features 20% (`goalAccess` 5%, `Eval.features` 13% with `reachableEnds` 7%); MLP forward `netOutput` 19% |
| Move generation (`genS` → `movesUntilCap`, 0.9M generations) | 37% | `passUnchecked` 16% (its `checkStuck` → `legalMask` → `usedMaskAt` → `segmentUsed`: 1.16 billion calls, 9%); the generator's own lists, `IntSet` and `IntMap` dedupe 13%; `legalPasses` 5% |
| Transposition-table store (`store` → `modifyS`, persistent `IntMap` up to 2^20 entries) | 7.5% | |
| Leaf pre-check `goalMaybeReachable` | 5% | |
| Move ordering (`orderMoves`, 37.8M `soOrder` calls) | 5.5% | |

Caveat: profiling adds cost centres that stop small functions from being inlined, so cheap, frequently called functions (`segmentUsed`, `onSide`) look dearer than in the real build. Shares guide the order of work; speedups count only on the unprofiled build.
