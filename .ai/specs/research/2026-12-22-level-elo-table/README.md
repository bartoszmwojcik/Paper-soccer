# One Elo table: the server's levels 1–5 and level 5 with the opening book

E50-S05, issue #281 (epic #266). Owner's scenario, 2026-12-17: build the book at about 8M nodes (S02, #268), then rate it exactly. The target is about ±10 Elo for the book against level 5. The new tournament starts from the empty board, uses node budgets calibrated to the server, and runs spread over the joined machines (S04, #280). The book is released unless it is shown to hurt.

The sections up to **Decision rule** were committed (56e3354) before any game of this run was played. A review of that commit (a separate task, 2026-12-22) led to the next commit, also before any game:
- the rule's interval: over seeds, not over the 29 clusters (Starts, Decision rule);
- more games for the two alpha-beta pairs, and a bound-only report for lopsided pairs;
- the book's sha256 pinned before the first game;
- the merge manifests committed.

**Results** is added after the run. The rule is not amended during the run.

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

- `level5.book` is the S02 build (`.ai/specs/research/2026-12-22-opening-book-build/`), pinned here before the first game:
  - sha256 `14b63feb7be66fe6da8b1ad30a3589e0ee91e1af9ae7a63ea5d591ce738ac0a5`, 459 069 bytes;
  - 22 770 entries of `search-learned-mlp` at 8 000 000 nodes on 10x8.
  - Per own move 1–9: 9, 282, 1 142, 3 849, 8 011, 8 905, 493, 70 and 9 positions, none at move 10. The cut was 0.003 to move 6 and 0.01 from move 7 (S02's record).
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
  - Second seat: its first own move is at ply 3, after level 5's own reply at ply 2. That position is in the book only if the reply is among those the build expanded (the 5 levels under 3 jitter draws each, level 5 among them), so **usually**, not always.

  `book-coverage` counts own moves from the game's start. With 2 random moves, own move 1 is the random one, so the book's first move is own move 2 in both seats.

  With 3 random moves, level 5 + book's own seat would play a random move at ply 2 in the first seat. That leaves the book's tree before the book plays at all, so the match would measure mostly level 5 against itself. There are **56 distinct starts in 29 clusters**: `bot-tune starts --random 2 --first 40001 --seeds 2500`, with the largest cluster 102 seeds. Computed before this commit; it involves no search.
- **The 56 starts are a whole population, not a sample.** Every game, on the server too, passes through one of the 56 positions after 2 complete moves. The match plays all of them: each is drawn about 45 times, and 2 500 seeds miss none (`starts.out`). So the book's average effect over the 56 starts has no sampling error from the choice of starts, only from the games within them. That is the interval from the bootstrap over seeds. The bootstrap over clusters would add a variance between starts that only matters for starts the match did not play, and there are none at R = 2. It is still reported; the review estimated it at about ±20–25 Elo for 5 000 games.
- **Book-tree starts were considered and rejected.** These would start each game from a position the book reaches at level 5's own move 3, which gives hundreds of clusters. But that position comes from the book side's 8M moves against replies drawn from levels 1–5, so it favours the book side before the game begins. Swapping seats cannot cancel that: in the swapped game the book side is out of its book. This was the option the owner chose on 2026-12-22, on my recommendation, before the flaw was found. It is replaced by the reading above, under the owner's instruction to proceed without asking.
- **The ladder pairs: R = 3.** Seeds 43801–47000 give 511 distinct 3-move starts in 257 clusters, the largest 25 seeds (`bot-tune starts --random 3 --first 43801 --seeds 3200`). They do not involve the book. The pairs with levels 1–3 play without jitter, so they need the larger variety of 3-move starts.

`starts.csv` joins both files: one cluster label per seed. A cluster is a start up to its left-right mirror image (`startCluster`).

## Seeds and games

| file | pair | seeds | games | starts |
|---|---|---|---|---|
| `book.csv` | 5 + book – 5 | 40001–42500 | 5 000 | R = 2, jitter ±15% |
| `l4-l5.csv` | 4 – 5 | 44201–44600 | 800 | R = 3, jitter ±15% |
| `l3-l4.csv` | 3 – 4 | 43801–44200 | 800 | R = 3 |
| `l2-l3.csv` | 2 – 3 | 44601–45800 | 2 400 | R = 3 |
| `l1-l2.csv` | 1 – 2 | 45801–47000 | 2 400 | R = 3 |

43001–43800 was the first plan's block for the two alpha-beta pairs. It is not used, because those pairs moved to larger blocks.

**Seed blocks.**
- 40001–47000 is not used by any tournament note or script on any remote branch: `git grep` over every `origin/*` ref for `--first N` and seed ranges in Markdown and shell files, 2026-12-22.
- Earlier blocks: 7001–10200, and 20001–20400 for E49.
- Reserved today: 30001–30999 for S04's tests and 31001–31999 for S02's pilot and the book's jitter draws.
- The 300-move cut-off and the bot seeds are those of every tournament.

**Why these counts.**
- *Book match.* At an even score, an Elo difference of 10 is a score difference of 1.44%. An independent game has a standard deviation of 0.5 points, so ±10 at 95% needs about (1.96 × 0.5 / 0.0144)² ≈ 4 600 games. 5 000 games give about ±9.6 if the games are independent.
- *Clusters.* The interval over the 29 clusters cannot reach ±10 at any number of games: the variance between starts does not shrink with more games. The review estimated it from S01b's data (2-move starts, 29 clusters, a clustered-to-seed width ratio of 1.19 at 400 games) at about ±20–25 Elo for 5 000 games. It is reported, not used (Starts).
- *Ladder pairs.* The issue asks for about ±25 for each pair. 800 games give about ±24 for an even pair. The two alpha-beta pairs are cheap and lopsided: ab2 against ab4 scored 0 of 6 in the smoke run. They get 2 400 games each. A pair is **reported as a bound only** if one side scores under 5% or over 95%: the Bradley–Terry fit then rests on its prior, not on the games. Its Elo difference is "at least D", where D is the Elo of the 5% score, about 510. The table states which pairs are bounds. A level's interval adds up the uncertainty of every pair between it and level 5. No games are added during the run.

**Compute.**
- Each match is one `tune/shard.sh` run (S04) over its seed range: `--cpu 3 --mem 3G --exclude-host prodesk1`. Shards of 100 seeds, 200 games each, go to the free slots of hp-g6, prodesk2, prodesk3 and prodesk4. prodesk1 is left to the game server.
- *Estimate.* In E49-S01, 1M against 500k played 100 games in 40 min on 3 prodesk cores, about 1.2 core-min per game. 500k against 500k costs about 0.8, so the book match is about 70 core-h. The ladder pairs add about 20; the alpha-beta games are a fraction of a search game's cost. In all, about 90 core-h, or about 6–7 h on the 5 slots.
- No pod is used, and `learn/runpod-hours.csv` gains no rows.

## Elo

- **The book.** `bot-tune elo book.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv` gives E, level 5 + book's Bradley–Terry Elo against level 5, with two 95% intervals from 1 000 resamples:
  - over seeds, **used by the rule** (Starts);
  - over clusters of seeds (`TournamentElo.bootstrapClustered`), reported.
- **The table.** `bot-tune elo book.csv l4-l5.csv l3-l4.csv l2-l3.csv l1-l2.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv`, the same two intervals for every level. The table is a ladder: each level is linked to the next by one pair. A level's interval therefore includes the uncertainty of every pair between it and level 5. The book's row in this table is not the rule's: the joint bootstrap resamples all files together, so a resample holds a varying number of the book match's seeds. Only `book.csv` alone decides.
- **The book's hit rate** (reported, no rule). `bot-tune book-coverage level5.book book.csv --who search-learned-mlp:500000+book:level5.book --empty --random 2 --jitter 0.15 --first 40001 --seeds 2500` gives the share of level 5 + book's positions that hit the book at each own move 1–10, counted from the game's start (own move 1 is the random one).
- **Diversity** (as S01b–S01d): the distinct (seat, winner, length) classes of `book.csv` and the share of the largest (`classes.py`, S01b's), and the score of the classes counted once.

## Decision rule

Committed before any game of this run. E = level 5 + book's Elo against level 5. (L, U) = its 95% interval from the **bootstrap over seeds**, as printed by `bot-tune elo` on `book.csv` alone, in whole Elo. A printed U of +0, 0 or −0 counts as U ≥ 0.

**Validity first**, as in S01b–S01d. The book match counts only if both checks hold:
- (a) all 56 starts among its seeds (at least 25 clusters, as before, follows);
- (b) the largest (seat, winner, length) class holds at most 5% of its games (250 of 5 000).

If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides the next step.

With valid games, by the owner's rule of 2026-12-17:

1. **Release route (S03, #269)** unless the interval lies wholly below 0, that is **if U ≥ 0**. S03 then runs its timed guard match on prodesk1 with its own rule, committed before that match. This rule deploys nothing itself.
2. **No release** if **U < 0**: the book measurably hurts. S03 does not run, and the note proposes what to look at (the hit rate, the positions where the book's move loses).

The table, the seat and length splits, the cluster-level interval, the hit rate and the diversity are reported, but they do not change the verdict. If L > 0, the note says that the book is **proven to win** at this precision. If L ≤ 0 ≤ U, it says "not shown to hurt, not proven to win", and the release follows the owner's rule anyway.

## Known limits

- The book match measures level 5 + book against level 5 itself, from random 2-move starts. People and the other levels reach other positions, and the book was expanded for exactly those replies: levels 1–5 under jitter, plus the 7 people's games on the server. The hit rate shows how much of the book these games use.
- Node budgets, not the clock. The book's lookup costs no search, so the clock-based guard match (S03) is where the lookup's cost, start-up and memory are tested.
- The rule's interval treats the 56 starts as the whole population, weighted equally, which is what random 2-move starts give. The server's games weight them differently: people and bots do not choose the first two moves uniformly. A book that helps from some starts and hurts from others could therefore score differently on the server than here. The clustered interval shows how much the effect varies between starts.
- The book covers lines whose reach chance under random bot replies is at least 0.3% from their start (S02's cut). A line outside the book falls back to level 5 at once.
- The ladder pairs use 3-move starts and, with alpha-beta levels, no jitter. Their Elo differences hold under those starts and are not comparable to the 2026-11-30 tournament's.
- A tournament file does not record `--empty`, `--random` or `--jitter`. Each file is resumed only by `run.sh`, which passes the same flags.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s05`, holding `bot-tune` (sha256 above), `level5.book`, `run.sh` and `classes.py` from this directory, and `tune/shard.sh` and `tune/shard-run.py`:

```
nohup ./run.sh > run.log 2>&1 &
```

Committed afterwards: `run.log`, `starts.out`, `starts.csv`, the five match CSVs and their shard manifests (`NAME.manifest.json`: each shard's host, seeds, exit codes and sha256s), and `elo-book.out`, `elo-table.out`, `classes.out` and `coverage.out`.

A smoke run on prodesk1 used the S02 smoke book (3 layers at 20k nodes), budgets of 5 000 nodes and 1–3 seeds per pair. It ran every command of `run.sh` except the sharding (S04 tested `shard.sh` on tournaments):
- the starts;
- `tournament` with the `+book:` player and with an alpha-beta pair at `--random 3`;
- `elo` over several files with the joined starts file;
- `book-coverage`.

It found that `--jitter` is refused for alpha-beta levels, which shaped the pairs above.

## Results

Run 2026-12-23, 18:10–20:02 local time (CET), through `shard.sh` on hp-g6, prodesk2, prodesk3 and prodesk4. The output is in this directory: `run.log`, `starts.out`, `starts.csv`, the five match CSVs with their manifests, `elo-book.out`, `elo-pairs.out` (each ladder pair alone), `elo-table.out`, `classes.out` and `coverage.out`. No pod hours were used.

### Verdict: rule 2, no release

| check | result |
|---|---|
| (a) all 56 starts among the book match's seeds | yes: 56 starts, 29 clusters, largest 102 seeds (`starts.out`) |
| (b) largest (seat, winner, length) class at most 5% | yes: 208 of 5 000 games, 4.2%, in 122 classes (`classes.out`) |
| E, level 5 + book against level 5 | **−24 Elo**, 2 324 / 5 000 (46.5%) |
| (L, U), seed bootstrap, `book.csv` alone | **(−34, −16)** |

The games are valid, and U = −16 < 0. **The book measurably hurts level 5 from these starts**: rule 2 says no release. S03 (#269) does not run its guard match, and nothing is deployed.

Reported, not part of the verdict:
- **Cluster interval:** −56 … +9. Across the 29 start clusters the effect varies widely: from some starts the book helps, from others it hurts. The rule's seed interval treats the 56 starts as the whole population (Known limits).
- **Classes counted once:** the book side wins 67 of 122, about +34. Its losses are concentrated in a few frequent, long classes.
- **By game length:** the book side wins 87% of games under 30 moves (153 games), 51% at 30–44 moves (832), and only 44% of games of 45 moves or more (4 015, 80% of all). The book gives level 5 quick wins in a few lines but worse long games.
- **Time per move:** 783 ms with the book against 1 184 ms for plain level 5, on the same budget. The gap is the book's moves, which cost no search.

### The Elo table (level 5 = 0)

`elo-table.out`: one Bradley–Terry fit over the five files (11 400 games), with the seed interval and, in brackets, the cluster interval.

| bot | server level | Elo | 95% CI (seeds) | 95% CI (clusters) |
|---|---|---|---|---|
| `search-learned-mlp:500000` | 5 | 0 | — | — |
| `search-learned-mlp:500000+book:level5.book` | 5 + book | −24 | −35 … −15 | −58 … +9 |
| `search-access:500000` | 4 | −220 | −252 … −191 | −258 … −189 |
| `ab-retreat4` | 3 | −685 | −749 … −635 | −758 … −627 |
| `ab4` | 2 | −930 | −999 … −876 | −1008 … −868 |
| `ab2` | 1 | −1193 | −1264 … −1135 | −1275 … −1129 |

The ladder's pairs alone (`elo-pairs.out`, seed interval, the stronger side = 0):

| pair | games | stronger side's score | gap | 95% CI |
|---|---|---|---|---|
| L5 – L4 | 800 | 624 (78%) | 220 | 189 … 250 |
| L4 – L3 | 800 | 749 (94%) | 465 | 420 … 519 |
| L3 – L2 | 2 400 | 1 931 (80%) | 246 | 228 … 263 |
| L2 – L1 | 2 400 | 1 966 (82%) | 262 | 244 … 280 |

No pair's score lies above 95%, so every gap is reported as a number, not as a bound. L4 – L3 comes closest (93.6%). Its gap is the widest, and the least precise.

The levels stay ordered with clear gaps: about 220–470 Elo per step, 1 190 from level 1 to level 5 under these starts and budgets. These differences hold for 3-move starts (2-move for the book match) at 500 000 nodes for the search levels. They are not comparable with the 2026-11-30 tournament's.

### The book's hit rate

`coverage.out`: 400 games of level 5 + book on seeds 40001–40200, the sum of four shards (`coverage-HOST.out`, Deviations).

| own move after the start | positions | in book | share |
|---|---|---|---|
| 1 | 400 | 400 | 1.000 |
| 2 | 400 | 398 | 0.995 |
| 3 | 400 | 398 | 0.995 |
| 4 | 400 | 380 | 0.950 |
| 5 | 400 | 335 | 0.838 |
| 6 | 400 | 58 | 0.145 |
| 7 | 400 | 18 | 0.045 |
| 8–10 | 400 each | 0 | 0 |

**A correction to the plan (Starts).** The plan said that own move 1 is the random one. It is not: `jitteredTrace` starts after the random moves, so own move 1 is level 5 + book's first move after the start. Counted from the empty board, that is its own move 2.

The book plays level 5's first 4 moves after the start in nearly every game, and its fifth in 84%. It stops at the sixth, at the edge of the layers built at the 0.003 cut (S02: the 0.01 cut from layer 7 kept only 493, 70 and 9 entries). In these games the book therefore replaces level 5's search for about 5 of its roughly 25 moves per game, which fits the lower time per move.

The people's games were measured in S02 (`2026-12-22-opening-book-build`): the book's first two moves 7/7, the third 1/7, then none.

### Deviations from the plan

- **The hit rate ran on 200 seeds (40001–40200, 400 games), not 2 500, and through offload on prodesk2, not on prodesk1.** `book-coverage` replays each game by search, as heavy as the match itself. A trial on prodesk1 took 5 minutes on a few seeds, too long for a 4-core host that also serves the game. `run.sh` was changed before its coverage step ran (ccab449). The running script was replaced by the same matches plus the new step through `switch.sh`, which waited for the running ladder pair to finish; finished matches were kept. That single job on prodesk2, with 3 cores, replays every game in full (`checkTrace` checks each game against its CSV row): a forecast of about 3.7 h, not the hour estimated. It was stopped after 1.6 h and run again as four offload jobs over the same 200 seeds:
  - hp-g6: 40001–40070, 6 cores;
  - prodesk3: 40071–40120, 4 cores;
  - prodesk2: 40121–40165, 3 cores;
  - prodesk4: 40166–40200, 3 cores.

  Their tables (`coverage-HOST.out`) are summed into `coverage.out`. The hit rate is reported only, so neither the smaller sample nor the split touches the verdict.
- Busy hosts refused shards several times (`run.log`). `shard-run.py` retried each shard elsewhere. Every shard finished with exit code 0 (the manifests).

### What to look at next

The book was built at 8 M nodes, 16 times level 5's budget, yet it plays worse than level 5's own 500 000-node search from these starts. Candidate reasons, none measured here:

1. **Moves made at 8 M nodes do not fit a 500 000-node continuation.** The book leads into positions whose plan the shallower search cannot follow. That would fit "short games won, long games lost".
2. **A few frequent lines lose.** The cluster interval runs from −56 to +9, and the classes counted once favour the book. Per-start scores over `book.csv` would name the starts, and the book moves, where it loses.
3. **The book's last layers.** Layers 7–9 used the 0.01 cut and hold few entries, so the book ends abruptly at the sixth move after the start (layer 7; the hit rate falls from 84% to 15% there).

A next book would be checked per start, before any rebuild.
