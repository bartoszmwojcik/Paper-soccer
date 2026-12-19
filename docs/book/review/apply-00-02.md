# Applying the exercise review to chapters 0–2 (E51, #293)

This applies [`exercise-review.md`](exercise-review.md) §4–§7 to chapters 0, 1 and 2, their solutions files and their worked examples. Appendices A, C, E and F, `README.md` and `STYLE.md` are **not** edited here. The root must apply the changes listed in the last section.

## Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | New numbers |
|---|---|---|---|
| 0 | 10 (5 / 3 / 2) | 1 (0 / 1 / 0) | PP 0.1 |
| 1 | 13 (5 / 5 / 3) | 7 (2 / 4 / 1) | CY 1.1–1.2, PP 1.3–1.6, code 1.7 |
| 2 | 13 (5 / 5 / 3) | 6 (1 / 3 / 2) | CY 2.1, PP 2.2–2.4, code 2.5–2.6 |

The numbering follows the review's map (§4) exactly:

- 0.6r → 0.1;
- 1.13r → 1.1, new → 1.2, 1.6 → 1.3, 1.7r → 1.4, 1.8r → 1.5, 1.9r → 1.6, 1.12 → 1.7;
- new → 2.1, 2.7r → 2.2, 2.8r → 2.3, 2.9 → 2.4, 2.11 → 2.5, 2.12r → 2.6.

## Knock-ons fixed in the chapters

- `00`: the reading time is now "about 15 minutes for the exercise". The 0.2.2 sentence alluding to the cut counting exercise is reworded. The 0.3.2 citation and the sources row "exercise 0.6" now read 0.1.
- `01`: the reading time is now "about 1 h 15 min". The sources row "(section 1.3.3, exercise 1.11)" drops the exercise. The typo in the 1.3 solution ("$`a`$ is worth at least 2") now reads $m_1$ (review §5).
- `02`: the reading time is now "about 1 h 15 min". The parity note cites Exercise 2.4 (was 2.9). No sources row cited a cut exercise.

## Verification of the review's numbers

Every number in the rewrites was recomputed with Python. Those in the solutions are now checked by `worked.py --check`, under ids `N.k-sol` whose "chapter" is the solutions file: `1.4-sol`, `1.5-sol`, `1.6-sol`, `2.2-sol`, `2.3-sol` and `2.6-sol` in `tools/examples/ch01.py` and `ch02.py`. `worked.py` itself is unchanged. The id form avoids its sort key comparing a string with an integer.

**No reviewer number was wrong.** One was only rounded: the review's $1/q \approx 3.4 \times 10^7$ is $3.36 \times 10^7$, so about 34 million tables.

Checked values:

- **1.4.** 196 to 9 892 leaves; 135 276 in the full tree; 0.14% and 7.3%; 369 against $`\sqrt{135\,276} = 367.8`$; a range factor of 50.
- **1.5.** $q = 2.98 \times 10^{-8}$.
- **1.6.** The scores 0.8750, 0.8170 and 0.7679 for $C$ against $B$'s 0.8124, 0.8127 and 0.8129: two visits. About 98 visits at $\Delta = 0.2$.
- **2.2.** $p$ = 0.4546, 0.6832 and 0.0909; the factors −0.1127, +0.0686 and +0.0751; the ratios $p(1-p)$ 0.248, 0.216 and 0.083.
- **2.3.** The second path is $`s`$-$`e`$-$`d`$-$`t`$; $\kappa = 2$; the last search reaches every point except $t$; the cut is $`\{b\text{-}t, d\text{-}t\}`$.
- **2.6.** $p(599) = 0.557$.

**Code outputs were not re-run.** This machine has no GHC or cabal. The outputs of exercises 1.7 (old 1.12), 2.5 (old 2.11) and 2.6 (old 2.12) are the ones the previous solutions recorded at the book pin, unchanged; 2.6 shows three of its four old lines. No new command output was invented.

## Deviations from the review

1. **1.2 (new CY).** Part (c) states its window, "(20, 40)", so that the only change from (a) is the depth.
2. **1.4 (old 1.7).** "With the infinite window at the root" is added, so that "best move first" means proof 1 of 1.3.2. The solution also argues why the best move is an open one, so that $r^\ast$ ranges over 12 … 9 708.
3. **1.5(c) (old 1.8(3)).** The question asks "how many full tables must be filled before you expect one with a collision". This is the review's intent, with $\mathbb{E}$ notation as in A.8.
4. **2.2(c) (old 2.7).** The review asked which position pulls hardest relative to its error. The question now also asks which pulls least, so the answer reads the per-unit-error weight $p(1-p)$ from all three positions.
5. **2.5 (old 2.11).** It adopts the review's optional light edit: predict the counts from the ablation of 2.3.3 before running. The solution gains a "prediction" paragraph.
6. **2.6 (old 2.12).** The solution's prediction is framed as two possibilities: sealed already, or sealed by the owner's own move (good play for the owner). The run decides between them. The review's gist simply said "the prediction is right". The `(B.ball p, B.toMove p)` command is no longer asked, so its output line is dropped.
7. **Reading times.** The review says "revise" without figures; the times above are my estimate.

## What the root must change outside this scope

### Appendix E §E.9 (`appendix-e-running-the-code.md:162–168`)

| Line | Now | Change to |
|---|---|---|
| 162 | `box in 0.5.4 (draw the position); exercise 0.9` | `box in 0.5.4 (draw the position)`; Python (`board.py`); under a second |
| 163 | `exercise 0.10 (count moves and bounces)` | delete the row |
| 164 | `boxes in 1.3.3 and 1.8.3; exercises 1.11, 1.12 (tactics)` | `boxes in 1.3.3 and 1.8.3; exercise 1.7 (tactics)`; bot-tune; seconds (1.7 about 10 s) |
| 165 | `exercise 1.13 (the script of the solutions)` | `box in 1.1.3 (the script of the solutions)`; GHCi with `-fobject-code`; under a minute. 1.13 is now a check-yourself question, but the 1.1.3 box still uses the script, so keep the row and re-point it. |
| 166 | `box in 2.2.2; exercise 2.12` | `box in 2.2.2; exercise 2.6`; GHCi; seconds |
| 167 | `box in 2.6.3; exercise 2.13 (fit --seeds 4/20/40)` | `box in 2.6.3 (fit --seeds 4/20/40)`; bot-tune; 5 s to 50 s |
| 168 | `exercise 2.11 (tactics)` | `exercise 2.5 (tactics)`; bot-tune; seconds (its optional depth-4 extension takes about a minute on 4 cores) |

### Appendix F (`appendix-f-solutions.md:16–18` and the total)

| Ch. | Pen and paper | Code | What the code needs |
|---|---|---|---|
| 0 | 1 (0.1) | — | — (the "Python only" note goes) |
| 1 | 4 (1.3–1.6) | 1 (1.7) | bot-tune (`tactics`); GHCi for the script behind the chapter's numbers (a non-exercise section of the solutions file) |
| 2 | 3 (2.2–2.4) | 2 (2.5–2.6) | bot-tune (`tactics`); GHCi. `fit` goes. |

Chapters 0–2 contribute 8 pen-and-paper exercises (was 13) and 3 code exercises (was 8) to the totals.

### Appendix C (`appendix-c-notation.md:9`, local symbols)

- "the first $k$ moves of exercise 1.13" becomes "the beam width $k$ of exercise 1.1".
- "the moves $m_1, m_2, \dots$ or children $A$, $B$, $C$ of a small hand-drawn tree" may name exercises 1.3 and 1.6.
- Add $r^\ast$, the number of replies to the best move (exercise 1.4).
- Extend the vertex list of Figure 2.2 with $e$, added in exercise 2.3.
- Optional, since they are used only in the solutions: $L(r^\ast)$ (solution 1.4) and the indicators $I_k$ (solution 1.5).

### Appendix A (`appendix-a-mathematics.md`)

- No citation of a chapter 0–2 exercise number exists in A, so nothing must change.
- The rewrites use no $\Phi$ value and no formula that A lacks. They use:
  - A.1: change of base, $10^{x} = e^{x \ln 10}$;
  - A.2: the sigmoid's derivative and the chain rule;
  - A.3: partial derivatives;
  - A.8: linearity of expectation.
- Optional "Used in" additions:
  - A.8 linearity: exercise 1.5(c);
  - A.2 sigmoid derivative: exercise 2.2;
  - A.3: exercise 2.2(b).

### Expected checker errors outside this scope

None. `node .github/scripts/check-book.mjs` reports the whole book clean after these changes. The appendices cite the old exercise numbers only in plain text, not by anchors into the solutions files.
