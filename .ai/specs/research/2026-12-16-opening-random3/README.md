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

Added after the run.
