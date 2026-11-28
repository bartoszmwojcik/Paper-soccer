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
| `PaperSoccer.Bot` | complete-move generation, alpha-beta and MCTS levels, the search levels and `chooseMoveTimed` (R11) |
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
- **Levels**, weakest first:

  | id | algorithm | notes |
  |---|---|---|
  | `ab2` | alpha-beta, depth 2 | the R11 weakest level |
  | `ab4` | alpha-beta, depth 4 | |
  | `mcts` | Monte Carlo tree search, 3000 iterations | UCT with heuristic playouts |
  | `strong` | the search (below), up to 1 s per move | the trap-aware evaluation (E08); 200 000 nodes in tests |
  | `master` | the search with the endgame solver, up to 5 s per move | 1 000 000 nodes in tests (5× `strong`), plus the solver |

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

A level argument is a level id or an ad hoc level: `ab:D` (alpha-beta at depth D) or `mcts:N` (MCTS with N iterations). Games run on every core.

### Measured: `mcts` at 10 000 iterations (phase 0, step 4)

`cabal run bot-tune -- match mcts:10000 mcts --seeds 40`, 10×8, four games at a time on a 4-core developer machine:

| | wins of 40 | time per move, average | maximum |
|---|---|---|---|
| `mcts` at 10 000 iterations | 27 | 1602 ms | 13 990 ms |
| `mcts` at 3000 iterations (today) | 13 | 523 ms | 8999 ms |

10 000 iterations clears the strength bar (at least 26 of 40) but not the time bar (under 1 s per move). The decision is taken in phase 1, step 7, once `strong` exists to compare against.

**Decision (phase 1, step 7): `mcts` stays at 3000 iterations.** 10 000 iterations is stronger, but it averages 1.6 s per move and peaks at 14 s on 10×8, so it fails the "under 1 s per move" condition. `strong` now fills the step above `mcts`, at a bounded wait. The level JSON and `ApiSpec` are unchanged.
