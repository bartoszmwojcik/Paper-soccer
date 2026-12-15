# Level 5's node rate on a fixed benchmark: the baseline (2026-12-15)

Phase 1 of `.ai/specs/briefs/2026-12-15-faster-search.md` (E48-S01, #253). This note records the yardstick and today's speed: the bench corpus, how it was drawn, and level 5's node rate on prodesk1 in two runtime settings. Every later speedup of the brief's phase 2 is measured against these numbers and must leave the identity checksums below unchanged. There is no decision rule here. The release bar (1.1× in the server's settings, checksum unchanged) is the owner's, in the brief.

## The tool

- `bot-tune corpus OUT.csv FILE.csv [--games G] [--count N] [--kmax K] [--draw S]` draws a corpus from a tournament file (`PaperSoccer.Bench`).
- `bot-tune bench CORPUS --with LEVEL [--out FILE] [--check REF]` searches every position of the corpus at LEVEL's node budget:
  - It uses the same call as `chooseMove`'s search branch (`searchOptions` at `scNodes`, `bestAtBudget`). The positions run one at a time, each with a fresh table.
  - It prints, per position, the depth, the nodes, the nodes spent, the time and the node rate.
  - Overall, it prints the median node rate per position and the total rate: nodes spent over total time.
  - It writes `id,move,score,depth,nodes` per position with an FNV-1a checksum to `--out`. With `--check`, it fails on any difference from the reference.
- **Nodes** in the result file are `itNodes` of the last finished iteration: the identity field, deterministic at a node count. **Nodes spent**, used for the rate, is the budget (250 000) when the search ran out of it, because the unfinished iteration's nodes are not in `itNodes`. When the search ended early, it is `itNodes`: a forced win or loss, or the maximum depth. 21 of the 300 positions end early at 250k.

## The corpus: `bench/corpus.csv`

- **Source.** Measurement 1b's `m1b-500000.csv` (`search-learned-mlp:250000` against `search-learned-mlp:500000`, seeds 7201–7400, both seats, 4 seeded opening passes, no random moves; sha256 `1df78663…8e9989`, as in `.ai/specs/research/2026-12-14-where-it08-loses/README.md`).
- **Command.** `bot-tune corpus corpus.csv m1b-500000.csv` with the defaults: 100 games, 300 positions, k up to 55, seed 20261215. It ran on prodesk1's 4 cores in 45 min.
- **Rule.**
  1. Take the 376 decided games; the 12 degenerate seeds, where every game ended after at most one move, are left out, and no game was cut off.
  2. Order them by seed, then `a`, then `b`. Draw 100 without replacement, by a SplitMix key of each game's index and the seed.
  3. Replay each from its levels and seed and check it against its row (winner and length). All 100 matched.
  4. The pool is every position where a bot moved, up to k = 55 complete moves after the opening, and where the search really searches: more than one complete move, and none that scores at once. That is 4 894 positions.
  5. Draw 300 of the pool uniformly, by a key of the game's index and k.
- **Format.** Each position is stored as its passes from the empty 10x8 board (the opening's 4 passes, then each complete move), with its Zobrist hash. The file stands alone: the bench replays no game. Reading checks every pass and every hash. The file's header comment repeats the rule.
- **Phase shares** (share of positions by k):

| k | all 376 games, every position up to k = 55 (18 576) | the 100 drawn games' pool (4 894) | the corpus (300) |
|---|---|---|---|
| 0–9 | 0.202 | 0.204 | 0.207 |
| 10–19 | 0.202 | 0.204 | 0.180 |
| 20–29 | 0.200 | 0.200 | 0.213 |
| 30–39 | 0.193 | 0.194 | 0.183 |
| 40–55 | 0.202 | 0.198 | 0.217 |

The games are long (1b's games run about 50 moves), so every phase up to 55 is about a fifth of real positions. The corpus is within sampling noise of that: 300 draws give about ±0.023 (one standard error) per share. Positions past k = 55 are left out by the brief's range.

**8 positions appear twice** (292 distinct hashes among the 300; for example p035 and p119). Measurement 1b holds identical games under different seeds: the 4 seeded opening passes of two seeds can coincide, and the bots play by node count, so the whole game repeats (seeds 7254, 7310 and 7366, for one). The draw keys positions by game and k, not by hash, so such a position can be drawn once per game. Each repeat gives the same result, so the checksum is unaffected; in the node rate these 8 positions weigh double. The pool's 4 894 positions likewise count repeats. The corpus is kept as drawn: it is the baseline phase 2 is measured against.

## Baseline on prodesk1

- **Machine.** prodesk1, 4 cores, Ubuntu 24.04. During the runs the only other workload was the public server (`paper-soccer-server`, idle) and the usual services. No `bot-tune`, `cabal` or `ghc` was running, and no Cezar agent was working. The load average was 0.9–1.5 at each run's start (`uptime`); the bench itself is one busy core.
- **Binary.** `bot-tune` built by `cabal build bot-tune` (GHC 9.10.1, `-O1`). These are the server's flags: `-threaded -rtsopts -with-rtsopts=-N`, the same in `paper-soccer.cabal` for both executables. It was built from this branch's commit 62c760c (the bench and corpus modes; no engine file differs from main 606e708). sha256 `a5f29b69a7a66fc9997b0d399a595af8047b3880b1eb592fcaa80e3c99b85dc2`.
- **Settings.**
  - `+RTS -N1`: one capability.
  - The server's settings: the binary's default `-N` (4 capabilities), default allocation area. This is what `~/ps/deploy.sh` starts, because `paper-soccer-server` runs with no RTS options.
- **Runs.** 3 repetitions per setting, interleaved (N1, server, N1, …), 2026-12-15 07:06–07:37 UTC. Command: `./bot-tune bench corpus.csv --with search-learned-mlp:250000 --out FILE [+RTS -N1 -RTS]`. The script is `baseline.sh` in `claude-admin:~/e48/s01/run/`, which also holds the logs.

| setting | run | total time (s) | total nodes/s | median nodes/s per position |
|---|---|---|---|---|
| `-N1` | 1 | 306.5 | 244 671 | 333 264 |
| `-N1` | 2 | 305.2 | 245 706 | 334 311 |
| `-N1` | 3 | 305.2 | 245 711 | 332 662 |
| server (`-N`) | 1 | 332.2 | 225 751 | 305 382 |
| server (`-N`) | 2 | 332.0 | 225 910 | 305 979 |
| server (`-N`) | 3 | 331.3 | 226 355 | 305 169 |

Each run spent 74 995 134 nodes over the 300 positions.

- **`-N1`.** Total 245 400 nodes/s (spread 244 671–245 711, 0.4%); median per position 333 400 (332 662–334 311).
- **Server settings.** Total 226 000 nodes/s (225 751–226 355, 0.3%); median per position 305 500 (305 169–305 979).
- **The server's settings are 8% slower** than `-N1` on the same single-threaded search (total 0.921×, median 0.916×). This is consistent with the parallel garbage collector on 4 capabilities costing a one-threaded workload. That reading is not tested here; the brief's runtime-settings sweep (`-A` sizes, `-N1` against `-N4`, GC choices) measures it.
- **Repeatability.** The spread between repetitions (under 0.5%) is far below the release bar of 10%.
- **Per position.** At `-N1`, run 1, a search takes 0.76 s at the median, 0.41 s at the 10th percentile and 1.93 s at the 90th, up to 7.1 s (p239, k = 52). The total rate is lower than the median rate because the slow positions are also slow per node, and they dominate the total time. Why they are slower per node is not measured here.
- **The probe's 258 000 nodes/s** (where-it08-loses note) measured something else: one game per core under the clock, with all 4 cores busy. The bench runs one search alone. The two are not comparable; only ratios between builds on this bench are.

## Identity checksums: `bench/ref-*-250000.csv`

| level | checksum | nodes spent | total time (s), server settings |
|---|---|---|---|
| `search-learned-mlp:250000` (level 5) | `b91caeb2cb8e9026` | 74 995 134 | 331–332 |
| `search-access:250000` (level 4's search) | `ae3b6f51132c9d18` | 74 823 745 | 289.3 |
| `search-learned-g3:250000` | `669223ac8b4225ea` | 75 105 697 | 273.8 |

- All six level-5 runs, three per setting, gave the same checksum, and their result files are byte-identical (sha256 `dedfb9d2…3bf9c51`). The search is deterministic at a node count and does not depend on the runtime settings.
- The `search-access` and `search-learned-g3` references come from one run each, in the server's settings. They check the shared code (`Bitboard`, `Search`, `Eval`) for the other search levels, as the brief's Non-goals require.
- Each reference names its corpus in a comment line (FNV-1a of `bench/corpus.csv`, `d54e9901a3c93eb1`). The line is outside the checksum; `bot-tune bench --out` writes it from the corpus it read.
- A class-1 change passes when `bot-tune bench bench/corpus.csv --with LEVEL --check bench/ref-LEVEL-250000.csv` reports "identical" for all three levels.

## Known limits

- One machine. Other hardware gives other rates; the ratio between builds is what carries.
- The corpus is 300 positions of one pairing (level 5's own model at 250k and 500k), up to move 55. Phases past 55 and positions from other opponents are not in it.
- The bench runs one search at a time. The server's real load (one game, sometimes more, alongside Cezar and other services) is the timed match's job (brief, phase 3).
