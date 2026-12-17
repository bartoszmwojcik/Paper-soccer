# A student textbook on neural networks and machine learning, taught through this project

- Date: 2026-12-17
- Category: documentation
- Priority signal: medium. The owner's request (2026-12-17); no effect on the product.
- Risk signal: low. Documentation only; no code or deploy changes.
- Routing: Next: om-backlog .ai/specs/briefs/2026-12-17-ml-textbook.md
- Reviewed: 2026-12-17, sceptical review #291 (`2026-12-17-ml-textbook-review.md`); its resolutions are applied below and marked (R: finding).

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
- **One running example.** The same game of paper soccer and the same position (chosen once in chapter 0, from a committed file) recur through the book: the search tree in it, its features, the network's forward pass on it. Required in chapters 0, 1, 2, 4, 5 and 8; elsewhere only where natural (R: m2). Candidate: the human-vs-bot game `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`.
- **Worked examples with real numbers.** Every formula is applied once by hand to project data (for example: the log-loss of one position, an Elo difference from a score of 54%, a bootstrap interval from a small table).
- **Negative results taught as results.** The project's "not proven" and "no gain" verdicts (E43–E46, E50) are presented as the scientific method working: the hypothesis, the rule committed in advance, the data, the verdict. A chapter on research method makes this explicit.
- **Exercises** at three levels (check yourself / pen and paper / with the code), at least 4 / 3 / 2 per chapter. Check-yourself answers follow the question in a collapsed `<details>` block; the other solutions are in `docs/book/solutions/NN-<slug>.md`, listed in the appendix "Solutions" (R: m3, m4). "With the code" exercises run on a laptop CPU in ≤ 10 minutes with committed data only (R: M6).
- **Common pitfalls** boxes (overfitting, leakage, peeking at results before writing the rule, deterministic games that do not vary, comparing timed games on different hardware).
- **Reproducibility boxes**, of two kinds (R: M6). **Run it yourself:** only the repository at the book pin, a laptop CPU, ≤ 10 minutes, committed data. **How this was produced:** the exact command, data, machine and hours, and what is not in the repository (most self-play training rows are not; some runs used a paid pod). No box or exercise sends a student to a paid resource.
- **Code excerpts** at most 40 lines, pinned as `path@sha:lines` where `sha` is always the **book pin**: one commit on `main`, named in `docs/book/README.md`, chosen in the skeleton and moved at most once, in the consistency pass (R: M3). Each excerpt is followed by a line-by-line reading. Appendix B "Reading Haskell for this book" covers the syntax the excerpts use and is written with the skeleton, before chapter 1 (R: M1); Python excerpts need none.
- **Accuracy.** Every number in the book is traced to a committed file (note, CSV, spec): each chapter ends with a **sources table** (claim → file and line, or "derived: how") (R: M2). Nothing is rounded beyond the source or invented. Where the source's interpretation was later corrected (for example 250k vs 500k nodes per second), the book uses the corrected one and says so. Worked-example arithmetic is computed by `docs/book/tools/worked.py` (standard library only), so text and computation agree (R: M8).
- **Descriptive names in the text.** Project shorthand (`it08`, `A128`, E43, path B) appears only in source references and in the index of project terms, which maps each to the descriptive name the text uses (R: m1).
- **Notation table, glossary, index of project terms** (level 5, `it08`, node budget, gate, champion, cluster), and a **bibliography** of standard texts (for example Russell and Norvig; Goodfellow, Bengio and Courville; Bishop; Sutton and Barto; Silver et al. on AlphaZero; Efron and Tibshirani on the bootstrap; Elo and Bradley–Terry).
- **Figures** as Mermaid, ASCII, or SVG/PNG files in `docs/book/figures/` referenced as images. Not inline SVG: GitHub strips it (R: M4). Every figure has a caption and is referred to in the text. Mathematics uses `$…$` and `$$…$$`; boxes use GitHub alerts (`> [!NOTE]`, `> [!WARNING]`, `> [!TIP]`).
- **Two reviews per chapter** by fresh agents, summarised in the PR, findings fixed before merge (R: M8).
  1. **Cold read:** given only `docs/book/` (no repository, no web), role-playing the stated reader, it lists mechanically every term or symbol used before its definition, every derivation step it had to supply, every exercise it could not solve from the text.
  2. **Accuracy review:** given the repository, it re-traces the sources table, recomputes the worked examples and checks the derivations.
- **A book checker**, `.github/scripts/check-book.mjs` (plain Node, no dependencies), committed with the skeleton and run by the `docs` CI job (R: M1, M2). Per chapter: the template's sections in order; 8 000–14 000 words (one page ≈ 400 words; chapters 0 and 12 from 4 000); excerpts ≤ 40 lines with a valid pin to the book pin; links and anchors resolve; every exercise has a solution; every figure has a caption; a sources table exists. The book's gate is `node .github/scripts/check-docs.mjs && node .github/scripts/check-book.mjs`.
- **A concept map** in `STYLE.md`: every concept has exactly one home chapter; other chapters link to it and do not re-teach it (R: M9).
- **Nice to work with** (R: m4): reading paths in the README (machine learning 0 → 3 → 4 → 5 → 6 → 8; games and search 0 → 1 → 2 → 3 → 10; research method 0 → 3 → 9 → 11 → 12), reading time per chapter, numbered sections with stable anchors, a one-paragraph summary under each chapter's objectives.
- **Honest scope** (R: M7): the README's section "What this book does not cover" (convolutional and recurrent networks, unsupervised learning, policy networks, MCTS trained with a network, temporal-difference learning in practice) points to a standard text for each.

## Proposed outline (the backlog may regroup it)

0. **Preface and the game.** Who the book is for, how to read it, the rules of paper soccer, the project in one page, the running example.
1. **Games as search.** Game trees, minimax, alpha-beta, iterative deepening, transposition tables, node budgets and clocks. Case: the engine (`Search.hs`, `Bitboard.hs`), the 2026-11-30 tournament.
2. **Evaluation functions by hand.** Features, heuristics, phases, fitting the weights of a hand evaluation (`bot-tune fit`) as the bridge to chapter 4 (R: M7). Case: retreat, goal access, phase-aware bots (specs of 2026-11-28/29).
3. **Measuring strength.** Elo, Bradley–Terry, confidence intervals, the bootstrap and the clustered bootstrap, sample size, decision rules committed before results. Case: the tournament, E48's release rule. (E50 belongs to chapter 11; R: m5.)
4. **Supervised learning.** Logistic regression, log-loss, gradient descent, calibration, AUC, train/validation/test, cross-validation, overfitting and the bias–variance trade-off (R: M7). Case: the linear learned evaluation (spec 2026-12-01).
5. **Neural networks.** The perceptron to the MLP, activations, backpropagation, SGD and Adam, initialisation, regularisation. Case: the 19 → 64 → 1 MLP, its training (`learn/mlp.py`, `learn/train_mlp.py`), export and forward pass in Haskell (`Learned.hs`).
6. **Self-play and reinforcement learning.** Value targets from game results (Monte Carlo targets: the slice of RL the project used, stated as such), the generation loop, gating and champions, the compute budget; TD learning and AlphaZero-style search taught as theory, marked "not used in this project" (R: M7). Case: `learn/loop.py`, the RunPod runs, `it08`.
7. **Representations and features.** Feature design versus raw input. Case: the node matrix, move-distance features, m/n relative distance — what helped and what did not.
8. **Diagnosing a learned model.** Label noise, noise ceilings, Kendall's tau, playouts as ground truth, teacher and student, more data, extra targets. Case: step 0, move ranking, A-more, extra targets.
9. **Experimental design: where does the bot lose?** Causal questions, cause profiles, the trade-off between knowledge and search. Case: where-it08-loses.
10. **Search versus knowledge: speed is strength.** Profiling, benchmarks, identity checksums, behaviour-preserving optimisation, runtime and garbage collection. Case: E48 (2.05×, +60 Elo).
11. **Openings and the limits of measurement.** Ceilings, games that do not vary, clusters, power, "not proven". Case: E50-S01, S01b, S01c, S01d. No placeholder: the book describes the project as of the book pin; later research may be added by a separate change (R: M5; there is no E50-S05).
12. **Lessons on research method,** and the paths not taken (AlphaZero-style learning, path B).
- **Appendices:** A mathematics refresher, B reading Haskell (first version with the skeleton), C notation, D glossary and index of project terms, E running the code, F solutions, G bibliography.

## Resolved unknowns

| Question | Answer |
|----------|--------|
| Reader level | An undergraduate in computer science after a first course in calculus, linear algebra and probability, with no prior machine learning (owner, 2026-12-17). |
| The additional practice | All of it is kept, including exercises with solutions and the cold-read review (owner, 2026-12-17). |
| Length | 20–35 pages of Markdown per chapter, about 300–400 pages in all (owner, 2026-12-17); checked as 8 000–14 000 words per chapter (review #291). |
| Licence of the text | Default (review #291, owner may override): the repository's MIT licence; the alternative is CC BY 4.0 in `docs/book/LICENSE`. |
| Human pilot reader | Default (review #291, owner may override): none; the two agent reviews stand in. |
| Freeze | The book describes the project as of the book pin (review #291). |

## Open questions for the owner

None.

## Non-goals

- No change to the code, the models or the server. (The book checker and its CI step are documentation tooling, not product code.)
- No new experiments to fill a gap in the book. A gap is stated as such, or becomes a separate brief.
- No publication outside the repository in this work.

## Known limits

- The project's experiments are small (hundreds to a few thousand games); the book says so where it matters and does not present the results as general truths about ML.
- Code and data are pinned to the book pin; later changes to the code do not update the book.
- Many results cannot be rerun on a student's laptop (training rows not committed, hours of compute, some on a paid pod); the book says so in each "How this was produced" box.

## 📋 Phasing

1. The skeleton: `docs/book/README.md` (contents, chapter map, reading paths, what the book does not cover, the book pin), the style guide with the chapter template and concept map, notation, glossary seed, appendix B (reading Haskell), the book checker in CI, `docs/book/tools/worked.py`, the running example, chapter 0.
2. Chapters 1–3 (search, evaluation, measurement).
3. Chapters 4–6 (supervised learning, neural networks, self-play).
4. Chapters 7–9 (features, diagnosis, experimental design).
5. Chapters 10–12 (speed, openings, method).
6. Appendices, solutions, bibliography, a whole-book consistency pass (numbers, notation, cross-references; the pin moved at most once).

Phases run in order: each depends on the previous one, so a chapter uses only what earlier chapters taught (R: M9).

## Affected areas

- `docs/book/` (new); `.github/scripts/check-book.mjs` and one step in the `docs` job of `.github/workflows/ci.yml` (phase 1). Read-only sources: `.ai/specs/`, `.ai/specs/research/`, `docs/`, `src/`, `tune/`, `learn/`.
