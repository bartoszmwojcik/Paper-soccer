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

**Length:** 8 000–15 000 words outside code blocks (checked; about 20–37 pages at 400 words a page). Chapters 0 and 12 may be shorter, from 4 000.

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
- GitHub runs Markdown over maths before MathJax sees it. Inside plain `$…$` and `$$…$$` it eats backslash escapes (`\,` becomes a visible comma, `\{0, 1\}` loses its braces, a mid-line `\\` becomes `\`), reads `_…_` and `*…*` as emphasis, reads `<j` as an HTML tag, and pairs a `$` with the wrong partner when one span ends in a space (`$x = $ 0.5`) or touches a `-`, `(` or `*`. When a formula has any of these, write it as ``$`…`$`` inline or as a ` ```math ` block; both reach MathJax verbatim. `check-book.mjs` flags the escapes and `<`; for the rest, check the page on GitHub (or through `gh api markdown`).
- GitHub refuses some macros and prints "The following macros are not allowed" in the page instead of the formula. Write named functions as `\mathrm{Var}`, `\mathrm{median}`, never `\operatorname{…}`; do not define macros (`\newcommand`, `\def`). The checker flags these.

## 6. Project names and the descriptive names the text uses

**Bots have names; levels are seats** (review #295). A level is a seat in the app's menu, and different bots held a seat at different dates; a bot is a fixed program at a fixed setting. Two rules follow, and [chapter 0, section 0.4.1](00-preface-and-the-game.md#041-the-five-levels-of-the-app) states them to the reader with the table of the book's bots:

- Call a bot by its descriptive name from the table below, always the same one. Never use a level number as the name of a bot.
- "Level $N$" means only the bot in seat $N$ at the book pin (level 1 and 2: the progress alpha-beta bots; 3: the retreat bot; 4: the goal-access search; 5: the learned search). Never write "level $N$" for an earlier occupant of the seat, and never "was level 4, about to become level 5, level 4 today". If the history of a seat matters to the argument, say it once in words ("the Monte Carlo bot, which then sat in the app's third seat"); usually it does not matter, and the date and the seat belong in the sources.

**A case study is about the case, not the calendar** (review #295). Its four parts (the question, the method, the result, what it means) speak about the bots, the data and the method. Keep out of the running text: which bot held which seat on which day, the project's sequence of events, and corrections of its own documents ("the note says …, the code says otherwise"). The date and provenance go to the *How this was produced* box and the Sources table. A flaw the project found in its own measurement stays in the text only when it teaches a method, and then it is taught as the method (for example, games that share an opening are not independent, so resample openings), in the theory section where the method lives, with the project's numbers as its example.

The project's shorthand is opaque to a student. The text uses descriptive names; the shorthand appears only in source references, in commands, and in [Appendix D](appendix-d-glossary.md#index-of-project-terms), which maps each to its descriptive name. A bot id may be given once in parentheses where a chapter introduces it, so the reader can find it in a command or a table (for example "the goal-access search (`search-access`)").

| Shorthand | The name the text uses |
|---|---|
| E06, E43, … (epic ids), S01, … (story ids) | the work's subject: "the study of move ranking", "the speed programme" |
| D01 … D38 (owner's decisions) | the owner's decisions (decision D04, …) |
| R17 (with D23) | the success bar (named once, glossed as the specification's requirement) |
| S01, S01b, S01c, S01d of the opening programme (inside quotations) | the ceiling match, the confirmation run, the follow-up with three random moves, the last run |
| `ab2`, `ab4`, `ab:D` | the progress alpha-beta bots (levels 1, 2): alpha-beta at depth 2, at depth 4, at depth D |
| `ab-retreat4`, `ab-retreat:D` (its offline twin) | the retreat bot (level 3) |
| `search-access` | the goal-access search (level 4) |
| `search-learned-mlp` | the learned search (level 5; the released network inside the engine's search) |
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
| G3, `search-learned-g3` | the first linear learned evaluation (fitted once to 15 000 self-play games; not "the first linear model", not "learned bot 2") |
| `it00` (of the linear run) | the loop's first model (iteration 0) |
| block R1 | the self-play block of the first linear learned evaluation (15 000 games) |
| `bots.csv.gz` (`.ai/specs/research/2026-12-13-a-more/s02/`) | the committed bot-game positions (43 816 positions of 940 games among five hand-written bots, round 1 of the tournament of 2026-11-30) |
| `it24`, `search-learned` | the linear loop's last champion (`search-learned` is the search with it) |
| `it08` (of `mlp-a`) | the released network (the champion of iteration 8 of the from-scratch network run) |
| `mlp-a` (the run), variant (a) | the from-scratch network run |
| `itNN` (iteration NN's model of a run) | inside chapter 6's case studies only, as a short label introduced as "the champion of iteration NN"; elsewhere the descriptive names above |
| `mlp-a-strict` | the replay under the stricter gate |
| `mlp-a-gate` | the network's run with the stricter gate (from zero) |
| the stricter gate (#199) | the stricter gate (400 games at 54%, also against the two previous champions) |
| `mlp-b`, variant (b) | the network started from the linear weights |
| model A, A64; A128 | the refitted network (the released shape, 64 hidden units, refitted on the released network's window by the comparison's tool); the wider refitted network (128 hidden units) |
| A-more, `more3-22`, `more6-22`, `base` | the more-data fit (iterations 3–22 or 6–22), the base fit (the window alone) |
| `it06` (of `mlp-a`) | the playing champion (the network of iteration 6, which played the games of the window's later iterations and the playouts) |
| #205, "are early positions decided?" | the playout test |
| step 0 (#218), E39, search-score labels | step 0; search-score labels (a deeper search as the teacher) |
| E40–E42 | the bulk labelling and the student fits of the search-score programme (not run at the pin) |
| E43 (#226, #231, #232) | the move-ranking study |
| E44 (#227, #233, #234) | the more-data study (part 1: more self-play games; part 2: other bots' positions) |
| E45 (#228, #235, #236) | the extra-targets study |
| E46 | the ranking-target work (training on the search's chosen move; not started) |
| `BotFirst`, `RandomFirst`, `Random2` … `Random5` | the arms of a playout: the bot's own first move; a random first move that does not lose at once |
| "tau" of the playout note (the spread of true win rates) | the spread $\sigma_v$ (the book keeps $\tau$ for Kendall's tau) |
| λ of the extra-targets note | the weight $\omega$ of the extra losses (the book keeps $\lambda$ for L2 regularisation) |
| $k$ (in the research notes) | the searched move $k$ (the bot's move number in its game, from 0 after the four random opening moves) |
| `bot-tune score`, `bot-tune playouts` | (commands, named as such) |
| control match (`learn/runs/*/control*`) | the control match: a fixed panel of five bots, 60 games each |
| `L2`, `L4` (the loop's rules) | the gate, the stop rule |
| `bot-tune leafcost` | the leaf-cost measurement |
| node matrix study (#202, #204); `A`, `B`, `C`; `A64`, `A128`, `B64`, … | the offline comparison of 2026-12-11: A = the 15-feature network (64 or 128 hidden units), B = the node-matrix network with `k`, C = the node-matrix network with `k` and `d` |
| `linear`, `linear-A` | the linear model on the 15 features (fitted on the comparison's training games) |
| #206, `N`, `N64`, `N128`, `linear-N` | the move features (six: κ capped at 5, the distance in moves μ and r = μ/δ, per goal); their networks and linear model |
| `AN`, `AN128`, `linear-AN` | the 15 features plus the move features (21) |
| `NB` | the move features with the ball's place (eight: the six, `progress`, `centre`) |
| #209, `NQ`, `NQR`, `AQ` | the move features with q = μ/N_free and the ball's place (eight); the same with the reachable free points; the 15 plus κ₅, μ, q (21) |
| `search-moves:N`, `search-moves:N@FILE` | the bot with hand weights on the move features; the bot with the fitted linear model on them |
| `search-moveq:N`, `search-moveq:N@FILE` | the same two bots on the move features with q |
| `m`, `r`, `q`, `free_field`, `free_points` (data columns) | μ, μ/δ, μ/N_free, the free field points N_free, the reachable free points |
| δ (the margin in the notes of chapter 7's studies) | the margin Δ (a third of the calibration gap) |
| E48 | the speed programme |
| E49 | the later phase of behaviour-changing speed-ups and parallel search (parked) |
| class 1, class 2 (of the speed programme) | a behaviour-preserving change, a behaviour-changing change |
| the bench, `bot-tune bench` | the benchmark |
| `bench/corpus.csv` | the bench corpus (300 positions) |
| `bench/ref-*-250000.csv` | the reference results (identity references) |
| `l5match` | the referee (the program that played the release match) |
| measurement 1, measurement 1b (of `2026-12-14-where-it08-loses`) | the first and the second doubling measurement (level 5 at 75 000 nodes against 150 000 and 300 000; at 250 000 against 500 000 and 1 000 000); chapter 9 also says "measurement 1" and "measurement 1b", as the note does, because its rules refer to them by number |
| measurement 2b (of `2026-12-14-where-it08-loses`) | the study of where level 5 loses (the replays of its lost games from given points) |
| where-it08-loses note | the where-it-loses note (the study of where level 5 loses) |
| measurement 2 | the planned cause profile (measurement 2b is the run that was made: 250 000 against 500 000 nodes, 30 losses, 16 jittered replays per point) |
| cause point C, visibility point V | the cause point; the visibility point (defined, not measured) |
| `bot-tune from-positions` | the tool that replays lost games from their positions |
| `ab-retreat:4` as a probe (E47) | the retreat bot as a control (a probe opponent, reported apart from the Elo) |
| E50 | the opening programme |
| E50-S01 (`2026-12-15-opening-ceiling`) | the ceiling match (from the empty board) |
| E50-S01b (`2026-12-16-opening-confirmation`) | the confirmation run (two random moves) |
| E50-S01c (`2026-12-16-opening-random3`) | the follow-up with three random moves |
| E50-S01d (`2026-12-16-opening-clock4`) | the last run, at the server's budget (four seconds' worth for the first 10 moves) |
| `SEARCH+open:K:N1` (e.g. `search-learned-mlp:250000+open:10:1000000`) | the deep opening (N1 nodes for its own first K moves, then the base budget) |
| `--empty --random R` | random starts: R random complete moves from the empty board |
| N1–N8, T4–T8, V1–V5 (items of a specification) | not used in the text; sources only |
| `l5-new`, `l5-old` | the faster level 5, the old level 5 (the two builds of the release match) |
| battle test (E19, E22) | the acceptance test of a candidate bot against a fixed panel |
| `bot-tune fit` | the fit of the trap-aware weights |
| the gate (of the loop) | the acceptance match of a new generation |
| the gate (of the test suite) | the ordering test of the levels |
| node budget | node budget (define it: the number of positions the search may expand) |
| path A, path B | a learned evaluation inside alpha-beta (path A); an AlphaZero-style search (path B, not taken) |
| prodesk1 | the project's 4-core development machine |
| hp-g6 | a laptop in the owner's household (the machine that ran the opening matches) |
| pod, RunPod | a rented cloud machine |
| `cpu3c-16-32` | the 16-core CPU machine (rented) |
| block R0 … R5, A1, B1, A2, FT, G1 | blocks of time on the rented machine (named only in tables and the ledger) |
| `runpod-hours.csv` | the ledger of rented hours |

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
| Logistic regression, the sigmoid, log-loss (cross-entropy) as a negative log-likelihood (maximum likelihood itself: link back to chapter 3); separable data, where the maximum-likelihood estimate does not exist | 4 |
| Gradient descent and the learning rate; Newton's method and the line search (the project's linear trainer) | 4 |
| Feature scaling | 4 |
| Train, validation and test sets; cross-validation; leakage and grouped (by game) splits | 4 |
| Overfitting, the bias–variance trade-off, L2 regularisation | 4 |
| Calibration; AUC and the ROC curve | 4 |
| A piecewise model: one weight set per seal state | 4 |
| Perceptron, multilayer perceptron, activation functions (ReLU) | 5 |
| Backpropagation, the computational graph; the gradient check by finite differences | 5 |
| Stochastic and mini-batch gradient descent, Adam | 5 |
| Initialisation, early stopping, regularisation of networks | 5 |
| A residual design: a network added to a linear model, its output layer started at zero | 5 |
| Extrapolation outside the training inputs | 5 |
| Exporting a model and its forward pass in another language (folding the standardisation into the first layer); inference cost per search node | 5 |
| Floating-point determinism (the same data gives the same model) | 5 |
| Reinforcement learning: agent, environment, reward, value function; policy, return, discount factor; the Bellman equation and policy improvement (informally) | 6 |
| Monte Carlo value targets (training on final results) | 6 |
| Self-play, the generation loop, the acceptance gate (its power and false-promotion rate), the champion | 6 |
| Non-transitivity (beating the latest champion is not beating all) | 6 |
| Exploration through random openings | 6 |
| Compute budget of training | 6 |
| Temporal-difference learning, TD(λ) (theory, not used) | 6 |
| AlphaZero-style search with a policy and value network, PUCT (theory, not used) | 6 |
| Representation, feature design versus raw input; the best model on a representation and its floor; refinement | 7 |
| The node matrix (the handshake lemma as its check), move-distance features (the 0-1 breadth-first search), relative distance; a proxy feature (a hidden clock) | 7 |
| Symmetry and mirror images as a property of features; data augmentation and symmetrised predictions | 7 |
| The cost of a feature against the speed of the search | 7 |
| Calibrating an offline measure on a known difference, and a margin from it; off-policy data | 7 |
| Label noise and the noise ceiling; binary entropy and the Kullback–Leibler divergence (the log-loss as a noise floor plus a removable part); the law of total variance applied to labels; the split-half noise ceiling | 8 |
| Rank correlation: Kendall's tau; Pearson correlation (by contrast) | 8 |
| Playouts as ground truth; teacher and student (distillation) | 8 |
| Learning curves: does more data help?; the paired comparison of two models on the same test rows, with a bootstrap over games | 8 |
| Auxiliary (extra) training targets; multi-task learning, shared layers and conflicting gradients; the softmax and the cross-entropy for several classes | 8 |
| Move ranking as a diagnostic | 8 |
| Causal questions, potential outcomes, confounding and selection bias, ablation and factorial designs (main effects, interaction), intervention | 9 |
| The operating point of an experiment | 9 |
| Replaying from positions; jittered budgets as controlled variation | 9 |
| Cause profiles: where a bot loses (the gap, the variance of the win chance over 1 − p₀) | 9 |
| Knowledge versus search (knowledge priced in doublings; a control opponent of another style) | 9 |
| Profiling and benchmarks; total versus median rate; Amdahl's law | 10 |
| Identity checksums; optimisation that keeps behaviour; reference implementations kept for property tests | 10 |
| Runtime and garbage-collector settings (allocation area, parallel collector) | 10 |
| The value of speed in Elo (Elo per doubling of nodes) | 10 |
| Ceilings of an idea; measuring the best case first | 11 |
| Games that do not vary; random starts | 11 |
| Clusters of games and clustered intervals (in depth): the design effect, the intra-cluster correlation, the effective sample size; statistical power and the minimum detectable effect | 11 |
| The verdict "not proven"; the equivalence margin (as an idea) | 11 |
| Research method: questions, hypotheses and decision rules (total, unambiguous, fixed before the data); forks in the analysis; pre-registration and what a commit proves (hash chains, digests); negative results and the winner's curse; small-scale honesty (the conditions a result is about); reproducibility records (code pin, seeds, budgets, digests); fixed references against chains of comparisons; paths not taken; the owner–agent workflow and errors that survive review | 12 |

## 8. Exercises

Under `## Exercises`, up to three H3 subsections, from `### Check yourself`, `### Pen and paper`, `### With the code`, in that order. A chapter has at least one exercise; a level with no exercise is left out rather than kept empty. Each exercise starts a paragraph with `**Exercise N.k.**`, numbered from 1 through all the subsections.

**Every exercise must teach.** An exercise exists because it gives the student a skill or an insight that re-reading the chapter does not. A chapter with fewer, better exercises is the goal; there is no quota to fill. In particular:

- a question answered by quoting a sentence of the chapter is not an exercise;
- an exercise may not repeat a worked example with other numbers; turn it into a design, planning or critique task the chapter enables but does not perform;
- a code exercise asks for a prediction before the run, or an interpretation its output alone does not give, and its answer is not already printed in the text;
- the rules of the game are taught once, in chapter 0; exercises on the rules alone (tracing a bounce, counting points or passes) are not set, apart from the one in chapter 0;
- the maths an exercise needs is taught before it, in its chapter, an earlier one or Appendix A.

- **Check yourself:** a short question whose answer needs one inference the chapter does not state (an unseen case, a consequence the text does not draw, a contradiction to resolve). The answer follows at once, folded:

  ```markdown
  **Exercise 3.2.** A team checks its running match after every 50 games and stops as soon as the 95% interval excludes zero. …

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

When several chapters are written at once, each author edits only their chapter, its solutions file, its figures (`figures/NN-*`) and its examples module (`tools/examples/chNN.py`). Additions to the shared files (this guide's tables, the README, Appendices B, C and D) go into `tools/additions/NN.md` (a list of the rows to add, per file), which the editor folds in and deletes. Cross-references to chapters and appendices not yet written stay plain text; list them in `tools/additions/NN.md` with their targets, for the editor pass that links them.
