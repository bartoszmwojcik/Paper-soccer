# Stronger bot levels

Extends: `docs/engine.md` — section "Bot (R11)" (the existing levels stay; stronger ones are added on top)

## 📝 TLDR

The owner beats every bot level today (`ab2`, `ab4`, `mcts`). They win mostly by trapping it: the bot walks into a position where it gets stuck, or where every way out hands the ball over near its own goal. This spec adds two stronger levels on top: `strong` (1 s per move) and `master` (5 s per move, plus an exact endgame solver). Both use a new budget-bounded alpha-beta search without the static beam, a full move generator, and an evaluation that sees traps and mobility, with weights tuned in bot-vs-bot play. A measurement harness comes first, so "stronger" is a number and not a feeling. It also decides whether `mcts` moves up to 10 000 iterations. The think-time answers Q03 for the new levels.

## 📝 Problem Statement

Evidence: the owner beats all three levels in casual play, mostly with traps. In the 20-game seeded series (`test/BotSpec.hs`), `mcts` beats `ab4` only 11–9, a sign that the levels are close to each other and none is strong. Reading `src/PaperSoccer/Bot.hs` shows why more depth or iterations alone would not help:

1. **The evaluation cannot see traps.** `evaluate` scores only ball progress and a pull towards the centre. It ignores how many ways out the ball has, whether the replies all land near the mover's goal, line density around each goal (dense lines give bounces, so chains), and whose turn it is. A trap looks fine by ball progress, so this evaluation rates it highly.
2. **The static beam prunes with that evaluation.** Alpha-beta keeps the 12 best moves by `evaluate` per node (`beamWidth`), MCTS keeps 10 (`mctsWidth`). The way out of a trap is often a move that steps back, and it is cut before it is searched. More depth searches the wrong subtree more carefully.
3. **Move generation is capped.** `moveBudget = 1500` expanded positions, after which open branches are finished greedily. Late in a game both the bot's escapes and the opponent's trap moves can fall outside the list.
4. **The MCTS playouts are greedy pass by pass** (70% "most ground gained"). In a game of forced bounce lines this is a poor stand-in for a position's value.
5. **The bot uses little of its time.** 0.1–0.4 s per move, no transposition table, positions keyed by a tuple compared in a `Set` (`B.stateKey`).

## 📝 Decisions (owner, 2026-11-28)

| Question | Answer |
|---|---|
| One spec or three? | One spec, phases ship on their own. |
| Think time | `master` 5 s, `strong` 1 s. Answers Q03 for these levels; the existing levels keep their count bounds. |
| Determinism | Time on the server, node budgets in tests. The search takes a budget, `Time ms` or `Nodes n`. With `Nodes n` the same position and seed give the same answer, as today. |
| Levels | Keep `ab2`, `ab4`, `mcts`. Add `strong` and `master` on top. Measure `mcts` at 10 000 iterations and adopt it if it is clearly stronger and stays below `strong` (measured in phase 0, decided in phase 1). |
| Trap games | The owner's last game (`.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`) is the first source of cases in the tactical suite. The rest comes from bot-vs-bot games in which the loser got stuck or conceded right after its move. |

## 📝 Proposed Solution

**Search (new module `PaperSoccer.Search`).** Negamax with principal-variation search over complete moves, deepened one move at a time.
- Each iteration is pure. The server runs the lazy list of iteration results under `System.Timeout` and keeps the last completed iteration. Tests read the result at a fixed node budget instead. The bot stays free of IO, like the engines.
- A **Zobrist hash** is kept incrementally in the bitboard position (new `pHash` field: ball, drawn segments, side to move). It replaces the `stateKey` tuple in the move generator's de-duplication.
- A **transposition table** (`Data.HashMap` or `IntMap` keyed by the hash, rebuilt for each search) holds depth, bound and best move.
- **Move ordering:** table move, then a move that scores, then killer moves, then static score.
- **No fixed beam.** Every move is searched at least at reduced depth (late-move reductions), and a move that beats alpha is searched again at full depth.
- **Full move generator.** A depth-first search over passes on bitboards with no 1500 cap. It stops as soon as any chain reaches the opponent's goal (that move wins, nothing else matters). A safety cap stays, far above anything seen in play (for example 200 000 expanded positions), and is logged when hit.
- **Threat check at leaves.** When the side to move at a leaf has a scoring complete move, the leaf is scored as a win for it. When it has no complete move that avoids being stuck, the leaf is scored as a loss (R07). This is the part that sees traps the search did not reach.

**Evaluation (`PaperSoccer.Eval`).** A linear sum of features from the view of the side to move:
- progress (today's term);
- **ball mobility:** free directions at the ball's point;
- **reply quality:** over the free end points the side to move can reach in one complete move, the best and the average distance to its own goal (a bounded flood fill on bitboards);
- **stuck risk:** how few complete moves the side to move has, and whether all of them end in its own half;
- **goal-area density:** drawn segments and touched points around each goal mouth (density near your own goal gives the opponent bounces);
- **tempo:** the side to move gets a fixed bonus.

The weights are constants in `PaperSoccer.Eval`, set by an offline tuning tool (a new cabal executable `bot-tune`, not shipped with the server). It plays bot-vs-bot games from seeded openings and fits the weights with a simple tuner (Texel-style logistic fit on game results, or coordinate search on match results).

**Endgame solver (`master` only).** When the number of complete moves at the root is small, the search first tries an exact proof: alpha-beta to the end of the game with a node cap, asking "does the side to move win by force, or lose by force?". A proven result is played at once (the fastest win, or the slowest loss). Otherwise the normal search runs in the remaining budget. "Dense" is measured by the length of the drawn-segment list and the root move count. Thresholds are set in phase 3 from measurement.

**Alternatives considered.**
- *Deeper `ab` or more MCTS iterations only*: rejected, for the reasons in the Problem Statement. More `mcts` iterations are still measured as a cheap win for the middle of the ladder.
- *MCTS with a better playout*: the playout would need the same evaluation. Alpha-beta sees forced lines better, and traps are forced lines.
- *Policy/value network (AlphaZero style)*: the highest ceiling, but it needs a training pipeline and model inference in Haskell. Revisit only if phases 1–3 fall short.

## 📝 Delta

### Capability: bot-levels

ADDED
- **R11a Strong level.** The server offers a level `strong` that searches with the new search for up to 1 s per move.
  - WHEN a game starts with `level: "strong"` and the human ends a move THEN the response carries the bot's complete move, computed within about 1 s plus move generation overhead.
- **R11b Master level.** The server offers a level `master` that searches for up to 5 s per move and uses the endgame solver.
  - WHEN the side to move can force a goal and the solver proves it THEN `master` plays the winning line without using its full budget.
- **R11c Trap awareness.** The new levels avoid moves after which the opponent has a complete move that scores or leaves the bot stuck, whenever another move avoids both within the threat check's horizon. Measured as a pass rate on the tactical suite, not as an absolute guarantee: a search with limited depth cannot promise it.
  - WHEN `strong` runs at its test node budget on the tactical suite THEN it plays the safe move in at least 90% of the cases.
  - WHEN `master` runs at its test node budget THEN it passes every case.
- **R11d The bot's thinking does not block other games.** While the bot thinks in one game, requests for other games are answered at once.
  - WHEN game A's bot is thinking under `master` AND a request arrives for game B THEN B is answered without waiting for A.

MODIFIED
- **R11 Bot levels, ordered weakest first.** The order becomes `ab2`, `ab4`, `mcts`, `strong`, `master`. Each neighbouring pair is still checked by a seeded series in `test/BotSpec.hs`, with the new levels at node budgets. `master`'s test budget is 5× `strong`'s, plus the solver.
  - Frozen by: `test/BotSpec.hs` "seeded series on 10x8: each level beats the one below it" (existing series, kept green before the change).
- **Level descriptor on the wire.** A new `algorithm` value, `"search"`, with `timeMs` instead of `depth`/`iterations` (see API Contracts). The JSON of `ab2` and `ab4` is unchanged. `mcts` changes only if the step for it adopts 10 000 iterations, and then only its `iterations` value.
  - Frozen by: `test/ApiSpec.hs` config test.

## 📝 Architecture

- `PaperSoccer.Bitboard`: adds `pHash` (Zobrist), updated in `pass`/`passUnchecked`. The keys are fixed constants generated from a seed, so hashing stays deterministic. No rule logic changes. The agreement suite (R10) is untouched, because it compares the rule state and not the hash. A property test checks that the incremental hash equals the hash computed from scratch.
- `PaperSoccer.Bot`: keeps `completeMoves`, `ab2`, `ab4` and `mcts`. `Level`'s algorithm gains `Search SearchConfig`, which holds the time limit, a node budget and whether the solver is on. Pure `chooseMove` always uses the node budget, so tests and `BotSpec`'s loops over `levels` stay deterministic. A new `chooseMoveTimed :: Level -> Int -> Position -> IO (Maybe Move)` applies the time limit. The node budget is then only a ceiling.
- `PaperSoccer.Search`, `PaperSoccer.Eval`, `PaperSoccer.Ladder` (round robin and case mining, shared by tests and the tool): new, pure.
- **`PaperSoccer.Api`/`Server`, a structural change.** Today `Api.botTurn` is pure and calls `chooseMove`. `Server.withGame` runs it inside `modifyMVar` on the store of *all* games. A 5 s search there would stall every game on the server. The change:
  - `Api` splits the human's pass (pure, under the lock) from the bot's move: a pure function takes the bot's chosen move and applies it.
  - `Server` releases the store lock while the bot thinks. It holds a per-game lock instead (an `MVar` per game record, or a "bot thinking" mark that answers a second request on the same game with `409 not-your-turn`).
  - The bot's move runs through `chooseMoveTimed` and is applied back under the lock.
  - `ApiSpec` keeps calling the pure path with node budgets, so it stays deterministic.
- `bot-tune` (new executable, a thin command-line wrapper around `PaperSoccer.Ladder`) and `test/TacticsSpec.hs` (new module in the existing test suite).
- Dependencies: the transposition table uses `Data.IntMap.Strict` keyed by the 64-bit hash (containers, already a dependency). No new package.
- `web/strings.js`: a level hint for `"search"` ("alpha-beta, up to 5 s"). While a request is out, the client shows the human's last pass and the "bot thinking" indicator (`web/app.js` already has the indicator; check that it shows while the request is pending, not only once the response arrives).

## 📝 API Contracts

`GET /api/v1/config`, new entries in `levels` (additive; the existing three are unchanged):

```json
{"id": "strong", "rank": 4, "algorithm": "search", "timeMs": 1000},
{"id": "master", "rank": 5, "algorithm": "search", "timeMs": 5000}
```

A new `algorithm` enum value counts as a contract change under `BACKWARD_COMPATIBILITY.md`. Pre-release this is allowed, stated in the PR body, with `docs/api.md`, `test/ApiSpec.hs` and `web/` changed together. If `mcts` moves to 10 000 iterations, only its `iterations` value changes.

## 📝 Edge Cases & Failure Scenarios

- **The first iteration does not finish in time** (a huge move list late in a game): the server still waits for depth 1, which always completes, and depth 1 ends with the threat check. The response is late but correct. Log any move over 2× budget.
- **The safety cap of the move generator is hit:** branches still open are finished greedily as today, and the event is logged. The tactical suite includes the longest chains seen in bot games, so this cap is tested.
- **Timeout kills an iteration mid-way:** results come only from completed iterations, and the table is discarded with the search.
- **Machine speed:** `Time` budgets give weaker play on a slower server, but the same wait. Strength numbers in `docs/engine.md` are stated per node budget and per machine.
- **The bot is stuck at the root:** `Nothing`, as today (R07).
- **Memory:** the transposition table is capped by entry count (for example 2^20 entries, roughly 100 MB at worst). The oldest or shallowest entries are replaced.

## 📝 Risks & Impact Review

- **CI time.** `cabal test all` takes about a minute. The new series must use small node budgets. The long ladder (every level against every other, many games) is a separate, opt-in run (`cabal run bot-tune -- ladder`), not part of the gate.
- **Ordering test flakiness.** The seeded series is deterministic, but the `strong`-vs-`master` margin at small test budgets may be slim, like `mcts`-vs-`ab4` today. Mitigation: 40 games for the new pairs, and a required margin stated in the test.
- **Tuning overfit.** Weights fitted against our own bots may exploit their quirks. Mitigation: check against the tactical suite and the owner's games, not only the match score.
- **Contract.** One additive enum value pre-release; no migration.
- **Rollback.** Remove the two levels from `levels`. Nothing is persisted.

## 📝 Decisions in play

- R11 / D09 (bot levels): extended with two levels, not superseded. Owner approval: the 2026-11-28 answers above.
- Q03 (think time): answered for `strong` and `master`. The product brief should record it in a later docs change (owner).
- A02 (strong levels answer in acceptable time): tested by phase 1 timing.

## 📋 Phasing

1. **Phase 0 — measurement.** Tactical suite, ladder, and the MCTS-10 000 measurement. Ships on its own (tests and the tool only).
2. **Phase 1 — search and `strong`.** Zobrist, the new search, the full move generator, the threat check, the bot taken out of the global lock, and the `strong` level with today's evaluation; then the MCTS-10 000 decision. Ships the first new level.
3. **Phase 2 — evaluation.** New features and tuned weights; both new levels gain.
4. **Phase 3 — solver and `master`.** Ships the top level.

## 📋 Implementation Plan

### Phase 0 — measurement
1. The owner's last game is saved at `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json` (the API's Game JSON: 10×8, the human second against `mcts`, won by a goal after 51 moves, 158 passes). Copy its pass list to `test/fixtures/owner-trap-1.txt`. Turn the positions before the bot's losing moves into the first `TacticsSpec` cases: the position as a pass list, plus the set of safe moves. Test: the spec runs and reports a pass rate per level. For the old levels it records the rate and does not assert it.
2. `PaperSoccer.Ladder` mines bot-vs-bot games for positions where the mover lost within one move by being stuck or conceding. It keeps a case only when an exhaustive search under a node cap (for example 10^7) proves that exactly the listed moves are safe. Cases where the cap is hit are dropped. Commit about 30 cases. Test: each committed case re-verifies under the cap.
3. `PaperSoccer.Ladder` round robin, with `bot-tune ladder` as its command line: node budgets, alternating colours, seeded openings, a win matrix and Elo estimates. Test: a small ladder in `BotSpec` gives the same matrix twice.
4. Measure `mcts` at 3000 against 10 000 iterations: 40 games, and the time per move. Record the result; the decision comes in Phase 1 step 7, once `strong` exists to compare against. Test: none beyond the ladder (a measurement step).

### Phase 1 — search and `strong`
1. Characterize: run `BotSpec` and `ApiSpec` green before the change (frozen behaviour of the existing levels and level JSON).
2. Zobrist hash in `Bitboard` (`pHash`, incremental). Test: a property test that the incremental hash equals the from-scratch hash over random games, on both sizes; the agreement suite stays green.
3. Full move generator (`Search.moves`) keyed by hash, stopping early on a scoring chain, with the safety cap. Test: on random positions it yields the same set of end positions as `completeMoves` where that one hits no cap, and a superset where it does.
4. Negamax PVS with iterative deepening, transposition table, ordering, late-move reductions, threat check, and a `Nodes` budget. Test: on positions with a forced win in 1 and 2 moves it finds the win; with depth fixed and no reductions it gives the same values as a plain minimax over the same moves.
5. `chooseMoveTimed` with `System.Timeout`, and the `strong` level (1000 ms, plus a node budget used in tests). Test: `strong` beats `mcts` in the seeded series; the time per move is within the budget plus 20% on 10×8 (logged in `docs/engine.md`).
6. Take the bot's thinking out of the global store lock (`Api` split plus a per-game lock in `Server`, see Architecture). Test: an `ApiSpec` case where two games run concurrently and the second answers while the first's bot is still thinking (R11d); the existing `ApiSpec` cases stay green.
7. Decide on `mcts` at 10 000 iterations. Adopt it if it beats 3000 in at least 26 of 40 games, still loses the series to `strong`, and stays under 1 s per move on 10×8. If adopted, update `levels`, `docs/engine.md` and the `ApiSpec` config test. Test: the ordering series stays green.
8. Wire: level JSON for `"search"`, `docs/api.md`, `ApiSpec`, the `web/strings.js` hint, and the thinking indicator while the request is out. Test: the `ApiSpec` config test; `node web/check.mjs`. Manual: a browser check of a game against `strong` (QA, `needs-qa`).

### Phase 2 — evaluation
1. `PaperSoccer.Eval` with the features above, weights at hand-picked starting values; `strong` switches to it. Test: unit tests per feature on hand-built positions (a ball with one free direction scores lower mobility, and so on); `strong` with the new evaluation beats `strong` with the old one in the ladder.
2. `bot-tune fit`: self-play data and weight fitting; commit the fitted constants. Test: the fitted weights beat the hand-picked ones in a 40-game series, and the tactical suite pass rate does not drop.
3. Update the strength and timing numbers in `docs/engine.md`.

### Phase 3 — solver and `master`
1. The exact endgame proof with a node cap, and a measured density threshold. Test: on endgame positions with a known result (mined in phase 0) the solver proves it; with the cap hit it returns "unknown", never a wrong proof.
2. The `master` level (`Time 5000`, solver on). Test: `master` beats `strong` in the seeded series at node budgets; it passes the whole tactical suite; the time per move stays within 5 s plus 20%.
3. Wire and docs: level JSON, `docs/api.md`, `docs/engine.md` (levels, bounds, measured strength, Q03 answered for these levels), `web` hint. Test: the full gate (`cabal build all`, `cabal test all`, `node web/check.mjs`).
