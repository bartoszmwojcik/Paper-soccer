# The learned evaluation: research record

Spec: `.ai/specs/2026-12-01-learned-eval-bot.md` (it calls the study E28; the backlog tree is E29–E34, epics #127–#132). Tools: `docs/engine.md`, "The learned evaluation (E29–E34)".

This record grows with the study: the measurement (E30), every iteration of the loop and the control Elo curve (E32), the final tournament and the answer to Q1 (E33). This first part is stage 1, the measurement on prodesk1 (E30-S01, #135).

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
