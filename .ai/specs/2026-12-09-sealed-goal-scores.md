# Sealed goals as near-final scores: a fixed band for one sealed goal, a parity verdict when both are sealed

Extends: `.ai/specs/2026-12-01-learned-eval-bot.md` (the learned evaluation, its seal states and the E34 MLP), `.ai/specs/2026-11-29-goal-access-bot.md` (sealed goals, `ab-access`)
Evidence: the review of game `dcb86e9b967461cf` (2026-12-08, `search-learned-mlp`, papersoccer.byst.re) and a parity check on the 188 stored bot matches on prodesk1 (2026-12-09); harness in `claude-admin@prodesk1:~/ps-analysis` (not in the repo)
Status: draft from the owner's idea (2026-12-09). Owner questions open (Q1–Q4). Backlog ids to be filed (next free epic after E38).

## 📝 TLDR

A goal is the highest reward and the highest penalty. The owner's idea is to score the states that follow from sealed goals almost as strongly, instead of leaving them to the learned evaluation:

1. **A goal:** ± the win score (unchanged).
2. **Our own goal sealed, the attacked one open:** a reward a little below a goal.
3. **The attacked goal sealed, our own one open:** the same penalty.
4. **Both goals sealed:** a reward or a penalty decided by the **parity of the fresh points** left in the ball's region. At the root, an exact proof by the endgame solver comes first.

Inside each band the learned evaluation still orders positions, but only as a tie-breaker that cannot leave the band.

The parity has to count **points, not segments**. The model's current `space_parity` feature counts segments, and that is the wrong quantity. It predicted 20 of 30 solved positions. Point parity predicted all 30.

## 📝 Problem Statement

**The game.** In game `dcb86e9b967461cf` level 5 (`search-learned-mlp`, v0.2.0) lost by getting stuck (R07).

| Bot move | Position after the move | What the search said | Exact result (solver) |
|---|---|---|---|
| 27 | Both goals sealed by this move (they were 5 and 7 passes away). 35 free segments, **3 fresh points**, human to move. | 3rd iteration +530; the 4th (past the 1 s limit) switched to another move at −100 | Lost: the human wins in 2 own moves |
| 29 | 2 fresh points, bot to move | 1st iteration **+569**; the 2nd (1.6 s, too late) found the loss | Lost: every move loses |
| 31 | 0 fresh points | −999999 | Forced: all 7,878 moves end stuck |

The bot had the information "no goal is reachable". The model gets the seal state as input. It did not have "this region loses for the side to move". The search could not see it either:
- The loss was 5 plies deep (bot 27, human 28, bot 29, human 30, bot 31 stuck), and the bot reached depth 3 in 1 s.
- The root trap filter (`safeRootMoves`) catches only traps that close within one reply. It even passes, without checking, every move after which no goal is reachable and no reply can leave us stuck.
- The learned evaluation scored a position with **one** fresh point left and the opponent to move as +569 for us. By the parity argument below, that position is a plain loss.

**Why the model misses it.**
- Both-sealed positions are rare in self-play. In the 188 stored matches only 36 move starts were both-sealed. A goal ends most games first.
- The parity the model can see is `space_parity`, the parity of the free **segments**. On solved positions it is barely better than a coin.

**The data on one sealed goal** (goal-access spec, 2026-11-29): with only our own goal sealed the side to move won 95–97% of positions; with only the attacked goal sealed it won 3–5%. The owner's bands 2 and 3 match that.

## 📝 Definitions

- **Sealed goal:** no path of undrawn segments leads from the ball to it (`B.goalSealed`). Segments only disappear, so it stays sealed. Nobody can score there, own goals included.
- **Region:** the field points the ball can reach over undrawn segments, goals excluded (the flood fill of `B.freeSpace`).
- **Fresh point:** a field point of the region that no segment touches and that is not on the side line, so a pass that lands there ends the move.
- **F:** the number of fresh points in the region.

**The parity argument.** A move ends exactly when the ball lands on a fresh point: bounces happen only on touched points. So every completed move uses up exactly one fresh point. When both goals are sealed the game can only end by a side being stuck (R07). That is a side to move that cannot reach any fresh point.
- If the play uses every fresh point, the side to move makes moves 1, 3, 5, … and with **F odd** it makes the last one, so the opponent is stuck.
- F = 0: the side to move is stuck now.
- F = 1: it takes the point and wins.

The argument is **not exact** for F ≥ 2. A move can cut a fresh point off, so that no remaining trail reaches it, and that flips the parity. A player with the wrong parity will try to do exactly that. So the rule is a heuristic and has to be measured (M1).

## 📝 Evidence so far (2026-12-09)

These are the both-sealed move starts in the 188 stored bot matches (prodesk1 `~/ps/data/entries`) plus game `dcb86e9b967461cf`, checked with `S.solve` at 3,000,000 nodes:

| Predictor: "the side to move wins when … is odd" | Correct on solved positions |
|---|---|
| free segments (`B.freeSpace`, today's `space_parity`) | 20 of 30 |
| fresh points F | **30 of 30** (8 of 8 with F ≥ 2) |

- 6 positions (F = 5–9) were not solved within the cap.
- In the game: F = 3, 2, 1, 0 after bot moves 27 and 28–30 gave W, L, W, L for the side to move, all as predicted.
- The sample is small and its F ≥ 2 part is tiny. It shows that the parity is worth measuring, not that it is safe to adopt.

## 📝 Design

### Scores (S)

- **S1.** The bands sit between the evaluation and the mate scores. With `winScore` = 1,000,000 and `isMate` above 990,000:
  - goal or stuck: ±(1,000,000 − ply), unchanged;
  - both sealed, a proof (exact): ±(1,000,000 − ply), as a mate;
  - both sealed, by parity: **±B2**;
  - one goal sealed: **±B1**;
  - otherwise: the learned evaluation, as today.

  Proposed values: B2 = 900,000 and B1 = 800,000, both below the `isMate` threshold, so deepening does not stop on them (Q1).
- **S2. Tie-break inside a band:** band ± clamp(eval, −50,000, 50,000). Here eval is the learned score for the same side. The bot still prefers the better of two "own goal sealed" positions, for example the one with less stuck risk, and the clamp keeps the bands apart.
- **S3. Signs, for the player `pl` the score is for:**
  - only `pl`'s own goal sealed: +B1;
  - only the goal `pl` attacks sealed: −B1;
  - both sealed: +B2 when F is odd and `pl` is to move, or F is even and the opponent is to move; −B2 otherwise;
  - F = 0 with `pl` to move is a stuck loss and the engine's ending already covers it.
- **S4.** F is computed in `Bitboard` (`freshPoints`), with the same flood fill as `freeSpace`. It is one more breadth-first search on 128-bit sets.

### The root (R)

- **R1.** For a root move whose position has both goals sealed, run `S.solve` before the search, with a cap (Q2: proposed 10% of the move's time in total, at most 2,000,000 nodes per move).
  - A proven loss is dropped from the searched moves while any other move is left.
  - A proven win is played at once.
  - It complements `safeRootMoves`: it catches the trap of move 27, which closes 4 plies later.
  - The game's position after move 27 took about 1.4 M nodes to prove; positions later in the region take far fewer.
- **R2.** The level already has the general solver (`scSolver`, `denseEnough`), switched off for level 5. R1 is narrower and cheaper. Turning `scSolver` on is not part of this spec.

### Where it plugs in (I)

- **I1.** A wrapper evaluator: S1–S3 around `learnedEval`, as a new `SearchEval` variant. The level id is `search-learned-mlp-seal` (Q3), first in the classic group with a node-count twin `…:200000` for the tournament harness.
- **I2.** No retraining at first. The learned weights for the sealed states stay and serve only as the tie-break. If M1 fails, see M1's fallback.

## 📝 Measurement and gates (M)

- **M1. The parity check:**
  - **Data:** at least 2,000 both-sealed positions with F ≥ 2, collected from self-play of level 5. Use the `SelfPlay` module at 10,000 nodes per move and record every both-sealed move start. No RunPod needed: prodesk1, a few hours.
  - **Solving:** each position with `S.solve` at 3 M nodes.
  - **Report:** agreement of point parity and of segment parity by F (2–3, 4–6, 7+), and the share left unsolved.
  - **Gate:** point parity agrees on at least 95% of the solved positions with F ≥ 2 (Q4).
  - **Fallback when it fails:** drop the parity band and keep R1 only, plus a follow-up to replace `space_parity` with F's parity in the features and retrain.
- **M2. One sealed goal:** re-measure the 95–97% / 3–5% figures on the same self-play. The bands assume it is still that lopsided for the MLP bot.
- **M3. The match:**
  - `search-learned-mlp-seal:200000` against `search-learned-mlp:200000`: 400 games with openings, seeds 2001+.
  - Then 200 games at 1 s per move.
  - **Gate:** at least 55% in both, and no loss of more than 2 points against `search-access` and `strong` in a 200-game control match each.
- **M4. A regression test:** the position of game `dcb86e9b967461cf` before move 27 (61 passes). The new level must not play a move after which the solver proves a loss when another move exists.

## 📝 Acceptance

- `B.freshPoints` with unit tests on hand-made regions: F = 0, 1, 2; points on the side line; points cut off by drawn segments.
- The evaluator wrapper with tests for the bands, the signs and the clamp, from both players' view.
- R1 with tests: a proven loss is dropped while an alternative exists; when every move is a proven loss the level still plays a move; the cap is respected.
- M1–M3 results in `docs/engine.md`, with the decision recorded there. Level 5 changes only if M3 passes and the owner agrees.
- M4 passes.

## 📝 Risks

- **The parity is a heuristic.** A wrong ±B2 is worse than a wrong small evaluation, because the search trusts it like a near-mate. M1 gates it, and R1 still proves what it can at the root.
- **The bands flatten the learned nuance inside sealed states.** The clamp of S2 keeps the ordering, but the scale matters: ±50,000 is about 50 times the typical evaluation.
- **Cost.** F is cheap. R1 can be costly in large both-sealed regions, which is why it is capped and counts against the move's time.
- **Training mismatch.** The model was trained without the bands. Positions just before a seal are scored by the model, and right after a seal by the bands, so the bot may now rush into or away from seals more than before. M3 measures the net effect.

## 📝 Questions for the owner

- **Q1.** Band values: B2 = 900,000 (both sealed, parity) above B1 = 800,000 (one sealed)? The reasoning: in both-sealed positions the game is short and the parity has so far been right 30 of 30 times, against 95–97% for one sealed goal. Or the other way round?
- **Q2.** The R1 budget: 10% of the move's time and at most 2 M nodes per root move?
- **Q3.** A new level id (`search-learned-mlp-seal`) that replaces level 5 only after M3, or a change of level 5 in place behind the gates?
- **Q4.** The M1 gate: 95% agreement on F ≥ 2, or stricter?

## 📋 Phasing

1. `freshPoints` and the M1/M2 measurement (an offline `bot-tune` subcommand). Decide on the parity band.
2. The evaluator wrapper and R1 as an offline level.
3. M3 and M4. If they pass, the owner decides on level 5 and the catalogue.
