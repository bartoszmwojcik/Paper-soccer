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
| `PaperSoccer.Features` | the feature vector of the learned evaluation, one per position for the side to move, and its seal state (E29) |
| `PaperSoccer.Learned` | the learned model: four linear weight sets by seal state, an optional MLP added to them (E34), the leaf score, the JSON model file (E29) |
| `PaperSoccer.SelfPlay` | self-play games of a model, the training rows, the seed ranges and the resumable gzip CSV writer of `bot-tune selfplay` (E29); the same games with the node matrix after each row (`bot-tune matrixrows`, #204) and with the move-distance columns of #206 and #209 (`bot-tune moverows`); the noisy playouts of #205 (`bot-tune playouts`) and the root scores of a deeper search per position, with an empty transposition table each (`bot-tune score`, #217) |
| `PaperSoccer.NodeMatrix` | offline research only (#204): the node matrix of #202 from the side to move's view, and the inputs and dense leaf of a matrix model for `bot-tune matrixcost`; no level reads it |
| `PaperSoccer.MoveFeatures` | research only (#206, `.ai/specs/research/2026-12-12-move-distance-features/`): six features per position (k capped at 5, the distance in moves `Bitboard.goalMoves`, moves over passes) and the linear evaluation of the `bot-tune` levels `search-moves:N` (hand-made weights) and `search-moves:N@FILE`; the set NQ of #209 (`.ai/specs/research/2026-12-13-relative-distance-m-over-n/`: `k5`, `m`, `q = m / n` with `n` the free points of the field `Bitboard.freeFieldPoints`, and the ball's place) and its levels `search-moveq:N` and `search-moveq:N@FILE`; no public level or catalogue entry reads it |
| `PaperSoccer.FromPositions` | offline research only (measurement 2b of `.ai/specs/research/2026-12-14-where-it08-loses/`, `bot-tune from-positions`): the lost games of a tournament file, replayed from their rows, and games of the same levels from their positions after k complete moves with each move's node budget jittered within ±J of the nominal, from a seed per game and move; the resumable CSV of those games; no level reads it |
| `PaperSoccer.OpeningMatch` | offline research only (E50-S01, step 1 of the opening brief, `.ai/specs/research/2026-12-15-opening-ceiling/`): the opening budget `SEARCH+open:K:N1` (N1 nodes for the side's own first K moves, by the game loop's count of that side's moves); `bot-tune tournament --empty --jitter J`, games from the empty board with each move's node budget jittered from a seed per game and move (the jitter of `FromPositions`); the move-agreement diagnostic of `bot-tune agree`; with `--empty --random R` (E50-S01b, `.ai/specs/research/2026-12-16-opening-confirmation/`) the first R complete moves from the empty board are random, drawn from the seed (`EmptyRandom`, `randomStart`), and `startCluster` groups a start with its mirror image for `bot-tune elo --clusters` (`TournamentElo.bootstrapClustered`); no level reads it |
| `PaperSoccer.BlindSpots` | offline research only (E49-S02, #298, `.ai/specs/research/2026-12-20-move-order-lmr/`): the diagnostic of `bot-tune blindspots`. It probes a search level's last moves of the games it lost: the depth it reached, whether its first iteration dropped the leaf threat check (`soFirst`), a deeper search's move, and where the two differ, the deeper search's refutation of the move played and its rank in the old score's move order (`Search.staticOrder`); no level reads it |
| `PaperSoccer.Grading` | move grades for the training mode (spec `.ai/specs/2026-12-26-training-mode.md`; research `.ai/specs/research/2026-12-26-grading-stability/` and `-1b/`). Two pieces: `evalAt` evaluates one position (a learned level's search with an empty table, the solver at a fifth of the budget, and the engine's line from `Search.iterationsWithLine`), and `verdictOf'` grades one complete move from the evaluations before and after it, running the alternatives search (`Search.iterationsAmong`) and the scheme-1b missed-win recheck itself, with no game context. `gradeGame` evaluates each position of a game once and grades each move with them, then asks the ladder about an only move (brilliant: an only move the deciding rungs miss). Used by `bot-tune grade-games`, `bot-tune grade` (`--scheme 1b`, the redesign of step 1b; `--no-ladder`, no rungs and nothing brilliant, as the browser grades; `--evals`, each position's Eval JSON) and the browser engine `wasm/app/EngineWasm.hs` (`docs/engine-protocol.md`), so the two agree by construction. The JSON of that protocol (Eval, Verdict, the Game's passes) is rendered and read here too. A browser Verdict's `nodes` leave out the nodes of the evaluation after the move; `gradeGame` adds them on a game's last row when the game is still on there. No level reads it |
| `PaperSoccer.Bench` | offline tooling only (E48-S01, the faster-search brief's yardstick, `bot-tune corpus` and `bot-tune bench`): the bench corpus (positions as passes from the empty board, with their hash), drawn from the replayed games of a tournament file; the search of one position at a level's node budget, the same call as `chooseMove`'s search branch; the result lines (move, score, depth, nodes) and their FNV-1a checksum, the identity check of a behaviour-preserving speedup; `jobOrder`, each job's start in the corpus for `bench --jobs P` (E48-S02: P searches at once in one process, as P games in the server); no level reads it |
| `PaperSoccer.Book` | the opening book of level 5 (E50-S02, #268, see "The opening book of level 5" below): the book (position hash → complete move), its checksummed text file, the lookup (`bookMove`, which only plays a complete legal move) and `withBook` in front of a thinker; the positions, entries and people's-games files of the layered build in `bot-tune` |
| `PaperSoccer.Sha256` | SHA-256 of a byte string, for the server's log line of the book file |
| `PaperSoccer.Ladder` | strength measurement: the tactical suite, case mining, the round robin and Elo (E06); used by the tests and by `bot-tune` |
| `PaperSoccer.Series` | series of games (E05): the series rule (R13–R15) and the seeded random opening of a bot series (R16) |
| `PaperSoccer.League` | tournaments (E64–E66, spec `.ai/specs/2026-12-30-tournament.md`): the record, pairing (R23), series per match, the end of the period (R24), account deletion, the table (R25), the JSON and the saved file per tournament; the routes, games and bot worker are in `PaperSoccer.Server` |
| `PaperSoccer.Api`, `PaperSoccer.Server` | the web API (`docs/api.md`) and the static file server |

Both engines are pure (no IO). Only the empty-board geometry is shared (`Board.geometryReason`, `onSide`). Each engine tracks used segments, occupied points, turns and endings itself, and the agreement suite compares exactly these (R10).

## Readings of the rules

- **Coordinates.** `x` runs across, `0..width`. `y` runs goal to goal, `0..length`. The first player attacks the top goal (`y = −1`).
- **Goal mouth (R12, D13).** The middle point of each goal line is not occupied, and passes may run along the goal line between the posts. The two posts stay occupied side points. This follows the agent's reading in D13.
- **Entering a goal.** A pass enters a goal only from a point of that goal line, at a post or the middle. That includes the straight pass from a post into the goal.
- **Stuck (R07).** A player can only be stuck in the middle of a move: after a move ends on a free point, the next player always has a pass. The engines check after every pass, so a bounce that leaves the mover with no pass ends the game at once.
- **Who moves first (Q04).** Default: the human moves first. The start screen can let the bot move first; then the human plays the second seat and attacks the bottom goal.

## Bot (R11)

> The measurements behind this section are summarized by study in [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e06-measuring-strength) (E06) and [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e07e09-the-search-the-trap-aware-evaluation-the-solver) (E07–E09).

- **Search engine.** The bot searches with the bitboard engine. The server's position is kept by the readable engine, and every bot pass is checked again by it.
- **Depth (Q03).** Depth counts complete moves, not passes. A complete move is all the passes of one turn.
- **Think time (Q03), answered for the new levels** (owner, 2026-11-28): `strong` up to 1 s per move, `master` up to 5 s (until E26; since then catalogue-only, playing by its counts in creator mode), on the server's clock; since E26 the public level 5, `search-access`, up to 1 s like `strong` (Q2). The older levels keep their count bounds. The product brief should record this in a later docs change.
- **Public levels**, weakest first (five distinct steps since E14, owner's decision Q1 of 2026-11-29):

  | rank | id | algorithm | notes |
  |---|---|---|---|
  | 1 | `ab2` | alpha-beta, depth 2 | the R11 weakest level |
  | 2 | `ab4` | alpha-beta, depth 4 | |
  | 3 | `ab-retreat4` | alpha-beta, depth 4, the retreat evaluation and the guard | up to 2 s with a depth-2 fallback (issue #60) |
  | 4 | `search-access` | the search (below), up to 1 s per move | the goal-access evaluation of `ab-access` at the leaves (E25); 200 000 nodes in tests |
  | 5 | `search-learned-mlp` | the search (below), up to 1 s per move | the MLP evaluation of E34 variant (a), trained from zero by self-play; 200 000 nodes in tests |

  Since the owner's decision of 2026-12-05 `search-access` is level 4 and the public level 5 was `search-learned-g3`, the best bot of the final tournament of the learned bots (E33, "The learned evaluation" below). Since the owner's decision D38 (2026-12-07) level 5 is `search-learned-mlp`, the MLP trained from zero in E34, about 110 Elo above G3 by node count and on the 1 s clock; G3 stays in the classic group. `strong` (the search with the trap-aware evaluation, rank 4 until then) left the public list; it stays in the bot catalogue (group rejected), where creator mode plays it by its counts (pre-release, `BACKWARD_COMPATIBILITY.md`).

  The ordering gate's top pair is `search-access < search-learned-mlp`, with the 70% of every search pair (D27): the MLP wins 14 of 20 on the gate's seeds, the least that passes. Until D38 the pair was `search-access < search-learned-g3` with only "more than half" (12 of 20).

  `mcts` (Monte Carlo tree search, 3000 iterations, UCT with heuristic playouts) was rank 3 until E14. It left the public list and stays in the bot catalogue (below). The ids did not change; the ranks of `ab-retreat4`, `strong` and `master` did (pre-release, `BACKWARD_COMPATIBILITY.md`).

  `master` (the search with the endgame solver, up to 5 s per move, 1 000 000 nodes in tests) was rank 5 until E26 (spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, D3). `search-access` took its place: the measured best bot of the tournament of 2026-11-30, thinking about as long as `strong`. `master` stays in the catalogue with its algorithm and its own tests (the solver, 5 s under the clock); in creator mode it now plays by its counts under the 60 s wall (pre-release, `BACKWARD_COMPATIBILITY.md`).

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
  - Since E14 the gate's series cover the public list only: `ab2 < ab4`, `ab4 < ab-retreat4`, `ab-retreat4 < strong` (more than half, issue #60), and since E26 `strong < search-access` (20 games, seeds 1–20, 70%: `search-access` won 15, 14 needed). It replaced the scaled `strong < master` pair. `ab4 < ab-retreat4` replaced the two pairs through `mcts`. Measured before: `ab-retreat:4` beat `ab4` 15 of 20, and 76 of 100 in the analysis of 2026-11-29.
- **Tactical suite** (`test/fixtures/tactics.txt`, 44 cases): `ab2`, `ab4` and `mcts` play the safe move in 2 cases each; `strong` at 200 000 nodes plays it in 43 (R11c asks for 90%). At 60 000 nodes it managed 41.
- **Time per move**, on the developer machine on 10×8: well under a second for every level. MCTS takes about 0.1–0.4 s per move, and a full MCTS-vs-`ab4` game takes 3–10 s. This answers A02 only roughly; time each level against the Q03 limit once it is set.
  - `strong` under the clock (`bot-tune match strong mcts --seeds 8 --timed`, four games at a time on a 4-core machine): 921 ms per move on average, 1142 ms at most, within 1 s plus 20% (A02, R11a). It won 7 of the 8 games against `mcts`. At its 200 000-node test budget it averages 0.86 s per move under the same load.
  - The test gate now takes about 9 minutes on that machine, up from about one. The series dominate: `mcts` vs `strong`, the two 40-game evaluation series, and the scaled `strong` vs `master` series (until E26; since then the 20-game `strong` vs `search-access` series).

## The search (`strong`, E07)

> Summary of this study's measurements: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e07e09-the-search-the-trap-aware-evaluation-the-solver).

`PaperSoccer.Search`: negamax with principal-variation search over complete moves, deepened one complete move at a time.

- **Moves.** A full generator: a depth-first search over passes on the bitboards, with pass orders that reach the same position merged by a Zobrist hash. The hash lives in the position (`Bitboard.hash`, updated on every pass) and covers the ball, the drawn segments and the side to move. There is no 1500 cap. It stops at the first chain that reaches the opponent's goal, since that move wins. A safety cap of 200 000 expanded positions stays in place; past it, the open branches are finished greedily, as the old generator did, and the server logs the event.
- **No beam.** Every move is searched. The 12-move beam (`Bot.beamWidth`) belongs to the classic alpha-beta family (`ab-retreat`, `ab-trap`, `ab-guard`, `ab-phase`, `ab-retreat-safe`, `ab-access`), not to this search. At an inner node with at least 3 moves of depth left, every move after the first three (`Search.reducedFrom`) is searched one move shallower first (a late-move reduction), and again at full depth if it beats alpha. The root has no reductions; its order is the generator's, with the previous iteration's best move first. Ordering at inner nodes: the transposition-table move, then killer moves, then the static score `soOrder`, which is the old `evaluate` for every level, whatever its leaves use (`Bot.searchOptions`). A winning move is found by the generator itself.
- **Search modifiers (E49-S02, `bot-tune` only).** Any search level of `bot-tune` may end in `+lmr:off` (`SearchConfig.scReductions` off: no late-move reductions) and/or `+order:leaf` (`scLeafOrder`: inner nodes ordered by the level's own leaf evaluation instead of `evaluate`), in either order, each at most once, e.g. `search-learned-mlp:500000+lmr:off` or `search-learned:N@FILE+order:leaf`. Nothing else changes: the budget, the leaves, the table, the threat check and the root trap filter stay as they are. Under `--timed`, the hard-cap fallback `Search.quickMove` also ranks by `soOrder`, so with `+order:leaf` it uses the leaf evaluation. A modified level has rank 0. `SelfPlay.resolveLevel` reads them (`searchModifiers`); `Ladder.parseLevel` and the server do not. Every level keeps both shortcuts, so level 5's play is unchanged (`test/MoveOrderSpec.hs`, with the pinned moves and the bench checksums). Under `bot-tune tournament`, `+open:K:N1` comes last: `search-learned-mlp:250000+lmr:off+open:10:2000000`.
- **Threat check at the leaves.** When the side to move at a leaf has a scoring complete move, the leaf is a win for it. When every one of its complete moves loses at once (stuck or an own goal), the leaf is a loss. Two cheap tests come first: a flood fill over the points a chain can bounce on, which proves no goal is reachable, and a single pass to a free point, which proves the side is not stuck. When both pass, the static score is used without generating moves. Depth 1 therefore already sees one-move traps.
- **Transposition table.** `Data.IntMap.Strict` keyed by the hash, at most 2^20 entries, rebuilt for every search. Win and loss scores are stored relative to the node.
- **Budget.** Each iteration of the deepening is a pure value in a lazy list. The first iteration always completes (the learned bots limit its cost, see "The learned evaluation"). Later ones stop when the node budget runs out (nodes are expanded positions), and only completed iterations count. Tests and the ladder use the budget: `strong` gets 200 000 nodes, and the same position always gives the same move. The server uses `chooseMoveTimed`, which keeps the last iteration finished within the level's time and logs a move that took more than twice the limit.
- **The line** (training mode, E59-S02). `Search.iterationsWithLine` is `iterations` with the engine's line beside each iteration: up to 4 replies to `itMove`, read from the transposition table in strict `ST` once the iteration has finished and before the next one starts. From `itMove`'s child it follows the table's best child, only through `Exact` entries, and only when that child is one of the position's complete moves; it stops at a missing or non-exact entry, a position already on the line, or the end of the game. So the line can end early (fail-low and overwritten entries) but is never wrong. The move generation it needs is not charged to the node count, so `Iteration`, `iterations`, `iterationsAmong` and every result are unchanged (the bench references, `TableSpec`). A position with one complete move, or one that scores at once, has no search: its line is that move.
- **Hard cap on the clock (#154).** On the server the first iteration may run past the level's limit, so that a move comes back, but no move takes longer than `Bot.moveCapMs` (10 s, the same for every search level; owner's decision of 2026-12-05). `Bot.chooseMoveTimedWith` gives the first iteration half the cap. When it has not finished by then, the first iteration without the leaf threat check (`Search.soFirst` 0) gets until 90% of the cap, and when that does not finish either, the level plays `Search.quickMove`: a generation that stops after 2000 expanded positions, a scoring move first, then one after which the opponent cannot reach our goal, then the best by the cheap static score. Every fallback is logged. Measured on a dense random position with about 16 000 complete moves (`SearchSpec.slowPosition`): the full first iteration takes about 18 s; under the cap `strong` plays the move without the threat check after about 7 s. In the densest random positions (hundreds of thousands of complete moves) even that takes longer, and the quick move comes at about 9 s. The node-count paths (`chooseMove`, the ladder, the tournament by counts, creator mode's counts) do not use the cap and are unchanged.
- **Server.** The bot no longer thinks inside the lock on all games. Each game has its own lock. `Api` splits the human's pass from the bot's move (`humanPassOnly`, `botRequest`, `applyBotMove`), and `Server` thinks under the game's own lock. While the bot thinks in one game, other games answer at once (R11d). A second request on the same game waits for the first.
- **Client.** When a pass request is still out after 350 ms, the page shows the bot-thinking indicator. A bounce is answered at once; the browser does not judge whether the pass bounced.
- **Other leaf evaluations (E25, spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, B1–B3).** `Bot.SearchEval` chooses the static score at the leaves: `OldEval` (`evaluate`), `TrapAware` (E08), `PhaseEval` (`phaseAware`, the evaluation of `ab-phase`) and `AccessEval` (`accessEval`, the evaluation of `ab-access`). Move order stays `evaluate` for all of them. Ids: `search-phase:N` and `search-access:N` (`Ladder.parseLevel`, like `search-old:N`), the search at N nodes without the solver.
  - Tactical suite (44 cases, `test/TacticsSpec.hs`): `search-access:200000` plays the safe move in **42**, above `strong`'s floor of 40 (R11c; `strong` 43).
  - `test/SearchEvalSpec.hs` checks the parsing, determinism, legal complete moves, and that each id plays its own evaluation's move where the evaluations disagree (the empty board and 60 passes of the pinned game). The moves of `strong`, `search-old:20000` and `search:20000` on the pinned positions are pinned too.

## The evaluation (E08)

> Summary of this study's measurements: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e07e09-the-search-the-trap-aware-evaluation-the-solver).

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

> Summary of this study's measurements: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e07e09-the-search-the-trap-aware-evaluation-the-solver).

- **Solver** (`Search.solve`): an exact proof attempt. It is the same search with every unresolved position scored 0 and no reductions, deepened one complete move at a time. It stops at the first depth that gives a win or a loss score, or when its node cap runs out. A win or loss score can only come from real endings and from the leaf threat check, and both are exact. So a proof is never wrong. Running out of nodes gives "unknown", and so does any move generation that hit the safety cap, since its move list may be incomplete. The first win found is the fastest; for a proven loss, the move kept is the one that holds out longest. Tests check every proof the solver gives on the suite's positions against the exhaustive proof in `Ladder`, and check that a tiny cap gives "unknown".
- **When it runs.** `master` tries the solver first in a dense position: 40 or more drawn segments. The thresholds come from `bot-tune solve test/fixtures/tactics.txt 300000`. Over 317 positions along the suite's games, it proved 28. Proofs appeared from about 40 passes on, at any root move count, and cost from a few hundred to about 280 000 nodes. The solver gets a fifth of the budget: 200 000 nodes in tests, at most 1 s on the server (until E26; since then `master` is catalogue-only and plays by its counts in creator mode). A proof is played at once; otherwise the normal search runs in what is left.
- **Measured** (10×8, 4-core machine):
  - the gate's scaled pair, which keeps the 5× ratio and the solver (`master:200000` vs `search:40000`, 40 games): 27 of 40 (25 of 40 before the solver was limited to positions with 40 or more drawn segments);
  - at equal budget the solver is neutral: `master:200000` vs `search:200000`, 10 of 20. `master`'s edge comes from its budget; the solver only shortcuts proved endings;
  - tactical suite: 44 of 44 at the 1 000 000-node test budget;
  - time per move at the test budget: 4.4 s on average, but up to 21 s in dense positions. Under the clock it stays within 5 s plus 20%; the gate checks this on sampled positions.

## Measuring strength (E06)

"Stronger" is a number, measured two ways. Both live in `PaperSoccer.Ladder` (pure, shared by the tests and the tool). The offline tool `bot-tune` (a cabal executable, not shipped with the server) runs them at full length.

> Each study in this file was measured on its own panel and seeds. The 2026-11-30 tournament puts the strongest bots on one Elo scale: see "The tournament (2026-11-30)" below and the record `.ai/specs/research/2026-11-30-bot-tournament/`. The studies side by side: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e06-measuring-strength).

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
cabal run bot-tune -- tournament out.csv --first 1001 --seeds 50 [--with ID] strong ab-phase:4 ab-access:4
cabal run bot-tune -- elo out.csv [more.csv ...] [--anchor ID] [--boot 1000]
```

A level argument is a level id or an ad hoc level: `ab:D` (alpha-beta at depth D; or its classic-group id `ab-progress:D`, the same algorithm, spec B4 of `.ai/specs/2026-11-30-tournament-and-search-access.md`; `ab4` is `ab-progress:4`) or `mcts:N` (MCTS with N iterations), and the offline retreat experiment `ab-retreat:D` and `mcts-retreat:N` and its follow-ups `ab-phase:D` and `ab-retreat-safe:D` (below). `match --first S` starts at seed S, so a longer series can extend a shorter one; `match` also splits the results by game length. Games run on every core.

**Tournament** (`bot-tune tournament OUT.csv [--size 10x8] [--first S] [--seeds N] [--with ID] [--timed] LEVEL...`, `PaperSoccer.Tournament`, E24). Every unordered pair of the levels (only the pairs containing `ID` with `--with`) plays each seed `S .. S+N-1` (defaults 1 and 10) in both argument orders, so every opening is played with colours swapped, seeded exactly as `playGameRecord`. Bots play by their counts; each move is timed. With `--timed` (E33) they play on their time limit, as the server plays the public levels (1 s for a search level); such a game depends on the machine, and the file does not record it, so a clock series gets a file of its own. One row per game, in the record's CSV schema (`.ai/specs/research/2026-11-30-bot-tournament/README.md`), is appended to `OUT.csv` as soon as the game ends. Games already in the file are skipped, so an interrupted run resumes and a later round (`--with NEW`) extends an earlier file. The level ids are written as given. The file does not record the board size, so keep one file per `--size`.

**Elo from tournament files** (`bot-tune elo FILE.csv... [--anchor ID] [--boot N]`, `PaperSoccer.TournamentElo`, E24). It reads the files together and prints the Bradley-Terry fit on every counted game (half a win added each way per pair, a game cut off counts half to each side, Elo = 400·log₁₀ of the strength ratio, the anchor at 0: `--anchor`, else `ab-guard:4` when present, else the first id) with 95% intervals from `N` bootstrap resamples over seeds (default 1000), the win matrix with the model's expectation and χ² (pairs off by more than 2σ listed), time per move (avg, median, p95, max) and the score by game length (under 30, 30–44, 45+ complete moves; a game cut off counts half here too). Seeds whose every game ended after one move are dropped and listed. It only reads ids, so a file may name levels this build cannot parse. It is a port of the analysis script that produced the record, down to its random numbers (CPython's Mersenne Twister, seed 1), so the committed files give the published table, intervals included (`test/TournamentEloSpec.hs`). `ladder`'s `eloEstimates` is a separate, unchanged fit.

**Sharding one job over the offload workers** (`tune/shard.sh`, E50-S04, #280; usage in its header, engine in `tune/shard-run.py`, tests `python3 tune/test_shard.py`). It splits a seed range (`--seeds FIRST N`) or the lines of a list file (`--lines FILE --header H`, each shard gets its slice under the same name) into K shards, `--shards auto` being one per free group of `--cpu` cores in `offload hosts` (hp-g6 takes two shards of 3). Each shard runs in `JOBDIR/shards/NN`, a copy of the job directory, as one `offload --where HOST --no-fallback` job; all run at once, spread over the hosts. Any command works: `{first} {count} {last}`, `{lines} {lo} {hi}`, `{shard}`, `{out}` and `{cpu}` are filled in per shard. A shard that exits non-zero (75: the worker lost power) or leaves no output is re-run on another worker, up to `--retries` (2); since the tournament and the other resumable subcommands skip what the file already holds, a re-run continues. The outputs are merged into `merged.csv` (`--merge csv:seed`: header once, rows sorted by seed, stable; `csv`: shard order; `concat`), and `manifest.json` lists every shard's range, every attempt's worker, exit code, wall time and log, the sha256 of the binary and of each output, and the merged file's sha256. It runs as `claude-admin` (the offload account) from a job directory under that account's home, so results come back in place: `rsync` the binary, inputs and the two scripts there, then `ssh prodesk1-claude 'cd ~/e50/JOB && ./shard.sh . --seeds 30001 600 -- ./bot-tune tournament {out} ... --first {first} --seeds {count} A B +RTS -N3 -RTS'`. At node budgets the games do not depend on the worker: one shard played on prodesk3, prodesk4 and hp-g6 gave the same bytes once the time columns (`*_ms*`) are cut, and a sharded tournament merges to the unsharded file's rows (`shard.sh compare A.csv B.csv`, which drops those columns).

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

> Measured on its own panel and seeds. The 2026-11-30 tournament puts the strongest bots on one Elo scale: see "The tournament (2026-11-30)" below and the record `.ai/specs/research/2026-11-30-bot-tournament/`. Summary by study: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e10e12-and-60-the-retreat-evaluation).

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

> Summary of this study's measurements: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e10e12-and-60-the-retreat-evaluation).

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

> Summary of this study's measurements: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e17e19-the-phase-aware-and-the-safe-retreat-candidates); the analysis that led to it: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#the-evaluation-analysis-of-2026-11-29-trap-g-zero-g).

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

- **A, `ab-phase:4`: accepted (T3).** It beats `ab-retreat:4` 85 of 100 (> 55). Against `strong` 33 of 60 versus the baseline's 25 of 60, against `mcts` 29 of 40 versus 26 of 40: better than `ab-retreat:4` in both series, though within the noise. Its time per move averages about 0.3 s (per-match averages 198–459 ms), under 0.5 s; the slowest move took 19 s, so on the server it would need `ab-retreat4`'s 2 s bound with the depth-2 fallback before any promotion. It still loses short games: against `strong` it won 1 of its 15 games under 30 moves and 21 of 24 of 45 moves or more. It joins the catalogue as `ab-phase:4` (group experiment; classic since E27); promotion to a public level stays an owner decision (R2). Not measured: T = 140 and T = 120 without the escape terms.
- **B, `ab-retreat-safe`: rejected.** It beats `ab-retreat:4` 54 of 100, not more than the 55 needed (T3). Against `strong` (29 of 60), `mcts` (30 of 40) and `ab-trap:4` (27 of 40) it does a little better than the baseline (25, 26 and 20), within the noise except perhaps against `ab-trap:4`. T4 fails too: against `ab-trap:4` it lost all 11 of its games under 30 moves in 40 (the baseline `ab-retreat:4` lost all 13 of its games under 30 moves on the same seeds); the filter does not halve the short-game losses. What it fixes is real but rare: 0 capped checks, and 1–7% of the root moves that needed the full check were stuck traps. The short losses come from deeper traps than one reply and from the attack near the goal, which a root filter does not see. It stays an offline `parseLevel` id only (`ab-retreat-safe:D`, `ab-retreat-safe-root:D`).
- **Checks at the cap: none.** The guard's root census (`bot-tune match` prints it) found 0 capped checks in every series; the stuck-trap census found 0 capped checks of 300 000 at B's roots (241 793 full checks in all).

## The random opening of a bot series (E05, R16)

Spec: `.ai/specs/2026-12-05-series-of-games.md` (O1–O4). Each match of a series between two bots (`docs/api.md` MatchSeries, creator mode) opens with `Series.openingLength` = 4 passes, played on the readable engine for the side to move, so bounces and turn changes follow the rules. `Series.openingCandidates` picks the passes a draw may use: a pass into the opponent's goal alone when one exists (it scores); otherwise the passes that keep the game on and end at least `length/2 − 1` rows from the mover's own goal line (`minOwnGoalDistance`: 4 on 10×8, 3 on 8×8); failing those any pass but an own goal; failing that any legal pass. The generator is SplitMix seeded from the series seed, the game index and an attempt number; an opening equal to an earlier game's opening in the same series is redrawn with the next attempt (up to 16). It differs from `bot-tune`'s opening (`Ladder.playGameRecord`, four unconstrained seeded passes), which stays as it is so recorded results stand. Single matches and series against a bot play no opening. The bots' own move choice is unchanged (D22).

## The bot catalogue (creator mode, E13)

Spec: `.ai/specs/2026-11-29-creator-mode-bot-catalogue.md`. `Bot.catalogue` lists every bot worth playing, under the ids below, each with a group and a one-line description; the app shows the description. `Ladder.parseLevel` resolves the ids, so the app and `bot-tune` share one parser, and `Ladder.catalogueLevel` accepts only the ids listed here (an id `parseLevel` knows but this table does not list, such as `ab:7`, is rejected). A new variant enters the catalogue in code, with a row here; `test/CatalogueSpec.hs` checks that every catalogue id parses and has a row in this table.

The think-time bound is the server's: a public level keeps its own bound; every other id plays by its counts, as in `bot-tune`, under the creator-mode wall of 60 s per move (spec S4).

| id | group | algorithm | evaluation | guard | think-time bound | description |
|---|---|---|---|---|---|---|
| `ab2` | public | alpha-beta, depth 2 | progress | no | counts | the weakest public level |
| `ab4` | public | alpha-beta, depth 4 | progress | no | counts | |
| `ab-retreat4` | public | alpha-beta, depth 4 | retreat | yes | 2 s, depth-2 fallback | wins by filling its own half early |
| `search-access` | public | the search | goal access (sealed, bottleneck, two passes) | root trap filter | 1 s | the best bot of the tournament of 2026-11-30 (E26); public level 4 since 2026-12-05 |
| `search-learned-mlp` | public | the search | learned: MLP (E34 variant a, as `search-learned-mlp:200000`) | root trap filter | 1 s | public level 5 since 2026-12-07 (D38): the best bot on the 1 s clock in the E34 final tournament. Before it, `search-learned-g3` was level 5 (2026-12-05 to 2026-12-07; E33) |
| `search-learned-mlp:200000` | classic | the search, 200 000 nodes | learned: MLP (19 → 64 → 1) plus the linear sets, trained from zero by self-play (E34 variant a, `learn/runs/mlp-a/models/it08.json`) | root trap filter | counts, 60 s wall | E34 final tournament: +403 (+384 to +422) by node count, +106 over G3 (+88 to +123); +283 (+251 to +321) on the 1 s clock, +116 over G3 (+84 to +151). The best bot on the clock |
| `search-learned-mlp-g3:200000` | classic | the search, 200 000 nodes | learned: MLP (19 → 64 → 1) plus G3's linear sets as its start, then self-play (E34 variant b, `learn/runs/mlp-b/models/it02.json`) | root trap filter | counts, 60 s wall | E34 final tournament: +405 (+388 to +424) by node count, +108 over G3 (+90 to +125); +272 (+239 to +308) on the 1 s clock, +105 over G3 (+73 to +140). The best bot by node count |
| `search-learned-g3:200000` | classic | the search, 200 000 nodes | learned: linear, one weight set per seal state, trained once on 15 000 self-play games of the E08 weights | root trap filter | counts, 60 s wall | final tournament: +285 Elo (+245 to +331), with `search-access:200000` at +229 in the same fit, the strongest bot measured so far; 59 of 94 against `search-access:200000`, 71 of 94 against `strong` (E33). Control match: +314 (E31, G3) |
| `search-access:200000` | classic | the search, 200 000 nodes | goal access | root trap filter | counts, 60 s wall | tournament Elo +243 (E25) |
| `ab-phase:4` | classic | alpha-beta, depth 4 | phase-aware (T = 120, escape terms) | yes | counts, 60 s wall | tournament Elo +181; beat `ab-retreat:4` 85 of 100 (E19) |
| `ab-access:4` | classic | alpha-beta, depth 4 | goal access (sealed, bottleneck, two passes) | yes | counts, 60 s wall | tournament Elo +138; candidate C (E21, E22): wins by sealing its own goal |
| `search:200000` | classic | the search, 200 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | `strong` by counts: tournament Elo +107 |
| `ab-trap:4` | classic | alpha-beta, depth 4 | trap-aware (fitted) | yes | counts, 60 s wall | tournament Elo +102; `trap-g`: punishes early mistakes near the goal |
| `ab-guard:4` | classic | alpha-beta, depth 4 | none (0) | yes | counts, 60 s wall | tournament Elo 0 (the anchor); `zero-g`: only the search and the guard play |
| `ab-progress:4` | classic | alpha-beta, depth 4 | progress | no | counts, 60 s wall | `ab4` by counts (E25, B4); not in the tournament |
| `ab-retreat:4` | classic | alpha-beta, depth 4 | retreat | yes | counts, 60 s wall | `ab-retreat4` without its 2 s bound; not in the tournament |
| `search-phase:200000` | experiment | the search, 200 000 nodes | phase-aware (T = 120, escape terms) | root trap filter | counts, 60 s wall | control run: 18 of 36 against `strong`, 12 of 36 against `ab-phase:4` (E25) |
| `search-learned:200000` | experiment | the search, 200 000 nodes | learned: linear, one weight set per seal state, from zero weights by its own games (the loop's champion `it24`) | root trap filter | counts, 60 s wall | final tournament: +242 Elo (+206 to +279), with `search-access:200000` at +229 in the same fit; 54 of 94 against `search-access:200000`, 61 of 94 against `strong` (E33). Control match: +272 (E32) |
| `strong` | rejected | the search, 200 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | the former public level 4 (until 2026-12-05): superseded by `search-access` and the learned level 5 (then `search-learned-g3`) |
| `master` | rejected | the search and the endgame solver, 1 000 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | the former public level 5 (until E26): superseded by `search-access`, about 4.4 s per move |
| `master:200000` | rejected | the search and the solver, 200 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | superseded by `search-access`; slow late in a game |
| `mcts` | rejected | MCTS, 3000 iterations | progress | no | counts, 60 s wall | the former public level 3: superseded by `ab-retreat4` and `strong` |
| `ab:3` | rejected | alpha-beta, depth 3 | progress | no | counts, 60 s wall | odd depth: the leaves score the opponent's start |
| `ab:5` | rejected | alpha-beta, depth 5 | progress | no | counts, 60 s wall | not measured against the tournament set; `ab-progress:4` is the classic progress bot |
| `mcts:5000` | rejected | MCTS, 5000 iterations | progress | no | counts, 60 s wall | MCTS is superseded by the search |
| `mcts:10000` | rejected | MCTS, 10 000 iterations | progress | no | counts, 60 s wall | measured in phase 0 (above): 1.6 s per move, superseded by `strong` |
| `ab-retreat:2` | rejected | alpha-beta, depth 2 | retreat | yes | counts, 60 s wall | only `ab-retreat4`'s fallback depth |
| `ab-retreat:5` | rejected | alpha-beta, depth 5 | retreat | yes | counts, 60 s wall | about 5× the time of depth 4; peaked at 36 s per move |
| `mcts-retreat:5000` | rejected | MCTS, 5000 iterations | retreat | yes, at expansions | counts, 60 s wall | lost to its twin `mcts:5000` 8 of 20 (E11) |
| `search:20000` | rejected | the search, 20 000 nodes | trap-aware (fitted) | root trap filter | counts, 60 s wall | superseded by `search:200000` |
| `search-hand:20000` | rejected | the search, 20 000 nodes | trap-aware (hand weights) | root trap filter | counts, 60 s wall | lost to the fitted weights (E08) |
| `search-old:200000` | rejected | the search, 200 000 nodes | progress | root trap filter | counts, 60 s wall | lost to the trap-aware evaluation (E08) |

Groups (since E27, spec `.ai/specs/2026-11-30-tournament-and-search-access.md`, C1–C4, D4–D5): **public** holds exactly the five public levels, by rank, and the app shows it separately; **classic** is the tournament set of 2026-11-30 as measured, by counts (Q6), plus the alpha-beta twins of `ab4` and `ab-retreat4`, and since E33 `search-learned-g3:200000` (the owner's G5 decision, 2026-12-05); **experiment** holds the open experiments; **rejected** the settled bots set aside. The groups come in that order (Q5), each id in one group only. No id was renamed; `ab-progress:4`, `search:200000`, `search-access:200000` and `search-phase:200000` are new ids, and `ab-retreat:4` (parsed before) is new to the catalogue. The classic and experiment ids play by their counts under the 60 s wall, while the public twins keep their time bounds (S4).

### `ab-trap:D` and `ab-guard:D` (E13-S01)

Two alpha-beta levels from the evaluation analysis of 2026-11-29, which used them under temporary ids (`trap-g`, `zero-g`). Both are the code of `ab-retreat:D` with another evaluation: alpha-beta over complete moves, the 12-move beam, and the no-concede guard at every node with the one-ply threat check at the leaves (see "Retreat evaluation" above). They are `Bot.AlphaBetaTrap` and `Bot.AlphaBetaGuard`, parsed as `ab-trap:D` and `ab-guard:D`.

- **`ab-trap:D`**: the trap-aware evaluation of the search levels (`Eval.fittedWeights`, E08) at the leaves and in the move order (`Bot.trapAware`). Measured in the analysis at depth 4: `ab-retreat:4` lost to it in 18 of 20 short games (under 30 moves) and beat it in 27 of 31 long ones (45 moves or more). It wins by punishing early mistakes near the goal; counter-intuitive, but strong.
- **`ab-guard:D`**: no evaluation at all (`Bot.guardOnly`: 0 for every open position, ±1 000 000 for ended ones). Only the depth and the guard play, and the move order is the move generator's. It is the analysis' baseline: against it, retreat won 64 of 100 and progress 27 of 60, at depth 2, 3 and 4 alike.
- **Tests** (`test/CatalogueSpec.hs`): parsing, determinism, legal complete moves, and never conceding when a safe move exists (the guard's fixed positions). Strength is not asserted.

> The analysis of 2026-11-29 in one table: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#the-evaluation-analysis-of-2026-11-29-trap-g-zero-g).


## Goal access: candidate C, `ab-access:D` (E20–E22)

Spec: `.ai/specs/2026-11-29-goal-access-bot.md`. Every undrawn segment the geometry allows is an edge of a graph whose nodes are the grid points and the goal points. The ball's whole future is one trail in it. Edges only disappear, so a goal the ball can no longer reach is **sealed** for good: nobody scores there again, own goals included.

> Measured on its own panel and seeds. The 2026-11-30 tournament puts the strongest bots on one Elo scale: see "The tournament (2026-11-30)" below and the record `.ai/specs/research/2026-11-30-bot-tournament/`. Summary by study: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#e20e22-the-goal-access-candidate-c-ab-access).

### The primitives (`PaperSoccer.Bitboard`, E20)

- **`goalSealed p g`** (P1) and **`goalDistance p g`** (P3): one breadth-first search from the ball on 128-bit sets. Each layer is eight shifts of the frontier, masked by the open edges of each forward plane: the geometry's segments per plane (computed once per board size, from either end, so a pass into the goal counts) minus the drawn ones. Goal points are sinks and are never passed through. `goalDistance` is the pass distance from the ball into the goal (dOwn for the own goal), or `Nothing` when sealed.
- **`goalPaths cap p g`** (P2): k, the number of edge-disjoint paths from the ball to any point of the goal, capped. It is a unit-capacity max flow by at most `cap` augmenting-path searches. Each search is a layered breadth-first search on bitboards over the residual arcs, followed by a walk back through the layers. Edge-disjointness gives passability for free: a point of degree d is passed at most ⌊d/2⌋ times, and a degree-1 point not at all. **`goalAccess cap p g`** returns k and the distance from the same searches, since the first augmenting path is a shortest one.
- **A game that is over** has no access to any goal: k is 0 and the distance is `Nothing`.
- **Empty 10×8 board**: dOwn is 6 for both goals. k is 7 uncapped, which is the seven passes into the goal: two from each post and three from the middle.
- **Correctness (P5)**, in `test/AccessSpec.hs`. The reference is built from scratch on the readable engine's segment set (`Readable.usedSegments`, `Board.geometryReason`). It is a `Map` adjacency graph, with a `Set` breadth-first search for the distance and a depth-first Ford–Fulkerson for k. The bitboard primitives agree with it on:
  - 300 random openings and game ends;
  - every position of 12 bot games (`ab2` against `ab4`, both colours, both sizes; caps 3 and 8).

  Those positions include more than 20 each of sealed goals, k = 1, k = 2 and degree-1 dead ends in the ball's component, plus balls on the goal line. Also tested: a sealed goal stays sealed along random games, and the cap is respected.
- **Cost (P4)**, measured with `cabal run bot-tune -- access --seeds 3`: one core, 648 positions along 6 `ab2`/`ab4` games, both goals. The 4-core machine was shared with another task's battle test while this ran.

  | primitive | per call | target |
  |---|---|---|
  | `goalSealed` | 0.5 µs | under 5 µs |
  | `goalPaths 3` | 3.3 µs | under 20 µs |
  | `goalDistance` | 0.5 µs | |
  | `goalAccess 3` (k and distance) | 4.0 µs | |
  | `Bot.accessEval` (whole evaluation, from scratch) | 7.7 µs | |

  A first version of `goalPaths` built the walk back from lists and kept the bitboards boxed: 5.7 µs per call. The level's average move time then fell from about 280 ms to about 200 ms on a fixed set of positions.

### The level (`Bot.AlphaBetaAccess`, E21)

- **Evaluation (`Bot.accessEval`, E1–E5)**, from one player's view, first match wins:
  - a game over: ±1 000 000;
  - own goal sealed and the attacked goal open: +S; the reverse: −S;
  - both sealed: −S/2 for the side to move;
  - neither sealed: own goal a bottleneck (k ≤ 2) and the attacked goal wide (k ≥ 3): +G; the reverse: −G;
  - otherwise the opening plan: −100 × |dOwn − target|.

  The defaults are S = 20 000, G = 2 000 and target 2 (`Bot.defaultAccess`, spec Q1 default: dOwn is the pass distance along undrawn segments). E1–E3 are zero-sum. E4 reads only the own goal, so it is not; alpha-beta scores every node from the root player's view, so this only affects the opponent's move order. The endgame solver of E2 is not available to this level.
- **Search (R1–R3, E6)**: the code of `ab-retreat:D`, with its own section at the end of `Bot.hs`. It is alpha-beta over complete moves, with the 1500-position move generator, the 12-move beam and the no-concede guard at every node, plus the one-ply threat check at the leaves.
  - Move order uses the same evaluation, from the mover's view. A child that seals the goal the mover attacks is ordered last.
  - Each node passes its sealed goals down (R3). A sealed goal is never searched again in the subtree, and the guard skips a check against a sealed goal: nobody scores there.
  - Each child's k and distance are computed once and shared by the move order and the leaf.
- **Ids**: `ab-access:D`, and for the T4 sweep `ab-access/S/G/T:D` (`Ladder.parseLevel`). Accepted under T2, so `ab-access:4` joined `Bot.catalogue` (group experiment, classic since E27; row above). The public levels, the API and the UI are unchanged. The server plays it by its counts under creator mode's 60 s wall: there is no depth-2 fallback as for `ab-retreat4`.
- **Tests** (`test/AccessSpec.hs`):
  - parsing, including the variants and rejected forms;
  - determinism and a legal complete move;
  - the tiers on fixed positions;
  - E1–E3 zero-sum along the bot games;
  - a fixed position (`sealsOwn`, 10×8, 45 passes): of 40 complete moves, 2 seal the mover's own goal without conceding. `ab-access` plays one of them at depths 1, 2 and 4; `ab-retreat:4` does not.

### The battle test (E22)

Played on 2026-11-30 with `cabal run bot-tune -- trace A B --seeds N`. That is `match` plus the T3 trace: which goal got sealed first, and each side's losses under 30 complete moves. The setup:
- 10×8, colours alternating, four random opening passes;
- the 4-core machine, every run serialized with another task's battle test under `flock /tmp/paper-soccer-battle.lock`;
- `strong` at its 200 000-node test budget, without `--timed`;
- no game was cut off.

Noise: at 40 games, one standard deviation of a win count is about ±3 games (±8 points); at 60 games, about ±4 games. Candidates A (`ab-phase`) and B (`ab-retreat-safe`) were built in parallel on another branch, so the comparison with the best A and B (T1) was played on the merged branch (below, "T1, against A and B").

**T1, the panel:**

| match | `ab-access:4` won | `ab-retreat:4` for comparison | time per move, `ab-access:4` avg / max | opponent avg / max |
|---|---|---|---|---|
| vs `ab-retreat:4` | **48 of 60** (80%) | 22 of 40 in self-play | 492 / 16 737 ms | 281 / 15 146 ms |
| vs `mcts` | **30 of 40** | 26 of 40 (above) | 324 / 4 672 ms | 414 / 3 234 ms |
| vs `ab-trap:4` | 21 of 40 | 20 of 40 | 348 / 5 939 ms | 471 / 9 293 ms |
| vs `strong` | 16 of 40 | 17 of 40 (above) | 403 / 10 514 ms | 867 / 5 909 ms |

**T2, verdict: accepted.**
- 80% against `ab-retreat:4`, over 60 games: the brief's count, not the spec's 100. The bar is 55%, more than 6 standard deviations below.
- Not worse than `ab-retreat:4` against `mcts` (30 against 26) and `strong` (16 against 17, inside the noise).
- 492 ms per move on average in its slowest match, and 324–403 ms in the others. This is under 0.5 s, but only just. It was measured with the machine shared: `ab-retreat:4`'s own average was 281 ms here, against about 150–250 ms when measured alone. Single moves still peak at 10–17 s late in a game, about as `ab-retreat:4`'s do.

**T3, the mechanism check: half holds.**

| opponent | `ab-access:4`'s own goal sealed first | the opponent's sealed first | no goal sealed | losses under 30 moves |
|---|---|---|---|---|
| `ab-retreat:4` (60 games) | 29 games, won 27 | 5, won 2 | 26, won 19 | 4 (opponent 3) |
| `ab-trap:4` (40) | 25, won 21 | 2, won 0 | 13, won 0 | 13 |
| `mcts` (40) | 25, won 23 | 1, won 0 | 14, won 7 | 5 |
| `strong` (40) | 18, won 15 | 6, won 0 | 16, won 1 | 17 |
| baseline `ab-retreat:4` vs `ab-retreat:4` (40) | 19 + 14 (either seat) | | 7 | 1 + 0 |
| baseline `ab-retreat:4` vs `ab-trap:4` (40) | 20, won 19 | 7, won 0 | 13, won 1 | 13 |

- **Its own goal is sealed first far more often than the opponent's: yes.** Against `ab-retreat:4` it was 29 to 5, and against `ab-trap:4` 25 to 2. Against `ab-retreat:4` it seals about 4 moves earlier than `ab-retreat:4` does (move 42 against 47). Once its own goal is sealed it nearly always wins (86–93%).
- **Short-game losses halved: no.**
  - Against `ab-trap:4` it lost 13 games under 30 moves, exactly as many as `ab-retreat:4` did.
  - Against `ab-retreat:4` it lost 4 of 60. In self-play `ab-retreat:4` lost 1 of 40, but there are too few short games here to compare.
  - Against `ab-trap:4` and `strong` it won almost no game in which no goal got sealed (1 of 29): those are the early tactical losses.

  The goal-access tiers do not help before a goal is sealed or a bottleneck forms. The opening plan (E4) does not stop the trap-aware attacks of the first 30 moves either.

**T4, sensitivity**: 40 games each against `ab-retreat:4`, seeds 1–40. The default was re-run on the same 40 seeds.

| S | G | target | won of 40 | time per move avg |
|---|---|---|---|---|
| 20 000 (default) | 2 000 (default) | 2 (default) | 32 (48 of 60 over seeds 1–60) | 495 ms |
| 10 000 | 2 000 | 2 | 32 | 495 ms |
| 20 000 | 1 000 | 2 | 32 | 495 ms |
| 20 000 | 4 000 | 2 | 32 | 496 ms |
| 10 000 | 1 000 | 2 | 32 | 493 ms |
| 10 000 | 4 000 | 2 | 32 | 496 ms |
| 20 000 | 2 000 | 3 | 32 | 449 ms |
| 10 000 | 2 000 | 3 | 32 | 449 ms |
| 20 000 | 1 000 | 3 | 32 | 450 ms |
| 20 000 | 4 000 | 3 | 32 | 450 ms |
| 10 000 | 1 000 | 3 | 32 | 449 ms |
| 10 000 | 4 000 | 3 | 32 | 449 ms |

- **S and G do not matter** in this range. At each target, every S/G variant played the default's games, with identical traces. The tiers are ordered by sign: any S above G above the opening term (at most a few hundred) gives the same choices.
- **Target 3** changed a few games (its own goal sealed first in 20 games instead of 18), but not the score. It was about 10% faster (449 ms against 495 ms).
- **The defaults stay.** No variant wins more clearly.

**T1, against A and B** (played on the merged branch, 2026-11-30, `cabal run bot-tune -- match ab-access:4 X --seeds 40`, seeds 1–40, the machine not shared with another battle test; noise ±3 games):

| match | `ab-access:4` won | time per move, `ab-access:4` avg / max | opponent avg / max | by game length (under 30 / 30–44 / 45+ moves), `ab-access:4`'s wins |
|---|---|---|---|---|
| vs `ab-phase:4` (best A, accepted) | 13 of 40 | 605 / 13 232 ms | 432 / 9 297 ms | 0 of 2 / 3 of 21 / 10 of 17 |
| vs `ab-retreat-safe:4` (best B, rejected) | **30 of 40** | 532 / 18 273 ms | 561 / 35 351 ms | 1 of 3 / 12 of 14 / 17 of 23 |

- `ab-phase:4` is clearly the stronger candidate: it wins the middle-length games (18 of 21), before a goal gets sealed, while `ab-access:4` holds its own only in long games (10 of 17).
- `ab-access:4` beats B as clearly as it beats `ab-retreat:4`, which matches B's 54 of 100 against `ab-retreat:4`.
- Both still join the catalogue: A and C are not compared for a place there (owner, Q3: nothing replaces anything). A promotion to a public level is a separate owner decision.

## The tournament (2026-11-30)

> The earlier studies, one table each, and this one: [`history.md`](../.ai/specs/research/2026-11-30-bot-tournament/history.md#the-tournament-2026-11-30).

The record, with the method, the CSV schema, the control run, the gate series and the raw game files: `.ai/specs/research/2026-11-30-bot-tournament/`. Spec: `.ai/specs/2026-11-30-tournament-and-search-access.md`.

A round robin of the strongest bots on fresh seeds (1001–1050), every opening played twice with colours swapped. 10×8, bots by their counts without the clock: `strong` and `search-access:200000` at 200 000 nodes, the alpha-beta bots at depth 4. Seeds 1001, 1008 and 1015 are degenerate (a goal in the first move) and dropped, leaving 1410 games. Elo: a Bradley-Terry fit on all games, half a win added each way per pair, `ab-guard:4` = 0, 95% bootstrap intervals over seeds.

| # | bot | Elo | 95% CI | score | time per move avg / p95 / max |
|---|---|---|---|---|---|
| 1 | `search-access:200000` | **+243** | +197 … +292 | 322/470 (69%) | 950 / 2213 / 27 737 ms |
| 2 | `ab-phase:4` | +181 | +140 … +226 | 276/470 (59%) | 338 / 1124 / 12 974 ms |
| 3 | `ab-access:4` | +138 | +98 … +177 | 242/470 (51%) | 458 / 1680 / 21 405 ms |
| 4 | `strong` | +107 | +67 … +150 | 218/470 (46%) | 841 / 1699 / 14 263 ms |
| 5 | `ab-trap:4` | +102 | +57 … +151 | 214/470 (46%) | 432 / 1440 / 35 305 ms |
| 6 | `ab-guard:4` | 0 | — | 138/470 (29%) | 208 / 875 / 19 407 ms |

χ² = 18.7 on 10 degrees of freedom, close to transitive; the one pair off by more than 2σ is `ab-phase:4` over `ab-access:4`, 65 of 94 against 53 expected. The full win matrix is in the record.

**Game length decides the style.** Score by length in complete moves (median 53, range 10–62):

| bot | < 30 | 30–44 | 45+ |
|---|---|---|---|
| `search-access:200000` | 20/45 (44%) | 43/88 (49%) | 259/337 (77%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 111/111 (100%) | 39/44 (89%) | 68/315 (22%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/101 (24%) | 7/49 (14%) | 107/320 (33%) |

`strong`'s search wins every short game; the goal-access and phase evaluations win the long ones. `search-access` keeps `ab-access`'s long-game strength and lifts its short games from 1% to 44%. A control run on seeds 2001–2020 confirmed it (+112 over `strong`), while its twin `search-phase:200000` gained nothing (+8); see the record.

### Reproducing it

From the committed CSVs (`bot-tune elo`, E24):

```
cabal run bot-tune -- elo .ai/specs/research/2026-11-30-bot-tournament/round1.csv .ai/specs/research/2026-11-30-bot-tournament/round2.csv
```

Replaying the games, or extending the round robin with a new bot (`bot-tune tournament`, E24; games already in the file are skipped):

```
cabal run bot-tune -- tournament round1.csv --first 1001 --seeds 50 strong ab-phase:4 ab-access:4 ab-trap:4 ab-guard:4
cabal run bot-tune -- tournament round2.csv --first 1001 --seeds 50 --with search-access:200000 search-access:200000 strong ab-phase:4 ab-access:4 ab-trap:4 ab-guard:4
```

The bots are deterministic at a fixed budget, so a replay gives the same games; only the times depend on the machine.

## E29: the learned evaluation (epics E29–E34)

> Spec: `.ai/specs/2026-12-01-learned-eval-bot.md`. The record: `.ai/specs/research/2026-12-learned-eval/`.
> The 15 features, what they measure, their cost and what the models did with them: [`learned-features.md`](learned-features.md).

Path A: the search of `strong` and `search-access` stays as it is, and only its leaf evaluation is learned. The model learns from self-play, starting from zero weights. The features, the level and self-play came with E29, training and the loop with E31. The run from zero weights (E32) reached about the level of `search-access` and stayed there. The final tournament (E33) measured its champion `it24` and the G3 model:

| bot | Elo by node count (`ab-guard:4` = 0) | Elo on the 1 s clock (`strong` = 0) |
|---|---|---|
| `search-learned-g3:200000` | +285 (+245 to +331) | +155 (+109 to +201) |
| `search-learned:200000` (`it24`, from zero) | +242 (+206 to +279) | +159 (+108 to +215) |
| `search-access` | +229 (+189 to +270) | +121 (+69 to +177) |
| `strong` | +109 (+69 to +151) | 0 |

- **The goal of the study is met (Q1):** the bot from zero is clearly above `strong`. It is about level with `search-access`; a lead over it is not shown.
- **Their weak spots:** `ab-trap:4` wins more games against both than its rating predicts (42 and 45 of 94), and `search-access` is still far better in games of 45 moves and more.
- **E34, the MLP** (spec addendum N1–N8, research record "E34: the final tournament"). Model file format 2 adds `layers`: a 19 → 64 → 1 ReLU network on the same features plus the seal state, added to the linear sets. Two variants were trained by self-play on the pod: (a) from zero and (b) from G3's weights. Both are about 105–115 Elo above G3, by node count and on the 1 s clock, with intervals that exclude zero. They are level with each other: (a) − (b) is −2 by node count and +11 on the clock, both inside the noise. They are in the classic group as `search-learned-mlp:200000` (a) and `search-learned-mlp-g3:200000` (b), compiled in by `learn/export.py` like G3.
- **On the clock** a late move could take much longer than 1 s (up to 77 s was seen; `search-access` had one of 38 s), because `Search.soFirst` below does not limit it there. Since #154 the hard cap of 10 s per move (`Bot.moveCapMs`, see "Budget" above) bounds it for every search level.

- **Features** (`PaperSoccer.Features`, F1). The vector has 15 features for the side to move, in a fixed order:
  - the nine E08 features of `Eval.features` (tempo becomes each set's bias);
  - goal access, from one `goalAccess 3` per goal: k and d for the own goal and for the goal attacked (d capped at 20, 0 when sealed);
  - `space`: the undrawn segments the ball can still reach (`Bitboard.freeSpace`, capped at 255);
  - `space_parity`: space mod 2.

  On 10×8 a fresh board has more than 255 reachable segments, so `space` stays at the cap through the opening. It only says something once the board fills up, which is where it is meant to work: when both goals are sealed.
- **Model** (`PaperSoccer.Learned`, M1–M3). The seal state (neither, own, attacked, both) picks one of four linear weight sets. The leaf score is `round (1000 · (b_s + w_s · x))`, clamped to ±100 000, so the search's win score (10⁶) keeps its meaning. The model file is JSON: `format` 1, `features`, `sets` and `training`. A file whose feature list differs from this build's is refused with the first difference. **Format 2** (E34, spec addendum N1–N6) adds `layers`: an MLP whose input is the 15 raw features and the seal state one hot (19 inputs), one or two hidden ReLU layers, one output. The logit is the linear part plus the network's output, so a network with an output layer of zeros plays exactly as its linear part. The forward pass is written by hand over unboxed vectors (compiled with `-O2`) and checked against the numpy reference `learn/mlp.py` on the fixtures in `test/fixtures/mlp-*`. A format 1 file with `layers`, or a format 2 file with wrong layer shapes, is refused with the reason.
- **Level** (`Bot.LearnedEval`, I1, I2). `search-learned:N` is the search at N nodes with the release model at its leaves, with move order by the old score as for every search level. The release model is compiled in (`PaperSoccer.Learned.Release`), so no file is needed. `python3 learn/export.py MODEL.json` writes that module. Since E33 it holds `it24`, the champion of the loop from zero weights (`learn/runs/linear/models/it24.json`). `search-learned:N@FILE` takes the model from a file; only `bot-tune` accepts it, the server's `parseLevel` does not. `search-learned:200000` is in the catalogue as an experiment (E33, I3); other budgets and the `@FILE` form are not. `search-learned-g3:N` plays the model of the sanity check G3 (`PaperSoccer.Learned.G3`, exported from `learn/runs/g3-sanity/models/it02.json`). Its `:200000` entered the catalogue as an experiment by the owner's decision of 2026-12-03, and moved to classic after the final tournament (G5, 2026-12-05).
- **The first iteration's limit** (`Search.soFirst`, E32). The first iteration of the deepening ignores the node budget, so that a move always comes back. Late in a game a position can have thousands of moves, and checking the threats after each of them took millions of nodes, up to minutes for one move at 10 000 nodes. For the learned bots only (`search-learned`, `search-learned-g3`), the leaves get the plain score without the threat check once the first iteration has spent 20 budgets. The price: in such a position the bot can miss that a move loses at once (10 of about 290 self-play games at 10 000 nodes). The other levels keep the search they were measured with. At 200 000 nodes the limit is 4 million nodes.
- **Self-play** (`bot-tune selfplay`, S1–S4). A game has three parts:
  1. the seeded opening of `playGameRecord`;
  2. R random complete moves (default 2), chosen by seed;
  3. the search at N nodes.

  Each position after the random moves gives one row with its seed, ply, side, seal state, the features and the result for the side to move (1, 0, or 0.5 when the game is cut off at 300 moves). A game decided in its first move is dropped. The rows go to a gzip CSV, one gzip member per game, written in seed order. An index next to it (`OUT.index.csv`) names the configuration (node budget, R, board, model hash) and lists every finished game with the file size after it. A resume with another configuration is refused. An interrupted run is cut back to the last indexed game and resumes, so it duplicates no row and gives the same bytes as an uninterrupted one. Seeds: training `100000 + 10000·i + j`, gates `500000 + 1000·i + j`. The control seeds 3001–3030 are never used for training, and `selfplay` refuses them.
- **Model files for measuring.** `bot-tune model OUT --weights zero|e08` writes zero weights or the fitted E08 weights mapped to the model: each weight divided by 1000 in every set, tempo as the bias, so it scores like `Eval.score`. `bot-tune leafcost` times the leaf evaluations (M2). `learn/load.py` loads self-play files with numpy (M3).

- **Training** (`learn/train.py`, T1, T2). One logistic regression per seal state on the rows of the last three iterations, with L2 on the standardised weights, in numpy. A tenth of the games, chosen by a hash of the seed, is held out for the log-loss. The same data gives the same model file. Rows with seeds outside 100000–499999 are refused, so control games cannot be trained on. Each fit adds a line to the run's `log.csv`.
- **The loop** (`learn/loop.sh`, L1–L5). `init learn/runs/NAME` makes a run, and `run learn/runs/NAME` works on it until it has to stop:
  1. the champion plays 5 000 self-play games at 10 000 nodes (G2);
  2. `train.py` fits a candidate;
  3. the gate: 50 fresh seeds, both colours, and 55% of the points makes the candidate the champion;
  4. after every second new champion, and at the end of `run`, a control match at 200 000 nodes on seeds 3001–3030 puts the champion on the Elo scale of the tournament. `search:200000` is `strong` by another name, so its games count as `strong`'s there. The config's `probes` (E47, #240; `ab-retreat:4` for runs made since) also play the champion on the same seeds and settings, into `control/NAME-probes.csv`, which the Elo fit never reads: `probes.csv` has each probe's score, and `control/NAME-probes-won.csv` the games it won with their length and where the ball was at the end (`bot-tune endings` replays them). A run without the key plays none. `it08`'s reference: `ab-retreat:4` scores 8 of 60 (`.ai/specs/research/2026-12-13-ab-retreat-probe/`).

  Once a control match has put a champion below an older one, the gates also play the champion's predecessor, and a candidate that scores below 50% against it is not promoted. `set learn/runs/NAME --nodes N` (or `--games`, `--random`) changes the settings from the next iteration on; `config.json` keeps the change with its iteration.

  It stops after three control matches in a row without a gain, after iteration 39, or when `--hours` is used up. A gain is an Elo above the 95% interval of the last champion that gained. The same command resumes an interrupted run. Models, settings, logs and match files go into git; the raw rows do not, and are played again when missing.
- **Machines** (L5, D5). `learn/machines.json` lists hosts and cores. Self-play is cut into chunks of 25 seeds that any core of any machine takes, so the data does not depend on the list. Another prodesk is one more line there.
- **Pods** (R1–R5). `learn/pod-block.sh HOURS --block NAME --type cpu3c-16-32 --job SCRIPT --out DIR` runs one job on a RunPod pod and always ends the pod. It runs on prodesk1 as `claude-admin`, the only holder of the API key. `learn/runpod-hours.csv` is the ledger: a block that would pass 30 h is refused before anything starts. `learn/build-static.sh` builds the binary for the pods, and `python3 learn/test_pod_block.py` tests the script against a fake RunPod. On a pod, run one `+RTS -N1 -A64m` process per vCPU with the seeds split between them (measured in block R0). `learn/pod-loop.sh HOURS BLOCK RUN` runs the whole loop in such a block and brings the run back.
- **Tests of the Python and shell side**, not in CI (Q3): `python3 learn/test_loop.py`, `learn/test_export.py` and `learn/test_pod_block.py`.

```
cabal run bot-tune -- model zero.json
cabal run bot-tune -- selfplay it0.csv.gz --model zero.json --nodes 2000 --first 100000 --seeds 500 +RTS -N3
cabal run bot-tune -- match search-learned:200000@model.json search:200000 --first 3001 --seeds 30
python3 learn/load.py it0.csv.gz
learn/loop.sh init learn/runs/linear && learn/loop.sh run learn/runs/linear --iterations 1
learn/build-static.sh /tmp/bot-tune && BOT_TUNE=/tmp/bot-tune learn/pod-loop.sh 2 R2 learn/runs/linear   # as claude-admin, costs money
```

## The opening book of level 5 (E50-S02)

> Brief: `.ai/specs/briefs/2026-12-15-opening-book.md` (step 2), issue #268. Module `PaperSoccer.Book`.

**What it is.** A file that maps a position to the move of `search-learned-mlp` (it08) at a much larger node budget (8 000 000 for the real book, 16× level 5's ≈ 500 000). The server reads it with `--book FILE`; in a position of the book level 5 (the public `search-learned-mlp`, nothing else: no other level, no catalogue bot of creator mode) plays the book's move at once; everywhere else it plays exactly as before (`Server.bookThinker`). A missing, unreadable or corrupt file, or a book of another level, logs a warning and level 5 plays without it; a loaded one logs its entry count and the file's sha256. The wire format is unchanged.

**The key** is the position's Zobrist hash (`Bitboard.hash`: ball, drawn segments, side to move) on the book's board size. It is **not** canonicalised by the left-right mirror: the search is not mirror-symmetric (moves are generated and tied in direction order), so the mirror image of an entry is not always the move the deep search plays in the mirrored position, and the book's promise (every entry is the deep search's move in that position) would break for half of it. The mirror would halve the build. A lookup plays an entry only if it is a complete legal move in the position (`Book.legalMove`), so a hash collision cannot play an illegal move.

**The file** (format 1, text, sorted by hash): a header `paper-soccer-book 1`, `level`, `nodes`, `size`, `count`, then one `HASH MOVE` line per entry (16 hex digits; the passes as direction digits, `0` = N … `7` = NW) and a last line `checksum` with the FNV-1a 64 of everything before it. `Book.parseBook` returns `Left` on any difference (a changed byte, a cut file, a wrong count, entries out of order).

**Coverage.** Level 5's first 10 own moves, both seats, from the empty board: layer j is level 5's own move j, plies 2j − 2 (first seat) and 2j − 1 (second seat), ply = complete moves from the empty board. Opponent replies expanded:
- every complete move of the first 2 plies (`--exhaustive 2`: every position after 0, 1 or 2 complete moves is in the book, so the 2-move random starts of a tournament are covered; 1 + 8 + 56 positions);
- the replies of levels 1–5 by their counts (`ab2`, `ab4`, `ab-retreat4`, `search-access`, `search-learned-mlp:500000`; `--replies` changes the list) under ±15% node jitter (`--jitter`), 3 jitter seeds per level and position (`--jitter-seeds`; the reply seeds are 31001…, the jitter draw is seeded by the position's hash and the reply seed, the alpha-beta levels take the reply seed as their tie-break seed);
- the replies people played, from the server's game records (`--humans FILE`, `--min-human N`).
Each position of a positions file carries its **weight**: the chance of reaching it from a start of the exhaustive plies when every opponent reply is drawn from the build's bot replies (each level and seed alike), summed over the ways of reaching it. `--min-weight P` stops following lines under P (people's replies are always followed); the default 0 cuts nothing.

**The build** (`bot-tune`, layered: the positions of own move j depend on level 5's book moves at j − 1):

```
# people's games, on prodesk1 as claude-admin (the extract never leaves prodesk1 or the job hosts)
bot-tune book-humans ~/e50-book/humans.txt ~/ps/data/entries
# layer 1 and 2 need no book; from layer 3 on, --prev is layer j-1 and --book holds its entries
bot-tune book-frontier L1.pos --layer 1
bot-tune book-entries E1.csv L1.pos --nodes 8000000 [--range A-B]     # the shardable job, one line range per host
bot-tune book-pack book.txt E1*.csv
bot-tune book-frontier L2.pos --layer 2 --humans humans.txt
bot-tune book-entries E2.csv L2.pos --nodes 8000000 --range 1-500 ...
bot-tune book-pack book.txt E1*.csv E2*.csv
bot-tune book-frontier L3.pos --layer 3 --prev L2.pos --book book.txt --humans humans.txt
...                                                                    # up to --layer 10
bot-tune book-verify book.txt L*.pos --count 50 --draw 31001          # acceptance 1: sampled entries searched again
bot-tune book-coverage book.txt FILE.csv --who search-learned-mlp:500000 --empty [--random R] [--jitter J] --humans humans.txt
paper-soccer-server --book book.txt
```

- `book-frontier` writes one position per line, `ply,hash,sources,humans,weight,moves` (sources `x` every move, `b` bot reply, `h` people's reply; the complete moves from the empty board, each as direction digits), no header, so `--range` and `split -l` cut it by lines. It searches the opponents' replies on every core; `--sample N --draw S` expands only N drawn positions per ply and prints the estimate for the whole ply (for planning). It refuses a layer whose previous layer has positions missing from the book.
- `book-entries` searches each position of the line range by `search-learned-mlp:N` (`--with` another search level's base id), a fresh table each and by node count only, so a shard gives byte-identical output on any host and can be re-run. Each line is `hash,move,ply,score,depth,nodes` under a header `# book-entries LEVEL NODES SIZE`.
- `book-pack` checks that every entries file has the same header and that a position in two files has the same move, writes the book through a temporary file, reads it back and prints its sha256.
- `book-verify` re-searches a sample of the book's positions (from the positions files) at the book's budget and fails on any move that differs.
- `book-coverage` prints, per own move 1–10, the share of positions that hit the book: in the games of `--who` in a tournament file (replayed with the file's `--empty`/`--random`/`--jitter`, as `agree` does), and in people's games (against level 5, and the bot's positions against every level).
- **The tournament player** `SEARCH+book:FILE` (also after `+open:K:N1`, e.g. `search-learned-mlp:500000+book:book.txt`): in a book position the book's move, otherwise SEARCH as today. It plays the jittered game of `tournament` (with `--empty`, `--jitter`). On the clock (E50-S03, the timed guard match): `tournament --timed --empty [--random R] search-learned-mlp+book:FILE search-learned-mlp` plays every move by `Bot.chooseMoveTimed`, the book side through `Server.bookThinker`, exactly as the server with `--book`; it takes no `--jitter` and no `+open`.
