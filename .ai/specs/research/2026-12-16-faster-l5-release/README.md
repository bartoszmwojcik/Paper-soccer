# Releasing the faster level 5: the rule, the benchmark and the timed match (2026-12-16)

Phase 3 of `.ai/specs/briefs/2026-12-15-faster-search.md` (E48-S08, #260). The question: does main's level 5, with the class-1 speedups of E48-S03 to S07, go to the server? This note gives the release rule, the combined benchmark, and a 400-game timed match of the new level 5 against the one the server plays today.

**The sections up to and including "Release rule" were committed and pushed before any match game started.** The results sections were added after.

## What would be released

- **New:** main at **a039b74**, which has S01 to S07 (#262–#265, #270, #272, #273). The five class-1 speedups are: the legal mask in one step (S03), the MLP forward pass without lists (S04), the features on the bitboards (S05), the move generator with an unboxed seen-set (S06), and the transposition table in `ST` (S07). Each one left (move, score, depth, nodes) unchanged on all 300 benchmark positions.
- **Old (today's level 5):** the server's build, commit **9ecd7cc**. `claude-admin:~/ps/DEPLOYED` reads `9ecd7cc 2026-12-13T18:16:07+01:00`, and `~/ps/src/src` is byte-identical to `src/` at 9ecd7cc. Since 2026-12-15 the server runs `paper-soccer-server … +RTS -A64m -RTS`, with the built-in `-N`. That is S02's option 1, already in `~/ps/deploy.sh`.
- **The "before" bench binary.** 9ecd7cc has no `bot-tune bench`, which came with S01. So the benchmark's "before" is S01's merge, **09ac626**. Its engine is identical to 9ecd7cc: between the two commits, `src/` differs only in `Bench.hs` and `FromPositions.hs` (new modules), `SelfPlay.hs` and `Tournament.hs`. None of them is on the server's move path. `Bitboard`, `Search`, `Eval`, `Features`, `Learned*` and `Bot` are identical, and the cabal flags of the library and of the executables are the same.
- **Level 5's settings stay as they are.** `Bot.hs` is byte-identical between 9ecd7cc and a039b74: `search-learned-mlp`, `scTimeMs = 1000`, no solver, the release MLP (`PaperSoccer.Learned.Mlp.releaseModel`), the 10 s cap. The release changes only the speed.

## Release rule

Decided by the owner on 2026-12-15 (the brief's phase 3 and Resolved unknowns). Fixed here before the match.

1. **Bar (decides the release).** The combined speedup is s = (median total nodes/s of the new build) / (median total nodes/s of the old build). It is measured with `bot-tune bench bench/corpus.csv --with search-learned-mlp:250000 --check bench/ref-search-learned-mlp-250000.csv` in the server's runtime settings, `+RTS -N -A64m -RTS`, 3 runs per build, interleaved, on an idle prodesk1. **Release only if s ≥ 1.1×** and every run of both builds reports checksum `b91caeb2cb8e9026` and "identical to the reference". In addition, main's binary must give the reference checksums at the other two reference levels: `search-access:250000` `ae3b6f51132c9d18` and `search-learned-g3:250000` `669223ac8b4225ea`. Otherwise there is no release. The same series at plain `-N` (the server's setting before 2026-12-15) is reported for reference and does not decide.
2. **Guard (can only stop the release).** The timed match below gives the new level's Elo against the old one, with a 95% interval: `bot-tune elo` with anchor `l5-old` and 1 000 bootstrap resamples over seeds. **Release unless the whole interval lies below 0**, that is, unless its upper end is < 0. A negative point estimate whose interval reaches 0 or above still releases. 400 games resolve about ±35 Elo, so the match cannot confirm the expected gain. It is there to catch a regression the benchmark misses.
3. **Validity.** The match is valid if all 400 games finish and the referee never stops on a position mismatch between the two builds. A crash or interruption is resumed: the file is a resumable tournament file, and the games already in it are not replayed. Nothing else is a reason to discard or replay games. Disturbances seen on prodesk1 (another agent's build, a human game on the server) are reported, not corrected for.
4. **Reported only, not part of the rule:** each side's nodes per move and depth on the clock, the games cut off at 300 moves, the timed loop's fallbacks, time per move, and the score by game length.

**Expected (an assumption, not a test).** The brief interpolates about 119 × log2(s) Elo from measurement 1b, so 1.25× would be about +38 and 2× about +119. That is not a decision criterion.

## Method: the benchmark

- **Binaries.** `bot-tune` built from 09ac626 (before) and from a039b74 (after), each in a fresh tree on prodesk1 with `cabal build exe:bot-tune` (GHC 9.10.1, the package's own flags, `-threaded -rtsopts -with-rtsopts=-N`, `-O1`).
- **Runs.** 3 rounds. In each round the order is before `-N -A64m`, after `-N -A64m`, before `-N`, after `-N`. Before each run the script waits until no `ghc`, `cabal`, `bot-tune`, `paper-soccer-test` or `l5match` process runs; the live server is ignored. Each run logs the start time, the load average, and the end time with its rate, checksum and verdict. After the series, main's binary runs once at `search-access:250000` and once at `search-learned-g3:250000` with `-N -A64m` and `--check` against their references.
- **Rate.** The bench's "total" figure: all nodes over the summed search time of the 300 positions, as in S01 to S07.
- Scripts: `claude-admin:~/e48/s08/bench.sh` and `series.sh`.

## Method: the timed match

**Why not `bot-tune tournament --timed`.** It plays levels of one build in one process. The two sides here are two builds of the same level. Two smaller options were rejected: two processes talking over a pipe (one runtime per side, unlike the server's single runtime), and an in-process copy of the old engine under new module names (it would change the old sources). Instead, a small referee, `l5match` (`match/referee/Main.hs`), links both builds' libraries into one program:

- **`paper-soccer`** is main's library (the new side).
- **`paper-soccer-old`** is 9ecd7cc's library, the old side. `match/setup.sh` copies 9ecd7cc's `src/` unchanged (the script checks this with `diff -r`), keeps only the library stanza of its `paper-soccer.cabal`, and renames the package. The referee imports each build's modules with `PackageImports`.
- **Each side is level 5 of its own build.** The referee reads `levelById "search-learned-mlp"` from that build and checks that it is a search without the solver. It then runs that build's `searchOptions c timedNodeCeiling` and `iterations` on its own position.
- **The clock is the server's.** The referee copies the timed loop of `chooseMoveTimedWith` (Bot.hs, identical in both builds), the way `.ai/specs/research/2026-12-14-where-it08-loses/probe/ClockNodes.hs` did:
  - The first iteration may run for up to half of the 10 s cap.
  - Deeper iterations run until 1 s after the request. The move played is that of the last iteration finished in time.
  - If the first iteration runs out, the first iteration without the threat check gets until 90% of the cap. If that runs out too, the side plays `quickMove`.

  The copy exists so that each move's depth and cumulative nodes (`itNodes`) can be logged. `chooseMoveTimed` does not return them.
- **Games.** They are played as `bot-tune tournament --timed` plays them, by the new build's `Tournament` code:
  - The 4 seeded opening passes (`randomOpening 0`, which the referee checks), the seats by the seed's parity, the 300-move cut-off, and both argument orders per seed.
  - One game per capability (`runTournament`, `parForIO`).
  - Rows are appended to an ordinary tournament file that `bot-tune elo` reads.
  - Both builds' positions get the same passes. After every move the referee checks that they are still equal: same hash, same side to move, same ending. On any difference it stops.
- **Why not the empty board.** The server's games start from the empty board, but `bot-tune tournament --timed` refuses `--empty`. Two timed games from the empty board would also differ only through timing noise. The seeded passes give 200 different openings, as in every earlier clock series.
- **Seeds 9401–9600**, both seats each: **400 games**. No research note or committed CSV uses any seed in that range. Checked: the `--first`/seed values in `.ai/specs/research/**` and `.ai/runs/**`, and the `seed` column of every committed CSV. The nearest are 9001–9200 (opening ceiling) and 9901/9902 (its calibration).
- **Runtime.** prodesk1, `l5match … +RTS -N -A64m -RTS`, the server's setting: 4 capabilities, so 4 games at once, one per core. Each core is busy for the whole match, more than the server's usual load, and the same for both sides. The match does not start while a `ghc`, `cabal`, `bot-tune` or `paper-soccer-test` process runs, and the log notes any that appear during it.
- **Elo.** `bot-tune elo match.csv --anchor l5-old --boot 1000`. Its seeds whose every game ended after one move are dropped, as always.
- **Nodes per move.** One line per move in `nodes.csv`: side, depth, cumulative nodes and milliseconds of the iteration played, and the path (`searched`, `nothreat`, `quick`). The note reports the median and mean nodes per move for each side over the `searched` moves.
- **Smoke test (before this commit).** Seed 9990, outside the match's range, gave 2 games at `-N2 -A64m`. Both finished, the positions stayed equal, and every move took the `searched` path. The binary is `l5match` sha256 `79d5ad8b…71d928f`. Its result is not part of the match.
- Command (in `claude-admin:~/e48/s08/match/`):

  ```bash
  ./l5match match.csv nodes.csv 9401 200 +RTS -N -A64m -RTS
  ```

## Results: the benchmark

Run on prodesk1 from 07:17Z to 08:10Z on 2026-12-16 (`bench/runs.txt`, the per-run rate, checksum and verdict in `bench/rates.txt`, the scripts in `bench/`). Binaries: before (09ac626) `bot-tune` sha256 `0d1cc209…3263f241`, after (a039b74) `ac4f8bf1…a0727f1`. The two build trees on prodesk1 (`s01`, `new`) are plain copies without `.git`; after the runs, every file under `src`, `app`, `test`, `bench`, plus `paper-soccer.cabal` and `cabal.project`, was compared by sha256 with 09ac626 and a039b74: identical (66 and 75 files). The match's new side was built from the same `new` tree. Rate = the bench's total nodes/s (all nodes over the summed search time of the 300 positions). Spread = (max − min) / median.

| `+RTS` | build | run 1 | run 2 | run 3 | **median** | spread | ratio after/before |
|---|---|---|---|---|---|---|---|
| `-N -A64m` (server today, **decides**) | before 09ac626 | 252 010 | 253 097 | 253 114 | **253 097** | 0.44% | |
| | after a039b74 | 518 479 | 519 085 | 519 544 | **519 085** | 0.21% | **2.051×** |
| `-N` (reference only) | before 09ac626 | 218 561 | 218 869 | 218 650 | **218 650** | 0.14% | |
| | after a039b74 | 435 973 | 436 050 | 436 355 | **436 050** | 0.09% | **1.994×** |

- **Range of the ratio** (worst and best pairing of runs): `-N -A64m` 2.048 … 2.062×; `-N` 1.992 … 1.996×.
- **Median per position** (the other statistic the bench prints, not the rule's): `-N -A64m` 344 546 → 623 154 (1.81×); `-N` 295 987 → 527 134 (1.78×).
- **`-A64m` alone:** 1.158× on the old build and 1.190× on the new one, against plain `-N`.
- **Checksums.** All 12 runs of `search-learned-mlp:250000` (6 before, 6 after) report `b91caeb2cb8e9026` and "identical to the reference". Main's binary at `-N -A64m`: `search-access:250000` `ae3b6f51132c9d18` and `search-learned-g3:250000` `669223ac8b4225ea`, both "identical to the reference".
- **Idle machine.** Before every run no build, test or match process ran. The 1-minute load at the start was 1.1–2.0, except for the very first run (before `-N -A64m` run 1, load 3.29), which started right after the validation gate ended. That run is 0.4% below the other two before runs and is not the median. The `others` counter in `runs.txt` reads 1 for every run: `bench.sh`'s pattern `[g]hc` matches the live server, whose binary path contains `ghc-9.10.1`, and unlike `series.sh`'s idle check it does not exclude `paper-soccer-server`. The rule ignores the live server.
- The series reproduces S07's after figures (#273: 518 292 at `-N -A64m` and 434 599 at `-N`).

## Results: the timed match

Played on prodesk1 from 08:09:48Z to 09:19:05Z (69 min), `./l5match match.csv nodes.csv 9401 200 +RTS -N -A64m -RTS`, the same `l5match` binary as the smoke test (sha256 `79d5ad8b…71d928f`). Files in `match/`: `sar.txt` (`sar -u` and `sar -q` over the match, local time CET), `match.csv` (the tournament file), `nodes.csv` (one line per move), `match.log` (the referee's output), `watch.log` (the minute-by-minute watcher), `elo.txt` (the `elo` output), `run-match.sh` (the launcher with the watcher).

**Validity.** All 400 games finished (`match.csv` has 400 rows, the referee exited 0), none was resumed, and the referee never stopped on a position mismatch (`match.log` has no error line). The match is valid.

**Elo** (`bot-tune elo match/match.csv --anchor l5-old --boot 1000`, main's binary):

| bot | Elo | 95% interval | score |
|---|---|---|---|
| `l5-new` | **+60** | **+28 … +98** | 220/376 (59%) |
| `l5-old` | 0 (anchor) | — | 156/376 (41%) |

- `elo` dropped 12 seeds (24 games) whose every game ended after one move: 9401, 9408, 9415, 9457, 9464, 9471, 9513, 9520, 9527, 9569, 9576, 9583. Their seeded passes end in a position where the first move decides the game at once. That leaves 376 games on 188 seeds.
- No game reached the 300-move cut-off. Game length: median 50, range 23–61 complete moves.
- The interval lies wholly above 0. The expectation from the brief was about 119 × log2(2.05) ≈ +123 Elo; the point estimate is lower, and +123 lies outside the interval. That expectation was not a criterion.

**Nodes per move and depth on the clock** (`nodes.csv`, the `searched` moves of the 376 games `elo` keeps; the nodes are the cumulative nodes of the iteration played):

| side | moves | nodes median | nodes mean | depth median | depth mean | depth ≥ 6 |
|---|---|---|---|---|---|---|
| `l5-old` | 8 971 | 83 220 | 114 615 | 4 | 3.88 | 1 025 (11.4%) |
| `l5-new` | 8 997 | 180 139 | 234 308 | 4 | 4.29 | 2 050 (22.8%) |

- New over old: 2.16× the median and 2.04× the mean nodes per move, in line with the benchmark's 2.05×.
- Depth distribution, old: 1: 564, 2: 1 110, 3: 1 504, 4: 2 579, 5: 2 189, 6: 936, 7: 79, 8: 10. New: 1: 503, 2: 805, 3: 1 082, 4: 2 289, 5: 2 268, 6: 1 595, 7: 434, 8: 18, 9: 3.
- **Fallbacks.** The old side took the `nothreat` path 4 times (seeds 9413, 9492, 9548 and 9590, at moves 42–49): the first iteration ran past half of the 10 s cap, and the depth-1 search without the threat check was played after 5.6–6.3 s. The new side never fell back. Neither side played `quickMove`.
- **Time per move** (`elo`): new 913 ms average, 1 002 median, 1 007 p95, 3 191 max; old 927, 1 002, 1 007, 6 305 (one of the `nothreat` moves).
- **Score by game length** (complete moves): < 30: new 18/21 (86%); 30–44: 63/90 (70%); 45+: 139/265 (52%).

**Disturbances.** None that touches the result:
- **Human games:** the watcher sampled the server's established connections on port 8090 every minute (70 samples, 08:09:48Z–09:18:56Z): 0 in every sample. No human game was connected at any sample. (The watcher's `server-cpu` column is `ps`'s lifetime average of the server process, so it says nothing about the match window.)
- **Other heavy processes:** no `ghc`, `cabal`, `bot-tune` or `paper-soccer-test` process appeared in any sample; one sample (08:20:49Z) caught a passing `bash`/`pgrep`. The day's other agent (E50) worked on the laptop, not on prodesk1.
- **Load:** about 5 throughout: the one-minute average ranged 4.4–7.4 from 08:12Z to 09:18Z (one peak of 7.44 at 08:51:53Z, otherwise ≤ 6.3), and fell to 3.85 at the last sample as the final games ended. `sar` (`match/sar.txt`) gives 96.8–97.0% user CPU on all 4 cores and a run queue of 5–8 for the whole match. That is the match itself: 4 games at once, one per capability, plus the runtime's GC and timer threads. netdata (about 2.5% of one core) is the only other steady process. Both sides ran under this load alike, as the method says: every core busy, more than the server's usual load.
- **One runtime for both builds.** Both sides share the referee's runtime and its stop-the-world GC, as on the server. The old build allocates more, so its collections also pause the new side's parallel games; if anything this leans against the new side.
- **Mismatch check.** A worker that finds a mismatch writes the error to stderr (`match.log`) at once, but the program exits only when the main thread reaches that game, so other games may still finish first. `match.log` has no error line and the referee exited 0, so no mismatch occurred.

## Verdict

1. **Bar: met.** s = 519 085 / 253 097 = **2.05×** at `-N -A64m` (≥ 1.1×). Every run of both builds gave `b91caeb2cb8e9026` and "identical to the reference"; main's binary gave `ae3b6f51132c9d18` (access) and `669223ac8b4225ea` (g3).
2. **Guard: passed.** The new level's Elo is **+60, 95% interval +28 … +98**. The upper end is not below 0; the whole interval is above it.
3. **Validity: valid.** 400 of 400 games, no position mismatch.

**Release.** By the rule fixed above, main's level 5 (a039b74) goes to the server. The deploy is not part of this note's PR: the coordinator runs it after the merge, with the plan in the PR.
