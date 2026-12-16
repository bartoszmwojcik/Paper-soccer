# The opening's ceiling: does a deeper search in level 5's first moves win games from the empty board?

Step 1 of the opening brief (`.ai/specs/briefs/2026-12-15-opening-book.md`, PR #251), issue #267 (E50-S01, epic #266). A book stores the moves a deep search chooses; playing that deep search live in level 5's first moves gives the same moves, so its Elo is the book's Elo, at no build cost. This note measures it before any book is built.

The sections up to **Decision rule** were committed and pushed (1d9f240) before any game of the match was played. The review amended rule 2 and the cost while the match ran and before any of its results was read (the commit after 1d9f240 that touches this file); rule 1, the go, is unchanged. **Results** is added after the run.

## Why

- Measurement 2b (`.ai/specs/research/2026-12-14-where-it08-loses/README.md`) put the cause point of level 5's losses at k = 10: of the 0.30 by which its lost games fall below the baseline by k = 40, about 0.09 is gone by k = 10.
- Every measurement so far starts after 4 seeded opening passes. The server's games start from the empty board; nothing has been measured there.
- Twice the nodes is worth +119 Elo at 250k (measurement 1b), four times +121: more search pays, and the gain looks spent by about 500k.

## Method

**Players.** Level 5 by node count is `search-learned-mlp:250000` (measurement 1b: about its 1 s clock on this hardware).
- **Deep opening:** `search-learned-mlp:250000+open:10:1000000`: 1 000 000 nodes (4×) for its own first 10 moves of a game, 250 000 after.
- **Plain:** `search-learned-mlp:250000`.

**The bot spec** (`PaperSoccer.OpeningMatch`, `bot-tune tournament` only): `SEARCH+open:K:N1` is the search level `SEARCH` with N1 nodes for its own moves 0 … K−1 and SEARCH's budget after them. The game loop counts each side's moves; at move j < K the level is exactly the plain spec at N1 (test `OpeningMatchSpec`).

**Games.** `bot-tune tournament --empty --jitter 0.15`: every game starts from the empty board, no opening passes, no random moves. Each move's node budget is the mover's nominal budget for that move (N1 or N) jittered uniformly within ±15% (as in measurement 2b, standing in for the clock's variation), drawn from a seed per game and move (`moveSeed seed g n`, `g` = which of the seed's two games). Seats, bot seeds and the 300-move cut-off are those of every tournament; a rerun gives the same games. Fresh seeds **9001–9200** (unused by earlier studies), both seats per seed: **400 games**. The file is an ordinary tournament file.

**Elo.** `bot-tune elo oc.csv --anchor search-learned-mlp:250000 --boot 1000`: the Bradley-Terry Elo of the deep opening against plain level 5, with its 95% interval from 1 000 bootstrap resamples over seeds. Seeds whose every game ended after one move are dropped, as `elo` does.

**Diagnostic (reported, no rule).** `bot-tune agree`: the plain side's games on seeds 9001–9060 (120 games) replayed from the file (a replay that differs from its row stops the run); every distinct position (by k and position) where the plain side moves before complete move k = 20 is searched by `search-learned-mlp:250000` and by `search-learned-mlp:1000000` at their nominal budgets. Reported: the share of positions where the two choose different moves, by k, unweighted and weighted by how many games reached the position.

**Compute.** One `offload` job on hp-g6 (this laptop), 3 cores (`+RTS -N3 -A64m`), from prodesk1 as `claude-admin`; nothing heavy on prodesk1 while E48's benchmarks run there. No pod: `learn/runpod-hours.csv` gains no rows.

### Cost, and why N1 = 1 000 000 rather than 2 000 000

The issue names N1 = 2 000 000 (8×). Calibration games on hp-g6 (seeds 9901 and 9902, outside the match's seeds; two games at once, one core each):

| N1 | deep side moves first | deep side moves second |
|---|---|---|
| 2 000 000 | 352 s per game; its first move from the empty board **198 s**, its 10 deep moves 330 s | 169 s; 10 deep moves 151 s (first 58 s) |
| 1 000 000 | 162 s; first move 76 s, 10 deep moves 137 s | 76 s; 10 deep moves 49 s (first 14 s) |

At 2M that is about 265 s per game: 400 games ≈ 29 core-hours ≈ **10 h** on 3 cores, far above the 4–6 h set for this run. At 1M: about 120 s per game, 400 games ≈ 13 core-hours ≈ **4.5 h**. The diagnostic replays its 120 games to the end (the replay check) and searches each distinct position twice: about 2 h more, so the job is about 6.5 h. Measurement 1b found 4× worth no more than 2× at 250k (+121 against +119), so 1M is expected to capture most of what 2M would; but 1b was measured after the 4-pass opening, so a null at 4× does not settle 8× (rule 2).

The times in these calibration games, and in the match file, were taken by a binary whose timer missed the first part of each search (fixed in the review, after the match started; node counts and moves are unaffected): they are lower bounds. The empty board's first move is the expensive one: the search's first iteration runs much longer there than later.

## Decision rule

Committed before any result. E = the deep opening's Elo against plain level 5, with its 95% bootstrap interval (L, U).

1. **Build the book (step 2)** if **L > 0**. The book covers level 5's first K = 10 moves at N1 = 1 000 000 or more. A second point (N1 = 2 000 000, the brief's 8×, or K = 20) may then be measured the same way to size the book; it is not needed for the go.
2. **No book at 4×** if L ≤ 0. A search four times deeper in level 5's first 10 moves does not measurably win games from the empty board at this resolution (400 games resolve about ±35 Elo). The book route is not closed by this alone: the brief's point, N1 = 2 000 000 (8×), is run the same way (about 10 h on hp-g6, or fewer games) before the book and more opening clock (the brief's open question 1) are dropped, unless the owner decides otherwise.
3. If U < 0 (the deep opening measurably loses), rule 2 applies and the note says so; it would point at a problem in the search's first moves, not at the book.

The diagnostic does not change the verdict. It is read as: low disagreement (most positions the same move) explains a null result without a book; high disagreement with a null result means the deep moves differ but do not win more.

## Known limits

- Measured against level 5 itself from the empty board. Humans and other bots reach other positions; the gain may differ.
- Node counts, not the clock. Jitter stands in for the clock's variation, as in measurement 2b. On the server the deep opening would need either a book or about 4 s per move for 10 moves.
- From the empty board the games of one seat start alike: the first player's first position is the same in every game, and only the jitter makes games differ. The bootstrap over seeds treats seeds as independent.
- 400 games resolve about ±35 Elo; a smaller real gain may fail rule 1.
- A tournament file does not record `--empty` or `--jitter`; `oc.csv` is resumed only by `oc.sh`, with the same flags.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s01/job` (`bot-tune` built from this PR and `oc.sh` from this directory):

```
offload --where hp-g6 --cpu 3 --mem 3G --est 5h --name e50s01-opening-ceiling --dir . -- ./oc.sh
```

`oc.sh` runs the match, then the diagnostic:

```
./bot-tune tournament oc.csv --empty --jitter 0.15 --first 9001 --seeds 200 search-learned-mlp:250000+open:10:1000000 search-learned-mlp:250000 +RTS -N3 -A64m -RTS
./bot-tune agree agree.csv oc.csv --who search-learned-mlp:250000 --deep search-learned-mlp:1000000 --kmax 20 --first 9001 --seeds 60 --empty --jitter 0.15 +RTS -N3 -A64m -RTS
./bot-tune elo oc.csv --anchor search-learned-mlp:250000 --boot 1000
```

## Results

### Run (2026-12-15/16)

One `offload` job on hp-g6, 3 cores, 8.2 h: the match 6.3 h, the diagnostic 1.9 h (almost all of it replaying its 120 games). `bot-tune` sha256 `4b6eac97…f9b4b913`, built from dae9d4e (the tooling of this PR before the review's timing fix). `oc.csv` sha256 `5f087307…2f92e19`, `agree.csv` sha256 `4c61ce80…6c3397`; both files, `elo.out` and `agree.out` are in this directory. 400 games on 200 seeds, no degenerate seed, none cut off. No pod.

| bot | Elo vs plain level 5 | 95% CI (bootstrap over seeds) | score |
|---|---|---|---|
| `search-learned-mlp:250000+open:10:1000000` | **+63** | **+37 … +92** | 236/400 (59%) |
| `search-learned-mlp:250000` | 0 | — | 164/400 (41%) |

Score of the deep opening by game length (complete moves < 30 / 30–44 / 45+): 1/1, 5/83 (6%), 230/316 (73%). Median game 53 moves (27–64). Time per move (ms; avg / median / p95, lower bounds, see Cost): deep opening 5 556 / 734 / 26 189, plain 960 / 616 / 3 319.

**Verdict by the committed rule: rule 1, build the book.** L = +37 > 0.

### Read before acting on the verdict: the games are few distinct lines

The diagnostic found that the plain side's 1 200 positions before k = 20 in 120 games are only **40 distinct positions**: from the empty board, ±15% jitter seldom changes a move, so most games of a seat follow the same few lines. The match file says the same: its 400 rows fall into only **59 distinct (seat, winner, length) classes**, and the two largest, each a deep-opening win in 61 moves (one per seat), hold 123 games, 31% of the match.

- The bootstrap over seeds treats each seed as independent. Here seeds are draws from a handful of lines, so the interval above is much narrower than the evidence: it measures how often the jitter sends play down each line, not how many different openings were tested.
- Counting each distinct class once (a rough proxy for distinct games; not the committed analysis), the deep opening wins 27 of 59: share 0.46, about −30 Elo (bootstrap −129 … +66). No evidence either way.
- So the +63 is real for this exact matchup, level 5 against itself from the empty board on node counts with this jitter: the deeper first moves steer into lines where it wins. Whether that carries to other opponents, humans or the clock is not shown; the note's limits anticipated correlated games but not this degree.

**Recommendation to the owner (not part of the rule):** the rule is met, but before investing in the book builder (step 2), confirm with games that actually differ, for example the same match with 1–2 random complete moves before the bots (`--random`, which `tournament` already supports with the seeded opening) or against other levels from the empty board, with the analysis over distinct games. That is about the same cost as this run (6–8 h on hp-g6).

### Diagnostic: does the 1M search choose another move than 250k on level 5's empty-board positions?

Seeds 9001–9060, the plain side's positions before complete move 20 (k counts the game's complete moves, so the plain side moves at even k as first player and odd k as second). 1 200 positions, 40 distinct. "differ" is the share of the distinct positions where the two searches choose another move; "differ (w)" weights each position by the games that reached it.

| k | distinct | differ | games reaching | differ (w) |
|---|---|---|---|---|
| 0 | 1 | 1.000 | 60 | 1.000 |
| 1–8 | 8 | 0.000 | 480 | 0.000 |
| 9 | 2 | 0.500 | 60 | 0.950 |
| 10 | 1 | 0.000 | 60 | 0.000 |
| 11 | 2 | 0.500 | 60 | 0.050 |
| 12 | 1 | 0.000 | 60 | 0.000 |
| 13 | 3 | 0.000 | 60 | 0.000 |
| 14 | 2 | 0.000 | 60 | 0.000 |
| 15 | 4 | 0.500 | 60 | 0.967 |
| 16 | 3 | 0.333 | 60 | 0.283 |
| 17 | 4 | 0.250 | 60 | 0.017 |
| 18 | 5 | 0.600 | 60 | 0.450 |
| 19 | 4 | 0.000 | 60 | 0.000 |
| all | 40 | 0.250 | 1 200 | 0.186 |

Per k in `agree.out`. On the empty board itself (k = 0) the two searches open differently (250k `NW`, 1M `N`); through k = 8 they agree on every position the plain side reached; from k = 9 on they disagree in about a quarter to a half of the positions. With disagreement this rare and this concentrated, a few deep moves (the first move and a handful around k = 9 and 15) carry the whole difference, which fits the "few lines" reading above.
