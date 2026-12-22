# One Elo table: the server's levels 1–5 and level 5 with the opening book

E50-S05, issue #281 (epic #266). Owner's scenario, 2026-12-17: build the book at about 8M nodes (S02, #268), then rate it exactly. The target is about ±10 Elo for the book against level 5. The new tournament starts from the empty board, uses node budgets calibrated to the server, and runs spread over the joined machines (S04, #280). The book is released unless it is shown to hurt.

The sections up to **Decision rule** are committed before any game of this run is played. **Results** is added after the run. The rule is not amended during the run.

## Why

- The last tournament (`.ai/specs/research/2026-11-30-bot-tournament/`) rated older bots on an older engine, from 4 random opening passes, where a book from the empty board does not apply. Today's levels have no common scale.
- Step 1 measured a deeper opening four times. Every result was positive and none was proven: +17 … +44 Elo, and every interval includes 0 (S01, S01b, S01c, S01d).
- The book (S02) plays the move of an 8M-node search in level 5's first moves. That is 16× the server's level 5 and deeper than any step-1 run (2M). This note measures what it is worth from the empty board.

## Players

The server's five public levels (`Bot.levels`) and level 5 with the book:

| id in the files | level | how it plays here |
|---|---|---|
| `ab2` | 1 | alpha-beta at depth 2, as on the server |
| `ab4` | 2 | alpha-beta at depth 4, as on the server |
| `ab-retreat4` | 3 | alpha-beta with the retreat evaluation at depth 4, as on the server |
| `search-access:500000` | 4 | the search with the access evaluation, 500k nodes per move |
| `search-learned-mlp:500000` | 5 | the search with the it08 MLP, 500k nodes per move |
| `search-learned-mlp:500000+book:level5.book` | 5 + book | in a book position the book's move; otherwise level 5 exactly |

- `level5.book` is the S02 build (`.ai/specs/research/2026-12-22-opening-book-build/`). Its sha256 is recorded in that note and again in Results.
- The binary is `bot-tune` built on prodesk1 from the E50 branch at 44e2cc0: origin/main efc3d9a plus S04 (#301) and S02 (#302). Its sha256 is `14535e91…6c43ded` (`14535e9171623ec5ce81a8db204e6be91a91aaf68917bb638582aa7376c43ded`). It plays the levels exactly as main does (the next section).

## Budgets: calibrated to the server's 1 s on prodesk1

The server's levels 4 and 5 think on the clock (`Bot.chooseMoveTimed`): they keep deepening for 1 s and play the move of the last iteration that finished. At a node budget N, a level deepens the same way until N nodes are spent. So the budget that stands for the server's 1 s is the node rate of an idle prodesk1 in the server's runtime settings (`-N -A64m`), times 1 s. This is the calibration of S01d (#279) and E48-S08 (#276).

Measured today with this binary on prodesk1, one search at a time, `bot-tune bench bench/corpus.csv --with LEVEL:250000 --check bench/ref-LEVEL-250000.csv +RTS -N -A64m -RTS`:

| level | total nodes/s | median per position | checksum |
|---|---|---|---|
| `search-access` (4) | 524 633 | 642 262 | `ae3b6f51132c9d18`, identical to the reference |
| `search-learned-mlp` (5) | 525 751 | 631 458 | `b91caeb2cb8e9026`, identical to the reference |

- Both levels spend about 525k nodes in 1 s, so both play at **500k**. S01d used the same figure for level 5 (519k nodes/s in E48-S08).
- The identical checksums show that this binary searches exactly as main's at both levels. The merged S02 and S04 code changes no search.
- The depth levels (1–3) keep their depth, as the issue says.
- **Jitter:** every move's node budget lies within ±15% of the nominal, drawn from a seed per game and move (`OpeningMatch.moveSeed`). It stands for the clock's variation from move to move. `bot-tune` refuses jitter when either side is an alpha-beta level, which has no node budget, so the pairs with levels 1–3 play without it. Those games still differ by their start, and the alpha-beta levels break ties with the game's seed.

At a node budget the move depends only on the position, the budget and the seeds, never on the host. Any joined host plays the same games (S04 checked this byte for byte), and the time columns are reported only as cost.

## Starts

Every game starts from the empty board. The first R complete moves are uniform among the distinct legal complete moves, drawn from the game's seed (`tournament --empty --random R`, S01b's tooling). Both games of a seed share the start, with the seats swapped.

- **The book match: R = 2.** With 2 random moves every start lies in the book's exhaustive plies (S02 builds every position of plies 0–2). Level 5 + book then plays its book move from its first own move in either seat:
  - First seat: its first own move is at ply 2, which is exhaustive in the book.
  - Second seat: its first own move is at ply 3, after level 5's own reply at ply 2. The book expanded that reply under 3 jitter draws.

  With 3 random moves, level 5 + book's own seat would play a random move at ply 2 in the first seat. That leaves the book's tree before the book plays at all, so the match would measure mostly level 5 against itself. There are **56 distinct starts in 29 clusters**: `bot-tune starts --random 2 --first 40001 --seeds 2500`, with the largest cluster 102 seeds. Computed before this commit; it involves no search.
- **The ladder pairs: R = 3**, 482 distinct starts in 257 clusters over seeds 43001–44600 (largest cluster 17 seeds). They do not involve the book. The pairs with levels 1–3 play without jitter, so they need the larger variety of 3-move starts.

`starts.csv` joins both files: one cluster label per seed. A cluster is a start up to its left-right mirror image (`startCluster`).

## Seeds and games

| file | pair | seeds | games | starts |
|---|---|---|---|---|
| `book.csv` | 5 + book – 5 | 40001–42500 | 5 000 | R = 2, jitter ±15% |
| `l4-l5.csv` | 4 – 5 | 44201–44600 | 800 | R = 3, jitter ±15% |
| `l3-l4.csv` | 3 – 4 | 43801–44200 | 800 | R = 3 |
| `l2-l3.csv` | 2 – 3 | 43401–43800 | 800 | R = 3 |
| `l1-l2.csv` | 1 – 2 | 43001–43400 | 800 | R = 3 |

**Seed blocks.**
- 40001–44600 is not used by any tournament note or script on any remote branch: `git grep` over every `origin/*` ref for `--first N` and seed ranges in Markdown and shell files, 2026-12-22.
- Earlier blocks: 7001–10200, and 20001–20400 for E49.
- Reserved today: 30001–30999 for S04's tests and 31001–31999 for S02's pilot and the book's jitter draws.
- The 300-move cut-off and the bot seeds are those of every tournament.

**Why these counts.**
- *Book match.* At an even score, an Elo difference of 10 is a score difference of 1.44%. An independent game has a standard deviation of 0.5 points, so ±10 at 95% needs about (1.96 × 0.5 / 0.0144)² ≈ 4 600 games. 5 000 games give about ±9.6 if the games are independent.
- *Clusters.* The rule uses the interval over 29 clusters. With 2-move starts it can be wider, by as much as the book's effect differs from one start to another. S01b (also 2 random moves, 29 clusters) had a clustered interval about 1.25× the independent one; at that ratio 5 000 games give about ±12. This is the precision the owner's ±10 can reach with starts the book covers. The note reports both intervals.
- *Ladder pairs.* 800 games give about ±24 Elo for an even pair, or the issue's ±25 per level. A lopsided pair (a score near 0 or 1) gives a wider interval. Each pair's score is reported, and a pair whose interval is wider than ±25 is named in Results. No games are added during the run.

**Compute.**
- Each match is one `tune/shard.sh` run (S04) over its seed range: `--cpu 3 --mem 3G --exclude-host prodesk1`. Shards of 100 seeds, 200 games each, go to the free slots of hp-g6, prodesk2, prodesk3 and prodesk4. prodesk1 is left to the game server.
- *Estimate.* In E49-S01, 1M against 500k played 100 games in 40 min on 3 prodesk cores, about 1.2 core-min per game. 500k against 500k costs about 0.8, so the book match is about 70 core-h. The ladder pairs add about 20. In all, about 90 core-h, or about 6–7 h on the 5 slots.
- No pod is used, and `learn/runpod-hours.csv` gains no rows.

## Elo

- **The book.** `bot-tune elo book.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv` gives E, level 5 + book's Bradley–Terry Elo against level 5, with two 95% intervals from 1 000 resamples:
  - over seeds (reported);
  - over clusters of seeds (`TournamentElo.bootstrapClustered`), **used by the rule**.
- **The table.** `bot-tune elo book.csv l4-l5.csv l3-l4.csv l2-l3.csv l1-l2.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv`, the same two intervals for every level. The table is a ladder: each level is linked to the next by one pair. A level's interval therefore includes the uncertainty of every pair between it and level 5.
- **The book's hit rate** (reported, no rule). `bot-tune book-coverage level5.book book.csv --who search-learned-mlp:500000+book:level5.book --empty --random 2 --jitter 0.15 --first 40001 --seeds 2500` gives the share of level 5 + book's positions that hit the book at each own move 1–10.
- **Diversity** (as S01b–S01d): the distinct (seat, winner, length) classes of `book.csv` and the share of the largest (`classes.py`, S01b's), and the score of the classes counted once.

## Decision rule

Committed before any game of this run. E = level 5 + book's Elo against level 5. (L, U) = its 95% interval from the **bootstrap over clusters**, as printed by `bot-tune elo` on `book.csv` alone, in whole Elo. A printed U of +0, 0 or −0 counts as U ≥ 0.

**Validity first**, as in S01b–S01d. The book match counts only if both checks hold:
- (a) at least 25 clusters among its seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of its games (250 of 5 000).

If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides the next step.

With valid games, by the owner's rule of 2026-12-17:

1. **Release route (S03, #269)** unless the interval lies wholly below 0, that is **if U ≥ 0**. S03 then runs its timed guard match on prodesk1 with its own rule, committed before that match. This rule deploys nothing itself.
2. **No release** if **U < 0**: the book measurably hurts. S03 does not run, and the note proposes what to look at (the hit rate, the positions where the book's move loses).

The table, the seat and length splits, the seed-level interval, the hit rate and the diversity are reported, but they do not change the verdict. If L > 0, the note says that the book is **proven to win** at this precision. If L ≤ 0 ≤ U, it says "not shown to hurt, not proven to win", and the release follows the owner's rule anyway.

## Known limits

- The book match measures level 5 + book against level 5 itself, from random 2-move starts. People and the other levels reach other positions, and the book was expanded for exactly those replies: levels 1–5 under jitter, plus the 7 people's games on the server. The hit rate shows how much of the book these games use.
- Node budgets, not the clock. The book's lookup costs no search, so the clock-based guard match (S03) is where the lookup's cost, start-up and memory are tested.
- 29 clusters: a few starts where the book helps or hurts a lot weigh heavily in the clustered interval. That is also why the precision target is "about" ±10.
- The book covers lines whose reach chance under random bot replies is at least 0.3% from their start (S02's cut). A line outside the book falls back to level 5 at once.
- The ladder pairs use 3-move starts and, with alpha-beta levels, no jitter. Their Elo differences hold under those starts and are not comparable to the 2026-11-30 tournament's.
- A tournament file does not record `--empty`, `--random` or `--jitter`. Each file is resumed only by `run.sh`, which passes the same flags.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s05`, holding `bot-tune` (sha256 above), `level5.book`, `run.sh` and `classes.py` from this directory, and `tune/shard.sh` and `tune/shard-run.py`:

```
nohup ./run.sh > run.log 2>&1 &
```

A smoke run on prodesk1 used the S02 smoke book (3 layers at 20k nodes), budgets of 5 000 nodes and 1–3 seeds per pair. It ran every command of `run.sh` except the sharding (S04 tested `shard.sh` on tournaments):
- the starts;
- `tournament` with the `+book:` player and with an alpha-beta pair at `--random 3`;
- `elo` over several files with the joined starts file;
- `book-coverage`.

It found that `--jitter` is refused for alpha-beta levels, which shaped the pairs above.

## Results

Added after the run.
