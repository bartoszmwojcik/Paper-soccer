# Execution plan: level 5's node rate on a fixed benchmark (#253, E48-S01)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (PR #250, phase 1)
Issue: #253 (epic #252)
Claim-Run: e48s01-68c067e3-699a

## Goal

A `bot-tune bench` mode and a committed corpus of about 300 positions from
measurement 1b's games, so every later speedup (brief, phase 2) is measured in
nodes per second and checked for identity: the same (move, score, depth, nodes)
on every position, summed in one checksum. The baseline goes into a research note.

## Scope

- New module `PaperSoccer.Bench`: corpus format (passes from the empty board, with
  the Zobrist hash as an integrity check), the corpus draw (pure selection from a
  tournament file's replayed games), the search of one position at a level's node
  budget (the same call as `chooseMove`'s search branch, no new engine code), the
  result lines and the checksum.
- `bot-tune corpus` (draws the corpus once from `m1b-500000.csv`) and
  `bot-tune bench CORPUS --with LEVEL [--out FILE] [--check REF]`.
- `test/BenchSpec.hs`: format round trip, draw determinism and phase shares,
  the bench move equals `chooseMove`'s, checksum stability, the committed corpus
  loads and every hash matches.
- Committed files under `bench/`: the corpus and the reference result files for
  `search-learned-mlp:250000`, `search-access:250000`, `search-learned-g3:250000`.
- Research note `.ai/specs/research/2026-12-15-search-bench-baseline/README.md`:
  the draw, the baseline on prodesk1 (3 repetitions, `-N1` and the server's `-N`),
  binary sha256, commit.

## Non-goals

No change to any engine path used in play (`Search`, `Bot.chooseMove`,
`Bitboard`, `Eval`, `Learned`), the model, the clock or the move cap; no server
deploy; no change to the server's runtime settings; no runtime-settings sweep
(`-A` sizes, GC choices: later in phase 1, own PR); no pod hours.

## Risks

- The corpus draw replays about 100 games at 250k/500k nodes (about 30 min on
  prodesk1's 4 cores). A replay that differs from its row stops the draw.
- Timing noise from other services on prodesk1 (the public server, Cezar): the
  note records the load and uses 3 repetitions.

## Implementation Plan

### Phase 1: the bench module and modes
1.1 `PaperSoccer.Bench`: corpus format, draw, bench search, result lines, checksum
1.2 `bot-tune corpus` and `bot-tune bench` modes, usage text, `docs/engine.md` row
1.3 `test/BenchSpec.hs`

### Phase 2: the corpus and references
2.1 Draw the corpus on prodesk1 and commit it under `bench/`
2.2 Reference result files for the three levels; a test that the committed corpus loads

### Phase 3: the baseline
3.1 Baseline runs on prodesk1 (3 × `-N1`, 3 × `-N`) and the research note

## Progress

PR: #262

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the bench module and modes

- [x] 1.1 `PaperSoccer.Bench`: corpus format, draw, bench search, result lines, checksum — 3d848bf
- [x] 1.2 `bot-tune corpus` and `bot-tune bench` modes, usage text, `docs/engine.md` row — 62c760c
- [x] 1.3 `test/BenchSpec.hs` — 3417c14

### Phase 2: the corpus and references

- [x] 2.1 Draw the corpus on prodesk1 and commit it under `bench/` — fc7023a
- [x] 2.2 Reference result files for the three levels; a test that the committed corpus loads — a3d203a

### Phase 3: the baseline

- [x] 3.1 Baseline runs on prodesk1 (3 × `-N1`, 3 × `-N`) and the research note — 5a5b13f

### Review fixes

- [x] R.1 Review findings (om-auto-review-pr): duplicates noted, corpus read back, results name their corpus, total median, spentNodes test — 789e8ca
