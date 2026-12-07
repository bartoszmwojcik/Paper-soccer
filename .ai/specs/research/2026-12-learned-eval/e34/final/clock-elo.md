files: .ai/specs/research/2026-12-learned-eval/e34/final/clock-old.csv, .ai/specs/research/2026-12-learned-eval/e34/final/clock-new.csv
games: 2850 on 95 seeds (1002-600053); dropped degenerate seeds: [1001, 1008, 1015, 600001, 600005, 600026, 600033, 600040] (240 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, strong = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | +283 | +251 … +321 | 648/950 (68%) |
| 2 | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | +272 | +239 … +308 | 632/950 (67%) |
| 3 | `search-learned-g3:200000` | +167 | +137 … +198 | 475/950 (50%) |
| 4 | `search-learned:200000` | +166 | +138 … +198 | 473/950 (50%) |
| 5 | `search-access` | +110 | +80 … +143 | 388/950 (41%) |
| 6 | `strong` | 0 | — | 234/950 (25%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | `search-learned-g3:200000` | `search-learned:200000` | `search-access` | `strong` |
|---|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | — | 96/190 (98) | 120/190 (126) | 124/190 (126) | 147/190 (139) | 161/190 (159) |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 94/190 (92) | — | 123/190 (123) | 128/190 (123) | 141/190 (136) | 146/190 (157) |
| `search-learned-g3:200000` | 70/190 (64) | 67/190 (67) | — | 95/190 (95) | 105/190 (110) | 138/190 (137) |
| `search-learned:200000` | 66/190 (64) | 62/190 (67) | 95/190 (95) | — | 121/190 (110) | 129/190 (137) |
| `search-access` | 43/190 (51) | 49/190 (54) | 85/190 (80) | 69/190 (80) | — | 142/190 (124) |
| `strong` | 29/190 (31) | 44/190 (33) | 52/190 (53) | 61/190 (53) | 48/190 (66) | — |

Model fit: chi^2 = 21.0 on 10 degrees of freedom (about 10 ± 4 expected if the ratings are transitive).
- `search-access` vs `strong`: 142 of 190, model expects 124 (|z| = 2.7)
- `search-learned:200000@learn/runs/mlp-b/models/it02.json` vs `strong`: 146 of 190, model expects 157 (|z| = 2.1)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 22451 | 925 | 1002 | 1005 | 9020 |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 22572 | 926 | 1002 | 1004 | 6355 |
| `search-learned-g3:200000` | 23075 | 931 | 1002 | 1005 | 6745 |
| `search-learned:200000` | 23199 | 931 | 1002 | 1005 | 7246 |
| `search-access` | 20683 | 924 | 1002 | 1005 | 6675 |
| `strong` | 24268 | 929 | 1002 | 1005 | 6343 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 85/121 (70%) | 100/168 (60%) | 463/661 (70%) |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 54/124 (44%) | 83/146 (57%) | 495/680 (73%) |
| `search-learned-g3:200000` | 86/91 (95%) | 100/143 (70%) | 289/716 (40%) |
| `search-learned:200000` | 81/92 (88%) | 83/129 (64%) | 309/729 (42%) |
| `search-access` | 0/223 (0%) | 4/197 (2%) | 384/530 (72%) |
| `strong` | 40/41 (98%) | 71/99 (72%) | 123/810 (15%) |

Game length: median 52, range 12-62 complete moves.
