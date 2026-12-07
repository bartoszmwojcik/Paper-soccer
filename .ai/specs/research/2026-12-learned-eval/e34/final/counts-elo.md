files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, .ai/specs/research/2026-12-learned-eval/final/counts-learned.csv, .ai/specs/research/2026-12-learned-eval/final/counts-g3.csv, .ai/specs/research/2026-12-learned-eval/e34/final/counts-old-a.csv, .ai/specs/research/2026-12-learned-eval/e34/final/counts-old-b.csv, .ai/specs/research/2026-12-learned-eval/e34/final/counts-new.csv
games: 16740 on 186 seeds (1002-600150); dropped degenerate seeds: [1001, 1008, 1015, 600001, 600005, 600026, 600033, 600040, 600068, 600075, 600082, 600089, 600096, 600138] (1260 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | +405 | +388 … +424 | 2495/3348 (75%) |
| 2 | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | +403 | +384 … +422 | 2487/3348 (74%) |
| 3 | `search-learned-g3:200000` | +297 | +280 … +315 | 2026/3348 (61%) |
| 4 | `search-learned:200000` | +274 | +255 … +294 | 1920/3348 (57%) |
| 5 | `search-access:200000` | +219 | +204 … +237 | 1656/3348 (49%) |
| 6 | `ab-phase:4` | +201 | +184 … +220 | 1568/3348 (47%) |
| 7 | `ab-trap:4` | +169 | +151 … +190 | 1415/3348 (42%) |
| 8 | `strong` | +147 | +131 … +165 | 1311/3348 (39%) |
| 9 | `ab-access:4` | +116 | +99 … +134 | 1167/3348 (35%) |
| 10 | `ab-guard:4` | 0 | — | 695/3348 (21%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | `search-learned-g3:200000` | `search-learned:200000` | `search-access:200000` | `ab-phase:4` | `ab-trap:4` | `strong` | `ab-access:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | — | 177/372 (187) | 245/372 (242) | 230/372 (253) | 309/372 (277) | 286/372 (284) | 269/372 (296) | 299/372 (303) | 333/372 (313) | 347/372 (339) |
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 195/372 (185) | — | 235/372 (241) | 259/372 (252) | 286/372 (276) | 286/372 (283) | 274/372 (295) | 291/372 (302) | 324/372 (312) | 337/372 (339) |
| `search-learned-g3:200000` | 127/372 (130) | 137/372 (131) | — | 192/372 (198) | 233/372 (227) | 255/372 (236) | 222/372 (251) | 252/372 (262) | 287/372 (275) | 321/372 (315) |
| `search-learned:200000` | 142/372 (119) | 113/372 (120) | 180/372 (174) | — | 230/372 (215) | 236/372 (225) | 211/372 (241) | 227/372 (251) | 273/372 (266) | 308/372 (308) |
| `search-access:200000` | 63/372 (95) | 86/372 (96) | 139/372 (145) | 142/372 (157) | — | 189/372 (196) | 255/372 (213) | 251/372 (224) | 242/372 (240) | 289/372 (290) |
| `ab-phase:4` | 86/372 (88) | 86/372 (89) | 117/372 (136) | 136/372 (147) | 183/372 (176) | — | 209/372 (203) | 213/372 (215) | 272/372 (231) | 266/372 (283) |
| `ab-trap:4` | 103/372 (76) | 98/372 (77) | 150/372 (121) | 161/372 (131) | 117/372 (159) | 163/372 (169) | — | 217/372 (198) | 153/372 (214) | 253/372 (270) |
| `strong` | 73/372 (69) | 81/372 (70) | 120/372 (110) | 145/372 (121) | 121/372 (148) | 159/372 (157) | 155/372 (174) | — | 189/372 (203) | 268/372 (260) |
| `ab-access:4` | 39/372 (59) | 48/372 (60) | 85/372 (97) | 99/372 (106) | 130/372 (132) | 100/372 (141) | 219/372 (158) | 183/372 (169) | — | 264/372 (246) |
| `ab-guard:4` | 25/372 (33) | 35/372 (33) | 51/372 (57) | 64/372 (64) | 83/372 (82) | 106/372 (89) | 119/372 (102) | 104/372 (112) | 108/372 (126) | — |

Model fit: chi^2 = 210.2 on 36 degrees of freedom (about 36 ± 8 expected if the ratings are transitive).
- `ab-access:4` vs `ab-trap:4`: 219 of 372, model expects 158 (|z| = 6.4)
- `ab-trap:4` vs `search-access:200000`: 117 of 372, model expects 159 (|z| = 4.4)
- `ab-access:4` vs `ab-phase:4`: 100 of 372, model expects 141 (|z| = 4.4)
- `search-access:200000` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 63 of 372, model expects 95 (|z| = 3.8)
- `ab-trap:4` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 103 of 372, model expects 76 (|z| = 3.4)
- `ab-trap:4` vs `search-learned-g3:200000`: 150 of 372, model expects 121 (|z| = 3.3)
- `ab-trap:4` vs `search-learned:200000`: 161 of 372, model expects 131 (|z| = 3.2)
- `ab-access:4` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 39 of 372, model expects 59 (|z| = 2.9)
- `search-access:200000` vs `strong`: 251 of 372, model expects 224 (|z| = 2.8)
- `ab-trap:4` vs `search-learned:200000@learn/runs/mlp-a/models/it08.json`: 98 of 372, model expects 77 (|z| = 2.7)
- `search-learned:200000` vs `strong`: 227 of 372, model expects 251 (|z| = 2.7)
- `search-learned:200000` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 142 of 372, model expects 119 (|z| = 2.5)
- `ab-guard:4` vs `ab-phase:4`: 106 of 372, model expects 89 (|z| = 2.1)
- `ab-phase:4` vs `search-learned-g3:200000`: 117 of 372, model expects 136 (|z| = 2.0)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 72630 | 613 | 486 | 1471 | 16128 |
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 71959 | 552 | 470 | 1217 | 17287 |
| `search-learned-g3:200000` | 73036 | 501 | 463 | 972 | 17916 |
| `search-learned:200000` | 74658 | 500 | 462 | 963 | 15174 |
| `search-access:200000` | 72914 | 561 | 458 | 1317 | 42617 |
| `ab-phase:4` | 71734 | 218 | 111 | 737 | 24415 |
| `ab-trap:4` | 78954 | 271 | 141 | 933 | 47371 |
| `strong` | 78381 | 461 | 407 | 960 | 36835 |
| `ab-access:4` | 64935 | 270 | 122 | 975 | 21405 |
| `ab-guard:4` | 67490 | 117 | 34 | 474 | 29053 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 581/745 (78%) | 493/692 (71%) | 1421/1911 (74%) |
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 712/807 (88%) | 437/615 (71%) | 1338/1926 (69%) |
| `search-learned-g3:200000` | 745/765 (97%) | 430/566 (76%) | 851/2017 (42%) |
| `search-learned:200000` | 646/675 (96%) | 389/536 (73%) | 885/2137 (41%) |
| `search-access:200000` | 88/666 (13%) | 188/809 (23%) | 1380/1873 (74%) |
| `ab-phase:4` | 49/932 (5%) | 371/532 (70%) | 1148/1884 (61%) |
| `ab-trap:4` | 431/484 (89%) | 305/458 (67%) | 679/2406 (28%) |
| `strong` | 521/545 (96%) | 308/424 (73%) | 482/2379 (20%) |
| `ab-access:4` | 10/1193 (1%) | 65/685 (9%) | 1092/1470 (74%) |
| `ab-guard:4` | 114/982 (12%) | 41/737 (6%) | 540/1629 (33%) |

Game length: median 49, range 6-62 complete moves.
