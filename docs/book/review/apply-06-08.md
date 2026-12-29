# Applying the exercise review to chapters 6–8 (E51, #293)

This applies [`exercise-review.md`](exercise-review.md) §4–§7 to chapters 6, 7 and 8, their solutions files and their worked examples. Appendices A, C, E and F, `README.md` and `STYLE.md` are **not** edited here. The root must apply the changes listed in the last section.

## Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | New numbers |
|---|---|---|---|
| 6 | 13 (6 / 4 / 3) | 5 (1 / 3 / 1) | CY 6.1, PP 6.2–6.4, code 6.5 |
| 7 | 14 (6 / 5 / 3) | 6 (2 / 3 / 1) | CY 7.1–7.2, PP 7.3–7.5, code 7.6 |
| 8 | 12 (5 / 4 / 3) | 7 (1 / 4 / 2) | CY 8.1, PP 8.2–8.5, code 8.6–8.7 |

The numbering follows the review's map (§4) exactly:

- 6.5r → 6.1, 6.7r → 6.2, 6.8r → 6.3, 6.9r → 6.4, 6.12 → 6.5;
- 7.1r → 7.1, 7.3r → 7.2, 7.7r → 7.3, 7.10r → 7.4, new → 7.5, 7.12r → 7.6;
- 8.3r → 8.1, 8.6r → 8.2, 8.7 → 8.3, 8.8r → 8.4, 8.9 → 8.5, 8.10r → 8.6, 8.12 → 8.7.

## Knock-ons fixed in the chapters

- `06`: the reading time is now "plus about 45 minutes for the exercises". No prose or sources row cited an exercise number. The sentence "The exercises read the committed decisions instead" (6.3.3) stays true (6.5).
- `07`: the reading time is now "plus about 45 minutes". The Figure 7.1 caption, the 7.5.2 running-example paragraph and the sources row of the `cabal repl` session cite Exercise 7.6 (was 7.12); the 7.6.2 interaction sentence cites Exercise 7.4 (was 7.10); the sources row "results (Exercise 7.14)" drops the exercise. `tools/examples/ch07.py` comments cite Exercise 7.6.
- `08`: the reading time is now "plus about 50 minutes". The solutions preamble cites Exercise 8.7 (was 8.12). Review §5's maths gap in this chapter: 8.1.2 said the law of total variance came "from your probability course"; it now cites [Appendix A.8](../appendix-a-mathematics.md#a8-random-variables-expectation-and-variance), where the root has added it.

## Verification of the review's numbers

Every number in the rewrites was recomputed with Python. Those in the solutions are checked by `worked.py --check`, under ids `N.k-sol` whose "chapter" is the solutions file (the convention of the chapter 0–2 task): `6.2-sol`, `6.4-sol` (`ch06.py`), `7.4-sol`, `7.5-sol` (`ch07.py`), `8.2-sol`, `8.4-sol`, `8.6-sol` (`ch08.py`). `worked.py` itself is unchanged.

**No reviewer number was wrong.** Two details differ from the review's gist:

- **6.2(a).** Interpolating the A.10 table halfway between $\Phi(0.4) = 0.6554$ and $\Phi(0.5) = 0.6915$ gives 0.673 (the review wrote "≈ 0.674"; $\Phi(0.452)$ itself is 0.6745).
- **6.4(b).** The review compares 2.5 standard errors with "the 4.3 you get if only the 45 is treated as noisy". 4.3 is on the score scale (example 6.5's method); on the Elo scale, as the rest of the exercise works, it is $154.2/34.9 = 4.4$. The solution gives both.

Checked values:

- **6.1.** +30, +60, +90 against the +70 bar (never stops); +20, +40, +60 (stops); threshold $70/3 \approx 23$ Elo per control match.
- **6.2.** Mean 220, sd 9.95, $z = -0.45$; exact 0.6749. $\sqrt n = 24.82$, $n = 617$, bar 0.5331, 329 points; exact 0.054 and 0.810. *Added:* the smallest gate meeting both conditions under the exact binomial is 620 games and 331 points (0.050 and 0.802), checked by machine over $n \le 700$.
- **6.3.** $v(A) = v(B) = 0.5$; variances 0.25 and 0; TD → 0.6 (bias 0.1); MC → 0.5; game 3.
- **6.4.** +63.2, +56.1, +119.3, −34.9; SEs 35.3, 35.2, 34.9; 60.9; 2.5.
- **7.4.** Zero at $N_{\text{free}} = 33.2$, about ply 27; effects −0.0550 at 60, +0.0813 at 20, +0.1689 at 14.
- **7.5.** $11 \times 5 = 55$ invariant inputs.
- **8.2.** $n = 100$; 0.0104, 42%. *Added* (by simulation, 20 000 sets of 100 positions × 24 playouts at $v = 0.5$): the clipped $\hat\sigma_v$ averages about 0.016, 5% of sets exceed 0.05.
- **8.4.** 0.0499 against 0.0508; 0.18 against 0.1927; next Taylor term $\tfrac43 h^4 = 0.0108$ at $h = 0.3$.
- **8.6** (review §6 "open numbers"): Pearson 0.649 → 0.084; tau-b 0.125 → −0.013. Of the 672 pairs that involve a forced position, 649 are concordant, 0 discordant, 23 tied. The win rates take 17 distinct values.

**Commands.** The step-0 command of 8.6(b) was re-run at this branch (1.6 s); its JSON matches the excerpt. The 8.6(c) script was written and run here; its output is real. The 6.5 script (old 6.12) was re-run and prints `214.0 0.0885 0.8113` as before. The GHCi outputs of 7.6(b) (old 7.12) and 8.7 (old 8.12) were **not re-run**: the worktree has no build of the library, and building it is not a quick single-core step. They are the outputs the previous solutions recorded at the book pin; no Haskell source has changed since the pin. The 7.6 solution says so.

## Deviations from the review

1. **6.1.** The answer gives the threshold as "about a third of the interval's upper reach ($70/3 \approx 23$ Elo) per control match" instead of "a third of an interval's half-width": the intervals of 6.4.3 are asymmetric, and the exercise defines 70 as the reach above the estimate.
2. **6.2(b).** The question asks the student to *show* the two bar conditions, which the review stated; the solution derives them. The solution also adds the exact-binomial check (620 games, 331 points).
3. **6.2(c).** Asks also "what do they not buy" (a measurement), so that the answer ties back to control matches, as the review's gist does.
4. **6.4(b).** "Compare with the 4.3" becomes "compare with the reading of example 6.5, in which only the observed score is noisy" (see above: 4.4 in Elo, 4.3 on the score scale).
5. **7.4(b).** The review asked "at which searched move"; the text says "roughly at which move", since $N_{\text{free}} + \text{ply} \approx 60$ counts plies of complete moves.
6. **7.5(c).** The solution gives a concrete counter-example for the network ($\mathrm{ReLU}(x) + \mathrm{ReLU}(-x) = \lvert x \rvert$ on a mirror pair, invariant but not a function of the pair's sum). The review's gist only said "ReLU does not commute with averaging".
7. **7.6(b).** The solution keeps the full recorded GHCi session (also the move-feature rows and the pass-distance tallies), because the chapter's sources row for those numbers cites this session.
8. **8.2(a).** Reworded so that the identity $E[\bar y(1-\bar y)] = v(1-v)(n-1)/n$ is given (8.1.2 derives it) and the student shows the expectation 0 under $v \equiv 0.5$. The review's wording ("Show that … is what makes the estimator unbiased") is the same task, stated less directly.
9. **8.4.** The deviation from 0.5 is written $h$, not the review's $s$: in chapter 8, $s$ is a position ($`v(s)`$). $h$ matches A.4's $f(a + h)$.
10. **8.5 (old 8.9) and 8.7 (old 8.12).** Adopted the review's optional suggestions: 8.5(a) asks first for a guess (does even a small weight make the value loss rise?), and 8.7 asks for a prediction of where it24's AUC falls (near 0.2560, near 0.9070, or between). Their solutions gain a "prediction" paragraph.
11. **Reading times.** The review says "revise" without figures; the times above are my estimate.

## What the root must change outside this scope

### Appendix E §E.9 (`appendix-e-running-the-code.md:181–186`)

| Line | Now | Change to |
|---|---|---|
| 181 | `exercise 6.11 (unittest test_loop -k …)`, NumPy, about 18 s | delete the row |
| 182 | `exercises 6.12, 6.13 (gates and the ledger of hours)`, Python, seconds | `exercise 6.5 (the replay's gates)`; Python (standard library); under a second |
| 183 | `exercise 7.12 (the node matrix, move distances)`, GHCi, seconds | `exercise 7.6 (the node matrix, move distances)`; GHCi; seconds |
| 184 | `exercise 7.13 (gen.py, count.py); exercise 7.14 (report.json)`, Python | delete the row |
| 185 | `box in 8.2.3; exercise 8.12 (ranking the running example's moves)`, GHCi | `box in 8.2.3; exercise 8.7 (ranking the running example's moves)`; GHCi; under a minute |
| 186 | `box in 8.4.3; exercises 8.10, 8.11 (step 0, the move-ranking statistics)`, NumPy, 2 s to 6 s a run | `box in 8.4.3; exercise 8.6 (step 0; Pearson and tau-b)`; NumPy; 2 s to 6 s a run (8.6: about 2 s) |

### Appendix F (`appendix-f-solutions.md:22–24` and the total)

| Ch. | Pen and paper | Code | What the code needs |
|---|---|---|---|
| 6 | 3 (6.2–6.4) | 1 (6.5) | Python only (standard library); no Haskell build. The "NumPy (the loop's tests)" note goes. |
| 7 | 3 (7.3–7.5) | 1 (7.6) | GHCi (exercise 7.6). "Python only for the others" goes. |
| 8 | 4 (8.2–8.5) | 2 (8.6–8.7) | NumPy (exercise 8.6); GHCi for exercise 8.7 |

Chapters 6–8 contribute 10 pen-and-paper exercises (was 13) and 4 code exercises (was 9) to the totals.

### Appendix C (`appendix-c-notation.md:9`, local symbols)

Add to the "Later chapters add" list:

- the bar $c$ of a gate as a score (exercise 6.2; not the curvature $c$ of chapter 4);
- the states $A$, $B$ of the toy chains of example 6.10 and exercise 6.3 (if the list should name them; the chain of example 6.10 already uses $A$, $B$, $C$ unlisted);
- the averaged weights $\bar w_i$ of exercise 7.5;
- the deviation $h$ of a true value from 0.5, $v = 0.5 + h$, in exercise 8.4.

$R_{12}$, $R_{20}$, $R_{21}$ (exercise 6.4) are chapter 3's ratings with a subscript and need no entry.

### Appendix A (`appendix-a-mathematics.md`)

- **`:184`**: the A.10 example ends "(exercise 6.7)". Drop it, or cite [example 6.3](../06-self-play.md#642-the-mathematics-the-gate-as-a-statistical-test): the new 6.2 no longer reproduces this computation (it checks one entry of example 6.4's table at $p = 0.55$ instead).
- **`:210`, `:212`**: Φ-table rows 0.9 and 1.55 labelled "exercise 6.7 (a)/(b)". Relabel them "the A.10 example" (they are still used there) or drop them.
- **`:218`** ("Used in" of A.10): "the gate's false promotions (exercise 6.7)" becomes "the gate's false promotions and its design (exercise 6.2)".
- **Φ values the rewrites use.** 6.2 uses 1.645 and 0.8416 (already rows) and $\Phi(0.45)$, which it interpolates from the 0.4 and 0.5 rows of the main table (0.673; exact 0.6736). A row for 0.45 is optional. 6.4 quotes a one-sided p-value of about 0.006 for $z = 2.5$, which the main table gives as $1 - 0.9938$.
- **Formulas the rewrites use, all already in A:** A.2 (derivatives of $\ln$, for 8.4), A.3 (partial derivatives, 7.4), A.4 (second-order Taylor, 8.4; the delta method, 6.4), A.5 (dot product, 7.5 and 8.5), A.8 (linearity, variance of a Bernoulli variable, variances of independent sums, the law of total variance: 6.3, 6.4, 8.2), A.9–A.11 (6.2).
- **Optional "Used in" additions:** A.4: the gain of a perfect model over a coin, exercise 8.4; A.8: variances of independent sums, exercise 6.4; A.10: gate design, exercise 6.2.
- No other A line cites a chapter 6–8 exercise number.

### Expected checker errors outside this scope

None. `node .github/scripts/check-book.mjs` reports the whole book clean after these changes. The appendices cite the old exercise numbers only in plain text, not by anchors into the solutions files, so the stale citations above are not caught by the checker and must be fixed by hand.
