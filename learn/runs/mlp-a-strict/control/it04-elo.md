files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, learn/runs/mlp-a-strict/work/elo-it10.csv, learn/runs/mlp-a-strict/work/elo-it04.csv
games: 1970 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (130 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it04.json` | +413 | +354 … +490 | 231/280 (82%) |
| 2 | `search-learned:200000@models/it10.json` | +344 | +281 … +420 | 213/280 (76%) |
| 3 | `search-learned-g3:200000` | +236 | +169 … +307 | 34/112 (30%) |
| 4 | `search-access:200000` | +227 | +183 … +273 | 344/582 (59%) |
| 5 | `ab-phase:4` | +180 | +142 … +223 | 276/470 (59%) |
| 6 | `ab-access:4` | +137 | +99 … +174 | 242/470 (51%) |
| 7 | `ab-trap:4` | +113 | +70 … +157 | 243/582 (42%) |
| 8 | `strong` | +107 | +68 … +147 | 238/582 (41%) |
| 9 | `ab-guard:4` | 0 | — | 149/582 (26%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it04.json` | `search-learned:200000@models/it10.json` | `search-learned-g3:200000` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it04.json` | — | 0/0 (0) | 39/56 (41) | 45/56 (42) | 0/0 (0) | 0/0 (0) | 46/56 (48) | 51/56 (48) | 50/56 (51) |
| `search-learned:200000@models/it10.json` | 0/0 (0) | — | 39/56 (36) | 45/56 (37) | 0/0 (0) | 0/0 (0) | 37/56 (44) | 41/56 (45) | 51/56 (49) |
| `search-learned-g3:200000` | 17/56 (15) | 17/56 (20) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `search-access:200000` | 11/56 (14) | 11/56 (19) | 0/0 (0) | — | 50/94 (53) | 60/94 (59) | 67/94 (62) | 66/94 (63) | 79/94 (74) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 44/94 (41) | — | 65/94 (53) | 50/94 (56) | 52/94 (57) | 65/94 (69) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 34/94 (35) | 29/94 (41) | — | 59/94 (50) | 50/94 (51) | 70/94 (65) |
| `ab-trap:4` | 10/56 (8) | 19/56 (12) | 0/0 (0) | 27/94 (32) | 44/94 (38) | 35/94 (44) | — | 51/94 (48) | 57/94 (62) |
| `strong` | 5/56 (8) | 15/56 (11) | 0/0 (0) | 28/94 (31) | 42/94 (37) | 44/94 (43) | 43/94 (46) | — | 61/94 (61) |
| `ab-guard:4` | 6/56 (5) | 5/56 (7) | 0/0 (0) | 15/94 (20) | 29/94 (25) | 24/94 (29) | 37/94 (32) | 33/94 (33) | — |

Model fit: chi^2 = 37.1 on 17 degrees of freedom (about 17 ± 6 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `ab-trap:4` vs `search-learned:200000@models/it10.json`: 19 of 56, model expects 12 (|z| = 2.4)
- `search-access:200000` vs `search-learned:200000@models/it10.json`: 11 of 56, model expects 19 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it04.json` | 6860 | 994 | 746 | 2615 | 5824 |
| `search-learned:200000@models/it10.json` | 6379 | 925 | 724 | 2283 | 11429 |
| `search-learned-g3:200000` | 2875 | 702 | 635 | 1378 | 10708 |
| `search-access:200000` | 13593 | 931 | 747 | 2168 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 14215 | 398 | 222 | 1338 | 35305 |
| `strong` | 13834 | 790 | 715 | 1623 | 14263 |
| `ab-guard:4` | 13059 | 193 | 56 | 824 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it04.json` | 22/27 (81%) | 46/56 (82%) | 163/197 (83%) |
| `search-learned:200000@models/it10.json` | 32/48 (67%) | 50/62 (81%) | 131/170 (77%) |
| `search-learned-g3:200000` | 5/5 (100%) | 8/10 (80%) | 21/97 (22%) |
| `search-access:200000` | 21/81 (26%) | 44/128 (34%) | 279/373 (75%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 88/92 (96%) | 40/57 (70%) | 115/433 (27%) |
| `strong` | 116/116 (100%) | 44/50 (88%) | 78/416 (19%) |
| `ab-guard:4` | 24/120 (20%) | 7/102 (7%) | 118/360 (33%) |

Game length: median 53, range 10-62 complete moves.
