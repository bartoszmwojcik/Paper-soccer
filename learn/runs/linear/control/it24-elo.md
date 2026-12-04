files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it05.csv, elo-it11.csv, elo-it12.csv, elo-it24.csv
games: 2082 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (138 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it05.json` | +288 | +235 … +357 | 119/168 (71%) |
| 2 | `search-learned:200000@models/it24.json` | +272 | +217 … +334 | 116/168 (69%) |
| 3 | `search-learned:200000@models/it11.json` | +267 | +217 … +322 | 115/168 (68%) |
| 4 | `search-learned:200000@models/it12.json` | +238 | +182 … +298 | 109/168 (65%) |
| 5 | `search-access:200000` | +237 | +199 … +277 | 413/694 (60%) |
| 6 | `ab-phase:4` | +191 | +152 … +232 | 276/470 (59%) |
| 7 | `ab-access:4` | +147 | +110 … +185 | 242/470 (51%) |
| 8 | `strong` | +139 | +102 … +178 | 308/694 (44%) |
| 9 | `ab-trap:4` | +111 | +67 … +156 | 214/470 (46%) |
| 10 | `ab-guard:4` | 0 | — | 170/694 (24%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it05.json` | `search-learned:200000@models/it24.json` | `search-learned:200000@models/it11.json` | `search-learned:200000@models/it12.json` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 31/56 (32) | 0/0 (0) | 0/0 (0) | 39/56 (39) | 0/0 (0) | 49/56 (47) |
| `search-learned:200000@models/it24.json` | 0/0 (0) | — | 0/0 (0) | 0/0 (0) | 38/56 (31) | 0/0 (0) | 0/0 (0) | 29/56 (38) | 0/0 (0) | 49/56 (46) |
| `search-learned:200000@models/it11.json` | 0/0 (0) | 0/0 (0) | — | 0/0 (0) | 34/56 (30) | 0/0 (0) | 0/0 (0) | 31/56 (38) | 0/0 (0) | 50/56 (46) |
| `search-learned:200000@models/it12.json` | 0/0 (0) | 0/0 (0) | 0/0 (0) | — | 30/56 (28) | 0/0 (0) | 0/0 (0) | 35/56 (36) | 0/0 (0) | 44/56 (45) |
| `search-access:200000` | 25/56 (24) | 18/56 (25) | 22/56 (26) | 26/56 (28) | — | 50/94 (53) | 60/94 (59) | 66/94 (60) | 67/94 (63) | 79/94 (75) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 44/94 (41) | — | 65/94 (53) | 52/94 (54) | 50/94 (58) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 34/94 (35) | 29/94 (41) | — | 50/94 (48) | 59/94 (52) | 70/94 (66) |
| `strong` | 17/56 (17) | 27/56 (18) | 25/56 (18) | 21/56 (20) | 28/94 (34) | 42/94 (40) | 44/94 (46) | — | 43/94 (51) | 61/94 (65) |
| `ab-trap:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 27/94 (31) | 44/94 (36) | 35/94 (42) | 51/94 (43) | — | 57/94 (62) |
| `ab-guard:4` | 7/56 (9) | 7/56 (10) | 6/56 (10) | 12/56 (11) | 15/94 (19) | 29/94 (24) | 24/94 (28) | 33/94 (29) | 37/94 (32) | — |

Model fit: chi^2 = 41.6 on 18 degrees of freedom (about 18 ± 6 expected if the ratings are transitive).
- `search-learned:200000@models/it24.json` vs `strong`: 29 of 56, model expects 38 (|z| = 2.7)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | 3798 | 525 | 498 | 955 | 12307 |
| `search-learned:200000@models/it24.json` | 3588 | 571 | 545 | 1079 | 7363 |
| `search-learned:200000@models/it11.json` | 3708 | 482 | 456 | 898 | 4374 |
| `search-learned:200000@models/it12.json` | 3802 | 574 | 538 | 1087 | 11864 |
| `search-access:200000` | 16575 | 831 | 662 | 2012 | 62197 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `strong` | 16505 | 711 | 632 | 1516 | 23878 |
| `ab-trap:4` | 11368 | 432 | 243 | 1440 | 35305 |
| `ab-guard:4` | 14840 | 186 | 51 | 779 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it05.json` | 34/36 (94%) | 25/27 (93%) | 60/105 (57%) |
| `search-learned:200000@models/it24.json` | 41/42 (98%) | 30/35 (86%) | 45/91 (49%) |
| `search-learned:200000@models/it11.json` | 29/31 (94%) | 36/41 (88%) | 50/96 (52%) |
| `search-learned:200000@models/it12.json` | 27/30 (90%) | 35/42 (83%) | 47/96 (49%) |
| `search-access:200000` | 20/87 (23%) | 45/133 (34%) | 348/474 (73%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 119/121 (98%) | 54/75 (72%) | 135/498 (27%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/188 (13%) | 9/118 (8%) | 137/388 (35%) |

Game length: median 52, range 10-62 complete moves.
