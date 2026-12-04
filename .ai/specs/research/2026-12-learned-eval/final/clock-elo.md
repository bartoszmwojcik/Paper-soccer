files: .ai/specs/research/2026-12-learned-eval/final/clock.csv
games: 564 on 47 seeds (1002-1050); dropped degenerate seeds: [1001, 1008, 1015] (36 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, strong = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000` | +159 | +108 … +215 | 167/282 (59%) |
| 2 | `search-learned-g3:200000` | +155 | +109 … +201 | 165/282 (59%) |
| 3 | `search-access` | +121 | +69 … +177 | 147/282 (52%) |
| 4 | `strong` | 0 | — | 85/282 (30%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000` | `search-learned-g3:200000` | `search-access` | `strong` |
|---|---|---|---|---|
| `search-learned:200000` | — | 47/94 (48) | 55/94 (52) | 65/94 (67) |
| `search-learned-g3:200000` | 47/94 (46) | — | 53/94 (52) | 65/94 (67) |
| `search-access` | 39/94 (42) | 41/94 (42) | — | 67/94 (63) |
| `strong` | 29/94 (27) | 29/94 (27) | 27/94 (31) | — |

Model fit: chi^2 = 1.7 on 3 degrees of freedom (about 3 ± 2 expected if the ratings are transitive).
- no pair deviates by more than 2 standard deviations

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000` | 6871 | 937 | 1002 | 1005 | 24970 |
| `search-learned-g3:200000` | 6960 | 950 | 1002 | 1004 | 77460 |
| `search-access` | 6639 | 936 | 1002 | 1005 | 38373 |
| `strong` | 7227 | 929 | 1002 | 1005 | 4616 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000` | 26/35 (74%) | 21/38 (55%) | 120/209 (57%) |
| `search-learned-g3:200000` | 24/25 (96%) | 24/38 (63%) | 117/219 (53%) |
| `search-access` | 0/55 (0%) | 1/37 (3%) | 146/190 (77%) |
| `strong` | 15/15 (100%) | 27/33 (82%) | 43/234 (18%) |

Game length: median 54, range 16-62 complete moves.
