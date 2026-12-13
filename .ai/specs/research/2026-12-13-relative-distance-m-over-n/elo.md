files: ref/round1.csv, ref/round2.csv, ref/counts-learned.csv, ref/counts-g3.csv, ref/counts-old-a.csv, ref/counts-old-b.csv, ref/hand206.csv, ref/fitted206.csv, games/hand-q.csv, games/fitted-q.csv
games: 5734 on 47 seeds (1002-1050); dropped degenerate seeds: [1001, 1008, 1015] (366 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | +408 | +371 … +448 | 944/1222 (77%) |
| 2 | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | +379 | +339 … +426 | 617/846 (73%) |
| 3 | `search-learned-g3:200000` | +284 | +247 … +325 | 754/1222 (62%) |
| 4 | `search-learned:200000` | +253 | +219 … +289 | 472/846 (56%) |
| 5 | `search-access:200000` | +215 | +182 … +250 | 633/1222 (52%) |
| 6 | `search-moveq:200000@games/linear-NQ.txt` | +207 | +169 … +244 | 161/376 (43%) |
| 7 | `search-moves:200000@games/linear-N.txt` | +197 | +142 … +253 | 156/376 (41%) |
| 8 | `ab-phase:4` | +171 | +135 … +211 | 372/846 (44%) |
| 9 | `search-moves:200000` | +166 | +117 … +220 | 141/376 (38%) |
| 10 | `ab-trap:4` | +162 | +123 … +204 | 360/846 (43%) |
| 11 | `search-moveq:200000` | +149 | +101 … +202 | 133/376 (35%) |
| 12 | `strong` | +137 | +102 … +176 | 496/1222 (41%) |
| 13 | `ab-access:4` | +122 | +87 … +156 | 313/846 (37%) |
| 14 | `ab-guard:4` | 0 | — | 182/846 (22%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@learn/runs/mlp-a/models/it08.json` | `search-learned:200000@learn/runs/mlp-b/models/it02.json` | `search-learned-g3:200000` | `search-learned:200000` | `search-access:200000` | `search-moveq:200000@games/linear-NQ.txt` | `search-moves:200000@games/linear-N.txt` | `ab-phase:4` | `search-moves:200000` | `ab-trap:4` | `search-moveq:200000` | `strong` | `ab-access:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | — | 54/94 (51) | 61/94 (63) | 67/94 (67) | 76/94 (71) | 69/94 (72) | 73/94 (73) | 80/94 (75) | 75/94 (75) | 65/94 (76) | 72/94 (77) | 82/94 (78) | 83/94 (79) | 87/94 (86) |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 40/94 (43) | — | 56/94 (59) | 59/94 (63) | 80/94 (68) | 0/0 (0) | 0/0 (0) | 74/94 (72) | 0/0 (0) | 64/94 (73) | 0/0 (0) | 73/94 (75) | 81/94 (77) | 90/94 (84) |
| `search-learned-g3:200000` | 33/94 (31) | 38/94 (35) | — | 50/94 (51) | 59/94 (56) | 59/94 (57) | 62/94 (59) | 69/94 (62) | 57/94 (62) | 52/94 (63) | 53/94 (64) | 71/94 (66) | 71/94 (67) | 80/94 (79) |
| `search-learned:200000` | 27/94 (27) | 35/94 (31) | 44/94 (43) | — | 54/94 (52) | 0/0 (0) | 0/0 (0) | 57/94 (58) | 0/0 (0) | 49/94 (59) | 0/0 (0) | 61/94 (62) | 70/94 (64) | 75/94 (76) |
| `search-access:200000` | 18/94 (23) | 14/94 (26) | 35/94 (38) | 40/94 (42) | — | 46/94 (48) | 42/94 (49) | 50/94 (53) | 50/94 (54) | 67/94 (54) | 66/94 (56) | 66/94 (57) | 60/94 (59) | 79/94 (73) |
| `search-moveq:200000@games/linear-NQ.txt` | 25/94 (22) | 0/0 (0) | 35/94 (37) | 0/0 (0) | 48/94 (46) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 53/94 (56) | 0/0 (0) | 0/0 (0) |
| `search-moves:200000@games/linear-N.txt` | 21/94 (21) | 0/0 (0) | 32/94 (35) | 0/0 (0) | 52/94 (45) | 0/0 (0) | — | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 51/94 (55) | 0/0 (0) | 0/0 (0) |
| `ab-phase:4` | 14/94 (19) | 20/94 (22) | 25/94 (32) | 37/94 (36) | 44/94 (41) | 0/0 (0) | 0/0 (0) | — | 0/0 (0) | 50/94 (48) | 0/0 (0) | 52/94 (52) | 65/94 (54) | 65/94 (68) |
| `search-moves:200000` | 19/94 (19) | 0/0 (0) | 37/94 (32) | 0/0 (0) | 44/94 (40) | 0/0 (0) | 0/0 (0) | 0/0 (0) | — | 0/0 (0) | 0/0 (0) | 41/94 (51) | 0/0 (0) | 0/0 (0) |
| `ab-trap:4` | 29/94 (18) | 30/94 (21) | 42/94 (31) | 45/94 (35) | 27/94 (40) | 0/0 (0) | 0/0 (0) | 44/94 (46) | 0/0 (0) | — | 0/0 (0) | 51/94 (50) | 35/94 (52) | 57/94 (67) |
| `search-moveq:200000` | 22/94 (17) | 0/0 (0) | 41/94 (30) | 0/0 (0) | 28/94 (38) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | 0/0 (0) | — | 42/94 (49) | 0/0 (0) | 0/0 (0) |
| `strong` | 12/94 (16) | 21/94 (19) | 23/94 (28) | 33/94 (32) | 28/94 (37) | 41/94 (38) | 43/94 (39) | 42/94 (42) | 53/94 (43) | 43/94 (44) | 52/94 (45) | — | 44/94 (49) | 61/94 (65) |
| `ab-access:4` | 11/94 (15) | 13/94 (17) | 23/94 (27) | 24/94 (30) | 34/94 (35) | 0/0 (0) | 0/0 (0) | 29/94 (40) | 0/0 (0) | 59/94 (42) | 0/0 (0) | 50/94 (45) | — | 70/94 (63) |
| `ab-guard:4` | 7/94 (8) | 4/94 (10) | 14/94 (15) | 19/94 (18) | 15/94 (21) | 0/0 (0) | 0/0 (0) | 29/94 (26) | 0/0 (0) | 37/94 (27) | 0/0 (0) | 33/94 (29) | 24/94 (31) | — |

Model fit: chi^2 = 120.1 on 48 degrees of freedom (about 48 ± 10 expected if the ratings are transitive).
- `ab-access:4` vs `ab-trap:4`: 59 of 94, model expects 42 (|z| = 3.6)
- `search-access:200000` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 14 of 94, model expects 26 (|z| = 2.8)
- `ab-trap:4` vs `search-learned:200000@learn/runs/mlp-a/models/it08.json`: 29 of 94, model expects 18 (|z| = 2.8)
- `ab-trap:4` vs `search-access:200000`: 27 of 94, model expects 40 (|z| = 2.7)
- `search-learned-g3:200000` vs `search-moveq:200000`: 53 of 94, model expects 64 (|z| = 2.5)
- `ab-trap:4` vs `search-learned-g3:200000`: 42 of 94, model expects 31 (|z| = 2.4)
- `ab-guard:4` vs `ab-trap:4`: 37 of 94, model expects 27 (|z| = 2.4)
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 40 (|z| = 2.4)
- `ab-trap:4` vs `search-learned:200000@learn/runs/mlp-b/models/it02.json`: 30 of 94, model expects 21 (|z| = 2.3)
- `ab-trap:4` vs `search-learned:200000`: 45 of 94, model expects 35 (|z| = 2.1)
- `search-access:200000` vs `search-moveq:200000`: 66 of 94, model expects 56 (|z| = 2.1)
- `search-moves:200000` vs `strong`: 41 of 94, model expects 51 (|z| = 2.0)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 27964 | 731 | 574 | 1798 | 13816 |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 18679 | 645 | 502 | 1548 | 16128 |
| `search-learned-g3:200000` | 27971 | 710 | 623 | 1527 | 16524 |
| `search-learned:200000` | 19562 | 629 | 568 | 1290 | 15174 |
| `search-access:200000` | 28149 | 847 | 674 | 2073 | 29533 |
| `search-moveq:200000@games/linear-NQ.txt` | 9074 | 1351 | 1046 | 3507 | 23304 |
| `search-moves:200000@games/linear-N.txt` | 8980 | 648 | 569 | 1401 | 41236 |
| `ab-phase:4` | 18727 | 291 | 150 | 981 | 12974 |
| `search-moves:200000` | 9282 | 642 | 555 | 1432 | 4794 |
| `ab-trap:4` | 20823 | 360 | 187 | 1237 | 47371 |
| `search-moveq:200000` | 9583 | 1107 | 933 | 2569 | 11554 |
| `strong` | 29678 | 700 | 613 | 1497 | 24555 |
| `ab-access:4` | 17015 | 380 | 170 | 1394 | 21405 |
| `ab-guard:4` | 17753 | 170 | 46 | 711 | 19407 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@learn/runs/mlp-a/models/it08.json` | 196/221 (89%) | 154/209 (74%) | 594/792 (75%) |
| `search-learned:200000@learn/runs/mlp-b/models/it02.json` | 130/175 (74%) | 130/185 (70%) | 357/486 (73%) |
| `search-learned-g3:200000` | 220/223 (99%) | 157/200 (78%) | 377/799 (47%) |
| `search-learned:200000` | 148/152 (97%) | 91/123 (74%) | 233/571 (41%) |
| `search-access:200000` | 20/193 (10%) | 47/272 (17%) | 566/757 (75%) |
| `search-moveq:200000@games/linear-NQ.txt` | 14/34 (41%) | 29/73 (40%) | 118/269 (44%) |
| `search-moves:200000@games/linear-N.txt` | 12/37 (32%) | 36/79 (46%) | 108/260 (42%) |
| `ab-phase:4` | 5/224 (2%) | 75/122 (61%) | 292/500 (58%) |
| `search-moves:200000` | 6/19 (32%) | 32/76 (42%) | 103/281 (37%) |
| `ab-trap:4` | 91/100 (91%) | 70/102 (69%) | 199/644 (31%) |
| `search-moveq:200000` | 12/20 (60%) | 22/44 (50%) | 99/312 (32%) |
| `strong` | 155/158 (98%) | 120/151 (79%) | 221/913 (24%) |
| `ab-access:4` | 1/285 (0%) | 12/163 (7%) | 300/398 (75%) |
| `ab-guard:4` | 25/229 (11%) | 8/167 (5%) | 149/450 (33%) |

Game length: median 52, range 6-62 complete moves.
