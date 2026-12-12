files: ref/round1.csv, ref/round2.csv, ref/counts-learned.csv, ref/counts-g3.csv, ref/counts-old-a.csv, ref/counts-old-b.csv, games/hand.csv, games/fitted.csv
games: 4982 on 47 seeds (1002-1050); dropped degenerate seeds: [1001, 1008, 1015] (318 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | +416 | +377 … +457 | 803/1034 (78%) |
| 2 | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | +380 | +340 … +428 | 617/846 (73%) |
| 3 | `search-learned-g3:200000` | +292 | +254 … +336 | 642/1034 (62%) |
| 4 | `search-learned:200000` | +253 | +220 … +290 | 472/846 (56%) |
| 5 | `search-access:200000` | +210 | +175 … +246 | 521/1034 (50%) |
| 6 | `search-moves:200000@games/linear-N.txt` | +197 | +143 … +254 | 156/376 (41%) |
| 7 | `ab-phase:4` | +172 | +136 … +211 | 372/846 (44%) |
| 8 | `search-moves:200000` | +166 | +117 … +220 | 141/376 (38%) |
| 9 | `ab-trap:4` | +162 | +123 … +205 | 360/846 (43%) |
| 10 | `strong` | +131 | +94 … +170 | 403/1034 (39%) |
| 11 | `ab-access:4` | +123 | +87 … +156 | 313/846 (37%) |
| 12 | `ab-guard:4` | 0 | — | 182/846 (22%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | `search-learned-g3:200000` | `search-learned:200000` | `search-access:200000` | `search-moves:200000@games/linear-N.txt` | `ab-phase:4` | `search-moves:200000` | `ab-trap:4` | `strong` | `ab-access:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | — | 54/94 (52) | 61/94 (63) | 67/94 (68) | 76/94 (72) | 73/94 (73) | 80/94 (76) | 75/94 (76) | 65/94 (76) | 82/94 (79) | 83/94 (79) | 87/94 (86) |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 40/94 (42) | — | 56/94 (59) | 59/94 (63) | 80/94 (68) | 0/0 (0) | 74/94 (72) | 0/0 (0) | 64/94 (73) | 73/94 (76) | 81/94 (77) | 90/94 (85) |
| `search-learned-g3:200000` | 33/94 (31) | 38/94 (35) | — | 50/94 (52) | 59/94 (58) | 62/94 (60) | 69/94 (63) | 57/94 (63) | 52/94 (64) | 71/94 (67) | 71/94 (68) | 80/94 (79) |
| `search-learned:200000` | 27/94 (26) | 35/94 (31) | 44/94 (42) | — | 54/94 (53) | 0/0 (0) | 57/94 (58) | 0/0 (0) | 49/94 (59) | 61/94 (63) | 70/94 (64) | 75/94 (76) |
| `search-access:200000` | 18/94 (22) | 14/94 (26) | 35/94 (36) | 40/94 (41) | — | 42/94 (49) | 50/94 (52) | 50/94 (53) | 67/94 (53) | 66/94 (58) | 60/94 (59) | 79/94 (72) |
| `search-moves:200000@games/linear-N.txt` | 21/94 (21) | 0/0 (0) | 32/94 (34) | 0/0 (0) | 52/94 (45) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 51/94 (56) | 0/0 (0) | 0/0 (0) |
| `ab-phase:4` | 14/94 (18) | 20/94 (22) | 25/94 (31) | 37/94 (36) | 44/94 (42) | 0/0 (0) | — | 0/0 (0) | 50/94 (48) | 52/94 (53) | 65/94 (54) | 65/94 (69) |
| `search-moves:200000` | 19/94 (18) | 0/0 (0) | 37/94 (31) | 0/0 (0) | 44/94 (41) | 0/0 (0) | 0/0 (0) | — | 0/0 (0) | 41/94 (52) | 0/0 (0) | 0/0 (0) |
| `ab-trap:4` | 29/94 (18) | 30/94 (21) | 42/94 (30) | 45/94 (35) | 27/94 (41) | 0/0 (0) | 44/94 (46) | 0/0 (0) | — | 51/94 (51) | 35/94 (52) | 57/94 (67) |
| `strong` | 12/94 (15) | 21/94 (18) | 23/94 (27) | 33/94 (31) | 28/94 (36) | 43/94 (38) | 42/94 (41) | 53/94 (42) | 43/94 (43) | — | 44/94 (48) | 61/94 (64) |
| `ab-access:4` | 11/94 (15) | 13/94 (17) | 23/94 (26) | 24/94 (30) | 34/94 (35) | 0/0 (0) | 29/94 (40) | 0/0 (0) | 59/94 (42) | 50/94 (46) | — | 70/94 (63) |
| `ab-guard:4` | 7/94 (8) | 4/94 (9) | 14/94 (15) | 19/94 (18) | 15/94 (22) | 0/0 (0) | 29/94 (25) | 0/0 (0) | 37/94 (27) | 33/94 (30) | 24/94 (31) | — |

Model fit: chi^2 = 103.4 on 42 degrees of freedom (about 42 ± 9 expected if the ratings are transitive).
- `ab-access:4` vs `ab-trap:4`: 59 of 94, model expects 42 (|z| = 3.6)
- `ab-trap:4` vs `search-learned:200000@learn/runs/mlp-a/models/it08.json`: 29 of 94, model expects 18 (|z| = 3.0)
- `ab-trap:4` vs `search-access:200000`: 27 of 94, model expects 41 (|z| = 2.8)
- `search-access:200000` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 14 of 94, model expects 26 (|z| = 2.7)
- `ab-trap:4` vs `search-learned-g3:200000`: 42 of 94, model expects 30 (|z| = 2.6)
- `ab-guard:4` vs `ab-trap:4`: 37 of 94, model expects 27 (|z| = 2.4)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 40 (|z| = 2.4)
- `ab-trap:4` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 30 of 94, model expects 21 (|z| = 2.3)
- `search-moves:200000` vs `strong`: 41 of 94, model expects 52 (|z| = 2.2)
- `ab-trap:4` vs `search-learned:200000`: 45 of 94, model expects 35 (|z| = 2.2)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 23060 | 625 | 517 | 1439 | 13816 |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 18679 | 645 | 502 | 1548 | 16128 |
| `search-learned-g3:200000` | 23390 | 641 | 581 | 1300 | 16524 |
| `search-learned:200000` | 19562 | 629 | 568 | 1290 | 15174 |
| `search-access:200000` | 23517 | 801 | 642 | 1923 | 29533 |
| `search-moves:200000@games/linear-N.txt` | 8980 | 648 | 569 | 1401 | 41236 |
| `ab-phase:4` | 18727 | 291 | 150 | 981 | 12974 |
| `search-moves:200000` | 9282 | 642 | 555 | 1432 | 4794 |
| `ab-trap:4` | 20823 | 360 | 187 | 1237 | 47371 |
| `strong` | 25072 | 660 | 583 | 1396 | 24555 |
| `ab-access:4` | 17015 | 380 | 170 | 1394 | 21405 |
| `ab-guard:4` | 17753 | 170 | 46 | 711 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 195/215 (91%) | 140/189 (74%) | 468/630 (74%) |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 130/175 (74%) | 130/185 (70%) | 357/486 (73%) |
| `search-learned-g3:200000` | 202/205 (99%) | 140/173 (81%) | 300/656 (46%) |
| `search-learned:200000` | 148/152 (97%) | 91/123 (74%) | 233/571 (41%) |
| `search-access:200000` | 20/172 (12%) | 46/241 (19%) | 455/621 (73%) |
| `search-moves:200000@games/linear-N.txt` | 12/37 (32%) | 36/79 (46%) | 108/260 (42%) |
| `ab-phase:4` | 5/224 (2%) | 75/122 (61%) | 292/500 (58%) |
| `search-moves:200000` | 6/19 (32%) | 32/76 (42%) | 103/281 (37%) |
| `ab-trap:4` | 91/100 (91%) | 70/102 (69%) | 199/644 (31%) |
| `strong` | 146/149 (98%) | 86/112 (77%) | 171/773 (22%) |
| `ab-access:4` | 1/285 (0%) | 12/163 (7%) | 300/398 (75%) |
| `ab-guard:4` | 25/229 (11%) | 8/167 (5%) | 149/450 (33%) |

Game length: median 51, range 6-62 complete moves.
