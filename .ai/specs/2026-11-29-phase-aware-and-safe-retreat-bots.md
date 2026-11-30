# Two retreat follow-ups: a phase-aware evaluation (A) and a retreat bot that does not walk into traps at home (B)

Extends: `.ai/specs/2026-11-28-retreat-evaluation-experiment.md` (the retreat evaluation, the guard, `ab-retreat4`)
Evidence: the evaluation analysis of 2026-11-29 (cockpit artifact `analiza-ewaluacji.md`, harness patch `experiment-harness-v2.patch`)
Status: requirements, with the owner's decisions recorded below (2026-11-29). Implemented (E17–E19): `ab-phase:4` accepted into the catalogue, `ab-retreat-safe` rejected (`docs/engine.md`).

## 📝 TLDR

The analysis of 2026-11-29 found two things about `ab-retreat4`. First, it wins through a game plan, not a static truth: it fills its own half early, so in the late game the free points, where a move can stop, are in the opponent's half. Second, it has one clear weakness: it loses almost every short game (under 30 complete moves) through own goals, getting stuck and two-move traps next to its own goal, which the guard does not cover. Two new **offline** alpha-beta levels test one fix each:

- **A — `ab-phase:D`**: a phase-aware (tapered) evaluation. Retreat on an open board, progress once the board fills up.
- **B — `ab-retreat-safe:D`**: `ab-retreat` plus a stuck-trap filter, at the root and wherever the ball is near the mover's own goal.

Both must prove themselves against a fixed panel of opponents, not only against their twin, because results between close variants were strongly non-transitive.

## 📝 Problem Statement

Measured on 10×8, depth 4, guard on in every variant:

- A static position term only works as a proxy. Against a guard-only bot (`zero-g`), retreat wins 64/100 and progress 27/60, at depth 2, 3 and 4 alike. In `zero-g` self-play nothing predicts the result before move ~20, while from move ~30 the split of free points between the halves does (AUC 0.83 at moves 30–40, 0.96 at 40–50). So the right sign of the ball-position term depends on the phase.
- `tapT` (progress × (segments − T)/T) beat pure retreat 46/60 (T = 100) and 50/60 (T = 140), but lost to `strong` 11/40 and 14/40, against 17/40 for `ab-retreat:4`. It exploits retreat more than it gains strength.
- Retreat's results by game length: under 30 moves 0–9 against progress, 0–8 against `ab4`, 2–18 against the trap-aware evaluation; 45 moves or more 31–0, 30–1 and 27–4. Its losses are own goals, getting stuck and positions with no safe move next to its own goal. The guard covers only "the opponent scores in its next move" (spec Q3 left getting stuck out).
- The strongest single evaluation feature is the number of reachable end points of the side to move (41/60 against `zero-g`). Penalties for having fewer than three, and for having all of them in the own half, also help.

## 📝 Requirements

### Common to A and B

- R1. Alpha-beta over complete moves, the beam (12) and the move generator of `ab-retreat`, and **the guard on**.
- R2. Offline first: ad hoc ids in `Ladder.parseLevel` only (`ab-phase:D`, `ab-retreat-safe:D`). `Bot.levels`, the wire format and the UI stay unchanged. Promotion is a separate owner decision, after the battle test (as for `ab-retreat4`, issue #60).
- R3. Pure and deterministic: the same position and seed give the same move.
- R4. `ab2`, `ab4`, `mcts` and `ab-retreat4` play exactly as today. The pinned-moves tests stay green.

### A — `ab-phase:D` (phase-aware evaluation)

- A1. Phase `φ = segments drawn / S`, clamped to 0..1. The ball-position weight runs linearly from **−100 × progress at φ = 0** (retreat) to **+100 × progress at φ = 1** (progress), crossing zero at `T = S/2` segments.
- A2. `T` is a named constant chosen by the battle test from {100, 120, 140} (about move 30, 35 and 40 on 10×8). Default until measured: 120.
- A3. Optional "escape" terms, switched by the variant: −100 × max(0, 3 − reachable end points) and −300 × (all reachable end points in the own half), both for the side to move (`Eval.fFewReplies`, `Eval.fAllOwnHalf`).
- A4. No other feature. The rest of the analysis showed noise (mobility, centre, own-goal density) or harm (density near the goal attacked).

### B — `ab-retreat-safe:D` (retreat that does not walk into traps at home)

- B1. The `ab-retreat` evaluation (−100 × progress) and guard, unchanged.
- B2. A **stuck-trap filter**: drop a move after which the opponent has a reply that leaves every move of ours losing at once (stuck or an own goal, R07). This is the second half of `strong`'s root trap filter (`Search.safeRootMoves`); the first half (a scoring reply) is the guard. When no move survives, keep them all (as `safeFilter` does).
- B3. Where it applies: at the root always; inside the tree at every node, for either side, where the ball is within **r rows** of the mover's own goal line. `r` is chosen by the battle test from {0 (root only), 3}. Default until measured: 3.
- B4. Caps: 300 000 expanded positions per root check, 20 000 per in-tree check. A capped check counts as "not a trap", and the count of capped checks is reported by `bot-tune match` as the guard's count is.
- B5. Cheap proof first: `Bitboard.noStuckReply` rules most positions out without move generation.

## 📝 Battle test (acceptance)

- T1. **Panel**, 10×8, `bot-tune match … --seeds N`, colours alternating, four seeded opening passes: `ab-retreat:4`, `mcts`, the trap-aware evaluation at depth 4 with the guard (offline id), and `strong` (200 000 nodes).
- T2. **Screening**: 40 games per pair (60 against `ab-retreat:4`) for every candidate (A with T ∈ {100, 120 + escape}, B with r ∈ {root only, 3}). **Decision**: the best candidate of each kind re-measured at 100 games against `ab-retreat:4` and 40 more against `strong`.
- T3. A candidate is **accepted** when all of these hold:
  - it beats `ab-retreat:4` in more than 55 of 100 games;
  - against `strong` and against `mcts` it does at least as well as `ab-retreat:4` did in the same series (no worse by more than the noise, ±10 points at 100 games);
  - its time per move averages at most 0.5 s in `bot-tune match` on the 4-core machine. On the server it runs under the same 2 s bound with a depth-2 fallback as `ab-retreat4`.
- T4. **B only**: in 40 traced games against the trap-aware bot, its losses in games under 30 moves fall by at least half (today 18 of 20 short games lost at depth 4).
- T5. The results, including the failed candidates, go into `docs/engine.md` under the retreat section, with the noise stated.

## 📝 Decisions (owner, 2026-11-29)

- Q1. **A and B are not combined** for now. A combination is considered only on strong evidence that it is a good solution.
- Q2. **Depth is a separate track.** Depth 5 is evaluated on its own; a better evaluation and more depth may later make a stronger bot, after the depth-5 results. First measurement (2026-11-29): `ab-retreat:5` vs `ab-retreat:4` 21 of 40; against the trap-aware bot 18 of 40, with short games still 0–14. Depth 5 costs about 5× the time per move and does not fix the short-game losses.
- Q3. **Nothing replaces anything.** Players get 3–5 distinct public levels; the owner, as creator, plays every bot by its documented id. That is a separate spec: `.ai/specs/2026-11-29-creator-mode-bot-catalogue.md`. A and B, once accepted, join the catalogue as `ab-phase:D` and `ab-retreat-safe:D`.

## 📋 Implementation outline (after confirmation)

1. Export `Search.stuckTrap` (a single-position version of the root filter's trap check) and add a `cTrap` field to `Bot.Classic` (0 off, −1 root only, r > 0 near the own goal).
2. Add the phase-aware evaluation next to `retreat` in `Bot`, with tests: its sign at 0 and at `2T` segments, zero at `T`, ±`winScore` on ended positions.
3. Add the two constructors and the `parseLevel` cases; tests for parsing, determinism, and "never plays a stuck-trap move when a safe one exists" on a fixed position.
4. Run the battle test (T1–T4) and record it (T5).

A prototype of both, as temporary `x:` level ids, exists in the analysis harness patch and is under measurement now.
