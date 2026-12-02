files: .ai/specs/research/2026-11-30-bot-tournament/round1.csv, .ai/specs/research/2026-11-30-bot-tournament/round2.csv, learn/runs/g3-sanity/work/elo-it02.csv
games: 1578 on 75 seeds (1002-3030); dropped degenerate seeds: [1001, 1008, 1015, 3017, 3024] (102 games); cut off at 300 moves: 0

## Elo (Bradley-Terry, ab-guard:4 = 0, 95% bootstrap over seeds, 1000 resamples)

| # | bot | Elo | 95% CI | score |
|---|---|---|---|---|
| 1 | `search-learned:200000@models/it02.json` | +314 | +250 … +384 | 125/168 (74%) |
| 2 | `search-access:200000` | +246 | +202 … +297 | 345/526 (66%) |
| 3 | `ab-phase:4` | +184 | +142 … +229 | 276/470 (59%) |
| 4 | `ab-access:4` | +140 | +104 … +179 | 242/470 (51%) |
| 5 | `strong` | +111 | +67 … +156 | 232/526 (44%) |
| 6 | `ab-trap:4` | +104 | +57 … +151 | 214/470 (46%) |
| 7 | `ab-guard:4` | 0 | — | 144/526 (27%) |

## Win matrix (row's wins against column; in brackets the model's expectation)

| | `search-learned:200000@models/it02.json` | `search-access:200000` | `ab-phase:4` | `ab-access:4` | `strong` | `ab-trap:4` | `ab-guard:4` |
|---|---|---|---|---|---|---|---|
| `search-learned:200000@models/it02.json` | — | 33/56 (33) | 0/0 (0) | 0/0 (0) | 42/56 (43) | 0/0 (0) | 50/56 (48) |
| `search-access:200000` | 23/56 (23) | — | 50/94 (55) | 60/94 (61) | 66/94 (64) | 67/94 (65) | 79/94 (76) |
| `ab-phase:4` | 0/0 (0) | 44/94 (39) | — | 65/94 (53) | 52/94 (57) | 50/94 (58) | 65/94 (70) |
| `ab-access:4` | 0/0 (0) | 34/94 (33) | 29/94 (41) | — | 50/94 (51) | 59/94 (52) | 70/94 (65) |
| `strong` | 14/56 (13) | 28/94 (30) | 42/94 (37) | 44/94 (43) | — | 43/94 (48) | 61/94 (61) |
| `ab-trap:4` | 0/0 (0) | 27/94 (29) | 44/94 (36) | 35/94 (42) | 51/94 (46) | — | 57/94 (61) |
| `ab-guard:4` | 6/56 (8) | 15/94 (18) | 29/94 (24) | 24/94 (29) | 33/94 (33) | 37/94 (33) | — |

Model fit: chi^2 = 19.3 on 12 degrees of freedom (about 12 ± 5 expected if the ratings are transitive).
- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)

## Time per move (ms)

| bot | moves | avg | median | p95 | max |
|---|---|---|---|---|---|
| `search-learned:200000@models/it02.json` | 3677 | 691 | 629 | 1415 | 2685 |
| `search-access:200000` | 12629 | 929 | 741 | 2167 | 27737 |
| `ab-phase:4` | 11410 | 338 | 176 | 1124 | 12974 |
| `ab-access:4` | 10791 | 458 | 211 | 1680 | 21405 |
| `strong` | 12337 | 811 | 737 | 1658 | 14263 |
| `ab-trap:4` | 11368 | 432 | 243 | 1440 | 35305 |
| `ab-guard:4` | 11794 | 201 | 58 | 844 | 20783 |

## Score by game length (complete moves: < 30 / 30-44 / 45+)

| bot | < 30 | 30-44 | 45+ |
|---|---|---|---|
| `search-learned:200000@models/it02.json` | 39/40 (98%) | 29/31 (94%) | 57/97 (59%) |
| `search-access:200000` | 20/63 (32%) | 44/98 (45%) | 281/365 (77%) |
| `ab-phase:4` | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| `ab-access:4` | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| `strong` | 112/112 (100%) | 40/47 (85%) | 80/367 (22%) |
| `ab-trap:4` | 78/82 (95%) | 32/48 (67%) | 104/340 (31%) |
| `ab-guard:4` | 24/122 (20%) | 7/67 (10%) | 113/337 (34%) |

Game length: median 53, range 10-62 complete moves.
