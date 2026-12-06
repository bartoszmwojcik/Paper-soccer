files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it01.csv, elo-it08.csv
games: 1970 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (130 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it08.json` | +412 | +359 … +467 | 227/280 (81%) |
| 2 | `search-learned:200000@models/it01.json` | +342 | +286 … +410 | 208/280 (74%) |
| 3 | `search-learned-g3:200000` | +269 | +186 … +344 | 39/112 (35%) |
| 4 | `search-access:200000` | +237 | +194 … +285 | 347/582 (60%) |
| 5 | `ab-phase:4` | +188 | +148 … +232 | 276/470 (59%) |
| 6 | `ab-access:4` | +144 | +107 … +184 | 242/470 (51%) |
| 7 | `ab-trap:4` | +128 | +84 … +174 | 250/582 (43%) |
| 8 | `strong` | +113 | +70 … +153 | 237/582 (41%) |
| 9 | `ab-guard:4` | 0 | — | 144/582 (25%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it08.json` | `search-learned:200000@models/it01.json` | `search-learned-g3:200000` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it08.json` | — | 0/0 (0) | 37/56 (39) | 46/56 (41) | 0/0 (0) | 0/0 (0) | 43/56 (47) | 48/56 (47) | 53/56 (51) |
| `search-learned:200000@models/it01.json` | 0/0 (0) | — | 36/56 (34) | 41/56 (36) | 0/0 (0) | 0/0 (0) | 33/56 (43) | 45/56 (44) | 53/56 (49) |
| `search-learned-g3:200000` | 19/56 (17) | 20/56 (22) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `search-access:200000` | 10/56 (15) | 15/56 (20) | 0/0 (0) | — | 50/94 (54) | 60/94 (59) | 67/94 (61) | 66/94 (63) | 79/94 (75) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 44/94 (40) | — | 65/94 (53) | 50/94 (55) | 52/94 (57) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 34/94 (35) | 29/94 (41) | — | 59/94 (49) | 50/94 (51) | 70/94 (65) |
| `ab-trap:4` | 13/56 (9) | 23/56 (13) | 0/0 (0) | 27/94 (33) | 44/94 (39) | 35/94 (45) | — | 51/94 (49) | 57/94 (64) |
| `strong` | 8/56 (9) | 11/56 (12) | 0/0 (0) | 28/94 (31) | 42/94 (37) | 44/94 (43) | 43/94 (45) | — | 61/94 (62) |
| `ab-guard:4` | 3/56 (5) | 3/56 (7) | 0/0 (0) | 15/94 (19) | 29/94 (24) | 24/94 (29) | 37/94 (30) | 33/94 (32) | — |

Model fit: chi^2 = 42.2 on 17 degrees of freedom (about 17 ± 6 expected if the ratings are transitive).
- `ab-trap:4` vs `search-learned:200000@models/it01.json`: 23 of 56, model expects 13 (|z| = 3.3)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `ab-access:4` vs `ab-trap:4`: 59 of 94, model expects 49 (|z| = 2.0)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it08.json` | 6400 | 726 | 599 | 1674 | 7415 |
| `search-learned:200000@models/it01.json` | 6345 | 630 | 588 | 1234 | 12711 |
| `search-learned-g3:200000` | 2783 | 590 | 544 | 1112 | 7782 |
| `search-access:200000` | 13580 | 908 | 730 | 2116 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 14187 | 407 | 223 | 1385 | 35305 |
| `strong` | 13905 | 770 | 696 | 1601 | 14263 |
| `ab-guard:4` | 12644 | 191 | 55 | 809 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it08.json` | 48/54 (89%) | 38/49 (78%) | 141/177 (80%) |
| `search-learned:200000@models/it01.json` | 46/49 (94%) | 44/63 (70%) | 118/168 (70%) |
| `search-learned-g3:200000` | 6/6 (100%) | 12/20 (60%) | 21/86 (24%) |
| `search-access:200000` | 20/86 (23%) | 43/119 (36%) | 284/377 (75%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 81/85 (95%) | 46/70 (66%) | 123/427 (29%) |
| `strong` | 111/111 (100%) | 42/49 (86%) | 84/422 (20%) |
| `ab-guard:4` | 24/154 (16%) | 8/83 (10%) | 112/345 (32%) |

Game length: median 53, range 10-62 complete moves.
