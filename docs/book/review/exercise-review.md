# Exercise review: chapters 0–12 (E51, PR #293)

**Scope.** Every exercise in chapters 0–12 (171: 71 *check yourself*, 59 *pen and paper*, 41 *with the code*) and its solution, at the book's state of commit `08fcc9b`. This is a review only. The book is unchanged; this file says what to change and how.

**Verdict: changes.** 95 of the 171 exercises should be cut, 53 rewritten and 23 kept as they are. Nine new exercises are proposed. After the change the book has **85 exercises instead of 171**, and every one asks for a step the text does not already take.

## 1. Method and the owner's criteria

Each exercise was judged against the four criteria of the brief:

1. **Too simple.** Game mechanics (rules, counting points or passes, tracing a bounce, "which goal does the bot attack") are cut, with one exception kept book-wide.
2. **Related to the chapter's subject.** Project trivia, recall of a number from the text, and "run this and report" with no reasoning step do not count.
3. **Maths taught before.** The maths an exercise needs must be taught in its chapter, an earlier one or Appendix A. Every table row cites where, or names what is missing.
4. **Teaches something.** The exercise needs a skill or insight that re-reading the paragraph does not give. If the solution is pure lookup or one line of arithmetic, the exercise is too simple.

Each chapter's full text and its solutions file were read. The reviewing was split by chapter group (0–2, 3–5, 6–8, 9–10, 11–12) under one shared rubric. The lead reviewer then reconciled the groups: removed duplicates across chapters, picked the single mechanics exercise, and checked a sample of verdicts against the text. Examples of the checks:

- 1.2 is answered verbatim at `01-games-as-search.md:257`.
- 0.3 is answered verbatim at `00-preface-and-the-game.md:159`.
- 11.6's answer contradicts `11-openings-and-limits.md:544`.
- 12.11's solution misreads the structure of `starts.csv`.

New numbers in the rewrites were recomputed by the reviewers; a few still need checking (§6).

### Decisions the lead reviewer took

- **The one mechanics exercise kept: 0.6, rewritten.** It keeps part (a), listing the passes from the centre and from (4, 4) after `N`, which the prose of chapter 0 cites twice for the "7 after the first pass" fact. It adds part (b), "what is the earliest pass that can bounce, and why", which needs a short proof rather than a lookup. Every other mechanics exercise or sub-part is cut: 0.1, 0.2, 0.4, 0.7, 0.8, 0.9, 0.10, 2.2, half of 5.8, 7.7(a), 7.9(b) and 11.8.
- **Check-yourself questions.** Most of them (≈ 60 of 71) are recall: the folded answer is a sentence of the chapter, often word for word. Under criterion 4 they go. A check-yourself question survives only when it forces an inference the text does not state. Seven old ones survive: 4.2 as it is, and 3.3, 6.5, 7.1, 7.3, 8.3, 9.2 and 11.6 rewritten. 1.13 is rewritten into one. There are also seven new ones.
- **Two proposed new exercises were not adopted.**
  - The chapter-0 "distinct games in a seeded match" question duplicates the rewritten 11.10(b) and 11.12. It would also need probability before chapter 3 teaches it.
  - The chapter-12 "looking twice" question duplicates the new 3.x on peeking and the fork in the rewritten 12.13.

  Their texts are kept in the chapter sections below, marked *not adopted*, in case the owner wants them.
- **No MOVE verdicts.** Two near-duplicates are resolved by cutting one of each pair:
  - 9.5 and 10.8 make the same point about the shared anchor. 9.5 is cut and 10.8 is rewritten to carry it quantitatively.
  - 2.13's idea (the variance of fitted weights with little data) could go to chapter 4, but chapter 4 already has 4.13 on the same ground.

## 2. Summary of verdicts

| Ch. | Subject | Exercises now | KEEP | CUT | REWRITE | MOVE | NEW | After (CY / PP / code) |
|---|---|---|---|---|---|---|---|---|
| 0 | the game | 10 | 0 | 9 | 1 | 0 | 0 | **1** (0 / 1 / 0) |
| 1 | search | 13 | 2 | 7 | 4 | 0 | 1 | **7** (2 / 4 / 1) |
| 2 | hand evaluation | 13 | 2 | 8 | 3 | 0 | 1 | **6** (1 / 3 / 2) |
| 3 | measuring strength | 15 | 2 | 7 | 6 | 0 | 1 | **9** (2 / 4 / 3) |
| 4 | supervised learning | 14 | 5 | 5 | 4 | 0 | 0 | **9** (1 / 4 / 4) |
| 5 | neural networks | 13 | 2 | 7 | 4 | 0 | 1 | **7** (1 / 3 / 3) |
| 6 | self-play | 13 | 1 | 8 | 4 | 0 | 0 | **5** (1 / 3 / 1) |
| 7 | representations | 14 | 0 | 9 | 5 | 0 | 1 | **6** (2 / 3 / 1) |
| 8 | diagnosing a model | 12 | 3 | 5 | 4 | 0 | 0 | **7** (1 / 4 / 2) |
| 9 | experimental design | 13 | 2 | 7 | 4 | 0 | 2 | **8** (2 / 4 / 2) |
| 10 | speed vs knowledge | 14 | 1 | 8 | 5 | 0 | 1 | **7** (1 / 3 / 3) |
| 11 | openings, limits | 14 | 1 | 8 | 5 | 0 | 1 | **7** (1 / 4 / 2) |
| 12 | research method | 13 | 2 | 7 | 4 | 0 | 0 | **6** (0 / 4 / 2) |
| **All** | | **171** | **23** | **95** | **53** | **0** | **9** | **85** (15 / 45 / 26) |

By criterion, almost every cut is criterion 4 (recall, or a repeat of a worked example with other numbers), often together with 1 (mechanics) or 2 (trivia, "run and report").

### The five most important changes

1. **Remove the recall check-yourself questions (≈ 60) and redefine the level** (STYLE §8). A check-yourself question must force a small inference, for example:
   - an unseen case;
   - a consequence the text does not draw;
   - a contradiction to resolve.

   The answer must not be quotable from the chapter. Examples that meet this bar: new 1.x (does a transposition-table bound settle the node for this window?), new 3.x (peeking eight times: 1 − 0.975⁸ ≈ 0.18), new 5.x (sigmoid units started at zero stay identical), rewritten 6.5 (when does the stop rule halt a loop that is still improving?).
2. **Chapter 0 drops to one exercise, the kept mechanics one (0.6 rewritten).** All other rules, counting and "draw the game" exercises go (criterion 1). The game is taught once, in the text.
3. **Rewrite "repeat the worked example with other numbers" into design problems.** Many pen-and-paper exercises copied a worked example. The rewrites turn them into planning, design or critique tasks the chapter enables but never performs:
   - 6.7: design a gate for 5% false promotion and 80% power, which comes to ≈ 617 games;
   - 11.9: plan a run that could settle +20 Elo; with two random moves no design passes 35% power;
   - 12.9: quantify the winner's curse at the 55% gate, which gives ≈ +53 Elo per promotion of an equal candidate;
   - 10.8: the covariance of two ratings against one anchor;
   - 9.y: price knowledge in doublings of search;
   - 1.7: alpha-beta's best case on the running example's real, uneven tree.
4. **Turn "run and report" code exercises into predict-then-run.** Cut the ones whose output is printed in the text: 1.11, 2.13, 3.13, 6.11, 6.13, 7.13, 7.14, 8.11, 9.13, 10.12, 11.13 and 12.11. For example:
   - 9.11 simulates 0.5 s and 2 s clocks from committed logs, so operating points visibly move;
   - 12.12 and 12.13 are re-aimed at the confirmation run, where the answer is not in the text and the two intervals give different verdicts.
5. **Fix the maths gaps and the two wrong answers the review found** (§5). Without these fixes some exercises are not solvable from the book, or teach something false:
   - the law of total variance is missing from Appendix A;
   - the rank-sum AUC formula is not taught;
   - the 1.8 solution uses the geometric mean without teaching it;
   - 11.6's folded answer contradicts the chapter;
   - 12.11's solution is wrong.

## 3. Rule changes: `check-book.mjs` and STYLE §8

The cuts break the current gate. `.github/scripts/check-book.mjs:55` has `MIN_EXERCISES = { "Check yourself": 4, "Pen and paper": 3, "With the code": 2 }`, and STYLE §8 (line 335) says the same. After the review **no chapter has 4 check-yourself questions**. Chapters 0 and 12 have none, and chapters 0, 1, 6 and 7 have fewer than 2 code exercises.

Proposed change, to be made together (AGENTS.md: change the docs' rules and the checker together):

- **`check-book.mjs`**:
  - Replace the per-level minimums with "at least one exercise per chapter".
  - Let a level's H3 be **omitted when it would be empty**. The H3s that are present must still be among `Check yourself`, `Pen and paper`, `With the code`, in that order.
  - Keep the rest as it is: contiguous numbering N.1, N.2, …; a `<details>` answer after every check-yourself question; a `## Exercise N.k` heading in the solutions file for every other exercise.
- **STYLE.md §8**:
  - Line 335: state the new minimum ("at least one exercise; a level may be absent").
  - Replace "a short question about the text" with: "a short question whose answer needs one inference the chapter does not state. A question answered by quoting a sentence of the chapter is not an exercise."
  - Add one rule for all levels: an exercise may not repeat a worked example with other numbers, and a code exercise must ask for a prediction or an interpretation that its output alone does not give.
  - The format example at STYLE.md:340 uses "Exercise 3.1", which is cut. Replace it with a surviving question, e.g. the new 3.x.
- **README.md** ("exercises at three levels") and **Appendix F §F.1**: "at up to three levels".

## 4. Renumbering map (old → new)

`check-book.mjs` requires exercises numbered from 1 without gaps, so every surviving exercise is renumbered. Within each level the old order is kept, and new exercises go at the end of their level. "r" means rewritten; "new" refers to the proposal in that chapter's section below.

| Ch. | Check yourself | Pen and paper | With the code |
|---|---|---|---|
| 0 | — | 0.6r→0.1 | — |
| 1 | 1.13r→1.1, new→1.2 | 1.6→1.3, 1.7r→1.4, 1.8r→1.5, 1.9r→1.6 | 1.12→1.7 |
| 2 | new→2.1 | 2.7r→2.2, 2.8r→2.3, 2.9→2.4 | 2.11→2.5, 2.12r→2.6 |
| 3 | 3.3r→3.1, new→3.2 | 3.8→3.3, 3.9r→3.4, 3.10r→3.5, 3.11r→3.6 | 3.12r→3.7, 3.14→3.8, 3.15r→3.9 |
| 4 | 4.2→4.1 | 4.6r→4.2, 4.8r→4.3, 4.9→4.4, 4.10r→4.5 | 4.11→4.6, 4.12r→4.7, 4.13→4.8, 4.14→4.9 |
| 5 | new→5.1 | 5.7r→5.2, 5.8r→5.3, 5.10→5.4 | 5.11→5.5, 5.12r→5.6, 5.13r→5.7 |
| 6 | 6.5r→6.1 | 6.7r→6.2, 6.8r→6.3, 6.9r→6.4 | 6.12→6.5 |
| 7 | 7.1r→7.1, 7.3r→7.2 | 7.7r→7.3, 7.10r→7.4, new→7.5 | 7.12r→7.6 |
| 8 | 8.3r→8.1 | 8.6r→8.2, 8.7→8.3, 8.8r→8.4, 8.9→8.5 | 8.10r→8.6, 8.12→8.7 |
| 9 | 9.2r→9.1, new 9.x→9.2 | 9.7r→9.3, 9.8→9.4, 9.9→9.5, new 9.y→9.6 | 9.11r→9.7, 9.12r→9.8 |
| 10 | new→10.1 | 10.6r→10.2, 10.8r→10.3, 10.9→10.4 | 10.11r→10.5, 10.13r→10.6, 10.14r→10.7 |
| 11 | 11.6r→11.1 | 11.7r→11.2, 11.9r→11.3, 11.10r→11.4, new→11.5 | 11.12r→11.6, 11.14→11.7 |
| 12 | — | 12.7r→12.1, 12.8→12.2, 12.9r→12.3, 12.10→12.4 | 12.12r→12.5, 12.13r→12.6 |

The solutions files change in the same way: delete the `## Exercise N.k` sections of the cut exercises, rewrite the sections of the rewritten ones, and renumber the headings. Their anchors change, for example `#exercise-510` becomes `#exercise-54`. Sections that are not exercises stay, because the chapter text links to them by anchor:

- solutions/01: "Proof: what alpha-beta returns", "How the running example's numbers were produced";
- solutions/03: "Derivations referred to from the chapter";
- solutions/05: "Proof: a threshold on one weighted sum";
- solutions/07: "Proof: the 0-1 search and the lower bound".

## 5. Errors and maths gaps found (fix regardless of the cuts)

| Where | Finding | Fix |
|---|---|---|
| `11-openings-and-limits.md:807` (answer to 11.6) | Says separate clusters "would make the interval too narrow". The note's own sensitivity check (`:544`) found the opposite in this sample: −16 … +104 against −2 … +86. | Rewritten 11.6 turns the tension into the question. The cluster-robust variance changes by 2·e_a·e_b, and the claim holds only in expectation. |
| `solutions/12-research-method.md:70` (12.11) | Says shifting `--first` changes "every line's seed number". `starts.csv` is keyed by seed (`seed,moves,cluster`), so 199 rows are identical. | 12.11 is cut. If it is kept, correct the sentence. |
| `solutions/01` (1.6 part 3) | "prove that $a$ is worth at least 2": should be $m_1$. | Typo. |
| 8.1.2 (`08-diagnosing-a-model.md:52`) | Uses the law of total variance "from your probability course". It is not in Appendix A. | Add it to A.8 (one line plus a proof sketch), with "Used in: 8.1.2". |
| 4.12 solution | Computes the AUC by the rank-sum formula $(R_1 - n_1(n_1+1)/2)/(n_1 n_0)$, which the book only names ("Mann–Whitney"). | Rewritten 4.12 gives the formula with its one-line justification. |
| 1.8(3) solution | Uses the mean $1/q$ of a geometric distribution, which no chapter or appendix teaches (A.9 has Bernoulli and binomial only). | Rewritten 1.8(c) uses linearity of expectation (A.8). |
| 3.9 solution | Exact binomial tails (0.0867, 0.0083) need 13–14-term sums that are done silently by machine. | Rewritten 3.9 uses the normal approximation with continuity correction (A.10). |
| 5.8 solution | Its numbers (0.11 after 100 steps, 10⁻⁹⁹ after 5 000) come from an unshown simulation. | Rewritten 5.8 allows a few lines of Python. |
| 5.9 solution | Uses diagonal matrices and "right-multiplying by D⁻¹ scales columns", which A.6 lacks. | 5.9 is cut. |
| 10.9 solution | Uses 1/(±0) = ±∞, which the book does not teach. | Add one sentence to 10.4.2, or mark it as an aside. |
| 9.8 solution | Quotes an exact binomial tail of 0.024 that a reader cannot check by hand. | Mark it "(by computer)". |
| 11.8 solution | Mentions Burnside's lemma, which is not taught. | 11.8 is cut. |
| 9.10 solution | Leans on chapter 11's design effect (11.3.2), which comes later. | 9.10 is cut. |

## 6. Knock-on files an implementer must update

Line numbers are at `08fcc9b`.

- **Chapter prose that cites exercises by number.** Each citation follows the map in §4, or is removed where the exercise is cut.
  - Chapter 0
    - `00-preface-and-the-game.md:141`, `:385` (0.6 becomes 0.1)
    - `:89` (alludes to the counting exercise 0.7; reword)
    - `:4` (exercise time)
  - Chapter 1: `01-games-as-search.md:1085` (sources row "exercise 1.11": drop)
  - Chapter 2: `02-evaluation-by-hand.md:583` (2.9 becomes 2.4)
  - Chapter 3: `03-measuring-strength.md:553` (3.15 becomes 3.9)
  - Chapter 4
    - `04-supervised-learning.md:97` and `:823`: "exercise 5.8" for mobility = 7 should point to section 0.2.2 (`00-preface-and-the-game.md:109`, which proves it). Line 823 goes with the cut of 4.4.
    - `:187`, `:343` (4.9 becomes 4.4; adjust if part (a) is dropped)
    - `:189` (4.6 becomes 4.2)
    - `:256` (4.7 is cut: drop the parenthesis or cite `worked.py`)
    - `:397` (4.8 becomes 4.3)
    - `:402` (4.14 becomes 4.9)
    - `:432`, `:541` (4.13 becomes 4.8)
    - `:674` (4.12 becomes 4.7)
  - Chapter 5
    - `05-neural-networks.md:459`, `:463`, `:894` (5.10 becomes 5.4, anchor `#exercise-54`)
    - `:609`, `:625`, `:903` (5.8 becomes 5.3). At `:625`, "exercise 5.8 asks you to prove why" becomes "section 0.2.2 proves why".
  - Chapter 7
    - `07-representations.md:205`, `:407`, `:820` (7.12 becomes 7.6)
    - `:548` (7.10 becomes 7.4)
    - `:814` (7.14 is cut: drop "Exercise 7.14")
  - Chapter 9: `09-where-does-the-bot-lose.md:201` (9.11 becomes 9.7); `:354`, `:356` (9.12 becomes 9.8)
  - Chapter 10: `10-speed-is-strength.md:711` (the text of 10.13 cites 10.11; it becomes "exercise 10.5")
  - Chapter 11
    - `11-openings-and-limits.md:305` (11.14 becomes 11.7)
    - `:663` (11.13 is cut: drop the parenthesis)
    - `:835` (11.8 is cut; the rewritten 11.12 no longer cites it)
  - Chapter 12
    - `12-research-method.md:127` (12.11 is cut: point to the 12.5.3 box)
    - `:365` (12.9 becomes 12.3)
    - `:592`–`:594` (sources rows citing 12.11, 12.12 and 12.13: drop the exercise references, cite the commands directly, and add a source row for the confirmation run's numbers if the 12.13 solution uses them)
  - Each chapter's opening line "plus … for the exercises" needs its time revised.
- **Appendix A** (`appendix-a-mathematics.md`)
  - `:176`, `:210`: the A.10 worked example and "Used in" cite "exercise 6.7". Re-cite them as example 6.3 or the gate example, since the rewritten 6.2 (old 6.7) no longer reproduces it.
  - `:198`, `:199`, `:202`–`:204`: the Φ-table rows labelled for exercises 6.7 and 11.9 (0.482, 0.576, 0.9, 1.2816, 1.55). Relabel or drop them.
  - Add the values the rewrites use, or tell the reader to interpolate: Φ(0.45) for the new 6.2; Φ(0.39) = 0.6517 for the new 11.3; Φ(1.0) = 0.8413 (already in the table) and Φ(0.15) for the new 12.3.
  - Add the law of total variance to A.8.
- **Appendix C** (`appendix-c-notation.md:9`)
  - Local symbols "the first $k$ moves of exercise 1.13" (now 1.1), and $m_1, m_2, \dots$ and $A, B, C$ (now 1.3 and 1.6).
  - Add $r^\ast$ (new 1.4) and vertex $e$ (new 2.3).
- **Appendix E §E.9** (`appendix-e-running-the-code.md:156–194`)
  - Delete the rows of cut code exercises: 0.9, 0.10, 1.11, 1.13 (now a check-yourself question), 2.13, 3.13, 6.11, 6.13, 7.13, 7.14, 8.11, 9.13, 10.12, 11.13, 12.11.
  - Renumber the rest.
  - Update what each rewrite needs:
    - 5.7 (old 5.13): the `cabal test` part is optional;
    - 9.8 (old 9.12): no jitter-0 run, plus a short Python bootstrap;
    - 12.5 (old 12.12): branch `feat/issue-274-opening-confirmation` instead of `feat/issue-278-opening-clock4`;
    - 12.6 (old 12.13): `elo --clusters` on the confirmation run.
  - `:148`: "Exercise 5.13 runs some of the project's tests" needs rewording (now 5.7, and the test is optional).
- **Appendix F** (`appendix-f-solutions.md:16–28` and the total line)
  - Every row's counts and ranges change.
  - New total: **45 pen-and-paper and 26 code exercises** (was 59 and 41).
  - Chapter 0 has no code exercise. Its "Python only" note goes, and its row says "—".
  - Chapter 12's tool note: "git (the study's branch)" now names `feat/issue-274-opening-confirmation`.
- **`docs/book/tools/examples/ch07.py:9`, `:136`**: comments cite "Exercise 7.12", which becomes 7.6.
- **`docs/book/tools/worked.py`** and the other `examples/chNN.py` cite no exercise numbers. Their numbered items are worked examples, so nothing changes there. Any new numbers in the rewritten solutions should be added to `worked.py` if the book's rule "every hand computation is in worked.py" is meant to cover solutions too.
- **Solutions files** (`docs/book/solutions/00–12`): as in §4.
  - Cross-references inside solutions: `solutions/04:258` (cites 4.8, now 4.3); `solutions/05:77` (cites 5.8, goes with 5.9); `solutions/05:171` (cites 5.11, now 5.5); `solutions/08:3` (cites 8.12, now 8.7); `solutions/10:192` (10.13 assumes 10.11's file, now 10.5); `solutions/11:21` (cites 11.14, now 11.7) and `:79` (cites 11.8: remove).
- **Open numbers the implementer must compute**:
  - new 8.6 (old 8.10) part (c): Pearson and Kendall on the 93 open positions;
  - new 5.6 (old 5.12): the per-feature derivatives against the unit steps;
  - all other rewrite numbers were recomputed by the reviewers but should go through `worked.py --check` like any solution.
- **`STYLE.md`, `README.md`, `.github/scripts/check-book.mjs`**: §3.

## 7. Per-chapter verdicts

Links inside proposed exercise texts are written relative to this file (`../`); drop the `../` when pasting a text into a chapter. Columns: **Ex** is the old number, **Level** is CY (check yourself), PP (pen and paper) or code, and **Crit.** names the criteria 1–4 that drive the verdict. Each chapter's own knock-on list repeats §6 for that chapter with more detail, and is kept so the chapter can be worked on alone.

### Chapter 0 — Preface and the game

Subject: the game's rules, positions and game records, determinism and seeds, the project's story, the running example. Mechanics exercises in this chapter: 0.1 (bounce rule), 0.2 (pass vs complete move), 0.4 (which goal the bot attacks, who scored), 0.6 (list passes), 0.7 (count points), 0.8 (count pass sequences), 0.9 (trace a move with `board.py`), 0.10 (count moves, passes, bounces). **Nominated as the single book-wide mechanics exercise: 0.6, rewritten (below)**, because it can carry one real inference (the earliest pass that can bounce), uses the "occupied = touched, not adjacent" distinction that trips readers up, and is already cited by the prose (so keeping it avoids knock-ons). Runner-up: 0.10 (its passes − moves = bounces identity is a nice insight, but it is still counting).

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 0.1 | CY | Pass onto a touched point: what happens? | CUT | 1,4 | Mechanics; the answer is the bounce rule of 0.2.2 restated. No maths. |
| 0.2 | CY | Pass vs complete move, why a program cares | CUT | 1,4 | Recall of 0.2.2 and 0.3.1 (merging pass orders is stated there in full). Mechanics vocabulary. |
| 0.3 | CY | Node budget vs one second: which is reproducible | CUT | 4 | Recall of 0.3.4 almost verbatim; chapter 1 (1.7) repeats it. |
| 0.4 | CY | Which goal the bot attacks; who scored | CUT | 1,2,4 | The owner's own example of a too-simple mechanics question; pure lookup in 0.5.1/0.5.3. |
| 0.5 | CY | Why keep the slow readable engine | CUT | 4 | Recall of 0.2.3 (the bold "keep a slow, obviously correct version" sentence). |
| 0.6 | PP | List legal passes from the centre, then from (4,4) after `N` | REWRITE | 1,4 | Mechanics. As it stands, listing 8 and then 7 neighbours is lookup. Keep part (a), because 0.3.2 and the sources table cite "7 after the very first pass, exercise 0.6", and add a reasoning part. No maths beyond the rules of 0.2.2. |
| 0.7 | PP | Count field, goal and side points on both boards | CUT | 1,4 | Mechanics counting. 0.2.2 already gives 99 and 6 (and 81 and 6); only the side-point count (34, 30) is new, and it is one inclusion-exclusion line. |
| 0.8 | PP | 3^6 pass sequences; 729/40; (15/185)^2 | CUT | 1,4 | Every part is one line of arithmetic (3^6, a division, a square). The exponential-growth idea is already worked in 0.3.2 (3^10). Part 3 needs the product rule for independent events, which A.8 only implies. |
| 0.9 | code | Draw the position after 145 passes and describe the owner's move | CUT | 1,2,4 | Mechanics (tracing a move); "run and describe" with no prediction or reasoning step. |
| 0.10 | code | Script that counts each player's moves, passes and bounces | CUT | 1,4 | Mechanics counting, checked against numbers printed in 0.5.1. Only the solution's remark (passes − moves = bounces, off by one when a player is stuck) teaches anything, and the question does not ask for it. Runner-up mechanics candidate if the lead prefers a code exercise. |

#### Rewrites and new exercises

**0.6 (REWRITE, pen and paper; proposed as the book's single mechanics exercise).**
(a) On the empty 10 × 8 board, list the legal passes from the centre and say which of them end the move. Then do the same from $`(4, 4)`$, after the first player has played the single pass `N` (so it is the second player's turn, with the ball on $`(4, 4)`$).
(b) What is the earliest pass of a game that can bounce? Show that no earlier pass can bounce, and give a sequence of passes in which that pass does.
*Solution gist:* (a) As now: 8 legal passes, each ending the move; then 7 (the pass `S` back would reuse the drawn segment), each ending the move. $(3, 5)$ and $(5, 5)$ are next to the touched centre but not touched themselves. (b) Pass 3. Before pass 1 nothing is touched. Before pass 2 the ball is on a neighbour $p$ of the centre. All of $p$'s neighbours are inside the field ($2 \le x \le 6$, $3 \le y \le 7$), and the only touched one is the centre, which $p$ can reach only along the segment already drawn. Example: `N`, `E`, then the first player's `SW` from $(5, 4)$ to $(4, 5)$. That segment is undrawn and the centre is touched, so the ball bounces. The lesson: a bounce needs a touched point that can be reached along an *undrawn* segment, which is why the opening is quiet and $\lvert A(s) \rvert$ is small early on (0.3.2). *Maths taught in:* none beyond the rules of 0.2.2.

**New 0.x — NOT ADOPTED by the lead reviewer** (it duplicates the rewritten 11.10(b) and 11.12, and needs probability that chapter 3 has not yet taught; kept here for the owner's information only). *Proposed text:* Two deterministic bots play a 1000-game match by node budget (section 0.3.4).
(a) If every game started from the empty board with the same bot moving first, how many different games could the match contain?
(b) The project starts each game from a few seeded random passes; take four. Show that there are at most $`8 \cdot 7 \cdot 7 \cdot 7 = 2\,744`$ sequences of four passes.
(c) As a model, suppose the seeded openings fall uniformly on $`N = 2\,000`$ distinct positions, and that the opening fixes the game. How many distinct games do you expect among the 1000? (Argue as in [Appendix A.12](../appendix-a-mathematics.md#a12-sampling-with-replacement): one draw misses a given opening with probability $1 - 1/N$.) What does your answer say about treating a 1000-game match as 1000 independent results?
*Solution gist:* (a) One game, repeated. (b) The first pass has at most 8 choices; every later pass has at most 7, because the segment the ball just arrived along is drawn. (c) Each opening is drawn at least once with probability $1 - (1 - 1/N)^{1000}$, so by linearity of expectation the expected number of distinct openings is $`N\bigl(1 - (1 - 1/N)^{1000}\bigr) = 2000\,(1 - e^{-0.5}) \approx 787`$. About 213 of the games are exact repeats, so the match holds fewer independent results than it seems; chapters 3 and 11 measure this. *Maths taught in:* A.8 (linearity of expectation, independence), A.12 (the same "missed by every draw" argument), A.4/A.1 ($(1 - 1/N)^{1000} \approx e^{-1000/N}$). *Note for the lead:* this overlaps the subject of 11.2 ("games that do not vary"). If chapter 11 already has a similar exercise, drop this one or keep it here only as a pointer.

#### Knock-on references
- 00-preface-and-the-game.md:89 — "Counting them is a first small exercise in describing the board as data" alludes to 0.7 (not by number). Reword if 0.7 is cut.
- 00-preface-and-the-game.md:141 — "(7 after the very first pass, exercise 0.6)". This stays valid if 0.6 (a) is kept as in the rewrite; renumber if the exercise moves.
- 00-preface-and-the-game.md:278 — Key takeaways, "7 after the first pass", relies on 0.6 (a) (not by number).
- 00-preface-and-the-game.md:385 — sources row "exercise 0.6 and its solution". Keep, renumber if needed.
- 00-preface-and-the-game.md:4 — "plus 30 minutes for the exercises". Shorten if most exercises go.
- appendix-e-running-the-code.md:162 — "exercise 0.9". Drop it; the 0.5.4 box remains.
- appendix-e-running-the-code.md:163 — row for exercise 0.10. Delete it if 0.10 is cut.
- appendix-f-solutions.md:16 — "3 (0.6–0.8) | 2 (0.9–0.10)". Update the counts and ranges; the "Python only" note goes if no code exercise is left.
- solutions/00-preface-and-the-game.md — remove sections 0.7–0.10, extend 0.6, and add the new exercise.

#### Counts
KEEP 0, CUT 9, REWRITE 1, MOVE 0, NEW 0 adopted (by level: CY cut 5 / PP rewrite 1, cut 2 / code cut 2). Chapter 0 is left with no check-yourself and no code exercise. That breaks the current `check-book.mjs` minimum, which the rubric says to ignore.

### Chapter 1 — Games as search

Subject: game trees, minimax/negamax, alpha-beta and ordering, deepening/PVS/LMR, bitboards, Zobrist hashing and the table, budgets vs clocks, the threat check and root trap filter, MCTS/UCT, the endgame solver. Mechanics exercises in this chapter: none (1.13 counts moves in a table, but it is about the beam, not the rules).

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 1.1 | CY | Leaf vs terminal position | CUT | 4 | A definition from 1.1.2, re-read to answer. |
| 1.2 | CY | Alpha-beta vs a beam of 12: which changes the move | CUT | 4 | Stated outright in 1.3.3 ("Alpha-beta never changes the answer; a beam does") and in the Key takeaways. |
| 1.3 | CY | Why a generation costs 1 + x nodes | CUT | 4 | The reason is given in 1.7.2 ("a budget that ignored it would not track the work"). |
| 1.4 | CY | Why two pass orders get the same Zobrist hash | CUT | 4 | Stated in bold in 1.6.2; the rewritten 1.8 covers hashing with real inference. |
| 1.5 | CY | Why `search-old:1` plays safe | CUT | 4 | Explained word for word in 1.8.3 ("here the threat check does all the work"); it also duplicates 1.11. |
| 1.6 | PP | Minimax, alpha-beta by hand, best ordering vs the minimal-tree formula | KEEP | — | The core skill of the chapter; part 3 links ordering to the $b^{\lceil d/2 \rceil} + b^{\lfloor d/2 \rfloor} - 1$ count. Maths in 1.2.2 and 1.3.2. Fix a typo in the solution, part 3: "to prove that $a$ is worth *at least* 2" should read $m_1$. |
| 1.7 | PP | Plug-in of the minimal-tree and deepening formulas; "twice as deep" | REWRITE | 4 | (1) substitutes into the formula; (2) re-derives the geometric-series bound that 1.4.2 already shows; (3) "twice as deep" is stated in 1.3.2. The good core, the minimal tree, is worth applying to the real, non-uniform tree of 1.1.3 (below). |
| 1.8 | PP | Zobrist: incremental update and undo; one-segment difference; tables until a collision | REWRITE | 3,4 | (1) is the formula of 1.6.2 applied twice. (3)'s solution uses the mean of a geometric distribution ($1/q$), which no section or appendix teaches (A.9 has only Bernoulli and binomial). Keep (2), add a real inference about the position's fourth component, and restate (3) with linearity of expectation (A.8). |
| 1.9 | PP | UCT selection with c = 0.7 and c = 0 | REWRITE | 4 | Plug-in arithmetic that copies the worked example of 1.9.2 (same lesson: the child tried least wins on its bonus). Keep it as part (a) and add the dynamics and the cost of exploration, using the estimate $n_i \le c^2 \ln N/\Delta^2$ that 1.9.2 states but never applies. |
| 1.10 | PP | Mate score 999 995: ply, own moves, table store and read | CUT | 4 | Mirrors the worked examples of 1.6.2 (999 995 + 3 …) and 1.10.2 with other numbers; formula substitution only. |
| 1.11 | code | `tactics` on the running example for 8 bots; explain | CUT | 2,4 | The same command and output are in the 1.3.3 "Run it yourself" box, and every explanation the question asks for is in 1.3.3, 1.8.3 and 1.9.3. Run and report, with the answers in the text. |
| 1.12 | code | Whole tactical suite; find the case every budget misses and diagnose its trap type | KEEP | — | A genuine interpretation step: read a raw fixture line, use 1.8.2 to suspect a stuck trap (type ii, seen only at depth 2 or by the filter), and explain why the budget does not help. No maths beyond 1.8.2. |
| 1.13 | code | Smallest beam width k that could, or must, include a safe move | REWRITE → CY | 4 | Needs no code: the table of 1.3.3 already shows 15 moves at −24 (none safe) and 37 at −208 (4 safe). The inference about ties is not stated in the text, so it works as a short check-yourself question with a sharper conclusion. |

#### Rewrites and new exercises

**1.7 (REWRITE, pen and paper).** The minimal tree of section 1.3.2 assumes every node has $b$ children. The running example's real tree is not like that (section 1.1.3): of the root's 185 moves, 51 end the game at once, and the other 134 have 135 225 replies in all, from 12 to 9 708 each.
(a) Search this tree to depth 2 with a plain static evaluation at the leaves (no threat check). Suppose alpha-beta tries the best move first and, under every other open root move, a refuting reply first. How many leaves does it evaluate, as a function of the number $r^\ast$ of replies to the best move?
(b) Give the range over the possible $r^\ast$. Compare it with the full depth-2 tree and with the uniform formula for $b = 185$, $d = 2$.
(c) What does this say about the rule "alpha-beta at best searches about the square root of the tree"?
*Solution gist:* (a) $51 + 133 + r^\ast$. The 51 terminal root moves are leaves at depth 1. Each of the 133 other open moves needs one refutation, a reply worth no more than the best move's value, and one always exists. The best move needs all $r^\ast$ replies (proof 1 of 1.3.2), and the principal variation is counted once. (b) From 196 to 9 892 leaves, against $`51 + 135\,225 = 135\,276`$ in the full tree (0.14% to 7.3%). The uniform formula gives $`185 + 185 - 1 = 369 \approx \sqrt{135\,276}`$. (c) On a non-uniform tree the best case depends on *which* move is best: the cost is dominated by the reply count of the best move, which the search does not choose. The real range spans a factor of 50 around the uniform estimate. *Maths taught in:* 1.3.2 (the two proofs and their leaf counts), 1.1.3 (the numbers).

**1.8 (REWRITE, pen and paper).** Zobrist hashing (section 1.6.2).
(a) Two positions differ only in whether one segment $e$ is drawn. Show that their hashes differ by exactly $Z_{\text{seg}}(e)$, so they collide only if that key is 0.
(b) Chapter 0 ([section 0.3.2](../00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)) defines a position by four things, the fourth being whether the side to move must pass again. The hash $h(s)$ has no key for it. Show that it needs none: decide, from the drawn segments and the ball's point alone, whether the mover must pass again. (Hint: count the drawn segments that touch the ball's point.) Check your rule on the empty board.
(c) Treat the bound of section 1.6.2 as the exact probability $q$ that one full table of $2^{20}$ positions contains a collision, and the tables as independent. After how many full tables do you *expect* one table with a collision?
*Solution gist:* (a) Every other key appears in both hashes and cancels, so the XOR of the two hashes is $Z_{\text{seg}}(e)$. (b) After a pass to $p$, the move continues exactly when $p$ was occupied before the pass, that is, when $p$ is a side point or was already touched. After the pass the new segment touches $p$ as well, so the rule is: the mover must pass again iff $p$ is a side point or at least two drawn segments touch it. If the move has ended, $p$ is not a side point and exactly one segment touches it. On the empty board no segment touches the centre, so the mover need not pass again, which is correct. The flag is a function of the other components, so hashing them suffices. (c) The expected number of tables with a collision after $k$ tables is $kq$ (linearity of expectation). It reaches 1 at $k = 1/q \approx 3.4 \times 10^7$ tables. *Maths taught in:* 1.6.2 (XOR identities, the bound), 0.2.2 (occupied points, bounces), A.8 (linearity of expectation). The geometric distribution is no longer needed.

**1.9 (REWRITE, pen and paper).** A parent visited $N = 100$ times has three children: $A$ with 40 visits and 22 wins for the parent's mover, $B$ with 50 visits and 30 wins, $C$ with 10 visits and 4 wins. Take $c = 0.7$, the project's constant.
(a) Which child does UCT select next? Which with $c = 0$?
(b) Suppose every visit to $C$ from now on is a loss, while $A$'s and $B$'s counts do not change (only $N$ grows, by one per visit). How many visits in a row does $C$ get before UCT turns to another child?
(c) Section 1.9.2 says that an arm whose mean is $\Delta$ below the best is still chosen while $n_i \le c^2 \ln N / \Delta^2$. Use it to estimate how many of the Monte Carlo bot's 3000 iterations a root child 0.2 below the best would receive with $c = 0.7$, and compare with the 300 of an even share (section 1.9.3). Was exploration the reason the bot lost the running example?
*Solution gist:* (a) $C$ (0.875 against $B$'s 0.812 and $A$'s 0.788); with $c = 0$, $B$. (b) Two. At $N = 101$, $C$ scores $4/11 + 0.7\sqrt{\ln 101/11} = 0.817$, still above $B$'s 0.813. At $N = 102$ it scores $`0.768 < 0.813`$, and $B$ is selected. (c) $0.49 \cdot \ln 3000 / 0.04 = 0.49 \cdot 8.006 / 0.04 \approx 98$ visits, about a third of an even share. Exploration with $c = 0.7$ is cheap but not free. The bot lost because all 10 children kept by its width-10 cut were unsafe (1.9.3), not because of exploration. *Maths taught in:* 1.9.2 (UCB1/UCT and the visit estimate), A.1 (natural logarithm).

**1.13 → check yourself (REWRITE).** The table of section 1.3.3 groups the running example's 185 moves by the static score that levels 1 and 2 sort by. The old bots keep the first $k$ moves in that order, with ties broken by the generator's order, which the table does not show. What is the smallest beam width $k$ that *could* include a safe move, and the smallest that is *sure* to? What does the second number say about fixing the old bots by widening their beam?
*Answer (folded):* 16, if a safe move comes first among the 37 tied at −208; and $15 + 33 + 1 = 49$, if the 4 safe ones come last among them. A beam would need about a quarter of all moves ($`49/185 = 26\%`$) to be sure of containing a safe move, and even then the safe move would only be searched, not chosen, since the score still prefers moves that step forward. A proved filter (section 1.8) is the better fix. *Maths:* none beyond the table of 1.3.3. (The solution's script section "How the running example's numbers were produced" must stay, because the chapter's text cites it.)

**New 1.x (NEW, check yourself).** After searching a position to depth 3, the transposition table holds for it a *lower bound* of 50. The search reaches the same position again, now needing depth 2. Does the entry settle the node (a) with window $(20, 40)$, (b) with window $(60, 100)$, (c) if the search needs depth 4?
*Answer (folded):* (a) Yes. The value is at least $50 \ge \beta = 40$, so the node fails high and 50 is returned. (b) No. "At least 50" does not say whether the value exceeds $\alpha = 60$, so the node is searched, with the entry's best child tried first. (c) No. An entry from a shallower search than the one needed never settles a node; it only orders the moves. *Maths taught in:* 1.3.2 (what alpha-beta returns: bounds) and 1.6.2 (the three kinds of entry and when one settles a node). This forces the reader to apply the bound semantics rather than recall them.

#### Knock-on references
- 01-games-as-search.md:1085 — sources row "(section 1.3.3, exercise 1.11)". Drop "exercise 1.11"; the 1.3.3 box remains as the source.
- appendix-c-notation.md:9 — "the first $k$ moves of exercise 1.13" (renumber; it is now a check-yourself question), "the moves $m_1, m_2, \dots$ or children $A$, $B$, $C$ of a small hand-drawn tree" (exercises 1.6 and 1.9 keep these symbols; renumber if the order changes). The rewritten 1.7 adds $r^\ast$ and the new CY nothing new; add $r^\ast$ to the list of local symbols.
- appendix-e-running-the-code.md:164 — "exercises 1.11, 1.12 (`tactics`)". Becomes "exercise 1.12" (renumbered).
- appendix-e-running-the-code.md:165 — row "exercise 1.13 (the script of the solutions) | GHCi". Delete it, or point it at the chapter's "How this was produced" box in 1.1.3, which uses the same script.
- appendix-f-solutions.md:17 — "5 (1.6–1.10) | 3 (1.11–1.13)". Update the counts and ranges (pen and paper 4, code 1).
- solutions/01-games-as-search.md — remove 1.10, 1.11 and 1.13; rewrite 1.7, 1.8 and 1.9; fix the "$`a`$" typo in 1.6. Keep the "Proof: what alpha-beta returns" and "How the running example's numbers were produced" sections: chapter text cites both (1.1.3 box, 1.3.2).
- 01-games-as-search.md:4 — "plus about 1 h for the exercises". Revise.

#### Counts
KEEP 2, CUT 7, REWRITE 4, MOVE 0, NEW 1 (by level: CY cut 5, new 1, plus 1.13 rewritten into CY / PP keep 1, rewrite 3, cut 1 / code keep 1, cut 1, 1.13 moved to CY).

### Chapter 2 — Evaluation functions by hand

Subject: evaluation functions, linear features and weights, zero-sum scores, retreat and the guard (ablation, leaf parity), the phase-aware term, goal access as a graph/max-flow problem, fitting weights to results (logistic, squared error, coordinate descent). Mechanics exercises in this chapter: 2.2 (who is to move at the leaves: borderline, parity); 2.6 (listing the reachable end points on the empty board is partly mechanics); 2.9 is about how stuck games end, but it is game-theoretic reasoning about the sealed tier, not mechanics, and should not count against the one-mechanics quota. None is a better book-wide candidate than 0.6.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 2.1 | CY | +300/+300: zero-sum? What goes wrong in negamax | CUT | 4 | Restates the definition and the warning of 2.1.2. Replaced by the new CY below, which forces the inference on the project's own `evaluate`. |
| 2.2 | CY | Who moves at depth-4 leaves; what retreat rewards | CUT | 1,4 | Stated verbatim in 2.3.2 ("At depth 4 retreat therefore rewards *starting our next move* near our own goal") and in the 1.2.3 pitfall. Borderline mechanics. |
| 2.3 | CY | Why every S, G played the same games | CUT | 4 | The answer is the paragraph of 2.5.3, including the tier chain. |
| 2.4 | CY | Error of the constant 0.5 predictor | CUT | 4 | 0.25 is derived in 2.6.2 and its meaning is spelt out in 2.6.3. |
| 2.5 | CY | Why B (54/100) was rejected | CUT | 2,4 | Lookup: 2.4.3 says "B fails the first condition: 'more than 55' means at least 56". |
| 2.6 | PP | Ten features and scores on the empty board; p at K = 6000 | CUT | 4 | The same procedure as the worked running example of 2.2.2 on an easier position: substitution only. The skill (computing the features and a fitted score by hand) is kept in the rewritten 2.12 on a real position. |
| 2.7 | PP | Logistic = sigmoid; scale invariance; dp/df max at 0; influence on the fit | REWRITE | 3,4 | (a) is the A.1 example (Elo, base 10 → e) with K for 400. (b) is stated in 2.6.2 ("Multiplying every weight and K by the same c > 0 …"). (c) has a genuine insight that the text does not state (squared error almost ignores confidently wrong positions), but the solution derives $\partial Q/\partial w_j$ although the question never asks for it. Rewrite around (c), with the project's numbers. Maths: A.1, A.2 (the sigmoid-derivative example), A.3. |
| 2.8 | PP | Figure 2.2 variants: add c-t, remove s-c; passability | REWRITE | 4 | Both variants have their minimum cut at the source's edges, so neither needs augmenting paths or the residual graph. (c) restates "a dead end with one open edge on none" from 2.5.2. Rewrite so that the algorithm must be run and the cut read from the last search, with the cut away from the ball. Maths: 2.5.2. |
| 2.9 | PP | Fresh-point parity: φ = 0 loses, φ = 1 wins, φ = 2 breaks the rule | KEEP | — | Real reasoning: a small proof plus a counter-scenario showing why a heuristic is not exact, tied to the provisional both-sealed tier. Needs only 2.5.2 (region, fresh points, the note on parity) and the move-end rule of 0.2.2. Cited by number in the chapter's prose (2.5.2 note). |
| 2.10 | PP | Phase term at six segment counts; rounding at 101 | CUT | 4 | The table is substitution into the formula of 2.4.2, and the rounding part repeats the worked example (155 segments, −58.33 → −58 vs −59) with other numbers. |
| 2.11 | code | `tactics` for ab:2, ab-retreat:2, ab-guard:2: which ingredient solves the cases | KEEP | — | A genuine interpretation step with a result not in the text: the guard-only bot equals retreat-with-guard, which extends the ablation of 2.3.3. Optional light edit: "Before you run, predict from the ablation of section 2.3.3 roughly how many cases each solves." |
| 2.12 | code | Features, scores and goal access after 145 passes; check the fitted score by hand | REWRITE | 1,4 | As written: "Who is to move?" is mechanics trivia and the hand check is a dot product. The insight is only in the solution: the owner's own goal is already sealed three passes earlier, and goal access sees it while the fitted features do not. Rewrite so the question asks for that comparison and adds a prediction. Maths: 2.5.2, 2.6.2. |
| 2.13 | code | Rerun `fit --seeds 20`, score the running example with its weights, compare | CUT | 2,4 | The output it asks you to reproduce is printed in the 2.6.3 box. The hand score is a dot product, and the lesson (only the best-end and tempo weights are stable) is stated in the same box. If chapter 4's reviewer wants an exercise on the variance of fitted weights with little data, MOVE the idea there (4.6 teaches the needed maths). |

#### Rewrites and new exercises

**2.7 (REWRITE, pen and paper).** The fit of section 2.6.2 lowers $Q(\mathbf{w}) = \frac1m \sum_i (r_i - p_i)^2$ with $p_i = p(f_i)$, $`f_i = \mathbf{w}^\top \mathbf{x}_i`$ and $`p(f) = 1/(1 + 10^{-f/K})`$.
(a) Write $`p(f) = \sigma(a f)`$ with $`\sigma(z) = 1/(1 + e^{-z})`$, and find $a$. Using the derivative of the sigmoid ([Appendix A.2](../appendix-a-mathematics.md#a2-derivatives-and-the-chain-rule)), show that $`dp/df = a\,p(1 - p)`$, and that it is largest at $f = 0$.
(b) Show that $`\partial Q / \partial w_j = -\frac{2a}{m} \sum_i (r_i - p_i)\, p_i (1 - p_i)\, x_{ij}`$.
(c) At $K = 6000$, compute the factor $`(r_i - p_i)\,p_i(1 - p_i)`$ for three positions: the two of the worked example in 2.6.2 (the running example, $f = -475$, lost; after `N SW`, $f = 2003$, won), and an imagined third scored $f = -6000$ whose side to move nevertheless won. Relative to how wrong its prediction is, which position pulls hardest on the weights? What weakness of the squared error does this show?
*Solution gist:* (a) $a = \ln 10 / K$ (since $10^{-f/K} = e^{-f \ln 10/K}$). By the chain rule and A.2, $`dp/df = a\,\sigma'(af) = a\,p(1 - p)`$. Since $p(1 - p) = \tfrac14 - (p - \tfrac12)^2$, it is largest at $p = \tfrac12$, i.e. at $f = 0$. (b) The chain rule, with $\partial f_i / \partial w_j = x_{ij}$. (c) $p = 0.4546, 0.6832, 0.0909$; the factors are $-0.113$, $+0.069$ and $+0.075$. The third prediction is wrong by 0.909, about three times the second's 0.317, yet it pulls about as hard (0.075 against 0.069), because the curve is flat far from $f = 0$. Squared error almost ignores confident mistakes. Chapter 4's log-loss has gradient factor $p - r$, without the $p(1 - p)$, which fixes this (forward pointer only). *Maths taught in:* A.1 (change of base), A.2 (chain rule, the sigmoid derivative), A.3 (partial derivatives), 2.6.2 (the model and $Q$).

**2.8 (REWRITE, pen and paper).** Add to the graph of Figure 2.2 a new point $e$ with two edges, $`s`$-$`e`$ and $`e`$-$`d`$. The ball's point $s$ now has three open edges.
(a) Find $\kappa$, the largest number of edge-disjoint paths from $s$ to $t$, by augmenting paths with breadth-first search as in section 2.5.2, starting with $`s`$-$`a`$-$`b`$-$`t`$. At each round, give the path found.
(b) When no augmenting path is left, list the points the last search reaches and the edges that leave them. Check that these edges form a cut of size $\kappa$.
(c) Where is the bottleneck: at the ball or at the goal? Would adding more open edges at $s$ raise $\kappa$? What would sealing this goal take (keep in mind the caveat of section 2.5.2 about how segments get drawn)?
*Solution gist:* (a) Round 1: $`s`$-$`a`$-$`b`$-$`t`$. Round 2: the shortest augmenting path is $`s`$-$`e`$-$`d`$-$`t`$ (3 edges; the 5-edge $`s`$-$`c`$-$`b`$-$`a`$-$`d`$-$`t`$ also exists). Round 3: none. So $\kappa = 2$. (b) In the residual graph the last search reaches $s, c, b$, then $a$ (crossing $`a`$-$`b`$ backwards), $d$ and $e$ (crossing $`e`$-$`d`$ backwards), but not $t$. The edges leaving that set are $`b`$-$`t`$ and $`d`$-$`t`$, a cut of size 2 = $\kappa$, which proves the maximum (Menger). (c) The bottleneck is at the goal. $\kappa$ is the smallest cut, so more routes near the ball cannot raise it. Drawing $`b`$-$`t`$ and $`d`$-$`t`$ would seal the goal, but a segment is drawn only by passing the ball along it, so this measures narrowness, not a count of moves. *Maths taught in:* 2.5.2 (edge-disjoint paths, cuts, Menger, augmenting paths in the residual graph).

**2.12 (REWRITE, with the code).** Using the GHCi session of section 2.2.2, take the position after 145 passes of the running example's game (`let p = at 145`), three passes before the running example, with the owner to move. Print `E.features p`, `(E.score E.handWeights p, E.score E.fittedWeights p)` and `[(g, B.goalAccess 3 p g) | g <- [TopGoal, BottomGoal]]` (for each goal, $\kappa$ capped at 3 and the distance; `Nothing` when sealed). *Before you run it*, predict from section 2.5.2 what goal access will say about the owner's own goal (the top one), given what you know about the running example. Then:
(a) convert the fitted score into the owner's predicted chance of winning at $K = 6000$;
(b) say what the goal-access evaluation of Figure 2.3 scores for the owner;
(c) explain which of the two evaluations shows that the bot's game was already very difficult before its mistake, and why no weighting of the ten features can express it.
*Solution gist:* The output is features $(-2, -3, 7, 6, 22, 0, 0, 15, 7, 1)$, scores 142 and 599, the top goal sealed, and the bottom goal open with $\kappa \ge 3$ at distance 7 (as in the current solution). The prediction is right: the top goal is sealed already, as it is in the running example (2.5.2). (a) $p(599) = 1/(1 + 10^{-599/6000}) = 0.557$, barely better than a coin. (b) Own goal sealed and attacked goal open: $`+S = +20\,000`$, just below a win. (c) Goal access does. The owner can no longer concede a goal; it can lose only by getting stuck. Sealing is a global, all-or-nothing property of the graph, while the ten features are local counts that move smoothly, so a weighted sum of them cannot jump at the moment a goal is sealed. This motivates the seal-state model of chapter 4 (4.8). *Maths taught in:* 2.5.2 (sealed goals, $\kappa$), Figure 2.3 (tiers), 2.6.2 (the logistic).

**New 2.x (NEW, check yourself).** Suppose the progress evaluation `evaluate` of section 2.1.3, which is not zero-sum, scored the leaves of the negamax search of chapter 1, each leaf for its own side to move. From the view of the player one ply above a leaf, what does the centre term $-8\lvert x - 4 \rvert$ reward? What does this mean for a search whose leaves have the opponent to move?
*Answer (folded):* At a leaf the side to move $Q$ scores $`100\,\text{progress}_Q - 8\lvert x - 4 \rvert`$. Negamax hands the parent $P$ the negation, $`100\,\text{progress}_P + 8\lvert x - 4 \rvert`$, since $\text{progress}_P = -\text{progress}_Q$. The progress term comes through correctly, but the centre term has flipped: from $P$'s view, a ball far from the middle column is *rewarded*. So wherever the leaves have the opponent to move (odd depth, seen from the root), the search prefers to leave the ball near the side, the opposite of what the term was written for. This is exactly why 2.1.2 asks for zero-sum scores, and why levels 1 and 2, which score every node from the root player's view, do not need the property. *Maths taught in:* 2.1.2 (zero-sum, negation in negamax), 1.2.2 (negamax). This replaces 2.1–2.2 with one question that forces the inference.

#### Knock-on references
- 02-evaluation-by-hand.md:583 — the parity note: "It is exact only for $\phi \le 1$ (Exercise 2.9)". Kept; renumber when the exercises are renumbered.
- appendix-c-notation.md:9 — "the vertices $s$, $t$, $a$, $b$, $c$, $d$ of the small graph of Figure 2.2". The rewritten 2.8 adds the vertex $e$; add it to the list.
- appendix-e-running-the-code.md:166 — "box in 2.2.2; exercise 2.12". Keep and renumber.
- appendix-e-running-the-code.md:167 — "box in 2.6.3; exercise 2.13 (`fit --seeds 4/20/40`)". Drop "exercise 2.13"; the box remains.
- appendix-e-running-the-code.md:168 — "exercise 2.11 (`tactics`)". Keep and renumber.
- appendix-f-solutions.md:18 — "5 (2.6–2.10) | 3 (2.11–2.13)". Update to pen and paper 3, code 2, with new ranges. "bot-tune (`tactics`, `fit`)" loses `fit`.
- solutions/02-evaluation-by-hand.md — remove 2.6, 2.10 and 2.13; rewrite 2.7, 2.8 and 2.12 (the 2.12 output block can stay).
- 02-evaluation-by-hand.md:4 — "plus about 1 h for the exercises". Revise.
- Learning objectives (02:13, 02:15) mention computing the phase weight and the ten features "for a position of the running example". After the cuts, the first is practised only in the text's worked example, and the second by the rewritten 2.12 (a GHCi read-out). Acceptable, but the lead may want to note it.

#### Counts
KEEP 2, CUT 8, REWRITE 3, MOVE 0 (2.13 optionally to ch. 4), NEW 1 (by level: CY cut 5, new 1 / PP keep 1, rewrite 2, cut 2 / code keep 1, rewrite 1, cut 1).

#### Notes common to chapters 0–2
- No `docs/book/tools/` file (worked.py, tools/examples/ch00–ch02.py) cites any of these exercises by number (grep). Only ch07.py cites an exercise, 7.12.
- No other chapter's prose or solutions cites an exercise of chapters 0–2. The only cross-file citations are in Appendices C, E and F, listed above.
- Every exercise number in chapters 0–2 changes after the cuts. Renumber the chapter-internal citations (00:141, 00:385, 02:583) together with the exercises.

### Chapter 3 — Measuring strength

Subject: separating strength from noise: win-rate SE, Elo, Bradley–Terry/MM, paired openings, (clustered) bootstrap, resolution, pre-committed rules, χ² fit. Mechanics exercises in this chapter: none.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 3.1 | CY | Why 400 games don't resolve 20 Elo | CUT | 2,4 | Recall of 3.6.2 ("400 games resolve about ±35 Elo") and 3.6.1. Maths 3.6.2. |
| 3.2 | CY | Does rating 0 mean no strength? | CUT | 4 | Recall of 3.2.1 (anchor, "no natural zero") and 3.3.2 ("Only ratios matter"). |
| 3.3 | CY | Why each opening twice with colours swapped | REWRITE | 4 | Answer is 3.4.1 and 3.4.2 verbatim. The core (pairing cancels the opening's first-mover effect) is worth keeping as an inference question; see rewrite. Maths 3.4.2, 0.3.4. |
| 3.4 | CY | Why resample both games of a seed together | CUT | 4 | Recall of 3.5.1 ("the project draws whole openings, with all their games") and 3.5.2. |
| 3.5 | CY | Is the lenient one-sided guard a mistake? | CUT | 4 | Recall of 3.7.3 ("deliberately one-sided and lenient … acceptable here because the bar … carries the decision"). |
| 3.6 | CY | χ² 51.7 on 21 dof: meaning | CUT | 4 | The text already says the fit was poor ("about 21 ± 6 is expected", 3.8.3). The only extra step is one-line arithmetic, (51.7−21)/√42. The χ² mean and variance are taught in 3.8.2. |
| 3.7 | PP | Derive D(p) from E(D); three conversions; E(D)+E(−D)=1 | CUT | 4 | (a) and (c) are derived in full in 3.2.2. In (b), +147.2 and +59.7 are already computed in 3.2.2 and 3.2.3, and 59% is one-line arithmetic. Maths: 3.2.2, A.1. |
| 3.8 | PP | Two-player BT likelihood, MLE = 400 log10(k1/k2), one MM round, k2=0 and half a win | KEEP | — | A real derivation that makes the student run 3.3.2 on the smallest case and see why the half win is there. Maths: log-likelihood and MM in 3.3.2; derivative of ln and second-derivative test in A.2; half win in 3.3.2 and 3.2.3. The solution uses nothing untaught. |
| 3.9 | PP | Binomial pass/fail rates of the 14-of-20 bar; 28 of 40; why deterministic | REWRITE | 4,3 | (a) at p=0.5 (0.0577) and (c) are printed in 3.1.3. The solution's exact tails at p=0.8 and for 40 games (0.0867, 0.0083) need a 14- and 13-term binomial sum. They are stated without method, so in practice a computer is used silently. The normal approximation with continuity correction (A.10) is taught but not invoked. Rewrite: drop the parts already in the text, use A.10 for the 40-game part, and add the insight that more games do not help a level that sits exactly at the bar. |
| 3.10 | PP | Delta-method half-width at 100 games; games for ±35 at 75%; why more than 400 | REWRITE | 4 | (a) is one-line (the solution itself says "a quarter of the games doubles 34.0"). (b) and (c) are good. Rewrite: drop (a) and add a design consequence. Maths: 3.6.2, A.4, A.2. |
| 3.11 | PP | Expected wins and residual z for goal-access search vs phase-aware alpha-beta (50/94) | REWRITE | 4 | A step-for-step copy of worked example 3.13 with other numbers. Its interpretation (the "intransitivity" is within noise) is valuable. Rewrite: add the transitivity property the BT model implies (odds multiply, Elo differences add), which the text uses but never asks the student to derive. Maths: 3.2.2 (odds = $`10^{D/400}`$), 3.3.2 ($`R_i = 400 \log_{10} \pi_i/\pi_a`$), 3.8.2 (residual). |
| 3.12 | code | `bot-tune elo` with --boot 200/1000/5000; which numbers change | REWRITE | 4 | Has an interpretation step, but its answer is stated in 3.5.2 ("More resamples reduce this error but not the real uncertainty"). Rewrite: make the student predict before running, quantitatively. Maths: 3.5.2. |
| 3.13 | code | Refit round1 alone and with the learned bots; panel dependence of close bots | CUT | 4 | Run-and-report. The 8-bot result and its explanation are already in 3.8.3 ("fell from +138 to +124 and below the trap-aware alpha-beta (+135) … blind spot"), and the student only re-prints them. If kept, it needs a prediction step. |
| 3.14 | code | Own Python bootstrap of the release match, by seed and by game | KEEP | — | Writing a bootstrap is the chapter's core skill, and comparing units is the key design decision of 3.5.2. Maths: 3.5.2, A.12, half win in 3.2.3. |
| 3.15 | code | `diff.py`: interval of a difference vs overlapping individual intervals | REWRITE | 4 | Good point (the 3.5.3 pitfall made concrete), but as written it is run-and-compare. Rewrite: add a prediction from the table first. Maths: 3.5.3. |

#### Rewrites and new exercises

**3.3 (REWRITE, check yourself).** Two identical copies of a deterministic bot play each other at a fixed node budget, one game on each of seeds 1–20, with the seed's parity deciding who moves first. The copy listed first wins 12 games to 8. Could this happen, although the bots are the same program? What would the score be if every seed were played twice with colours swapped, and what does that tell you about why the project pairs its openings?
*Answer gist:* Yes. Each game is fixed by its opening and by who moves first (0.3.4, 3.1.1). If more of the seeds where the first copy moves first happen to favour the first mover, it wins more. The 12–8 is the frozen noise of 3.1.3, not strength. With colours swapped, the second game of a seed is the first one with the roles exchanged, so every seed ends exactly 1–1 and the score is 20–20. Pairing removes the opening's first-mover advantage completely in this extreme case and partly in general (the negative covariance of 3.4.2). *Maths taught in:* 3.4.2; determinism in 0.3.4.

**3.9 (REWRITE).** The ordering test needs 14 of 20 wins for a search level (section 3.1.3). Treat the games as independent with a fixed win rate $p$. (a) A level truly wins 80% of its games against the level below. What is the probability that it fails the test? (b) Suppose the test played both colours of every seed, 40 games, with the same 70% bar of 28 wins. Use the normal approximation with continuity correction ([Appendix A.10](../appendix-a-mathematics.md#a10-the-normal-distribution-and-a-table-of-φz)) to estimate the probability that an equal level ($p = 0.5$) passes and that an 80% level fails. Compare with 20 games. (c) Take a level whose true win rate is exactly 0.7, the bar itself. Estimate its chance of passing at 40 games (section 3.1.3 gives 0.608 at 20). What do (b) and (c) together say about what more games buy?
*Solution gist:* (a) $P(X \le 13) = 1 - \sum_{j=14}^{20}\binom{20}{j}0.8^j0.2^{20-j} = 0.0867$. (b) $p = 0.5$: mean 20, sd 3.162, $z = (27.5-20)/3.162 = 2.37$, about 0.009 (exact 0.0083, against 0.0577 at 20 games). $p = 0.8$: mean 32, sd 2.530, $z = (27.5 - 32)/2.530 = -1.78$, about 0.038 (exact 0.043, against 0.087). Both error rates fall. (c) Mean 28, sd 2.898, $z = -0.17$, about 0.57 (exact 0.577). A level that sits at the bar passes about half the time however many games are played. More games sharpen the test only for levels away from the bar. *Maths taught in:* A.9, A.10, 3.1.2, 3.1.3.

**3.10 (REWRITE).** (a) By the delta method (section 3.6.2), how many games give a 95% half-width of ±35 Elo when the score is about 75%? (b) Show that the half-width in Elo is $`1.96 \cdot \frac{400}{\ln 10} \cdot \frac{1}{\sqrt{n\,p(1-p)}}`$, and explain why a lopsided match measures an Elo difference less precisely, game for game, although the score's own standard error is smaller there. (c) What does (b) suggest about choosing the opponents of a control match for a new bot?
*Solution gist:* (a) slope 926.5, $n = 505$. (b) $`g'(p)\,\mathrm{SE}(\hat p) = \frac{400}{\ln 10\,p(1-p)}\sqrt{p(1-p)/n}`$. The $1/(p(1-p))$ of the slope beats the $\sqrt{p(1-p)}$ of the SE. (c) Opponents near the candidate's strength give the most Elo precision per game. A panel of much weaker bots wastes games. *Maths taught in:* 3.6.2, A.2, A.4.

**3.11 (REWRITE).** (a) Show from section 3.3.2 that the Bradley–Terry model makes odds multiply along a chain, $\frac{P(A \text{ beats } C)}{P(C \text{ beats } A)} = \frac{P(A \text{ beats } B)}{P(B \text{ beats } A)} \cdot \frac{P(B \text{ beats } C)}{P(C \text{ beats } B)}$, so Elo differences add. If $A$ scores 64% against $B$ and $B$ scores 64% against $C$, what score does the model predict for $A$ against $C$? (b) In the tournament of 2026-11-30 the goal-access search, rated +242.88, won only 50 of 94 games against the phase-aware alpha-beta bot, rated +181.17. The project noted this as an intransitivity. Compute the model's expected wins and the residual $z$ of section 3.8.2. (c) Does this pair alone support the word "intransitivity"? How many wins of 94 would have put it beyond 2σ?
*Solution gist:* (a) The odds are $\pi_A/\pi_C = (\pi_A/\pi_B)(\pi_B/\pi_C)$. 64% is +100 Elo (99.95), the two add to +200, so $E = 0.760$. (b) $D = 61.71$, $E = 0.5879$, 55.26 expected wins, sd 4.77, $z = -1.10$. (c) No: it is within 1.1σ. Beyond −2σ would need at most 45 wins ($55.26 - 2 \cdot 4.77 = 45.7$). Only the whole table's χ² (and the split by game length) suggests style. *Maths taught in:* 3.2.2, 3.3.2, 3.8.2.

**3.12 (REWRITE).** Build `bot-tune` (as now). Reproduce the tournament's table with `cabal run -v0 bot-tune -- elo $T/round1.csv $T/round2.csv`. Before running it with `--boot 200` and `--boot 5000`, write down which numbers in the output you expect to change and roughly by how much the interval ends will move between 1000 and 200 resamples and between 1000 and 5000. (Hint: with $B = 200$ the 2.5% point is the 6th of 200 sorted values.) Then run both and compare with your prediction. Would 50 000 resamples make the intervals narrower?
*Solution gist:* As the current solution. Ratings, scores, win matrix and χ² are fixed. Interval ends move by up to ~8 Elo at 200 and ≤1 at 5000. That is Monte Carlo error. Width is set by the 47 seeds, so 50 000 resamples would not narrow it. *Maths taught in:* 3.5.2.

**3.15 (REWRITE).** From the tournament table of section 3.3.3 alone, decide whether the goal-access search is clearly stronger than the phase-aware alpha-beta bot, and write down your reasoning. Then run the project's script for differences (command as now) for this pair and for the goal-access search against the trap-aware search. Compare with your decision. Explain, in terms of what the two ratings share from one resample to the next, why the interval of a difference can lie wholly above 0 while the two individual intervals overlap.
*Solution gist:* As the current solution (+62, +18 … +106, above in 99.4% of resamples, although +197…+292 and +140…+226 overlap). The shared anchor and openings move both ratings together, and the shared noise cancels in the difference. *Maths taught in:* 3.5.3.

**New 3.x (NEW, check yourself; place after the rewritten 3.3).** A researcher plays a candidate against the champion and, after every 50 games up to 400, computes the 95% bootstrap interval, stopping and releasing as soon as it lies wholly above 0. If the candidate is truly equal, is the chance of a false release still about 2.5%? Give an upper bound.
*Answer gist:* No. It makes up to eight tests, and each look is another chance to see the interval above 0 by luck (3.7.2). If the looks were independent, $1 - 0.975^8 = 0.18$. They are positively correlated (each look reuses the earlier games), so the true rate lies between 2.5% and 18%, still several times the nominal rate. This is why the release rule fixed 400 games in advance. *Maths taught in:* 3.7.2 (the $1-(1-\alpha)^M$ formula and "each peek is another test").

#### Knock-on references
- docs/book/03-measuring-strength.md:553 — "Exercise 3.15 shows a case". Still valid if 3.15 is rewritten, but renumber after cuts.
- docs/book/STYLE.md:340 — uses "Exercise 3.1" (the question text) as the format example. Cosmetic: replace with a surviving question if 3.1 is cut.
- docs/book/appendix-e-running-the-code.md:169 — "exercises 3.12, 3.13 (`elo`)". Drop 3.13 and renumber.
- docs/book/appendix-e-running-the-code.md:171 — "exercise 3.14". Renumber.
- docs/book/appendix-e-running-the-code.md:172 — "exercise 3.15 (`diff.py`)". Renumber.
- docs/book/appendix-f-solutions.md:19 — "5 (3.7–3.11) | 4 (3.12–3.15)". Update counts and ranges.
- docs/book/solutions/03-measuring-strength.md — the sections for 3.7 and 3.13 are deleted, and 3.9–3.12 and 3.15 need rewriting. The "Derivations referred to from the chapter" section is linked from 3.3.2 (line 253) and 3.4.3 (line 439) by anchor, not by exercise number, so it stays.
- docs/book/tools: no references to exercise numbers. `worked.py`/`examples/ch03.py` numbers 3.10–3.13 are worked examples, not exercises.

#### Counts
KEEP 2, CUT 7, REWRITE 6, MOVE 0 (by level: CY KEEP 0 / CUT 5 / REWRITE 1; PP KEEP 1 / CUT 1 / REWRITE 3; code KEEP 1 / CUT 1 / REWRITE 2), plus 1 NEW check-yourself.

### Chapter 4 — Supervised learning

Subject: logistic regression as supervised learning: log-loss from ML, gradient and convexity, gradient descent and scaling, grouped held-out data, bias–variance and L2, calibration and AUC, a piecewise model. Mechanics exercises in this chapter: none.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 4.1 | CY | Why training loss is optimistic | CUT | 4 | Recall of 4.5.2 "Why the training loss is optimistic", nearly word for word. |
| 4.2 | CY | Constant 0.503 predictor: calibration and AUC | KEEP | — | Forces the student to apply two definitions: the tie rule of the AUC (all pairs tied, so 0.5) and average calibration (4.7.2). Close to the forecaster example of 4.7.1 but not stated for AUC. Maths 4.7.2. |
| 4.3 | CY | Why hold out whole games | CUT | 4 | Recall of 4.5.2 "Groups and leakage" and the pitfall in 4.5.3. |
| 4.4 | CY | Why `mobility` gets weight 0 | CUT | 4 | Recall of 4.4.3 and its pitfall (and 4.1.3 item 3). |
| 4.5 | CY | Held-out loss 0.652 → 0.623: stronger? | CUT | 4 | Recall: the pitfall at the end of 4.5.3 uses exactly these two numbers and gives the answer. |
| 4.6 | PP | (a) σ′ and ∂ℓ/∂z through p; (b) Hessian PSD; (c) squared error not convex in z | REWRITE | 4 | (a) is derived in 4.2.2 (property 4) and in the A.3 example by exactly the requested route. (b) is the "Convexity" paragraph of 4.2.2 verbatim. Only (c) is new; the chapter defers it to this exercise (line 189). Rewrite around (c). Maths: 4.2.2, A.2 (chain and product rules). |
| 4.7 | PP | Logit term by term for the position after `N SW`; probability; log-loss | CUT | 4 | Nine multiplications repeating the 4.2.3 worked example with another weight set. No new skill. The insight (the bias dominates) is minor, and 4.11 covers reading contributions better. |
| 4.8 | PP | (a) ML ⇒ mean prediction = mean label; (b) why penalise the bias by 1e-6 | REWRITE | 4 | (a) is derived in 4.7.2 "Maximum likelihood is calibrated on average". (b) is nearly answered by the code comment in 4.3.3 ("only so that a state with one result only stays finite"). Good core: make (b) quantitative. Maths: 4.2.2, 4.6.2, 4.4.2, A.1. |
| 4.9 | PP | Second GD step; η=1 diverges; separable data has no minimum; link to ch. 2 | KEEP | — | (b) ties to the 2/c bound of 4.3.2, and (c) to the convexity caveat and chapter 2's four-game fit. (a) is plain arithmetic and could be dropped. Maths: 4.3.2 ($c_j = \frac14\mathbb{E}[x_j^2]$), 4.2.2, A.1. The solution's "η below about 0.13" uses the diagonal curvature only; the true $\lambda_{\max}$ of the 2×2 $H(0)$ is 15.85 (η < 0.126), so fine as stated ("about"). |
| 4.10 | PP | Six opening logits: probabilities, AUC (=0), mean log-loss | REWRITE | 4 | AUC counting repeats the four-position worked example of 4.7.2, and here every pair is wrong, so it is trivial. Rewrite into an exercise on recalibration that ties AUC's order invariance (4.7.2) to the gradient of 4.2.2 and to "a bot needs to rank" (4.8.3). |
| 4.11 | code | GHCi: features and logit after the safe move; decompose the logit change | KEEP | 2 | Reading a linear model through contributions (4.4.3), with a non-obvious lesson (the model's signs are not a player's reasons). Maths: 4.2.2, 4.4.3. |
| 4.12 | code | NumPy log-loss, AUC, reliability table for three models | REWRITE | 3 | Good, and it has a closing interpretation question. But the solution computes the AUC by the rank-sum shortcut $(R_1 - n_1(n_1+1)/2)/(n_1 n_0)$ with average ranks for ties. That is not taught: 4.7.2 only names "the Mann–Whitney statistic", and the pairwise count it does teach is about 5×10^8 pairs here. Rewrite: give the formula as a hint with its one-line justification. |
| 4.13 | code | GD on the piecewise model; split by game vs row; raw vs standardised | KEEP | — | The best exercise of the chapter: shows leakage and scaling hands-on, and the chapter cites it twice. Maths: 4.3.2, 4.4.2, 4.5.2. |
| 4.14 | code | Run trainer tests; explain the gradient-zero check and the ×σ | KEEP | — | Real reasoning: the gradient of the penalised loss in the standardised parametrisation and the mapping $w' = w\sigma$. Maths: 4.2.2, 4.6.2, 4.4.2. |

#### Rewrites and new exercises

**4.6 (REWRITE).** (a) For $p = \sigma(z)$, show that the second derivative of the log-loss with respect to $z$ is $p(1-p)$ for either label, so the log-loss is convex in $z$. (b) For the squared error with label 1, $g(z) = (1 - \sigma(z))^2$, compute $g''(z)$ and find where it is negative. (c) Using (b) and the gradient comparison of section 4.2.2, explain what goes wrong when chapter 2's coordinate descent minimises the squared error from weights that make some positions confidently wrong.
*Solution gist:* (a) $\partial\ell/\partial z = p - y$, so the second derivative is $`\sigma'(z) = p(1-p) > 0`$. (b) $g'' = -2\sigma(1-\sigma)^2(1-3\sigma)$, negative for $`\sigma < 1/3`$, that is $`z < -\ln 2`$ (current solution). (c) There the loss is concave and flat: confidently wrong positions give almost no gradient, so the descent can stall far from the best fit, with no convexity guarantee against a poor local minimum. *Maths taught in:* 4.2.2, A.2.

**4.8 (REWRITE).** The trainer penalises the bias with $10^{-6}$ (section 4.3.3). Take a seal state in which all $m$ rows have $y = 1$. (a) Show that without any penalty the summed log-loss has no minimum. (b) With the trainer's penalties (λ = 10 on the standardised weights, $10^{-6}$ on the bias), show that the standardised weights stay at 0 and that the bias $b$ satisfies $`m\,(1 - \sigma(b)) = 10^{-6}\, b`$. (Hint: a standardised feature has mean 0 over the rows, and the penalised loss is convex.) (c) For $m = 1778$, solve the equation approximately using $1 - \sigma(b) \approx e^{-b}$ for large $b$: guess $b$, compute $\ln(m/(10^{-6} b))$, and repeat. What probability does the model give every position of this state, what is its leaf score $`\mathrm{round}(1000\,b)`$, and does it stay below the cap of 100 000?
*Solution gist:* (a) $\ell = \ln(1+e^{-z})$ decreases towards 0 as $b \to \infty$, so there is no minimum. (b) At $\mathbf{w} = 0$ every $p_i$ is equal. The weight gradient $`(p-1)\sum_i a_{ij} + 10\,w_j = 0`$ because $\sum_i a_{ij} = 0$. The bias gradient is $\sum_i (p_i - 1) + 10^{-6} b = 0$. By convexity this stationary point is the minimum. (c) $b \approx 18.4$, $p \approx 1 - 10^{-8}$, leaf score 18 387, below the cap. The tiny penalty, not the data, sets how confident the model is. *Maths taught in:* 4.2.2, 4.6.2, 4.4.2, A.1.

**4.10 (REWRITE).** Section 4.7.3 found the first linear learned evaluation overconfident at both ends on the bot games. Consider recalibrating it with one number $`a > 0`$, so that the new logit is $a z$. (a) Show that the AUC does not depend on $a$. (b) Show that the derivative of the mean log-loss with respect to $a$ is $`\frac1m\sum_i (p_i - y_i)\, z_i`$, where $p_i = \sigma(a z_i)$. (c) At $a = 1$, use the reliability table of section 4.7.3 to argue for the sign of this derivative, and so whether the best $a$ is above or below 1. Would recalibration change the moves a search using the model plays?
*Solution gist:* (a) For $`a > 0`$ the order of the predictions is kept, and the AUC depends only on order (4.7.2). (b) Chain rule: $\partial\ell/\partial(az) = p - y$ times $z$. (c) In the top bins $`z > 0`$ and the prediction exceeds the share won (0.960 vs 0.921, 0.820 vs 0.672), so $`(p-y)z > 0`$ on average. In the bottom bin $`z < 0`$ and the prediction is below the share won (0.044 vs 0.082), so again $`(p - y)z > 0`$. The derivative is positive and the best $a$ is below 1. The search compares $`\mathrm{round}(1000\,az)`$, whose order is the same, so its moves do not change apart from rounding ties and the cap. Calibration matters for reported probabilities, not for the search's choices. *Maths taught in:* 4.2.2, 4.7.2, 4.8.3, A.2.

**4.12 (REWRITE, addition only).** Add to the current text: "Counting all pairs of a win and a loss is too slow here (about $5 \times 10^8$ pairs). Instead, sort the predictions and give each its rank $r$ from 1 (tied predictions share their average rank). A positive of rank $r$ lies above $r - 1$ predictions, so the positives lie above $R_1 - n_1$ predictions in all. Of these, $n_1(n_1 - 1)/2$ are pairs of two positives; the rest are the win–loss pairs, and so $\mathrm{AUC} = \bigl(R_1 - n_1(n_1+1)/2\bigr)/(n_1 n_0)$, where $R_1$ is the sum of the positives' ranks." Keep the rest and the closing question about the loop's first model.
*Solution gist:* unchanged. *Maths taught in:* 4.7.2, plus the hint above (the identity itself is otherwise missing from the book).

#### Knock-on references
- docs/book/04-supervised-learning.md:97 — "[exercise 5.8](../05-neural-networks.md#pen-and-paper)" for mobility = 7. If 5.8's proof half is cut (see chapter 5), point to section 0.2.2 (00-preface-and-the-game.md:109, which already proves it).
- docs/book/04-supervised-learning.md:187 — "Exercise 4.9(c)". Kept; renumber.
- docs/book/04-supervised-learning.md:189 — "(Exercise 4.6)" for the non-convexity of the squared error. The rewrite keeps it; renumber.
- docs/book/04-supervised-learning.md:256 — "p = 0.9598 (Exercise 4.7)". 4.7 is cut: drop the parenthesis or cite `worked.py` instead.
- docs/book/04-supervised-learning.md:343 — "Exercise 4.9 takes the second step …". Kept; renumber, and adjust if (a) is dropped.
- docs/book/04-supervised-learning.md:397 — "(Exercise 4.8 says why)". The rewrite keeps the topic; renumber.
- docs/book/04-supervised-learning.md:402 — "Exercise 4.14 runs that test". Renumber.
- docs/book/04-supervised-learning.md:432, 541 — "Exercise 4.13". Renumber.
- docs/book/04-supervised-learning.md:674 — "(and Exercise 4.12)". Renumber.
- docs/book/04-supervised-learning.md:823 — the answer to CY 4.4 cites exercise 5.8. It disappears with the cut of 4.4.
- docs/book/solutions/04-supervised-learning.md:258 — the 4.14 solution cites "Exercise 4.8". Renumber.
- docs/book/appendix-e-running-the-code.md:173 (4.11), 175 (4.12, 4.13), 176 (4.14) — renumber.
- docs/book/appendix-f-solutions.md:20 — "5 (4.6–4.10) | 4 (4.11–4.14) | GHCi (exercise 4.11)". Update.
- docs/book/tools: no exercise references. `examples/ch04.py` 4.10–4.14 are worked examples.

#### Counts
KEEP 5, CUT 5, REWRITE 4, MOVE 0 (by level: CY KEEP 1 / CUT 4; PP KEEP 1 / CUT 1 / REWRITE 3; code KEEP 3 / REWRITE 1).

### Chapter 5 — Neural networks

Subject: from the perceptron to an MLP: XOR, forward pass, backpropagation, mini-batches and Adam, initialisation, folding standardisation, regularisation and early stopping, cost per node, floating-point determinism. Mechanics exercises in this chapter: 5.8, first half (prove mobility = 7 from the rules). It is not the best candidate: section 0.2.2 (00-preface-and-the-game.md:109) already proves the same fact in the prose, and exercise 0.6 covers it.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 5.1 | CY | Three linear layers without activation | CUT | 4 | Recall of 5.2.2 "Why the activation must be non-linear". |
| 5.2 | CY | Why a zero output layer doesn't stop hidden learning | CUT | 4 | The answer is the "Zero output layer" paragraph of 5.6.2 almost word for word. |
| 5.3 | CY | Gradient to the 28 inactive units' first-layer weights | CUT | 4 | Recall of 5.4.2 ("An inactive unit stops the error signal") and the worked step. |
| 5.4 | CY | Why release iteration 8 despite worse held-out loss | CUT | 4 | Recall of 5.7.3, which states the reason. |
| 5.5 | CY | Why the fast pass must keep the reference's sum order | CUT | 4 | Recall of 5.9.3 ("because the project's speed work checked that a faster engine plays exactly the same moves"). |
| 5.6 | PP | Parameters and multiplications of 19→32→32→1 | CUT | 1,4 | Counting arithmetic with the formula of 5.2.2. The only insight (cost per node depends on the tree, not the forward pass) is already in 5.8.3. |
| 5.7 | PP | Worked backprop step with y=0; finite difference | REWRITE | 4 | The same graph, weights and input as the worked step, so every number just flips sign (the solution says so). Good core, so rewrite with an input that activates both units: it shows zero-input weights getting no gradient, identical gradients for units in the same state, and a step that kills both units (the dead-unit pitfall of 5.4.2). Maths: 5.4.2. |
| 5.8 | PP | Prove mobility = 7 (rules); explain the exact-0 linear and tiny first-layer weights | REWRITE | 1 (mechanics), 2 | The first half is a game-rules proof already given in 0.2.2 (line 109), so cut it. The second half (live mask, zero input means zero gradient, Adam's geometric decay) is good chapter-5 material. Maths: 4.4.2, 5.4.2, 5.5.2, 5.7.2. The solution's figures (0.11 after 100 steps, 10^-99 after 5000) come from an unshown simulation. The exercise should say a short simulation is allowed. |
| 5.9 | PP | The fold in matrix form; match to export lines; σ=0 | CUT | 4 | The scalar fold is derived in 5.6.2 and 4.4.2, and σ=0 is answered in 4.4.2 and 5.7.3. The matrix form only changes notation. It also uses diagonal matrices and "right-multiplying by D⁻¹ scales columns", which A.6 does not cover (a small gap). |
| 5.10 | PP | Adam's first step ≈ η; constant gradient ⇒ constant step; tiny gradients | KEEP | — | Derives the property that defines Adam, and the chapter cites it (lines 459 and 463). Maths: 5.5.2. The geometric series sum is in A.1. The induction is elementary and not taught, acceptable. |
| 5.11 | code | Logit in all four seal states; which are impossible; extrapolation | KEEP | — | A real interpretation step (impossible inputs mean extrapolation). Maths: 5.2.2, 5.3.2, sigmoid in 4.2.2. |
| 5.12 | code | Script: active units, unit-step sensitivity per feature, trust in k_own; run test_mlp | REWRITE | 4 | The sensitivity part repeats 5.11's extrapolation lesson, and "run test_mlp and say what its first test checks" is pure run-and-report. Rewrite: compare the exact input gradient by backprop with the unit step. This teaches the chain rule to the inputs and piecewise linearity. Maths: 5.4.2 (chain rule; ∂u_j/∂a_k = W_jk), 5.2.2 (piecewise linear), A.3. |
| 5.13 | code | `cabal test` forward-pass tests; read a fixture row; netOutput == reference in GHCi | REWRITE | 4 | Run-and-report: prints OK and True. Rewrite with a prediction question that makes the student use 5.9: why bit-equality between the two Haskell passes but only 1e-9 against numpy. Maths: 5.9.2, 5.9.3. |

#### Rewrites and new exercises

**5.7 (REWRITE).** Take the tiny network of section 5.4.2 with the same weights ($w_{11} = 0.5$, $w_{12} = 0.25$, $w_{21} = -1$, $w_{22} = 0.25$, $b_1 = b_2 = 0$, $o_1 = o_2 = 0.5$, $c = 0$), but with the input $\mathbf{x} = (0, 4)$ and the label $y = 0$. (a) Run the forward pass. Which units are active? (b) Backpropagate: give $\delta_z$ and every gradient. Which weights get no gradient, and why? Why do the two hidden units get the same gradients although their weights differ? (c) Take one step with $\eta = 0.5$. Run the forward pass again on this input and on the chapter's input $(1, 2)$. What has happened to the hidden units, and what can they learn from these two examples at the next step? (d) Check $\partial L/\partial w_{12}$ by a central finite difference with step $10^{-3}$, keeping seven decimals.
*Solution gist:* (a) $u_1 = u_2 = 1$, both active. $z = 1$, $p = 0.7311$, $L = 1.3133$. (b) $\delta_z = 0.7311$. $\partial L/\partial o_1 = \partial L/\partial o_2 = \partial L/\partial c = 0.7311$. $\delta_{u_1} = \delta_{u_2} = 0.3655$. $\partial L/\partial w_{12} = \partial L/\partial w_{22} = 1.4621$ and $\partial L/\partial b_1 = \partial L/\partial b_2 = 0.3655$. $w_{11}$ and $w_{21}$ get 0 because $x_1 = 0$. The units' gradients depend on a unit only through $`\mathbf{1}[u_j > 0]`$ and $o_j$, which are equal here. (c) $w_{12} = w_{22} = -0.4811$, $b_1 = b_2 = -0.1828$, $o_1 = o_2 = 0.1345$, $c = -0.3655$. On $(0,4)$: $u_1 = u_2 = -2.107$, $p = 0.4096$, and the loss falls to 0.5270. On $(1,2)$: $u_1 = -0.645$, $u_2 = -2.145$. Both units are now inactive on both examples, so only $c$ can learn from them: one large step made the units dead (the 5.4.2 pitfall). (d) $L(+) = 1.3147242$, $L(-) = 1.3118000$, quotient 1.4621. *Maths taught in:* 5.4.2.

**5.8 (REWRITE).** Section 0.2.2 shows that the ball has exactly seven legal passes at the start of every complete move except the first, so the feature *mobility* is 7 in every training row. (a) Using sections 4.4.2 and 4.3.3 (the `live` mask), explain why the released model's linear mobility weight is exactly 0 in all four seal states. (b) The network's trainer replaces a zero spread by 1 when it standardises its inputs. Using section 5.4.2, show that the 64 first-layer mobility weights get no gradient from the data. (c) Their only gradient is the weight decay $10^{-4}\theta$ (section 5.7.2). Plain gradient descent at $\eta = 10^{-3}$ would shrink such a weight by about 0.13% in the roughly 12 770 steps up to the chosen epoch 26. Explain, with Adam's update (section 5.5.2), why the file's weights are instead below $10^{-270}$ and yet not exactly 0. (You may check with a few lines of Python that apply the update to one weight.)
*Solution gist:* The second half of the current solution. *Maths taught in:* 4.4.2, 5.4.2, 5.5.2, 5.7.2.

**5.12 (REWRITE).** Write a short script (numpy only) that loads `learn/runs/mlp-a/models/it08.json` with `mlp.check` and works on the running example (seal state 2, the features of section 5.3.3). (a) Count the active hidden units. (b) For each of the 15 features compute, by the chain rule of section 5.4.2, the exact derivative of the logit with respect to $x_k$: the linear weight $w_{s,k}$ plus $`\sum_j W^{(2)}_j\,\mathbf{1}[u_j > 0]\,W^{(1)}_{jk}`$. (c) Compare each with the change of `mlp.logits` when $x_k$ alone is raised by 1. For which features do (b) and (c) differ, and why? Which of these unit steps ask the network about an input that cannot occur?
*Solution gist:* 36 active units. Where (b) and (c) differ, the step of 1 switches some unit on or off: the network is piecewise linear, so the derivative holds only within a region (5.2.2). Raising `k_own` to 4 exceeds its cap of 3, and `k_attacked` = 1 contradicts the seal state "attacked", so both are extrapolations (as in 5.11). The numbers must be regenerated when the solution is written. *Maths taught in:* 5.4.2, 5.2.2, A.3.

**5.13 (REWRITE).** In the GHCi session of section 5.3.3, add `let Just net = mdNet Mlp.releaseModel` and evaluate `netOutput net s xs == netOutputReference net s xs`. Before you run it, predict the answer from section 5.9.3. Then explain why the project's tests may demand bit-for-bit equality between these two Haskell passes, while the test against numpy (`cabal test --test-options='-p "/forward pass/"'`, optional) allows a relative error of $10^{-9}$.
*Solution gist:* `True` (−1.8666331470234212 twice). The fast pass keeps the reference's order of sums, and the one-hot shortcut is exact (5.9.3). numpy's matrix product may add in another order (blocked or vectorised), and floating-point addition is not associative (5.9.2), so only near-equality can be required. *Maths taught in:* 5.9.2, 5.9.3.

**New 5.x (NEW, check yourself; to replace the five recall questions).** Section 5.6.2 says that if every hidden weight and bias started at zero, a ReLU network could learn only a constant. Suppose the 64 hidden units were sigmoids instead, everything else as in the project (output layer at 0, hidden layer at 0). Can the network now learn more than a constant, and how many different hidden units does it effectively have?
*Answer gist:* Every $u_j = 0$, so every $h_j = \sigma(0) = \tfrac12 \neq 0$. The output weights get the gradient $\delta_z/2$, all equal, so they stay equal. Then $\delta_{u_j} = \delta_z W^{(2)}_j \sigma'(u_j)$ is the same for every unit, so all units receive identical updates and stay identical forever (the symmetry argument of 5.6.2). The network learns more than a constant, but it is effectively one hidden unit: random initialisation, not the activation, breaks the symmetry. *Maths taught in:* 5.4.2, 5.6.2; sigmoid derivative in 5.2.2 table and 4.2.2.

#### Knock-on references
- docs/book/04-supervised-learning.md:97 and :823 — cite "exercise 5.8" for the mobility = 7 proof. Re-point to section 0.2.2 (00-preface-and-the-game.md:109) once the proof half of 5.8 is cut.
- docs/book/05-neural-networks.md:459 — "`[solution 5.10](…#exercise-510)` unrolls the recursion". 5.10 is kept; update the anchor if renumbered.
- docs/book/05-neural-networks.md:463 — "(exercise 5.10)". Renumber.
- docs/book/05-neural-networks.md:609 — "(exercise 5.8)" for Adam's geometric decay. The rewrite keeps it; renumber.
- docs/book/05-neural-networks.md:625 — "(exercise 5.8 asks you to prove why)" and "Exercise 5.8 explains …". Change the first to "section 0.2.2 proves why" and renumber the second.
- docs/book/05-neural-networks.md:894 — Sources: "derived: solution 5.10". Renumber.
- docs/book/05-neural-networks.md:903 — Sources: "derived: … (solution 5.8)". Renumber.
- docs/book/solutions/05-neural-networks.md:77 — the 5.9 solution cites exercise 5.8. It goes with the cut of 5.9.
- docs/book/solutions/05-neural-networks.md:171 — the 5.12 solution cites "exercise 5.11". Renumber.
- docs/book/solutions/05-neural-networks.md:239 — "Proof: a threshold on one weighted sum" is linked from 5.1.2 by anchor. It stays.
- docs/book/appendix-e-running-the-code.md:148 — "Exercise 5.13 runs some of the project's tests". With the rewrite the cabal test is optional, so adjust the wording or move the example to E.8.
- docs/book/appendix-e-running-the-code.md:178 — "exercises 5.11, 5.12". Renumber.
- docs/book/appendix-e-running-the-code.md:179 — "exercise 5.13 (`cabal test`, then GHCi)". Renumber and update what it needs.
- docs/book/appendix-f-solutions.md:21 — "5 (5.6–5.10) | 3 (5.11–5.13) | … GHCi for exercise 5.13". Update.
- docs/book/tools: no exercise references. `examples/ch05.py` 5.10–5.12 are worked examples.

#### Counts
KEEP 2, CUT 7, REWRITE 4, MOVE 0 (by level: CY CUT 5; PP KEEP 1 / CUT 2 / REWRITE 2; code KEEP 1 / REWRITE 2), plus 1 NEW check-yourself.

### Chapter 6 — Self-play and reinforcement learning

Subject: reinforcement learning by self-play: Monte Carlo value targets, the generation loop, the gate as a statistical test, non-transitivity, exploration, compute budget; TD and PUCT as theory. Mechanics exercises in this chapter: none.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 6.1 | CY | Why label for the side to move | CUT | 1,4 | Recall: 6.1.2 ("A game in these terms", "The value and the evaluation") and example 6.1 state it. |
| 6.2 | CY | What passing the 100-game gate shows | CUT | 4 | Recall of example 6.3 ("An equal candidate passes 18% of the time") and the pitfall in 6.4.3. |
| 6.3 | CY | In what sense the loop is RL | CUT | 4 | Recall of the last paragraph of 6.1.3 ("Reinforcement learning enters through where the labels come from"). |
| 6.4 | CY | Why random opening moves do not spoil labels | CUT | 4 | Recall: 6.6.2 says "The targets stay clean, since every labelled position is followed only by the policy's moves"; item 8 of the 6.2.3 excerpt walk-through says the same. |
| 6.5 | CY | Why control matches if every champion won a gate | REWRITE | 4 | Answer is the 6.4.3 pitfall almost word for word. Good core (gate vs control): rewrite into an inference about the stop rule `is_gain`/`stalled` (6.4.2), which the text describes but never puts to work. |
| 6.6 | CY | TD(0) target of a winning last move | CUT | 1,4 | Stated in 6.8.2 ("At the last step there is no flip: the target is the final reward alone"). |
| 6.7 | PP | Normal approximation of the two gates' false-promotion rates; n for a 2-SE bar | REWRITE | 4 | (a) and (b) are solved verbatim as the worked example of A.10 (appendix-a line 176, which even says "exercise 6.7"), so they are lookup; (c) is one line. Maths fine (A.10 continuity correction, A.11 SE). Good core: rewrite as a gate-design (power and sample size) problem, which 6.4.2 sets up but never asks. |
| 6.8 | PP | Continue the TD toy chain to game 4; MC after two games; when v̂(A) first changes | REWRITE | 4 | Game 4 and the MC part are repetition of example 6.10's arithmetic. The "when does v̂(A) change" part is the one insight, and the solution's answer ("one state per game") is already in the text. Rewrite to show TD's lower variance and bias, which 6.8.2 claims but does not show. Maths: 6.8.2 update rule; A.8 variance. |
| 6.9 | PP | Non-transitivity triple it12/it20/it21 by Elo, SE, two caveats | REWRITE | 4 | (a) and (b) repeat worked example 6.5 with other numbers; (c) repeats the caveat paragraph after it. Good core: make (c) quantitative with the delta method (3.6.2, A.4) and variances of independent sums (A.8), which shows that the "4.3 SE" of the naive reading shrinks to about 2.5. |
| 6.10 | PP | Cost of block A2, iterations per 2.5 h block, why no stronger champion | CUT | 1,2,4 | (a),(b) are one-line arithmetic on ledger numbers; (c) is recall ("it does not lift the plateau"). The budget objective is covered by worked examples 6.8/6.9. A better budget exercise (cost of the stricter gate per iteration) needs gate-game speeds the text does not give. |
| 6.11 | code | Run `test_loop -k gate…`, count tests, explain 4 assertions of `promoted` | CUT | 1,2,4 | "Run and report how many tests" is project trivia. The assertions are `100*55 >= 55*100` arithmetic, already explained in the excerpt walk-through of 6.4.2 (lines 1–3: "exactly 55 of 100 passes and 54.5 does not"). |
| 6.12 | code | Replay: best of 18 candidates against it04; P(best ≥ 214) under H0 | KEEP | — | Real inference (a maximum over many equal candidates, i.e. multiple comparisons) on committed data. Maths: binomial tail A.9, 6.4.2; 1−(1−α)^M in 3.7.2. Solution consistent. |
| 6.13 | code | Recompute the ledger: hours, cost, groups, FT share | CUT | 2,4 | Bookkeeping with no reasoning step; reproduces the table of example 6.9. |

#### Rewrites and new exercises

**6.5 (REWRITE, check yourself).** The loop's stop rule (section 6.4.2) calls a control match a gain only if its Elo lies above the upper end of the 95% interval of the last champion that gained, and stops after three control matches in a row without a gain. A control match is played after every second new champion, and its interval reaches about 70 Elo above its estimate. Ignore the noise in the estimates. If every new champion is truly 15 Elo stronger than the one before, does the loop stop? And if every new champion is 10 Elo stronger?

<details><summary>Answer</summary>
With +15 per champion, each control match is 30 Elo above the one before: +30 and +60 after the last gain are not gains, but +90 clears the +70 bar, so at most two misses in a row and the loop never stops. With +10 per champion, the control matches come at +20, +40 and +60: three misses, and the loop stops while still improving. Comparing with the last gain lets slow progress add up, but only progress faster than about a third of an interval's half-width per control match.
</details>

*Solution gist:* as above. *Maths taught in:* 6.4.2 (the rule and its excerpt), 3.5 (intervals).

**6.7 (REWRITE, pen and paper).** Design a gate with the normal approximation (A.10). (a) Check the table of example 6.4 at $p = 0.55$: approximate $P(k \ge 216)$ for 400 games with $k$ of mean $np$ and standard deviation $\sqrt{np(1-p)}$, using the continuity correction. (b) You want a gate that lets in an equal candidate at most 5% of the time and passes a candidate with $p = 0.55$ at least 80% of the time. Write the bar as a score $c$; the first condition gives $c = 0.5 + 1.645 \times 0.5/\sqrt n$, the second $c \le 0.55 - 0.8416 \sqrt{0.55 \times 0.45 / n}$. Find the smallest $n$ and the bar in points. (c) Compare with the project's stricter gate (400 games at 54%: 6% and 67%). What do the extra games buy?
*Solution gist:* (a) mean 220, sd 9.95, $`P(Z > (215.5 - 220)/9.95 = -0.45) = \Phi(0.45) \approx 0.674`$ (interpolating 0.6554 and 0.6915), against the exact 0.6749. (b) $\sqrt n = (1.645 \times 0.5 + 0.8416 \times 0.4975)/0.05 = 24.8$, $n \approx 617$ games, bar $0.5331 \times 617 = 329$ points (exact binomial: 0.054 and 0.810). (c) About 50% more games turn a 6%/67% gate into a 5%/81% one. Neither design makes a gate a measurement, so control matches are still needed. *Maths taught in:* A.9, A.10 (normal approximation, continuity correction, Φ table with 1.645 and 0.8416), A.11; power as $P(\text{pass} \mid p)$ in 6.4.2.

**6.8 (REWRITE, pen and paper).** A one-player toy game always goes $A \to B \to$ end. After $B$ it is won or lost with probability $\tfrac12$ each, independently of everything before (reward 1 or 0 at the end; $\gamma = 1$). (a) What are $v(A)$ and $v(B)$? (b) Give the Monte Carlo target and the TD(0) target for $A$, and the variance of each over games, taking $\hat v(B) = v(B)$. (c) Now suppose $\hat v(B)$ is stuck at 0.6. To what value does repeated TD(0) updating drive $\hat v(A)$, and to what value does Monte Carlo updating drive it? Name the bias and the variance in this example. (d) In example 6.10, after how many games does $\hat v(A)$ first change under TD(0), and why?
*Solution gist:* (a) both 0.5. (b) MC target $`G \in \{0, 1\}`$, variance 0.25. TD target $\hat v(B) = 0.5$, the same in every game, variance 0. (c) TD drives $\hat v(A)$ to 0.6 (bias 0.1, inherited from $`\hat v(B)`$). MC drives it to 0.5 on average (unbiased) but jumps by $\eta \times (\pm 0.5)$ every game. (d) Game 3: news travels one state per game. *Maths taught in:* 6.8.2 (the updates and the bias–variance remark), A.8 (variance of a Bernoulli variable).

**6.9 (REWRITE, pen and paper).** In the linear loop, it20 scored 59 of 100 against it12 in gate 20; in gate 21, it21 scored 58 of 100 against it20 and 45 of 100 against it12. (a) With the Elo model predict $R_{21} - R_{12}$ from the first two results, and convert the observed 45 of 100 into an Elo difference. (b) By the delta method of section 3.6.2, give the standard error in Elo of each of the three measured differences (100 games each). Treat the three matches as independent and find the standard error of "predicted minus observed". How many standard errors apart are the prediction and the observation? Compare with the 4.3 you get if only the 45 is treated as noisy. (c) Give one reason, other than noise, why even your answer to (b) overstates the evidence.
*Solution gist:* (a) +63.2 + 56.1 = +119.3; observed −34.9. (b) $g'(p) = 400/(\ln 10 \cdot p(1-p))$, so the SEs are 35.3, 35.2 and 34.9 Elo. The SE of the difference is $\sqrt{35.3^2 + 35.2^2 + 34.9^2} = 60.9$, and $154.2/60.9 = 2.5$ standard errors, not 4.3. (c) The triple was picked because it looks strange (multiple comparisons, 3.7.2); or the paired seeds make the games not independent (3.4). *Maths taught in:* 3.2.2 (Elo), 3.6.2 and A.4 (delta method), A.8 (variance of a sum of independent variables), 3.7.2.

#### Knock-on references
- appendix-a-mathematics.md:176 — the A.10 worked example says "(exercise 6.7)". If 6.7 is rewritten, drop the reference, or say "example 6.3".
- appendix-a-mathematics.md:202, :204 — Φ-table rows 0.9 and 1.55 are labelled "exercise 6.7 (a)/(b)". Relabel them (e.g. "the A.10 example"). The new 6.7 uses 1.645 and 0.8416, which are already rows; for Φ(0.45), add a row or let the student interpolate.
- appendix-a-mathematics.md:210 — "the gate's false promotions (exercise 6.7)". Reword.
- appendix-e-running-the-code.md:181 — row for exercise 6.11. Delete.
- appendix-e-running-the-code.md:182 — "exercises 6.12, 6.13". Make it 6.12 only, renumbered.
- appendix-f-solutions.md:22 — "4 (6.7–6.10) | 3 (6.11–6.13)". Update the counts and ranges after renumbering.
- 06-self-play.md:307 — "The exercises read the committed decisions instead." Still true (6.12).
- tools/examples/ch06.py — cites only worked examples, not exercises. No change.
- solutions/06-self-play.md — remove the sections for 6.10, 6.11 and 6.13, rewrite 6.7, 6.8 and 6.9, and renumber.

#### Counts
KEEP 1, CUT 8, REWRITE 4, MOVE 0 (by level: CY 0 keep / 5 cut / 1 rewrite; PP 0 keep / 1 cut / 3 rewrite; code 1 keep / 2 cut / 0 rewrite)

### Chapter 7 — Representations and features

Subject: what a representation keeps and loses (the floor on log-loss, refinement), raw versus designed input (the node matrix), symmetry, distance in moves, hidden proxies, the cost of a feature, offline versus in-play evidence. Mechanics exercises in this chapter: 7.7 part (a) (which passes bounce and who passes; tracing a bounce), 7.9 part (b) (counting stops up the empty board, including with free posts). Neither is the best candidate for the book's single mechanics exercise: both are sub-parts, and 7.9(b)'s "posts free" variant needs a long case argument about board geometry.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 7.1 | CY | Why no weight for `mobility`; why removing it keeps the floor | REWRITE | 4 | Both halves are stated in 7.1.2 ("Dropping a constant feature does not raise it either… That is why `mobility`…"). Good core (floor vs refinement): rewrite to a case the text does not state. |
| 7.2 | CY | Two things the node matrix tells, two it does not | CUT | 4 | Recall of the "What the matrix keeps / loses" lists in 7.3.2. |
| 7.3 | CY | Why calibrate on two known models first | REWRITE | 4 | Recall of the 7.3.3 pitfall. Good core (reading a decision rule): rewrite as an application of rule 3 to a hypothetical noisy result. |
| 7.4 | CY | Why resample games, not rows | CUT | 4 | Recall (7.3.3 rule 1; 3.5; 4.5.2). Already asked in chapters 3/4. |
| 7.5 | CY | μ = 1 / μ = 0 after a move | CUT | 4 | Recall of the two bullets of 7.5.2 ("A lower bound"). Its idea is folded into the 7.12 rewrite, where it does work. |
| 7.6 | CY | "Give two reasons the note offers" for offline vs play gap | CUT | 4 | Recall by construction ("the note offers"), quoted in 7.5.3 and 7.8.2. |
| 7.7 | PP | Three-pass triangle: bounces, node matrix, parity failure, uniqueness | REWRITE | 1 (part a: mechanics) | (a) is game mechanics (tracing a bounce). (b)–(d) are good: the handshake check, the parity exception and a short uniqueness argument. Drop (a). Maths: 7.3.2 (handshake, parity). |
| 7.8 | PP | Parameter counts of B64, C128 per game; why games, not rows | CUT | 1,4 | Same formula and arithmetic as worked example 7.2 with other numbers. (c) is recall of 7.2.2 ("the independent results number about the games"). |
| 7.9 | PP | μ ≤ δ−1; why μ = 4 on the empty board (and 5 with free posts); r and q | CUT | 1,4 (b: mechanics) | (a) is the one-line argument already in 7.5.2 item 1 of "Relative distances". (b) is board geometry (counting stops): mechanics, and the "posts free" variant needs a long case analysis whose final step defers to "the 0-1 search … confirms". (c) is 0/6 and 0/14. |
| 7.10 | PP | Linear model cannot form μ/N; logit effect at N = 40, 20; why linear gains, network not | REWRITE | 4 | (a) is a good, short proof of the interaction limit. (b) repeats example 7.8 at other N. (c) is close to the text's own "prediction" paragraph in 7.6.2. Keep (a) and (c); replace (b) with the sign-change computation, which forces using both fitted terms. Maths: A.3 partial derivatives. |
| 7.11 | PP | Apply rules 1–4 of 7.6.3 step by step; convert −0.00422 to gap share and Elo; two caveats | CUT | 4 | The 7.6.3 table already lists every quantity, threshold and verdict. The conversion is one division (the same as example 7.10), and the caveats are recall of 7.8.2. The reading-a-rule skill is kept in the 7.3 rewrite. |
| 7.12 | code | GHCi: node matrix + handshake; `moveRow` empty/running example; tally owner's μ over 134 moves | REWRITE | 4 | Pure reproduction of examples 7.3, 7.5 and 7.6 with no prediction. Good core: half of the "perfect separation" is a theorem from the lower bound of 7.5.2, which the student should prove before running. Maths: 7.5.2 and its proof in the solutions. |
| 7.13 | code | Run `gen.py`, `count.py`; check handshake, odd points, counts | CUT | 2,4 | Run and report: every number checked is printed in 7.3.2. The last question (value 0 means stuck) is recall of item 2 of "What the matrix keeps". A worthwhile variant (why 336 of 342 drawings are connected, i.e. separate closed cycles) would need Euler trails, which the book does not teach. |
| 7.14 | code | Script over `report.json`: recompute Δ and rules 1–3 | CUT | 4 | Mechanical re-derivation of the 7.5.3 table. Its verdicts are printed in the text, so "do they match" has no prediction step. |

#### Rewrites and new exercises

**7.1 (REWRITE, check yourself).** A 16th feature is added to the 15: a fixed pseudo-random hash of the whole position (the same position always gets the same number, and different positions almost always different numbers), which has nothing to do with who wins. What happens to the floor $L^\ast$ of section 7.1.2? What would you expect of a network's held-out log-loss on the 16 inputs, fitted on the project's 11 000 games?

<details><summary>Answer</summary>
The representation becomes finer, and in fact injective, so the floor falls to the lowest possible value: a model could in principle look up the true value of every position. But held-out positions are almost never training positions, so the hash says nothing about them. A network can only use it to memorise training rows, so its held-out loss stays the same or gets worse. The floor is not what we get (7.1.2, "But the floor is not what we get").
</details>

*Maths taught in:* 7.1.2 (injective, finer, the floor).

**7.3 (REWRITE, check yourself).** Under rule 3 of section 7.3.3 (X holds when the upper end of the interval of $D_X$ is at most $\Delta = 0.00283$), suppose a much noisier test had given B a difference of +0.00100 with interval −0.01000 to +0.01200. Does B hold? Would it under the rule "B holds unless its whole interval lies above 0"? Which rule rewards a noisy experiment?

<details><summary>Answer</summary>
Under rule 3, no: the upper end 0.012 is above 0.00283. Under the other rule, yes: the interval contains 0. That rule rewards noise, since the fewer the test games the wider the interval and the easier the pass. Rule 3 puts the burden on the new input, so a noisy result fails. That is also why the margin had to come from a calibration first.
</details>

*Maths taught in:* 7.3.3 (the rule), 3.5 and 3.7 (intervals, decision rules).

**7.7 (REWRITE, pen and paper).** From the empty 10 × 8 board, the ball goes from the kick-off point $(4, 5)$ to $(5, 4)$, then to $(4, 4)$, then back to $(4, 5)$, drawing three segments. (a) Give the node-matrix values of the three touched points and check the handshake count. (b) Where does the parity rule of section 7.3.2 place the ball, and why does it fail here? (c) Is there another set of drawn segments with the same node matrix? Argue from the values of the other points.
*Solution gist:* as the current solution's (b)–(d): all three are 6, $6 = 2 \times 3$; all counts are even (closed triangle), so the matrix cannot place the ball; the drawing is unique, since only the three mutual segments are available and each point needs two. *Maths taught in:* 7.3.2.

**7.10 (REWRITE, pen and paper).** (a) Show that no function $z = a\mu + bN + c$ equals $\mu/N$ for all $`\mu \in \{0, 1\}`$ and $`N \in \{1, 2\}`$. (b) The fitted linear model on the move features with $q$ has weight $w_q = 4.0881$ on `q_own` and $-0.1231$ on `m_own` (section 7.6.2). Find the total effect $\partial z/\partial \mu_{\text{own}}$ as a function of $N_{\text{free}}$, the value of $N_{\text{free}}$ at which it is zero, and, using $N_{\text{free}} + \text{ply} \approx 60$ in this data, roughly at which searched move that happens. What does the sign before and after mean for the side to move? (c) Why does this explain why $q$ helped the linear model but not the network?
*Solution gist:* (a) as now. (b) $4.0881/N - 0.1231 = 0$ at $N \approx 33$, about ply 27. Before it, a larger distance from one's own goal counts very slightly against the side to move; after it, increasingly for it. The feature acts as a clock-dependent weight. (c) as now. *Maths taught in:* A.3 (partial derivatives), 7.6.2.

**7.12 (REWRITE, with the code).** (a) Before running anything, use the lower bound of section 7.5.2 to prove that after each of the 119 unsafe moves of the running example (moves that let the owner score with its next move) the owner's $\mu$ to the goal it attacks must be 0. Which half of the "perfect separation" of section 7.5.2 is then a theorem, and which half is an empirical finding? What result would have broken the finding? (b) In GHCi over the library at the book pin (`cabal build lib:paper-soccer`, [section 2.2.2](../02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)), start from the session of section 4.2.3 and compute the node matrix of the running example (`B.nodeMatrix`) with its handshake check. Then compute the owner's $\mu$ after each of the 134 moves that do not end the game (`MoveFeatures.moveRow`, element 3), tallied separately for the 15 safe moves and the 119 others. Does the empirical half hold?
*Solution gist:* (a) An unsafe move leaves a real scoring route within one move, and $\mu$ is a lower bound on the stops of any real route, so $\mu = 0$ is forced. The finding is the other half: no safe move leaves $\mu = 0$. A safe move with $\mu = 0$ (a relaxed bounce route that is blocked in reality) would have broken it. (b) The current solution's session and output: 626 − 330 = 296 = 2 × 148; safe moves all $\mu = 1$, unsafe all 0. *Maths taught in:* 7.5.2 and its proof in the solutions file; 7.3.2.

**New 7.x (NEW, pen and paper).** A linear model on the node matrix alone has logit $z(s) = \sum_i w_i v_s(i) + b$ over the 99 points. (a) Show that averaging the logits of a row and its mirror image (section 7.4.2) gives again a linear model, with weights $\bar w_i = \tfrac12 (w_i + w_{\mathrm{mir}(i)})$. (b) Deduce that the averaged model depends on the matrix only through mirror-invariant inputs: the sum of each mirror pair and the value of each middle-column point. How many such inputs are there on the 10 × 8 board? (c) What does this say about the two remedies of section 7.4.2 and invariant features, for a linear model? Does the same hold for a network with a hidden layer?
*Solution gist:* (a) $\tfrac12(\sum_i w_i v_{\mathrm{mir}(s)}(i) + \sum_i w_i v_s(i))$ with $v_{\mathrm{mir}(s)}(i) = v_s(\mathrm{mir}(i))$; reindex. (b) There are 11 rows, each with 4 pairs and 1 middle point: 55 inputs instead of 99. (c) For a linear model, averaging is the same as building invariant features, which halves the inputs to learn. For a network, ReLU does not commute with averaging, so the averaged network is not a network on the 55 invariants. Averaging still forces invariance, but it does not reduce the parameters to learn. *Maths taught in:* A.5 (dot product), 7.4.2.

#### Knock-on references
- 07-representations.md:205 — the Figure 7.1 caption says "(Exercise 7.12)". It stays valid if the 7.12 rewrite keeps `B.nodeMatrix` (it does); renumber if numbers shift.
- 07-representations.md:407 — "the computation is Exercise 7.12". Still valid (renumber).
- 07-representations.md:548 — "(Exercise 7.10)". Still valid: the rewrite keeps part (a) (renumber).
- 07-representations.md:814 — the sources row "results (Exercise 7.14)". Remove the exercise reference when 7.14 is cut.
- 07-representations.md:820 — the sources row "the `cabal repl` session of Exercise 7.12". Keep (renumber).
- tools/examples/ch07.py:9, :136 — comments cite "Exercise 7.12". Renumber.
- appendix-e-running-the-code.md:183 — exercise 7.12 row. Keep (renumber).
- appendix-e-running-the-code.md:184 — "exercise 7.13 (`gen.py`, `count.py`); exercise 7.14 (`report.json`)". Delete.
- appendix-f-solutions.md:23 — "5 (7.7–7.11) | 3 (7.12–7.14) | GHCi (exercise 7.12); Python only for the others". Update the counts and ranges; the tools become GHCi only.
- solutions/07-representations.md — the "Proof: the 0-1 search and the lower bound" section is linked from 7.5.2 (line 388) and is not an exercise. Keep it whatever happens to 7.9; the new 7.12 relies on it.

#### Counts
KEEP 0, CUT 9, REWRITE 5, MOVE 0, NEW 1 (by level: CY 0 keep / 4 cut / 2 rewrite; PP 0 keep / 3 cut / 2 rewrite + 1 new; code 0 keep / 2 cut / 1 rewrite)

### Chapter 8 — Diagnosing a learned model

Subject: diagnosing a learned evaluation: label noise and the noise floor, Kendall's tau and the AUC, playouts as truth and teacher–student checks, split-half ceilings, learning curves and paired comparisons, auxiliary targets. Mechanics exercises in this chapter: none.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 8.1 | CY | Perfect model on v = 0.5 positions: log-loss ln 2 | CUT | 1,4 | Stated in worked example 8.3 ("A coin, v = 0.5, has H = ln 2: the log-loss of any prediction on a truly balanced position is at least that"). |
| 8.2 | CY | Which of tau, Pearson and AUC change under a sigmoid | CUT | 4 | Recall of "Invariance" in 8.2.2, which names the sigmoid. Only the AUC needs a small step, and the tau–AUC identity just above it supplies it. |
| 8.3 | CY | Why compare a scorer with one half of the playouts | REWRITE | 4 | Recall of "Like with like" in 8.4.2. Good core (the ceiling depends on noise): rewrite to ask what more playouts do to the ceiling and to the ratio, an inference the text does not state. |
| 8.4 | CY | Why step 0's pass did not justify search-score labels | CUT | 4 | Recall of "What it means" in 8.3.3 and its pitfall. |
| 8.5 | CY | Heads learned, value worse: how both | CUT | 4 | Recall of "What it means" in 8.6.3 and the last paragraph of 8.6.2. |
| 8.6 | PP | Derive E[ȳ(1−ȳ)]; late spread; n for binomial part = a tenth of the signal | REWRITE | 1,4 | (a) is derived in full in 8.1.2 (the displayed equation before the estimator). (b) is literally in the text ("Late: 0.1322 − 0.0050 = 0.1272, square root 0.357"). (c) is one line. Good core (the estimator): rewrite around its behaviour when there is no signal (the clipping at 0), which matters for the "balanced" rule. Maths: A.8, 8.1.2. |
| 8.7 | PP | Kendall tau-a and tau-b by hand with a tie; best single change | KEEP | — | The only practice of tau-b with ties (worked example 8.4 has none), a stated learning objective. (c) needs a little thought. Maths: 8.2.2. |
| 8.8 | PP | Floor, coin loss and share of signal for a half-0.2/half-0.8 set | REWRITE | 4 | Repeats worked examples 8.2/8.3 with other numbers. Rewrite to derive the general link "gain of a perfect model over a coin ≈ 2σ_v² ≈ half the share of signal" by Taylor (A.4), which ties together the two halves of 8.1.2. |
| 8.9 | PP | Gradient conflict toy: ΔL_v for three ω, threshold, relate to 8.6.3 | KEEP | — | Makes the first-order argument of 8.6.2 concrete and gives a non-obvious point: conflict slows learning before it harms it (ω < 5/3). Maths: 8.6.2, A.3, A.4, A.5. Consider adding "predict the sign before computing". |
| 8.10 | code | Run step 0 report; recompute the early correlation without forced positions | REWRITE | 4 | Run and report, and both numbers are printed in 8.3.3 and example 8.6. Good core (the forced-win trap): add a prediction about whether a rank measure (8.2) is carried by the 7 forced wins as much as Pearson is. |
| 8.11 | code | Run the 8.4 box; add the more-data fits as scorers; did more data close the gap? | CUT | 2,4 | The answer is printed in 8.5.3 ("more3-22: tau −0.022, −0.098 to 0.056"), so there is nothing to predict or interpret. |
| 8.12 | code | GHCi ranking with the linear loop's it24; compare AUCs; what the network gained | KEEP | — | New numbers not in the text and a genuine interpretation (data vs capacity). Maths: AUC 4.7.2, 8.2.2. Suggest adding "predict where it24's AUC will fall before you run". |

Maths gap noted (affects the chapter text, and 8.8 as written): 8.1.2 uses the law of total variance "from your probability course". It is not in Appendix A, which has total expectation only implicitly, through conditional expectation in A.8. Add it to A.8 (one line plus a proof sketch) or derive it in 8.1.2.

#### Rewrites and new exercises

**8.3 (REWRITE, check yourself).** The move-ranking study split 48 playouts per child into two halves and found a ceiling of 0.238. If it had used 192 playouts per child (two halves of 96), would the ceiling rise or fall? Would the ratio $\tau/\bar\tau^\ast$ of a scorer that knew the true order rise or fall? What does that tell you about comparing ratios to the ceiling between studies?

<details><summary>Answer</summary>
Each half would be less noisy, so each pair's chance $p$ of being ordered the true way rises. The ceiling, a sum of $(2p-1)^2$ terms, rises. A perfect scorer's tau, a sum of $(2p-1)$ terms, also rises, but more slowly, so its ratio to the ceiling falls towards 1. A ratio to the ceiling depends on the number of playouts, so ratios from studies with different playout counts cannot be compared directly.
</details>

*Maths taught in:* 8.4.2 ("A perfect scorer is above the ceiling").

**8.6 (REWRITE, pen and paper).** (a) Show that $E[\bar y(1 - \bar y)] = v(1-v)(n-1)/n$ is what makes the estimator $\hat\sigma_v^2 = \widehat{\mathrm{Var}}(\bar y) - \overline{\bar y(1-\bar y)}/(n-1)$ of section 8.1.2 unbiased. Assume that every one of $m$ positions is worth exactly $v = 0.5$, and use the fact that the sample variance with divisor $m - 1$ has expectation $\mathrm{Var}(\bar y)$. Show that the unclipped estimate then has expectation 0. (b) The code sets a negative estimate to 0 before taking the square root. Explain why, when the true spread is 0, the reported $\hat\sigma_v$ is nevertheless above 0 on average. Why does the rule "balanced if the upper bound of the spread is at most 0.10" need a bar above this level? (c) How many playouts per position would make the binomial part of a 50/50 position's variance a tenth of the early signal variance, 0.0250?
*Solution gist:* (a) $E[\widehat{\mathrm{Var}}] = 0.25/n$ and $E[\overline{\bar y(1-\bar y)}/(n-1)] = 0.25 \cdot \tfrac{n-1}{n}/(n-1) = 0.25/n$, so the difference is 0. (b) $\max(X, 0) \ge X$ and is positive whenever $`X > 0`$, which happens with positive probability, so $`E[\max(X, 0)] > 0 = \max(E[X], 0)`$; the square root keeps it positive. With few positions, a balanced group shows a small spurious spread, and the bar must sit above it. (c) $n = 100$. *Maths taught in:* A.8, 8.1.2, 8.1.3 (the code and `ddof=1`).

**8.8 (REWRITE, pen and paper).** (a) For a position worth $v = 0.5 + s$, use a second-order Taylor expansion of the binary entropy $H$ about 0.5 (A.4) to show $\ln 2 - H(0.5 + s) \approx 2 s^2$. (b) Deduce that for positions whose true values average 0.5 with spread $\sigma_v$, the most a perfect model can gain over a coin, $E[\ln 2 - H(v)]$, is about $2\sigma_v^2$, which is half the share of signal of section 8.1.2. (c) Check against the project's early positions ($\sigma_v = 0.158$; exact gain 0.0508, example 8.3) and against a set half at 0.2 and half at 0.8 (exact gain 0.1927). Where is the approximation worse, and why?
*Solution gist:* (a) $H'(v) = \ln\frac{1-v}{v}$, zero at 0.5; $H''(v) = -\frac{1}{v(1-v)} = -4$ at 0.5; so $H(0.5+s) \approx \ln 2 - 2s^2$. (b) Average over positions: $`2\,\mathrm{Var}(v)`$; the share of signal is $\sigma_v^2/0.25 = 4\sigma_v^2$. (c) 0.0499 against 0.0508; 0.18 against 0.1927. The approximation is worse for large $s$, where the higher-order terms of the expansion are no longer small. A share of signal of 0.10 caps the possible gain at about 0.05 nats. *Maths taught in:* A.2 (derivatives of ln), A.4 (Taylor), 8.1.2.

**8.10 (REWRITE, with the code).** (a) Before running anything: step 0's Pearson correlation on the 100 early positions was carried by 7 forced wins (section 8.3.3). Would Kendall's tau-b of the same scores against the same win rates be carried by them as much? Argue from how each measure weighs one extreme point (sections 8.2.2 and 8.3.2). Bound how many of the $`100 \times 99/2 = 4\,950`$ pairs involve a forced position. (b) Run the step-0 command (numpy only, about 2 seconds):
```bash
E=.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early
S=.ai/specs/research/2026-12-13-search-score-step0
python3 learn/early_positions.py teacher $E/playouts.csv $E/report.json \
    200000=$S/score-200k.csv 1000000=$S/score-1m.csv --sample $S/a128-sample.npz
```
and note the early correlation with and without the forced positions at 200 000 nodes. (c) In a few lines of Python, read `score-200k.csv` and the BotFirst rows of `playouts.csv` and compute Pearson's $r$ and tau-b (you may import `kendall_tau_b` from `learn/early_positions.py`) on all 100 early positions and on the 93 open ones. Which measure fell more, and does that match your prediction?
*Solution gist:* (a) Pearson weighs each point by its squared distance from the mean, so 7 points at (1, 1) dominate when the rest are near 0.5. In tau-b each pair counts once: the forced positions are in at most $7 \times 93 + 21 = 672$ of 4 950 pairs (about 14%), so they can lift tau by at most about 0.27 and usually by less. (b) 0.649 and 0.084 (as now). (c) The solution writer must compute it; the expected pattern is a smaller absolute drop for tau, with both near 0 on the open positions. The playout win rates have many ties at 24 playouts, which is why tau-b is needed. *Maths taught in:* 8.2.2 (tau-b, Pearson), 8.3.2 (the trap), A.8 (correlation).

#### Knock-on references
- appendix-e-running-the-code.md:185 — "exercise 8.12". Keep (renumber).
- appendix-e-running-the-code.md:186 — "exercises 8.10, 8.11". Make it 8.10 only (renumbered).
- appendix-f-solutions.md:24 — "4 (8.6–8.9) | 3 (8.10–8.12) | NumPy; GHCi for exercise 8.12". Update the counts and ranges.
- solutions/08-diagnosing-a-model.md:3 — the preamble cites "(Exercise 8.12)". Renumber.
- 08-diagnosing-a-model.md:689 — "The exercises recompute statistics; they never replay games." Still true.
- tools/examples/ch08.py — no exercise references.
- appendix-a-mathematics.md — no references to chapter 8 exercises. If the law of total variance is added to A.8, add "Used in: 8.1.2" there.

#### Counts
KEEP 3, CUT 5, REWRITE 4, MOVE 0 (by level: CY 0 keep / 4 cut / 1 rewrite; PP 2 keep / 0 cut / 2 rewrite; code 1 keep / 1 cut / 1 rewrite)

### Chapter 9 — Experimental design: where does the bot lose?

Subject: causal questions, confounding and interventions; factorial ablations and interactions; the operating point; jittered replays and cause profiles; pricing knowledge in doublings of search. Mechanics exercises in this chapter: none.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 9.1 | CY | Do long lost games (60 vs 28 moves) show that length causes losses? | CUT | 4 | Recall. Worked example 9.1 says it in so many words ("It does not say that long games *cause* losses (how balanced the position is can make a game both long and risky), nor when the lost games went wrong"). The rewritten 9.2 covers the skill with a confounder the student must find. |
| 9.2 | CY | Why does measurement 1 have no selection bias, while comparing observed deep and shallow searches would? | REWRITE | 4 | The last paragraph of 9.1.2 gives the answer almost word for word ("a search reaches great depth mainly in simple positions"). The core (spot a confounder in an observed comparison, name the bias term, design the intervention) is worth keeping, but on a case the text does not solve. See below. Maths: 9.1.2. |
| 9.3 | CY | What do 16 jitter-0 replays show, and why is that useless? | CUT | 4 | Recall of 9.4.1 ("a lost game replayed from any of its positions is the same lost game … the cause of every loss would be 'move 0'"). The "Run it yourself" box and 9.12(a) show the same thing again. |
| 9.4 | CY | Profile at k = 0 (0.298) is below the baseline (0.335): mistake by level 5? | CUT | 4 | Recall. The text says it three times: 9.1.2 last paragraph, 9.5.1 ("lost games … tend to have started a little worse"), 9.5.2 ("If the game opens with random passes … start below the baseline"). The answer even quotes the formula. |
| 9.5 | CY | Why can't +121 and +119 alone show 1M is no stronger than 500k? | CUT | 2,4 | Recall of the first bullet after the 1b verdict in 9.3.3. It also duplicates 10.8, which handles the same point better (the covariance argument). Keep it in one place, in chapter 10 (rewritten 10.8). |
| 9.6 | CY | Why add the retreat bot as a control rather than a stronger self? | CUT | 4 | Recall of 9.6.3 and the closing pitfall ("A stronger copy … cannot reveal the blind spots they share"). |
| 9.7 | PP | (a) Re-derive E[μ_k \| Y=0]; (b) the won-games profile; (c) Var(μ_20) and the won profile at k=20; (d) the most doubtful assumption | REWRITE | 4 (part a) | (b)–(d) are good. They extend the derivation, give a number that can be checked, and make the student judge the model. (a) only copies the step-by-step derivation the text already gives in 9.5.2. Drop (a), and add the mixture check that the solution already contains. Maths: conditional expectation A.8, tower rule and indicator in 9.5.2 (also 6.x Bellman derivation), variance identity A.8. |
| 9.8 | PP | (a) Elo of B = 18 and B = 3 of 60, checking the note's 150–470 gloss; (b) false-flag probability at B ≥ 14; (c) Elo without the two gift seeds | KEEP | — | Good. (a) catches a real error in the note (3/60 is about 510 Elo, not 470). (b) is the core: the false-alarm rate of a committed flag, and why the normal approximation understates a skewed binomial tail. (c) applies 3.4.2 (one-move pairs carry no information). Maths: Elo from a score 3.2.2; binomial A.9; normal and Φ table A.10; the continuity correction A.10 (line 174) and exercise 6.7. The solution also quotes an exact binomial tail of 0.024, computed by machine. Fine as a remark, but a reader cannot check it by hand. |
| 9.9 | PP | Retreat ablation: (a) averaged guard effect and why it describes no bot; (b) SE of I if the fourth cell were played; (c) games per cell for SE 0.10 | KEEP | — | The only exercise on the chapter's factorial-design core (9.2.2). (a) gives the insight that a main effect under an interaction describes no real setting. (b) shows the cost of playing a cell that symmetry gives exactly. (c) is sample-size planning. Maths: 9.2.2, 3.1.2, A.8 (variances of independent variables add). |
| 9.10 | PP | Delta-method half-width for 380 games at 0.5316; compare with the bootstrap; why they differ | CUT | 2,3,4 | (a) repeats the 3.6.2 worked example with another p. (b) is a subtraction. (c) is chapter 3 and 11 material (clustering, design effect), not experimental design, and the solution leans on chapter 11, section 11.3 ("effective number of independent units"), which comes *later*. Crit. 3 is only partly met: 9.3.3 mentions the 60 openings, but the design effect is taught in 11.3.2. |
| 9.11 | code | Run analyse.py, check the note's table; change the budget list, find the balance; explain why 100 808 isn't the equivalent budget | REWRITE | 2,4 | As written it is "run and report". (a) diffs against a committed file. (b) finds 250 000, which the text already states. (c) is recall of the paragraph after the probe table in 9.3.3 ("That is why a budget well above 100 808 is needed"). The data can teach the chapter's operating-point lesson ("operating points move"), because the logs record cumulative milliseconds per iteration. So a 0.5 s or 2 s clock can be simulated. See below. Maths: 9.3.2. |
| 9.12 | code | Small match, jitter-0 replays, jittered replays: (a) explain fp0.csv; (b) compute the profile and baseline; (c) why is it nearly useless? | REWRITE | 4 | (a) is shown verbatim in the "Run it yourself" box of 9.4.3 and was asked again in 9.3. (b) is arithmetic. (c) has a genuine reasoning step (precision), but only qualitatively. Rewrite so the student bootstraps over the lost games, as the committed rule does, and sees why four losses cannot decide a cause point. Maths: bootstrap 3.5.2, A.12; the √n law A.11; the clustered bootstrap over games 9.5.2. |
| 9.13 | code | Python over the retreat-probe CSV: games, mean length, lengths of the retreat bot's wins, Elo | CUT | 2,4 | Recomputes three numbers the text already gives (mean 25, wins of 50–58 moves, +325, the last also in worked example 9.9). The answer can be checked against the text, and nothing is inferred. Project trivia. |

#### Rewrites and new exercises

**9.2 (REWRITE, check yourself).** In the release match of chapter 10, the old build fell back four times to its emergency path when a first iteration ran out of time (section 10.6.3, the hard cap of section 1.7.3). Suppose that, over many server games, the games in which level 5 used the emergency path at least once were lost more often than the others. A colleague concludes that the emergency path costs level 5 games. Using the decomposition of section 9.1.2, name the term that can make this comparison misleading and say which way you expect it to push. Then describe an experiment that measures the effect of the emergency path itself.

*Answer gist:* The difference is the effect on the treated plus the selection bias E[Y(0) | T=1] − E[Y(0) | T=0]. The positions that trigger the fallback are those whose first iteration is expensive: wide, tactical, crowded positions. Level 5 would also do worse in them *without* the fallback, so the bias is negative and makes the fallback look more harmful than it is. The confounder is the kind of position. Experiment: take the positions where the fallback fired and play on from each twice, once with the fallback and once with the first iteration allowed to finish (by node count, both seeds fixed), or with jittered replays as in 9.4, and compare. This plays the same unit both ways, as in 9.1.2. *Maths taught in:* 9.1.2.

**New 9.x (NEW, check yourself).** An ablation starts from a full system with parts A and B. Removing A alone changes the score by +0.01, and removing B alone by −0.02, both well within the noise. Can you conclude that neither part matters? What cell of the 2 × 2 design would you play, and what result would show that you were wrong?

*Answer gist:* No. The ablation measures each part's effect with the other part *on* (9.2.2), and says nothing about the cell with both off. If A and B do the same job (redundancy), each covers for the other: removing one costs nothing, removing both costs a lot. That is a large interaction, I = μ11 − μ10 − μ01 + μ00, with μ00 far below the others. Play the both-off cell; a score well below the full system's, beyond about √2 times the noise of a single effect, shows the interaction. *Maths taught in:* 9.2.2.

**9.7 (REWRITE, pen and paper).** Section 9.5.2 derived the expected profile of the *lost* games, E[μ_k | Y = 0] = p_0 − Var(μ_k)/(1 − p_0). (a) Derive in the same way the expected profile of the *won* games, E[μ_k | Y = 1], and check that the two profiles, weighted by how often a game is won and lost, average to the baseline p_0. (b) From measurement 2b's gap at k = 20 (0.133, baseline 0.335), compute Var(μ_20) and the expected profile of the won games at k = 20 under the same assumption. Why is the won profile further from the baseline than the lost one? (c) Which assumption of the derivation is most doubtful for measurement 2b, and in which direction would its failure most likely move the measured profile?

*Solution gist:* (a) E[μ_k | Y=1] = E[μ_k Y]/p_0 = E[μ_k²]/p_0 = p_0 + Var(μ_k)/p_0, and p_0(p_0 + V/p_0) + (1−p_0)(p_0 − V/(1−p_0)) = p_0. (b) Var = 0.133 · 0.665 = 0.0884. The won profile is 0.335 + 0.0884/0.335 = 0.599. It is further away because wins are the rarer class (p_0 < ½): the same variance is divided by the smaller probability. (c) The original games had no jitter, so the replays measure a different process. If jitter helps the weaker side, the profile sits too high and the gaps too small; the order along k probably survives (as in the existing solution). *Maths taught in:* 9.5.2 (indicator, tower rule, conditional expectation given an event), A.8.

**9.11 (REWRITE, with the code).** The clock probe's logs (`.ai/specs/research/2026-12-14-where-it08-loses/probe/clock/*.csv`) record, for every iteration of every move, its depth, its cumulative nodes and its cumulative milliseconds (`depth:nodes:ms`). The committed script `probe/analyse.py` finds the node budget whose depth balances that of the one-second clock (about 250 000). (a) Before running anything, predict the equivalent budget of a 0.5 s clock and of a 2 s clock. (b) Copy the script and change it so that the clock's depth on a move is the deepest logged iteration whose milliseconds are at most T, instead of the played depth. Find the balance point for T = 500, 1000 and 2000 ms. (c) Compare with your prediction and with the later estimate (section 9.3.3, Correction) that after a 2× faster engine a one-second move spends about 500 000 nodes. What does this say about re-measuring an operating point? Name one reason why the 2 s figure from these logs is less trustworthy than the 1 s one. (Runs in a second; no build needed.)

*Solution gist:* The balance points come out near 125 000 (0.5 s), about 250 000–275 000 (1 s; 11.8% shallower against 11.7% deeper at 250 000) and about 500 000–525 000 (2 s). The equivalent budget scales nearly in proportion to the time, so a twice-as-fast engine on the same clock should sit near 500 000, which agrees with the later estimate. An operating point is a rate times a time and must be re-measured when either changes. Caveats: the probe stopped searches at 3 s, so iterations that would have finished just after 2 s are partly unobserved. And all the positions come from 1 s games, whereas a 2 s player would reach other positions. *Maths taught in:* 9.3.2 (the shallower/deeper shares and the balance), 1.7.

**9.12 (REWRITE, with the code).** Build `bot-tune` as in Appendix E, set `BT` in the repository root as in the "Run it yourself" box of section 9.4.3, and in an empty directory run

```bash
$BT tournament t.csv --first 9 --seeds 10 search:5000 search:20000 +RTS -N2 -RTS
$BT from-positions fp.csv t.csv --loser search:20000 --losses 4 --ks 0,10,20,30 --games 8 --jitter 0.15 +RTS -N2 -RTS
```

(a) From `t.csv` compute the baseline of `search:20000`. From `fp.csv` compute its profile, the mean result at each k. (b) Write a few lines of Python that bootstrap the profile *over the lost games*, as the committed rule of section 9.5.2 does. Draw the 4 games with replacement, keep each game's rows at all its k, and repeat 2 000 times. Report the 95% interval at each k, and apply the cause-point rule. (c) Explain why the interval is so wide even though there are 32 replays per point. From the spread of the per-game win rates at k = 10, estimate how many lost games you would need for a half-width of 0.05.

*Solution gist:* Baseline 11/20 = 0.55. Profile 0.156, 0.156, 0.031, 0.0 at k = 0, 10, 20, 30 (existing solution). The bootstrap over 4 clusters gives intervals of several tenths, so the rule can report almost anything, and a resample can even contain one game four times. The replays inside one game are correlated (same position), so the game is the unit, not the replay. The effective sample size is 4, not 32. With between-game standard deviation s, the half-width is about 1.96 s/√n_L, so n_L ≈ (1.96 s / 0.05)². For s around 0.2 that is about 60 games, which is why measurement 2b's 30 losses was a minimum, not a luxury. *Maths taught in:* 3.5.2 and A.12 (bootstrap), A.11 (√n), 9.5.2 (the game as the cluster).

**New 9.y (NEW, pen and paper).** Section 9.6.2 priced knowledge in doublings of search: on a clock, a new evaluation that gains D_K Elo at a fixed node budget and makes each node ρ times as expensive is expected to gain D_K − Δ_2 log_2 ρ. (a) A proposed evaluation gains +40 Elo at a fixed node budget but costs 1.35 times as much per node. With Δ_2 = 119, is it worth having on the clock? What is the largest cost ratio ρ at which it would break even? (b) Section 9.3.3 reports that the gain per doubling "looks spent" above about 500 000 nodes, and after the speed programme level 5 plays at about 500 000. Suppose the local exchange rate there is only Δ_2 = 20. Redo (a). (c) What does the comparison say about when a project should turn from speed to knowledge? Which assumption of the formula would you test first, and with which design from section 9.2?

*Solution gist:* (a) 119 · log_2 1.35 = 119 · 0.433 = 51.5 Elo of lost search, so the net is 40 − 51.5 = −11.5: not worth it on the clock. Break-even at ρ = 2^(40/119) = 1.26. (b) 20 · 0.433 = 8.7, net +31.3; break-even ρ = 2^2 = 4. (c) The price of knowledge is the local slope of Elo in log-nodes. Where search saturates, knowledge becomes cheap, so the project's order (speed first, then the opening and evaluation) follows from the measured slopes. The formula assumes no interaction between evaluation and search (the same Δ_2 for both evaluations). Test it with a 2 × 2 design: {old, new evaluation} × {B, 2B nodes}. The interaction is the difference of the two doubling gains (9.2.2). *Maths taught in:* 9.6.2, 9.2.2, A.1 (logarithms).

#### Knock-on references
- docs/book/09-where-does-the-bot-lose.md:201 — "(Exercise 9.11)": keep the reference (9.11 stays, rewritten), but update the number if the cut check-yourself questions shift the numbering.
- docs/book/09-where-does-the-bot-lose.md:354 and :356 — cite Exercise 9.12 ("the box below, and Exercise 9.12"; "Exercise 9.12 runs the tool on a match you play yourself"). Still true of the rewrite; renumber.
- docs/book/09-where-does-the-bot-lose.md:619 (current 9.12 text) — refers to the "Run it yourself" box. The rewrite drops the jitter-0 run that duplicated the box.
- docs/book/appendix-f-solutions.md:25 — row for chapter 9: "4 (9.7–9.10) | 3 (9.11–9.13) | … bot-tune … for exercise 9.12". Update the counts and ranges (pen and paper: 9.7, 9.8, 9.9 plus new 9.y; code: 9.11, 9.12; 9.10 and 9.13 cut) and the exercise number.
- docs/book/appendix-e-running-the-code.md:187–188 (section E.9) — "exercise 9.12 (`tournament`, `from-positions`)" and "exercise 9.11 (`analyse.py`); exercise 9.13 (the retreat-bot probe)". Remove 9.13, renumber, and update the run time for the rewritten 9.12 (no jitter-0 run, plus a short Python bootstrap).
- docs/book/solutions/09-where-does-the-bot-lose.md — headings for 9.7–9.13. Delete 9.10 and 9.13, rewrite 9.7 (drop part a), 9.11 and 9.12, and add new 9.y.
- docs/book/tools/worked.py, tools/examples/ch09.py — no exercise citations found (grep for "xercise" and "9.N" patterns).

#### Counts
KEEP 2, CUT 7, REWRITE 4, MOVE 0 (by level: CY cut 5, rewrite 1 / PP keep 2, cut 1, rewrite 1 / code cut 1, rewrite 2). NEW 2 (1 CY, 1 PP).

### Chapter 10 — Search versus knowledge: speed is strength

Subject: what speed is worth (Elo per doubling), benchmarks, profiles and Amdahl's law, behaviour-preserving optimisation (identity checksum, floating point), runtime/GC settings, comparing a benchmark's prediction with a match. Mechanics exercises in this chapter: none.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 10.1 | CY | Why does a behaviour-preserving speed-up need no match at a fixed node count? | CUT | 4 | Recall of the end of 10.4.1 ("so it needs no match; on the clock its only effect is more nodes per second") and of the Key idea box of 10.1.1. |
| 10.2 | CY | Which rate did the release rule use, and why is it lower than the median? | CUT | 4 | Recall of 10.2.2 ("The project's rule fixed the total rate … on this corpus … well below"). The useful inference (which summary moves when only slow positions get faster) goes into the rewritten 10.11, where the student has the per-position data. |
| 10.3 | CY | Forward pass: 19% share, 2% gain; two reasons | CUT | 4 | Both reasons are stated in the text: 10.4.3 ("only the lists, the copy and the vectors went"; "the thousand multiply-adds per leaf remain") and 10.3.2 (profiling stops inlining). |
| 10.4 | CY | Why was `-N1` ruled out? | CUT | 4 | Recall of the first bullet of "What it means" in 10.5.3 and of the pitfall that follows. |
| 10.5 | CY | Why interleave the before and after runs? | CUT | 4 | Recall of 10.2.1, point 3 ("Drift … The project interleaves the runs"). |
| 10.6 | PP | (a) Derive Amdahl; (b) bounds for 41% and 37%; (c) the generator's impossible μ | REWRITE | 4 | (a) repeats the derivation of 10.3.2 line for line. (b) is two one-line divisions. The resolution in (c) is already given in 10.4.3 (corrected share 0.180, bound 1.22), though finding μ ≈ 4 is new. Keep (c). Add a forward-looking question that teaches the main Amdahl lesson: shares grow as the others shrink, so the next target changes. Maths: 10.3.2. |
| 10.7 | PP | (a) log of a product = sum; (b) five Elo gains in a table; (c) Δ_2 implied by +22 and +167 | CUT | 4 | (a) is one line of A.1, already stated in 10.1.2 ("speed-ups multiply and their Elo gains add") and in the composition paragraph of 10.3.2. (b) is five evaluations of 119·log_2 q, and worked example 10.8 already gives 1.040 doublings. (c) is one division, and 10.1.3 already draws the conclusion ("The gain is not a straight line in log_2 B"). |
| 10.8 | PP | (a) SEs from the 1b intervals; (b) why the independent formula fails for +121 vs +119, and in which direction | REWRITE | 4 (part a) | (b) is the best exercise in the chapter's statistics. It is the only place where the covariance of two ratings against one anchor is worked through, and the direction (positive covariance, smaller true SE) is not stated in the text. (a) repeats worked example 10.10. Make (b) quantitative, so the student sees that even a generous correlation leaves "spent" unproven. Maths: A.8 (covariance), 10.6.2, 3.5.3. It replaces 9.5, which was cut. |
| 10.9 | PP | Signed zeros: the old computation vs "sum plus w_s" when w_s = −0; which line guards it | KEEP | — | Makes the exactness argument of 10.4.3 concrete on the one case the text names but does not compute. The student finds +0 against −0 and sees why the `ws /= 0` guard is needed. This is the chapter's subject (behaviour-preserving optimisation), and the student could not get it by re-reading. Maths: 10.4.2 (signed-zero rules). The solution also uses 1/(±0) = ±∞, which the book does not teach. Harmless, but either add one sentence to 10.4.2 or mark it in the solution as an aside. |
| 10.10 | PP | Ratio of medians, worst and best pairings and spreads for the `-N` runs; median of paired ratios; why prefer the ratio of medians | CUT | 4 | Worked example 10.3 with different numbers: the student only substitutes into formulas. The closing "why" is answered by 3.7 (commit the summary first) and by the text's "With r = 3 a median ignores one unlucky run". |
| 10.11 | code | 20-position bench, diff against the reference; which positions ended early and why; rerun at search-access | REWRITE | 2,4 | Mostly "run and report". The only inference is reading mate scores (chapter 1 recall), and the search-access rerun is a pure repeat. The run prints per-position nodes and times, which is exactly the data for the chapter's point about total versus median rate. Rewrite around that. Maths: 10.2.2 (weighted harmonic mean). |
| 10.12 | code | Python FNV-1a over the three references; change one node and recompute | CUT | 4 | Implements a formula fully specified in 10.4.2, checks it against checksums printed in the text, and observes the stated property ("the checksum becomes a practically unrelated 64-bit value"). No prediction or interpretation step. Worked example 10.6 already traces the hash by hand. |
| 10.13 | code | Bench at `-N`, `-N -A64m`, `-N1` with `-s`; read the GC statistics; does the checksum change? | REWRITE | 4 | As written it is "run and read". Real reasoning is available in the output. `-N1` makes about as many collections as `-N` (4 317 vs 4 315) yet spends less GC time. That separates "how often" (area) from "how dear" (parallel wake-up), the two factors of 10.5.2. Add a prediction step and that question. Maths: 10.5.2, Amdahl 10.3.2. |
| 10.14 | code | Python over the committed `.prof`: individual time by module; inherited time and entries of five cost centres | REWRITE | 4 | It reproduces the shares of Figure 10.2, so most of it can be checked against the text. Reading a cost-centre tree is a stated learning objective, and the entries column allows an inference the text does not make: the cost per call, and hence where the next rewrite should go. Add that step. Maths: 10.3.2 (individual vs inherited, ticks), worked example 10.5. |

#### Rewrites and new exercises

**New 10.x (NEW, check yourself).** You run the release benchmark on your laptop and both builds' total rates come out 40% lower than on the project's development machine, with the same ratio, 2.05. Is the faster build still worth about +123 Elo to level 5 on a one-second clock on your laptop? Argue from section 10.1.3 and the operating point of section 9.3. Could it be worth *more* than on the server?

*Answer gist:* The speed-up ratio carries across machines ("only ratios carry", 10.2.3), but the Elo it buys depends on where the clock puts the budget. On the laptop a one-second move buys about 0.6 times the server's nodes. Before the speed-up that is about 0.6 × 250 000 = 150 000 nodes, after it about 300 000: the region where a doubling was measured to be worth a lot. On the server after the programme the budget is about 500 000, where the gain "looks spent". So the same 2.05× can be worth more on a slow machine than on a fast one. Under the straight-line model the gain would not depend on the budget at all (B cancels in 10.1.2), and this is exactly where that model fails. *Maths taught in:* 10.1.2, 9.3.

**10.6 (REWRITE, pen and paper).** Use the profile's shares (section 10.3.3) and the step ratios of the table in section 10.4.3. (a) The generator step gave 1.156, but the profile gave the generator's own work only 13% of the time. Show that no speed-up of that work, however large, could give 1.156 at a 13% share. Then use the share corrected for the earlier steps (0.180, section 10.4.3) to find how many times faster the generator's own work must have become. (b) Assume each step removed time only from its own part. How much of the original time did step 2 remove from the forward pass, and what share of the *final* build's time does the forward pass now take (the final build runs in 1/2.056 of the original time)? Use the profile's 19.3% for the forward pass. (c) What is the Amdahl bound now for making the forward pass free? With the rule of thumb, what would that be worth in Elo? (d) The table step removed more time than its own 7.5% share, so the assumption of (b) is false for at least one step. Which way does that bias your answer to (b)?

*Solution gist:* (a) The bound is 1/0.87 = 1.149 < 1.156, which would need μ < 0. With share 0.180: 0.82 + 0.18/μ = 1/1.156 = 0.865, so μ ≈ 4.0. (b) Step 2 removed T_1(1 − 1/1.020) = 0.8636 · 0.0196 = 0.0169 of the original time. The forward pass keeps 0.193 − 0.017 = 0.176, against a total of 0.486, a share of about 0.36. (c) The bound is 1/(1 − 0.36) ≈ 1.57, worth about 119 · log_2 1.57 ≈ +77 Elo. The item that gave 2% is now the largest target, which is why the parked phase planned a lower-precision network. (d) If the table step also sped up other parts, the forward pass may have shrunk too, so 0.36 is an upper estimate. The profiling build also overstates small functions (10.3.2). Profile again before acting. *Maths taught in:* 10.3.2, 10.1.2, A.1.

**10.8 (REWRITE, pen and paper).** In the second doubling measurement, the 1 000 000-node bot scored +121 (+81 … +162) and the 500 000-node bot +119 (+83 … +162), both against the same 250 000-node anchor on the same seeds. The note says the gain looks "spent" above 500 000. (a) Explain why the standard error of the difference, +2, is *not* √(SE_1² + SE_2²), and whether the true value is larger or smaller. (b) Recover each standard error from its interval (section 10.6.2). Then compute the standard error and the 95% half-width of the difference if the two estimates had correlation 0, 0.5 and 0.8 (A.8). (c) Even at correlation 0.8, could the data rule out that the second doubling is worth +35 Elo, the project's bar? What experiment would settle "spent"?

*Solution gist:* (a) Both are ratings against the same anchor on the same resampled seeds. An opening where extra search helps a lot helps both larger budgets, so their errors are positively correlated, and Var(X−Y) = Var X + Var Y − 2Cov is *smaller* than the independent formula. (b) SEs are 20.2 and 20.7. Correlation 0: SE 28.9, ±56.7. Correlation 0.5: SE √(408.0 + 428.5 − 418.1) = 20.5, ±40.1. Correlation 0.8: SE √167.6 = 12.9, ±25.4. (c) Even then +2 ± 25 cannot exclude +27, and is only at the edge of excluding +35, so "spent" stays a hypothesis. The right tools are the paired bootstrap of the difference (3.5.3) or, better, a direct 1M-vs-500k match with a rule committed first (3.7). *Maths taught in:* A.8 (covariance), 10.6.2, 3.5.3, 3.7.

**10.11 (REWRITE, with the code).** Build `bot-tune` and run the 20-position benchmark of the "Run it yourself" box in section 10.2.3. Check with `diff` that the 20 result lines match the reference. (a) Three positions spent fewer than 250 000 nodes. Find them, and use their scores in the reference to say why they stopped early (chapter 1's mate scores). (b) From the per-position lines (nodes spent and milliseconds), recompute the total rate and the median rate. Check that the total equals the work-weighted harmonic mean of the per-position rates (section 10.2.2). (c) *Before computing*, predict which of the two summaries changes more if the four positions with the lowest rates became twice as fast and nothing else changed. Then compute both and explain the result. Which summary would a clock, where every move gets the same time, care about?

*Solution gist:* (a) p002, p008 and p019 have scores of ±99999x, proven results, so the deepening stops (existing solution). (b) Σ spent / Σ time ≈ 4 451 107 / 8.5 s ≈ 523 000, as printed. The identity holds by algebra, since the time of position i is u_i/ν_i. (c) The total rate moves noticeably: the slow positions dominate the denominator. The median barely moves, or not at all, because changing values below the middle does not change the middle. A clock gives each move the same time, so the nodes per move follow the *arithmetic* mean of the rates (10.2.2), which neither summary is. *Maths taught in:* 10.2.2.

**10.13 (REWRITE, with the code).** (Needs the build.) Run the 20-position benchmark three times, with `+RTS -N -s/tmp/gc.txt -RTS`, `+RTS -N -A64m -s/tmp/gc.txt -RTS` and `+RTS -N1 -s/tmp/gc.txt -RTS`. (a) Before running, predict from section 10.5.2: which setting makes the fewest nursery collections, roughly by what factor, which uses the most memory, and whether the checksum changes. (b) Run, and read `Gen  0 … colls`, `GC time`, `Productivity` and `total memory in use`. Compare with your predictions. (c) `-N1` makes about as many collections as `-N`, yet spends less time collecting. Use the two factors of section 10.5.2 (how often the nursery fills, what each collection costs) to explain why. Why does the larger area reduce collections by more than its size ratio suggests, or does it here?

*Solution gist:* `-A64m` cuts the collections about 65-fold (4 315 to 66, against 16× the area) and makes GC time negligible. It is the fastest and uses the most memory (274 MiB). The checksum is identical in all three. The number of collections is set by allocation divided by nursery size, so `-N1` makes about the same number. Each `-N` collection is parallel (`par`) and wakes 4 capabilities for a heap one thread filled, so it costs more. The excess over 16× is not explained in the repository (10.5.2 says so), and the student should say that rather than invent a reason. *Maths taught in:* 10.5.2, 10.3.2.

**10.14 (REWRITE, with the code).** Write a Python script (standard library only) that reads the committed profile `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof`, finds the cost-centre tree (the second table, whose header contains `no.` and `entries`), and prints the inherited %time and the entries of `leafValue`, `soEval`, `genS`, `store` and `orderMoves` (where a name appears several times, take the line with the most entries). (a) Compare with Figure 10.2. (b) From the total of 464.98 s, compute the profiled time *per call* of `soEval` and `genS`. Using the factor of about 3.1 between the profiled and the real build (worked example 10.5), estimate each in the real build. (c) `leafValue` has more entries than `soEval`. What happened at the other leaves (section 10.3.3), and what fraction of leaves was it? (d) Which per-call cost is a better target for the next behaviour-preserving rewrite, and why does (b) not settle the question on its own?

*Solution gist:* The inherited times are 47.0, 41.3, 36.7, 7.5 and 5.5, with entries of 2.42M, 2.20M, 0.91M, 0.69M and 0.63M (existing solution). Per call: soEval ≈ 0.413 · 464.98 / 2.20M ≈ 87 µs profiled (about 28 µs real); genS ≈ 0.367 · 464.98 / 0.909M ≈ 188 µs (about 60 µs). About 9% of leaves (219 000) never reached the evaluation: they were settled by the threat pre-check or cut off by the budget. Per-call cost times calls gives the share; what matters is the share after the five rewrites, and profiling distortion (no inlining, lazy charging) means only the benchmark can decide (10.3.2, pitfall in 10.3.3). *Maths taught in:* 10.3.2, worked example 10.5.

#### Knock-on references
- docs/book/10-speed-is-strength.md:711 (text of 10.13) — "Run the 20-position benchmark of exercise 10.11". Renumber after the cuts. The rewritten 10.13 still depends on the setup of 10.11 or the box.
- docs/book/appendix-f-solutions.md:26 — chapter 10 row: "5 (10.6–10.10) | 4 (10.11–10.14) | bot-tune (`bench`) for exercises 10.11 and 10.13". Update the counts (pen and paper: 10.6, 10.8, 10.9; code: 10.11, 10.13, 10.14) and the numbers.
- docs/book/appendix-e-running-the-code.md:189–190 (section E.9) — "exercises 10.11, 10.13 (`bench`)" and "exercises 10.12, 10.14 (checksums, the profile)". Remove 10.12 (the checksums) and renumber.
- docs/book/solutions/10-speed-is-strength.md — delete 10.7, 10.10 and 10.12. Rewrite 10.6, 10.8, 10.11, 10.13 and 10.14. Note that solution 10.13 (line 192, "the same `/tmp/corpus20.csv`") assumes 10.11 was done first.
- docs/book/appendix-c-notation.md:9 — mentions "the share ω and factor μ of Amdahl's law in section 10.3 and the two estimates X, Y of section 10.6.2". These are section references, not exercise references, so no change is needed.
- docs/book/tools/worked.py, tools/examples/ch10.py — no exercise citations found.

#### Counts
KEEP 1, CUT 8, REWRITE 5, MOVE 0 (by level: CY cut 5 / PP keep 1, cut 2, rewrite 2 / code cut 1, rewrite 3). NEW 1 (CY). The 9.5 duplicate is absorbed into the rewritten 10.8.

### Chapter 11 — Openings and the limits of measurement

Subject: measuring an idea's ceiling, games that do not vary, clusters and the design effect, power, and "not proven" against equivalence. Mechanics exercises in this chapter: 11.8 (counting 1- and 2-move starts and mirror clusters from the empty board; mostly mechanics. Not the best candidate for the book's one mechanics exercise, because its count is already derived step by step in 11.3.2). 11.12 and 11.10 touch the game's pass counts (8, 7, 7, 7) but are about clusters and the seed generator, not about the rules.

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 11.1 | CY | Why the book's value could be measured without building it | CUT | 2,4 | Pure recall: the answer is the second paragraph of 11.1.1 and the first of 11.1.2 nearly word for word. No maths. |
| 11.2 | CY | Why the book was not built despite +37 … +92 | CUT | 2,4 | Recall of project history (11.1.3 "What it means" + 11.2.3). Re-read to answer. |
| 11.3 | CY | Why 400 more 2-move games would help little | CUT | 4 | Recall: rule 3 in 11.3.3 says it ("200 seeds already reach 54 of the 56 starts…"), and 11.3.2 states the floor. The good core (games versus clusters) moves into the rewritten 11.7(a) as a computation. |
| 11.4 | CY | Is −5 … +66 evidence that the clock does not help? | CUT | 4 | Recall: 11.5.3, "What 'not proven' did and did not say", gives the answer. The skill is tested better by the rewritten 11.9(c). |
| 11.5 | CY | What power is and why compute it before | CUT | 4 | Definition recall from 11.4.1 (whose last paragraph is the answer). |
| 11.6 | CY | Why a start and its mirror share a cluster | REWRITE | 4 | As written it is recall of 11.3.1 and the code comment in 11.3.3. Its answer also says that separate clusters "would make the interval too narrow", but the note's own sensitivity check in 11.3.3 found the opposite (54 separate starts: −16 … +104, *wider* than −2 … +86). That tension is a real inference exercise. Maths: the cluster-robust variance, 11.3.2; $(a+b)^2$. |
| 11.7 | PP | (a) derive the DEFF formula; (b) DEFF for ρ = −0.1; (c) ρ from DEFF 0.97 | REWRITE | 4 | (a) repeats the derivation the text does line by line in 11.3.2 (re-reading). (b) is one line of arithmetic. (c) is a genuine inference (a design effect below 1 implies a negative correlation within a seed) and stays. New (a) makes the student compute fact 2 of 11.3.1 (games against clusters), which the text states but never computes side by side. Maths: 11.3.2; 3.4.2 for the negative correlation; delta-method slope 3.6.2. |
| 11.8 | PP | Count 1-move starts and clusters; expected distinct starts; why 8·7 and 29 | CUT | 1,4 | Mechanics (counting passes from the centre). (b) gives "8" trivially (no seed misses a start out of 8). (c) is recall: 11.3.2 explains both 8·7 and 2 + 27 = 29. Solution's "Burnside's lemma" aside is not taught anywhere (minor, but goes with the cut). The useful part, the expected-distinct-starts formula, is used in the rewritten 11.10(b) and 11.12. |
| 11.9 | PP | Power at 800 games for +17 and +30; games for 90% power; power with DEFF 1.29 | REWRITE | 4 | (a) and (c) are plug-ins to the formula of 11.4.2, and (c)'s answer, 0.229, is printed in the text of 11.4.3. Rewrite to a planning problem that combines the floor of 11.3.2 with power and equivalence (11.4.2, 11.5.2): it asks the student to *design* the next run. Maths: 11.3.2, 11.4.2, 11.5.2, A.10 (Φ table), A.11. |
| 11.10 | PP | (a)(b) modular arithmetic of the seeded passes; (c) multiplier 28 | REWRITE | 4 | (a) and (b) restate worked example 11.3 (the text does both, including the CRT step). (c) gives a genuine insight (a multiplier that shares a factor with the modulus throws information away). Keep (c), add a part that prices the generator's flaw with the expected-distinct formula. Maths: congruences and the CRT as stated in 11.2.2; expected distinct starts, 11.3.2; Kish's number, 11.2.2. |
| 11.11 | PP | Classify five intervals with margin 35, then 50 | CUT | 4 | Table lookup against the four-row table of 11.5.2; the closing insight ("fix the margin first or it fits any interval") is stated verbatim in 11.5.2. Its useful core (what equivalence costs) goes into the rewritten 11.9(c). Appendix A has no row for it, so no knock-on. |
| 11.12 | code | Count starts for 1–4 random moves on 200 and 10 000 seeds; interpret | REWRITE | 4 | Has an interpretation step but no prediction. Adding "predict from the formula first, then explain the deviation" turns it into a test of 11.3.2's expectation (the 3-move prediction 165.7 against 175 and the last run's 154 is a nice check). Maths: 11.3.2 (linearity of expectation, A.8). |
| 11.13 | code | Rebuild the pooled start file, compare seed/cluster intervals | CUT | 4 | The comparison is already in the box of 11.3.3 (confirmation run) and in worked example 11.6's table, and 11.14 does the same reasoning with a computation the student writes. The answer is read from the table of 11.6 ("design effect 1.05… 1.29"). |
| 11.14 | code | Write the cluster-robust SE script; Kish's number from classes on four runs; when is Kish fair? | KEEP | — | The best exercise of the chapter: implement 11.3.2's estimator, check it against the bootstrap, then judge when the class proxy of 11.2.2 is valid (a real interpretation step). Maths: 11.2.2, 11.3.2, 3.6.2. Writing the script may exceed 10 minutes for a beginner, but runtime is seconds. |

#### Rewrites and new exercises

**11.6 (REWRITE, check yourself).** The confirmation run put each start and its mirror image in one cluster, 29 clusters in all, and its interval over clusters was −2 … +86. The note also reported, as a sensitivity check, the interval with each of the 54 starts as its own cluster: −16 … +104, wider. Merging clusters is supposed to be the *cautious* choice. Using the cluster-robust variance of section 11.3.2, explain how splitting a cluster in two can widen the interval, what that says about the mirror pairs in this sample, and why the rule was still right to fix the mirror clusters in advance.

*Answer gist:* The estimate sums $`(Y_j - \hat p\,m_j)^2`$ over clusters. Merging two clusters with residuals $e_a$ and $e_b$ replaces $e_a^2 + e_b^2$ by $(e_a + e_b)^2$, which differs by $2e_ae_b$. So merging narrows the interval whenever a pair's residuals have opposite signs. In this sample the mirror pairs tended to go opposite ways, or at least not together. With 27 pairs that is weak evidence and could easily be noise. The mirror clusters were chosen on grounds fixed before the data (the board's symmetry makes mirror games likely to be alike, which widens the interval *in expectation*). Choosing whichever clustering gives the preferred interval after seeing both is a fork in the analysis. The current answer's claim that separate clusters "would make the interval too narrow" holds only in expectation, for a positive correlation. *Maths taught in:* 11.3.2 (cluster-robust variance), 12.1.2 (forks) if chapter 12 is read; otherwise 3.7.2.

**11.7 (REWRITE, pen and paper).** The confirmation run (worked example 11.5) had 400 games in 29 clusters, a score of 0.5625, $\tilde m = 15.62$ and an estimated $\rho = 0.0384$. (a) Its rule 3 proposed more games. Compute the clustered 95% half-width in Elo (slope 705.9) for three designs: the run as played; 800 games from the same 29 clusters (so $\tilde m$ doubles); and 800 games in 58 clusters of the same average size. Which design does the floor of section 11.3.2 favour, and why could the project not simply play the third with two random moves? (b) With seeds rather than clusters as the unit, the last run's design effect was 0.97 (worked example 11.6). What $\rho$ does that imply for the two games of a seed, what is the effective number of games, and why can a design effect be below 1 here?

*Solution gist:* (a) DEFF 1.561, SE 0.03099, ±42.9; same clusters: DEFF $1 + 0.0384 \cdot 30.24 = 2.161$, SE 0.02578, ±35.7; new clusters: DEFF 1.561, SE 0.02192, ±30.3. Doubling the games in the same clusters removes only about 7 Elo of half-width, and the floor is ±25. Doubling the clusters does better. Two random moves have only 29 clusters in all, so new clusters need a new kind of start (three moves), as the follow-up did. (b) $\tilde m = 2$, $\rho = -0.03$, $n_{\text{eff}} = 400/0.97 \approx 412$. Colours are swapped within a seed, so an opening that favours the first mover pushes the two games opposite ways (3.4.2). *Maths taught in:* 11.3.2, 11.3.3 (worked examples 11.5, 11.6), 3.4.2, 3.6.2.

**11.9 (REWRITE, pen and paper).** Suppose the owner decides that an opening clock is worth adding only if it gains at least +20 Elo, and asks you to plan a run that would settle it. Use $\sigma_1 = 347.4$ Elo per game. (a) With two random moves the clusters are fixed at 29. Using the floor of worked example 11.5 (a standard error of about 12.7 Elo however many games are played), what is the highest power any 2-move design can have for a true +20? (b) With three random moves the design effect is about 1.06 (worked example 11.6). How many games give 80% power for +20, and how long would they take at the last run's 3.5 hours per 400 games? (c) Suppose the true gain is 0 and the owner would rather show "no gain of 20 or more" (equivalence with $\delta_{\text{eq}} = 20$). How many 3-move games are needed just for a 95% interval centred on 0 to fit inside ±20? Why is that the *least* the run would need? (d) In two sentences, recommend a design to the owner, or recommend not running it.

*Solution gist:* (a) power $\le \Phi(20/12.74 - 1.96) = \Phi(-0.39) \approx 0.35$. No number of 2-move games reaches 80%, which would need SE ≤ 7.1. (b) $2369 \times 1.06 \approx 2511$ games, about 22 hours on the laptop. (c) half-width $`1.96 \cdot 347.4 \sqrt{1.06/n} < 20`$ gives $`n > 1229`$. That only holds if the estimate lands exactly on 0. Any noise pushes one end outside, so in practice it takes more games. (d) Open answer: for example, three-move starts and about 2 500 games, or stop because the ceiling of 11.1 caps the gain. *Maths taught in:* 11.3.2 (floor), 11.4.2 (power, $n_{80}$), 11.5.2 (equivalence), A.10 (Φ table: 0.39 → 0.6517).

**11.10 (REWRITE, pen and paper).** Section 11.2.2 showed that the four seeded opening passes, chosen by $\mathit{sd} \bmod (\text{number of legal passes})$ with $`\mathit{sd} \mapsto 31\,\mathit{sd} + 7`$, take only 60 values. (a) Suppose the step were $`\mathit{sd} \mapsto 28\,\mathit{sd} + 7`$. How many openings could the moduli 8, 7, 7, 7 then produce, and why? State the general lesson about a multiplier and a modulus. (b) Suppose instead each pass were drawn from a good generator, so that all four-pass openings (about $8 \cdot 7 \cdot 7 \cdot 7$ of them) were equally likely. Use the expected-distinct formula of section 11.3.2 to estimate how many distinct openings the release match's 200 seeds would then have had, against the 60 they had. (c) The 200 seeds of the release match fell on 60 openings, about 3.3 seeds each. If every opening's seeds played identical games, what would Kish's effective number be? Why is the truth somewhere above that?

*Solution gist:* (a) $28 \equiv 7 \equiv 0 \pmod 7$, so every 7-way choice takes index 0, and the opening depends only on $\mathit{sd} \bmod 8$: at most 8. A multiplier that shares a factor with a modulus discards that modulus's information. (b) $N_s \approx 2744$: $2744(1 - (2743/2744)^{200}) \approx 193$ distinct openings. (c) With 60 roughly equal groups (200 seeds of 2 games each), $n_{\text{eff}} \approx 60$ seeds' worth (or 120 games). It is higher in truth because the ±15% jitter and the bots' later choices make games of one opening differ. *Maths taught in:* 11.2.2 (congruences, CRT, Kish), 11.3.2 (expected distinct starts), A.8.

**11.12 (REWRITE, with the code).** Before running anything, use the formula of section 11.3.2 to predict how many distinct starts 200 seeds reach with one random move (8 starts) and with two (56 starts). Then build `bot-tune` and count the starts of 1, 2, 3 and 4 random moves on 200 seeds and on 10 000 seeds:

```bash
for r in 1 2 3 4; do
  cabal run -v0 bot-tune -- starts /tmp/s$r.csv --random $r --first 9201 --seeds 200 | head -1
done
cabal run -v0 bot-tune -- starts /tmp/s.csv --random 2 --first 1 --seeds 10000 | head -1
cabal run -v0 bot-tune -- starts /tmp/s.csv --random 3 --first 1 --seeds 10000 | head -1
```

Check your 1- and 2-move predictions. Then take the 10 000-seed count of 3-move starts as $N_s$, predict the 200-seed count with the same formula, and compare it with what the tool prints and with the last run's 154 starts on seeds 10001–10200 (section 11.5.3). Is the difference a sign that the starts are not equally likely, or noise? (Hint: for a fixed $N_s$, equally likely starts give the *largest* expected count.) What do the 3- and 4-move counts say about how many seeds a match needs before its clusters stop growing?

*Solution gist:* Predictions: 8.00 and 54.48 (printed: 8 and 54). Three moves: $N_s = 512$, prediction $512(1 - (511/512)^{200}) \approx 165.7$. Printed: 175, and the last run had 154. Their mean, 164.5, matches the prediction, so the two ranges scatter around it. Seed ranges differ by noise, and 175 above the uniform maximum is within that noise. With three or four moves almost every seed is a new cluster, so the clusters keep growing far beyond any affordable match, and the design effect stays near 1. *Maths taught in:* 11.3.2, A.8 (linearity of expectation).

**New 11.x (NEW, pen and paper): a ceiling that is not a ceiling.** Worked example 11.1 bounded an opening book with the gap decomposition: the gap was 0.093 after 10 complete moves and 0.301 after 40, against a baseline of 0.335. (a) Someone proposes an *endgame* table that plays perfectly from move 40 on. Applying the same decomposition naively, the endgame could recover at most the part of the final gap that builds up after move 40. Compute that share, taking the final gap as 0.335 (a lost game ends at win rate 0). (b) Check this "ceiling" against the three properties of section 11.1.1. In particular, the win rate 0.034 after move 40 was measured with level 5 itself playing on from those positions. Does the bound only flatter the endgame idea, or could a perfect endgame player do better than it allows? (c) Design the experiment that would measure the endgame idea's real ceiling cheaply. What plays the role of "the deep search played live", and what is held fixed?

*Solution gist:* (a) $(0.335 - 0.301)/0.335 \approx 0.10$. (b) The decomposition holds later play fixed, but the endgame idea changes exactly the play after move 40, which the measured 0.034 assumed. A perfect player could win far more from those positions, so 0.10 is not an upper bound (property 3 fails). The same caution applies, more mildly, to the opening bound, which assumes a perfect opening reaches only "average" positions. (c) Replay the lost games' move-40 positions with a much deeper search for the remaining moves against the plain opponent (as in 11.1.3, the live search stands in for the table), seeded jitter, both seats, clusters by game. *Maths taught in:* 11.1.2 (decomposition), 11.1.1 (the three properties), 9.4/9.5 (replays from positions).

#### Knock-on references
- docs/book/11-openings-and-limits.md:305 — "Exercise 11.14 asks you to compare this with the later runs." (11.14 kept; renumber if numbering changes.)
- docs/book/11-openings-and-limits.md:663 — "the pooled start file is not (exercise 11.13 rebuilds it)": 11.13 is cut. Drop the parenthesis, or give the one-line `cat`/`tail` recipe inline.
- docs/book/11-openings-and-limits.md:835 — inside 11.12: "against section 11.3.2 and exercise 11.8". 11.8 is cut, and the rewrite above no longer cites it.
- docs/book/appendix-a-mathematics.md:198, 199, 203 — Φ-table rows "exercise 11.9's power for +30", "…for +17", "90% power (exercise 11.9)". The rewritten 11.9 no longer uses 0.482 / 0.576 / 1.2816: replace with a row for 0.39 (Φ = 0.6517, the 2-move power ceiling) or drop the rows.
- docs/book/appendix-e-running-the-code.md:191–192 (E.9) — lists exercises 11.12, 11.13 and 11.14. Remove 11.13 and renumber.
- docs/book/appendix-f-solutions.md:27 — "5 (11.7–11.11) | 3 (11.12–11.14)": update counts and ranges.
- docs/book/solutions/11-openings-and-limits.md:21 (in 11.7) — cites "the script of exercise 11.14". Keep it in the rewritten 11.7(b) solution if wanted. Line 79 (in 11.12) cites exercise 11.8 and must go.
- docs/book/tools/worked.py, tools/examples/ch11.py: no exercise citations found (grep for "exercise" with 11.x returned nothing).

#### Counts
KEEP 1, CUT 8, REWRITE 5, MOVE 0, plus 1 NEW (by level: CY keep 0 / cut 5 / rewrite 1; PP keep 0 / cut 2 / rewrite 3 / new 1; code keep 1 / cut 1 / rewrite 1)

### Chapter 12 — Lessons on research method

Subject: research method, including decision rules fixed in advance, auditing pre-registration in git, negative results and the winner's curse, scope of claims, reproducibility, fixed references, choosing paths, and errors that survive review. Mechanics exercises in this chapter: none. Pure recall or project-trivia exercises: 12.1–12.6 (all six check-yourself questions re-read a paragraph) and the first half of 12.11 (it repeats the box of 12.5.3).

| Ex | Level | Gist | Verdict | Crit. | Reason (crit. 3: cite section teaching the maths, or what is missing) |
|---|---|---|---|---|---|
| 12.1 | CY | Validity checks against action regions, with examples | CUT | 2,4 | Recall of 12.1.2 property 1 and the annotated rule in 12.1.3 (points 2–3). |
| 12.2 | CY | Does a commit date of 18:20 prove the order? | CUT | 4 | Recall of 12.2.2, consequence 3 ("Wall-clock time is *not* proved by the hash"). |
| 12.3 | CY | Why the seed interval +5 … +79 is not a success | CUT | 2,4 | Recall of the "Forks in the analysis" paragraph of 12.1.2, which uses exactly this example. |
| 12.4 | CY | Winner's curse in one sentence | CUT | 4 | Definition recall of 12.3.1–12.3.2. |
| 12.5 | CY | Why a fixed panel when every champion won its gate | CUT | 2,4 | Recall of 12.6.2 and worked example 12.5, including the numbers. Project history. |
| 12.6 | CY | Two ways the "200 openings" error could have been caught | CUT | 2,4 | Recall: 12.8.2–12.8.3 list the cures (read the code, recompute, cold reader) and the dropped seeds 56 apart. Project trivia. |
| 12.7 | PP | (a) four tests' familywise rate; (b) Šidák level; (c) why no correction was needed | REWRITE | 4 | (a) is worked example 12.1's third bullet (0.0963), so it is a lookup. (b) is a small but real computation. (c) is a genuine critique of an experiment chain, the kind of exercise to keep. Drop (a), sharpen (c). Maths: 12.1.2, 3.7.2, A.10 (for 2.49 SE: table 2.4/2.5). |
| 12.8 | PP | Winner's curse at 1 600 games | KEEP | — | Re-runs worked example 12.4 at a new n, but (c) yields an insight the text does not state (the curse shrinks as power grows: +25.2 against +43.9). Maths: 12.3.2, 3.6.2, A.10 (Φ(0.343) by interpolation; φ formula given). |
| 12.9 | PP | Chain of four gates; chain against panel; direction of selection bias | REWRITE | 4 | (a) is four rounds of the same arithmetic (Elo and SE of a score), and the chain's total cannot even be compared with anything (the solution admits it). (b)–(c) are the core, but (c) asks only for a direction that the text already gives ("biased upwards", 12.6.2). Rewrite to *quantify* the selection with 12.3.2's formula at the 55% gate (6.4): about +53 per promoted gate of an equal candidate. This tests the text's claim that "selection alone could make a chain of no real progress read +98". Maths: 3.2.2, 3.6.2, 12.3.2, 6.4 (gate 100 games at 55%), A.10. |
| 12.10 | PP | Write a decision rule for adding move-distance features | KEEP | — | The model exercise for this chapter: design an experiment, its validity, statistic, regions and reported-only list, then name a closed fork and an uncovered condition. Maths: none beyond 12.1–12.4. |
| 12.11 | code | Regenerate start file, hash it, change seed and hash again | CUT | 4 | The first half is the "Run it yourself" box of 12.5.3 (same commands, same output). The second half ("what does each result tell you") has a weak interpretation step whose point (a digest says "this exact file") is stated in 12.2.2. The solution also errs: it says shifting `--first` changes "every line's seed number", but `starts.csv` has one row per seed (`seed,moves,cluster`), so the rows for 10002–10200 are identical. The file loses one row and gains one. |
| 12.12 | code | Audit the last opening run's pre-registration from git | REWRITE | 4 | Right skill (checking a claim from history), but the student repeats an audit whose result the case study 12.2.3 narrates in full (one changed region, 65 lines; what changed between 1f1e3fe and 4c174bd). Rewrite to audit the *confirmation* note, where the answer is not printed and the case is weaker (the rule's rule 3 was amended after the rule commit, and rule 3 is the rule that later fired). Checked: branch `origin/feat/issue-274-opening-confirmation` exists, with commits fd2d5f0 07:43, af81b35 07:54 (amendment), 8fd64e1 13:37 (results). |
| 12.13 | code | Script that applies the last run's rule; then feed the seed interval | REWRITE | 4 | The core (a rule as code exposes ambiguity) is good. But on the last run the seed interval gives the same verdict, so the "does it change?" step teaches nothing. Point it at the confirmation run, whose rule has three regions plus a +35 threshold, and where seeds (+5 … +79, rule 1) and clusters (−2 … +86, rule 3) give different verdicts. That is the fork of 12.1.2 made concrete. Files checked: `starts.csv` (29 clusters), `classes.out` ("largest class: 15 games, 3.8%"), `oc.csv` all committed. |

#### Rewrites and new exercises

**12.7 (REWRITE, pen and paper).** The opening programme tested one idea four times (rows 16–19 of the table in section 12.3.3), each time with "go ahead if $`L > 0`$" on a 95% interval. (a) What one-sided level $\alpha'$ per test would keep the chance of at least one false "go" at 0.025 over four independent tests? About how many standard errors above zero would the lower end then need (use the table of Appendix A)? (b) The project made no such correction. Read the last run's rule 1 ("releases nothing by itself: it only starts a timed match with its own committed release rule") and the confirmation run's rule 3, and argue whether a correction was needed. Your answer should say which false-positive rate matters for the decision to *release*, and what the correction would have cost. (c) Name one way the chain of four tests could still have misled the project that no correction of $\alpha$ would fix.

*Solution gist:* (a) $\alpha' = 1 - 0.975^{1/4} = 0.00631$, a lower end about 2.49 SE above 0. (b) A pass only bought a fresh, independent, pre-registered release match at 2.5%, so the release decision's false-positive rate stays about 0.025. A correction would only have made each screening run miss a small real gain more often (lower power, 11.4). (c) For example, all four runs share level 5 as the opponent and node budgets (a condition $C$, 12.4.2). A bias common to all four, such as the empty-board few-lines effect of row 16, is not a multiple-testing problem. *Maths taught in:* 12.1.2, 3.7.2, A.10.

**12.9 (REWRITE, pen and paper).** The network's run promoted champions through a gate of 100 games at 55% against the previous champion ([section 6.4](../06-self-play.md#64-the-acceptance-gate-and-the-champion)). From iteration 1 to iteration 8 it promoted two candidates, each with 61 of 100. The fixed panel put the champion of iteration 1 at +332 and that of iteration 8 at +412. (a) Compute the chain's estimate of the gain from iteration 1 to 8, with its standard error under independence, and compare it with the panel's difference. (b) Suppose a candidate is exactly as strong as the champion. Using the formula of section 12.3.2 with $\sigma$ for a 100-game match at an even score and the bar $b$ equal to the Elo of a 55% score, what is the expected gate estimate *among the candidates that pass*? What would a chain of two such promotions read? (c) Redo (b) for a candidate truly +40 better, and say how much of the gap between the chain and the panel in (a) selection can explain. What does worked example 12.5 add that selection cannot?

*Solution gist:* (a) Each gate: $400\log_{10}(0.61/0.39) = +77.7$, SE 35.6. Chain +155.4, SE 50.4, against the panel's +80. (b) $\sigma = 694.9 \times 0.05 = 34.7$, $b = 400\log_{10}(0.55/0.45) = 34.9$, $a \approx 1.00$, $\varphi(1)/(1-\Phi(1)) = 0.242/0.159 = 1.53$. A passing equal candidate reads about +53 on average, and two promotions read about +106 with no real progress. (c) $a = (34.9 - 40)/34.7 = -0.15$, mean among passes $40 + 34.7 \times 0.395/0.558 \approx +64.5$, so a chain of two reads about +129. The observed +155 lies within one SE of that, so selection explains most of the excess over +80. Example 12.5's −114 is a decline that selection cannot produce: that is non-transitivity. *Maths taught in:* 3.2.2, 3.6.2, 6.4, 12.3.2, A.10 (Φ(1.0) = 0.8413; Φ(0.15) ≈ 0.56).

**12.12 (REWRITE, with the code).** Audit the pre-registration of the *confirmation run* (chapter 11, section 11.3.3) from git. Its note says the rule was "committed and pushed (fd2d5f0) before any game", and that "the review amended rule 3's follow-up and a few clarifications while the match ran, before any Elo or class count was computed". Fetch the study's branch if your clone lacks it (`git fetch origin feat/issue-274-opening-confirmation`), then run from the repository root:

```bash
N=.ai/specs/research/2026-12-16-opening-confirmation/README.md
git log --format='%h %ad %s' --date=iso origin/feat/issue-274-opening-confirmation -- $N
git diff --numstat fd2d5f0 af81b35 -- $N
git diff fd2d5f0 af81b35 -- $N
git diff af81b35 84a9a61 -- $N | grep '^@@'
```

(a) Which parts of the decision rule changed between the rule commit and the amendment, and which did not? (b) Which rule later decided the run (section 11.3.3)? Does that make the amendment more or less serious? (c) Which of the note's claims can the history prove, and which rest on the author's word? Compare with the last opening run (section 12.2.3). (d) Propose one change to the project's procedure that would have made the claim "before any result was read" checkable.

*Solution gist:* (a) Ten changed lines. Rule 3's follow-up changed from "400 more games on seeds 9401–9600" to games with three random moves (with the reason: the 29 clusters, not games, limit the interval). A sentence was added to the validity paragraph ("Rules 1–4", and why check (a) is nearly settled), a known limit on reading starts as draws from all openings was added, and the job directory line changed. Rules 1, 2 and 4, the thresholds and the validity checks are unchanged. After af81b35, only the Results region (+47 lines) changes. (b) Rule 3, "not settled", fired. The amendment changed only what that region *recommends next*, not where its boundaries lie, so the verdict could not have been steered. But the follow-up's design was chosen while games were running. (c) Git proves the order (fd2d5f0 before af81b35 before the results 8fd64e1, all ancestors) and the content of each version. That af81b35, 11 minutes after the rule, came before any game result was *read* rests on the note and the job log, which is weaker than the last run, whose amendments all preceded the first game. (d) For example: commit and push every amendment before starting the job, and record the job's start time in a committed log, or freeze the rule file (any later edit starts a new pre-registration). *Maths taught in:* 12.2.2 (no maths beyond the chain-of-hashes argument).

**12.13 (REWRITE, with the code).** (Needs the build of Appendix E.) Write a short Python script (standard library only) that applies the *confirmation run's* committed rule mechanically (section 11.3.3: validity checks (a) at least 25 clusters and (b) largest class at most 5%; rule 1 if $`L > 0`$; rule 2 if $L \le 0$ and $`E < +35`$; rule 3 if $L \le 0$ and $E \ge +35$; rule 2 also if $`U < 0`$). Inputs: the output of

```bash
R=.ai/specs/research/2026-12-16-opening-confirmation
cabal run -v0 bot-tune -- elo --anchor search-learned-mlp:250000 --boot 1000 --clusters $R/starts.csv $R/oc.csv
```

(two Markdown tables, first over seeds, then over clusters; look at the output once before writing the parser), the start file `$R/starts.csv` (its `cluster` column), and the committed `$R/classes.out` (the line `largest class: …`). Print "no verdict", "rule 1", "rule 2" or "rule 3", and the numbers the verdict used. Run it with the interval over clusters, then with the interval over seeds. List every place where your script had to make a choice the rule's wording did not make.

*Solution gist:* Clusters: E = +44, L = −2, 29 clusters, largest class 3.8%, so rule 3, "not settled" (the note's verdict). Seeds: L = +5, so rule 1, "the opening route goes ahead". The choice of interval flips the verdict, which is the fork of 12.1.2, and why the rule named its interval. Choices the wording left open include: which printed table and row; how a printed "−0" or "+0" is read (the confirmation rule did not say; the last run's rule added it after review, 12.2.3); whether E is the rounded printed value; and whether "counted seeds" means the start file's seeds or those surviving the degenerate-seed filter. *Maths taught in:* 12.1.2, 11.3.3.

**New 12.x — NOT ADOPTED by the lead reviewer** (it duplicates the new 3.x on peeking and the fork made concrete by the rewritten 12.13; kept for information only). *Proposed text:* An analyst commits the rule "release if the lower end of the 95% interval is above 0" and plays 400 games: $L = -3$. Disappointed, she plays 400 more, recomputes on all 800 games, finds $L = +4$ and reports a release that followed a committed rule. Which property of section 12.1.2 did she break? Bound the chance of a false release if the true gain is zero, and say what she should have committed instead. How does the confirmation run's rule 3 (section 11.3.3) differ from what she did?

<details><summary>Answer</summary>

Her rule was not fixed before the data: the second look, and its size, were chosen after the first result. With two looks each at a one-sided 2.5%, the union bound gives a false-release chance of at most 0.05. The two looks share 400 games, so the true value is between 0.025 and 0.05, but above 0.025. She should have committed both looks in advance and split the error between them (for example 0.0125 each, by the same union bound). The confirmation run's rule 3 named its follow-up and its pooled rule before the first game, and only the "not settled" region could trigger it.

</details>

*Maths taught in:* 12.1.2 (union bound, several tests), 11.5.2 ("Testing again and again").

#### Knock-on references
- docs/book/12-research-method.md:127 — "(Exercise 12.11 regenerates the file from its seeds and hashes it again.)": 12.11 is cut. Point to the "Run it yourself" box of 12.5.3 instead.
- docs/book/12-research-method.md:365 — "(… Exercise 12.9 measures it)": still true of the rewritten 12.9 (it now *quantifies* it). Keep, renumber if needed.
- docs/book/12-research-method.md:592 (Sources) — "derived: `git log` and `git diff --numstat` on branch `feat/issue-278-opening-clock4` (exercise 12.12)": the rewritten 12.12 audits a different note. Cite the git commands directly, without the exercise.
- docs/book/12-research-method.md:593 (Sources) — "153 starts and 130 clusters from seed 10002 … (exercise 12.11)": 12.11 is cut. Remove "153 starts and 130 clusters from seed 10002" (only the solution used it) and the exercise reference.
- docs/book/12-research-method.md:594 (Sources) — "(section 12.5.3 box; exercise 12.13)": the rewritten 12.13 uses the confirmation run. Drop the exercise reference here and add a source row for the confirmation run's +5 … +79 / −2 … +86 if 12.13's solution cites them (already sourced in chapter 11).
- docs/book/appendix-e-running-the-code.md:193–194 (E.9) — lists exercises 12.11, 12.13 (`starts`, `elo`, a rule script) and 12.12 (audit on branch issue-278). Update: 12.11 is gone, and 12.12 needs branch `feat/issue-274-opening-confirmation`.
- docs/book/appendix-f-solutions.md:28 — "4 (12.7–12.10) | 3 (12.11–12.13) | … git (the study's branch) for 12.12": update counts and ranges, and change the branch.
- docs/book/solutions/12-research-method.md:70 — the 12.11 solution's claim that shifting `--first` changes "every line's seed number" is wrong (rows are keyed by seed). Moot if 12.11 is cut.
- docs/book/tools/worked.py, tools/examples/ch12.py: no exercise citations found.

#### Counts
KEEP 2, CUT 7, REWRITE 4, MOVE 0, NEW 0 adopted (by level: CY keep 0 / cut 6; PP keep 2 / rewrite 2; code cut 1 / rewrite 2)
