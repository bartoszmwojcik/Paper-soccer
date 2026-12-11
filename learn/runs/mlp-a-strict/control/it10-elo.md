files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, learn/runs/mlp-a-strict/work/elo-it10.csv
games: 1690 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (110 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it10.json` | +337 | +271 … +418 | 213/280 (76%) |
| 2 | `search-access:200000` | +232 | +189 … +281 | 333/526 (63%) |
| 3 | `search-learned-g3:200000` | +195 | +88 … +309 | 17/56 (30%) |
| 4 | `ab-phase:4` | +183 | +144 … +229 | 276/470 (59%) |
| 5 | `ab-access:4` | +140 | +103 … +179 | 242/470 (51%) |
| 6 | `ab-trap:4` | +113 | +70 … +161 | 233/526 (44%) |
| 7 | `strong` | +113 | +72 … +156 | 233/526 (44%) |
| 8 | `ab-guard:4` | 0 | — | 143/526 (27%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it10.json` | `search-access:200000` | `search-learned-g3:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it10.json` | — | 45/56 (36) | 39/56 (39) | 0/0 (0) | 0/0 (0) | 37/56 (44) | 41/56 (44) | 51/56 (49) |
| `search-access:200000` | 11/56 (20) | — | 0/0 (0) | 50/94 (54) | 60/94 (59) | 67/94 (63) | 66/94 (63) | 79/94 (74) |
| `search-learned-g3:200000` | 17/56 (17) | 0/0 (0) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `ab-phase:4` | 0/0 (0) | 44/94 (40) | 0/0 (0) | — | 65/94 (53) | 50/94 (56) | 52/94 (56) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 34/94 (35) | 0/0 (0) | 29/94 (41) | — | 59/94 (51) | 50/94 (51) | 70/94 (65) |
| `ab-trap:4` | 19/56 (12) | 27/94 (31) | 0/0 (0) | 44/94 (38) | 35/94 (43) | — | 51/94 (47) | 57/94 (62) |
| `strong` | 15/56 (12) | 28/94 (31) | 0/0 (0) | 42/94 (38) | 44/94 (43) | 43/94 (47) | — | 61/94 (62) |
| `ab-guard:4` | 5/56 (7) | 15/94 (20) | 0/0 (0) | 29/94 (24) | 24/94 (29) | 37/94 (32) | 33/94 (32) | — |

Model fit: chi^2 = 32.5 on 13 degrees of freedom (about 13 ± 5 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `search-access:200000` vs `search-learned:200000@models/it10.json`: 11 of 56, model expects 20 (|z| = 2.5)
- `ab-trap:4` vs `search-learned:200000@models/it10.json`: 19 of 56, model expects 12 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it10.json` | 6379 | 925 | 724 | 2283 | 11429 |
| `search-access:200000` | 12505 | 941 | 751 | 2189 | 27737 |
| `search-learned-g3:200000` | 1443 | 699 | 625 | 1428 | 10708 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 12711 | 415 | 230 | 1395 | 35305 |
| `strong` | 12298 | 814 | 738 | 1662 | 14263 |
| `ab-guard:4` | 11829 | 200 | 58 | 848 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it10.json` | 32/48 (67%) | 50/62 (81%) | 131/170 (77%) |
| `search-access:200000` | 21/63 (33%) | 43/111 (39%) | 269/352 (76%) |
| `search-learned-g3:200000` | 3/3 (100%) | 2/3 (67%) | 12/50 (24%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 86/90 (96%) | 38/54 (70%) | 109/382 (29%) |
| `strong` | 115/115 (100%) | 43/48 (90%) | 75/363 (21%) |
| `ab-guard:4` | 24/116 (21%) | 7/75 (9%) | 112/335 (33%) |

Game length: median 53, range 10-62 complete moves.
