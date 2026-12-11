# Execution plan: a stricter self-play gate (#199)

Source doc: .ai/specs/2026-12-01-learned-eval-bot.md
Issue: #199

## Goal

Make the loop's gate (spec L2) configurable at `init` — more gate games, a lower
threshold against the champion, up to N older champions that the candidate must
not lose to, and random opening moves in gate games — while every existing run
(`linear`, `mlp-a`, `mlp-b`) keeps today's gate. Then test the new gate on mlp-a's
existing candidates (stage 1, prodesk1) and, with the owner's approval, in one pod
run (stage 2).

## Scope

- `learn/loop.py`: gate keys `gate_older`, `gate_older_percent`, `gate_random`
  (absent = today's gate, including the `cycle_seen` trigger); `init` options
  `--gate-percent`, `--gate-older`, `--gate-older-percent`, `--gate-random`;
  `gate()` against the champion and its older champions; `--random` in gate
  matches; `gates.csv` lists every older opponent and its points (`;`-joined,
  same header, so old files parse); `repair()` follows.
- `loop.sh replay SRC DST`: stage 1 — gates of SRC's existing candidates in a
  separate run directory, never touching SRC's files; `control` on a replay run
  takes any of its models.
- `learn/test_loop.py`: tests for all of the above.
- Spec addendum amending L2; research record for stage 1 (and stage 2 when run).

## Non-goals

No release or change to level 5; no change to self-play, labels, features, the
network or the fit; no SPRT; no second pod run.

## Risks

- Stage 1 takes hours of prodesk1 CPU; stage 2 costs pod hours and needs the
  owner's approval before any pod starts.

## Implementation Plan

### Phase 1: the configurable gate
1.1 Gate keys, init options, gate(), play_match --random, gates.csv lists, repair
1.2 Tests in learn/test_loop.py

### Phase 2: stage 1 tooling
2.1 `loop.sh replay` and control on a replay run, with tests

### Phase 3: docs
3.1 Spec addendum amending L2

### Phase 4: experiments
4.1 Stage 1 on prodesk1: replay mlp-a it00–it22, control it10 and the last champion; research record
4.2 Stage 2 pod run (owner approval), byte-for-byte it00 check, control curve and decision

## Progress

PR: #200

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: the configurable gate

- [x] 1.1 Gate keys, init options, gate(), play_match --random, gates.csv lists, repair — 77b3bf9
- [x] 1.2 Tests in learn/test_loop.py — 77b3bf9

### Phase 2: stage 1 tooling

- [x] 2.1 `loop.sh replay` and control on a replay run, with tests — 77b3bf9

### Phase 3: docs

- [x] 3.1 Spec addendum amending L2 — eec7443

### Phase 4: experiments

- [x] 4.1 Stage 1 on prodesk1: replay mlp-a it00–it22, control it10 and the last champion; research record — fada230
- [x] 4.2 Stage 2 pod run (owner approval), byte-for-byte it00 check, control curve and decision — a30d0c8, fada230
