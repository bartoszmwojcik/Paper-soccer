# The opening's ceiling, confirmed with games that differ

E50-S01b, issue #274 (epic #266), before S02 (#268, the book). It checks the result of E50-S01 (#267, PR #271, `.ai/specs/research/2026-12-15-opening-ceiling/README.md`) with games that actually differ. The owner approved the run on 2026-12-16.

The sections up to **Decision rule** were committed and pushed (fd2d5f0) before any game of the match was played. The review amended rule 3's follow-up and a few clarifications while the match ran, before any Elo or class count was computed (the commit after fd2d5f0 that touches this file; the only results seen by then were the progress lines of the first games in the job log); rules 1, 2 and the validity checks are unchanged. **Results** is added after the run.

## Why

S01 measured the deep opening (`search-learned-mlp:250000+open:10:1000000`: 1M nodes for its own first 10 moves, 250k after) at **+63 Elo (+37 … +92)** against plain level 5 (`search-learned-mlp:250000`) from the empty board, both with node budgets jittered by ±15% per move. By its rule 1 that means "build the book". But the games barely varied:

- From the empty board the jitter seldom changes a move. The plain side's 1 200 positions before k = 20 in 120 games were only **40 distinct**.
- The 400 games fell into **59 (seat, winner, length) classes** when the seat is the file's column order. Counted by who actually moves first (`classes.py`, this note's definition), they fall into **38 classes**, and the largest, the deep opening moving first and winning in 61 moves, holds **123 games (31%)**.
- Counting each class once gave about **−30 Elo (−129 … +66)** (59 classes; with 38 classes, 18 won, about −18). The bootstrap over seeds treated near-copies of a few games as independent, so its interval was far narrower than the evidence.

So S01 showed that the deep opening wins this one matchup from this one start. It did not show that a deeper search in the first moves wins in general, and a book or extra opening clock is worth building only if it does.

## Method

**Players, as in S01.** Deep opening `search-learned-mlp:250000+open:10:1000000`, plain level 5 `search-learned-mlp:250000`. Both have their node budget jittered within ±15% per move, drawn from a seed per game and move (`moveSeed`). The deep side's first 10 moves are its own first 10 moves after the random start.

**What makes the games differ: 2 random moves.** Every game starts from the empty board. The first 2 complete moves (one per side) are chosen uniformly among the distinct legal complete moves, by a SplitMix generator seeded with the game's seed (`bot-tune tournament --empty --random 2`, new in this story: `PaperSoccer.OpeningMatch.EmptyRandom`, `randomStart`). Then the bots play. There are no opening passes. Both games of a seed share the start, with the seats swapped. A rerun gives the same games.

- Why 2 and not 1. With 1 random move, the first player's random move leaves only 8 starts, and the second player's first move is the bot's from those 8. With 2 moves (one per side) there are 8 × 7 = 56 starts, 29 up to the left-right mirror. Neither side plays a book-like first move from a fixed position, so both seats vary.
- What this leaves out. Neither bot plays from the empty board itself, so S01's k = 0 move (250k opens `NW`, 1M opens `N`) is not measured here. A book or an opening clock would cover that one position anyway. This run asks the wider question: does a deeper search in the first 10 moves win across many openings?

**Seeds and games.** Fresh seeds **9201–9400** (7001–7200 and 9001–9200 were used before), both seats per seed: **400 games**. The 300-move cut-off and the bot seeds are those of every tournament.

**Elo.** `bot-tune elo oc.csv --anchor search-learned-mlp:250000 --boot 1000 --clusters starts.csv`. This gives the Bradley-Terry Elo of the deep opening against plain level 5 with two 95% intervals, 1 000 resamples each:

- **over seeds**, as in S01 (reported, not used by the rule);
- **over clusters of seeds** (new in this story, `TournamentElo.bootstrapClustered`), **used by the rule**. A cluster is a start up to its left-right mirror image (`startCluster`: the board and both goals are symmetric about the middle column). Each resample draws as many clusters as there are, with replacement, and counts every game of a drawn cluster's seeds. Games from one start share their first moves and, as S01 showed, often whole lines, so they are not independent. Games from different starts are treated as independent. With one cluster per seed it is exactly the old bootstrap (test).

`starts.csv` comes from `bot-tune starts starts.csv --random 2 --first 9201 --seeds 200`: the seed, its 2 random moves and its cluster.

**Diversity: do the games differ now?** Reported next to S01's numbers. Two of them are a validity check (below).

- D1. Distinct starts and clusters among the 200 seeds (`starts`). Known before any game, since it involves no search: **54 distinct starts, 29 clusters**, the largest cluster 13 seeds (26 games); S01 had 1 start.
- D2. Distinct positions where the plain side moves before k = 20, in the games of seeds 9201–9260 (`bot-tune agree`, 120 games, as S01: 40 of 1 200). k counts complete moves after the random start.
- D3. Distinct (seat, winner, length) classes among the 400 games, the seat being the id that moves first, and the share of the largest (`classes.py`; S01 by the same count: 38 classes, largest 123 games = 31%). Also, as in S01, the deep opening's share of the classes counted once (reported, no rule).

**Diagnostic (reported, no rule).** As in S01, `bot-tune agree` searches each distinct plain-side position before k = 20 of seeds 9201–9260 with 250k and with 1M nodes, and reports how often the two choose different moves, by k.

**Compute.** One `offload` job on hp-g6, 3 cores (`+RTS -N3 -A64m`), launched from prodesk1 as `claude-admin`. Nothing heavy runs on prodesk1 (E48-S07 benchmarks there; the game server is untouched). No pod: `learn/runpod-hours.csv` gains no rows. The binary is built from this PR on origin/main with E48's speedups up to S06, which leave every move at a fixed node count unchanged. S01's match took 6.3 h with the older engine, the diagnostic 1.9 h. No deep first move from the empty board (S01's slowest, up to 76 s) is played here. The estimate is 4–6 h in total (the first games ran at about 40 s each with 3 at once: about 4.5 h for the match, 1 h for the diagnostic), within the 6–8 h the owner approved; offload's `--est 5h`.

## Decision rule

Committed before any game. E = the deep opening's Elo against plain level 5. (L, U) = its 95% interval from the **bootstrap over clusters**.

**Validity first.** The games count as differing if both of these hold:

- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the games (20 of 400).

If either fails, the run gives **no verdict**. The note says which check failed, and the owner decides the next step. Rules 1–4 are not applied. Check (a) is nearly settled by D1 (29 clusters) and fails only if whole clusters drop out as degenerate; (b) is the real test of whether the games differ.

With valid games:

1. **The opening route goes ahead** if **L > 0**. S01's gain holds in games that differ. Next is either S02 (the book) or the extra opening clock for level 5 that the owner accepted on 2026-12-16. The results section argues which, without deciding for the owner. K = 10 and N1 = 1 000 000 stay the measured point.
2. **No book and no opening clock** if L ≤ 0 and E < +35. S01's +63 came from its few lines, not from deeper first moves in general. S02 and S03 stay parked, and the note recommends closing them. The owner decides whether to close E50 or to try another point (N1 = 2 000 000, or K = 20).
3. **Not settled** if L ≤ 0 and E ≥ +35. The gain may be real but smaller than this run resolves. More games from the same 2-move starts would not help much: 200 seeds already reach 54 of the 56 starts, and the clustered interval is limited by the 29 clusters, not by games per cluster. The note therefore recommends 400 more games with **3** random moves (`--random 3`, seeds 9401–9600, several hundred starts), analysed together with these 400 under the same rule, each start its own cluster (the 3-move starts clustered as `starts --random 3` gives them), at about the same cost, before S02. Nothing is built meanwhile.
4. If U < 0 (the deep opening measurably loses), rule 2 applies, and the note says so. That would point at a problem in the search's first moves, not at the book.

The seed-level interval, the classes-once estimate, D2 and the diagnostic are reported but do not change the verdict.

## Known limits

- Measured against level 5 itself. Humans and other bots reach other positions, so the gain may differ there.
- Node counts, not the clock. Jitter stands in for the clock's variation, as in S01. On the server, the deep opening would need a book or about 4× the clock (4 s) for level 5's first 10 moves.
- Random first moves are not the server's openings: a human's first moves are not uniform, and level 5's own first move from the empty board is not played here.
- Clusters treat games from different starts as independent. Lines that transpose into each other after different starts are not caught by the clusters. D2 and D3 show whether that happens.
- With about 29 clusters the interval is wider than S01's. A real gain of +30 to +40 may land under rule 3.
- The 2-move starts are nearly all observed (54 of 56), so the 56 starts are close to the whole population of such openings. The clustered interval is read as evidence about openings in general (starts as draws from the openings a game can reach), which is the question a book or an opening clock needs answered; it is wider than an interval for these 56 starts only.
- A tournament file does not record `--empty`, `--random` or `--jitter`. `oc.csv` is resumed only by `oc.sh`, with the same flags.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s01b/job`, holding `bot-tune` built from this PR and `oc.sh` and `classes.py` from this directory:

```
offload --where hp-g6 --cpu 3 --mem 3G --est 5h --name e50s01b-opening-confirmation --dir . -- ./oc.sh
```

`oc.sh` writes the starts, runs the match, the diagnostic and the Elo:

```
./bot-tune starts starts.csv --random 2 --first 9201 --seeds 200
./bot-tune tournament oc.csv --empty --random 2 --jitter 0.15 --first 9201 --seeds 200 search-learned-mlp:250000+open:10:1000000 search-learned-mlp:250000 +RTS -N3 -A64m -RTS
./bot-tune agree agree.csv oc.csv --who search-learned-mlp:250000 --deep search-learned-mlp:1000000 --kmax 20 --first 9201 --seeds 60 --empty --random 2 --jitter 0.15 +RTS -N3 -A64m -RTS
./bot-tune elo oc.csv --anchor search-learned-mlp:250000 --boot 1000 --clusters starts.csv
python3 classes.py oc.csv
```

`classes.py` (in this directory, standard library only) counts D3 from the match file.
