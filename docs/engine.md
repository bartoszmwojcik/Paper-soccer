# Engines and bot: how the rules are read

These are the implementer's readings and defaults, for the points the product brief leaves open. Each can be changed by the owner. Rule ids refer to `.ai/specs/product-brief.md`.

## Modules

| Module | Role |
|---|---|
| `PaperSoccer.Board` | sizes (R05), points, directions, geometry and the goal mouth (R12), endings, errors |
| `PaperSoccer.Readable` | the reference engine (D04): a `Set` of drawn segments, one function per rule |
| `PaperSoccer.Bitboard` | the fast engine (D10): 128-bit boards, four segment planes plus touched points |
| `PaperSoccer.Engine` | one record type over both engines, used by the tests |
| `PaperSoccer.Search` | the budget-bounded search behind `strong` (E07): full move generator, negamax PVS, iterative deepening, transposition table |
| `PaperSoccer.Eval` | the trap-aware evaluation of the search levels and its weights (E08) |
| `PaperSoccer.Bot` | complete-move generation, alpha-beta and MCTS levels, the search levels and `chooseMoveTimed` (R11); the offline retreat experiment (E10, E11); the bot catalogue (E13) |
| `PaperSoccer.Ladder` | strength measurement: the tactical suite, case mining, the round robin and Elo (E06); used by the tests and by `bot-tune` |
| `PaperSoccer.Api`, `PaperSoccer.Server` | the web API (`docs/api.md`) and the static file server |

Both engines are pure (no IO). Only the empty-board geometry is shared (`Board.geometryReason`, `onSide`). Each engine tracks used segments, occupied points, turns and endings itself, and the agreement suite compares exactly these (R10).

## Readings of the rules

- **Coordinates.** `x` runs across, `0..width`. `y` runs goal to goal, `0..length`. The first player attacks the top goal (`y = −1`).
- **Goal mouth (R12, D13).** The middle point of each goal line is not occupied, and passes may run along the goal line between the posts. The two posts stay occupied side points. This follows the agent's reading in D13.
- **Entering a goal.** A pass enters a goal only from a point of that goal line, at a post or the middle. That includes the straight pass from a post into the goal.
- **Stuck (R07).** A player can only be stuck in the middle of a move: after a move ends on a free point, the next player always has a pass. The engines check after every pass, so a bounce that leaves the mover with no pass ends the game at once.
- **Who moves first (Q04).** Default: the human moves first. The start screen can let the bot move first; then the human plays the second seat and attacks the bottom goal.

## Bot (R11)

- **Search engine.** The bot searches with the bitboard engine. The server's position is kept by the readable engine, and every bot pass is checked again by it.
- **Depth (Q03).** Depth counts complete moves, not passes. A complete move is all the passes of one turn.
- **Think time (Q03), answered for the new levels** (owner, 2026-11-28): `strong` up to 1 s per move, `master` up to 5 s, on the server's clock. The older levels keep their count bounds. The product brief should record this in a later docs change.
- **Public levels**, weakest first (five distinct steps since E14, owner's decision Q1 of 2026-11-29):

  | rank | id | algorithm | notes |
  |---|---|---|---|
  | 1 | `ab2` | alpha-beta, depth 2 | the R11 weakest level |
  | 2 | `ab4` | alpha-beta, depth 4 | |
  | 3 | `ab-retreat4` | alpha-beta, depth 4, the retreat evaluation and the guard | up to 2 s with a depth-2 fallback (issue #60) |
  | 4 | `strong` | the search (below), up to 1 s per move | the trap-aware evaluation (E08); 200 000 nodes in tests |
  | 5 | `master` | the search with the endgame solver, up to 5 s per move | 1 000 000 nodes in tests (5× `strong`), plus the solver |

  `mcts` (Monte Carlo tree search, 3000 iterations, UCT with heuristic playouts) was rank 3 until E14. It left the public list and stays in the bot catalogue (below). The ids did not change; the ranks of `ab-retreat4`, `strong` and `master` did (pre-release, `BACKWARD_COMPATIBILITY.md`).

- **Bounds.** `ab2`, `ab4` and `mcts` have no time limit; each is bounded by counts instead:
  - move generation expands at most 1500 intermediate positions per turn, after merging pass orders that reach the same position;
  - alpha-beta looks at the 12 best moves per node by static score, and always keeps a winning move;
  - MCTS keeps the 10 best moves per node.
- **Determinism.** The same position and seed give the same answer. For `strong` this holds at its node budget (tests, the ladder); under the clock (the server) the answer depends on the machine's speed.
- **Measured strength**, on 10×8 in seeded 20-game series with colours alternating and four random opening passes (`test/BotSpec.hs`):
  - `ab4` beat `ab2` in 16 of 20 games;
  - `mcts` beat `ab4` in 11 of 20 games. This margin is slim.
  - `strong` (200 000 nodes) beat `mcts` in 15 of 20 games in the gate, and in 33 of 40 with `cabal run bot-tune -- match strong mcts --seeds 40`.
  - The stronger level of each pair must win more than half its games, or the test fails. A search level must win at least 70%.
  - Since E14 the gate's series cover the public list only: `ab2 < ab4`, `ab4 < ab-retreat4`, `ab-retreat4 < strong` (more than half, issue #60), `strong < master`. `ab4 < ab-retreat4` replaced the two pairs through `mcts`. Measured before: `ab-retreat:4` beat `ab4` 15 of 20, and 76 of 100 in the analysis of 2026-11-29.
- **Tactical suite** (`test/fixtures/tactics.txt`, 44 cases): `ab2`, `ab4` and `mcts` play the safe move in 2 cases each; `strong` at 200 000 nodes plays it in 43 (R11c asks for 90%). At 60 000 nodes it managed 41.
- **Time per move**, on the developer machine on 10×8: well under a second for every level. MCTS takes about 0.1–0.4 s per move, and a full MCTS-vs-`ab4` game takes 3–10 s. This answers A02 only roughly; time each level against the Q03 limit once it is set.
  - `strong` under the clock (`bot-tune match strong mcts --seeds 8 --timed`, four games at a time on a 4-core machine): 921 ms per move on average, 1142 ms at most, within 1 s plus 20% (A02, R11a). It won 7 of the 8 games against `mcts`. At its 200 000-node test budget it averages 0.86 s per move under the same load.
  - The test gate now takes about 9 minutes on that machine, up from about one. The series dominate: `mcts` vs `strong`, the two 40-game evaluation series, and the scaled `strong` vs `master` series.

## The search (`strong`, E07)

`PaperSoccer.Search`: negamax with principal-variation search over complete moves, deepened one complete move at a time.

- **Moves.** A full generator: a depth-first search over passes on the bitboards, with pass orders that reach the same position merged by a Zobrist hash. The hash lives in the position (`Bitboard.hash`, updated on every pass) and covers the ball, the drawn segments and the side to move. There is no 1500 cap. It stops at the first chain that reaches the opponent's goal, since that move wins. A safety cap of 200 000 expanded positions stays in place; past it, the open branches are finished greedily, as the old generator did, and the server logs the event.
- **No beam.** Every move is searched. After the first three, a move is searched one move shallower (a late-move reduction) and again at full depth if it beats alpha. Ordering: the transposition-table move, then killer moves, then the static score. A winning move is found by the generator itself.
- **Threat check at the leaves.** When the side to move at a leaf has a scoring complete move, the leaf is a win for it. When every one of its complete moves loses at once (stuck or an own goal), the leaf is a loss. Two cheap tests come first: a flood fill over the points a chain can bounce on, which proves no goal is reachable, and a single pass to a free point, which proves the side is not stuck. When both pass, the static score is used without generating moves. Depth 1 therefore already sees one-move traps.
- **Transposition table.** `Data.IntMap.Strict` keyed by the hash, at most 2^20 entries, rebuilt for every search. Win and loss scores are stored relative to the node.
- **Budget.** Each iteration of the deepening is a pure value in a lazy list. The first iteration always completes. Later ones stop when the node budget runs out (nodes are expanded positions), and only completed iterations count. Tests and the ladder use the budget: `strong` gets 200 000 nodes, and the same position always gives the same move. The server uses `chooseMoveTimed`, which keeps the last iteration finished within the level's time and logs a move that took more than twice the limit.
- **Server.** The bot no longer thinks inside the lock on all games. Each game has its own lock. `Api` splits the human's pass from the bot's move (`humanPassOnly`, `botRequest`, `applyBotMove`), and `Server` thinks under the game's own lock. While the bot thinks in one game, other games answer at once (R11d). A second request on the same game waits for the first.
- **Client.** When a pass request is still out after 350 ms, the page shows the bot-thinking indicator. A bounce is answered at once; the browser does not judge whether the pass bounced.

## The evaluation (E08)

`PaperSoccer.Eval` scores a position for the side to move as a linear sum of ten features:
- progress and a pull to the middle (the old score);
- ball mobility (free directions at the ball);
- reply quality: the best and the average progress over the free points the move can end on;
- stuck risk: fewer than three such points, and whether all of them lie in the own half;
- goal-area density: touched points within two rows of each goal line;
- tempo.

The end points come from a flood fill over the points a chain can bounce on (`Bitboard.reachableEnds`). It over-approximates the real end points, but costs one visit per point. Moves are still ordered by the cheap old score; only the leaves use the new one. Ordering by the new score made the search about four times slower per node.

- **Weights.** `handWeights` are the hand-picked starting values. `fittedWeights` come from `cabal run bot-tune -- fit --seeds 240`: 11 956 positions from self-play of `search-hand:20000` on 10×8, labelled with the game's result for the side to move, and fitted Texel-style (coordinate descent on the squared error of a logistic of the score). The error fell from 0.2456 to 0.2415, at a logistic scale of 6000. The fitted weights put the progress term almost to zero and let the best reachable end point carry it. They make tempo strongly negative: in a quiet position the side to move often has the harder task. The weights are trusted only because they win in play and solve as many tactical cases as the hand-picked ones (43 of 44 each at 200 000 nodes; the filter gives up on the largest case at that budget):
  - fitted against the old evaluation at 20 000 nodes, in the 40-game gate series: 25 of 40;
  - fitted against hand-picked at 20 000 nodes, 40 games: 25 of 40;
  - `strong` (fitted, 200 000 nodes) against the same search with the old evaluation, 20 games: 14 of 20, at 0.80 s per move on average against 0.77 s;
  - `strong` against `mcts` in the gate series: 15 of 20.
- **Root trap filter (R11c).** Before deepening, the search drops every root move after which the opponent has a reply that scores, or a reply after which every move of ours loses at once. If no move survives, it keeps them all. Cheap proofs come first, as for the leaves. The filter gives up past 300 000 nodes, or past a quarter of the node budget if that is smaller, and checks the cap inside each move's check too. A capped generation never counts as a trap. Without it the leaf check sees the second kind of trap only at depth 2, and with the new evaluation depth 2 did not always fit the test budget (42 of 44). Note: the tactical suite uses the same definition of "safe", so with the filter it mainly guards the filter. Deeper traps would need deeper cases.

## The endgame solver and `master` (E09)

- **Solver** (`Search.solve`): an exact proof attempt. It is the same search with every unresolved position scored 0 and no reductions, deepened one complete move at a time. It stops at the first depth that gives a win or a loss score, or when its node cap runs out. A win or loss score can only come from real endings and from the leaf threat check, and both are exact. So a proof is never wrong. Running out of nodes gives "unknown", and so does any move generation that hit the safety cap, since its move list may be incomplete. The first win found is the fastest; for a proven loss, the move kept is the one that holds out longest. Tests check every proof the solver gives on the suite's positions against the exhaustive proof in `Ladder`, and check that a tiny cap gives "unknown".
- **When it runs.** `master` tries the solver first in a dense position: 40 or more drawn segments. The thresholds come from `bot-tune solve test/fixtures/tactics.txt 300000`. Over 317 positions along the suite's games, it proved 28. Proofs appeared from about 40 passes on, at any root move count, and cost from a few hundred to about 280 000 nodes. The solver gets a fifth of the budget: 200 000 nodes in tests, at most 1 s on the server. A proof is played at once; otherwise the normal search runs in what is left.
- **Measured** (10×8, 4-core machine):
  - the gate's scaled pair, which keeps the 5× ratio and the solver (`master:200000` vs `search:40000`, 40 games): 27 of 40 (25 of 40 before the solver was limited to positions with 40 or more drawn segments);
  - at equal budget the solver is neutral: `master:200000` vs `search:200000`, 10 of 20. `master`'s edge comes from its budget; the solver only shortcuts proved endings;
  - tactical suite: 44 of 44 at the 1 000 000-node test budget;
  - time per move at the test budget: 4.4 s on average, but up to 21 s in dense positions. Under the clock it stays within 5 s plus 20%; the gate checks this on sampled positions.

## Measuring strength (E06)

"Stronger" is a number, measured two ways. Both live in `PaperSoccer.Ladder` (pure, shared by the tests and the tool). The offline tool `bot-tune` (a cabal executable, not shipped with the server) runs them at full length.

- **Tactical suite** (`test/fixtures/tactics.txt`, `test/TacticsSpec.hs`). Each case is a position given as its pass list, plus the moves proved safe there. A move is *safe* when it wins, or when it does not lose at once and the opponent has no reply that scores or that leaves every one of our moves losing at once (stuck or an own goal, R07) — R11c's "scores or leaves the bot stuck". The proof is exhaustive: every complete move, no 1500 cap, under a budget of 10^7 expanded positions per case. A case is kept only when the proof fits the budget, some move is safe and some move is not. Pass orders that reach the same position count as one move.
  - Cases come from the owner's trap game (`test/fixtures/owner-trap-1.txt`, from `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`) and from bot-vs-bot games: the positions before the loser's last three moves where it chose an unsafe move although a safe one existed (`bot-tune mine`).
  - The test suite re-proves every case and reports a pass rate per level. For `ab2`, `ab4` and `mcts` the rate is recorded, not asserted.
- **Round robin** (`bot-tune ladder`). Every level against every other on seeded games, seeded exactly like the series in `test/BotSpec.hs` (colours alternate, four random opening passes). It prints a win matrix and Elo estimates from a Bradley-Terry fit, the first level at 0, with half a win added each way per pair so a sweep stays finite. Games cut off at 300 moves count for nobody.

```
cabal run bot-tune -- ladder --seeds 20            # every level, 40 games per pair
cabal run bot-tune -- match mcts:10000 mcts --seeds 40
cabal run bot-tune -- mine --seeds 6 --game test/fixtures/owner-trap-1.txt ab2 ab4 mcts
cabal run bot-tune -- verify test/fixtures/tactics.txt
cabal run bot-tune -- tactics test/fixtures/tactics.txt
```

A level argument is a level id or an ad hoc level: `ab:D` (alpha-beta at depth D) or `mcts:N` (MCTS with N iterations), and the offline retreat experiment `ab-retreat:D` and `mcts-retreat:N` and its follow-ups `ab-phase:D` and `ab-retreat-safe:D` (below). `match --first S` starts at seed S, so a longer series can extend a shorter one; `match` also splits the results by game length. Games run on every core.

### Measured: `mcts` at 10 000 iterations (phase 0, step 4)

`cabal run bot-tune -- match mcts:10000 mcts --seeds 40`, 10×8, four games at a time on a 4-core developer machine:

| | wins of 40 | time per move, average | maximum |
|---|---|---|---|
| `mcts` at 10 000 iterations | 27 | 1602 ms | 13 990 ms |
| `mcts` at 3000 iterations (today) | 13 | 523 ms | 8999 ms |

10 000 iterations clears the strength bar (at least 26 of 40) but not the time bar (under 1 s per move). The decision is taken in phase 1, step 7, once `strong` exists to compare against.

**Decision (phase 1, step 7): `mcts` stays at 3000 iterations.** 10 000 iterations is stronger, but it averages 1.6 s per move and peaks at 14 s on 10×8, so it fails the "under 1 s per move" condition. `strong` now fills the step above `mcts`, at a bounded wait. The level JSON and `ApiSpec` are unchanged.

## Retreat evaluation (experiment, E10–E12)

Spec: `.ai/specs/2026-11-28-retreat-evaluation-experiment.md`. Two ad hoc levels, accepted by `bot-tune` and the tests (`Ladder.parseLevel`): `ab-retreat:D` (alpha-beta at depth D) and `mcts-retreat:N` (MCTS with N iterations). Since issue #60, `ab-retreat:4` is also a public level, `ab-retreat4` (see "Promotion" below). `mcts-retreat` stays offline only. Apart from the evaluation and the guard below, they are the code of `ab4`/`mcts`. A `Classic` record (evaluation, guard on or off) is threaded through the shared code. `ab2`, `ab4` and `mcts` use `Classic evaluate False` and play exactly as before; the pinned-moves test in `test/BotSpec.hs` checks this.

- **Formula.** `Bot.retreat pl p = −100 · progress`: the progress term of `evaluate` with its sign flipped and no pull to the middle. On 10×8 it runs from −1000 at the goal attacked to +1000 at the own goal line. Every point of a row scores the same, and wins and losses are ±1 000 000. It is zero-sum.
- **The guard.** A move *concedes* when, after it, the opponent has a complete move that ends in our goal. The cheap flood fill (`Bitboard.goalMaybeReachable`) runs first. When it does not rule a goal out, `Search.scoresWithin 20000` generates moves until the first scoring chain. A check that hits the 20 000-position cap counts as "does not concede". The filter keeps the moves that do not concede and whose game is still on. When none survives, it keeps every move. Only conceding a goal is guarded; getting stuck is not (spec Q3).
  - Alpha-beta applies the guard at every node, for both sides, lazily before the 12-move beam. The leaf gets a one-ply threat check: when the side to move there can score, the leaf scores ±(1 000 000 − (ply + 1)) for that side.
  - MCTS applies the guard at every expansion, before the 10-move width. `retreat` orders the expansion, drives the playouts' 70% greedy pass and gives the playout cut-off score (`retreat First`). The playouts themselves are not guarded (spec Q6).
- **Measured** (2026-11-28, 10×8, 4-core machine, `bot-tune match … --seeds 20`, colours alternating, four random opening passes; no game was cut off):

  | match | retreat level won | time per move (retreat level), avg / max | opponent, avg / max |
  |---|---|---|---|
  | `ab-retreat:4` vs `ab4` | **15 of 20** | 186 / 2720 ms | 103 / 1363 ms |
  | `ab-retreat:4` vs `ab2` | 14 of 20 | 175 / 2026 ms | 3 / 87 ms |
  | `mcts-retreat:5000` vs `mcts:5000` | 8 of 20 | 731 / 3963 ms | 512 / 2003 ms |
  | `mcts-retreat:5000` vs `mcts` (3000) | 8 of 20 | 890 / 5332 ms | 372 / 2908 ms |
  | `ab-retreat:4` vs `mcts` (3000) | 14 of 20 | 175 / 5257 ms | 360 / 2263 ms |
  | `ab-retreat:4` vs `strong` (200 000 nodes) | 8 of 20 | 257 / 8822 ms | 839 / 3316 ms |

  - **Guard checks at the cap: none.** `match` counts the guard over every root move of each retreat move (a sample of the checks the search makes in its tree). Across the four spec matches, 36 526 checks needed the full generation, and none hit the 20 000 cap.
  - **Tactical suite** (`bot-tune tactics test/fixtures/tactics.txt …`, 44 cases): `ab-retreat:4` 42, `mcts-retreat:5000` 40, `ab4` 2, `mcts:5000` 2.
  - **Ablation** (not committed; run with temporary level ids to read the result, 20 games each against `ab4`). The progress evaluation with the guard won 12 of 20, solving 40 of 44 tactical cases. The retreat evaluation without the guard won 5 of 20, solving 14. Retreat with the guard beat progress with the guard 14 of 20. So the guard carries most of the tactical gain. The sign flip alone is weaker, but together with the guard it is stronger than the guard alone.
  - **Leaf parity.** At depth 4 every alpha-beta leaf has the bot to move, so `retreat` rewards *starting* our next move near our own goal, not handing the ball to the opponent there. The result should be read in that light. At odd depth the leaves would score the opponent's starting point instead.
- **Result.** `ab-retreat:4` beats its progress twin `ab4` (15 of 20), and also `mcts`. It sits between `mcts` and `strong` and is faster per move than `mcts`. `mcts-retreat:5000` loses to its twin `mcts:5000` (8 of 20): with unguarded playouts that hand the ball back near our goal, the retreat order does not help MCTS. Following the spec, a follow-up issue (#60) covered promoting `ab-retreat` (spec Q1 reopened). The experiment's tests (`test/RetreatSpec.hs`) check the evaluation, the guard and determinism, not strength (spec Q7).

### Promotion: `ab-retreat4` (issue #60)

The owner decided to promote `ab-retreat:4` and place it by measured strength. Re-measured at 40 games (2026-11-29, 10×8, 4-core machine, `bot-tune match … --seeds 40`, no game cut off):

| match | won | time per move, avg / max |
|---|---|---|
| `ab-retreat:4` vs `mcts` (3000) | `ab-retreat:4` **26 of 40** | 148 / 5365 ms (mcts 348 / 2306 ms) |
| `strong` (200 000 nodes) vs `ab-retreat:4` | `strong` **23 of 40** | 883 / 3265 ms (ab-retreat:4 244 / 20 203 ms) |

- **Place.** `ab-retreat4` was rank 4, between `mcts` (3) and `strong` (5), with `master` 6. Since E14 (`mcts` left the public list) it is rank 3, `strong` 4 and `master` 5. The ids did not change.
- **Gate.** The ordering series in `test/BotSpec.hs` had `mcts < ab-retreat4` and `ab-retreat4 < strong` (since E14: `ab4 < ab-retreat4` and `ab-retreat4 < strong`). `strong` beats it 23 of 40, under the 70% the search levels usually need. That one pair needs "more than half" instead (exception confirmed by the owner, 2026-11-29, PR #62). The margin is slim, so `strong` is only slightly stronger than `ab-retreat4`.
- **Time bound.** Depth 4 averages about 0.2 s per move, but one late-game move took 20 s. On the server (`Bot.chooseMoveTimed`), the level first finds its depth-2 move (same evaluation and guard), then searches depth 4 for what is left of 2 s (`Bot.retreatTimeMs`). When depth 4 runs out of time, it plays the depth-2 move and logs it. The pure `chooseMove` and the gate always play depth 4.
- **Wire.** The level is `{"id": "ab-retreat4", "rank": 4, "algorithm": "alpha-beta", "depth": 4, "evaluation": "retreat"}` (`docs/api.md`).

### Two follow-ups: `ab-phase:D` and `ab-retreat-safe:D` (E17–E19)

Spec: `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md`. Two offline alpha-beta candidates, each testing one fix for `ab-retreat4`'s weaknesses found in the evaluation analysis of 2026-11-29. Both are the code of `ab-retreat:D` (complete moves, the 12-move beam, the guard at every node with the leaf threat check, R1) with one change; `Bot.Classic` gained a field `cTrap` (0 for every older level, so `ab2`, `ab4`, `mcts` and `ab-retreat4` play exactly as before, R4: the pinned-moves tests stay green).

- **A, `ab-phase:D`** (`Bot.AlphaBetaPhase`, `Bot.phaseAware`). The ball-position weight depends on the phase: `Bot.phaseBall T s prog = 100 · prog · clamp(s − T, −T, T) / T`, where `s` is the drawn segments and `prog` the rows of progress. It is −100 · progress (retreat) on the empty board, 0 at `T` segments and +100 · progress (progress) from `2T` on (A1), rounded towards zero so it stays zero-sum. With the escape terms (A3) the side to move also scores −100 per missing reachable end point under three (`Eval.fFewReplies`) and −300 when all of them lie in its own half (`Eval.fAllOwnHalf`); `Eval.escapeFeatures` computes just these two with one flood fill. `ab-phase:D` is `T = 120` with the escape terms (`Bot.defaultPhase`, chosen below). Offline variants: `ab-phase-tT:D` (zero at `T`, no escape terms) and `ab-phase-tTe:D` (with them).
- **B, `ab-retreat-safe:D`** (`Bot.AlphaBetaRetreatSafe`). The retreat evaluation and guard (B1), plus a stuck-trap filter (B2): a move is dropped when the opponent has a reply after which every move of ours loses at once (stuck or an own goal, R07); when nothing survives, every move is kept. `Search.stuckTrap` is the second half of `strong`'s root trap filter for one position, with the cheap proof `Bitboard.noStuckReply` first (B5). It runs after the guard and before the beam: at the root always, and inside the tree where the ball is within `r` rows of the mover's own goal line (B3). Caps (B4): 300 000 expanded positions per root check, 20 000 per check in the tree; a capped check counts as "not a trap". `ab-retreat-safe:D` is `r = 3`; `ab-retreat-safe-root:D` filters at the root only, `ab-retreat-safe-rR:D` uses `r = R`.
- **Tactical suite** (44 cases, `test/fixtures/tactics.txt`): `ab-retreat-safe:4` and `ab-retreat-safe-root:4` choose a proved-safe move in all 44; `ab-retreat:4` misses `ab2-ab4-s5-145` and `mcts-ab4-s2-148`, both stuck traps (42 of 44).
- **Tests** (`test/CandidatesSpec.hs`): the phase term's sign at 0 and `2T` segments, zero at `T`, ±1 000 000 on ended positions, zero-sum, the escape terms against `Eval.features`; parsing; determinism; never conceding when a safe move exists; and on `ab2-ab4-s5-145`, where `ab-retreat:2` walks into a stuck trap, the safe levels never do. Strength is not asserted.

#### The battle test (E19, 2026-11-30)

Panel (T1): `ab-retreat:4`, `mcts` (3000), `ab-trap:4` (the trap-aware evaluation with the guard) and `strong` at its 200 000-node test budget (no `--timed`). 10×8, `bot-tune match CANDIDATE OPPONENT --seeds N --first S`, colours alternating with the seed, four seeded opening passes; no game was cut off. Each run was serialized with the sibling experiment's under `flock /tmp/paper-soccer-battle.lock`; four games at a time on the 4-core machine, load average 2.3–4.2 during the runs (the runs' own four threads). `--first S` plays seeds S to S + N − 1, so the decision series extends the screening series: the screening seeds are part of the totals below.

**Screening reduced (T2).** The spec asks for 40 games per pair (60 against `ab-retreat:4`). Because the machine was shared, screening used **20 games per pair (40 against `ab-retreat:4`)**, seeds 1–20 (1–40). At 20 games one result is noisy by about ±22 points (95%), at 40 by ±15, at 60 by ±13, at 100 by ±10. The prototype screening of 2026-11-29 (the same algorithms under temporary `x:` ids, 40 and 60 games, on a loaded machine) ranked the candidates the same way.

| candidate | vs `ab-retreat:4` (40) | vs `mcts` (20) | vs `ab-trap:4` (20) | vs `strong` (20) | time per move, avg (per match) / max |
|---|---|---|---|---|---|
| A, T = 120 + escape (`ab-phase:4`) | **34** | 14 | 13 | 11 | 310–459 ms / 19 s |
| A, T = 100 (`ab-phase-t100:4`) | 32 | 15 | 4 | 7 | 91–165 ms / 6 s |
| B, root only (`ab-retreat-safe-root:4`) | 22 | 17 | 14 | 9 | 199–354 ms / 12 s |
| B, r = 3 (`ab-retreat-safe:4`) | 22 | 17 | 14 | 8 | 456–768 ms / 35 s |
| baseline `ab-retreat:4`, same seeds | — | 14 | 10 | 8 | 174–271 ms / 9 s |

- A at T = 100 without the escape terms only exploits retreat: it loses to `ab-trap:4` 4 of 20 (13 short games, all lost) and to `strong` 7 of 20. The escape terms are what make A strong.
- B at r = 3 played the same games as root only in three of the four matches (the in-tree filter rarely changes a move) at about twice the time; root only goes to the decision.

**Decision** (seeds 41–100 against `ab-retreat:4`, 21–60 against `strong`, 21–40 against `mcts` and `ab-trap:4`; the baseline `ab-retreat:4` on the same seeds):

| | vs `ab-retreat:4` | vs `strong` | vs `mcts` | vs `ab-trap:4` | time per move, avg / max |
|---|---|---|---|---|---|
| `ab-phase:4` | **85 of 100** | **33 of 60** | **29 of 40** | 13 of 20 | 198–459 ms (about 0.3 s overall) / 19 s |
| `ab-retreat-safe-root:4` | 54 of 100 | 29 of 60 | 30 of 40 | 27 of 40 | 147–354 ms / 12 s |
| `ab-retreat:4` (baseline) | — | 25 of 60 | 26 of 40 | 20 of 40 | 116–271 ms / 11 s |

- **A, `ab-phase:4`: accepted (T3).** It beats `ab-retreat:4` 85 of 100 (> 55). Against `strong` 33 of 60 versus the baseline's 25 of 60, against `mcts` 29 of 40 versus 26 of 40: better than `ab-retreat:4` in both series, though within the noise. Its time per move averages about 0.3 s (per-match averages 198–459 ms), under 0.5 s; the slowest move took 19 s, so on the server it would need `ab-retreat4`'s 2 s bound with the depth-2 fallback before any promotion. It still loses short games: against `strong` it won 1 of its 15 games under 30 moves and 21 of 24 of 45 moves or more. It joins the catalogue as `ab-phase:4` (group experiment); promotion to a public level stays an owner decision (R2). Not measured: T = 140 and T = 120 without the escape terms.
- **B, `ab-retreat-safe`: rejected.** It beats `ab-retreat:4` 54 of 100, not more than the 55 needed (T3). Against `strong` (29 of 60), `mcts` (30 of 40) and `ab-trap:4` (27 of 40) it does a little better than the baseline (25, 26 and 20), within the noise except perhaps against `ab-trap:4`. T4 fails too: against `ab-trap:4` it lost all 11 of its games under 30 moves in 40 (the baseline `ab-retreat:4` lost all 13 of its games under 30 moves on the same seeds); the filter does not halve the short-game losses. What it fixes is real but rare: 0 capped checks, and 1–7% of the root moves that needed the full check were stuck traps. The short losses come from deeper traps than one reply and from the attack near the goal, which a root filter does not see. It stays an offline `parseLevel` id only (`ab-retreat-safe:D`, `ab-retreat-safe-root:D`).
- **Checks at the cap: none.** The guard's root census (`bot-tune match` prints it) found 0 capped checks in every series; the stuck-trap census found 0 capped checks of 300 000 at B's roots (241 793 full checks in all).

## The bot catalogue (creator mode, E13)

Spec: `.ai/specs/2026-11-29-creator-mode-bot-catalogue.md`. `Bot.catalogue` lists every bot worth playing, under the ids below, each with a group and a one-line description; the app shows the description. `Ladder.parseLevel` resolves the ids, so the app and `bot-tune` share one parser, and `Ladder.catalogueLevel` accepts only the ids listed here (an id `parseLevel` knows but this table does not list, such as `ab:7`, is rejected). A new variant enters the catalogue in code, with a row here; `test/CatalogueSpec.hs` checks that every catalogue id parses and has a row in this table.

The think-time bound is the server's: a public level keeps its own bound; every other id plays by its counts, as in `bot-tune`, under the creator-mode wall of 60 s per move (spec S4).

| id | group | algorithm | evaluation | guard | think-time bound | description |
|---|---|---|---|---|---|---|
| `ab2` | public | alpha-beta, depth 2 | progress | no | counts | the weakest public level |
| `ab4` | public | alpha-beta, depth 4 | progress | no | counts | |
| `ab-retreat4` | public | alpha-beta, depth 4 | retreat | yes | 2 s, depth-2 fallback | wins by filling its own half early |
| `strong` | public | the search | trap-aware (fitted) | root trap filter | 1 s | |
| `master` | public | the search and the endgame solver | trap-aware (fitted) | root trap filter | 5 s | |
| `mcts` | classic | MCTS, 3000 iterations | progress | no | counts, 60 s wall | the former public level 3 |
| `ab:3` | classic | alpha-beta, depth 3 | progress | no | counts, 60 s wall | odd depth: the leaves score the opponent's start |
| `ab:5` | classic | alpha-beta, depth 5 | progress | no | counts, 60 s wall | |
| `mcts:5000` | classic | MCTS, 5000 iterations | progress | no | counts, 60 s wall | |
| `mcts:10000` | classic | MCTS, 10 000 iterations | progress | no | counts, 60 s wall | measured in phase 0 (above) |
| `ab-retreat:2` | classic | alpha-beta, depth 2 | retreat | yes | counts, 60 s wall | `ab-retreat4`'s fallback depth |
| `ab-retreat:5` | classic | alpha-beta, depth 5 | retreat | yes | counts, 60 s wall | about 5× the time of depth 4; peaked at 36 s per move |
| `mcts-retreat:5000` | classic | MCTS, 5000 iterations | retreat | yes, at expansions | counts, 60 s wall | lost to its twin `mcts:5000` 8 of 20 (E11) |
| `search:20000` | classic | the search, 20 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | |
| `search-hand:20000` | classic | the search, 20 000 nodes | trap-aware (hand weights) | root trap filter | counts, 60 s wall | |
| `search-old:200000` | classic | the search, 200 000 nodes | progress | root trap filter | counts, 60 s wall | |
| `master:200000` | classic | the search and the solver, 200 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | slow late in a game |
| `ab-trap:4` | experiment | alpha-beta, depth 4 | trap-aware (fitted) | yes | counts, 60 s wall | `trap-g`: punishes early mistakes near the goal |
| `ab-guard:4` | experiment | alpha-beta, depth 4 | none (0) | yes | counts, 60 s wall | `zero-g`: only the search and the guard play |
| `ab-phase:4` | experiment | alpha-beta, depth 4 | phase-aware (T = 120, escape terms) | yes | counts, 60 s wall | beat `ab-retreat:4` 85 of 100 (E19) |

### `ab-trap:D` and `ab-guard:D` (E13-S01)

Two alpha-beta levels from the evaluation analysis of 2026-11-29, which used them under temporary ids (`trap-g`, `zero-g`). Both are the code of `ab-retreat:D` with another evaluation: alpha-beta over complete moves, the 12-move beam, and the no-concede guard at every node with the one-ply threat check at the leaves (see "Retreat evaluation" above). They are `Bot.AlphaBetaTrap` and `Bot.AlphaBetaGuard`, parsed as `ab-trap:D` and `ab-guard:D`.

- **`ab-trap:D`**: the trap-aware evaluation of the search levels (`Eval.fittedWeights`, E08) at the leaves and in the move order (`Bot.trapAware`). Measured in the analysis at depth 4: `ab-retreat:4` lost to it in 18 of 20 short games (under 30 moves) and beat it in 27 of 31 long ones (45 moves or more). It wins by punishing early mistakes near the goal; counter-intuitive, but strong.
- **`ab-guard:D`**: no evaluation at all (`Bot.guardOnly`: 0 for every open position, ±1 000 000 for ended ones). Only the depth and the guard play, and the move order is the move generator's. It is the analysis' baseline: against it, retreat won 64 of 100 and progress 27 of 60, at depth 2, 3 and 4 alike.
- **Tests** (`test/CatalogueSpec.hs`): parsing, determinism, legal complete moves, and never conceding when a safe move exists (the guard's fixed positions). Strength is not asserted.

