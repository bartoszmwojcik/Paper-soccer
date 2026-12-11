files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it03.csv, elo-it05.csv
games: 1970 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (130 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it03.json` | +366 | +309 … +431 | 215/280 (77%) |
| 2 | `search-learned:200000@models/it05.json` | +355 | +295 … +423 | 212/280 (76%) |
| 3 | `search-learned-g3:200000` | +280 | +208 … +356 | 43/112 (38%) |
| 4 | `search-access:200000` | +232 | +188 … +277 | 349/582 (60%) |
| 5 | `ab-phase:4` | +183 | +144 … +227 | 276/470 (59%) |
| 6 | `ab-access:4` | +140 | +103 … +179 | 242/470 (51%) |
| 7 | `ab-trap:4` | +118 | +77 … +166 | 247/582 (42%) |
| 8 | `strong` | +108 | +67 … +149 | 238/582 (41%) |
| 9 | `ab-guard:4` | 0 | — | 148/582 (25%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it03.json` | `search-learned:200000@models/it05.json` | `search-learned-g3:200000` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it03.json` | — | 0/0 (0) | 35/56 (35) | 44/56 (38) | 0/0 (0) | 0/0 (0) | 39/56 (45) | 46/56 (46) | 51/56 (50) |
| `search-learned:200000@models/it05.json` | 0/0 (0) | — | 34/56 (34) | 41/56 (37) | 0/0 (0) | 0/0 (0) | 40/56 (45) | 46/56 (45) | 51/56 (50) |
| `search-learned-g3:200000` | 21/56 (21) | 22/56 (22) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `search-access:200000` | 12/56 (18) | 15/56 (19) | 0/0 (0) | — | 50/94 (54) | 60/94 (59) | 67/94 (62) | 66/94 (63) | 79/94 (74) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 44/94 (40) | — | 65/94 (53) | 50/94 (56) | 52/94 (57) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 0/0 (0) | 34/94 (35) | 29/94 (41) | — | 59/94 (50) | 50/94 (51) | 70/94 (65) |
| `ab-trap:4` | 17/56 (11) | 16/56 (11) | 0/0 (0) | 27/94 (32) | 44/94 (38) | 35/94 (44) | — | 51/94 (48) | 57/94 (62) |
| `strong` | 10/56 (10) | 10/56 (11) | 0/0 (0) | 28/94 (31) | 42/94 (37) | 44/94 (43) | 43/94 (46) | — | 61/94 (61) |
| `ab-guard:4` | 5/56 (6) | 5/56 (6) | 0/0 (0) | 15/94 (20) | 29/94 (24) | 24/94 (29) | 37/94 (32) | 33/94 (33) | — |

Model fit: chi^2 = 31.3 on 17 degrees of freedom (about 17 ± 6 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `ab-trap:4` vs `search-learned:200000@models/it03.json`: 17 of 56, model expects 11 (|z| = 2.1)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it03.json` | 6299 | 677 | 636 | 1318 | 14388 |
| `search-learned:200000@models/it05.json` | 6228 | 571 | 535 | 1106 | 7831 |
| `search-learned-g3:200000` | 2804 | 592 | 549 | 1066 | 15857 |
| `search-access:200000` | 13517 | 905 | 730 | 2110 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 14136 | 404 | 223 | 1365 | 35305 |
| `strong` | 13769 | 768 | 695 | 1599 | 41524 |
| `ab-guard:4` | 12649 | 194 | 55 | 827 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it03.json` | 50/55 (91%) | 45/57 (79%) | 120/168 (71%) |
| `search-learned:200000@models/it05.json` | 53/59 (90%) | 44/58 (76%) | 115/163 (71%) |
| `search-learned-g3:200000` | 4/4 (100%) | 11/18 (61%) | 28/90 (31%) |
| `search-access:200000` | 20/90 (22%) | 43/117 (37%) | 286/375 (76%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 80/87 (92%) | 41/71 (58%) | 126/424 (30%) |
| `strong` | 116/117 (99%) | 44/55 (80%) | 78/410 (19%) |
| `ab-guard:4` | 24/155 (15%) | 8/83 (10%) | 116/344 (34%) |

Game length: median 52, range 10-62 complete moves.
