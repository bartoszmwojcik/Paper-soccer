# Level 5's node rate under each runtime setting (2026-12-15)

Phase 1 of `.ai/specs/briefs/2026-12-15-faster-search.md` (E48-S02, #254), after the baseline (`.ai/specs/research/2026-12-15-search-bench-baseline/README.md`, E48-S01). The question: which GHC runtime settings make level 5's search fastest in the server's configuration, measured with `bot-tune bench`, the identity checksum checked on every run. The answer: **`-N -A64m`**, a larger allocation area with all 4 capabilities kept, is **17% faster than the server's settings for one game** and 20–27% faster when 2–4 games search at once. **Nothing on prodesk1 was changed.** The proposed command is at the end and waits for the owner's approval.

## Summary

| | server today (`-N`) | proposed (`-N -A64m`) | gain |
|---|---|---|---|
| one game searching | 216 957 nodes/s | 254 576 nodes/s | **+17.3%** |
| 2 games at once, per game | 197 400 | 237 700 | +20.4% |
| 4 games at once, per game | 169 200 | 214 200 | +26.6% |
| memory in use | about 130–175 MiB | about 330–420 MiB | +180–260 MiB measured |

The one-game row is from the sweep (3 runs each); the 2- and 4-game rows are from this PR's build, on which one game gives 215 663 and 252 425 nodes/s, +17.0% against the sweep's +17.3%. The run-to-run spread is 0.3% at most, so every gain is far outside it. The checksum `b91caeb2cb8e9026` held in every one of the 55 runs.

## Method

- **Machine.** prodesk1, Intel i5-6500T, 4 cores, no SMT, 6 MiB L3, 15.5 GiB RAM, Ubuntu 24.04. During every run the only other workload was the public server (`paper-soccer-server`, pid 2878, idle), Cezar (no agent working) and netdata. No other `bot-tune`, `cabal` or `ghc` ran: each run's start logs `uptime` and `pgrep -af "bot-tune|cabal|ghc"`. The 1-minute load average at run starts was 0.2–1.5 in the sweep and 1.1–5.1 in the concurrent runs, where the bench itself keeps 2–4 cores busy.
- **Bench.** `bot-tune bench corpus.csv --with search-learned-mlp:250000 --check ref-search-learned-mlp-250000.csv +RTS <setting> -s<file> -RTS`. The corpus and reference are `bench/` of E48-S01 (300 positions, 74 995 134 nodes spent per pass). `-s` writes the GC statistics; it costs nothing measurable.
- **Rate.** The *total* rate: nodes spent over the summed search time of the 300 positions. That is the bench's headline figure and the one the brief's release bar uses. The median rate per position is also reported; it ranks the settings the same way.
- **Sweep binary.** `bot-tune` at the head of PR #262 (86b33a6), sha256 `13aefe09…feb92f8`, built with the server's flags (`-threaded -rtsopts -with-rtsopts=-N`, GHC 9.10.1, `-O1`). The concurrent runs used this PR's build, which adds `--jobs` (sha256 `892319ee…4ace81`). Its one-search path is the same code. Its `--jobs 1` runs in three settings (the server's, `-A64m`, `-qg -A64m`) bridge the two binaries: the PR build is 0.6–0.9% slower in all three alike (215 663 against 216 957 for the server's setting), so ratios carry over.
- **Order.** 11 settings × 3 rounds, interleaved: every setting once per round, the order rotated by 4 each round. The sweep ran 2026-12-15 08:20–11:14 UTC, the concurrent runs 11:28–13:23 UTC. Scripts and logs: `claude-admin:~/e48/s02/sweep/` (`sweep.sh`) and `~/e48/s02/conc/` (`conc.sh`).

## The sweep: one search at a time

The server's own setting is `-N` (all 4 capabilities) with the default allocation area. In GHC 9.10 that default is 4 MiB per capability: `-A4m` gave the same number of collections as the default (112 763–112 776) and the same rate.

| setting | `+RTS` | total nodes/s, 3 runs | median | spread | vs server | median per position | GC share of time | memory in use |
|---|---|---|---|---|---|---|---|---|
| server | `-N` | 216 943 / 216 957 / 217 281 | **216 957** | 0.16% | — | 294 120 | 11.1% | 147–163 MiB |
| `-A4m` | `-N -A4m` | 216 893 / 217 052 / 217 247 | 217 052 | 0.16% | +0.0% | 293 959 | 11.1% | 147–163 MiB |
| `-A16m` | `-N -A16m` | 249 044 / 249 247 / 249 349 | 249 247 | 0.12% | +14.9% | 339 676 | 2.1% | 218 MiB |
| `-A64m` | `-N -A64m` | 254 472 / 254 576 / 254 838 | **254 576** | 0.14% | **+17.3%** | 344 493 | 0.5% | 330 MiB |
| parallel GC off | `-N -qg` | 243 854 / 244 026 / 244 312 | 244 026 | 0.19% | +12.5% | 331 370 | 8.9% | 128 MiB |
| 2 GC threads | `-N -qn2` | 222 464 / 222 554 / 222 663 | 222 554 | 0.09% | +2.6% | 299 597 | 11.1% | 147–159 MiB |
| nonmoving GC | `-N --nonmoving-gc` | 221 273 / 221 334 / 221 583 | 221 334 | 0.14% | +2.0% | 302 328 | 9.3% | 160–179 MiB |
| `-qg -A16m` | `-N -qg -A16m` | 251 774 / 251 808 / 251 877 | 251 808 | 0.04% | +16.1% | 343 779 | 1.9% | 218 MiB |
| `-qg -A64m` | `-N -qg -A64m` | 254 988 / 255 030 / 255 336 | 255 030 | 0.14% | +17.5% | 346 852 | 0.6% | 331 MiB |
| one capability | `-N1` | 244 244 / 244 427 / 244 936 | 244 427 | 0.28% | +12.7% | 334 373 | 8.7% | 115 MiB |
| one capability, `-A16m` | `-N1 -A16m` | 247 094 / 247 508 / 247 640 | 247 508 | 0.22% | +14.1% | 339 918 | 4.0% | 145 MiB |

Spread is (max − min) / median of the 3 runs. GC share is the GC's elapsed time over the run's elapsed time (`-s`). Memory is `total memory in use`.

**Checksum.** All 33 runs reported checksum `b91caeb2cb8e9026` and "identical to the reference". Their 33 result files are byte-identical (sha256 `625b33a0…b04619`, the committed reference). The runtime settings do not change any search result.

What the sweep shows:

- **Garbage collection is the whole story.** In the server's setting the nursery is collected about 112 800 times per pass, 11% of the time, and with the parallel collector each minor collection wakes all 4 capabilities for a one-thread heap (work balance 13%, about 1 of 4 threads doing the work). Two cures work:
  - **Fewer collections.** `-A16m` cuts them to 8 668 and `-A64m` to 1 832. GC falls to 2% and 0.5% of the time. The search itself also runs faster (mutator time about 293 s at `-A64m` against 307 s), plausibly because fewer collections leave the caches warmer. That reading is not tested here.
  - **No parallel collection.** `-qg` keeps the collection count but runs it on one thread: +12.5%, the same as `-N1`. Halving the GC threads (`-qn2`) recovers only 2.6%.
- **A larger area beats `-N1`.** With `-N` a lone search also borrows the idle capabilities' nursery chunks, so `-N -A16m` collects less often (8 668) than `-N1 -A16m` (28 179) and is faster.
- **`-qg` adds nothing once the area is large.** `-qg -A64m` (255 030) and `-A64m` (254 576) differ by 0.18%, about the run-to-run spread. `-qg -A16m` is 1% ahead of `-A16m`.
- **The nonmoving GC** helps only 2%: it changes the old generation, and the cost here is in the nursery.
- **Between the baselines.** This sweep's server setting (216 957) is 4% below E48-S01's (226 000), while `-N1` agrees (244 427 against 245 400). The two used different builds (S01's baseline binary was built from 62c760c, this one from 86b33a6) and different hours. Only ratios within one sweep are compared here. Phase 2 should take its baseline from the same binary and session as the change it measures.

## The concurrent case: several games at once

The server is one process that serves every game. A move is one search on one thread (the warp handler's), on the 1 s clock. When 2 players' bots think at the same moment, 2 searches run at once in the same runtime, and each game gets the node rate its search reaches then. `-N1` would put them all on one core, and the runtime's collector is shared by all of them, so a one-search bench cannot judge either.

`bot-tune bench --jobs P` (added in this PR) runs P searches of the whole corpus at once in one process, each in its own thread, each starting at its own place in the corpus (`PaperSoccer.Bench.jobOrder`), so the jobs are at different phases of the game at any moment. It reports each job's rate, the throughput (all nodes over the wall time), and fails unless every job's results agree. 2 runs per setting, interleaved, order rotated (the server's one-game setting 4 runs, `-A64m` one game 2 runs, added afterwards at 13:31–13:53 UTC).

| games at once | setting | per-game total nodes/s (median of jobs), 2 runs | vs server | throughput nodes/s | GC elapsed (s) | memory in use |
|---|---|---|---|---|---|---|
| 1 | server `-N` | 215 356 / 215 658 / 215 668 / 215 742 | — | 215 663 | 38.1–38.2 | 129–161 MiB |
| 1 | `-N -A64m` | 252 530 / 252 320 | +17.0% | 252 425 | 1.5 | 330–331 MiB |
| 1 | `-N -qg -A64m` | 252 724 / 252 672 | +17.2% | 252 698 | 1.7 | 331 MiB |
| 2 | server `-N` | 197 242 / 197 556 | — | 394 700 | 56.4–56.6 | 146–176 MiB |
| 2 | `-N -A64m` | 237 687 / 237 793 | **+20.4%** | 475 400 | 4.0–4.1 | 372–401 MiB |
| 2 | `-N -qg -A64m` | 236 370 / 236 533 | +19.8% | 472 700 | 6.3–6.4 | 377–379 MiB |
| 2 | `-N1` | 120 774 / 120 760 | **−38.8%** | 241 400 | 61.1 | 143–149 MiB |
| 4 | server `-N` | 169 228 / 169 132 | — | 676 200 | 95.6 | 156 MiB |
| 4 | `-N -A64m` | 214 279 / 214 204 | **+26.6%** | 856 200 | 11.9 | 375–417 MiB |
| 4 | `-N -qg -A64m` | 208 700 / 208 490 | +23.3% | 833 600 | 20.7–20.9 | 411–416 MiB |

With one game, `--jobs 1` prints no throughput line; that cell is the total rate.

**Checksum.** All 22 concurrent runs gave `b91caeb2cb8e9026` in every job and "identical to the reference" (48 searches of the corpus in all).

What it shows:

- **`-N1` is ruled out.** With 2 games at once each gets half the one-core rate, 121 000 nodes/s, 39% below today's server. On the 1 s clock that is a weaker level 5 whenever two people play. Its 13% gain for a lone game does not pay for that.
- **More games, more gain for `-A64m`.** Simultaneous searches allocate into the same runtime, so the default 4 MiB areas are collected more often (GC elapsed 38 s → 57 s → 96 s at 1, 2, 4 games), and each collection stops every game. With `-A64m` it stays at 2–12 s.
- **Keep the parallel collector.** Once several searches allocate, the parallel collector has real work to share: `-N -A64m` is 0.5% ahead of `-qg -A64m` with 2 games and 2.7% with 4. With one game the two are equal (0.1% apart on this build, 0.2% in the sweep). So `-qg` is left out.
- **Every game still slows as games are added** (254 600 → 237 700 → 214 200 per game at 1, 2, 4), which is the machine's shared memory bandwidth and cache, not a runtime setting. The bench's 4-game case keeps all 4 cores busy, a heavier load than the public server usually has.

## Proposal (waiting for the owner's approval)

**Change: run `paper-soccer-server` with `+RTS -A64m -RTS`, keeping its built-in `-N`.** Expected speedup for level 5: **+17% nodes per second with one game searching** (254 576 against 216 957 on this bench, spreads ≤ 0.16%), +20% with 2 games and +27% with 4 games at once. The cost is more memory, held from the start: 4 capabilities × 64 MiB of allocation area instead of 4 × 4 MiB, measured as 180–260 MiB more in use; prodesk1 has 14 GiB available. Play is unchanged at any node count (identity checksum), so the gain shows on the 1 s clock as more nodes per move: by measurement 1b's +119 Elo per doubling, 1.17× is roughly +27 Elo. That is an extrapolation, not a measurement.

The exact change, either one (not both):

1. **Start command only, no rebuild** (in `claude-admin:~/ps/deploy.sh`, after the line `[ -f "$PS/admin-token" ] && ARGS+=(--admin-token-file "$PS/admin-token")`):

   ```bash
   ARGS+=(+RTS -A64m -RTS)
   ```

   then restart with the mode it runs in today, at a moment when no game is in progress (the restart ends the server process, and the games in its memory with it):

   ```bash
   ~/ps/deploy.sh --creator --restart-only
   ```

   The binary's `-with-rtsopts=-N` still applies; command-line `+RTS` options add to it (the binary is built with `-rtsopts`). Check afterwards with `pgrep -af paper-soccer-server` that the server runs with `+RTS -A64m -RTS`. To undo, delete the line and restart the same way.

2. **In the repository** (goes with the binary to any host and any start script), in `paper-soccer.cabal`, executable `paper-soccer-server`:

   ```diff
   -  ghc-options:      -threaded -rtsopts -with-rtsopts=-N
   +  ghc-options:      -threaded -rtsopts "-with-rtsopts=-N -A64m"
   ```

   then the normal deploy, `~/ps/deploy.sh --creator`, after the commit is on main (the same restart caveat applies).

Option 1 is the quicker trial; option 2 is the lasting form. This PR applies neither: both change the running server, and the brief and the owner's decision of 2026-12-15 require the owner to see the exact change first. The brief's timed match (400 games, phase 3) is the guard that the gain holds under the server's real load.

## Known limits

- One machine and one level (level 5 at 250 000 nodes). Other search levels allocate the same way and should gain alike; not measured.
- The bench searches at a node count. On the clock, a faster search does more nodes in the same second, the gain counted here, but its timing checks and the cut-off iteration are not exercised by the bench.
- The concurrent runs are bench jobs in one process, not the server: HTTP handling and history writes are missing. They allocate little next to the search.
- `-A` sizes above 64 MiB and `-n` (nursery chunk size) were not tried; 64 MiB already brings GC to 0.5% of the time, so little is left to win there.
