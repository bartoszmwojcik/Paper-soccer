files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it01.csv
games: 1690 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (110 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it01.json` | +332 | +268 … +397 | 208/280 (74%) |
| 2 | `search-access:200000` | +240 | +197 … +291 | 337/526 (64%) |
| 3 | `search-learned-g3:200000` | +232 | +106 … +347 | 20/56 (36%) |
| 4 | `ab-phase:4` | +187 | +148 … +231 | 276/470 (59%) |
| 5 | `ab-access:4` | +143 | +106 … +182 | 242/470 (51%) |
| 6 | `ab-trap:4` | +121 | +79 … +169 | 237/526 (45%) |
| 7 | `strong` | +111 | +68 … +154 | 229/526 (44%) |
| 8 | `ab-guard:4` | 0 | — | 141/526 (27%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it01.json` | `search-access:200000` | `search-learned-g3:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it01.json` | — | 41/56 (35) | 36/56 (36) | 0/0 (0) | 0/0 (0) | 33/56 (43) | 45/56 (44) | 53/56 (49) |
| `search-access:200000` | 15/56 (21) | — | 0/0 (0) | 50/94 (54) | 60/94 (60) | 67/94 (63) | 66/94 (64) | 79/94 (75) |
| `search-learned-g3:200000` | 20/56 (20) | 0/0 (0) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `ab-phase:4` | 0/0 (0) | 44/94 (40) | 0/0 (0) | — | 65/94 (53) | 50/94 (56) | 52/94 (57) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 34/94 (34) | 0/0 (0) | 29/94 (41) | — | 59/94 (50) | 50/94 (51) | 70/94 (65) |
| `ab-trap:4` | 23/56 (13) | 27/94 (31) | 0/0 (0) | 44/94 (38) | 35/94 (44) | — | 51/94 (48) | 57/94 (63) |
| `strong` | 11/56 (12) | 28/94 (30) | 0/0 (0) | 42/94 (37) | 44/94 (43) | 43/94 (46) | — | 61/94 (62) |
| `ab-guard:4` | 3/56 (7) | 15/94 (19) | 0/0 (0) | 29/94 (24) | 24/94 (29) | 37/94 (31) | 33/94 (32) | — |

Model fit: chi^2 = 36.0 on 13 degrees of freedom (about 13 ± 5 expected if the ratings are transitive).
- `ab-trap:4` vs `search-learned:200000@models/it01.json`: 23 of 56, model expects 13 (|z| = 3.2)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it01.json` | 6345 | 630 | 588 | 1234 | 12711 |
| `search-access:200000` | 12556 | 926 | 742 | 2157 | 27737 |
| `search-learned-g3:200000` | 1375 | 606 | 548 | 1141 | 7782 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 12787 | 423 | 231 | 1431 | 35305 |
| `strong` | 12364 | 803 | 728 | 1649 | 14263 |
| `ab-guard:4` | 11687 | 199 | 58 | 846 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it01.json` | 46/49 (94%) | 44/63 (70%) | 118/168 (70%) |
| `search-access:200000` | 20/64 (31%) | 43/103 (42%) | 274/359 (76%) |
| `search-learned-g3:200000` | 3/3 (100%) | 7/11 (64%) | 10/42 (24%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 78/82 (95%) | 41/62 (66%) | 118/382 (31%) |
| `strong` | 111/111 (100%) | 41/47 (87%) | 77/368 (21%) |
| `ab-guard:4` | 24/128 (19%) | 8/69 (12%) | 109/329 (33%) |

Game length: median 53, range 10-62 complete moves.
