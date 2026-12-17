# A student textbook on neural networks and machine learning, taught through this project

- Date: 2026-12-17
- Category: documentation
- Priority signal: medium. The owner's request (2026-12-17); no effect on the product.
- Risk signal: low. Documentation only; no code or deploy changes.
- Routing: Next: om-backlog .ai/specs/briefs/2026-12-17-ml-textbook.md

## Problem

The project holds about four weeks of real machine-learning work: hand-written evaluations, a search engine, a learned evaluation (a small MLP) trained by self-play, about twenty research notes with decision rules committed before their results, many negative results, and a speed and opening programme measured in Elo. This material is spread over specs (`.ai/specs/*.md`), research notes (`.ai/specs/research/*/README.md`, the 711-line record `.ai/specs/research/2026-12-learned-eval/README.md`), `docs/` and the code (`src/PaperSoccer/`, `learn/`). It is written for the owner and the agents. A student cannot read it: it assumes the context, uses the project's shorthand (`it08`, `A128`, level 5, E43) and gives results without the theory behind them.

The owner wants a textbook for students of neural networks and machine learning that joins the theory to this practice.

## Agreed direction (owner, 2026-12-17)

- **Language:** English. **Format:** Markdown first, in the repository (`docs/book/`). Other formats (PDF, site) come later, if at all.
- **From the general to the specific.** Each topic is taught in three layers, in this order:
  1. **Intuition.** A popular-science explanation, no formulas, with an everyday analogy and a picture.
  2. **Mathematics.** Definitions, formulas, derivations at the level of an undergraduate who knows calculus, linear algebra and basic probability.
  3. **Case study from this project.** A research note or spec, rewritten so a student understands the context (what the question was and why), the method (how the result was reached, step by step), the result (the real numbers) and what it means. Followed by the code that implements it, where the code is readable to a person.
- **Theory is joined to practice.** No chapter is theory only; no case study appears without the theory it illustrates.

## Additional textbook practice (owner accepted, 2026-12-17)

- **Learning objectives** at the start of every chapter ("after this chapter you can …") and **key takeaways** at the end.
- **Prerequisites** stated per chapter, with a dependency map of chapters in the preface.
- **One running example.** The same game of paper soccer and the same position (chosen once in chapter 0) recur through the book: the search tree in it, its features, the network's forward pass on it, its Elo story.
- **Worked examples with real numbers.** Every formula is applied once by hand to project data (for example: the log-loss of one position, an Elo difference from a score of 54%, a bootstrap interval from a small table).
- **Negative results taught as results.** The project's "not proven" and "no gain" verdicts (E43–E46, E50) are presented as the scientific method working: the hypothesis, the rule committed in advance, the data, the verdict. A chapter on research method makes this explicit.
- **Exercises** at three levels (check yourself / pen and paper / with the code), with solutions in an appendix.
- **Common pitfalls** boxes (overfitting, leakage, peeking at results before writing the rule, deterministic games that do not vary, comparing timed games on different hardware).
- **Reproducibility boxes.** The exact command, commit and data file behind a result, so a student can rerun it.
- **Code excerpts** short (under ~40 lines), pinned to a commit (`file@sha:lines`), each followed by a line-by-line reading. An appendix "Reading Haskell for this book" covers the syntax the excerpts use; Python excerpts need none.
- **Accuracy.** Every number in the book is traced to a committed file (note, CSV, spec). Nothing is rounded beyond the source or invented. Where the source's interpretation was later corrected (for example 250k vs 500k nodes per second), the book uses the corrected one and says so.
- **Notation table, glossary, index of project terms** (level 5, `it08`, node budget, gate, champion, cluster), and a **bibliography** of standard texts (for example Russell and Norvig; Goodfellow, Bengio and Courville; Bishop; Sutton and Barto; Silver et al. on AlphaZero; Efron and Tibshirani on the bootstrap; Elo and Bradley–Terry).
- **Figures** as Mermaid or inline SVG in the Markdown, or ASCII where simpler; every figure has a caption and is referred to in the text.
- **Independent reading check.** Each chapter is read cold by a reviewer agent playing a student who has not seen the project; questions it cannot answer from the chapter are fixed before merge.

## Proposed outline (the backlog may regroup it)

0. **Preface and the game.** Who the book is for, how to read it, the rules of paper soccer, the project in one page, the running example.
1. **Games as search.** Game trees, minimax, alpha-beta, iterative deepening, transposition tables, node budgets and clocks. Case: the engine (`Search.hs`, `Bitboard.hs`), the 2026-11-30 tournament.
2. **Evaluation functions by hand.** Features, heuristics, phases. Case: retreat, goal access, phase-aware bots (specs of 2026-11-28/29).
3. **Measuring strength.** Elo, Bradley–Terry, confidence intervals, the bootstrap and the clustered bootstrap, sample size, decision rules committed before results. Case: the tournament, E48's release rule, E50's opening matches.
4. **Supervised learning.** Logistic regression, log-loss, calibration, AUC, train/validation/test, overfitting. Case: the linear learned evaluation (spec 2026-12-01).
5. **Neural networks.** The perceptron to the MLP, activations, backpropagation, SGD and Adam, initialisation, regularisation. Case: the 19 → 64 → 1 MLP, its training (`learn/mlp.py`, `learn/train_mlp.py`), export and forward pass in Haskell (`Learned.hs`).
6. **Self-play and reinforcement learning.** Value targets from game results, the generation loop, gating and champions, the compute budget. Case: `learn/loop.py`, the RunPod runs, `it08`.
7. **Representations and features.** Feature design versus raw input. Case: the node matrix, move-distance features, m/n relative distance — what helped and what did not.
8. **Diagnosing a learned model.** Label noise, noise ceilings, Kendall's tau, playouts as ground truth, teacher and student, more data, extra targets. Case: step 0, move ranking, A-more, extra targets.
9. **Experimental design: where does the bot lose?** Causal questions, cause profiles, the trade-off between knowledge and search. Case: where-it08-loses.
10. **Search versus knowledge: speed is strength.** Profiling, benchmarks, identity checksums, behaviour-preserving optimisation, runtime and garbage collection. Case: E48 (2.05×, +60 Elo).
11. **Openings and the limits of measurement.** Ceilings, games that do not vary, clusters, power, "not proven". Case: E50. (The book and the tournament of E50-S02/S05 are added when they finish.)
12. **Lessons on research method,** and the paths not taken (AlphaZero-style learning, path B).
- **Appendices:** a mathematics refresher, notation, glossary, reading Haskell, running the code, solutions, bibliography.

## Resolved unknowns

| Question | Answer |
|----------|--------|
| Reader level | An undergraduate in computer science after a first course in calculus, linear algebra and probability, with no prior machine learning (owner, 2026-12-17). |
| The additional practice | All of it is kept, including exercises with solutions and the cold-read review (owner, 2026-12-17). |
| Length | 20–35 pages of Markdown per chapter, about 300–400 pages in all (owner, 2026-12-17). |

## Open questions for the owner

None.

## Non-goals

- No change to the code, the models or the server.
- No new experiments to fill a gap in the book. A gap is stated as such, or becomes a separate brief.
- No publication outside the repository in this work.

## Known limits

- The project's experiments are small (hundreds to a few thousand games); the book says so where it matters and does not present the results as general truths about ML.
- Code is pinned to the commit at the time of writing; later changes to the code do not update the book.

## 📋 Phasing

1. The skeleton: `docs/book/README.md` (contents, chapter map, how to read), the style guide and chapter template, notation, glossary seed, the running example, chapter 0.
2. Chapters 1–3 (search, evaluation, measurement).
3. Chapters 4–6 (supervised learning, neural networks, self-play).
4. Chapters 7–9 (features, diagnosis, experimental design).
5. Chapters 10–12 (speed, openings, method).
6. Appendices, solutions, bibliography, a whole-book consistency pass (numbers, notation, cross-references).

## Affected areas

- `docs/book/` (new). Read-only sources: `.ai/specs/`, `.ai/specs/research/`, `docs/`, `src/`, `tune/`, `learn/`.
