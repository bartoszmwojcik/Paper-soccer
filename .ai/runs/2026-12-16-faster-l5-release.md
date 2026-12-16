# Execution plan: release the faster level 5 after a timed match, with the rule committed first (#260, E48-S08)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (phase 3)
Issue: #260 (epic #252)
Depends on: E48-S02 to S07 (#254–#259); base main a039b74 (S01–S07 merged)
Claim-Run: e48s08-1797404335-2478631

## Goal

Decide whether main's level 5 replaces the server's, by the owner's rule:
1.1× or more on the benchmark in the server's runtime settings with the
checksums unchanged, and a 400-game timed match as a guard (release unless
the new level's 95% interval lies wholly below 0). The rule is committed
before any match game. The deploy itself is not part of this PR: the
coordinator deploys after the merge, with the plan written in the PR.

## Scope

- `.ai/specs/research/2026-12-16-faster-l5-release/README.md`: the rule,
  the methods, then the results and the verdict.
- `.ai/specs/research/2026-12-16-faster-l5-release/match/`: the referee
  `l5match` (both builds' libraries in one program), its cabal files and
  `setup.sh`; the match file, the node log, the `elo` output, the referee's
  log, the watcher's log and its launcher, and `sar` over the match.
- `.ai/specs/research/2026-12-16-faster-l5-release/bench/`: the series log,
  each run's rate and checksum, and the scripts.

## Non-goals

No engine, model or level change; no change to the clock, the move cap or
the runtime settings (`-A64m` is already live); no deploy; no pod hours.

## Risks

- The referee's copy of the timed loop could differ from the server's:
  it is copied line for line from `chooseMoveTimedWith` (Bot.hs, identical
  in both builds), as ClockNodes.hs was.
- Another agent's build or a human game on prodesk1 takes a core during the
  match: both sides are affected alike; noted in the note.

## Implementation Plan

### Phase 1: the rule

1.1 Research note with the release rule and the methods, committed and pushed before the match
1.2 The referee `l5match`, built on prodesk1 from main and 9ecd7cc, smoke-tested off the match's seeds

### Phase 2: evidence

2.1 Combined benchmark: 09ac626 against a039b74, `-N -A64m` and `-N`, 3 runs each, interleaved; checksums at three levels
2.2 Timed match: 400 games, seeds 9401–9600, `+RTS -N -A64m`
2.3 Elo with the 95% bootstrap interval, nodes per move per side, verdict

### Phase 3: hand-off

3.1 Validation gate; PR with the verdict and the exact deploy plan (not run)

## Progress

PR: #276

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the rule

- [x] 1.1 Research note with the release rule and the methods, committed and pushed before the match — eed745c
- [x] 1.2 The referee `l5match`, built on prodesk1 from main and 9ecd7cc, smoke-tested off the match's seeds — eed745c

### Phase 2: evidence

- [x] 2.1 Combined benchmark: 09ac626 against a039b74, `-N -A64m` and `-N`, 3 runs each, interleaved; checksums at three levels — 666775c
- [x] 2.2 Timed match: 400 games, seeds 9401–9600, `+RTS -N -A64m` — 666775c
- [x] 2.3 Elo with the 95% bootstrap interval, nodes per move per side, verdict — 666775c

### Phase 3: hand-off

- [x] 3.1 Validation gate; PR with the verdict and the exact deploy plan (not run) — 993a75f
