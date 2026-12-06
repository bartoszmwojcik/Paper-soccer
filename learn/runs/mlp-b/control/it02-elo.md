files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it02.csv
games: 1690 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (110 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it02.json` | +347 | +286 … +426 | 210/280 (75%) |
| 2 | `search-learned-g3:200000` | +273 | +159 … +391 | 22/56 (39%) |
| 3 | `search-access:200000` | +233 | +189 … +282 | 332/526 (63%) |
| 4 | `ab-phase:4` | +184 | +144 … +229 | 276/470 (59%) |
| 5 | `ab-access:4` | +140 | +103 … +180 | 242/470 (51%) |
| 6 | `ab-trap:4` | +115 | +69 … +162 | 233/526 (44%) |
| 7 | `strong` | +115 | +71 … +158 | 233/526 (44%) |
| 8 | `ab-guard:4` | 0 | — | 142/526 (27%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it02.json` | `search-learned-g3:200000` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it02.json` | — | 34/56 (34) | 46/56 (37) | 0/0 (0) | 0/0 (0) | 37/56 (44) | 41/56 (44) | 52/56 (49) |
| `search-learned-g3:200000` | 22/56 (22) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `search-access:200000` | 10/56 (19) | 0/0 (0) | — | 50/94 (54) | 60/94 (59) | 67/94 (62) | 66/94 (62) | 79/94 (75) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 44/94 (40) | — | 65/94 (53) | 50/94 (56) | 52/94 (56) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 34/94 (35) | 29/94 (41) | — | 59/94 (50) | 50/94 (50) | 70/94 (65) |
| `ab-trap:4` | 19/56 (12) | 0/0 (0) | 27/94 (32) | 44/94 (38) | 35/94 (44) | — | 51/94 (47) | 57/94 (62) |
| `strong` | 15/56 (12) | 0/0 (0) | 28/94 (32) | 42/94 (38) | 44/94 (44) | 43/94 (47) | — | 61/94 (62) |
| `ab-guard:4` | 4/56 (7) | 0/0 (0) | 15/94 (19) | 29/94 (24) | 24/94 (29) | 37/94 (32) | 33/94 (32) | — |

Model fit: chi^2 = 34.9 on 13 degrees of freedom (about 13 ± 5 expected if the ratings are transitive).
- `search-access:200000` vs `search-learned:200000@models/it02.json`: 10 of 56, model expects 19 (|z| = 2.6)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `ab-trap:4` vs `search-learned:200000@models/it02.json`: 19 of 56, model expects 12 (|z| = 2.4)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it02.json` | 6440 | 830 | 648 | 2038 | 11845 |
| `search-learned-g3:200000` | 1382 | 610 | 569 | 1162 | 3519 |
| `search-access:200000` | 12586 | 927 | 746 | 2152 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 12776 | 418 | 234 | 1402 | 35305 |
| `strong` | 12247 | 804 | 731 | 1647 | 14263 |
| `ab-guard:4` | 11857 | 201 | 59 | 848 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it02.json` | 30/45 (67%) | 45/64 (70%) | 135/171 (79%) |
| `search-learned-g3:200000` | 6/6 (100%) | 6/6 (100%) | 10/44 (23%) |
| `search-access:200000` | 20/55 (36%) | 43/115 (37%) | 269/356 (76%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 82/86 (95%) | 38/56 (68%) | 113/384 (29%) |
| `strong` | 116/116 (100%) | 46/52 (88%) | 71/358 (20%) |
| `ab-guard:4` | 24/121 (20%) | 7/64 (11%) | 111/341 (33%) |

Game length: median 53, range 9-62 complete moves.
