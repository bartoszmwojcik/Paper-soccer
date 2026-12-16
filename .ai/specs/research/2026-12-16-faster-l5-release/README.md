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
