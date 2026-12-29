# Applying the exercise review: chapters 3–5

What was applied from [exercise-review.md](exercise-review.md) to chapters 3, 4 and 5, where the result deviates from the review, and what the root must still change in the shared files (Appendices A, C, E, F) that this task was not allowed to edit.

## Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | Map of §4 followed |
|---|---|---|---|
| 3 | 15 (6 / 5 / 4) | 9 (2 / 4 / 3) | yes |
| 4 | 14 (5 / 5 / 4) | 9 (1 / 4 / 4) | yes |
| 5 | 13 (5 / 5 / 3) | 7 (1 / 3 / 3) | yes |

Reading times ("plus … for the exercises"): chapter 3, 1 h → 1 h 30 min; chapter 4, 2 h → about 1 h 45 min; chapter 5, 1 h → about 1 h 15 min. The rewrites are fewer but harder (derivations, predict-then-run), so the times do not fall in proportion.

## Numbers checked

Every number in the rewrites was recomputed (Python, standard library or NumPy, on the committed files):

- **3.4 (old 3.9):** 0.0867; normal approximations 0.009 / 0.038 / 0.567 at $z$ = 2.37 / −1.78 / −0.17 (exact 0.0083 / 0.0432 / 0.5772). All as in the review.
- **3.5 (old 3.10):** slope 926.5, $n$ = 505; half-widths at 400 games 34.0 / 39.3 / 56.7 Elo at 50 / 75 / 90%.
- **3.6 (old 3.11):** 99.95 Elo for 64%, $E$ = 0.760; 55.26 expected wins, sd 4.77, $z$ = −1.10; at most 45 wins for −2σ. As in the review.
- **3.2 (new):** $1 - 0.975^8 = 0.18$.
- **3.9 (old 3.15):** `diff.py` re-run at this revision (6 s): output identical to the published one.
- **4.3 (old 4.8):** $b$ = 18.387, $p = 1 - 1.03 \times 10^{-8}$, leaf score 18 387. As in the review.
- **4.5 (old 4.10):** the sign argument was checked on the 43 816 bot-game rows: $dL/da$ = 0.0350 at $a = 1$, best $a$ = 0.770, mean log-loss 0.5958 → 0.5914. (New numbers, given in the solution as "computed for this solution".)
- **4.7 (old 4.12):** $n_1$ = 22 041, $n_0$ = 21 775 (all labels are 0 or 1), about $4.8 \times 10^8$ pairs.
- **5.2 (old 5.7):** every number of the review's gist reproduced to four places; finite difference 1.3147242 / 1.3118000 → 1.4621.
- **5.3 (old 5.8):** the Adam simulation gives 0.110 after 100 steps, $9.3 \times 10^{-9}$ after 1 000, $5.7 \times 10^{-99}$ after 5 000 and $3.1 \times 10^{-276}$ after 12 770 (new: confirms the "below $10^{-270}$" of the chapter). The plain-descent factor is 0.99872 (0.13%).
- **5.6 (old 5.12):** the open numbers of review §6 computed (the derivatives against the unit steps, table in the solution).

No reviewer number was wrong.

## Deviations from the review

1. **5.6 (old 5.12), "which steps cannot occur".** The review names `k_own` = 4 and `k_attacked` = 1. The solution adds two more the review missed: `mobility` 7 → 8 (impossible at the start of a move off the empty board) and `space` or `space_parity` changed alone (`space_parity` is `space mod 2`, `src/PaperSoccer/Features.hs:98`). It also notes that 8 of 15 features differ between derivative and unit step, exactly those whose step switches a unit (1–5 units).
2. **5.7 (old 5.13).** The GHCi output (`-1.8666331470234212` twice, `True`) is the output at the book pin from the earlier solution, not re-run (no Haskell build in this task); the solution says so. The `cabal test` run is optional in the exercise, as the review asks.
3. **3.7 (old 3.12).** The three `bot-tune elo` tables are the earlier solution's output at the book pin, not re-run (no Haskell build in this task). The solution now opens with the prediction the exercise asks for.
4. **4.4 (old 4.9)** kept with its part (a), as the review's verdict KEEP says; the knock-on note "adjust if (a) is dropped" does not apply.
5. **4.5 (old 4.10)** solution adds the second derivative $\frac1m\sum p(1-p)z^2 \ge 0$, so that the sign of the slope at $a = 1$ decides the side of the best $a$ (the review's gist uses this without saying it), and the actual best $a$ on the data.
6. **4.2 (old 4.6)** solution (c) adds one sentence relating chapter 2's $p(f) = 1/(1 + 10^{-f/K})$ to $\sigma(z)$, $z = f \ln 10 / K$, so (b) visibly applies to chapter 2's fit.
7. **Chapter 3 word count.** The chapter is at the 14 000-word cap of `check-book.mjs`; the check-yourself texts were tightened to stay under it.
8. **`worked.py`.** No examples were added for the solutions. STYLE §4 requires `worked.py` for hand computations *in the chapter text*; the solutions' numbers were verified by the scripts above instead. Adding them would also need a non-numeric id scheme, which `worked.py`'s sort key (`key()`, mixing `int` and `str`) does not support; the root may want to decide this book-wide.

## What the root must change in the shared files

### Appendix E §E.9 (`appendix-e-running-the-code.md`)

Replace the rows of chapters 3–5 (lines 169–179) by:

| Chapter | Box or exercise | Needs | Time |
|---|---|---|---|
| 3 | box in 3.5.3; exercise 3.7 (`elo`, with `--boot 200` and `5000`) | bot-tune | seconds |
| 3 | `worked.py 3.10` (the same interval without Haskell) | Python | under a second |
| 3 | exercise 3.8 (a bootstrap script) | Python | seconds |
| 3 | exercise 3.9 (`diff.py`) | Python | about 7 s |
| 4 | box in 4.2.3; exercise 4.6 | GHCi | seconds |
| 4 | box in 4.7.3 (`worked.py 4.13`) | Python | about a second |
| 4 | exercises 4.7, 4.8 (log-loss, AUC, a fit) | NumPy | under a minute |
| 4 | exercise 4.9 (`learn/test_loop.py Train`) | NumPy | about 7 s |
| 5 | box in 5.3.3 (the features); exercise 5.7 (`netOutput` against the reference) | GHCi | seconds |
| 5 | box in 5.3.3 (`mlp.py logit`); exercises 5.5, 5.6 | NumPy | under a second |
| 5 | exercise 5.7, optional part (`cabal test`, forward pass) | the test suite | 82 s the first time, then 8 s |

(3.13 is cut: drop it from the `elo` row. 5.6 now writes its own script with `mlp.check`, no `test_mlp.py` run.)

Line 148: "**The test suite.** Exercise 5.13 runs some of the project's tests:" → "**The test suite.** The optional part of exercise 5.7 runs some of the project's tests:" (or move the example to §E.8).

### Appendix F §F.2 (`appendix-f-solutions.md`)

| Chapter | Solutions | Pen and paper | With the code | What the code exercises need |
|---|---|---|---|---|
| 3 | Measuring strength | 4 (3.3–3.6) | 3 (3.7–3.9) | bot-tune (`elo`); Python only for the bootstrap script and `diff.py` |
| 4 | Supervised learning | 4 (4.2–4.5) | 4 (4.6–4.9) | GHCi (exercise 4.6); NumPy for the others |
| 5 | Neural networks | 3 (5.2–5.4) | 3 (5.5–5.7) | NumPy (`mlp.py`); GHCi for exercise 5.7 (the test suite optional) |

Contribution to the book total: 11 pen-and-paper (was 15) and 10 code (was 11), consistent with the review's 45 and 26.

### Appendix C (`appendix-c-notation.md:9`, local symbols)

Add: the recalibration factor $a$ of exercise 4.5 (the new logit is $a z$). The players $A$, $B$, $C$ of exercise 3.6 are already covered by "the players $A$, $B$, $C$ of a small example". No other new local symbol.

### Appendix A (`appendix-a-mathematics.md`)

- **A.10, Φ table.** Exercise 3.4 reads $\Phi(2.37) \approx 0.9911$, $\Phi(1.78) \approx 0.9624$ and $\Phi(0.17) \approx 0.567$ by linear interpolation in the 0.1-step table. Either add a sentence to A.10, "between two rows of the table, interpolate linearly", or add rows 2.37 / 0.9911, 1.78 / 0.9625, 0.17 / 0.5675 (exact values 0.99111, 0.96246, 0.56749) labelled "exercise 3.4".
- **A.10 "Used in".** Add "the ordering test at 40 games, exercise 3.4" (normal approximation with continuity correction).
- **A.1 (geometric series).** Already used by 5.4 (old 5.10); no change.
- **Citations of old exercise numbers of chapters 3–5 in Appendix A:** none (checked by grep).

### STYLE.md

Line 348 already uses "Exercise 3.2" with a text close to the new 3.2; no change needed.

### Expected `check-book.mjs` errors

None: after these commits `node .github/scripts/check-book.mjs` reports no problem in any file. The appendices cite chapters 3–5 exercises only by number in prose (E.9, F.2), not by anchor, so they do not fail the checker; they are simply out of date until the root applies the lists above.
