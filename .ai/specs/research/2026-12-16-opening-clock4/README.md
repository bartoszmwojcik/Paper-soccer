# The opening clock at the server's budget: 4 s for level 5's first 10 moves

E50-S01d, issue #278 (epic #266). The owner approved the run on 2026-12-16: "try the remaining idea with 4s per move". It follows E50-S01b (#274, PR #275, `.ai/specs/research/2026-12-16-opening-confirmation/README.md`) and E50-S01c (PR #277, open when this note was written, `.ai/specs/research/2026-12-16-opening-random3/README.md` on its branch).

The sections up to **Decision rule** were committed and pushed (1f1e3fe) before any game of the match was played. A review of that commit led to the next commit, also before any game: the diagnostic on 30 seeds instead of 60, the calibration's benches one after the other, `--no-fallback`, how L is read, and the caveats on the node comparison. Rules 1 and 2 and the validity checks are unchanged. **Results** is added after the run. The rule is not amended during the run.

## Why

The two earlier runs measured one point: 1M nodes for level 5's first 10 own moves, 250k after, against plain 250k.

- S01b (2 random moves, 29 clusters): **+44, clustered 95% −2 … +86**, rule 3 (not settled).
- S01c (3 random moves, pooled with S01b, 156 clusters): **+17, −10 … +44**, rule 2 (no book, no opening clock). The 3-move games alone gave −9.

Neither is the server's level 5. After E48 (#276) level 5 spends about 500k nodes on a 1 s move (below). The owner's question is whether **4 s** for level 5's first 10 own moves, about 2M nodes, wins at that budget. The opening-only extra clock was accepted as a product choice on 2026-12-16 (brief, Resolved unknowns). It is the cheaper route: S01b's diagnostic found the deeper search disagreeing on about every second opening position, spread over all of them, so a book would have to store them position by position.

## Method

**Players.**
- Deep opening: `search-learned-mlp:500000+open:10:2000000`. That is 2M nodes for its own first 10 moves after the random start, then 500k.
- Plain level 5: `search-learned-mlp:500000`.

Both have the node budget jittered within ±15% per move, drawn from a seed per game and move (`moveSeed`), as in S01, S01b and S01c.

**Starts: 3 random moves.** Every game starts from the empty board. The first 3 complete moves are uniform among the distinct legal complete moves, drawn from the game's seed (`bot-tune tournament --empty --random 3`, S01b's tooling). Then the bots play, with no opening passes. Both games of a seed share the start, with the seats swapped. A rerun gives the same games. Three moves rather than two because S01c showed 3 moves give several times more clusters (127 against 29 for 200 seeds), and the clustered interval is limited by the clusters.

**Seeds and games.** **10001–10200**, both seats per seed: **400 games**. Seeds already used:
- 7001–7200, 9001–9400: S01, S01b and earlier notes.
- 9401–9600: E48-S08 (#276).
- 9601–9800: S01c (#277).
- 9901 and 9902: S01's calibration games.

The coordinator's brief named 9601–9800; S01c had taken them, so this run moved to the next free block. No note, run plan or script on any branch of the repository uses 10001–10200 as game seeds (checked with `git grep` over all remote branches). The 300-move cut-off and the bot seeds are those of every tournament.

**Why node budgets stand for the server's 1 s and 4 s.**
- *On the server.* Level 5 thinks with the clock (`Bot.chooseMoveTimedWith`). It deepens iteration by iteration until 1 s after the request and plays the move of the last iteration that finished in time. So a 1 s move spends about (node rate) × 1 s nodes. E48-S08 (#276) measured that rate on prodesk1 in the server's runtime settings (`-N -A64m`): **519k nodes/s**. That is the bench's total rate: every node searched, over the summed search time.
- *With a node budget.* `search-learned-mlp:N` deepens the same way until N nodes are spent and plays the move of the last iteration finished within N. The bench counts such a search as having spent N (`Bench.spentNodes`).
- So a budget of **500k spends what a 1 s move spends** on the server, and **2M what a 4 s move spends**. The ratio of 4 is exactly the clock ratio the owner asked about, whatever the rate.
- *hp-g6's own rate does not matter.* At a fixed node budget the move is a function of the position, the budget and the seeds, not of the time it takes. hp-g6 only sets how long the job runs. The time-per-move columns in the results are hp-g6's and are reported only as cost.
- *Overheads cancel.* The root trap filter's nodes count towards the budget in both modes. Any work the node counter does not see (move generation outside the search, the clock's own checks) is already inside the measured 519k nodes/s.
- *Jitter stands for the clock.* The ±15% jitter stands for the clock's variation from move to move (load, GC, where the last iteration ends), as in every earlier match.

**A different reading in S01c.** S01c's note reads the server's budget as about 250k, not 500k. It compares the budget N with E48-S08's "nodes per move" on the clock (median 180 139, mean 234 308). Those are the cumulative nodes **of the iteration played**, not the nodes spent: the unfinished last iteration is not in them. The same measure at a 250k budget is much lower. On the 300 positions of the bench corpus, `bench/ref-search-learned-mlp-250000.csv` (committed, from E48-S01) gives a median of **110 229** and a mean of **127 021** for the played iteration, at depth 4.02 on average. The clock's 180k / 234k, at depth 4.29, sits well above a 250k budget by that like-for-like measure. The comparison is close, not exact:
- The corpus positions are drawn from games up to k = 55 after 4 seeded passes, not from this match's games.
- The clock's numbers come from E48-S08's match, with 4 games at once on 4 cores. The runtime-settings note (E48-S02) measured about −16% nodes per second per game at 4 games, so that match spent about 0.84 × 519k ≈ 435k nodes per move. The played-to-spent ratio at 250k on the corpus (110k / 250k = 0.44) gives a similar figure: 180k / 0.44 ≈ 410k.
- A lone game on the server spends about 500k. So this match's plain side is at most about 15% richer than level 5 on a busy server, which does not matter for a 4× ratio.

Written down before the run: the 500k bench's median played-iteration nodes are expected to be above the clock's 180k. This run measures the same quantity at 500k and 2M on the same corpus (`bot-tune bench`, below). The calibration is reported and does not change the verdict.

**Elo.** `bot-tune elo oc.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv`. This gives the deep opening's Bradley-Terry Elo against plain level 5 with two 95% intervals, 1 000 resamples each:
- **over seeds**, as in S01 (reported, not used by the rule);
- **over clusters of seeds** (`TournamentElo.bootstrapClustered`), **used by the rule**. A cluster is a start up to its left-right mirror image (`startCluster`). For 3 moves a mirror pair can land in two clusters (`startCluster`'s note), which only makes the interval less conservative. As in S01b, games from one start are resampled together, and games from different starts are treated as independent.

`starts.csv` comes from `bot-tune starts starts.csv --random 3 --first 10001 --seeds 200`. It involves no search, so it was computed before the rule was committed: **154 distinct starts in 131 clusters**, the largest cluster 6 seeds (12 games), sha256 `deda3040…2f338397` (`deda30403e86aba024397f1a7884268efd505a982ebe33bb36bf70332f338397`).

**Diversity**, reported next to S01, S01b and S01c:
- D1: distinct starts and clusters (above).
- D2: distinct positions where the plain side moves before k = 20, in the games of seeds 10001–10030 (from the diagnostic; S01 and S01b counted 120 games, this run 60).
- D3: distinct (seat, winner, length) classes among the 400 games, the seat being the id that moves first, and the share of the largest (`classes.py`, S01b's). Also the deep opening's share of the classes counted once (reported, no rule).

**Calibration (reported, no rule).** `bot-tune bench corpus.csv --with search-learned-mlp:500000` and `…:2000000` on the bench corpus, one position at a time. The note reports the played iteration's median and mean nodes and its depth, next to the 250k reference and the clock's numbers from E48-S08.

**Diagnostic (reported, no rule).** As in S01b: `bot-tune agree` searches each distinct plain-side position before k = 20 of seeds 10001–10030 with 500k and with 2M nodes, and reports how often the two choose different moves, by k. It runs last, after the Elo and the calibration, on seeds 10001–10030 (60 games, half of S01b's 120). That keeps it under about 1.5 h, within the brief's ~2 h limit for it. S01b's diagnostic took 1.9 h for 811 positions at 250k + 1M on an older binary. Here each position costs 2× the nodes, and 3-move starts give more distinct positions. On 60 seeds it would have taken about 2–4 h.

**Compute.** One `offload` job on hp-g6, 3 cores (`+RTS -N3 -A64m`), launched from prodesk1 as `claude-admin` from `~/e50/s01d/job`. Nothing heavy runs on prodesk1, and the game server is untouched. No pod: `learn/runpod-hours.csv` gains no rows. The binary is `bot-tune` built from origin/main 9ddff75 on prodesk1 (sha256 `19a2f5e3…2271e2c8`), with all of E48's speedups. Estimate: S01c's 250k/1M match with 3 random moves took 1.6 h on hp-g6 with the same engine. Twice the nodes gives about 3.5 h for the match, 0.5 h for the calibration (the two benches one after the other, one core each) and about 1–1.5 h for the diagnostic: about 5–5.5 h (offload's `--est 6h`; the default timeout is 4× that). The job runs with `--no-fallback`: hp-g6 is a laptop, and without the flag a loss of mains power would rerun the whole job on prodesk1. If it exits with 75 (power lost), it is relaunched on hp-g6, and the tournament resumes from the games already in `oc.csv`.

## Decision rule

Committed before any game. E = the deep opening's Elo against plain level 5. (L, U) = its 95% interval from the **bootstrap over clusters**, as printed by `bot-tune elo` (whole Elo). A printed L of +0, 0 or −0 counts as L ≤ 0. This run is analysed alone. It is not pooled with S01b or S01c, which measured another budget.

**Validity first.** The games count as differing if both of these hold, as in S01b:
- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the games (20 of 400).

If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides the next step. Rules 1 and 2 are not applied.

With valid games:

1. **The release route goes ahead** if **L > 0**. A deeper search in level 5's first 10 own moves wins at the server's budget, in games that differ. Next is a timed match story, like S03 (#269) but for the clock instead of the book. Level 5 with about 4 s for its first 10 own moves plays today's level 5 on the server's clock, with a release rule committed before the match. The results section proposes that story and the exact clock change. Nothing is built or deployed by this story.
2. **No opening clock** if **L ≤ 0**. The opening program stops at "not proven". A deeper opening search has not been shown to win:
   - at 1M against 250k (S01b, S01c, pooled +17, −10 … +44);
   - nor at 2M against 500k, the owner's 4 s at the server's budget (this run).

   S02 (#268, the book) and S03 (#269) stay parked, and the note recommends closing them with E50. This run proposes no further follow-up; another point is run only if the owner asks for it. If U < 0 (the deep opening measurably loses), this rule applies too, and the note says so.

This is the third test of the opening idea (S01b, S01c, S01d), each with its own 95% rule. Rule 1 releases nothing by itself: it only starts a timed match with its own committed release rule.

The seed-level interval, the classes counted once, the splits by seat and length, D2, the calibration and the diagnostic are reported, but they do not change the verdict.

## Known limits

- Measured against level 5 itself. Humans and other bots reach other positions, so the gain may differ there.
- Node budgets, not the clock. The transfer rests on the server's rate (519k nodes/s on an idle prodesk1). Under load, a 1 s move spends fewer nodes, but the ratio between 4 s and 1 s stays 4. The timed release match (rule 1) is where the clock itself is tested.
- Random first moves are not the server's openings. A human's first moves are not uniform, and level 5's own first move from the empty board is not played here. On the server, the extra clock would also cover that move.
- 3-move starts give the side that moves first one more random move than the other. Seats swap on every seed, so this cancels in the score. The split by seat is reported.
- Lines that transpose after different starts are not caught by the clusters. D3 shows whether that happens.
- Node mode and clock mode differ in two settings that scale with the budget:
  - The root trap filter gives up after `min filterCap (soNodes / 4)` nodes (`Search.safeRootMoves`). That is 125k at 500k and 300k at 2M; on the server it is 300k at every move. In this match the plain side's filter gives up sooner than the server's, and sooner than the deep side's in the opening. That slightly favours the deep side, which the server would not do. It is probably rare in the opening, where a goal is seldom reachable.
  - The first iteration's threat-check window is 20 × the budget in nodes (`soFirst`). On the server it is 5 s, half the cap, at 1 s and at 4 s alike.

  The timed release match (rule 1) is where both get tested.
- 400 games resolve about ±35 Elo. A real gain below about +35 may land under rule 2.
- A tournament file does not record `--empty`, `--random` or `--jitter`. `oc.csv` is resumed only by `oc.sh`, with the same flags.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s01d/job`, holding `bot-tune` built from origin/main 9ddff75, plus `oc.sh` and `classes.py` from this directory and `corpus.csv` (`bench/corpus.csv`):

```
offload --where hp-g6 --no-fallback --cpu 3 --mem 3G --est 6h --name e50s01d-opening-clock4 --dir . -- ./oc.sh
```

`oc.sh` writes the starts, plays the match, computes the Elo and the classes, then runs the calibration and the diagnostic:

```
./bot-tune starts starts.csv --random 3 --first 10001 --seeds 200
./bot-tune tournament oc.csv --empty --random 3 --jitter 0.15 --first 10001 --seeds 200 search-learned-mlp:500000+open:10:2000000 search-learned-mlp:500000 +RTS -N3 -A64m -RTS
./bot-tune elo oc.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv
python3 classes.py oc.csv
./bot-tune bench corpus.csv --with search-learned-mlp:500000 --out bench-500k.csv +RTS -N1 -A64m -RTS
./bot-tune bench corpus.csv --with search-learned-mlp:2000000 --out bench-2m.csv +RTS -N1 -A64m -RTS
./bot-tune agree agree.csv oc.csv --who search-learned-mlp:500000 --deep search-learned-mlp:2000000 --kmax 20 --first 10001 --seeds 30 --empty --random 3 --jitter 0.15 +RTS -N3 -A64m -RTS
```

A smoke run of `oc.sh` on prodesk1, with the budgets divided by 100 and 2 seeds, went through every step (exit 0, 29 s).

## Results

### Run (2026-12-16)

The run was one `offload` job on hp-g6, 3 cores, `--no-fallback`. It started at 17:27Z, after 4c174bd, and finished in **4.1 h with exit 0**: the match took about 3.5 h, the calibration 16 min and the diagnostic 20 min. `bot-tune` is sha256 `19a2f5e3…2271e2c8`, built from origin/main 9ddff75.

The output files are all in this directory:
- `starts.csv` sha256 `deda3040…2f338397`, the same as pinned before the run;
- `oc.csv` `fa85047f…e849fbb7`, `bench-500k.csv` `df9c3890…d78f6067`, `bench-2m.csv` `d395aef6…08206733`, `agree.csv` `c38730ef…77b60b71`;
- plus `starts.out`, `elo.out`, `classes.out`, `bench-500k.out`, `bench-2m.out`, `agree.out` and `offload.out`.

All 400 games were played on 200 seeds, with no degenerate seed and no game cut off. No pod was used, and nothing heavy ran on prodesk1.

**Validity: both checks hold.**
- (a) 131 clusters (at least 25).
- (b) The largest class holds 14 games (3.5%), at most 5%.

| bot | Elo vs plain level 5 | 95% CI, clusters (rule) | 95% CI, seeds | score |
|---|---|---|---|---|
| `search-learned-mlp:500000+open:10:2000000` | **+30** | **−5 … +66** | −2 … +65 | 217/400 (54%) |
| `search-learned-mlp:500000` | 0 | — | — | 183/400 (46%) |

**Verdict by the committed rule: rule 2, no opening clock.** L = −5 ≤ 0. U = +66 > 0, so the deep opening does not measurably lose either. The opening program stops at **"not proven"**. A deeper search in level 5's first 10 own moves has not been shown to win:
- at 1M against 250k (S01b, S01c: pooled +17, −10 … +44);
- nor at 2M against 500k, the owner's 4 s at the server's budget (this run: +30, −5 … +66).

S02 (#268, the book) and S03 (#269) stay parked, and this note recommends closing them with E50. No further follow-up is proposed; another point is run only if the owner asks.

Read alongside the rule (none of this changes the verdict):
- **The point estimates.** S01b gave +44 and this run +30, but S01c's 3-move games alone gave −9. Pooled at 1M/250k the estimate is +17, and here it is +30. A real gain of about +20 to +30 Elo is plausible. But 400 games cannot resolve a gain this small, as the Known limits anticipated: it would take about 1 600 games in all at this point to separate +30 from 0.
- **By seat.** The deep opening scores 99/200 when it moves first and 118/200 when plain level 5 moves first.
- **By cluster.** The deep opening scores more than half in 45 of the 131 clusters, exactly half in 55, and less than half in 31.
- **By game length** (complete moves < 30 / 30–44 / 45+): 16/18 (89%), 50/83 (60%), 151/299 (51%). As in S01c, the deep side wins most of the rare short games. In the long games, which are 75% of all games, it is even.
- **Classes counted once:** 55 of 105 won (0.524), about +17 Elo.
- **Time per move** (ms, avg / median / p95, 3 games at once on hp-g6): deep opening 2 426 / 918 / 7 064, of which its first 10 own moves 5 051 / 4 823 / 8 008; plain 933 / 834 / 1 992. On hp-g6, 500k nodes take about as long as a second does on the server, which is a coincidence of rates and does not matter at fixed nodes.

### Calibration: a 500k budget is close to the server's 1 s

The played iteration's cumulative nodes and its depth, on the 300 positions of the bench corpus, one position at a time:

| | played iteration, nodes median | mean | depth mean | depth ≥ 6 |
|---|---|---|---|---|
| budget 250k (`bench/ref-search-learned-mlp-250000.csv`) | 110 229 | 127 021 | 4.02 | 49 (16%) |
| **budget 500k** (`bench-500k.csv`) | **202 921** | **234 376** | **4.43** | 76 (25%) |
| budget 2M (`bench-2m.csv`) | 800 677 | 839 184 | 5.23 | 142 (47%) |
| server clock 1 s, E48-S08 (`l5-new`, match positions) | 180 139 | 234 308 | 4.29 | 22.8% |

The expectation written down before the run holds: the 500k median, 203k, is above the clock's 180k. The 500k mean of 234 376 is almost exactly the clock's 234 308. By the like-for-like measure, **a 500k budget is close to, and slightly richer than, level 5 on the server's 1 s clock**: depth 4.43 against 4.29, and depth ≥ 6 on 25% of the positions against 22.8%. The caveats of the Method section still apply: corpus positions rather than match positions, and clock figures from 4 games at once. A 250k budget plays well below it. S01c's reading (≈250k) compared the budget with the played iteration's nodes, so it understated the server's budget by about half. The 2M budget, the 4 s of the opening, gains about 0.8 of a complete move of depth on average over 500k.

### Diversity

| | S01 | S01b (2 moves) | S01c (3 moves) | S01d (3 moves, this run) |
|---|---|---|---|---|
| D1 starts / clusters (200 seeds) | 1 / 1 | 54 / 29 | 163 / 127 | **154 / 131** |
| D2 plain side's positions before k = 20, distinct | 40 of 1 200 (120 games) | 811 of 1 199 (120 games) | — | **558 of 600 (60 games)** |
| D3 (seat, winner, length) classes in 400 games | 38, largest 31% | 94, largest 3.8% | 97, largest 4.0% | **105, largest 3.5%** |

### Diagnostic: 2M against 500k on the plain side's positions

The positions are those of seeds 10001–10030, k < 20 after the start: 558 distinct positions. The two searches choose different moves on **47.5%** of them (47.3% weighted by games). That is the same share as S01b's 1M against 250k (47.5%). By k it is 28–56% before k = 12 (lowest at k = 10, 28%), then a step up to 48–63% from k = 12 on (`agree.out`). So the 4× deeper search still changes about every second move in the opening. Over 400 games, that bought +30 Elo with an interval that includes 0.

### What this means for the owner (not part of the rule)

- **The opening program stops at "not proven".** Three runs with differing games measured a deeper opening search: S01b at +44, S01b and S01c pooled at +17, and this run at +30. None of the intervals excludes zero. This includes the owner's 4 s at the server's real budget. Neither a book (S02) nor an opening clock is justified by this evidence. The recommendation is to close S02 (#268), S03 (#269) and E50 (#266) as answered, unless the owner wants more games at this point.
- **If the owner wants to resolve a ~+30 gain**, it would take about 1 200 more games at 2M/500k (about 11 h on hp-g6, 1 600 in all), or a timed match on the server itself. This note does not recommend it: by measurement 2b, a perfect opening would recover at most about a third of level 5's early deficit (0.09 of a score gap of 0.30 by k = 10).
- **A correction for S01c's note** (PR #277, still open): the server's level 5 is at about 500k nodes per move, not 250k (calibration above). S01c's verdict does not change, because it measured 1M against 250k, whatever the server's budget is.
- **No release story is proposed.** Rule 1 did not pass. For the record, the change it would have needed is small. `Api.botRequest` would pass level 5 a `scTimeMs` of 4000 instead of 1000 while the bot's own move index, ``grMove g `div` 2``, is below 10. `matchRequest` would do the same with ``mrMove m `div` 2``, minus the random opening's moves of a bot series if only the bot's own moves should count. A `SearchConfig` field such as `scOpening = Just (10, 4000)` would carry that. The `Thinker` type and `chooseMoveTimedWith` stay unchanged, since 4 s is below the 10 s cap.
