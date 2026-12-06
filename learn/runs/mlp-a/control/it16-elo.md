files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it01.csv, elo-it08.csv, elo-it16.csv
games: 2250 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (150 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it08.json` | +411 | +363 … +463 | 227/280 (81%) |
| 2 | `search-learned:200000@models/it01.json` | +342 | +286 … +408 | 208/280 (74%) |
| 3 | `search-learned:200000@models/it16.json` | +298 | +257 … +350 | 194/280 (69%) |
| 4 | `search-learned-g3:200000` | +257 | +188 … +325 | 62/168 (37%) |
| 5 | `search-access:200000` | +233 | +191 … +278 | 363/638 (57%) |
| 6 | `ab-phase:4` | +192 | +154 … +235 | 276/470 (59%) |
| 7 | `ab-access:4` | +149 | +112 … +187 | 242/470 (51%) |
| 8 | `ab-trap:4` | +139 | +95 … +185 | 272/638 (43%) |
| 9 | `strong` | +123 | +82 … +162 | 257/638 (40%) |
| 10 | `ab-guard:4` | 0 | — | 149/638 (23%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it08.json` | `search-learned:200000@models/it01.json` | `search-learned:200000@models/it16.json` | `search-learned-g3:200000` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it08.json` | — | 0/0 (0) | 0/0 (0) | 37/56 (40) | 46/56 (41) | 0/0 (0) | 0/0 (0) | 43/56 (46) | 48/56 (47) | 53/56 (51) |
| `search-learned:200000@models/it01.json` | 0/0 (0) | — | 0/0 (0) | 36/56 (35) | 41/56 (37) | 0/0 (0) | 0/0 (0) | 33/56 (43) | 45/56 (44) | 53/56 (49) |
| `search-learned:200000@models/it16.json` | 0/0 (0) | 0/0 (0) | — | 33/56 (31) | 40/56 (33) | 0/0 (0) | 0/0 (0) | 34/56 (40) | 36/56 (41) | 51/56 (47) |
| `search-learned-g3:200000` | 19/56 (16) | 20/56 (21) | 23/56 (25) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `search-access:200000` | 10/56 (15) | 15/56 (19) | 16/56 (23) | 0/0 (0) | — | 50/94 (52) | 60/94 (58) | 67/94 (59) | 66/94 (61) | 79/94 (74) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 44/94 (42) | — | 65/94 (53) | 50/94 (54) | 52/94 (56) | 65/94 (71) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 34/94 (36) | 29/94 (41) | — | 59/94 (48) | 50/94 (51) | 70/94 (66) |
| `ab-trap:4` | 13/56 (10) | 23/56 (13) | 22/56 (16) | 0/0 (0) | 27/94 (35) | 44/94 (40) | 35/94 (46) | — | 51/94 (49) | 57/94 (65) |
| `strong` | 8/56 (9) | 11/56 (12) | 20/56 (15) | 0/0 (0) | 28/94 (33) | 42/94 (38) | 44/94 (43) | 43/94 (45) | — | 61/94 (63) |
| `ab-guard:4` | 3/56 (5) | 3/56 (7) | 5/56 (9) | 0/0 (0) | 15/94 (20) | 29/94 (23) | 24/94 (28) | 37/94 (29) | 33/94 (31) | — |

Model fit: chi^2 = 53.7 on 21 degrees of freedom (about 21 ± 6 expected if the ratings are transitive).
- `ab-trap:4` vs `search-learned:200000@models/it01.json`: 23 of 56, model expects 13 (|z| = 3.1)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `ab-access:4` vs `ab-trap:4`: 59 of 94, model expects 48 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it08.json` | 6400 | 726 | 599 | 1674 | 7415 |
| `search-learned:200000@models/it01.json` | 6345 | 630 | 588 | 1234 | 12711 |
| `search-learned:200000@models/it16.json` | 6258 | 638 | 555 | 1359 | 9201 |
| `search-learned-g3:200000` | 4165 | 581 | 531 | 1111 | 8616 |
| `search-access:200000` | 14741 | 887 | 713 | 2074 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 15503 | 394 | 214 | 1348 | 35305 |
| `strong` | 15283 | 745 | 669 | 1559 | 14263 |
| `ab-guard:4` | 13623 | 185 | 52 | 781 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it08.json` | 48/54 (89%) | 38/49 (78%) | 141/177 (80%) |
| `search-learned:200000@models/it01.json` | 46/49 (94%) | 44/63 (70%) | 118/168 (70%) |
| `search-learned:200000@models/it16.json` | 46/53 (87%) | 43/63 (68%) | 105/164 (64%) |
| `search-learned-g3:200000` | 8/9 (89%) | 16/31 (52%) | 38/128 (30%) |
| `search-access:200000` | 20/103 (19%) | 43/129 (33%) | 300/406 (74%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 83/90 (92%) | 54/84 (64%) | 135/464 (29%) |
| `strong` | 114/114 (100%) | 50/62 (81%) | 93/462 (20%) |
| `ab-guard:4` | 24/179 (13%) | 8/98 (8%) | 117/361 (32%) |

Game length: median 52, range 10-62 complete moves.
