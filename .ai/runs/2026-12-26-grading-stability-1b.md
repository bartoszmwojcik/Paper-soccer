# Execution plan: grading stability, step 1b (redesigned grading)

- Date: 2026-12-26
- Source doc: `.ai/specs/research/2026-12-26-grading-stability/README.md` (step 1, failed; "What this suggests for the redesign" and the 25% follow-up), brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`
- Branch: `feat/grading-stability-1b`
- Engine: om-auto-create-pr (steps: 7, --loop: no)

## Goal

Step 1 failed: grades flipped 23% between 200k and 1M nodes in the middle and late phases. As the brief requires, the grading design changes before any spec. Step 1b measures the redesigned grading on games step 1 did not use, against a rule committed before the run, and decides whether step 2 (the wasm test) may start.

## Scope

- `PaperSoccer.Grading`: a scheme argument. Scheme 1 is step 1 unchanged (still reproducible). Scheme 1b:
  - a missed win only when it is proven (the position after, solved at the full budget, is a proven loss) or clear (a drop of 20% or more);
  - only moves compare the search's chance before the move with the search's best alternative, not a solver proof with a heuristic;
  - no only-move test when the move list was capped.
- `bot-tune grade --scheme 1|1b` (default 1) and `bot-tune grade-games --exclude FILE` (held-out games).
- `learn/grading_stability.py --scheme 1b`:
  - flips over three classes (fine / inaccuracy / mistake or worse);
  - early moves graded only by exact verdicts;
  - brilliant: an only move that public level 4 misses;
  - the 1b rule.
- New note `.ai/specs/research/2026-12-26-grading-stability-1b/`, with its rule committed before the run.

## Non-goals

No training-mode spec, UI, API or engine-play change. No pod hours, no threshold tuning beyond the rule.

## Risks

- The held-out games are bot matches only, because every person's game was used in step 1. People's games are graded again under 1b but reported only, since they shaped the redesign.
- Compute: about one hour on prodesk1 through `offload`.

## Progress

PR: #348

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: Tooling

- [x] 1.1 Grading scheme 1b with tests — 5dca0bb
- [x] 1.2 bot-tune grade --scheme and grade-games --exclude — 2a169cd
- [x] 1.3 grading_stability.py --scheme 1b with tests — 6965c46

### Phase 2: Decision rule before the run

- [x] 2.1 Step 1b note with method and decision rule — f9281af

### Phase 3: Run and results

- [x] 3.1 Run step 1b at 200k and 1M — 0927e6d
- [x] 3.2 Step 1b results and verdict — 0927e6d
- [x] 3.3 Full validation gate — 0927e6d
