files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it05.csv, elo-it11.csv, elo-it12.csv
games: 1914 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (126 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it05.json` | +285 | +231 … +354 | 119/168 (71%) |
| 2 | `search-learned:200000@models/it11.json` | +265 | +214 … +322 | 115/168 (68%) |
| 3 | `search-access:200000` | +241 | +203 … +283 | 395/638 (62%) |
| 4 | `search-learned:200000@models/it12.json` | +236 | +178 … +298 | 109/168 (65%) |
| 5 | `ab-phase:4` | +188 | +149 … +230 | 276/470 (59%) |
| 6 | `ab-access:4` | +144 | +107 … +182 | 242/470 (51%) |
| 7 | `strong` | +127 | +87 … +168 | 281/638 (44%) |
| 8 | `ab-trap:4` | +108 | +65 … +155 | 214/470 (46%) |
| 9 | `ab-guard:4` | 0 | — | 163/638 (26%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it05.json` | `search-learned:200000@models/it11.json` | `search-access:200000` | `search-learned:200000@models/it12.json` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | — | 0/0 (0) | 31/56 (32) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 39/56 (40) | 0/0 (0) | 49/56 (47) |
| `search-learned:200000@models/it11.json` | 0/0 (0) | — | 34/56 (30) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 31/56 (39) | 0/0 (0) | 50/56 (46) |
| `search-access:200000` | 25/56 (24) | 22/56 (26) | — | 26/56 (28) | 50/94 (54) | 60/94 (60) | 66/94 (62) | 67/94 (64) | 79/94 (75) |
| `search-learned:200000@models/it12.json` | 0/0 (0) | 0/0 (0) | 30/56 (28) | — | 0/0 (0) | 0/0 (0) | 35/56 (36) | 0/0 (0) | 44/56 (45) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 44/94 (40) | 0/0 (0) | — | 65/94 (53) | 52/94 (55) | 50/94 (58) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 34/94 (34) | 0/0 (0) | 29/94 (41) | — | 50/94 (49) | 59/94 (52) | 70/94 (65) |
| `strong` | 17/56 (16) | 25/56 (17) | 28/94 (32) | 21/56 (20) | 42/94 (39) | 44/94 (45) | — | 43/94 (50) | 61/94 (63) |
| `ab-trap:4` | 0/0 (0) | 0/0 (0) | 27/94 (30) | 0/0 (0) | 44/94 (36) | 35/94 (42) | 51/94 (44) | — | 57/94 (61) |
| `ab-guard:4` | 7/56 (9) | 6/56 (10) | 15/94 (19) | 12/56 (11) | 29/94 (24) | 24/94 (29) | 33/94 (31) | 37/94 (33) | — |

Model fit: chi^2 = 29.2 on 16 degrees of freedom (about 16 ± 6 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `search-learned:200000@models/it11.json` vs `strong`: 31 of 56, model expects 39 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it05.json` | 3798 | 525 | 498 | 955 | 12307 |
| `search-learned:200000@models/it11.json` | 3708 | 482 | 456 | 898 | 4374 |
| `search-access:200000` | 15413 | 848 | 673 | 2047 | 62197 |
| `search-learned:200000@models/it12.json` | 3802 | 574 | 538 | 1087 | 11864 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `strong` | 15058 | 732 | 655 | 1556 | 23878 |
| `ab-trap:4` | 11368 | 432 | 243 | 1440 | 35305 |
| `ab-guard:4` | 13889 | 191 | 53 | 805 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it05.json` | 34/36 (94%) | 25/27 (93%) | 60/105 (57%) |
| `search-learned:200000@models/it11.json` | 29/31 (94%) | 36/41 (88%) | 50/96 (52%) |
| `search-access:200000` | 20/70 (29%) | 45/123 (37%) | 330/445 (74%) |
| `search-learned:200000@models/it12.json` | 27/30 (90%) | 35/42 (83%) | 47/96 (49%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 118/120 (98%) | 49/68 (72%) | 114/450 (25%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/164 (15%) | 9/100 (9%) | 130/374 (35%) |

Game length: median 52, range 10-62 complete moves.
