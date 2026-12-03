files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it01.csv
games: 1578 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (102 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-access:200000` | +236 | +191 … +286 | 347/526 (66%) |
| 2 | `search-learned:200000@models/it01.json` | +198 | +135 … +264 | 102/168 (61%) |
| 3 | `ab-phase:4` | +183 | +143 … +225 | 276/470 (59%) |
| 4 | `ab-access:4` | +139 | +101 … +176 | 242/470 (51%) |
| 5 | `strong` | +118 | +77 … +161 | 247/526 (47%) |
| 6 | `ab-trap:4` | +104 | +56 … +151 | 214/470 (46%) |
| 7 | `ab-guard:4` | 0 | — | 150/526 (29%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-access:200000` | `search-learned:200000@models/it01.json` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|
| `search-access:200000` | — | 25/56 (31) | 50/94 (54) | 60/94 (60) | 66/94 (62) | 67/94 (64) | 79/94 (75) |
| `search-learned:200000@models/it01.json` | 31/56 (25) | — | 0/0 (0) | 0/0 (0) | 27/56 (34) | 0/0 (0) | 44/56 (42) |
| `ab-phase:4` | 44/94 (40) | 0/0 (0) | — | 65/94 (53) | 52/94 (56) | 50/94 (58) | 65/94 (70) |
| `ab-access:4` | 34/94 (34) | 0/0 (0) | 29/94 (41) | — | 50/94 (50) | 59/94 (52) | 70/94 (65) |
| `strong` | 28/94 (32) | 29/56 (22) | 42/94 (38) | 44/94 (44) | — | 43/94 (49) | 61/94 (62) |
| `ab-trap:4` | 27/94 (30) | 0/0 (0) | 44/94 (36) | 35/94 (42) | 51/94 (45) | — | 57/94 (61) |
| `ab-guard:4` | 15/94 (19) | 12/56 (14) | 29/94 (24) | 24/94 (29) | 33/94 (32) | 37/94 (33) | — |

Model fit: chi^2 = 26.3 on 12 degrees of freedom (about 12 ± 5 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `search-learned:200000@models/it01.json` vs `strong`: 27 of 56, model expects 34 (|z| = 2.0)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-access:200000` | 12753 | 911 | 726 | 2141 | 27737 |
| `search-learned:200000@models/it01.json` | 3830 | 545 | 512 | 1042 | 3294 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `strong` | 12202 | 806 | 726 | 1649 | 69511 |
| `ab-trap:4` | 11368 | 432 | 243 | 1440 | 35305 |
| `ab-guard:4` | 11977 | 200 | 59 | 842 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-access:200000` | 20/56 (36%) | 43/96 (45%) | 284/374 (76%) |
| `search-learned:200000@models/it01.json` | 23/25 (92%) | 29/39 (74%) | 50/104 (48%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 113/113 (100%) | 49/58 (84%) | 85/355 (24%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/113 (21%) | 7/66 (11%) | 119/347 (34%) |

Game length: median 53, range 10-62 complete moves.
