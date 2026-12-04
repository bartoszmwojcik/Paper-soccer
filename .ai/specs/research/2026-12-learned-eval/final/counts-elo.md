files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, .ai/specs/research/2026-12-learned-eval/final/counts-learned.csv, .ai/specs/research/2026-12-learned-eval/final/counts-g3.csv
games: 2632 on 47 seeds (1002-1050); dropped degenerate seeds: [1001, 1008, 1015] (168 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned-g3:200000` | +285 | +245 … +331 | 452/658 (69%) |
| 2 | `search-learned:200000` | +242 | +206 … +279 | 410/658 (62%) |
| 3 | `search-access:200000` | +229 | +189 … +270 | 397/658 (60%) |
| 4 | `ab-phase:4` | +171 | +133 … +214 | 338/658 (51%) |
| 5 | `ab-trap:4` | +135 | +98 … +180 | 301/658 (46%) |
| 6 | `ab-access:4` | +124 | +86 … +159 | 289/658 (44%) |
| 7 | `strong` | +109 | +69 … +151 | 274/658 (42%) |
| 8 | `ab-guard:4` | 0 | — | 171/658 (26%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned-g3:200000` | `search-learned:200000` | `search-access:200000` | `ab-phase:4` | `ab-trap:4` | `ab-access:4` | `strong` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|
| `search-learned-g3:200000` | — | 50/94 (53) | 59/94 (55) | 69/94 (62) | 52/94 (66) | 71/94 (67) | 71/94 (69) | 80/94 (79) |
| `search-learned:200000` | 44/94 (41) | — | 54/94 (49) | 57/94 (56) | 49/94 (61) | 70/94 (62) | 61/94 (64) | 75/94 (75) |
| `search-access:200000` | 35/94 (39) | 40/94 (45) | — | 50/94 (55) | 67/94 (59) | 60/94 (61) | 66/94 (63) | 79/94 (74) |
| `ab-phase:4` | 25/94 (32) | 37/94 (38) | 44/94 (39) | — | 50/94 (52) | 65/94 (53) | 52/94 (55) | 65/94 (68) |
| `ab-trap:4` | 42/94 (28) | 45/94 (33) | 27/94 (35) | 44/94 (42) | — | 35/94 (49) | 51/94 (51) | 57/94 (64) |
| `ab-access:4` | 23/94 (27) | 24/94 (32) | 34/94 (33) | 29/94 (41) | 59/94 (45) | — | 50/94 (49) | 70/94 (63) |
| `strong` | 23/94 (25) | 33/94 (30) | 28/94 (31) | 42/94 (39) | 43/94 (43) | 44/94 (45) | — | 61/94 (61) |
| `ab-guard:4` | 14/94 (15) | 19/94 (19) | 15/94 (20) | 29/94 (26) | 37/94 (30) | 24/94 (31) | 33/94 (33) | — |

Model fit: chi^2 = 51.7 on 21 degrees of freedom (about 21 ± 6 expected if the ratings are transitive).
- `ab-trap:4` vs `search-learned-g3:200000`: 42 of 94, model expects 28 (|z| = 3.2)
- `ab-access:4` vs `ab-trap:4`: 59 of 94, model expects 45 (|z| = 2.8)
- `ab-trap:4` vs `search-learned:200000`: 45 of 94, model expects 33 (|z| = 2.6)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.4)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned-g3:200000` | 14271 | 685 | 623 | 1353 | 13637 |
| `search-learned:200000` | 14913 | 680 | 617 | 1380 | 15174 |
| `search-access:200000` | 15542 | 890 | 707 | 2095 | 29533 |
| `ab-phase:4` | 15237 | 311 | 161 | 1037 | 12974 |
| `ab-trap:4` | 16199 | 400 | 214 | 1351 | 47371 |
| `ab-access:4` | 14106 | 414 | 190 | 1523 | 21405 |
| `strong` | 15703 | 760 | 682 | 1565 | 24555 |
| `ab-guard:4` | 14241 | 188 | 53 | 800 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned-g3:200000` | 175/178 (98%) | 75/95 (79%) | 202/385 (52%) |
| `search-learned:200000` | 132/136 (97%) | 75/99 (76%) | 203/423 (48%) |
| `search-access:200000` | 20/95 (21%) | 43/121 (36%) | 334/442 (76%) |
| `ab-phase:4` | 4/135 (3%) | 74/99 (75%) | 260/424 (61%) |
| `ab-trap:4` | 80/87 (92%) | 45/68 (66%) | 176/503 (35%) |
| `ab-access:4` | 1/178 (1%) | 11/117 (9%) | 277/363 (76%) |
| `strong` | 113/116 (97%) | 52/63 (83%) | 109/479 (23%) |
| `ab-guard:4` | 24/173 (14%) | 8/104 (8%) | 139/381 (36%) |

Game length: median 52, range 9-62 complete moves.
