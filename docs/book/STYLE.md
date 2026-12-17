# How to write a chapter of this book

This guide is for the authors of the book (people or agents). A new author should be able to write a chapter from this file alone, with the repository open. The design behind it is the brief [`.ai/specs/briefs/2026-12-17-ml-textbook.md`](../../.ai/specs/briefs/2026-12-17-ml-textbook.md) and its review [`2026-12-17-ml-textbook-review.md`](../../.ai/specs/briefs/2026-12-17-ml-textbook-review.md). Chapter 0 ([`00-preface-and-the-game.md`](00-preface-and-the-game.md)) is the worked model of this template.

The mechanical rules below are checked by [`.github/scripts/check-book.mjs`](../../.github/scripts/check-book.mjs) in CI. The rest is checked by the two reviews (section 9).

## 1. The reader

An undergraduate in computer science after a first course in calculus, linear algebra and probability. No machine learning, no game programming, no Haskell. They are clever and patient but cannot ask you a question: everything they need is on the page or in an earlier chapter.

- Define every term and symbol before its first use, in this chapter or an earlier one (link to the earlier definition: [section 7](#7-the-concept-map) says where each concept lives).
- Show every step of a derivation that a student would have to stop and think about. "It is easy to see" is not allowed.
- Never rely on project knowledge. A student does not know what E43, `it08` or "the gate" means; see [section 6](#6-project-names-and-the-descriptive-names-the-text-uses).

## 2. The chapter template

A chapter is one file, `docs/book/NN-<slug>.md` (`NN` = 00–12). Its sections, in this order (the checker enforces the order and the exact H2 titles):

```text
# Chapter N. <Title>

**Prerequisites:** chapters …, and … (from the reader's courses).
**Reading time:** about … (plus exercises).

## Learning objectives
After this chapter you can … (4–8 bullets, each a verb a teacher could test).

## Summary
One paragraph: the chapter's argument in plain words.

## N.1 <first topic>
## N.2 <second topic>
…                      (numbered sections, as many as needed)

## Key takeaways
5–10 bullets.

## Exercises
### Check yourself      (at least 4; the answer folded right after each)
### Pen and paper       (at least 3; solutions in solutions/NN-<slug>.md)
### With the code       (at least 2; solutions in solutions/NN-<slug>.md)

## Sources
| Claim | Source |
```

**Inside the numbered sections**, each topic is taught in three layers, in this order. Use H3 headings for them, for example `### 3.2.1 Intuition`, `### 3.2.2 The mathematics`, `### 3.2.3 Case study: the tournament of 2026-11-30`:

1. **Intuition.** No formulas. An everyday analogy and a picture. A student who stops here should still have the idea right.
2. **Mathematics.** Definitions, formulas and derivations at the reader's level. Every formula is applied once, by hand, to the project's numbers (a *worked example*, section 4).
3. **Case study.** One piece of the project's work, rewritten so a student follows it: **the question** (what was asked and why), **the method** (how the answer was reached, step by step), **the result** (the real numbers) and **what it means** (and what it does not mean). Then the code that implements it, where the code is readable, as an excerpt with a line-by-line reading.

No section is theory only and no case appears without the theory it illustrates. Chapters 1–11 must have at least one heading containing "Case study" (checked).

**Length:** 8 000–14 000 words outside code blocks (checked; about 20–35 pages at 400 words a page). Chapters 0 and 12 may be shorter, from 4 000.

**Sections are numbered** (`## 3.2 The bootstrap`), and their anchors are GitHub's slugs (`#32-the-bootstrap`). Link to another chapter's section with its file and anchor: `[the bootstrap](03-measuring-strength.md#32-the-bootstrap)`. The checker checks that the anchor exists, so a renamed heading breaks the links that point to it, on purpose.

## 3. Voice and form

- Plain English, short sentences, British spelling as in the rest of the repository (behaviour, colour, optimise). Active voice. "We" is the author and the reader working together; "the project" is the people and agents who built it.
- One idea per paragraph. Lists for parallel items, tables for numbers.
- Say what a number means the first time it appears: "54% of the games, which is about +28 Elo".
- Do not round beyond the source, and do not invent. If the source gives 0.2415, write 0.2415.
- Where a result was later corrected, use the corrected one and say so (for example, the server's level 5 searches about 500 000 nodes per move, not the 250 000 an earlier note assumed: [`opening-clock4`](../../.ai/specs/research/2026-12-16-opening-clock4/README.md)).
- Present negative results as results: the hypothesis, the rule fixed in advance, the data, the verdict.
- Say where the project is small: hundreds to a few thousand games. Do not present its results as general truths about machine learning.

### Boxes

Use GitHub alerts. They render as coloured boxes on GitHub and as block quotes elsewhere.

```markdown
> [!WARNING]
> **Pitfall: peeking.** …

> [!NOTE]
> **Run it yourself.** …

> [!NOTE]
> **How this was produced.** …

> [!TIP]
> **Key idea.** …
```

- **Pitfall** (`WARNING`): a mistake the project made or nearly made, or a standard one (overfitting, leakage, peeking at results before writing the rule, deterministic games that do not vary, timed games compared across machines).
- **Run it yourself** (`NOTE`): only this repository at the book pin, a laptop CPU, at most 10 minutes, committed data. Give the exact command and what it prints (or a part of it).
- **How this was produced** (`NOTE`): the exact command, data, machine and hours, and what is *not* in the repository (most self-play training rows are not; some runs used a rented cloud machine). Never suggest the student rents one.

## 4. Numbers, worked examples and sources

**Every number has a source.** The chapter ends with `## Sources`, a table with one row per claim (or per group of claims from the same place):

```markdown
| Claim | Source |
|---|---|
| The released network won 59% of the timed match | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:90` |
| An Elo difference of +28 for a 54% score | derived: `worked.py` example 3.1 |
```

- The second column holds one or more backticked repository paths, each optionally with `:L` or `:L-M` (lines at the book pin), or starts with `derived:` and says how.
- The checker requires the table and checks that every path and line range exists at the book pin. The accuracy review (section 9) re-traces every row.
- Read sources **at the book pin** (`git show 84a9a61:<path>`), not the working tree, when they differ.

**Worked examples.** Every formula is applied once by hand to project data, with every step shown. The arithmetic is also done by [`tools/worked.py`](tools/worked.py), so the text and the computation agree:

- Put the chapter's examples in `tools/examples/chNN.py` (one module per chapter; see `worked.py`'s docstring and `tools/examples/ch00.py`). Use ids `N.k` in the order they appear.
- Write each result in the text exactly as the example prints it. `python3 docs/book/tools/worked.py --check` fails when a printed value does not occur in the chapter.
- In the text, name the example: "(`worked.py` example 3.1)".

## 5. Code excerpts and figures

**Excerpts** are quoted from the repository at the book pin, at most 40 lines. The line before the block is the pin line:

````markdown
Excerpt: `src/PaperSoccer/Board.hs@84a9a61:142-143`

```haskell
centre :: Size -> Point
centre s = (sizeWidth s `div` 2, sizeLength s `div` 2)
```
````

- The checker compares the block with those lines at the pin (common indentation may be removed). Do not edit, shorten or comment an excerpt; quote a shorter range, or two excerpts.
- Every excerpt is followed by a **line-by-line reading**: a numbered list or a table that says what each line (or each group of lines) does, in plain words, and links to [Appendix B](appendix-b-reading-haskell.md) for syntax the first time it appears.
- A Haskell or Python block that is not from the repository (a sketch, a simplified version) must be preceded by a line containing `(illustration)`, and says so in the text. Prefer real code.
- Other blocks (`text`, `bash`, `csv`, `console`) are not checked as excerpts; use them for commands, output and data.
- When an excerpt uses Haskell syntax that Appendix B does not yet explain, add it to Appendix B (in the same change).

**Figures** are Mermaid diagrams, ASCII drawings in a `text` block, or SVG/PNG files in `docs/book/figures/` (named `NN-<slug>.svg`) shown with `![alt text](figures/NN-name.svg)` on a line of its own. **Never inline `<svg>`**: GitHub strips it.

- Every figure (image line or ```` ```mermaid ```` block) is followed by a caption line, `*Figure N.k.* <caption>`, numbered from 1 in each chapter, and the text refers to it ("Figure 3.2 shows …") outside the caption. Checked.
- ASCII drawings are not counted as figures by the checker; caption them the same way if the text refers to them, or treat them as part of the text.
- Board positions are drawn with [`tools/board.py`](tools/board.py) from a committed game file; the command that made each figure goes in the figure's caption or in a "How this was produced" box.

**Mathematics** uses `$…$` inline and `$$…$$` on its own lines (GitHub renders both with MathJax). Known traps:

- Inside `$…$`, an underscore next to another underscore or an asterisk can be read as Markdown emphasis. Prefer `$$…$$` blocks for anything with several subscripts, or write `\_`.
- A `$` in running text (a price) must be written `\$`, or it may open maths.
- Do not put maths inside a table cell when it has a `|`; write `\vert`.
- Put a blank line before and after `$$…$$` blocks.

## 6. Project names and the descriptive names the text uses

The project's shorthand is opaque to a student. The text uses descriptive names; the shorthand appears only in source references, in commands, and in [Appendix D](appendix-d-glossary.md#index-of-project-terms), which maps each to its descriptive name. A bot id may be given once in parentheses where a chapter introduces it, so the reader can find it in a command or a table (for example "the goal-access search (`search-access`)").

| Shorthand | The name the text uses |
|---|---|
| E06, E43, … (epic ids), S01, … (story ids) | the work's subject: "the study of move ranking", "the speed programme" |
| `ab2`, `ab4` | level 1, level 2: alpha-beta at depth 2, at depth 4 |
| `ab-retreat4`, `ab-retreat:D` (its offline twin) | level 3: the retreat bot |
| `search-access` | level 4: the goal-access search |
| `search-learned-mlp` | level 5: the learned search (the released network inside the engine's search) |
| `strong` | the trap-aware search |
| `search:N` | the trap-aware search at N nodes (`strong` is `search:200000`) |
| `search-hand:N` | the trap-aware search with the hand-picked weights |
| `search-old:N` | the search with the progress evaluation |
| `evaluate` | the progress evaluation (the simplest static score) |
| `ab:D` | alpha-beta at depth D with the progress evaluation |
| `ab-guard:4` (`zero-g`) | the guard-only bot (alpha-beta at depth 4 with no evaluation, only the guard; the anchor of the tournament of 2026-11-30) |
| `ab-trap:4` (`trap-g`) | the trap-aware alpha-beta bot |
| `ab-phase:4` (candidate A) | the phase-aware alpha-beta bot |
| `ab-retreat-safe:D` (candidate B) | candidate B (retreat with a stuck-trap filter; rejected) |
| `ab-access:4` (candidate C) | the goal-access alpha-beta bot (candidate C of the battle test) |
| `mcts` | the Monte Carlo tree search bot (short: the Monte Carlo bot) |
| `master` | the search with the endgame solver |
| G3, `search-learned-g3` | the first linear learned evaluation (fitted once to 15 000 self-play games) |
| `it24`, `search-learned` | the linear loop's last champion (`search-learned` is the search with it) |
| `it08`, `mlp-a` | the released network (the eighth-generation champion of the from-scratch network run) |
| `mlp-b` | the network started from the linear weights |
| `l5-new`, `l5-old` | the faster level 5, the old level 5 (the two builds of the release match) |
| battle test (E19, E22) | the acceptance test of a candidate bot against a fixed panel |
| `bot-tune fit` | the fit of the trap-aware weights |
| the gate (of the loop) | the acceptance match of a new generation |
| the gate (of the test suite) | the ordering test of the levels |
| node budget | node budget (define it: the number of positions the search may expand) |
| path B | (define where used) |
| prodesk1 | the project's 4-core development machine |
| pod, RunPod | a rented cloud machine |

Add a row here (and in Appendix D) when a chapter needs a new name; keep one name per thing across the book.

## 7. The concept map

Every concept has exactly **one home chapter**, which teaches it in full. Other chapters link to the home section and do not teach it again: at most one sentence of reminder plus the link. If you need a concept whose home is a later chapter, give the one-sentence version and link forward ("chapter 6 explains why"). If a concept you need is not listed, add it to the chapter where it is first needed, in this table, in the same change.

| Concept | Home |
|---|---|
| Paper soccer: board, pass, move (turn), bounce, goal, own goal, stuck | 0 |
| Position, side to move, complete move vs pass, game record | 0 |
| The running example (the blunder position) | 0 |
| Determinism and seeds (a seeded run gives the same result) | 0 |
| Game tree, branching factor, depth, leaf, ply | 1 |
| Minimax and negamax; mate scores (faster wins) | 1 |
| Horizon and the horizon effect | 1 |
| Leaf parity (the side to move at the leaves alternates with the depth) | 1 |
| Alpha-beta pruning, move ordering, killer moves; a beam (cutting moves by a static score) versus pruning | 1 |
| Iterative deepening, principal-variation search, late-move reductions | 1 |
| Transposition table and Zobrist hashing | 1 |
| Node budget versus clock; nodes per second | 1 |
| Threat check at the leaves, root trap filter, quiescence (as the idea behind them) | 1 |
| Monte Carlo tree search and UCT; the multi-armed bandit and UCB1 | 1 |
| Endgame solver (proof search) | 1 |
| Bitboards (sets of points as machine words) | 1 |
| Evaluation function, feature, linear evaluation, weights | 2 |
| Heuristics: progress, retreat, phase-aware evaluation, the no-concede guard | 2 |
| Sealed goal, goal access, edge-disjoint paths, edge cuts and Menger's theorem, max flow (augmenting paths, the residual graph) | 2 |
| Zero-sum scores; only the order of scores matters to minimax (monotone transformations) | 2 |
| Fitting hand weights to game results (Texel-style: logistic of the score, squared error, coordinate descent) | 2 |
| Win rate, binomial standard error | 3 |
| Elo, expected score, Bradley–Terry model; maximum likelihood (first derived here, for Bradley–Terry); minorization–maximization | 3 |
| Confidence interval; the percentile bootstrap; the clustered bootstrap | 3 |
| Sample size and the resolution of a match (about ±35 Elo for 400 games); the delta method | 3 |
| Round robin, tournament, paired openings with colours swapped | 3 |
| Decision rule committed before the results; multiple comparisons and false positives | 3 |
| χ² check of a model's fit to a win matrix | 3 |
| Supervised learning: data, labels, model, loss | 4 |
| Logistic regression, the sigmoid, log-loss (cross-entropy) as a negative log-likelihood (maximum likelihood itself: link back to chapter 3) | 4 |
| Gradient descent and the learning rate | 4 |
| Feature scaling | 4 |
| Train, validation and test sets; cross-validation | 4 |
| Overfitting, the bias–variance trade-off, L2 regularisation | 4 |
| Calibration; AUC | 4 |
| A piecewise model: one weight set per seal state | 4 |
| Perceptron, multilayer perceptron, activation functions (ReLU) | 5 |
| Backpropagation, the computational graph | 5 |
| Stochastic and mini-batch gradient descent, Adam | 5 |
| Initialisation, early stopping, regularisation of networks | 5 |
| Exporting a model and its forward pass in another language; inference cost per search node | 5 |
| Floating-point determinism (the same data gives the same model) | 5 |
| Reinforcement learning: agent, environment, reward, value function | 6 |
| Monte Carlo value targets (training on final results) | 6 |
| Self-play, the generation loop, the acceptance gate, the champion | 6 |
| Non-transitivity (beating the latest champion is not beating all) | 6 |
| Exploration through random openings | 6 |
| Compute budget of training | 6 |
| Temporal-difference learning (theory, not used) | 6 |
| AlphaZero-style search with a policy and value network (theory, not used) | 6 |
| Representation, feature design versus raw input | 7 |
| The node matrix, move-distance features, relative distance | 7 |
| Symmetry and mirror images as a property of features | 7 |
| The cost of a feature against the speed of the search | 7 |
| Label noise and the noise ceiling | 8 |
| Rank correlation: Kendall's tau | 8 |
| Playouts as ground truth; teacher and student (distillation) | 8 |
| Learning curves: does more data help? | 8 |
| Auxiliary (extra) training targets | 8 |
| Move ranking as a diagnostic | 8 |
| Causal questions, confounding, ablation, intervention | 9 |
| Replaying from positions; jittered budgets as controlled variation | 9 |
| Cause profiles: where a bot loses | 9 |
| Knowledge versus search | 9 |
| Profiling and benchmarks | 10 |
| Identity checksums; optimisation that keeps behaviour | 10 |
| Runtime and garbage-collector settings | 10 |
| The value of speed in Elo | 10 |
| Ceilings of an idea; measuring the best case first | 11 |
| Games that do not vary; random starts | 11 |
| Clusters of games and clustered intervals (in depth); statistical power | 11 |
| The verdict "not proven" | 11 |
| Research method: hypotheses, pre-registration, negative results, paths not taken | 12 |

## 8. Exercises

Under `## Exercises`, three H3 subsections, exactly `### Check yourself`, `### Pen and paper`, `### With the code`, with at least 4, 3 and 2 exercises. Each exercise starts a paragraph with `**Exercise N.k.**`, numbered from 1 through all three subsections.

- **Check yourself:** a short question about the text. The answer follows at once, folded:

  ```markdown
  **Exercise 3.1.** Why does a 400-game match not resolve a 20 Elo difference?

  <details><summary>Answer</summary>

  Because …

  </details>
  ```

- **Pen and paper:** a derivation or a computation on the project's numbers. The full solution goes in `docs/book/solutions/NN-<slug>.md` under a heading `## Exercise N.k`.
- **With the code:** something to run, read or change in the repository, on a laptop CPU in at most 10 minutes with committed data only (a `bot-tune` command with a few seeds, a Python script on a committed CSV or model, a test). State the command. Solution in the solutions file, with what the command prints.

Every exercise must be solvable from the text and the earlier chapters.

## 9. How a chapter is reviewed

Before a chapter is merged it gets two reviews by fresh agents (or people), each summarised in the change's description, and every finding is fixed or answered in the text:

1. **Cold read.** The reviewer is given only `docs/book/` (no repository, no web) and role-plays the reader of section 1. It lists, mechanically: every term or symbol used before it is defined (in this chapter or an earlier one); every derivation step it had to supply itself; every exercise it could not solve from the text.
2. **Accuracy review.** The reviewer has the repository. It re-traces every row of the sources table at the book pin, recomputes every worked example (`worked.py`), and checks every derivation and every excerpt's reading.

## 10. The gate

```bash
node .github/scripts/check-docs.mjs     # links, conflict markers (whole repository)
node .github/scripts/check-book.mjs     # the rules above
python3 docs/book/tools/worked.py --check
```

All three run in the `docs` CI job.

## 11. Shared files

When several chapters are written at once, each author edits only their chapter, its solutions file, its figures (`figures/NN-*`) and its examples module (`tools/examples/chNN.py`). Additions to the shared files (this guide's tables, the README, Appendices B, C and D) go into `tools/additions/NN.md` (a list of the rows to add, per file), which the editor folds in and deletes.
