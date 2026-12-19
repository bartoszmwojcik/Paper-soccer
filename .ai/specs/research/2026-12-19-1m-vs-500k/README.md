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

**Starts file.** `bot-tune starts starts.csv --random 3 --first 20001 --seeds 200` involves no search, so it was computed before the rule was committed: **161 distinct starts in 134 clusters**, the largest cluster 5 seeds (10 games), sha256 `fab884a1…7f58c1431c` (`fab884a1f919a3991ef5614f38a151180661b8d483216fb03fa71f9581c1431c`). `starts.csv` and `starts.out` are in this directory.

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

Pending: added after the run.
