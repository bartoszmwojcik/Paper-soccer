files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, elo-it03.csv
games: 1690 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (110 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it03.json` | +364 | +303 … +436 | 215/280 (77%) |
| 2 | `search-learned-g3:200000` | +277 | +138 … +417 | 21/56 (38%) |
| 3 | `search-access:200000` | +235 | +189 … +284 | 334/526 (63%) |
| 4 | `ab-phase:4` | +182 | +142 … +226 | 276/470 (59%) |
| 5 | `ab-access:4` | +138 | +101 … +178 | 242/470 (51%) |
| 6 | `ab-trap:4` | +111 | +66 … +158 | 231/526 (44%) |
| 7 | `strong` | +108 | +64 … +149 | 228/526 (43%) |
| 8 | `ab-guard:4` | 0 | — | 143/526 (27%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it03.json` | `search-learned-g3:200000` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `ab-trap:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it03.json` | — | 35/56 (35) | 44/56 (38) | 0/0 (0) | 0/0 (0) | 39/56 (45) | 46/56 (46) | 51/56 (50) |
| `search-learned-g3:200000` | 21/56 (21) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) |
| `search-access:200000` | 12/56 (18) | 0/0 (0) | — | 50/94 (54) | 60/94 (60) | 67/94 (63) | 66/94 (64) | 79/94 (75) |
| `ab-phase:4` | 0/0 (0) | 0/0 (0) | 44/94 (40) | — | 65/94 (53) | 50/94 (56) | 52/94 (57) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 0/0 (0) | 34/94 (34) | 29/94 (41) | — | 59/94 (51) | 50/94 (51) | 70/94 (65) |
| `ab-trap:4` | 17/56 (11) | 0/0 (0) | 27/94 (31) | 44/94 (38) | 35/94 (43) | — | 51/94 (47) | 57/94 (62) |
| `strong` | 10/56 (10) | 0/0 (0) | 28/94 (30) | 42/94 (37) | 44/94 (43) | 43/94 (47) | — | 61/94 (61) |
| `ab-guard:4` | 5/56 (6) | 0/0 (0) | 15/94 (19) | 29/94 (24) | 24/94 (29) | 37/94 (32) | 33/94 (33) | — |

Model fit: chi^2 = 27.3 on 13 degrees of freedom (about 13 ± 5 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)
- `ab-trap:4` vs `search-learned:200000@models/it03.json`: 17 of 56, model expects 11 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it03.json` | 6299 | 677 | 636 | 1318 | 14388 |
| `search-learned-g3:200000` | 1406 | 657 | 608 | 1142 | 15857 |
| `search-access:200000` | 12453 | 933 | 750 | 2155 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `ab-trap:4` | 12761 | 418 | 233 | 1407 | 35305 |
| `strong` | 12327 | 803 | 730 | 1644 | 14263 |
| `ab-guard:4` | 11759 | 202 | 58 | 848 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it03.json` | 50/55 (91%) | 45/57 (79%) | 120/168 (71%) |
| `search-learned-g3:200000` | 2/2 (100%) | 5/9 (56%) | 14/45 (31%) |
| `search-access:200000` | 20/69 (29%) | 43/102 (42%) | 271/355 (76%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `ab-trap:4` | 79/85 (93%) | 36/59 (61%) | 116/382 (30%) |
| `strong` | 113/114 (99%) | 42/48 (88%) | 73/364 (20%) |
| `ab-guard:4` | 24/124 (19%) | 7/68 (10%) | 112/334 (34%) |

Game length: median 53, range 10-62 complete moves.
