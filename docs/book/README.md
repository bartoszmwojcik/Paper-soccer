# Learning machines that play: neural networks and machine learning, taught through one game

A textbook for students of machine learning. It teaches search, evaluation, measurement, supervised learning, neural networks, self-play and research method. Each topic is taught three times, from the general to the specific: first as an idea with an everyday analogy, then as mathematics, then as a real case from this repository, with the numbers the project measured and the code that produced them.

The game is **paper soccer**, a pencil-and-paper game for two. The project behind the book built a web app for it, a family of bots, a learned evaluation trained by self-play, and about twenty research notes, many of which ended in "no gain" or "not proven". The book uses all of it, the failures included.

**Who it is for.** An undergraduate in computer science who has taken a first course in calculus, linear algebra and probability, and has not studied machine learning. You do not need to know Haskell (the language of the engine): [Appendix B](appendix-b-reading-haskell.md) teaches the part the excerpts use. Python is used for training and is assumed readable.

**Book pin:** `84a9a61de218ad75102a6cde36436ae627f3ac10`

The project's history is kept in git, where a *commit* is a saved version of the whole repository, named by a hash like the one above, and `main` is the project's main line of history. The book describes the project as it was at this commit on `main` (2026-12-17). Every code excerpt and every data file the book cites is read at the pin; later changes to the code do not change the book. To see the repository as the book sees it, run `git checkout 84a9a61` (see [Appendix E](appendix-e-running-the-code.md#e2-the-repository-at-the-book-pin)).

## Contents

| | Chapter | In one line | Reading time |
|---|---|---|---|
| 0 | [Preface and the game](00-preface-and-the-game.md) | How to read the book, the rules of paper soccer, the project in one page, and the position that recurs through the book. | 45 min |
| 1 | [Games as search](01-games-as-search.md) | Game trees, minimax and alpha-beta, iterative deepening, transposition tables, node budgets and clocks; the engine's search. | about 1 h 30 min |
| 2 | [Evaluation functions by hand](02-evaluation-by-hand.md) | Features and heuristics, phases, and fitting the weights of a hand-written evaluation to game results. | about 1 h 30 min |
| 3 | [Measuring strength](03-measuring-strength.md) | Win rates, Elo and Bradley–Terry, confidence intervals, the bootstrap and the clustered bootstrap, sample size, rules committed before results. | about 1 h 30 min |
| 4 | [Supervised learning](04-supervised-learning.md) | Logistic regression, log-loss, gradient descent, calibration, train/validation/test, cross-validation, overfitting, bias and variance; the linear learned evaluation. | about 1 h 15 min |
| 5 | [Neural networks](05-neural-networks.md) | From the perceptron to the multilayer perceptron, backpropagation, SGD and Adam, initialisation, regularisation; the 19 → 64 → 1 network and its forward pass in Haskell. | about 1 h 15 min |
| 6 | [Self-play and reinforcement learning](06-self-play.md) | Value targets from game results, the generation loop, gates and champions, the compute budget; temporal-difference learning and AlphaZero as theory. | about 1 h 15 min |
| 7 | [Representations and features](07-representations.md) | Designed features against raw input: what the project tried and what helped. | about 1 h 15 min |
| 8 | [Diagnosing a learned model](08-diagnosing-a-model.md) | Label noise and noise ceilings, rank correlation, playouts as ground truth, more data, extra targets. | about 1 h 15 min |
| 9 | [Experimental design: where does the bot lose?](09-where-does-the-bot-lose.md) | Causal questions, profiles of causes, and the trade-off between knowledge and search. | about 1 h 15 min |
| 10 | [Search versus knowledge: speed is strength](10-speed-is-strength.md) | Profiling, benchmarks, identity checksums, optimisation that keeps behaviour, and what a faster search is worth in Elo. | about 1 h 30 min |
| 11 | [Openings and the limits of measurement](11-openings-and-limits.md) | Ceilings, games that do not vary, clusters, power, and the verdict "not proven". | about 1 h 15 min |
| 12 | [Lessons on research method](12-research-method.md) | What the project's method was, what its verdicts add up to, and the paths not taken. | about 1 h |

Chapters without a link are not written yet; they are added in order (the plan is in [`.ai/specs/briefs/2026-12-17-ml-textbook.md`](../../.ai/specs/briefs/2026-12-17-ml-textbook.md)).

### Appendices

| | Appendix | In one line |
|---|---|---|
| A | [Mathematics refresher](appendix-a-mathematics.md) | The calculus, linear algebra and probability the book uses, with pointers to where. |
| B | [Reading Haskell for this book](appendix-b-reading-haskell.md) | Enough Haskell to read every excerpt: types, functions, pattern matching, records, `where`, folds. |
| C | [Notation](appendix-c-notation.md) | Every symbol, where it is defined, and what it means. |
| D | [Glossary and index of project terms](appendix-d-glossary.md) | Machine-learning terms in one line each; the project's shorthand mapped to the names the text uses. |
| E | [Running the code](appendix-e-running-the-code.md) | Building the engine, running `bot-tune`, and the Python tools, on a laptop. |
| F | [Solutions](appendix-f-solutions.md) | An index of the solutions to the pen-and-paper and code exercises, one file per chapter in [`solutions/`](solutions/), and what each chapter's code exercises need. |
| G | [Bibliography](appendix-g-bibliography.md) | The standard texts and papers the chapters cite, by topic, with where each is cited. |

### A guide beside the book

[A guide through the book by its intuitions](guide-intuitions.md) collects every section's intuition, word for word and in order, joined by short connecting points where two do not follow by themselves, and ends with an assessment of how well the intuitions alone cover the book. It is generated by [`tools/intuition_guide.py`](tools/intuition_guide.py).

## How the chapters depend on each other

A solid arrow means "read this first"; a dashed arrow means "helpful, not required".

```mermaid
graph TD
  C0["0 Preface and the game"] --> C1["1 Games as search"]
  C1 --> C2["2 Evaluation by hand"]
  C0 --> C3["3 Measuring strength"]
  C1 -.-> C3
  C2 -.-> C3
  C2 -.-> C4["4 Supervised learning"]
  C3 --> C4
  C4 --> C5["5 Neural networks"]
  C2 --> C5
  C5 --> C6["6 Self-play"]
  C3 --> C6
  C2 --> C7["7 Representations"]
  C5 --> C7
  C6 --> C8["8 Diagnosing a model"]
  C7 -.-> C8
  C3 --> C9["9 Where does the bot lose?"]
  C6 -.-> C9
  C1 --> C10["10 Speed is strength"]
  C3 --> C10
  C3 --> C11["11 Openings and limits"]
  C1 --> C11
  C9 -.-> C11
  C9 --> C12["12 Research method"]
  C11 --> C12
```

## Reading paths

You do not have to read the book in order. Three paths through it:

- **Machine learning:** 0 → 3 → 4 → 5 → 6 → 8. Measurement first, then the learning chapters. [Chapter 2's section on fitting weights](02-evaluation-by-hand.md#26-fitting-the-weights-to-game-results) is a gentle bridge into chapter 4 if you have time.
- **Games and search:** 0 → 1 → 2 → 3 → 10. How a game engine thinks, how to tell whether it got stronger, and why speed is strength.
- **Research method:** 0 → 3 → 9 → 11 → 12. How the project asked questions, fixed its decision rules before it saw the data, and accepted the answer "not proven".

Every chapter starts with its prerequisites, learning objectives and a one-paragraph summary, and ends with key takeaways, exercises at up to three levels and a table of the sources of every number it states.

## How to use the book

- **Exercises** come at up to three levels, and are few: each one is there because it teaches something the text does not do for you: *check yourself* (the answer is right under the question, folded), *pen and paper*, and *with the code*. Solutions to the last two are in [`solutions/`](solutions/), indexed in [Appendix F](appendix-f-solutions.md). A code exercise needs only this repository at the book pin, a laptop CPU and at most ten minutes.
- **Boxes.** A *pitfall* box warns of a mistake the project made or nearly made. A *run it yourself* box gives a command you can run on a laptop in at most ten minutes. A *how this was produced* box says how a result was made (the command, the machine, the hours) and what of it is not in the repository: most self-play training data is not, and some runs used a rented cloud machine. No box asks you to rent one.
- **Numbers** in the text come from committed files in this repository. Each chapter ends with a sources table that names the file and line of every number. Every hand computation in the text is also computed by [`tools/worked.py`](tools/worked.py), so you can check the arithmetic.
- **Code excerpts** are at most 40 lines, quoted exactly from the file at the book pin, and followed by a line-by-line reading.

## What this book does not cover

The project is small, so the book teaches the slice of machine learning the project used, and teaches the rest of each topic as theory where it matters. These topics are not covered; each has a standard text ([Appendix G](appendix-g-bibliography.md) gives the full references):

| Topic | Why it is not here | Where to learn it |
|---|---|---|
| Convolutional and recurrent networks, attention and transformers | The project's network is a small fully connected one on designed features. | Goodfellow, Bengio and Courville, *Deep Learning* (2016), chapters 9–10; Bishop and Bishop, *Deep Learning: Foundations and Concepts* (2024). |
| Unsupervised learning (clustering, dimensionality reduction, generative models) | Every model in the project is trained on labelled data. | Bishop, *Pattern Recognition and Machine Learning* (2006), chapters 9 and 12. |
| Policy networks (a network that proposes moves) | The project learns only a value: how good a position is. | Sutton and Barto, *Reinforcement Learning: An Introduction* (2nd ed., 2018), chapter 13; Silver et al., "Mastering the game of Go without human knowledge" (2017). |
| Monte Carlo tree search guided by a network (AlphaZero) | The project's search is alpha-beta; AlphaZero is taught as theory in [chapter 6](06-self-play.md#69-alphazero-style-search-with-policy-and-value-networks-theory-not-used-in-this-project) and as a path not taken in [chapter 12](12-research-method.md#127-the-paths-not-taken). | Silver et al., "A general reinforcement learning algorithm that masters chess, shogi, and Go through self-play" (*Science*, 2018). |
| Temporal-difference learning in practice | The project trained on final game results (Monte Carlo targets); TD learning is taught as theory in [chapter 6](06-self-play.md#68-temporal-difference-learning-theory-not-used-in-this-project). | Sutton and Barto (2018), chapters 6–7; Tesauro, "Temporal difference learning and TD-Gammon" (1995). |
| Large-scale training (GPUs, distributed training) | The network has about 1 400 parameters ([chapter 5](05-neural-networks.md)) and trains on a CPU. | Goodfellow, Bengio and Courville (2016), chapter 12. |

## Licence

The book is part of this repository and is covered by its [MIT licence](../../LICENSE).

## For authors

The chapter template, the rules every chapter follows, the concept map (which chapter teaches what) and the names the text uses for the project's shorthand are in [`STYLE.md`](STYLE.md). The book's gate is:

```bash
node .github/scripts/check-docs.mjs && node .github/scripts/check-book.mjs && python3 docs/book/tools/worked.py --check
```
