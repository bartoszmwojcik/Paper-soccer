# The learned evaluation: research record

Spec: `.ai/specs/2026-12-01-learned-eval-bot.md` (backlog epics E29–E34, #127–#132). Tools: `docs/engine.md`, "E29: the learned evaluation".

**The study in short**

- **The question (Q1).** Can a bot that starts from zero and learns only from its own games reach the level of `strong`, or even pass `search-access`, the best bot before this study?
- **Primary goal: met.** The champion of the loop, `it24`, is 133 Elo above `strong` by node count (95% interval +99 to +169) and 159 above it on the 1 s clock (+106 to +212).
- **Stretch goal: not shown.** `it24` came out ahead of `search-access` both ways, by 13 Elo (−24 to +54) and by 38 (−13 to +88), but both intervals include zero.
- **A by-product is the strongest bot by node count.** The G3 model, trained once on games of the hand-made E08 weights, is 57 Elo above `search-access` (+15 to +99). On the clock its lead is 34 (−11 to +81). It did not start from zero, so it does not answer Q1.
- **Cost:** 10.65 of the 30 pod-hours, about $5. The final tournament ran on prodesk1 and used none.

| part | section |
|---|---|
| the measurement on prodesk1 and the pods (E30) | [prodesk1](#measurement-on-prodesk1-e30-s01-2026-12-01), [block R0](#pod-block-r0-e30-s02-136-2026-12-02) |
| the sanity check (E31) | [G3](#the-sanity-check-g3-e31-s03-139-2026-12-02) |
| every iteration and the control Elo curve (E32) | [the linear loop](#the-linear-loop-from-zero-weights-e32-s01-140-2026-12-03) |
| the final tournament and the answer to Q1 (E33) | [final tournament](#the-final-tournament-e33-s01-141-2026-12-04) |
| a stricter gate: `mlp-a` replayed, one run from zero, the decision (#199) | [#199](#199-a-stricter-gate-spec-addendum-g1g6-x1x3-2026-12-11) |

## Measurement on prodesk1 (E30-S01, 2026-12-01)

**Setup**

- Machine: prodesk1, 4 cores, Ubuntu 24.04, GHC 9.10.1 `-O1`.
- Self-play ran on 3 cores (`+RTS -N3`), as Q7 asks, while the app kept serving on port 8090.
- Board 10×8, R = 2 random complete moves.
- Seeds 900001 and up. They lie outside the training (100000+), gate (500000+) and control (3001–3030) ranges, so no later series reuses them.
- Two models:
  - `zero`: every weight 0, the loop's start (S4);
  - `e08`: the fitted E08 weights mapped to the model with `bot-tune model --weights e08`, so it scores like `strong`'s evaluation.
- The script is `learn/measure.sh`; its raw output is in [`measurement/`](measurement/).

```
learn/measure.sh OUTDIR
```

### M1: games per hour (3 cores)

| model | 2 000 nodes | 10 000 nodes | 50 000 nodes |
|---|---|---|---|
| `zero` | 14 263 (300 games) | 5 744 (150) | 1 312 (60) |
| `e08` | 11 616 (300) | 5 142 (150) | 1 357 (60) |

- A game lasts 39–44 complete moves on average by series, and gives 38–43 rows (the moves after the 2 random ones). No game reached the 300-move cut-off.
- Some seeds give no rows, 6 of 300 at 2 000 nodes. One or two of these per series are degenerate openings, decided in the first move (S1). The others ended during the random moves.
- From 10 000 to 50 000 nodes a game costs 3.8–4.4× more, a bit less than the 5× in nodes.

### M2: leaf cost (one core, F4)

The searches ran at 200 000 nodes on 29 positions: every 8th complete move of 4 games of `search:2000` against itself (`bot-tune leafcost`).

| leaf evaluation | ms per search | nodes per search | µs per node | s per 200 000 nodes | µs per call |
|---|---|---|---|---|---|
| `TrapAware` (fitted, `strong`) | 828 | 92 286 | 8.97 | 1.79 | 6.65 |
| `accessEval` (`search-access`) | 1 174 | 75 291 | 15.59 | 3.12 | 5.49 |
| `LearnedEval` zero | 1 072 | 103 912 | 10.32 | 2.06 | 14.11 |
| `LearnedEval` e08 | 920 | 92 286 | 9.97 | 1.99 | 14.09 |

- **F4 is met.** Per 200 000 nodes the learned leaf costs 0.64–0.66× `accessEval`. The target was at most 1.5×.
- **The call alone is dearer.** One `LearnedEval` call takes about 14 µs: two `goalAccess`, the E08 features and the flood fill. That is 2.6× an `accessEval` call.
- **Why the search still comes out cheaper.** In the search, the move order and the TT dominate the cost per node. `accessEval`'s search is the dearest per node, though its own call is the cheapest.
- **The two learned rows search the same tree as their twins.** `e08` searches the same tree as `TrapAware` (the same node counts), about 11% slower per node.
- **Under the server's 1 s clock** a learned bot would reach about the depth of `strong`, more than `search-access` (the counts-against-clock risk of the spec).

### M3: data size and load time (S2)

| | value |
|---|---|
| rows per game | 38–43 by series (41.1 over a mixed window) |
| gzip CSV per 1 000 games | 0.54 MB |
| rows by seal state (neither / own / attacked / both), the M3 window | 92.4% / 3.5% / 3.6% / 0.5% |
| both sealed, by model | `zero` 0.68% (134 of 19 773 rows), `e08` 0.22% (46 of 21 111) |
| load time, `learn/load.py`, numpy | 0.09–0.13 s per 1 000 games |

- A window of three files (732 games, 30 068 rows) loads in 0.08 s. A window of W = 3 iterations of 5 000 games each would be about 8 MB and load in about 1.5 s.
- **Loading is not a bottleneck, so the format stays gzip CSV (S2).**
- **The both-sealed state is rare.** It is 0.68% of rows with zero weights and 0.22% with `e08`: about one row in every 4 to 10 games. That is the endgame the space features are for, so it sets how many games an iteration needs. 1 000 both-sealed rows take about 4 000 to 11 000 games.
- **`space` sits at its cap (255) through the opening on 10×8.** It carries information only once the board fills up, as intended.

### Q7: the app while self-play runs

A creator-mode match of `strong` against `search-access` (both 1 s levels) on the live app (port 8090) played 8 moves:

| | avg per move | max per move |
|---|---|---|
| idle | 1.00 s | 1.00 s |
| self-play on 3 cores (load 3.0) | 1.00 s | 1.01 s |

The raw timings are in [`measurement/q7.txt`](measurement/q7.txt). The 1 s levels stay playable. Under load they think on one core, so they search less deeply within their second.

### Proposal for G2 (for the owner)

The spec aims at one iteration per night on prodesk1, or per hour on the pod. prodesk1 is faster than that aim needs.

| option | N (self-play) | games per iteration | prodesk1, 3 cores | rows | both-sealed rows |
|---|---|---|---|---|---|
| A (proposed) | 10 000 | 5 000 | about 55 min | about 200 000 | 400–1 400 |
| B | 50 000 | 5 000 | about 3.8 h (one night) | about 200 000 | 400–1 400 |
| C | 2 000 | 10 000 | about 50 min | about 400 000 | 900–2 700 |

- **Option A is proposed.** About an hour per iteration on prodesk1 alone. The gate (100 games at the self-play budget, L2) adds about 1 min at 10 000 nodes.
- **Pod speed is an estimate until R0.** At 16 vCPU against 3 cores, and if the speed per core holds, the pod would play about 5× prodesk1's games per hour. An A iteration would then take about 12 min there.
- **The block plan (R6) waits for R0.** If the pod is only about 5× faster, prodesk1 alone can run a night of 8 A-iterations without spending pod hours. The pod hours then buy more data per iteration (a larger N), not more iterations.

**Owner's G2 decision (2026-12-02): option A.**

- Self-play budget: N = 10 000 nodes.
- Games per iteration: 5 000.
- Block plan: recomputed from block R0, [below](#the-block-plan-recomputed-r6).

This is a starting setting. If the control matches stall, N can be raised towards option B.

## Pod block R0 (E30-S02, #136, 2026-12-02)

**Result:** use the CPU-only pod `cpu3c-16-32` (16 vCPU, 32 GB, $0.48/h). It is as fast as the RTX 3090 pod, cheaper, and was in stock at once. That is the rule of Q5.

**Setup**

- `learn/pod-block.sh` ran `learn/job-r0.sh` on each pod. The same job ran on prodesk1 with 3 cores.
- Every machine used the same statically linked `bot-tune` (`learn/build-static.sh`, R2) and the same seeds, from 900001. The checksums of all seven single-process series agree on all five runs, so every machine played the same games. Raw output: [`r0/`](r0/).
- The pods got the binary, one script and a public SSH key. There was no checkout, no build and no GitHub credential on them (R2).

**Two changes since the E30-S01 tables above**

- `-A64m`, a larger GHC allocation area, gives prodesk1 more games per hour than the default: 18% more at 10 000 nodes with zero weights (the first table below). The tables below use it unless they say otherwise.
- "Split" means one single-threaded process per core, with the seeds divided between them. GHC's garbage collector makes all threads wait for each other, which costs little on 3 cores and a lot on 16.

### The layout, at 10 000 nodes, zero weights (games per hour)

| machine | $/h | one process, default | one process, `-A64m` | split, `-A64m` | split, against prodesk1 |
|---|---|---|---|---|---|
| prodesk1, 3 cores (i5-6500T) | — | 5 859 | 6 904 | 7 060 | 1× |
| `cpu3c-16-32`, first run (EPYC 9655) | 0.48 | 33 144 | 46 706 | **63 080** | 8.9× |
| `cpu3c-16-32`, second run (EPYC 9655P) | 0.48 | 33 019 | 45 190 | **58 420** | 8.3× |
| `cpu5c-16-32` (Threadripper 7960X) | 0.56 | 30 416 | 45 305 | 59 970 | 8.5× |
| RTX 3090 pod, 32 vCPU (EPYC 7763) | 0.50 | 23 615 | 23 548 | 61 026 | 8.6× |

- **The loop should use the split layout on a pod.** It is 1.3× the single process on the CPU pods and 2.6× on the 3090 pod.
- The split rate is the sum of the processes' own rates, over 448–450 games. With so few games per process it is a little optimistic.

### M1, one process with `-A64m` (games per hour)

| machine | zero 2 000 | zero 10 000 | zero 50 000 | e08 2 000 | e08 10 000 | e08 50 000 |
|---|---|---|---|---|---|---|
| prodesk1, 3 cores | 20 095 | 6 904 | 1 586 | 15 442 | 5 983 | 1 604 |
| `cpu3c-16-32`, first run | 130 945 | 46 706 | 11 823 | 82 648 | 40 175 | 12 277 |
| `cpu3c-16-32`, second run | 124 880 | 45 190 | 11 830 | 79 284 | 39 301 | 12 253 |
| `cpu5c-16-32` | 124 111 | 45 305 | 11 752 | 75 417 | 38 777 | 11 780 |
| RTX 3090 pod, 32 vCPU | 76 237 | 23 548 | 6 637 | 47 397 | 25 578 | 7 289 |

The series have 900, 450 and 180 games. The split layout was measured only at 10 000 nodes with zero weights.

### The pod type (Q5)

- **Speed:** `cpu3c` and the 3090 pod are equal in the split layout, 58 000–63 000 against 61 000.
- **Price:** $0.48 against $0.50 per hour. `cpu5c` costs $0.56 and is no faster.
- **Availability:** the CPU pods started at the first try, with SSH after 30–53 s. The 3090 was out of stock twice, and its SSH took about 2 minutes.
- **Host luck:** RunPod picks the host. All 16-vCPU pods here got fast ones, but a 2-vCPU `cpu3c` pod landed on an older EPYC 7713, so a later block may be slower. `machine.txt` records the host of every block.
- All measured pods ran in EU regions (R1).

### What stopping a pod taught us

- **RunPod accepts `terminateAfter` but did not enforce it.** A test pod was still running more than 5 minutes past its limit.
- The dead-man switch therefore runs on the pod, from its start command (R3). It was proved on the final script: with the script and its watchdog killed by SIGKILL, the pod removed itself within 17 s of its limit.
- The first 3090 job failed after 20 s: GHC started a thread for each of the host's 256 CPUs and ran out of open files. The job now sets the thread count itself.
- The logs of every block that got a pod, and of these tests, are in [`r0/logs/`](r0/logs/). The two tries that found no 3090 in stock are only in the ledger, with 0 hours.

### Hours used (R4)

The ledger is [`learn/runpod-hours.csv`](../../../../learn/runpod-hours.csv).

| what | hours |
|---|---|
| three tests of the dead-man switch and one short run of the final script | 0.281 |
| `cpu3c` (two runs) | 0.226 |
| `cpu5c` | 0.111 |
| 3090 (one failed try, one full run) | 0.229 |
| **R0 in total** | **0.847** of 1 planned, about $0.30 |

That leaves 29.15 h of the 30 h. A block reserves its 15 minutes of grace too, so the last quarter of an hour cannot be planned.

### The block plan, recomputed (R6)

At the G2 setting (10 000 nodes, 5 000 games) one iteration's self-play takes about 5–6 minutes on the pod, against about 45–50 minutes on prodesk1. With training, the gate and copying, I assume 10 minutes per iteration, so 6 per hour. That assumption is checked in R2.

The pod is faster than the spec's plan assumed, so the limit is no longer the hours. The seed ranges allow 40 iterations (S3), and the first plan's 20 h would have run about 120.

| block | hours, spec | hours, now | purpose |
|---|---|---|---|
| R0 | 1 | 0.85 (done) | this measurement |
| R1 | 1 | 0.5 | data for the sanity check G3: 15 000 games take about 20 min |
| R2 | 5 | 2 | linear loop, about 12 iterations, then a control match |
| R3 | 5 | 2 | about 12 more, if the control curve still rises |
| R4 | 5 | 5 | if it flattens: a larger N (50 000 nodes, about 25 min of self-play per iteration), about 10 iterations |
| R5 | 5 | 0 | not needed; its hours go to the reserve |
| R6 | 4 | 4 | MLP stage, only after G4; needs the GPU only if training asks for it |
| reserve | 4 | 15.6 | reruns, the final tournament, more data per iteration |

Together that is 30 h. The last iterations of R4 stay within the 40 that the seeds allow.

## The sanity check G3 (E31-S03, #139, 2026-12-02)

**Result: G3 passes.** A model trained once on the R1 games knows that a sealed own goal is good and a sealed attacked goal is bad, and it beats `ab-guard:4` by 52 to 8. The pipeline works end to end: self-play on a pod, training, a control match, the Elo scale.

The run is [`learn/runs/g3-sanity/`](../../../../learn/runs/g3-sanity/): settings, models, logs, the control games and the Elo report. It started from the E08 weights, which serve this test only. The loop starts from zero weights (D2), and `loop.sh run` refuses anything else.

### Block R1

| what | value |
|---|---|
| games | 15 000 of the E08 model against itself at 10 000 nodes, seeds of iterations 0–2 |
| pod | RTX 3090, 32 vCPU (EPYC 7763), EU-CZ-1, $0.50/h |
| time | 0.442 h, about $0.20; 24 min of it self-play |
| speed | 32 000, 39 000 and 42 000 games per hour by iteration |
| ledger after it | 1.289 h of 30 h |

- **The CPU pod of R0 was out of stock** for more than three hours (16:50–20:16 UTC, 15 tries), so the owner chose the 3090. The tries that got no pod are in the ledger with 0 hours.
- **The speed is below R0's 61 000.** One reason is the chunks of 100 games: 50 of them on 32 cores leave cores idle at the end of each iteration, so at most 78% of the pod works. The default is now 25. The rest is not explained: R0 measured zero weights and only 14 games per process, which it calls optimistic.
- The games are the same everywhere: the first 100 of iteration 2, replayed on prodesk1, match the pod's rows exactly.

### The fit

14 616 games gave 642 008 rows. The held-out log-loss is 0.639 (0.693 would be a coin toss).

| seal state | rows | known sign | the average position, scored by the state's weights | held-out rows | model's chance | actual result |
|---|---|---|---|---|---|---|
| own goal sealed | 20 868 | good | 0.993 | 2 212 | 0.970 | 0.977 |
| attacked goal sealed | 21 641 | bad | 0.043 | 2 294 | 0.039 | 0.034 |

- "Chance" is the chance to win of the side to move, as `learn/signs.py` prints it. Its output is in [`signs.txt`](../../../../learn/runs/g3-sanity/signs.txt).
- With both goals open, more paths to the own goal count against the side to move (k own −0.40) and more paths to the attacked goal for it (k attacked +0.25). The E08 weights it started from say nothing about goal access, so this was learned from the games.
- `mobility` is 0 in every row: it is constant at the start of a move, where rows are taken, so the model cannot learn a weight for it.
- Both goals sealed: 1 778 rows, 0.28% of all, and the parity of the space gets a clear weight (+0.67).

### The control match

At 200 000 nodes, seeds 3001–3030, both colours:

| against | games won | Elo on the tournament's scale |
|---|---|---|
| `search-access:200000` | 35 of 60 | +246 |
| `search:200000` (`strong`) | 44 of 60 | +111 |
| `ab-guard:4` | 52 of 60 | 0 (the anchor) |
| **the trained model** | 131 of 180 | **+314** (95% interval +250 to +384) |

- Two of the 30 seeds are degenerate, and the Elo leaves them out.
- The model wins the short games like `strong` (39 of 40 under 30 moves) and holds its own in the long ones (57 of 97 from 45 moves), where `strong` is weak.
- Its lead over `search-access` is within the noise: 35 of 60 is about 1.3 standard deviations from even.
- These matches are by node count. Under the server's clock the order may differ.

This is not the answer to Q1: that needs a bot trained from zero weights. It does show that a linear model on these features can reach the level of the reference bots.

### The owner's G3 decision (2026-12-03)

- **The loop starts from zero weights, in E32** (D2 stays).
- **The G3 model is kept as an experiment bot.** One fit already gave a better control result than `search-access`, the best bot so far. It is `search-learned-g3:200000` in the catalogue (creator mode), with its weights compiled in. It is a bot to play and compare with, not a start for the loop and not the release model of `search-learned:N`.

## The linear loop from zero weights (E32-S01, #140, 2026-12-03)

**Result: the loop learned from nothing to about the level of `search-access` within six iterations, and then stayed there.** Its control matches lie between +236 and +282 Elo, against +237 for `search-access` and +139 for `strong` on the same scale. Neither more iterations, nor five times the nodes, nor more varied games made it measurably stronger. The stop rule L4 ended it after iteration 24.

The run is [`learn/runs/linear/`](../../../../learn/runs/linear/). Its first champion is `models/start.json`, with every weight 0, and it trained only on its own games (D2, S4). The logs of the blocks are in [`e32/`](e32/).

### The control Elo curve

At 200 000 nodes, seeds 3001–3030, both colours, 60 games per opponent:

| champion | self-play nodes | `search-access:200000` | `search:200000` (`strong`) | `ab-guard:4` | Elo when measured | 95% interval | gain (L4) |
|---|---|---|---|---|---|---|---|
| `it05` | 10 000 | 33 | 41 | 51 | +282 | +226 to +354 | yes (the first) |
| `it11` | 10 000 | 36 | 33 | 52 | +266 | +214 to +325 | no |
| `it12` | 50 000 | 32 | 37 | 46 | +236 | +178 to +298 | no |
| `it24` | 10 000, 4 random moves | 40 | 31 | 51 | +272 | +217 to +334 | no |
| for comparison: the G3 model | 10 000, from E08 games | 35 | 44 | 52 | +314 | +250 to +384 | — |

- The four intervals overlap widely, so the curve is flat. The ups and downs are within the noise.
- Over the four matches the champions won 141 of 240 games against `search-access`, 142 of 240 against `strong` and 200 of 240 against `ab-guard:4`. They all played the same 30 seeds, so this is less evidence than 240 separate games.
- The Elo is that of the report written at the time. Later reports refit all games and move it by a few points (`it05` is at +288 in the last one).
- The G3 model, trained once on games of the E08 weights, is not measurably better or worse than the loop's champions.

### Every iteration

5 000 games each, and a gate of 100 games at the self-play budget. The candidate needs 55.

| iterations | nodes | gate points | new champions |
|---|---|---|---|
| 0–11 | 10 000 | 56, 53, 51, 54, 46, 56, 51, 54, 49, 44, 51, 57 | `it00`, `it05`, `it11` |
| 12–18 | 50 000 | 56, 52, 45, 54, 51, 49, 49 | `it12` |
| 19–24 | 10 000, 4 random moves | 39, 59, 58, 51, 50, 55 | `it20`, `it24` |

- **After iteration 0 the gates look like coin tosses.** A candidate that is only equal to the champion passes a 55% gate 18% of the time. In 24 gates that makes about 4 lucky champions, and there were 5.
- **The gate against an older champion.** `it11` came out below `it05` in the control matches. So from iteration 12 on, every candidate also played the champion before the current one, as the spec's risk about cycles asks, and had to score at least 50 there. It turned one candidate away: `it21` scored 58 against `it20`, but 45 against `it12`.
- The held-out log-loss stayed between 0.62 and 0.65. It depends on the games of the window, so it says nothing about strength.

### The self-play games repeat

| games of | played | different |
|---|---|---|
| one iteration (0, 1, 6, 12, 18) | 4 863–4 879 | 3 119–3 211 (about 65%) |
| a window of three, `it09`–`it11` | 14 645 | 5 783 (39%) |
| a window of three, `it16`–`it18` | 14 630 | 5 846 (40%) |
| **with 4 random moves:** one iteration (19, 23) | 4 621, 4 629 | 4 457, 4 458 (96%) |
| a window of three, `it22`–`it24` | 13 856 | 12 970 (94%) |

- **Why.** The search is deterministic and the seeded openings give only about 60 different starts (60 over the 40 gates' seeds, with the first player). With 2 random moves the variety comes from those alone. While the champion stays the same, the next iteration plays many of the same games again.
- **What it costs.** With 2 random moves a window holds well under half of the data it seems to hold. The held-out games are chosen by seed, so some of them are copies of training games, and the held-out log-loss is a little optimistic.
- **Q6** says to raise the exploration from 2 random moves to 4 "if gate games repeat". The gate games do not: the 50 openings of every gate are different. The self-play games did. The owner therefore decided on 2026-12-04 to go on with 4 random moves, for one more block (R5).
- **With 4 random moves** a window holds more than twice as many different games, and its champion `it24` is as strong as the earlier ones. So the missing variety was a fault of the data, but not what held the model back.

### The blocks

| block | hours | what happened |
|---|---|---|
| R2 | 1.78 | The first attempt, ended early: single moves took minutes and stalled it (below). Its champion `it01` had +198 (+135 to +264). Kept in [`e32/r2-attempt/`](e32/r2-attempt/), not used further. |
| R3 | 1.83 | The run from the start again: iterations 0–11 at 10 000 nodes, 8 to 10 minutes each |
| R4 | 4.60 | Iterations 12–18 at 50 000 nodes, about 38 minutes each |
| R5 | 1.16 | Iterations 19–24 at 10 000 nodes with 4 random moves, about 10 minutes each. Ended by L4, 3 h were approved. |

- All on `cpu3c-16-32` at $0.48/h, about $4.50 together. The ledger stands at **10.65 h of 30 h**, and no pod is left on the account.
- The owner approved R2–R4 as planned at G2, at most 9 h plus the grace, and R5 separately on 2026-12-04.
- The plan's 10 minutes per iteration at 10 000 nodes was right, once the search had its limit.

**The search needed a limit.** The first iteration of the deepening ignores the node budget, so that a move always comes back. Late in a game a position can have thousands of moves, and checking the threats after each one cost up to 2 million nodes: in the first gates a single move took up to 137 s, at a budget of 10 000 nodes. One game could hold up a whole pod.

- Since this run the learned bots stop that check once the first iteration has spent 20 budgets (`Search.soFirst`). The other bots are unchanged.
- The price: in about 3% of self-play games at 10 000 nodes a bot then missed that a move loses at once. That is some noise in the training results.
- At 200 000 nodes the limit is 4 million nodes. 60 games of the G3 model against `ab-guard:4` were replayed and came out the same, so its control result stands.

### How the loop ended

By the stop rule L4: three control matches in a row without a gain (`it11`, `it12`, `it24`), where a gain is an Elo above the upper end of `it05`'s interval, +354.

- **A linear model on these 15 features seems to end here.** The loop, whatever its setting, and the single fit of G3 all come out at the level of `search-access` or a little above.
- **The loop's champion is `it24`.** `it05` has the highest control Elo, but the two cannot be told apart from 180 games each.

### The owner's G4 decision (2026-12-04)

- **The linear loop stops here, and the final tournament (E33) comes next.** The MLP stage stays parked (E34).
- **Two learned bots play in the final tournament:** the champion of the loop from zero weights, `it24`, and the G3 model, `search-learned-g3:200000`, which is already in the catalogue as an experiment.

## The final tournament (E33-S01, #141, 2026-12-04)

**Result: the bot from zero is clearly above `strong` and about level with `search-access`.** The G3 model is the strongest bot by node count. On the server's 1 s clock the two learned bots cannot be told apart.

### Setup

- **The bots.** `it24` is now the release model, so it plays as `search-learned:200000`. The G3 model plays as `search-learned-g3:200000`. The other six are the bots of the [tournament of 2026-11-30](../2026-11-30-bot-tournament/README.md).
- **The openings.** Seeds 1001–1050 of that tournament, both colours. No learned model was trained, gated or chosen on these seeds. Seeds 1001, 1008 and 1015 are degenerate and left out, as there.
- **The openings are not new to the learned bots.** Four seeded passes give only about 60 different openings. All 47 counted ones also occur among the self-play starts (where random moves follow) and the gates, and 21 of them in the control matches. They are all different from each other, so the intervals are fair for these openings, but this is not a test on unseen ones.
- **By node count:** the 1300 games with at least one learned bot. The games between the other six are in `round1.csv` and `round2.csv` of that tournament: the bots are deterministic, so they need not be played again.
- **The replay check.** 90 of those older games (seeds 1002–1004) were played again with this build. All 90 have the same winner and the same length.
- **On the clock:** 600 games of the four search bots with 1 s per move, as the server plays its public levels (`bot-tune tournament --timed`). These games depend on the machine and cannot be replayed exactly.
- **Machine:** prodesk1, three single-threaded processes, the fourth core left to the app (Q7). 5.8 h in all.

Everything is in [`final/`](final/): `run.sh` plays the games, `diff.py` computes the differences between two bots.

### By node count

2632 counted games on 47 seeds, `ab-guard:4` = 0 ([full report](final/counts-elo.md)):

| # | bot | Elo | 95% interval | score | ms per move, avg / p95 / max |
|---|---|---|---|---|---|
| 1 | `search-learned-g3:200000` | **+285** | +245 to +331 | 452/658 (69%) | 685 / 1353 / 13 637 |
| 2 | `search-learned:200000` (`it24`) | **+242** | +206 to +279 | 410/658 (62%) | 680 / 1380 / 15 174 |
| 3 | `search-access:200000` | +229 | +189 to +270 | 397/658 (60%) | 890 / 2095 / 29 533 |
| 4 | `ab-phase:4` | +171 | +133 to +214 | 338/658 (51%) | 311 / 1037 / 12 974 |
| 5 | `ab-trap:4` | +135 | +98 to +180 | 301/658 (46%) | 400 / 1351 / 47 371 |
| 6 | `ab-access:4` | +124 | +86 to +159 | 289/658 (44%) | 414 / 1523 / 21 405 |
| 7 | `strong` | +109 | +69 to +151 | 274/658 (42%) | 760 / 1565 / 24 555 |
| 8 | `ab-guard:4` | 0 | — | 171/658 (26%) | 188 / 800 / 19 407 |

Wins of the learned bots, of 94 games each:

| | G3 | `it24` | `search-access` | `ab-phase:4` | `ab-trap:4` | `ab-access:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| G3 | — | 50 | 59 | 69 | 52 | 71 | 71 | 80 |
| `it24` | 44 | — | 54 | 57 | 49 | 70 | 61 | 75 |

- **The blind spot is `ab-trap:4`.** It won 42 of 94 against G3, where its rating predicts 28, and 45 of 94 against `it24`, where it predicts 33. Nothing in the loop would have found that: the control panel has no `ab-trap`.
- **One number per bot hides such styles.** The fit is poor: χ² = 51.7, where about 21 ± 6 is expected if strength were transitive. The order of close bots therefore depends on who else plays.
- The control matches of E31 and E32 (seeds 3001–3030) had given G3 +314 and `it24` +272. The final numbers are lower, but inside those intervals.

### On the 1 s clock

564 counted games on the same 47 seeds, `strong` = 0 ([full report](final/clock-elo.md)). Here `search-learned:200000` and its G3 twin think for 1 s, not for 200 000 nodes.

| # | bot | Elo | 95% interval | score | won against G3 / `it24` / `search-access` / `strong`, of 94 |
|---|---|---|---|---|---|
| 1 | `it24` | **+159** | +108 to +215 | 167/282 (59%) | 47 / — / 55 / 65 |
| 2 | G3 | **+155** | +109 to +201 | 165/282 (59%) | — / 47 / 53 / 65 |
| 3 | `search-access` | +121 | +69 to +177 | 147/282 (52%) | 41 / 39 / — / 67 |
| 4 | `strong` | 0 | — | 85/282 (30%) | 29 / 29 / 27 / — |

- **The risk "counts versus clock" did not come true for `it24`:** its leads over `strong` and `search-access` are no smaller on the clock. G3's lead over `search-access` went from 57 to 34, with an interval that now includes zero, so a small loss there cannot be ruled out.
- **Late moves.** The first iteration of the search always runs to its end, so a move can take longer than 1 s late in a game. That happened over 2 s in 15 of 6 880 moves of `it24` and 14 of 6 969 of G3, against 8 of 6 648 of `search-access` and 2 of 7 236 of `strong`. The longest took 25 s (`it24`), 77 s (G3), 38 s (`search-access`) and 5 s (`strong`) ([list](final/clock-late-moves.txt)). The limit that E32 gave them (`Search.soFirst`) is tied to the node budget, which on the clock is practically infinite. A public level would need a limit of its own first.

### The differences, with their intervals

From the same resampling over seeds, so two bots are compared on the same openings ([`differences.txt`](final/differences.txt)):

| | by node count | on the 1 s clock |
|---|---|---|
| `it24` − `strong` | **+133** (+99 to +169) | **+159** (+106 to +212) |
| `it24` − `search-access` | +13 (−24 to +54) | +38 (−13 to +88) |
| G3 − `search-access` | **+57** (+15 to +99) | +34 (−11 to +81) |
| G3 − `strong` | **+177** (+134 to +225) | **+155** (+112 to +203) |
| `it24` − G3 | −44 (−89 to −3) | +4 (−52 to +61) |

### Games by length

Score by the number of complete moves, by node count:

| bot | under 30 | 30–44 | 45 and more |
|---|---|---|---|
| G3 | 175/178 (98%) | 75/95 (79%) | 202/385 (52%) |
| `it24` | 132/136 (97%) | 75/99 (76%) | 203/423 (48%) |
| `search-access:200000` | 20/95 (21%) | 43/121 (36%) | 334/442 (76%) |
| `strong` | 113/116 (97%) | 52/63 (83%) | 109/479 (23%) |

The learned bots win the short games like `strong`, and hold about half of the long ones, where `strong` collapses. `search-access` is still far better in long games (and `ab-access:4` as good as it, 277/363).

### What the model learned

The weights of `it24`, next to those of G3, which was trained on other games:

- **Both goals open:** each way into the own goal costs (k own −0.46; G3 −0.40), and each way into the attacked goal gains (k attacked +0.17; G3 +0.25). These are about the rules written by hand into `accessEval`, found from the bot's own games alone.
- **One goal sealed:** the own goal sealed has a high bias (+5.7), the attacked goal sealed a low one (−4.5).
- **Both goals sealed:** the two models disagree. The parity of the free space has −0.68 in `it24` and +0.67 in G3. Only about 0.4% of the training rows are such positions (2 054 in `it24`'s window), so the endgame that the new features were meant for is what the models learned least reliably. The long games above fit that.

### The owner's G5 decision (2026-12-05)

- **G3, `search-learned-g3:200000`, moves to the classic group,** the measured reference set: it is the strongest bot by node count.
- **`it24`, `search-learned:200000`, stays an experiment.** Neither is a public level.
- **Before any learned public level,** a move on the clock gets a hard limit, up to 10 s rather than a strict 1 s (#154).

## The answer to Q1

- **Primary, "at least equal to `search:200000` (`strong`)": yes.** `it24` is above it by node count and on the clock, and both intervals are far from zero.
- **Stretch, "above `search-access:200000`": not shown.** `it24` is at least about its equal. The lead is inside the noise of 47 openings, both ways.
- **What it took.** Fifteen hand-made features, 64 linear weights and six iterations of about 5 000 games. The other 19 iterations added nothing measurable.
- **Where the limit seems to be.** Three different settings of the loop end in the same region, so more iterations of this loop are unlikely to help. But G3 has the same features and the same linear form, and by node count it is 44 Elo above `it24` (+3 to +89; on the clock the two are even). So other training games may still give a linear model something. An MLP on the same features is the parked next step (E34, #132).

## Reproducing the final tournament

```
F=.ai/specs/research/2026-12-learned-eval/final
T=.ai/specs/research/2026-11-30-bot-tournament
cabal run bot-tune -- elo $T/round1.csv $T/round2.csv $F/counts-learned.csv $F/counts-g3.csv
cabal run bot-tune -- elo --anchor strong $F/clock.csv
# differences.txt
python3 $F/diff.py search-learned:200000 search-learned-g3:200000 search-access:200000 strong -- $T/round1.csv $T/round2.csv $F/counts-*.csv
python3 $F/diff.py search-learned-g3:200000 search-access:200000 strong -- $T/round1.csv $T/round2.csv $F/counts-*.csv
python3 $F/diff.py search-learned:200000 search-learned-g3:200000 search-access strong -- $F/clock.csv
python3 $F/diff.py search-learned-g3:200000 search-access strong -- $F/clock.csv
$F/run.sh "$(cabal list-bin bot-tune)" OUTDIR    # plays every game again, about 6 h on prodesk1
```

`clock-late-moves.txt` holds the lines that the search itself logs for a move over 2 s or a capped move generation (`grep 'ms, depth' OUTDIR/clock.part*.log`).

## E34: the MLP leaf cost (E34-S01, #161, 2026-12-05)

Spec: the E34 addendum of `.ai/specs/2026-12-01-learned-eval-bot.md`, N7 (A06). Measured before any E34 pod block, on prodesk1 with one core and nothing else running. `bot-tune leafcost --nodes 200000` searched 64 positions (every 8th complete move of 10 games of `search:2000`). The raw output is [`e34/n7-leafcost.txt`](e34/n7-leafcost.txt).

The two MLP files are start models of variant (b) (`learn/mlp.py start g3 --seed 5 --output-scale 1`): G3's linear sets plus a random network with a non-zero output layer, so the network's cost and its effect on the tree are both real. They are [`e34/n7-mlp-1x64.json`](e34/n7-mlp-1x64.json) and [`e34/n7-mlp-2x32.json`](e34/n7-mlp-2x32.json).

| leaf evaluation | µs per call | µs per node | s per 200 000 nodes | nodes per second |
|---|---|---|---|---|
| `TrapAware` (`strong`) | 6.4 | 9.14 | 1.83 | 109 000 |
| `accessEval` (`search-access`) | 5.4 | 15.81 | 3.16 | 63 000 |
| `LearnedEval` `it24` (linear) | 13.7 | 9.24 | 1.85 | 108 000 |
| `LearnedEval` G3 (linear) | 13.7 | 11.72 | 2.34 | 85 000 |
| MLP 19 → 64 → 1 (N3) | 17.5 | 13.26 | 2.65 | 75 000 |
| MLP 19 → 32 → 32 → 1 (fallback) | 18.3 | 10.66 | 2.13 | 94 000 |

- **The MLP leaf is cheap enough.** The network adds about 4 µs to the 14 µs of the features: a call costs 1.28× the linear one. Per node, the 1×64 search costs 1.13× G3's, its twin without the network, and 1.43× `it24`'s, which searches another tree. All of these are below the 1.5× of the addendum's threshold (OQ1), so the leaf cost does not stop E34.
- **On the 1 s clock** an MLP bot would search about 75 000 nodes per second on one core of prodesk1, against 85 000 for G3 and 63 000 for `search-access`. A lead by node count would shrink a little on the clock, by less than G3's lead shrank against `search-access` in E33.
- **The first version was too slow.** A forward pass over boxed lists cost 23 µs per call (1.74× G3 per 200 000 nodes). Strict loops over unboxed vectors and `-O2` for the module brought it to 4 µs.
- The node counts per search differ from M2's table because these are other positions (64, not 29).

## E34: block M0 on prodesk1 (E34-S02, #163, 2026-12-05)

A test of the MLP tooling before any pod block, as the addendum's pod plan asks: prodesk1, 3 cores, 500 games per iteration instead of 5 000, torch 2.15 CPU in a venv. Logs: [`e34/m0/`](e34/m0/).

| step | variant (a), from zero | variant (b), from G3 |
|---|---|---|
| start model | leaf 0 everywhere (V1, checked by `loop.py`) | G3's four sets exactly, network output 0 (V2) |
| self-play, 500 games | 4–5 min per iteration | 8 min |
| the fit (`train_mlp.py`) | 4 s; epochs 25 and 29 chosen; held-out log-loss 0.663, then 0.648 | 4 s; epoch 0 chosen (G3 itself): 460 games of G3 are too few to improve on G3 |
| gate | 57/100, then 55/100: both new champions | not played |
| control match, 300 games (V5 panel) | 48 min; Elo **+178** (+127 to +232) | not played |

- **Everything works end to end:** self-play with an MLP champion, the fit, the gate, the control match against the five-bot panel, and the Elo report.
- After only about 900 games of its own, `it01` of variant (a) won 33/60 against `strong`, 33/60 against `ab-trap:4`, 28/60 against G3 and 24/60 against `search-access`. That is a smoke test, not a result: M0's data is not reused.
- The pod gets the same tooling: `pod-loop.sh` bundles `mlp.py`, `train_mlp.py` and torch's CPU wheels, pinned in `learn/torch-wheels.sha256`. Unzipped onto `PYTHONPATH` with the pod's Python 3.12 and numpy 2.1.3, they pass `learn/test_train_mlp.py`.

## E34: block A1, variant (a) from zero (E34-S02, #163, 2026-12-05)

The run is [`learn/runs/mlp-a/`](../../../../learn/runs/mlp-a/), the block's log [`e34/a1/`](e34/a1/). Approved by the owner on 2026-12-05 (2.5 h). It ran on `cpu3c-16-32` (EU-RO-1) from 21:46 to 23:51 UTC: **2.09 h**, about $1.00. The pod was terminated and no pod is left on the account. The ledger stands at **12.74 h of 30 h**.

Settings as V4: 10 000 nodes, 5 000 games per iteration, 4 random moves, network 19 → 64 → 1. About 11–12 minutes per iteration, as E32.

| iteration | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|---|
| gate points | 70 | 59 | 50 | 53 | 51 | 54 | 61 | 43 | 61 | 47 |
| new champion | `it00` | `it01` | | | | | `it06` | | `it08` | |
| held-out log-loss | 0.644 | 0.635 | 0.633 | 0.626 | 0.621 | 0.621 | 0.621 | 0.631 | 0.633 | 0.634 |

The control matches: seeds 3001–3030, both colours, the V5 panel, 60 games per opponent. Games won:

| champion | `search-access` | `strong` | `ab-guard:4` | G3 | `ab-trap:4` | Elo | 95% interval |
|---|---|---|---|---|---|---|---|
| `it01` | 43 | 47 | 55 | 38 | 35 | +332 | +268 to +397 |
| `it08` | 48 | 50 | 55 | 39 | 45 | **+412** | +359 to +467 |
| linear `it05` (best of E32) | 33 | 41 | 51 | — | — | +282 | +226 to +354 |
| linear G3 | 35 | 44 | 52 | — | — | +314 | +250 to +384 |

- **The MLP from zero is above every linear model in the control matches.** `it08`'s interval (+359 to +467) lies entirely above `it05`'s point and above G3's point (+314). The linear loop never passed +282 in 24 iterations. This MLP reached +332 after two iterations and +412 after nine.
- **It beats G3 head to head:** 39 of 60 (65%), and `search-access` 48 of 60. The blind spot `ab-trap:4` (which won 42–45 of 94 against the linear bots in E33) lost 45 of 60 to `it08`.
- **This is still a control match:** 300 games on 30 seeds, all of which the loop has seen. Whether the MLP passes R17 is for the final tournament (J1–J4), on new openings and on the 1 s clock.
- **The block stopped by its time budget, not by L4:** the last control match was still a gain. Block A2 (12 more iterations, 2.5 h) is the plan's next step for this variant, after B1.
- The held-out log-loss rose after iteration 6. The window then holds stronger champions' games, which are harder to predict, so it says little about strength, as in E32.

## E34: block B1, variant (b) from G3's weights (E34-S03, #164, 2026-12-06)

The run is [`learn/runs/mlp-b/`](../../../../learn/runs/mlp-b/), the block's log [`e34/b1/`](e34/b1/). Approved by the owner on 2026-12-06 (2.5 h). It ran on `cpu3c-16-32` (EU-RO-1) from 08:16 to 10:27 UTC: **2.19 h**, about $1.05. The pod was terminated. The ledger stands at **14.93 h of 30 h**.

- **The start (V2):** `models/start.json` is `learn/mlp.py start g3`. Its linear part is G3's four sets from `learn/runs/g3-sanity/models/it02.json` (sha256 `e6f4fc66…0cec`), its network output 0. So iteration 0's self-play is G3 playing itself. Settings as variant (a) (V4).

| iteration | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|---|
| gate points | 64 | 39 | 55 | 49 | 51 | 52 | 54 | 51 | 51 | 47 |
| new champion | `it00` | | `it02` | | | | | | | |
| held-out log-loss | 0.627 | 0.631 | 0.627 | 0.627 | 0.624 | 0.627 | 0.630 | 0.630 | 0.633 | 0.630 |

Control match (seeds 3001–3030, both colours, the V5 panel, games won of 60):

| champion | `search-access` | `strong` | `ab-guard:4` | G3 | `ab-trap:4` | Elo | 95% interval |
|---|---|---|---|---|---|---|---|
| (b) `it02` | 48 | 43 | 54 | 36 | 39 | +347 | +286 to +426 |
| (a) `it08`, for comparison | 48 | 50 | 55 | 39 | 45 | +412 | +359 to +467 |

- **Iteration 0 beat its start, G3 itself, 64 to 36 in the gate.** The network on top of G3's sets added something at once.
- **Then it stalled.** After `it02` no candidate reached 55 in seven gates (47–54), so `it02` stayed champion, and its control match is the only one of the block.
- **Variant (a) is ahead so far:** +412 against +347, though the two intervals overlap. Starting from G3 did not help the MLP within ten iterations. G3's games may hold the network near G3's own play.
- The block ended by its time budget (another iteration and a control match did not fit). L4 did not stop it, but its curve has one point only.

## E34: block A2, variant (a) continued (E34-S02, #163, 2026-12-06)

Approved by the owner on 2026-12-06, run straight after B1. On `cpu3c-16-32` (EU-RO-1) from 10:28 to 12:37 UTC: **2.15 h**, about $1.03. The pod was terminated. The ledger stands at **17.08 h of 30 h**: E34 has used 6.43 of its 19.35 h (D26), and 12.92 h are left. Log: [`e34/a2/`](e34/a2/).

| iteration | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 | 21 | 22 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| gate points | 57 | 45 | 52 | 49 | 48 | 47 | 57 | 47 | 60 | 50 | 44 | 49 | 40 |
| against the older champion `it10` | | | | | | | | 60 | 46 | 46 | 46 | 53 | 44 |
| new champion | `it10` | | | | | | `it16` | | | | | | |

The control match of `it16` (games won of 60): `search-access` 42, `strong` 38, `ab-guard:4` 53, G3 35, `ab-trap:4` 36. **Elo +298 (+257 to +350), no gain**, against `it08`'s +412 (+359 to +467).

- **The curve fell back.** `it16` is below `it08`, and their intervals barely touch. This is the self-play cycle seen in E32 (`it11` below `it05`): beating the last champion in a 100-game gate does not mean beating an older one. From iteration 17 on, candidates also had to score 50 against `it10`. `it18` beat `it16` 60–40 but lost to `it10` 46–54.
- **L4 has not stopped the run:** one control match without a gain, of the three it needs. The block ended by its time budget.
- **The best MLP so far is `it08`** of variant (a): +412 in its control match, and 39 of 60 against G3. That is the candidate for the final tournament from this variant. `it16`, the loop's current champion, is the other.

## E34: the final tournament (E34-S04, #165, 2026-12-06/07)

**Result: both MLP variants are clearly the strongest bots, by node count and on the 1 s clock, about 105–115 Elo above G3. The two variants cannot be told apart.**

Everything is in [`e34/final/`](e34/final/): the scripts (`plan.sh`, `chunks.sh`, `job-ft.sh`, `ft-pod.sh`), the games, the Elo reports and the differences.

### Setup (addendum J1–J3)

- **The candidates** (the owner's choice, 2026-12-06: best by control): (a) `it08` (`learn/runs/mlp-a/models/it08.json`, control +412) and (b) `it02` (`learn/runs/mlp-b/models/it02.json`, control +347), at 200 000 nodes, from their files.
- **Openings:**
  - E33's seeds 1001–1050.
  - 150 new openings, seeds 600001–600150: the seeded passes, then 2 random complete moves (`bot-tune tournament --random 2`, new in this epic). They give 146 different starting positions where the seeded passes alone give 59.
  - Openings decided in the first move are dropped as degenerate, as before: 14 by node count, 8 on the clock.
- **By node count:**
  - **The panel:** the ten bots, E33's eight plus the two variants.
  - **Games played:** 15 200 on a `cpu3c-16-32` pod. These are the pairs with a variant on E33's seeds (1 700), and every pair on the new openings (13 500).
  - **Block FT:** 4.18 h, about $2.00.
  - **E33's games of its eight bots are reused.** A replay of seeds 1002–1004 with this build gave the same winner and length in all 168 games ([`replay.csv`](e34/final/replay.csv), `replay-check.py`).
  - **Counted:** 16 740 games on 186 openings.
- **On the 1 s clock:**
  - **The panel:** the two variants, G3, `it24`, `search-access` and `strong` (the anchor), on prodesk1 with three processes, after #154.
  - **Openings:** E33's 50 seeds and the first 53 new ones. 3 090 games were played, 2 850 counted on 95 openings.
  - **About 13 h of play.** The series was interrupted once (its processes ran under the agent's session and were stopped with it) and resumed under the controlling account. The games finished before the stop are kept.
  - **Every move stayed within #154's hard cap of 10 s.** The longest took 9.0 s (variant (a)), and 30–43 moves per bot of about 22 000 took over 2 s.

### By node count ([report](e34/final/counts-elo.md))

| # | bot | Elo (`ab-guard:4` = 0) | 95% interval |
|---|---|---|---|
| 1 | (b) `search-learned-mlp-g3` | **+405** | +388 to +424 |
| 2 | (a) `search-learned-mlp` | **+403** | +384 to +422 |
| 3 | G3 | +297 | +280 to +315 |
| 4 | `it24` | +274 | +255 to +294 |
| 5 | `search-access:200000` | +219 | +204 to +237 |
| 6 | `ab-phase:4` | +201 | +184 to +220 |
| 7 | `ab-trap:4` | +169 | +151 to +190 |
| 8 | `strong` | +147 | +131 to +165 |
| 9 | `ab-access:4` | +116 | +99 to +134 |
| 10 | `ab-guard:4` | 0 | — |

### On the 1 s clock ([report](e34/final/clock-elo.md))

| # | bot | Elo (`strong` = 0) | 95% interval |
|---|---|---|---|
| 1 | (a) `search-learned-mlp` | **+283** | +251 to +321 |
| 2 | (b) `search-learned-mlp-g3` | **+272** | +239 to +308 |
| 3 | G3 | +167 | +137 to +198 |
| 4 | `it24` | +166 | +138 to +198 |
| 5 | `search-access` | +110 | +80 to +143 |
| 6 | `strong` | 0 | — |

### The differences ([counts](e34/final/differences-counts.txt), [clock](e34/final/differences-clock.txt))

| | by node count | on the 1 s clock |
|---|---|---|
| (a) − G3 | **+106** (+88 to +123) | **+116** (+84 to +151) |
| (b) − G3 | **+108** (+90 to +125) | **+105** (+73 to +140) |
| (a) − (b) | −2 (−21 to +15) | +11 (−14 to +36) |
| (a) − `search-access` | +183 (+166 to +200) | +173 (+142 to +206) |

### R17

- **Condition (2), the lead over G3:** met by both variants in both measurements. Every interval is far from zero.
- **Condition (1), first by point estimate with no bot significantly above:**
  - no bot is significantly above either variant, in either measurement;
  - but the first place differs: (b) by node count (by 2 Elo), (a) on the clock (by 11);
  - read strictly, "first" in both measurements, neither variant meets it;
  - read as D28 assumes ("if both pass"), with the two variants inside each other's noise, both pass.
  - **The owner's decision (D38, 2026-12-07):** "in this case and after feedback from players", (a) replaces public level 5. (b) joins the classic group, and there is no level 6.
- **If both pass (D28):** the higher Elo on the clock makes (a), `search-learned-mlp`, the level-6 candidate. (b) joins the classic group.
- **Either way, both are in the classic group now,** as the strongest measured bots (D29 would put a failing variant in the experiment group; neither fails condition (2)).
- **Counts versus clock (A06):** the MLP's dearer leaf cost it nothing measurable. Its lead over G3 is as large on the clock as by node count.

### What the MLP learned

- **A network on the same 15 features gains about 110 Elo over the best linear model.** That is more than the whole linear loop gained over `search-access` (A05). The linear models' plateau was a limit of the linear form, not of the features.
- **Starting from G3 did not help in the end.** The variant from zero reached the same strength. Measured by control matches it was even ahead, and it got there from no knowledge at all, as D2 asked.
- **Both learned within a few iterations:** (a) reached its best at iteration 8 (about 45 000 games), (b) at iteration 2. Later iterations did not improve the control matches: the gate's 100 games let in candidates that beat the last champion but not an older one, as in E32.
- **Pod hours:** A1 2.09, B1 2.19, A2 2.15, FT 4.18. E34 used 10.61 of its 19.35 h. The ledger stands at 21.26 of 30 h.

## #199: a stricter gate (spec addendum G1–G6, X1–X3, 2026-12-11)

**Result: the stricter gate kept every candidate that fell back out of the champion's seat. Its run from zero met the decision rule fixed in advance, so it is now the default gate of `loop.sh init` (G6). Level 5 stays `it08` of `mlp-a`.**

The gate under test: 400 games against the champion (200 seeds, both colours) at 54%, and 400 against each of up to two older champions at 50%, with 2 random moves (`--gate-seeds 200 --gate-percent 54 --gate-older 2 --gate-older-percent 50 --gate-random 2`). L2's gate was 100 games against the champion alone, at 55%, without random moves.

### Stage 1: `mlp-a`'s candidates under the new gate (prodesk1, no pod hours)

`learn/loop.sh replay learn/runs/mlp-a-strict --from learn/runs/mlp-a` gated `mlp-a`'s models `it00`–`it22` in order: 10 000 nodes, variant (a)'s gate seeds, 3 cores. The run is [`learn/runs/mlp-a-strict/`](../../../../learn/runs/mlp-a-strict/). It took about 8 h of wall time, longer than planned because the machine was shared and the replay had to be resumed twice.

| iteration | 0 | 1 | 2 | 3 | 4 | 5–22 |
|---|---|---|---|---|---|---|
| points against the champion (of 400) | 278 | 207 | 225 | 204 | 218 | 179–214 |
| new champion | `it00` | | `it02` | | `it04` | none |
| `mlp-a`'s champion after this gate | `it00` | `it01` | `it01` | `it01` | `it01` | `it06`, `it08`, `it10`, `it16` |

- **Faithful only up to `it01`.** `mlp-a` promoted `it01` (59/100). The new gate did not: 207/400, 51.8%. From `it02` on, the replay's candidates were trained on `mlp-a`'s champions' data, not on the replay's. From there the stage only ranks `mlp-a`'s models (X1).
- **The ranking.** `it04` became champion and no later model passed it. `it08`, the released level 5, scored 199/400 against it, `it10` 212, `it16` 192, and `it18` 179. None of the 18 candidates after `it04` reached 54% against it; the best scored 214/400.

The control matches (seeds 3001–3030, both colours, the V5 panel, 60 games per opponent; games won):

| model | `search-access` | `strong` | `ab-guard:4` | G3 | `ab-trap:4` | Elo | 95% interval |
|---|---|---|---|---|---|---|---|
| `it04` (the replay's champion) | 47 | 53 | 52 | 41 | 48 | **+413** | +354 to +490 |
| `it10` (never control-matched in `mlp-a`) | 47 | 43 | 53 | 41 | 39 | +337 | +271 to +418 |
| `it08` (`mlp-a`, level 5) | 48 | 50 | 55 | 39 | 45 | +412 | +359 to +467 |
| `it16` (`mlp-a`) | 42 | 38 | 53 | 35 | 36 | +298 | +257 to +350 |

- **The stricter gate keeps a model as strong as `it08`, and keeps out the two that fell back.** `it04` and `it08` are level (+413 and +412). `it10` (+337) and `it16` (+298) are the champions that the 100-game gate let in after `it08`, and both are lower. The new gate refused both.
- **`it10` never had a control match in `mlp-a`.** It sits between `it08` and `it16`, so the fall began with the first champion after `it08`.

### Stage 2: one run from zero with the new gate (block G1)

Approved by the owner on 2026-12-11. Variant (a) on `mlp-a`'s training seeds, `learn/runs/mlp-a-gate/`, on `cpu3c-16-32` (EU-RO-1) from 11:28 to 13:46 UTC: **2.30 h**, about $1.10. The pod was terminated and the account shows no pod left. The ledger stands at **23.56 h of 30 h**. Log: [`gate199/g1/`](gate199/g1/).

**`it00` is checked, not assumed (X2):** the model `it00.json`, all 200 self-play chunks of `data/it00` and its line in `log.csv` are byte for byte the same as `mlp-a`'s. Gate and control results of the two runs can therefore be compared from the same start.

| iteration | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| points against the champion (of 400) | 278 | 207 | 212 | 241 | 201 | 219 | 183 | 189 | 215 | 198 | 173 | 183 |
| new champion | `it00` | | | `it03` | | `it05` | | | | | | |
| held-out log-loss | 0.644 | 0.635 | 0.631 | 0.624 | 0.627 | 0.628 | 0.629 | 0.626 | 0.622 | 0.622 | 0.626 | 0.628 |

Every gate also played the two champions before the current one; all promoted candidates scored 50% or more against each (`gates.csv`).

| champion | `search-access` | `strong` | `ab-guard:4` | G3 | `ab-trap:4` | Elo | 95% interval |
|---|---|---|---|---|---|---|---|
| `it03` | 46 | 48 | 53 | 37 | 41 | **+364** | +303 to +436 |
| `it05` | 43 | 48 | 53 | 36 | 42 | +355 | +295 to +423 |

- **It ran 12 iterations in 2.35 h,** as planned: about 11 min per iteration, the gate's 1 200 games included.
- **The run stopped promoting after `it05`.** Six candidates in a row did not reach 54% against `it05`. The block then ended by its time budget, after the final control match.
- **The curve did not fall back.** `it05` is inside `it03`'s interval, unlike `mlp-a`'s `it16` against `it08`.

### The decision (X3, fixed in advance)

| condition | result |
|---|---|
| the best champion of stage 2 at least +359 in its control match | ✅ `it03`, +364 |
| no later champion below the interval of an earlier one | ✅ `it05` +355, inside `it03`'s +303 to +436 |

**Both hold, so the new gate is the default** of `loop.sh init` from this PR on (G6): 200 seeds at 54%, two older champions at 50%, 2 random moves. Runs made before keep their gate: `linear`, `mlp-a` and `mlp-b` have no gate keys and resume unchanged.

What the numbers do and do not say:
- **The rule is met narrowly.** +364 against a bar of +359, with intervals of about ±65. Stage 2's champions are not stronger than `mlp-a`'s `it08` (+412). In that respect stage 2 shows only that the new gate does not let the curve fall, not that it learns faster.
- **Stage 1 is the stronger evidence for the gate itself.** On the same 23 models, the new gate picked one as strong as `it08` and kept it, and it refused the two weaker champions that L2 let in.
- **One run of each kind.** One block, one replay. The intervals overlap, so a gate that only differs by luck cannot be ruled out. The non-goals of #199 (no SPRT, no second pod run) leave it there.
- **Both MLP runs flatten within a few iterations,** with either gate: (a) at `it04`–`it08`, stage 2 at `it03`–`it05`. A stricter gate keeps the plateau from turning into a fall. It does not lift the plateau. The features, the network and the labels set that ([`docs/learned-features.md`](../../../../docs/learned-features.md) once #201 lands).

