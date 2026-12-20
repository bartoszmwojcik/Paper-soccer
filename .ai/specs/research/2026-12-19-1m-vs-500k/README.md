# 1M nodes against 500k, head to head: is a faster level 5 worth any work?

E49-S01, issue #282 (epic #261). Owner's order, 2026-12-17: measure 500k against 1M head to head before any E49 work, and run it first on the new `offload` machines.

The sections up to **Decision rule** were committed and pushed before any game of the match was played. **Results** is added after the run. The rule is not amended during the run.

## Why

Measurement 1b (`.ai/specs/research/2026-12-14-where-it08-loses/README.md`) scored each budget against 250k:

- 500k: **+119** (+83 … +162);
- 1M: **+121** (+81 … +162).

The two were never played against each other. Since E48, level 5 spends about 500k nodes on a server move: E50-S01d's calibration (`.ai/specs/research/2026-12-16-opening-clock4/README.md`) found a 500k budget close to, and slightly richer than, the server's 1 s clock. Every speedup E49 could still buy, class-2 changes or a parallel search, moves level 5 from about 500k towards 1M nodes per move. If 1M is no stronger than 500k, that speed buys little Elo and E49 should close.

## Method

**Players.**
- `search-learned-mlp:1000000`: the release model at 1M nodes per move.
- `search-learned-mlp:500000`: the same at 500k, about today's level 5 on the server.

Both have the node budget jittered within ±15% per move, drawn from a seed per game and move, as in E50-S01b–S01d.

**Starts: 3 random moves.** Every game starts from the empty board. The first 3 complete moves are uniform among the distinct legal complete moves, drawn from the game's seed (`bot-tune tournament --empty --random 3`). Both games of a seed share the start, with the seats swapped. Three rather than two moves because E50-S01c and S01d showed 3 moves give about 130 clusters for 200 seeds, against 29 for 2 moves, and the clustered interval is limited by the clusters. A rerun gives the same games.

**Seeds and games.** **20001–20200**, both seats per seed: **400 games**. No note, script or run plan on any branch of the repository uses 20001–20200 as game seeds (`git grep` over all remote branches for `2000[1-9]` and `--first 20…`: only the unrelated `--first 2001`). Earlier blocks: 7001–7200, 9001–9902 and 10001–10200 (E50-S01 … S01d and the notes before them). The 300-move cut-off and the bot seeds are those of every tournament.

**Node budgets, not the clock.** At a fixed node budget the move is a function of the position, the budget and the seeds, not of the host's speed, so any joined host can play and shards on different hosts play the same games one host would.

**Starts file.** `bot-tune starts starts.csv --random 3 --first 20001 --seeds 200` involves no search, so it was computed before the rule was committed: **161 distinct starts in 134 clusters**, the largest cluster 5 seeds (10 games), sha256 `fab884a1…9581c1431c` (`fab884a1f919a3991ef5614f38a151180661b8d483216fb03fa71f9581c1431c`). `starts.csv` and `starts.out` are in this directory.

**Elo.** `bot-tune elo m-*.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv`. It gives 1M's Bradley-Terry Elo against 500k with two 95% intervals, 1 000 resamples each:
- over seeds (reported, not used by the rule);
- **over clusters of seeds, used by the rule**. A cluster is a start up to its left-right mirror image; games from one cluster are resampled together.

**Diversity (D3)**: distinct (seat, winner, length) classes among the 400 games and the largest's share (`classes.py`, E50-S01b's, run with the 1M id as the "deep" side).

**Compute.** The match is split by seed into four shards of 50 seeds (100 games) each, `shard.sh FIRST 50`, one `offload` job per shard, 3 cores each (`+RTS -N3 -A64m`), launched from prodesk1 as `claude-admin`:

| shard | seeds | host |
|---|---|---|
| 1 | 20001–20050 | hp-g6 |
| 2 | 20051–20100 | hp-g6 |
| 3 | 20101–20150 | prodesk2 |
| 4 | 20151–20200 | prodesk3 |

prodesk4 was busy (load 7.5 of 4) when the run was planned, so it is left out. A shard may run elsewhere if its host is lost; the host list in Results records where each one finished. The binary is `bot-tune` built from origin/main 84a9a61 on prodesk1, sha256 `19a2f5e3…2271e2c8` (`19a2f5e3d7aea8a746bd5eebf3af95d031aef233c9cc89ed10f9606c2271e2c8`), byte-identical to E50-S01d's. Nothing heavy runs on prodesk1 and no pod is used: `learn/runpod-hours.csv` gains no rows. Estimate: S01d's 2M-opening/500k match took 3.5 h for 400 games on one 3-core host. 1M against 500k costs a little more per game, so about 1–1.5 h per shard.

The four CSVs are analysed together as one match; they are not concatenated or edited.

## Decision rule

Committed before any game. E = the Elo of `search-learned-mlp:1000000` against `search-learned-mlp:500000`. (L, U) = its 95% interval from the **bootstrap over clusters**, as printed by `bot-tune elo` (whole Elo).

**Validity first**, as in E50-S01b–S01d. The games count as differing if both hold:
- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the games (20 of 400).

If either fails, the run gives **no verdict**, the note says which check failed, and the owner decides the next step.

With valid games, the rules are applied **in this order**, the first that holds decides:

1. **Close E49** if **U < +35** (the program's bar). Doubling the nodes per move is not shown to be worth +35 Elo, so more speed is not worth the work. This holds even if L > 0: a real but small gain is below the bar.
2. **E49 continues** if **L > 0** (and U ≥ +35). 1M measurably beats 500k by an amount that may reach the bar. Next is a brief for parallel search and class-2 changes, with the owner's decision on cores per game. Nothing is built by this story.
3. **Inconclusive** otherwise (L ≤ 0 and U ≥ +35). The note reports and asks the owner: another 400 games on fresh seeds, or close E49.

A printed L of +0, 0 or −0 counts as L ≤ 0. The seed-level interval, the split by seat and by game length, and D3 are reported but do not change the verdict.

## Known limits

- Measured against level 5 itself. Humans and other bots reach other positions.
- Node budgets, not the clock. 500k stands for the server's 1 s by S01d's calibration (close, slightly richer). A speedup of about 2× would bring level 5 to about 1M; a smaller one to somewhere in between, which this run does not measure.
- The root trap filter's cap (`min filterCap (soNodes / 4)`) and the first iteration's window scale with the budget in node mode, unlike the server's clock; that slightly favours the 1M side here.
- 400 games resolve about ±35 Elo, so a gain near the bar may land under rule 3.
- A tournament file does not record `--empty`, `--random` or `--jitter`. A shard file is resumed only by `shard.sh`.

## Reproduce

Each shard's job directory holds `bot-tune` (sha256 above) and `shard.sh` from this directory:

```
offload --where HOST --cpu 3 --mem 3G --est 2h --name e49s01-shardK --dir . -- ./shard.sh FIRST 50
```

`shard.sh FIRST 50` runs

```
./bot-tune tournament m-FIRST.csv --empty --random 3 --jitter 0.15 --first FIRST --seeds 50 search-learned-mlp:1000000 search-learned-mlp:500000 +RTS -N3 -A64m -RTS
```

and then, on prodesk1, over the four files:

```
./bot-tune starts starts.csv --random 3 --first 20001 --seeds 200
./bot-tune elo m-20001.csv m-20051.csv m-20101.csv m-20151.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv
python3 classes.py all.csv search-learned-mlp:1000000   # all.csv: the four files' rows under one header
```

A smoke run on prodesk1 (budgets 10k/5k, two shards of 2 and 1 seeds, then the Elo over both files with clusters and the classes) went through every step.

## Results

### Run (2026-12-19)

Four `offload` jobs, launched at 20:05Z after the pre-registration commit 50b6192 (pushed, draft PR #294), all with exit 0:

| shard | seeds | host | wall time | `m-FIRST.csv` sha256 |
|---|---|---|---|---|
| 1 | 20001–20050 | hp-g6 (`--no-fallback`) | 82 min | `4a758d24…9f063e6c8` |
| 2 | 20051–20100 | hp-g6 (`--no-fallback`) | 82 min | `3f9e291b…bfe3defbf` |
| 3 | 20101–20150 | prodesk2 | 40 min | `98c5365f…1bbb04be` |
| 4 | 20151–20200 | prodesk3 | 40 min | `93f10977…0ad40fb4c` |

Each job's `offload:` lines are in `offload-FIRST.out`. hp-g6 ran two shards at once and took twice as long as the new desktops. The whole match took 82 min of wall clock instead of about 4 h on one host. No pod was used, and nothing heavy ran on prodesk1. All 400 games were played on 200 seeds, with no degenerate seed and no game cut off (`elo.out`). Output: `elo.out`, `classes.out`, and the four CSVs. After the run, the abbreviated starts hash in Method was corrected to end in `…9581c1431c`; the full hash beside it was always right.

**Validity: both checks hold.**
- (a) 134 clusters (at least 25).
- (b) The largest class holds 19 games (4.8%), at most 5% (`classes.out`).

| bot | Elo vs 500k | 95% CI, clusters (rule) | 95% CI, seeds | score |
|---|---|---|---|---|
| `search-learned-mlp:1000000` | **+74** | **+37 … +113** | +37 … +115 | 242/400 (60.5%) |
| `search-learned-mlp:500000` | 0 | — | — | 158/400 (39.5%) |

**Verdict by the committed rule: rule 2, E49 continues.** Rule 1 does not hold: U = +113 is not below +35. Rule 2 holds: L = +37 > 0. 1M nodes per move measurably beats 500k head to head, and the whole interval lies above 0. Even its lower end is just above the +35 bar. Next is a brief for parallel search and class-2 changes, with the owner's decision on cores per game. Nothing is built by this story.

Read alongside the rule (none of this changes the verdict):
- **By seat.** 1M scores 120/200 when it moves first and 122/200 when 500k moves first. The gain does not depend on the seat.
- **By game length** (complete moves < 30 / 30–44 / 45+): 11/14 (79%), 54/80 (68%), 177/306 (58%). It wins in the long games too, unlike E50-S01d's opening-only extra depth, which was even there. The extra depth pays in the middle game and endgame, not only in the opening.
- **Classes counted once:** 58 of 103 won (0.563), about +44 Elo. This is the most conservative reading, and it is still above the bar.
- **Against measurement 1b.** 1b had 500k and 1M about equal against 250k (+119 and +121). Head to head, 1M is +74 above 500k. The two do not contradict each other: each 1b interval is about ±40 wide, and the comparison against a common weaker opponent compresses the gap. Only the head-to-head match answers E49's question.
- **Time per move** (ms, avg / median / p95, three games at once per job, mixed hosts): 1M 2 877 / 2 420 / 7 115; 500k 1 511 / 1 247 / 3 765. These are reported only as cost.

### What this means for the owner (not part of the rule)

- **Speed still buys strength at level 5's budget.** Doubling the nodes per move from about the server's 1 s (500k) to 1M is worth about +74 Elo (+37 … +113). A 2× speedup, or 2 cores searching in parallel at a good efficiency, would reach that point.
- **The decision rule 2 asks for:** how many cores per game the server may give level 5. That sets whether parallel search is worth building, ahead of class-2 single-thread changes. E48-S02's −16% node rate per game at 4 games at once is the cost to weigh.
- **Cheaper alternative, noted only:** simply giving level 5 about 2 s per move would buy the same Elo with no code, at the cost of response time. Whether that is acceptable is a product choice.
- **`offload` with the new machines:** prodesk2 and prodesk3 each played 100 games in 40 min on 3 cores. That is about 2× hp-g6's pace with two jobs on it. A four-shard split brought a ~4 h match down to 82 min. E50-S04 (#280) would automate the split and merge that this run did by hand with `shard.sh`.
