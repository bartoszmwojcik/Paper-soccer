# Experiment: the retreat evaluation (closer to the own goal is better, but never concede)

Extends: `.ai/specs/2026-11-28-stronger-bot-level.md` — the measurement harness of phase 0 (`PaperSoccer.Ladder`, `bot-tune`), reused as is
Extends: `docs/engine.md` — section "Bot (R11)" (the public levels stay unchanged)

## 📝 TLDR

The owner wants to test a counter-intuitive static evaluation that is as simple as the old one (`Bot.evaluate`), but with the sign of progress flipped. The closer the ball ends to the bot's **own** goal, the better the move. One hard guard applies: the bot never plays a move after which the opponent has a complete move that scores. Today every alpha-beta and MCTS level uses the progress evaluation. This spec adds the retreat evaluation and the guard as two **experimental, offline-only** levels: `ab-retreat:4` (alpha-beta, depth 4) and `mcts-retreat:5000` (MCTS, 5000 iterations). They live in `bot-tune` and the ladder, not in the server's level list. The result is a measured answer: how they play against `ab4`, `mcts`, `mcts:5000` and the tactical suite.

## 📝 Problem Statement

The idea is new, so there is no evidence for or against it yet. The repository does hold two hints that "move forward" is not the whole story:

- **The fitted weights drop progress.** Self-play fitting put the progress weight at −3, against 100 hand-picked (`Eval.fittedWeights`). The best reachable end point (`replyBest`) carries the signal instead, and the side to move gets a strong *penalty* (tempo −953). Where the ball stands matters much less than the old evaluation assumes (`docs/engine.md`, "The evaluation (E08)").
- **Weak levels lose to traps, not to slow progress** (`.ai/specs/2026-11-28-stronger-bot-level.md`, Problem Statement). The progress beam cuts the step-back moves that escape a trap.

**Hypothesis (owner's).** A bot that keeps the ball near its own goal, but never lets the opponent score at once, makes the opponent start every move deep in its attacking zone, where the lines are dense. That might force bounces and traps in the bot's favour. The agent's prediction is weaker play than `ab4`: the side to move near its own goal also risks an own goal or getting stuck, and a dense own goal area gives the opponent bounce chains (`Eval.hs` header). Either result is useful: it measures how much of the old levels' strength comes from the progress term.

**Why it is worth doing.** It is cheap (a sign flip, a filter, two ad hoc level ids). It needs no contract change and no new dependency, and it reuses the measurement harness that already exists.

## 📝 Resolved assumptions (autonomous defaults)

| # | Question | Default | Why |
|---|---|---|---|
| Q1 | Public levels (server, UI) or offline only? | **Reopened and answered (owner, 2026-11-29, issue #60): promote `ab-retreat:4`** as the public level `ab-retreat4`, rank 4, between `mcts` and `strong`, with a 2 s server time bound (depth-2 fallback). `mcts-retreat` stays offline. Evidence and the gate margin: `docs/engine.md`, "Promotion: `ab-retreat4`". Originally: **Offline only**: ad hoc ids in `Ladder.parseLevel`, used by `bot-tune` and the tests. Not in `Bot.levels`. | No wire-format change (`BACKWARD_COMPATIBILITY.md`). It also does not break the ordering test, which requires each level to beat the one below it. Promoting a level later is a separate decision, made once its strength is known. |
| Q2 | The exact formula | `retreat pl p = − 100 · progress`, with the progress sign flipped and **no pull to the middle** (owner, 2026-11-28). On 10×8, progress is `l − 2y` for the player attacking the top goal, so the score runs from −1000 at the goal attacked to +1000 at the own goal line, and every point in a row scores the same. Wins and losses stay ±`winScore`. | The owner judges the middle term (at most 32 points against 200 per row) irrelevant. Two things now differ from `ab4`/`mcts`, the sign and the dropped term. The term is small, so the sign dominates. If the result is surprising, an `ab-retreat` run with the middle term put back separates the two. |
| Q3 | What "cannot concede" means | After our complete move, the opponent has **no complete move that ends in our goal**. An own goal is already a loss in both algorithms. Getting stuck (R07) is **not** guarded. | This is what was asked for ("nie można stracić bramki"). Stuck positions are still scored as losses by alpha-beta within its depth. |
| Q4 | When every move concedes | Keep all moves and play the best by the evaluation, the same rule `searchMoves` already uses for losing moves. | The bot always answers (R07: `Nothing` only when the game is over). |
| Q5 | Where the guard applies | At **every** node of both searches, for both sides, before the beam (alpha-beta, 12) and before the expansion width (MCTS, 10). The alpha-beta leaf also gets a one-ply threat check: when the side to move at a leaf has a scoring move, the leaf scores `±(winScore − (ply + 1))` for that side. | The retreat order puts the most dangerous moves first. A guard after the beam would leave a beam full of conceding moves and cut the safe ones. At even depth every leaf has the root to move, so the guard at the ply above already covers the opponent's threats. The leaf check matters for the other case: `retreat` scores a ball near the opponent's goal low, and without the check a leaf where we can score at once would look bad. At odd depth it also covers the opponent's threats. |
| Q6 | MCTS: where the retreat evaluation enters | All three places where `evaluate` enters today: expansion order, the playout's 70% greedy pass (`retreat me`), and the playout's cut-off score (`retreat First` in place of `evaluate First`). The guard applies only at the tree's expansions. The playouts go pass by pass and are **not** guarded, so the playouts may concede. An ablation with the old playouts is deferred. | This is "MCTS with this evaluation" in full. A guard per playout move would cost a move generation per pass, too much for 5000 playouts. An ablation is a follow-up only if the result is surprising. |
| Q7 | Strength assertions in the test gate | **None.** Tests check the evaluation, the guard and determinism. Strength is recorded in `docs/engine.md` from `bot-tune` runs. | Experimental levels must not make the gate flaky or slower. CI already takes about 9 minutes. |
| Q8 | Move generator for the guard | The cheap `Bitboard.goalMaybeReachable` test first. When it does not rule a goal out, a new `Search.scoresWithin :: Int -> Position -> Maybe Bool` runs `movesUntil` (it stops at the first scoring chain) with its own cap of **20 000** expanded positions. `Nothing` (capped) counts as "does not concede" and is counted. The bot's own moves still come from `Bot.completeMoves` (capped at 1500). | The flood fill over-approximates, so without a scoring chain the generation could otherwise run to `safetyCap` (200 000) for every candidate. A cap more than 10× above `moveBudget` rarely misses a score, and when it does the count shows it. |

## 📝 Proposed Solution

1. **Evaluation.** Add `retreat :: Player -> B.Position -> Int` next to `evaluate` in `PaperSoccer.Bot`. It equals `evaluate` on ended positions, and otherwise is `− 100 · progress`, the same progress term as `evaluate` with its sign flipped and without the middle term (Q2). Progress is antisymmetric between the players, so unlike `evaluate`, `retreat` is zero-sum (`retreat First p == − retreat Second p`). The search does not rely on this: `alphaBeta` scores every node from the root player's view (minimax, not negamax), and the MCTS cut-off reads only `retreat First`. Without the middle term, ties between the points of one row are common. Alpha-beta breaks them at the root by the seed, as today, and the beam keeps the generator's order among equal scores (a stable sort). The beam and expansion order use the mover's own `retreat`, so both sides are modelled as retreaters.
2. **The guard.** Add `concedes :: B.Position -> Bool`, true when the position comes after a complete move and the player to move there can score: `goalMaybeReachable q && Search.scoresWithin guardCap q == Just True` (Q8). It is false for ended positions. A candidate filter keeps the moves that do not concede and falls back to all moves when none survives.
3. **Alpha-beta.** Parameterise the alpha-beta code by a small record, `Classic { cEval :: Player -> Position -> Int, cGuard :: Bool }`. `searchMoves` orders by `cEval`. When `cGuard` holds, it filters lazily: it walks the ordered list and keeps the first 12 safe moves. The cost is one guard check per move walked. That is at least 12, and at worst one per complete move when few or none are safe. The retreat order puts conceding moves first, so the bad case is common near the own goal. The leaf (`depth == 0`) applies the one-ply threat check when `cGuard` holds. `ab2`/`ab4` use `Classic evaluate False`, which is exactly today's behaviour.
4. **MCTS.** The same record parameterises `expand` (order, guard, width 10) and `playout` (greedy pass and cut-off score).
5. **Levels.** Two new `Algorithm` constructors, `AlphaBetaRetreat Int` and `MctsRetreat Int`. The existing constructors and their tests stay untouched. `Ladder.parseLevel` accepts `ab-retreat:D` and `mcts-retreat:N`. `Bot.levels` is unchanged.

**Alternatives considered.**
- **A `Weights` set for the trap-aware `Eval` with progress negated, used by `strong`.** Rejected for this experiment. That evaluation does not lean on progress (weight −3), so flipping it tests nothing, and it is not "as simple as the first one".
- **The guard at the root only.** Rejected: see Q5. The beam would be full of conceding moves at every inner node.
- **Expose the levels in the UI.** Deferred: see Q1.

## 📝 Architecture

- `PaperSoccer.Bot` (pure): `retreat`, `concedes`, the `Classic` record, the two constructors, and the threading of `Classic` through `searchMoves`, `alphaBeta`, `chooseAlphaBeta`, `expand`, `playout` and `chooseMcts`. It imports `PaperSoccer.Search` for `moves`/`genWins`, which `Bot` already imports qualified as `S`.
- `PaperSoccer.Search`: `scoresWithin` (Q8), a thin export over `movesUntil` with a cap argument.
- Pattern matches over `Algorithm` must gain the new arms: `Bot.chooseMove` (the one that matters), `Api.algo`, and the `Algorithm` cases in `test/BotSpec.hs`. The cabal file has `-Wall` without `-Werror`, so a missing arm is only a warning. Check the build log for `-Wincomplete-patterns`.
- `PaperSoccer.Api`: add cases to `algo` that encode the new constructors as `"alpha-beta"`/`"mcts"` with an extra `"evaluation": "retreat"`. They never reach the wire, because they are not in `levels`. `ApiSpec`'s config test stays green unchanged.
- `PaperSoccer.Ladder`: two `parseLevel` cases and a doc-comment line.
- `bot-tune`: nothing new; `match`, `ladder` and `tactics` take the new ids.
- No change to either engine, so the agreement suite (R10) is untouched. No new dependency.

## 📝 Edge Cases & Failure Scenarios

- **Every move concedes:** the bot plays the best by `retreat` among all of them (Q4), so the result is a goal against it. This is a real outcome, recorded by the ladder.
- **The guard's generation hits `Search.safetyCap`:** a capped generation without a win counts as "does not concede". It may miss a score, as the trap filter does (`docs/engine.md`), and it shows up as a lost game, never as a crash.
- **Cost:** the guard adds one capped generation (Q8) per move walked, at least 12 per alpha-beta node and 10 per MCTS expansion, and up to one per complete move. `ab-retreat:4` may be several times slower than `ab4`. It is an offline level, so there is no time bound, but `bot-tune` reports milliseconds per move and the docs record them. If a 20-game match takes over about 10 minutes on the 4-core machine, record that and lower the series length. Do not change the algorithm for it.
- **Determinism:** the guard is pure, and ties are still broken by the seed. The same position and seed give the same move.
- **The opponent at the root has a forced score whatever we do:** handled as Q4. The tactical suite measures how often it happens.

## 📝 Risks & Impact Review

- **No contract or schema impact.** Public levels, `docs/api.md` and the `web/` code are unchanged. Rollback: remove the constructors and the `parseLevel` cases. Nothing is persisted.
- **Risk to existing levels:** threading `Classic` through the shared alpha-beta and MCTS code could change `ab2`/`ab4`/`mcts` by accident. Mitigation: a characterization test first (Implementation Plan, step 1.1) pins their chosen moves on fixed positions and seeds. The existing seeded series in `test/BotSpec.hs` must stay green with the same game counts.
- **Interpretation risk:** at depth 4 every leaf has the bot to move, so `retreat` rewards *starting* our next move near our own goal, not handing the ball over there. Record this next to the results. It may explain a weak showing better than "retreating is bad".

## 📝 Decisions in play

- R11 (bot levels, ordered weakest first): not touched. The experimental ids are outside `levels`.
- D04 (pure engines, readable reference): not touched. The bot stays pure.

## 📋 Phasing

1. **Phase 1 — the retreat evaluation, the guard and `ab-retreat`.** Ships `ab-retreat:D` in `bot-tune`.
2. **Phase 2 — `mcts-retreat`.** Ships `mcts-retreat:N`.
3. **Phase 3 — measurement.** Results recorded in `docs/engine.md`.

Each phase leaves the gate green and the public levels unchanged.

## 📋 Implementation Plan

### Phase 1 — evaluation, guard, alpha-beta

1. **Characterization test** (`test/BotSpec.hs`): for 5 fixed positions (pass lists on 10×8, including one late and dense one) and seed 1, pin the moves `ab2`, `ab4` and `mcts` choose today. It must pass before any other change.
2. **`retreat`** in `Bot.hs`, exported. Tests:
   - it is ±`winScore` on ended positions;
   - on open positions it is zero-sum, `retreat First p == − retreat Second p` (property over random openings);
   - it does not depend on the column: two open positions with the ball in the same row score the same (unit);
   - on an open position with the ball one row from the mover's own goal line it scores 800 on 10×8, and at the centre 0 (unit).
3. **`concedes` and the safe filter**, exported. Tests:
   - a fixed position where one candidate move leaves the opponent a scoring chain and another does not: the filter drops the first and keeps the second;
   - a position where every move concedes: the filter keeps all of them;
   - a property: on random positions with at least one safe move, no move the filter keeps lets the opponent score. Check it with the independent exhaustive generator in `PaperSoccer.Ladder`, not with `Search.moves`, which the guard is built on.
   - `scoresWithin` with a tiny cap returns `Nothing` on a position whose only score needs a long chain.
4. **`Classic` threaded through alpha-beta**, with the lazy guard before the beam and the leaf threat check. `ab2`/`ab4` use `Classic evaluate False`. The step-1 test and the existing series must pass unchanged.
5. **`AlphaBetaRetreat`**, the `Api.algo` case, and `parseLevel "ab-retreat:D"`. Tests:
   - parsing (positive, and `ab-retreat:x` negative);
   - on step 3's position `chooseMove` at `ab-retreat:4` never picks the conceding move;
   - determinism: the same seed gives the same move.

### Phase 2 — MCTS

1. **`Classic` threaded through `expand` and `playout`.** `mcts` keeps `Classic evaluate False`; the step-1.1 test stays green.
2. **`MctsRetreat`**, the `Api.algo` case, and `parseLevel "mcts-retreat:N"`. Tests: parsing, the no-concede case from step 1.5 at `mcts-retreat:500`, determinism.

### Phase 3 — measurement (no code change)

1. Run on the 4-core machine, 10×8, and record wins and milliseconds per move (`match` prints the time per move), plus how many guard checks hit the cap:
   - `bot-tune match ab-retreat:4 ab4 --seeds 20`
   - `bot-tune match mcts-retreat:5000 mcts:5000 --seeds 20`
   - `bot-tune match mcts-retreat:5000 mcts --seeds 20`
   - `bot-tune match ab-retreat:4 ab2 --seeds 20`
   - `bot-tune tactics test/fixtures/tactics.txt ab-retreat:4 mcts-retreat:5000 ab4 mcts:5000`
2. Add a short "Retreat evaluation (experiment)" section to `docs/engine.md`: the formula, the guard, the numbers, and the leaf-parity note from Risks.
   - If a retreat level beats its progress twin, file a follow-up issue on promoting it, with Q1 reopened.
   - Otherwise record the result and close the experiment.
