# A faster search for level 5: more nodes in the same 1 s

- Date: 2026-12-15
- Category: performance
- Priority signal: high. Measured: twice the nodes is worth +119 Elo (95% +83 … +162) to level 5, more than any training lever tried so far (E43–E45 found nothing above +35).
- Risk signal: medium. The public level 5 changes speed and may change play. Behaviour-preserving changes are gated by an identity test, so for them only speed changes.
- Routing: Next: om-backlog .ai/specs/briefs/2026-12-15-faster-search.md

## Problem

The owner wants a stronger level 5 (`search-learned-mlp`, the `it08` MLP). The research note `.ai/specs/research/2026-12-14-where-it08-loses/README.md` (PR #248) measured where strength is cheapest:

- **Level 5 searches about 250 000 nodes per move on its 1 s clock on prodesk1,** not the 75 000 assumed so far. The probe matched the clock's completed depth to node budgets: 200k is shallower in 21% of moves, 300k deeper in 17%. Node rate median is 258 000 nodes per second, one game per core.
- **Measurement 1b:** against `search-learned-mlp:250000`, the 500k search scores +119 (+83 … +162) and the 1M search +121 (+81 … +162), over 752 games on fresh seeds. The committed rule's verdict is "search pays at 2×". The gain looks spent by about 500k.
- **Measurement 2b** found the cause point of level 5's losses at k = 10, so the early game matters too. It ranks after speed because speed's gain is measured and certain.

A faster search turns directly into Elo on the server's clock. The owner accepts a gain below 2×. Giving level 5 2 s per move would buy the same Elo at once, but the owner does not accept that as a substitute for the work (Resolved unknowns).

**Where the time goes** (one profiled run of 148 moves at 250k nodes, `.ai/specs/research/2026-12-15-search-profile/README.md`):

| part | share | hot spots |
|---|---|---|
| Leaf evaluation | 41% | the 15 features 20% (`goalAccess`, `Eval.features` / `reachableEnds`); the MLP forward pass `netOutput` 19% |
| Move generation | 37% | `passUnchecked` 16% (its stuck check rebuilds the legal mask direction by direction: 1.16 billion `segmentUsed` calls); the generator's lists, `IntSet` and `IntMap` dedupe 13%; `legalPasses` 5% |
| Transposition table store | 7.5% | a persistent `IntMap` of up to 2^20 entries, updated at every stored node |
| Leaf pre-check, move ordering | 5%, 5.5% | `goalMaybeReachable`; 37.8M ordering scores |

Garbage collection is small at `-N1` (4% of time). The server runs with the default runtime on all 4 cores (`-with-rtsopts=-N`, no `-A`). Its node rate in that setting has not been measured.

## Agreed direction

**Principle: behaviour-preserving speedups first.** A change of class 1 must leave the search's result at a fixed node count unchanged: the same move, score, depth and node count on every benchmark position. Its Elo at a node count is then unchanged by construction, and all its gain comes from nodes per second. Changes that alter results are class 2 (for example, a different table-replacement policy, an approximate or quantised network, or different pruning). Each class-2 change needs its own Elo check at a fixed node count, and they come later.

**Phase 1: the yardstick (before any optimisation).**
- A `bot-tune bench` mode with a fixed, committed corpus of about 300 positions:
  - the positions come from measurement 1b's games, with k spread over 0–55 and the shares by phase as in real games;
  - each is searched at 250 000 nodes;
  - it reports nodes per second (median and total time) and a checksum of (move, score, depth, nodes) per position.
- Run it on prodesk1 with the machine otherwise idle, with 3 repetitions, in two settings: `+RTS -N1` and the server's own settings (`-N`, default allocation area).
- Record the baseline in a research note, with the checksum file committed.
- The same phase measures the runtime settings, which need no code change: `-A` sizes, `-N1` against `-N4`, the nonmoving or single-threaded GC. Each setting gives a node rate in the server's configuration. Changing the server's start command is a deployment change on prodesk1 and needs the owner's agreement.

**Phase 2: class-1 speedups, one PR each, each with its benchmark delta and the identity checksum unchanged.** The order follows profile share times ease. The list is a proposal; the spec may reorder it.
1. **The legal mask in O(1)** (about 9–14%). Keep each point's used directions as a byte updated by `passUnchecked`, or derive the mask from the four direction bitboards with shifts. Then `legalMask`, `checkStuck` and `legalPasses` stop looping over directions.
2. **The MLP forward pass** (19%). Use flat unboxed weights and no list or `//` per leaf. The seal state's one-hot input becomes a column added to the hidden layer. Floating-point summation order is kept, so scores stay identical.
3. **The features** (20%). Speed up `goalAccess` and `Eval.features` (`reachableEnds`, the per-point `onSide` calls) on the same bitboards.
4. **The move generator's own work** (13%). Use an unboxed stack and a cheaper seen-set and dedupe, with the generation order kept so the move order is unchanged.
5. **The transposition table** (7.5%). Use a mutable table in `ST` with the same replacement rule (keep the deeper entry, fill until 2^20). If the same rule cannot be kept, it becomes class 2.

**Phase 3: the release decision.**
- The expected Elo from a speedup s is assumed to be about 119 × log2(s), interpolated from measurement 1b. That gives about +16 at 1.1×, +38 at 1.25×, +70 at 1.5× and +119 at 2×. The assumption is stated, not proven: measurement 1 at 75k showed the gain is not smooth in nodes.
- **Bar to release (owner, 2026-12-15):** a combined class-1 speedup of at least **1.1×** on the benchmark, in the server's runtime settings, with the identity checksum unchanged. A class-1 change plays the same at any fixed node count, so its gain follows from the node rate; the benchmark is the evidence.
- **The timed match is a guard, not the proof.** The new level 5 against today's level 5, both on the 1 s clock, 400 games on fresh seeds, one game per core on prodesk1. 400 games resolve about ±35 Elo, so they cannot confirm +16; they catch a regression the benchmark misses (for example, a runtime setting that is slower under the server's real load). Release unless the new level's 95% interval lies wholly below 0.
- The rule is committed in a research note before the match.

**Phase 4 (later, own rules): class-2 changes and parallel search.** Candidates are a cheaper table policy, a quantised network, and a parallel search on several cores (for example, lazy SMP). prodesk1 has 4 cores, and the server mostly plays one game at a time. Each needs its own decision rule. Parallel search needs the owner's decision on how cores are shared between simultaneous games.

## Resolved unknowns

| Question | Answer (from the conversation) |
|----------|--------------------------------|
| Owner's goal | A stronger level 5. Speed first, the early-game program second (2026-12-14). |
| 2 s per move instead of a faster search | Tolerable, but not accepted without the work (2026-12-14). It stays a fallback only. |
| Gain below 2× | Accepted (2026-12-14). |
| Measurement 2 | Run in parallel (done: cause point k = 10, rule 1 "early"). |
| Compute | prodesk1 and `offload`. No pod hours. |
| Release bar | 1.1× on the benchmark with the checksum unchanged; the timed match guards against a regression (2026-12-15). |
| Server runtime settings | May change if phase 1 shows a gain; the exact change is shown to the owner before the deploy (2026-12-15). |
| Class 2 and parallel search | In scope later, each with its own written rule (2026-12-15). |

## Open questions for the owner

None. The three questions were answered on 2026-12-15 (Resolved unknowns).

## Non-goals

- No change to the model, its features or its training. The early-game program is separate (research note, measurement 2b).
- No change to the clock (1 s per move) or the move cap (10 s).
- No change to other levels' play. Shared code (`Bitboard`, `Search`, `Eval`) passes the same identity check for every search level in the benchmark: a second corpus run at `search-access` and `search-learned-g3`.

## Known limits (state them in the record)

- The profile distorts small, frequently called functions (cost centres stop inlining). Shares rank the work; only the unprofiled benchmark counts.
- The server's node rate under `-N4` with other services running (map-of-poland, Cezar) is unknown until phase 1.
- Elo from speed is interpolated until the timed match. Timed matches do not replay exactly.
- The probe and the benchmark ran on prodesk1. Other hardware gives other node rates, but the ratio between builds should hold.

## 📋 Phasing

1. **Phase 1:** `bot-tune bench`, the corpus, the baseline in both runtime settings, and the runtime-settings sweep. Research note with the baseline.
2. **Phase 2:** class-1 speedups, one PR each (legal mask, MLP forward pass, features, generator, table), each with the benchmark delta and the unchanged checksum.
3. **Phase 3:** the release rule committed (1.1× on the benchmark, the timed match as a guard), the timed match, and the release of the faster level 5 if it passes.
4. **Later:** class-2 changes and parallel search, each with its own brief or rule.

## Affected areas (if known)

- `src/PaperSoccer/Bitboard.hs`: legal mask, `passUnchecked`, `goalAccess`, `reachableEnds`.
- `src/PaperSoccer/Learned.hs`: `netOutput`, `modelLogit`.
- `src/PaperSoccer/Eval.hs`, `src/PaperSoccer/Features.hs`: features.
- `src/PaperSoccer/Search.hs`: `movesUntilCap`, the table (`store`, `St`).
- `tune/Main.hs`: the `bench` mode; `test/`: identity tests on the corpus.
- `paper-soccer.cabal` and `~/ps/deploy.sh` on prodesk1: runtime settings, only with the owner's agreement.
- `.ai/specs/research/`: the benchmark note and the release-rule note.
