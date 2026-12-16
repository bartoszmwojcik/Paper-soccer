# The opening's ceiling, follow-up with 3 random moves

E50-S01c, epic #266. This is the follow-up that rule 3 of E50-S01b (#274, PR #275, `.ai/specs/research/2026-12-16-opening-confirmation/README.md`) named in advance. It runs before S02 (#268, the book) and S03 (#269). The owner asked on 2026-12-16 (comment on #266) to carry the epic forward.

The sections up to **Decision rule** are committed and pushed before any game of this match is played. **Results** is added after the run.

## Why

S01b measured the deep opening (`search-learned-mlp:250000+open:10:1000000`) at **+44 Elo** against plain level 5 (`search-learned-mlp:250000`) in 400 games that differ (2 random moves from the empty board). Its 95% interval over clusters of starts was **−2 … +86**, so the verdict was **rule 3, not settled**: L ≤ 0, E ≥ +35. The interval is limited by the 29 clusters that 2-move starts allow, not by the games per cluster. S01b's rule 3 named the follow-up, committed before its results:

> 400 more games with **3** random moves (`--random 3`, … several hundred starts), analysed together with these 400 under the same rule, each start its own cluster (the 3-move starts clustered as `starts --random 3` gives them), at about the same cost, before S02. Nothing is built meanwhile.

S01b's results moved the seeds from 9401–9600 to **9601–9800**, because E48-S08 (#276) used seeds from 9401. This note runs exactly that follow-up.

## Method

**Players, jitter and cut-off as in S01 and S01b.** Deep opening `search-learned-mlp:250000+open:10:1000000` (1M nodes for its own first 10 moves after the random start, 250k after), plain level 5 `search-learned-mlp:250000`, node budgets jittered ±15% per move from a seed per game and move, 300-move cut-off.

**Starts: 3 random moves.** Every game starts from the empty board. The first 3 complete moves are uniformly random distinct legal complete moves, seeded per game (`bot-tune tournament --empty --random 3`, the `EmptyRandom` start from S01b; no code change). Both games of a seed share the start, with seats swapped. Seeds **9601–9800**, both seats each: **400 new games**.

- Known before any game (`bot-tune starts --random 3 --first 9601 --seeds 200`, no search involved): **163 distinct starts in 127 clusters**, the largest cluster 4 seeds. A cluster is a start up to its left-right mirror image (`startCluster`), as in S01b.
- With 3 random moves, the side that moves first plays 2 random moves and the other plays 1. Both seats occur equally often, because the seats swap on every seed.

**Pooled analysis (used by the rule).** S01b's 400 games (`oc.csv`, seeds 9201–9400, 29 clusters of 2-move starts) and the 400 new ones (seeds 9601–9800, 127 clusters of 3-move starts) are analysed together. That is 800 games on 400 seeds in **156 clusters**:

```
bot-tune elo oc2.csv oc3.csv --anchor search-learned-mlp:250000 --boot 1000 --clusters starts-pooled.csv
```

`starts-pooled.csv` is S01b's `starts.csv` followed by the rows of the new `starts3.csv`. A 2-move start and a 3-move start never share a cluster label, so S01b's clusters stay exactly as they were, and every 3-move cluster is its own unit. The bootstrap over clusters (`TournamentElo.bootstrapClustered`, unchanged) resamples the 156 clusters with replacement.

**Reported, no rule.**
- The new 400 games alone: Elo, interval over seeds and over its 127 clusters.
- D3 classes (`classes.py` from S01b, unchanged) for the pooled 800 and for the new 400: distinct (seat, winner, length) classes, the largest's share, the classes counted once.
- Score by seat and by game length.
- Time per move.

**Left out on purpose.** S01b's move-agreement diagnostic (`bot-tune agree`, 1.9 h) is not repeated. S01b already showed that once games differ, 1M and 250k disagree on about 47% of opening positions. Repeating it would not change any decision here, so hp-g6's time goes to the match.

**Compute.** One `offload` job on hp-g6, 3 cores (`+RTS -N3 -A64m`), launched from prodesk1 as `claude-admin`. Nothing heavy runs on prodesk1. No pod: `learn/runpod-hours.csv` gains no rows. `bot-tune` is built from this branch (origin/main 9ddff75, with E48 through S07; at a fixed node count the moves are the same as S01b's binary). S01b's match took 4.0 h for the same players: the estimate is 4–5 h, offload's `--est 5h`.

## Decision rule

Committed before any game. E = the deep opening's Elo against plain level 5 in the **pooled 800 games**. (L, U) = its 95% interval from the **bootstrap over the pooled clusters**.

**Validity first**, as in S01b, on the pooled games:

- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the pooled games (40 of 800).

If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides. Rules 1–4 are not applied.

With valid games, rules 1, 2 and 4 are S01b's, unchanged:

1. **The opening route goes ahead** if **L > 0**. Next is either S02 (the book) or the extra opening clock for level 5 that the owner accepted on 2026-12-16. The results section argues which, without deciding for the owner. K = 10 and N1 = 1 000 000 stay the measured point.
2. **No book and no opening clock** if L ≤ 0 and E < +35. S01's +63 and S01b's +44 came from too few distinct openings, not from deeper first moves in general. S02 and S03 stay parked, and the note recommends closing them. The owner decides whether to close E50 or to try another point.
3. **Still not settled** if L ≤ 0 and E ≥ +35. This rule is new here, because S01b's rule 3 named only this one follow-up. With 156 clusters the interval is limited by the games per cluster, not by the openings, so it would take more than 800 more games of this kind to resolve. **No further run at this point (250k against 1M for 10 moves) is recommended.** The note recommends parking S02 and S03. The owner chooses between closing E50 and a run at the server's present budget (`search-learned-mlp:500000+open:10:2000000` against `search-learned-mlp:500000`, S01b's last section), which asks a different question. Nothing is built meanwhile.
4. If U < 0 (the deep opening measurably loses), rule 2 applies, and the note says so. That would point at a problem in the search's first moves, not at the book.

The new games alone, the seed-level interval, the classes counted once and the splits by seat and length are reported but do not change the verdict. If the new 400 alone and S01b's 400 disagree in sign, the note says so, without changing the verdict.

## Known limits

- S01b's limits all still hold: measured against level 5 itself, node counts rather than the clock, random first moves rather than human openings, and level 5's own first move from the empty board is not played.
- Pooling 2-move and 3-move starts mixes two populations of openings. The clustered bootstrap treats each cluster as one draw from a single population of openings a game can reach. A 3-move start is one move further from the empty board, so the deep side's 10 deep moves fall slightly later in the game.
- 3-move starts give the side that moves first one more random move than the other. Seats swap on every seed, so this cancels in the pooled score. The split by seat is reported.
- Lines that transpose after different starts are not caught by the clusters. D3 shows whether that happens.
- A tournament file does not record `--empty`, `--random` or `--jitter`. `oc3.csv` is resumed only by `oc3.sh`, with the same flags.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s01c/job`, holding `bot-tune` built from this branch, `oc3.sh` from this directory, `classes.py` from S01b's directory, and S01b's `starts.csv` and `oc.csv` copied as `starts2.csv` and `oc2.csv`:

```
offload --where hp-g6 --cpu 3 --mem 3G --est 5h --name e50s01c-opening-random3 --dir . -- ./oc3.sh
```

`oc3.sh` writes the new starts, plays the match, pools the files and writes the Elo and the classes:

```
./bot-tune starts starts3.csv --random 3 --first 9601 --seeds 200
./bot-tune tournament oc3.csv --empty --random 3 --jitter 0.15 --first 9601 --seeds 200 search-learned-mlp:250000+open:10:1000000 search-learned-mlp:250000 +RTS -N3 -A64m -RTS
./bot-tune elo oc2.csv oc3.csv --anchor search-learned-mlp:250000 --boot 1000 --clusters starts-pooled.csv
./bot-tune elo oc3.csv --anchor search-learned-mlp:250000 --boot 1000 --clusters starts3.csv
python3 classes.py oc-pooled.csv
python3 classes.py oc3.csv
```

## Results

### Run (2026-12-16)

The match was one `offload` job on hp-g6 with 3 cores (`20261216-141426-e50s01c-opening-random3`). It finished in **1.6 h** with exit 0, much faster than the 4–5 h estimate (S01b: 4.0 h). S01b's binary already had E48 S03–S06; this one adds S07 (the transposition table in ST, #273), a speed-only change: moves at a fixed node count are the same. The shorter run is credited to S07 and to any difference in hp-g6's load between the two runs, which was not measured. An earlier launch of the same job (`20261216-141339-…`) was cancelled about a minute in, because its client was tied to a shell with a 2-hour limit. No result of it was read, and the relaunch started from an empty `oc3.csv`. `bot-tune` is sha256 `19a2f5e3…71e2c8`, built from origin/main 9ddff75 (6400414 adds only this note). The output files are in this directory: `starts3.csv` sha256 `97eccfcd…15223c`, `oc3.csv` `ffbbabe4…568a6266`, `offload.out` (the job's own lines), plus `starts3.out`, `elo-pooled.out`, `elo3.out`, `classes-pooled.out` and `classes3.out`. The pooled files (`starts-pooled.csv` `d518b863…e31337d3`, `oc-pooled.csv` `b7f1b747…f4fa298`) are S01b's files with these appended, as `oc3.sh` builds them, so they are not copied again. All 400 new games were played on 200 seeds, with no degenerate seed and no game cut off. No pod was used.

**Validity: both checks hold** on the pooled 800 games.
- (a) 156 clusters.
- (b) The largest class holds 20 games (2.5%), at most 5% (40).

| games | bot | Elo vs plain level 5 | 95% CI, clusters | 95% CI, seeds | score |
|---|---|---|---|---|---|
| **pooled 800 (rule)** | `search-learned-mlp:250000+open:10:1000000` | **+17** | **−10 … +44** (156 clusters) | −8 … +43 | 420/800 (52.5%) |
| new 400 (3 moves) | same | −9 | −42 … +28 (127 clusters) | −44 … +23 | 195/400 (49%) |
| S01b 400 (2 moves) | same | +44 | −2 … +86 (29 clusters) | +5 … +79 | 225/400 (56%) |

**Verdict by the committed rule: rule 2, no book and no opening clock.** L = −10 ≤ 0 and E = +17 < +35; U = +44 > 0, so rule 4 does not apply. S01's +63 and S01b's +44 came from too few distinct openings, not from deeper first moves in general. S02 (#268) and S03 (#269) stay parked, and **the note recommends closing them**. The owner decides whether to close E50 or to try another point.

**The two halves disagree in sign** (reported, does not change the verdict): +44 on the 29 clusters of 2-move starts, −9 on the 127 clusters of 3-move starts. Their intervals overlap (−2 … +86 and −42 … +28). With 4× as many clusters, the 3-move half is the more reliable of the two, and it shows no gain.

Read alongside the rule (none of this changes the verdict):
- **By seat.** New games: deep opening first 96/200, plain first 99/200. Pooled: 217/400 and 203/400.
- **By game length** (complete moves < 30 / 30–44 / 45+), pooled: 28/43, 100/180, 292/577 (51%). New games: 9/13, 45/90, 141/297 (47%). The deep side wins most of the rare short games. In the long games, which are 72% of all games, it is even.
- **Classes counted once:** pooled 72 of 140 won (0.514, about +10 Elo); new games 44 of 97 (0.454, about −32).
- **D3 classes:** pooled 800 games in 140 classes, the largest 20 (2.5%); new 400 in 97, the largest 16 (4.0%). S01b: 94, largest 15 (3.8%); S01: 38, largest 123 (31%).
- **Time per move** (ms, avg / median / p95, 3 games at once on hp-g6), new games: deep opening 1 271 / 487 / 3 700, plain 493 / 428 / 1 070.

### What this means for the next step (not part of the rule)

- At the measured point (1M nodes for the first 10 own moves against 250k), a deeper opening search is worth about +17 Elo, with an interval that includes zero, once the openings vary. Neither a book nor 4× opening clock is justified by this evidence.
- **The server's budget is at or below this match's 250k.** E48-S08's timed match (#276, `.ai/specs/research/2026-12-16-faster-l5-release/README.md`, "Nodes per move and depth on the clock") measured level 5 on the 1 s clock at a median of **180 139** and a mean of **234 308** nodes per move. The ~519k figure is the benchmark's nodes per *second*, not per move. S01b's last section ("level 5 on the 1 s clock now searches about 500k nodes per move") made that mistake, and this note corrects it. So the plain side of this match (250k ± 15%) is close to what level 5 plays on the server. The deep opening's 1M for the first 10 moves is about 4–5× the server's budget there, i.e. roughly a 4–5 s opening clock, and it measured +17 Elo with an interval that includes 0.
- **What is left for the owner:**
  - close E50 (and S02, S03) as answered: the early game's deficit (measurement 2b) is not cheaply fixed by more opening search at the budget the server actually has;
  - or keep it open for another point (N1 = 2 000 000, or K = 20). This rule recommends neither. A run "at the server's present budget" of 500k against 2M, as S01b's last section proposed, would not be the server's budget: it rests on the per-second figure above, so it is not suggested here.
