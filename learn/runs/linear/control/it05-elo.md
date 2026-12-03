files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it05.csv
games: 1578 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (102 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it05.json` | +282 | +226 … +354 | 119/168 (71%) |
| 2 | `search-access:200000` | +246 | +202 … +297 | 347/526 (66%) |
| 3 | `ab-phase:4` | +184 | +143 … +229 | 276/470 (59%) |
| 4 | `ab-access:4` | +140 | +103 … +179 | 242/470 (51%) |
| 5 | `strong` | +112 | +72 … +152 | 235/526 (45%) |
| 6 | `ab-trap:4` | +105 | +57 … +152 | 214/470 (46%) |
| 7 | `ab-guard:4` | 0 | — | 145/526 (28%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it05.json` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | — | 31/56 (31) | 0/0 (0) | 0/0 (0) | 39/56 (41) | 0/0 (0) | 49/56 (47) |
| `search-access:200000` | 25/56 (25) | — | 50/94 (55) | 60/94 (61) | 66/94 (64) | 67/94 (65) | 79/94 (76) |
| `ab-phase:4` | 0/0 (0) | 44/94 (39) | — | 65/94 (53) | 52/94 (57) | 50/94 (58) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 34/94 (33) | 29/94 (41) | — | 50/94 (51) | 59/94 (52) | 70/94 (65) |
| `strong` | 17/56 (15) | 28/94 (30) | 42/94 (37) | 44/94 (43) | — | 43/94 (48) | 61/94 (62) |
| `ab-trap:4` | 0/0 (0) | 27/94 (29) | 44/94 (36) | 35/94 (42) | 51/94 (46) | — | 57/94 (61) |
| `ab-guard:4` | 7/56 (9) | 15/94 (18) | 29/94 (24) | 24/94 (29) | 33/94 (32) | 37/94 (33) | — |

Model fit: chi^2 = 19.6 on 12 degrees of freedom (about 12 ± 5 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | 3798 | 525 | 498 | 955 | 12307 |
| `search-access:200000` | 12800 | 908 | 720 | 2140 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `strong` | 12288 | 795 | 722 | 1647 | 14263 |
| `ab-trap:4` | 11368 | 432 | 243 | 1440 | 35305 |
| `ab-guard:4` | 11801 | 200 | 58 | 846 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it05.json` | 34/36 (94%) | 25/27 (93%) | 60/105 (57%) |
| `search-access:200000` | 20/53 (38%) | 43/98 (44%) | 284/375 (76%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 113/113 (100%) | 40/49 (82%) | 82/364 (23%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/127 (19%) | 8/61 (13%) | 113/338 (33%) |

Game length: median 53, range 10-62 complete moves.
