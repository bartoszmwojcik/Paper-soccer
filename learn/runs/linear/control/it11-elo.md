files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it05.csv, elo-it11.csv
games: 1746 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (114 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it05.json` | +287 | +233 … +356 | 119/168 (71%) |
| 2 | `search-learned:200000@models/it11.json` | +266 | +214 … +325 | 115/168 (68%) |
| 3 | `search-access:200000` | +245 | +203 … +292 | 369/582 (63%) |
| 4 | `ab-phase:4` | +189 | +149 … +233 | 276/470 (59%) |
| 5 | `ab-access:4` | +145 | +107 … +185 | 242/470 (51%) |
| 6 | `strong` | +126 | +86 … +169 | 260/582 (45%) |
| 7 | `ab-trap:4` | +110 | +63 … +158 | 214/470 (46%) |
| 8 | `ab-guard:4` | 0 | — | 151/582 (26%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it05.json` | `search-learned:200000@models/it11.json` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | — | 0/0 (0) | 31/56 (31) | 0/0 (0) | 0/0 (0) | 39/56 (40) | 0/0 (0) | 49/56 (47) |
| `search-learned:200000@models/it11.json` | 0/0 (0) | — | 34/56 (30) | 0/0 (0) | 0/0 (0) | 31/56 (39) | 0/0 (0) | 50/56 (46) |
| `search-access:200000` | 25/56 (25) | 22/56 (26) | — | 50/94 (55) | 60/94 (60) | 66/94 (62) | 67/94 (64) | 79/94 (76) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 44/94 (39) | — | 65/94 (53) | 52/94 (55) | 50/94 (58) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 34/94 (34) | 29/94 (41) | — | 50/94 (50) | 59/94 (52) | 70/94 (66) |
| `strong` | 17/56 (16) | 25/56 (17) | 28/94 (32) | 42/94 (39) | 44/94 (44) | — | 43/94 (49) | 61/94 (63) |
| `ab-trap:4` | 0/0 (0) | 0/0 (0) | 27/94 (30) | 44/94 (36) | 35/94 (42) | 51/94 (45) | — | 57/94 (61) |
| `ab-guard:4` | 7/56 (9) | 6/56 (10) | 15/94 (18) | 29/94 (24) | 24/94 (28) | 33/94 (31) | 37/94 (33) | — |

Model fit: chi^2 = 28.5 on 14 degrees of freedom (about 14 ± 5 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `search-learned:200000@models/it11.json` vs `strong`: 31 of 56, model expects 39 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | 3798 | 525 | 498 | 955 | 12307 |
| `search-learned:200000@models/it11.json` | 3708 | 482 | 456 | 898 | 4374 |
| `search-access:200000` | 14081 | 870 | 691 | 2081 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `strong` | 13672 | 755 | 684 | 1603 | 14263 |
| `ab-trap:4` | 11368 | 432 | 243 | 1440 | 35305 |
| `ab-guard:4` | 12831 | 193 | 55 | 820 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it05.json` | 34/36 (94%) | 25/27 (93%) | 60/105 (57%) |
| `search-learned:200000@models/it11.json` | 29/31 (94%) | 36/41 (88%) | 50/96 (52%) |
| `search-access:200000` | 20/60 (33%) | 44/114 (39%) | 305/408 (75%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 115/117 (98%) | 44/57 (77%) | 101/408 (25%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/147 (16%) | 8/78 (10%) | 119/357 (33%) |

Game length: median 53, range 10-62 complete moves.
