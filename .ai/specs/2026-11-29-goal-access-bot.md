# Candidate C: a goal-access evaluation (`ab-access`): sealed goals, bottlenecks, and a retreat opening two passes from the own goal

Extends: `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md` (the battle test, the candidates A and B)
Evidence: the goal-access analysis of 2026-11-29 (cockpit artifact `dostep-do-bramek.md`, harness patch `experiment-harness-v4.patch`, command `bot-tune conn`)
Status: requirements from the owner's idea and decisions (2026-11-29). Implemented (E20–E22); `ab-access:4` accepted into the catalogue (`docs/engine.md`).

## 📝 TLDR

Every undrawn segment is an edge of a graph, and the ball's whole future is one trail in it. Edges only disappear, so a goal that the ball can no longer reach by any path is **sealed for good**: nobody can score there again, own goals included.

In the measured games the side whose own goal got sealed won 95–97% of the time, and `ab-retreat4` wins precisely by sealing its own goal. Candidate C evaluates this directly, in three tiers:
1. a sealed goal (±S);
2. otherwise a bottleneck: two or fewer edge-disjoint paths to one goal while the other goal is wide open (±G);
3. otherwise an opening plan: the retreat evaluation changed so that the ball stays **two passes** from the own goal.

It is an offline level, `ab-access:D`, judged by the same battle test as A and B.

## 📝 Problem Statement

Measured on 10×8 (`bot-tune conn`; 100 `zero-g` self-play games, 60 retreat vs trap-aware, 60 retreat self-play):

- **A sealed goal nearly decides the game.**
  - One goal got sealed in 61 of 100 and 40 of 60 games, mostly at moves 20–50.
  - The side whose own goal was sealed won 58 of 61 and 38 of 40 of those games.
  - With only the own goal sealed, the side to move wins 97% and 95% of positions; with only the attacked goal sealed, 3% and 5%.
- **Retreat wins by sealing its own goal.**
  - It won 30 of the 32 games in which its goal was sealed first.
  - When no goal got sealed, it lost 17 of 20; these are its short-game losses.
  - Retreat does this blindly. It does not know when its goal is sealed, and it risks own goals and getting stuck before that happens.
- **With neither goal sealed, only bottlenecks matter** (positions with 60 or more segments). The side to move wins:

  | own k \ attacked k | ≤ 2 | ≥ 3 |
  |---|---|---|
  | **≤ 2** | 44–53% | **71–72%** |
  | **≥ 3** | **29–34%** | 51% |

  When both k ≥ 3, their difference carries no information (44–59%).
- **The opening carries no signal.** Before move ~20 every goal-access feature has AUC ≈ 0.5, because both goals are wide open. The evaluation needs a plan for that phase.

## 📝 Definitions

- **Graph.** The nodes are the grid points and the goal points. The edges are the undrawn segments the geometry allows (`Bitboard` geometry mask minus the used segments). Passes along a side or into a goal from outside the goal line are never edges.
- **Degree of freedom** of a node: its number of edges.
- **Passability.** A path passing through a node uses two of its edges, so a node of degree d can be passed ⌊d/2⌋ times:

  | degree | 0–1 | 2–3 | 4–5 | 6–7 | 8 |
  |---|---|---|---|---|---|
  | passes | 0 | 1 | 2 | 3 | 4 |

  The ball's node needs only an exit and a goal point only an entry.
- **k(goal)**: the number of edge-disjoint paths from the ball to any point of that goal, capped at 3. It equals the size of the smallest edge cut (Menger), and it respects passability by construction. The cut always lies between the ball and the goal.
- **Sealed**: k = 0. **Bottleneck**: 1 ≤ k ≤ 2. **Wide**: k ≥ 3.
- **dOwn**: the shortest path, in passes along edges, from the ball to the own goal (∞ when sealed).

## 📝 Requirements

### Primitives (`PaperSoccer.Bitboard`, pure)

- P1. `goalSealed :: Position -> Goal -> Bool`: one breadth-first search over the graph from the ball, on 128-bit sets.
- P2. `goalPaths :: Int -> Position -> Goal -> Int`: k capped at the argument, by at most `cap` augmenting-path searches on bitboards.
- P3. `goalDistance :: Position -> Goal -> Maybe Int`: dOwn (`Nothing` when sealed).
- P4. **Cost target**: P1 under 5 µs and P2 with cap 3 under 20 µs per call on the 4-core machine (a micro-benchmark in `bot-tune`).
- P5. **Correctness.** Tests against an independent reference built on the readable engine's segment set, on random openings and on positions from bot games. They cover the goal mouth (posts, the middle point, passes along the goal line, D13) and degree-1 dead ends.

### The evaluation (`PaperSoccer.Bot`, side to move, alpha-beta leaves and move order)

Tiers, first match wins:

- E1. **Own goal sealed, attacked goal open: +S. Attacked goal sealed, own goal open: −S.** S defaults to 20 000. That is below `winScore`: a sealed side can still get stuck (3–5% of the measured cases).
- E2. **Both goals sealed: −S/2 for the side to move**, a provisional value (0 of 6 positions won). Only getting stuck can end the game now; when the endgame solver is available to the level, it is tried first.
- E3. **Neither sealed: own goal bottleneck and attacked goal wide: +G. Attacked goal bottleneck and own goal wide: −G.** Any other combination scores 0. G defaults to 2 000.
- E4. **The opening plan**, only when E1–E3 give 0. Retreat modified to stay two passes from the own goal: **−100 × |dOwn − 2|**. dOwn is the shortest pass distance along undrawn segments, so the term rewards a ball two passes from the own goal and penalises both going farther and coming closer. The target distance is a named constant (default 2).
- E5. **Wins and losses** stay ±`winScore`.
- E6. **The no-concede guard is on** at every node, as in `ab-retreat`.

### Search

- R1. Alpha-beta over complete moves, beam 12, the guard, the move generator of `ab-retreat`. Depth 4 for the battle test.
- R2. **Move order** uses the same evaluation. A child where the own goal is sealed is ordered first; a child that seals the attacked goal is ordered last.
- R3. **A sealed goal stays sealed.** Once a goal is sealed at a node, the search does not recompute it in the subtree (it passes a flag down).
- R4. **Offline first**: the ad hoc id `ab-access:D` in `Ladder.parseLevel` only. `Bot.levels`, the API and the UI are unchanged; once creator mode exists, an accepted C joins the catalogue as `ab-access:4`.
- R5. Pure and deterministic. The existing levels play exactly as today.

## 📝 Battle test (acceptance)

- T1. Panel and screening as in the A/B spec (T1–T2): `ab-retreat:4` (60 games), `mcts`, `ab-trap:4` (or the analysis' trap-aware bot), `strong` (40 each). Add the best A and the best B, 40 games each.
- T2. Accepted under the A/B spec's T3:
  - more than 55 of 100 games against `ab-retreat:4`;
  - not worse than `ab-retreat:4` against `strong` and `mcts`;
  - at most 0.5 s per move on average.
- T3. **Mechanism check**, 40 traced games each against `ab-retreat:4` and the trap-aware bot:
  - its own goal is sealed first more often than the opponent's;
  - its short-game losses (under 30 moves) fall by at least half against `ab-retreat:4`'s against the same opponent.
- T4. **Sensitivity**: S ∈ {10 000, 20 000}, G ∈ {1 000, 2 000, 4 000} and the target distance ∈ {2, 3}, screened at 40 games against `ab-retreat:4`. The default stays unless another value wins clearly.
- T5. Results, failed variants included, are recorded in `docs/engine.md` with their noise.

## 📝 Decisions (owner, 2026-11-29)

- **The idea.** Degrees of freedom, goal reachability, sealed goals scored very high and very low, and bottlenecks (the owner).
- **With neither goal sealed, only bottlenecks count.** The k difference between two wide goals is noise in the data.
- **The bottleneck lies between the ball and the goal; degree 1 means no passage**, as degree 0 does.
- **The opening is retreat modified to keep the ball two passes from the own goal.**
- **C is a candidate of its own.** It is not combined with A or B (consistent with the A/B decision).

## 📝 Open questions

- Q1 (non-blocking). The reading of "two passes from the goal" is the pass distance dOwn along undrawn segments: on an empty board, the row next to the goal line in front of the goal mouth. If the owner meant rows from the goal line, E4 uses rows instead; the constant stays.
- Q2 (non-blocking). Should E3 also count k ≤ 2 on both sides as a separate class once there is enough data? Today 14–19 positions per cell.

## 📝 Risks

- **Speed.** A `Map`-based prototype was far too slow (4 games did not finish in 20 minutes). The bitboard primitives and the cost targets P4 are a precondition, and the level must stay within T2's time bound.
- **A sealed side can still get stuck.** S stays below `winScore`, and the guard plus the search depth handle the tactics.
- **Correlation is not causation.** Sealed goals were measured in bots that do not aim for them. A bot that aims for them may meet opponents that defend against them. The battle test, not the analysis, decides.

## 📋 Phasing

1. **Primitives** P1–P5, with the reference tests and the micro-benchmark.
2. **`ab-access:D`**: evaluation E1–E6, search R1–R5, parse and determinism tests, and a fixed position where it prefers the move that seals its own goal.
3. **Battle test** T1–T5, recorded in `docs/engine.md`. An accepted C joins the catalogue.
