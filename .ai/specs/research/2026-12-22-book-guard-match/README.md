# The timed guard match: level 5 with the book against level 5, on prodesk1

E50-S03, issue #269 (epic #266). The release step of the opening book: S02 (#268) built it and S05 (#281) rated it on node budgets. This match plays it on the server's clock on the server's machine, because a regression that only the clock shows (the lookup's cost, start-up, memory) must be caught before the release.

The sections up to **Decision rule** are committed before any game of this match. **Results** is added after the match. The rule is not amended during the match.

## When it runs

Only if S05's verdict is "release" (rule 1 of `.ai/specs/research/2026-12-22-level-elo-table/README.md`, the book's interval not wholly below 0). Otherwise this note records that the match was not played.

## Method

- **Players:**
  - `search-learned-mlp+book:level5.book`: the server's level 5 (`Bot.levels`, 1 s per move) with the S02 book in front of it, through `Server.bookThinker`, the function the server uses with `--book`;
  - `search-learned-mlp`: today's level 5.

  Both move by `Bot.chooseMoveTimed`, the server's thinker, with its 10 s cap.
- **Code path.** `bot-tune tournament --timed --empty --random 2` (commit 74f7b06, `OpeningMatch.playClockedFrom`) plays each game on the clock from the empty board after 2 random complete moves. Both games of a seed share the start, with the seats swapped. A test (`BookSpec`, "the clocked game") checks that the book side's search is not asked at its first own move when that move is in the book.
- **Starts and why 2 moves.** 2 random moves give the 56 positions after 2 moves, which every game passes through and the book holds in full (the reasoning of S05's note, Starts). Seeds **47001–47200**, both seats each: **400 games**. `bot-tune starts --random 2 --first 47001 --seeds 200` gives 56 distinct starts in 29 clusters, the largest 12 seeds. The block is not used by any other note (S05 took 40001–47000).
- **The clock gives the variety.** No node jitter (`--timed` refuses it). Two clocked games from one start differ through the clock's own variation from move to move.
- **Machine.** prodesk1, `+RTS -N -A64m -RTS`, the server's runtime settings: 4 capabilities, so 4 games at once, one per core, as in E48-S08 (#276).
  - Each core is busy for the whole match, more than the server's usual load, and the same for both sides.
  - The match waits until no `ghc`, `cabal` or other `bot-tune` runs on prodesk1. `watch.log` records the load and the live server's CPU every minute.
  - It runs through `offload --where local --cpu 4`, because the guard must run on the server's machine.
- **Cost.** A game of about 55 complete moves at about 1 s each takes about a minute. 400 games on 4 cores take about 2 h.
- **Memory and start-up** (reported, no rule). The match's maximum resident memory (`/usr/bin/time -v`), and the size, entry count and load time of the book file.
- **Elo.** `bot-tune elo guard.csv --anchor search-learned-mlp --boot 1000 --clusters starts.csv` gives E, the book side's Elo against level 5, with the interval over seeds (the rule, as in S05) and over clusters (reported).
- The binary is `bot-tune` built on prodesk1 from the E50 branch at 74f7b06, sha256 `50492561…dc050e2` (`50492561dd413969a65e23dc42ef11f189f0aa027e1f88704cdd36e79dc050e2`). `level5.book` is the S02 build, whose sha256 is recorded in Results.

## Decision rule

Committed before any game, the owner's rule of 2026-12-17: **release unless the book's 95% interval lies wholly below 0** (a guard, as in E48-S08).

(L, U) = the interval over seeds printed by `bot-tune elo` on `guard.csv`, in whole Elo. A printed U of +0, 0 or −0 counts as U ≥ 0.

**Validity:** the largest (seat, winner, length) class holds at most 5% of the games (20 of 400, `classes.py`). If it fails, the games are too alike to read, there is no verdict, and nothing is deployed.

1. **Deploy** if **U ≥ 0**:
   - Through `~/ps/deploy.sh`, with the book file at `~/ps/level5.book`.
   - `deploy.sh` gains `--book "$PS/level5.book"` when that file exists, and writes the file's sha256 into the deploy output.
   - The server's log must then show the book loaded, with its entry count and sha256 (`Server.startBook`). If it shows a warning instead, the deploy counts as failed. The book is removed and the server is redeployed without it.
2. **No deploy** if **U < 0**: the book hurts on the clock even though it did not on node budgets. The note proposes the next check (the lookup's cost, memory).

## Known limits

- One machine, 4 games at once: the server's other load is not reproduced. Both sides share it equally.
- 400 games resolve about ±35 Elo. The guard catches only a clear loss; the precise rating is S05's.
- The clock's variation stands in for node jitter, so games from the same start can repeat more often than in S05. The validity check reads that.

## Reproduce

Job directory `claude-admin@prodesk1:~/e50/s03`, holding `bot-tune` (sha256 above), `level5.book`, `run.sh` and `classes.py`:

```
~/offload/bin/offload --where local --cpu 4 --mem 3G --est 2h --name e50-s03-guard -- ./run.sh
```

A smoke game pair (seed 39990, outside the range, `-N2`, the S02 smoke book) finished both games on the clock in under a minute.

## Results

**Not played.** S05's verdict (2026-12-23, `.ai/specs/research/2026-12-22-level-elo-table/README.md`) was rule 2, no release:
- level 5 with the book scored 2 324 of 5 000 games against level 5 on node budgets;
- that is **−24 Elo, 95% interval over seeds −34 … −16**, wholly below 0.

This match runs only after a "release" verdict, so no timed game was played, and nothing was deployed. `~/ps/deploy.sh` and the server are unchanged.

The code it would have used stays on the E50 branch, tested: `tournament --timed --empty` and the book through `Server.bookThinker`. A later book can run this note's method as it stands, with a new rule committed before its match.
