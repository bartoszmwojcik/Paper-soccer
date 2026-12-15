# Execution plan: the node rate under each runtime setting (#254, E48-S02)

Source doc: .ai/specs/briefs/2026-12-15-faster-search.md (PR #250, phase 1)
Issue: #254 (epic #252)
Depends on: E48-S01 (#253, PR #262: `bot-tune bench`, the corpus, the references)
Claim-Run: e48s02-4c9e00e4-2732

## Goal

Level 5's node rate on the bench corpus under the GHC runtime settings the
server could run with (`-A` sizes, `-N1` against `-N`, parallel GC off, fewer
GC threads, the nonmoving GC, and combinations), 3 runs each on prodesk1 with
the identity checksum checked on every run; and, when a setting beats the
server's settings by more than the run-to-run spread, the exact change to the
server's start command with its expected speedup, for the owner to approve.

## Scope

- Research note `.ai/specs/research/2026-12-15-runtime-settings/README.md`: the
  sweep table (median nodes/s and spread per setting, checksum per run), the
  concurrent case, and the proposal.
- `bot-tune bench --jobs P`: P searches of the whole corpus at once in one
  process (the server plays several games at once, one search per move), so a
  setting such as `-N1` is also measured where it serializes games. Pure helper
  `PaperSoccer.Bench.jobOrder` with a test; `--jobs 1` (the default) is the
  S01 bench unchanged.

## Non-goals

No change on prodesk1 (`~/ps`, the running server, `deploy.sh`) and no change to
the server's `-with-rtsopts` in `paper-soccer.cabal`: both are deployment
changes, proposed in the note and the PR for the owner's approval. No engine
change, no model, clock or cap change; no pod hours.

## Risks

- Timing noise from other services on prodesk1 (the public server, Cezar,
  netdata): every run logs `uptime` and the processes; settings are interleaved
  and the order is rotated each round.
- A setting slower only under real load (several games): measured with `--jobs`.

## Implementation Plan

### Phase 1: the sweep

1.1 Sweep of 11 settings × 3 runs on prodesk1 (head binary of #262), checksum checked per run

### Phase 2: the concurrent case

2.1 `bot-tune bench --jobs P` and `jobOrder` with a test
2.2 Concurrent runs (2 and 4 jobs) for the server's settings and the candidates

### Phase 3: the note and the proposal

3.1 Research note with the table, the concurrency reasoning and the proposed start command

## Progress

PR: #263

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the sweep

- [x] 1.1 Sweep of 11 settings × 3 runs on prodesk1 (head binary of #262), checksum checked per run — 7aa2fd4

### Phase 2: the concurrent case

- [x] 2.1 `bot-tune bench --jobs P` and `jobOrder` with a test — 170e99d
- [x] 2.2 Concurrent runs (2 and 4 jobs) for the server's settings and the candidates — 7aa2fd4

### Phase 3: the note and the proposal

- [x] 3.1 Research note with the table, the concurrency reasoning and the proposed start command — 7aa2fd4
