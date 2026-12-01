# The bot tournament (2026-11-30)

A round-robin tournament that put the strongest bots of the project on one Elo scale,
plus a control run of the two search prototypes and the gate series `strong < search-access`.
Design authority: `.ai/specs/2026-11-30-tournament-and-search-access.md` (decision D1, requirement R1).
The earlier studies are summarized in [`history.md`](history.md) (E23-S02); `docs/engine.md`, "The tournament (2026-11-30)", carries the short version.

The raw game files are copied unchanged from the out-of-tree run:

| file | games | what |
|---|---|---|
| `round1.csv` | 1000 | round 1: `strong`, `ab-phase:4`, `ab-access:4`, `ab-trap:4`, `ab-guard:4`, every pair, seeds 1001–1050 |
| `round2.csv` | 500 | round 2: `search-access:200000` against the five bots of round 1, seeds 1001–1050 |
| `control.csv` | 400 | the control run: `search-access:200000`, `search-phase:200000`, `ab-phase:4`, `strong`, `ab-access:4`, every pair, seeds 2001–2020 |
| `gate.csv` | 40 | the gate series: `search-access:200000` against `strong`, seeds 1–20, both argument orders |
| `check.csv` | 60 | the replay check: 60 round-1 games (seeds 1002–1004) replayed with the patched engine; all 60 match round 1 move for move (same winner, same length) |

## Setup

- Board 10×8. Engine `b537890` plus the prototype patch that adds `PhaseEval` / `AccessEval` to `Bot.SearchEval` and the ids `search-phase:N` / `search-access:N` to `Ladder.parseLevel` (brought into the code by E25).
- One 4-core machine, four games at a time.
- Bots play by their counts, without the clock:
  - `strong` and `search-access:200000` / `search-phase:200000` at 200 000 nodes (`strong` is `search:200000`, its test budget);
  - the alpha-beta bots at depth 4.
- The bots are deterministic at a fixed budget, so the same seed and the same pair always give the same game.

## Method

- **Pairs and seeds.** Every unordered pair of the listed bots, on every seed of the range. Each seed's opening — four seeded random passes, exactly as `Ladder.playGameRecord` — is played twice: `playGame A B seed` and `playGame B A seed`. The seat of the first argument depends on the seed's parity, so the two games of a seed are the same opening with colours swapped.
- **One round robin in two rounds.** Round 1 played the five bots without `search-access` (1000 games, 84 min); round 2 played `search-access:200000` against those five (500 games, 66 min). Since the bots are deterministic, the two files together are exactly the games of one six-bot round robin. `check.csv` confirms that the patched engine of round 2 plays the round-1 bots unchanged.
- **Cut-off.** A game stops after 300 complete moves and counts half to each side (winner `none`). No game in these files reached it.
- **Degenerate openings.** On some seeds the side to move scores at once, so every game of that seed ends after one move, 1–1 in every pair. Such seeds are dropped from the analysis and listed:
  - tournament: 1001, 1008, 1015 (90 games);
  - control run: 2009, 2016 (40 games);
  - gate: seed 7 is degenerate too, but the gate is a fixed series and keeps it.
- **Elo model.**
  - A Bradley-Terry fit on all counted games at once (minorization-maximization), with half a win added each way per pair, as in `Ladder.eloEstimates`.
  - Elo = 400·log₁₀ of the strength ratio; the anchor is 0 (`ab-guard:4` in the tournament, `strong` in the control run).
  - 95% intervals: a bootstrap over seeds — all games of a seed are resampled together — with 1000 resamples.
  - Fit check: for each pair the observed wins against the model's expectation, χ² summed over pairs, on (pairs − bots + 1) degrees of freedom.
- **Game length** is counted in complete moves after the opening (the `moves` column), split into under 30, 30–44 and 45 and more.

## The CSV schema

Every file has this header and one row per game:

```
a,b,seed,first,winner,moves,a_ms_total,a_moves,a_ms_max,b_ms_total,b_moves,b_ms_max,a_ms_list,b_ms_list
```

| column | meaning |
|---|---|
| `a` | the level id passed as the first argument of `playGame` |
| `b` | the level id passed as the second argument |
| `seed` | the game seed: it fixes the four opening passes, the seats and the bots' random streams |
| `first` | the id that plays the `First` side: `a` on an even seed, `b` on an odd one |
| `winner` | the id of the winner (always `a` or `b`), or `none` for a game cut off at 300 moves |
| `moves` | complete moves played after the opening, both sides together |
| `a_ms_total` | `a`'s total think time in milliseconds |
| `a_moves` | the number of timed moves of `a` (a final call that finds no move is timed too) |
| `a_ms_max` | `a`'s longest single move, ms |
| `b_ms_total`, `b_moves`, `b_ms_max` | the same for `b` |
| `a_ms_list` | `a`'s per-move times in ms, in order, separated by spaces (empty when `a` never moved) |
| `b_ms_list` | the same for `b` |

Times are wall-clock times with four games running at once, so they compare bots within one file, not across machines. `bot-tune tournament` and `bot-tune elo` (E24) write and read this schema.

## Results: the tournament

1410 counted games on 47 seeds (1002–1050).

| # | bot | Elo | 95% CI | score | time per move avg / median / p95 / max |
|---|---|---|---|---|---|
| 1 | `search-access:200000` | **+243** | +197 … +292 | 322/470 (69%) | 950 / 757 / 2213 / 27 737 ms |
| 2 | `ab-phase:4` | +181 | +140 … +226 | 276/470 (59%) | 338 / 176 / 1124 / 12 974 ms |
| 3 | `ab-access:4` | +138 | +98 … +177 | 242/470 (51%) | 458 / 211 / 1680 / 21 405 ms |
| 4 | `strong` | +107 | +67 … +150 | 218/470 (46%) | 841 / 765 / 1699 / 14 263 ms |
| 5 | `ab-trap:4` | +102 | +57 … +151 | 214/470 (46%) | 432 / 243 / 1440 / 35 305 ms |
| 6 | `ab-guard:4` | 0 | — | 138/470 (29%) | 208 / 61 / 875 / 19 407 ms |

Win matrix (the row's wins against the column, of 94; in brackets the model's expectation):

| | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|
| `search-access:200000` | — | 50 (55) | 60 (61) | 66 (65) | 67 (65) | 79 (75) |
| `ab-phase:4` | 44 (39) | — | 65 (53) | 52 (57) | 50 (58) | 65 (70) |
| `ab-access:4` | 34 (33) | 29 (41) | — | 50 (51) | 59 (52) | 70 (65) |
| `strong` | 28 (29) | 42 (37) | 44 (43) | — | 43 (48) | 61 (61) |
| `ab-trap:4` | 27 (29) | 44 (36) | 35 (42) | 51 (46) | — | 57 (60) |
| `ab-guard:4` | 15 (19) | 29 (24) | 24 (29) | 33 (33) | 37 (34) | — |

- **Fit.** χ² = 18.7 on 10 degrees of freedom: close to transitive. One pair deviates by more than 2σ: `ab-phase:4` beats `ab-access:4` 65 of 94, where the model expects 53 (|z| = 2.5).
- **Intransitivity.** `search-access` leads the table but beats `ab-phase:4` only 50 of 94; one Elo number hides the styles below.

Score by game length (median 53 complete moves, range 10–62):

| bot | < 30 | 30–44 | 45+ |
|---|---|---|---|
| `search-access:200000` | 20/45 (44%) | 43/88 (49%) | 259/337 (77%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 111/111 (100%) | 39/44 (89%) | 68/315 (22%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/101 (24%) | 7/49 (14%) | 107/320 (33%) |

- `strong`'s search wins every short game; the goal-access and phase evaluations win the long ones.
- `search-access` keeps `ab-access`'s long-game strength and lifts its short games from 1% to 44%.

Round 1 alone (940 counted games, before `search-access` joined) gave the same order of the five bots: `ab-phase:4` +167, `ab-access:4` +130, `strong` +103, `ab-trap:4` +99, `ab-guard:4` 0.

## Results: the control run (seeds 2001–2020)

The prototypes were checked on seeds outside the tournament before they were frozen; nothing was tuned on these seeds. 400 games, 51 min; seeds 2009 and 2016 dropped, 360 counted. Elo with `strong` = 0:

| bot | score | Elo | 95% CI | time per move avg / max |
|---|---|---|---|---|
| `search-access:200000` | 97/144 (67%) | +112 | +36 … +206 | 1007 / 32 705 ms |
| `ab-phase:4` | 80/144 (56%) | +43 | −42 … +148 | 381 / 24 061 ms |
| `search-phase:200000` | 71/144 (49%) | +8 | −60 … +80 | 1017 / 43 067 ms |
| `strong` | 69/144 (48%) | 0 | — | 865 / 18 256 ms |
| `ab-access:4` | 43/144 (30%) | −105 | −203 … −4 | 434 / 12 261 ms |

Win matrix (of 36): `search-access:200000` beat `ab-phase:4` 22, `search-phase:200000` 21, `strong` 27, `ab-access:4` 27; `search-phase:200000` beat `strong` 18 and `ab-phase:4` 12. χ² = 7.1 on 6 degrees of freedom; no pair deviates by more than 2σ.

Score by game length (median 50):

| bot | < 30 | 30–44 | 45+ |
|---|---|---|---|
| `search-access:200000` | 11/17 (65%) | 11/30 (37%) | 75/97 (77%) |
| `ab-phase:4` | 4/23 (17%) | 31/40 (78%) | 45/81 (56%) |
| `search-phase:200000` | 11/20 (55%) | 22/27 (81%) | 38/97 (39%) |
| `strong` | 38/38 (100%) | 9/10 (90%) | 22/96 (23%) |
| `ab-access:4` | 1/32 (3%) | 6/51 (12%) | 36/61 (59%) |

- `search-access` confirms its tournament lead on fresh seeds.
- `search-phase:200000` gains nothing over `strong`: it wins short games (55%) but falls from `ab-phase:4`'s 56% to 39% in long ones. The suspected, untested cause: the phase term (retreat on an open board) depends on which side is to move at the leaf, and iterative deepening changes the leaf parity that the fixed depth 4 kept constant. It stays an experiment (spec D5).

## Results: the gate series `strong < search-access` (seeds 1–20)

The public-level gate (`test/BotSpec.hs`) plays one game per seed, 1–20, with the stronger level as the first argument of `playGame`.

- `search-access:200000` as `a` against `strong` (200 000 nodes): **15 of 20**. The 70% bar of a search level needs 14.
- The lost seeds were 3, 5, 7, 14 and 15. Seed 7 is degenerate, decided in the first move.
- With colours swapped as well (all 40 rows of `gate.csv`), `search-access` won 28.
- The gate is deterministic and passes on every run, but its margin is one game: a change to either bot can tip it.

## Reproducing

The tables above come from the committed CSVs alone:

```
cabal run bot-tune -- elo .ai/specs/research/2026-11-30-bot-tournament/round1.csv .ai/specs/research/2026-11-30-bot-tournament/round2.csv
cabal run bot-tune -- elo --anchor strong .ai/specs/research/2026-11-30-bot-tournament/control.csv
```

and the games themselves are replayed (or a round extended) with:

```
cabal run bot-tune -- tournament round1.csv --first 1001 --seeds 50 strong ab-phase:4 ab-access:4 ab-trap:4 ab-guard:4
cabal run bot-tune -- tournament round2.csv --first 1001 --seeds 50 --with search-access:200000 search-access:200000 strong ab-phase:4 ab-access:4 ab-trap:4 ab-guard:4
cabal run bot-tune -- tournament control.csv --first 2001 --seeds 20 search-access:200000 ab-phase:4 search-phase:200000 strong ab-access:4
```

Both subcommands arrive with E24 (`bot-tune tournament`, `bot-tune elo`); the `search-access:N` and `search-phase:N` ids with E25. The times per move depend on the machine and on how many games run at once; the results do not.
