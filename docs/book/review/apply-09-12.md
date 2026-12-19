# Applying the exercise review: chapters 9–12

What was applied from [exercise-review.md](exercise-review.md) to chapters 9, 10, 11 and 12, where the result deviates from the review, and what the root must still change in the shared files (Appendices A, C, E, F) that this task was not allowed to edit. One section per chapter follows; each ends with its own list for the shared files, and a combined list closes the file.

## Summary

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | Map of §4 followed | Exercise time |
|---|---|---|---|---|
| 9 | 13 (6 / 4 / 3) | 8 (2 / 4 / 2) | yes | 1 h → 1 h 15 min |
| 10 | 14 (5 / 5 / 4) | 7 (1 / 3 / 3) | yes | (none stated) → about 1 h 30 min |
| 11 | 14 (6 / 5 / 3) | 7 (1 / 4 / 2) | yes | 1 h → about 1 h 30 min |
| 12 | 13 (6 / 4 / 3) | 6 (0 / 4 / 2) | yes | 1 h → about 1 h 30 min |

`bot-tune` was built in this worktree (source identical to the book pin 84a9a61) and every code exercise of chapters 9–12 was re-run; no number in these solutions is "not re-run". Solution numbers are registered in `tools/examples/ch09.py` … `ch12.py` with ids `N.k-sol` (the convention of chapters 0–2) and pass `worked.py --check`.

### Reviewer numbers that were wrong (all fixed in the solutions)

- **9.7 (old 9.11):** the 1 s balance is at 250 000 (not 250–275k); 0.5 s ≈ 120 000 (not 125k); the "2 s unobserved" caveat applies to the node search's deep iterations, not the clock's.
- **9.8 (old 9.12):** between-game sd is 0.312 (not ≈ 0.2), so ±0.05 needs ≈ 150 lost games (not 60); the run's rule fires at C = 0.
- **10.1 (new):** the budgets compared were mis-stated (server 250k → 500k is the +119 step, not the "spent" one); conclusion unchanged.
- **10.3(c) (old 10.8):** at correlation 0.8 the interval −23.4 … +27.4 excludes +35 clearly; the exercise now asks for the threshold correlation (0.66).
- **10.5(c) (old 10.11):** the median moves +7.0% (one doubled position crosses the middle), not "barely"; total +26.4%.
- **11.1 (old 11.6r):** 25 complete mirror pairs, not 27.
- **11.4(c) (old 11.10r):** Kish's number with the real group sizes is 54.9 seeds, not 60.
- **11.6 (old 11.12r):** under the observed (non-uniform) start frequencies the expectation is 162.7; a new part (c) shows 175 vs 154 is noise (50 blocks: mean 164.8, SD 5.05, range 154–176).
- **12.5 (old 12.12r):** the amendment is 6 added / 5 removed lines (not "ten"), with changes the review missed; the branch commits are not ancestors of the pin (main holds the squash 9ddff75); af81b35 fell inside the running match.

## Chapter 9


Files changed: `docs/book/09-where-does-the-bot-lose.md`, `docs/book/solutions/09-where-does-the-bot-lose.md`, `docs/book/tools/examples/ch09.py`.

### Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | Map of §4 followed |
|---|---|---|---|
| 9 | 13 (6 / 4 / 3) | 8 (2 / 4 / 2) | yes: 9.2r→9.1, new 9.x→9.2, 9.7r→9.3, 9.8→9.4, 9.9→9.5, new 9.y→9.6, 9.11r→9.7, 9.12r→9.8 |

Reading time: "plus 1 hour for the exercises" → "plus 1 hour 15 minutes" (fewer exercises, but two need a script and one a bootstrap).

Prose knock-ons fixed: `:201` "(Exercise 9.11)" → 9.7; `:354` "Exercise 9.12" → 9.8; `:356` "Exercise 9.12 runs the tool … in a few seconds" → "Exercise 9.8 … in about a minute". The sources table cited no exercise; unchanged. Chapter is at 13 99x words (the 14 000 cap): three answers were tightened to fit.

### Numbers checked

- **9.3 (old 9.7):** Var(μ₂₀) = 0.133 × 0.665 = 0.0884; won profile 0.335 + 0.264 = 0.599; mixture check algebraic. As in the review.
- **9.4 (old 9.8, kept):** 147.2 / 511.5 Elo, 3.76 points for 470 Elo, sd 2.633, z 2.28 → 0.011, 2.09 → 0.018, exact tail 0.0243 (computed; now marked "by computer", review §5). All agree.
- **9.5 (old 9.9, kept):** 0.04325, SE 0.208, 1.92 SE, 0.865/n, n = 86.5 → 87. Agree.
- **9.6 (new 9.y):** log₂1.35 = 0.433, 51.5, net −11.5, break-even 1.26; at Δ₂ = 20: 8.7, +31.3, 4. As in the review.
- **9.7 (old 9.11), re-run** (Python on the committed probe logs, 1 s): t_c = 1000 reproduces the played depth on 1 269/1 269 moves; balance between 100k and 125k for 0.5 s (≈ 120 000 by interpolation), at 250 000 for 1 s (11.8% vs 11.7%), between 500k and 525k for 2 s.
- **9.8 (old 9.12), re-run** with `bot-tune` built in this worktree at HEAD (src identical to pin 84a9a61): match 11 s, replays 41 s on 2 cores; baseline 11/20 = 0.55; profile 0.156 / 0.156 / 0.031 / 0.000 (same as the old solution); bootstrap over the 4 lost games (seed 1, 2 000 resamples): intervals 0 … 0.469, 0 … 0.469, 0 … 0.094, 0 … 0; cause-point rule gives C = 0; between-game sd at k = 10 is 0.312 → ≈ 150 lost games for ±0.05.
- Solution numbers registered in `ch09.py` as `9.3-sol` … `9.8-sol` (path `solutions/09-…md`); `worked.py --check` passes for them.

**Reviewer numbers corrected:**
1. 9.7 (old 9.11): review says 1 s balance "about 250 000–275 000"; it is at 250 000 (11.8% / 11.7%). 0.5 s: review "near 125 000"; it lies between 100k and 125k, ≈ 120 000.
2. 9.7: the review's caveat "iterations that would have finished just after 2 s are partly unobserved" is not quite right: the clock's 2 s depth is fully observed (log runs to 3 s). What is missing is the *node search's* deeper iterations that fit within ~500k nodes but end after 3 s (at the p10 rate 117 322/s, 500k nodes take 4.3 s), so "deeper" is undercounted and the true 2 s balance is somewhat below 510k. The solution says this.
3. 9.8 (old 9.12): review assumed "s around 0.2 → about 60 games"; the run gives s = 0.312 → about 150 games. The review's "intervals of several tenths" holds (0 … 0.469). The real run also shows the rule firing at C = 0, which the solution uses.

### Deviations from the review

1. **9.1 (old 9.2r)** no longer cites "the release match of chapter 10" (a later chapter); it states the emergency path via the hard cap of section 1.7.3 and keeps the hypothetical server comparison. Same intent.
2. **9.7:** the clock threshold is written $t_c$ (section 9.3.2's symbol), not $T$, which in chapter 9 is the treatment. The exercise fixes the budget grid (100k–700k, step 25k) and asks to check that t_c = 1000 reproduces the played depth.
3. **9.8:** the exercise states that `result` is the loser's result and that a lost game is the pair (`a`, `seed`) (seed 10 has a lost game in each seat), which the student needs to bootstrap correctly.
4. **9.4 (kept):** only change besides renumbering is "(by computer: a sum of 47 terms)" for the exact tail.

### What the root must change in the shared files

#### Appendix E §E.9 (`appendix-e-running-the-code.md:187–188`)

| Chapter | Box or exercise | Needs | Time |
|---|---|---|---|
| 9 | box in 9.4.3; exercise 9.8 (`tournament`, `from-positions`, then a short Python bootstrap) | bot-tune, Python | about 15 s for the match, 40 s for the replays |
| 9 | exercise 9.7 (a copy of `analyse.py` that simulates other clocks) | Python | about a second |

(9.13 is cut; 9.12 → 9.8 with no jitter-0 run; 9.11 → 9.7.)

#### Appendix F §F.2 (`appendix-f-solutions.md:25`)

`| 9 | [Where does the bot lose?](../solutions/09-where-does-the-bot-lose.md) | 4 (9.3–9.6) | 2 (9.7–9.8) | Python only; bot-tune (`tournament`, `from-positions`) for exercise 9.8 |`

#### Appendix C (local symbols)

No new symbol needed: 9.6 uses $D_K$, $\rho$, $\Delta_2$ of section 9.6.2; 9.2 uses $\mu_{ab}$, $I$ of 9.2.2; 9.7 uses $t_c$ of 9.3.2.

#### Appendix A

- No citation of old chapter-9 exercise numbers (grep).
- Optional "Used in" additions: A.1 (log₂) for exercise 9.6; A.11 (√n law) and A.12 (bootstrap) for exercise 9.8.
- Φ: exercise 9.4 (unchanged from old 9.8) reads Φ(2.28) and Φ(2.09); same need as before (interpolate in the 0.1-step table). Nothing new.

#### Expected `check-book.mjs` errors

None from chapter 9 files. The appendices cite chapter-9 exercises only by number in prose (E.9, F.2), so they are stale but do not fail the checker.

## Chapter 10


### Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | Map of §4 followed |
|---|---|---|---|
| 10 | 14 (5 / 5 / 4) | 7 (1 / 3 / 3) | yes: new→10.1; 10.6r→10.2, 10.8r→10.3, 10.9→10.4; 10.11r→10.5, 10.13r→10.6, 10.14r→10.7 |

Reading time: "about 1 hour 30 minutes (plus exercises)" → "about 1 hour 30 minutes, plus about 1 hour 30 minutes for the exercises" (line 4 gave no exercise time before; the format now matches the other chapters).

### Numbers checked

All recomputed in Python; the solution numbers are registered in `tools/examples/ch10.py` as `10.2-sol`, `10.3-sol`, `10.5-sol`, `10.6-sol`, `10.7-sol` (path `solutions/10-speed-is-strength.md`), and `worked.py --check` passes.

- **10.2 (old 10.6):** bound 1/0.87 = 1.149; μ = 0.180/0.0451 = 3.99; T₁ = 0.8636, step 2 removed 0.0169, the forward pass keeps 0.176 of 0.4864, a share of 0.362; bound 1.567, +77 Elo. As in the review. New: under the same assumption the table step removed 0.137 of the original time against its 0.075 share (the reason for part d), and the features/generator are left at 0.074/0.033.
- **10.3 (old 10.8):** SEs 20.2 and 20.7; ρ = 0 / 0.5 / 0.8 gives SE 28.9 / 20.5 / 12.9, ±56.7 / ±40.1 / ±25.4. As in the review.
- **10.5 (old 10.11):** from the per-position lines (dev-machine output at the pin): Σ spent 4 451 107, Σ time 8.5086 s, so the harmonic mean is 523 133 (= printed); median 678 086.5 (printed 678 087). Doubling the four slowest (p011, p004, p013, p009): total 523 133 → 661 159 (+26.4%), median 678 087 → 725 546 (+7.0%), arithmetic mean 714 250 → 773 316 (+8.3%).
- **10.6 (old 10.13):** 4 315/66 = 65.4; cost per collection 0.198 ms elapsed / 0.268 ms CPU (`-N`) against 0.166 / 0.164 ms (`-N1`).
- **10.7 (old 10.14):** the script run on the committed `.prof`: 47.0/41.3/36.7/7.5/5.5% with 2 422 214 / 2 203 254 / 908 996 / 689 504 / 630 094 entries. soEval 87.2 µs (about 28 µs real), genS 187.7 µs (about 61 µs); 218 960 leaves (9.0%) skipped the evaluation. As in the review.

**Reviewer numbers or claims that were wrong (fixed):**

1. **10.3(c):** the review's gist says that at correlation 0.8 "+2 ± 25 … is only at the edge of excluding +35". In fact −23.4 … +27.4 excludes +35 clearly. The exercise now asks *how strong* the correlation must be to rule out +35. The answer is r > 0.66: it is excluded at 0.8 but not at 0.5, so "spent" rests on an unmeasured correlation.
2. **10.5(c) (old 10.11):** the review says the median "barely moves, or not at all, because changing values below the middle does not change the middle". On the real data it moves by +7.0%, because p009 (367 783 → 735 566) jumps past the old middle. The solution explains this. It also adds the clock's arithmetic mean (+8.3%), which the exercise asks about.
3. **10.1 (new CY):** the review's answer says the server's budget after the programme is "about 500 000, where the gain looks spent". But the speed-up moves the server from 250 000 to about 500 000, which is the step measurement 1b priced at +119, not the spent one. The answer now compares the laptop's 150 000 → 300 000 (priced by measurement 1 at 167 − 22 = +145) with the server's 250 000 → 500 000 (+119). The conclusion is the same: it could be worth more on the slower machine.

### Re-runs

`bot-tune` was built in the worktree (src identical to the pin 84a9a61) and re-run on 2026-12-19 on prodesk1:

- **20-position bench:** the 20 result lines are `identical`, checksum `a099023dab56f56b`, median 668 698, total 520 928.
- **GC runs:** 4 318 / 66 / 4 317 collections, 33 / 274 / 17 MiB in use, the same checksum, productivity 91.2 / 99.7 / 91.9% elapsed.

The solutions keep the committed dev-machine outputs, because the exercise arithmetic (10.5) uses them, and add a one-line note with the re-run figures.

### Deviations

1. 10.1, 10.3(c), 10.5(c): as above.
2. 10.4 (old 10.9, kept): $1/(\pm0) = \pm\infty$ is now marked in the solution as "an aside, beyond what the book teaches" (review §5). Section 10.4.2 is not edited.
3. 10.7 (old 10.14): the old part (a), sum of individual time by module, is dropped, as in the review's rewrite text. The solution's part (d) adds that "per call" compares different units of work (a whole node's generation against one leaf's evaluation).
4. 10.6: the solution adds the per-collection costs, which make (c) quantitative. For the 65× against 16× it gives no mechanism ("not explained in the repository") and suggests `-A16m`/`-A32m` runs as the next experiment.
5. The solutions-file intro now says outputs were "re-run there on 2026-12-19 where noted".

### What the root must change in the shared files

**Appendix E §E.9** (`appendix-e-running-the-code.md:189–190`), replace the two chapter-10 rows with:

| Chapter | Box or exercise | Needs | Time |
|---|---|---|---|
| 10 | box in 10.2.3; exercises 10.5, 10.6 (`bench`, three runtime settings in 10.6) | bot-tune (as `$B`) | about 10 s a run |
| 10 | exercise 10.7 (the profile) | Python | under a second |

(10.12 is cut: the checksum script row goes.)

**Appendix F §F.2** (`appendix-f-solutions.md:26`):

`| 10 | [Speed is strength](../solutions/10-speed-is-strength.md) | 3 (10.2–10.4) | 3 (10.5–10.7) | bot-tune (`bench`) for exercises 10.5 and 10.6; Python only for 10.7 |`

Contribution to the book total: 3 pen-and-paper (was 5), 3 code (was 4).

**Appendix C** (`appendix-c-notation.md:9`, local symbols): add "the times $T_1, \dots, T_4$ after each speed-up step in exercise 10.2, and the correlation $r$ of exercise 10.3". The chapter-10 symbols already listed ($\omega$, $\mu$, $X$, $Y$) stay.

**Appendix A**
- No new Φ values or formulas. 10.3 uses $\operatorname{Var}(X + Y)$ with covariance and the correlation from A.8, and the solution derives $\operatorname{Var}(X - Y)$ from them in one line.
- No citation of old chapter-10 exercise numbers in Appendix A (grep). Optional: add "the difference of two ratings against one anchor, exercise 10.3" to A.8's "Used in".

**Expected check-book errors:** none. `node .github/scripts/check-book.mjs` reports OK, and the appendices cite chapter-10 exercises only in prose (E.9, F.2).

## Chapter 11


Files edited: `docs/book/11-openings-and-limits.md`, `docs/book/solutions/11-openings-and-limits.md`, `docs/book/tools/examples/ch11.py`.

### Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | Map of §4 followed |
|---|---|---|---|
| 11 | 14 (6 / 5 / 3) | 7 (1 / 4 / 2) | yes: 11.6r→11.1; 11.7r→11.2, 11.9r→11.3, 11.10r→11.4, new→11.5; 11.12r→11.6, 11.14→11.7 |

Reading time: "plus about 1 h for the exercises" → "plus about 1 h 30 min" (fewer exercises, but four are planning/design problems and 11.7 writes a script).

### Numbers checked

All recomputed (Python; `bot-tune` built at HEAD, whose `src`/`app` equal the pin 84a9a61). New `worked.py` checks: `11.1-sol` (against the chapter, the check-yourself answer) and `11.2-sol` … `11.6-sol` (against `solutions/11-openings-and-limits.md`).

- **11.2 (old 11.7):** DEFF 1.561 / 2.161 / 1.561, SE 0.03099 / 0.02578 / 0.02192, half-widths ±42.9 / ±35.7 / ±30.3; ρ = −0.03, n_eff 412. As in the review.
- **11.3 (old 11.9):** floor 0.0181 × 705.9 = 12.78 Elo (review: 12.74 from the unrounded SE; both give Φ(−0.39) = 0.35); SE for 80% power 7.14; 2369 × 1.06 = 2511 games, 22.0 h; equivalence n > 1228.6 → 1 229. Added: 80% chance of showing equivalence at truth 0 needs 3 361 games (~29 h), using Φ(1.2816) = 0.90.
- **11.4 (old 11.10):** 2744 openings, (2743/2744)^200 = 0.9297, expected 192.9 distinct. Part (c): the review's "≈ 60" assumes equal groups; 200 consecutive seeds cover 32 residues mod 56 four times and 24 three times, Σm² = 728, Kish = 200²/728 = **54.9** seeds (≈ 110 games). Solution gives both.
- **11.5 (new):** (0.335 − 0.301)/0.335 = 0.101. As in the review.
- **11.6 (old 11.12):** predictions 8.00, 54.48, 165.7; `bot-tune starts` re-run (< 1 s): output identical to the old solution (8/5, 54/29, 175/144, 197/191, 56/29, 512/257). Also re-ran seeds 10001–10200, 3 moves: 154 starts, 131 clusters (matches the chapter).
- **11.1 (old 11.6r, check yourself):** cluster-robust sums of squares from the committed files: 275.0 over 54 starts, 148.4 over 29 mirror clusters (formula half-widths ±57.9 vs ±42.9; bootstrap −16 … +104 vs −2 … +86); 15 of 25 complete mirror pairs have opposite-sign residuals.

**Reviewer numbers that were wrong:** 11.6r answer gist says "with 27 pairs"; only **25** mirror pairs have both starts played (54 starts = 2 self-mirror + 25 pairs + 2 singletons). 11.10r(c) "n_eff ≈ 60" is the equal-group idealisation; the real group sizes give 54.9. 11.12r gist "175 above the uniform maximum is within that noise": confirmed with data (see deviation 2), and the non-uniform expectation is 162.7, not 165.7.

### Deviations from the review

1. **11.1 answer** uses the real numbers from the committed files (15 of 25 pairs, 275.0 → 148.4) instead of the review's qualitative gist; cites chapter 3 §3.7 instead of 12.1.2 (chapter 12 comes later). A sources row was added for these numbers.
2. **11.6 (old 11.12)** gained a part (c): count distinct starts in the 50 blocks of 200 seeds of the 10 000-seed file (`/tmp/s.csv`, written by the exercise's own last command). Real output: mean 164.8, SD 5.05, range 154–176, so the student settles "noise or non-uniform" with evidence instead of a bare assertion. The solution also shows the starts are non-uniform (5–40 per start in 10 000 seeds) and the expectation under the observed frequencies is 162.7. Old (c) on cluster growth became (d).
3. **11.3 (a)** gives the floor as the score SE 0.0181 of worked example 11.5 (the number printed there) rather than "12.7 Elo"; the student converts with the slope.
4. **11.4 (c)** dropped "about 3.3 seeds each" from the text (word cap) and the solution computes Kish from the mod-56 structure (54.9), not 60. Its "why above" names the clock's varying node counts (the release match was a clock match), not jitter.
5. **11.3 solution** adds the 80%-probability equivalence size (3 361 games), which is why (c)'s 1 229 is "the least".
6. **Prose:** :305 "Exercise 11.14" → "Exercise 11.7"; :663 the 11.13 parenthesis replaced by the one-line recipe ("the confirmation run's `starts.csv` followed by the follow-up's `starts3.csv` without its header line"). No other chapter-11 prose or sources row cited an exercise.
7. **Word cap:** the chapter reached 14 185 words; exercise texts were tightened to get under 14 000 (now just under). The 11.7 (old 11.14) text is unchanged.
8. Old solution of 11.7(c) citing "the script of exercise 11.14" is now in 11.2(b) citing "exercise 11.7"; the 11.12 solution's reference to 11.8 is gone.

### Gate (when chapter 11 was finished)

- `node .github/scripts/check-book.mjs` → `check-book: 39 file(s), 13 chapter(s) OK (pin 84a9a61de218)`
- `python3 docs/book/tools/worked.py --check` → `worked.py: 156 example(s) agree with their chapters`
- `node .github/scripts/check-docs.mjs` → `check-docs: 171 Markdown file(s) OK`

### What the root must change in the shared files

#### Appendix E §E.9 (`appendix-e-running-the-code.md:191–192`)

| Chapter | Box or exercise | Needs | Time |
|---|---|---|---|
| 11 | box in 11.2.3 (`classes.py`); exercise 11.7 (a cluster-robust SE script) | Python | under a second |
| 11 | box in 11.3.3 (`elo --clusters`, `starts`); exercise 11.6 (`starts`, plus a few lines of Python over `/tmp/s.csv`) | bot-tune | seconds |

(11.13 is cut: `elo --clusters` remains only for the box.)

#### Appendix F §F.2 (`appendix-f-solutions.md:27`)

| 11 | [Openings and the limits of measurement](../solutions/11-openings-and-limits.md) | 4 (11.2–11.5) | 2 (11.6–11.7) | bot-tune (`starts`) for exercise 11.6; Python only for exercise 11.7 |

#### Appendix C (`appendix-c-notation.md`, local symbols)

No new local symbol. (11.1 uses residuals $e_a$, $e_b$ of a start and its mirror; add "the residuals $e_a, e_b$ of exercise 11.1" only if the root lists every exercise-local letter.)

#### Appendix A (`appendix-a-mathematics.md`)

- Φ table, rows labelled for old 11.9 (lines 206, 207, 211):
  - drop `0.482 | 0.6851 | exercise 11.9's power for +30` and `0.576 | 0.7177 | exercise 11.9's power for +17` (no longer used);
  - relabel `1.2816 | 0.9000 | 90% power (exercise 11.9)` → `… | 90% power; equivalence with probability 0.80 (exercise 11.3)`;
  - add `0.39 | 0.6517 | the two-move power ceiling, exercise 11.3 ($\Phi(-0.39) = 0.3483$)` (linear interpolation between the 0.3 and 0.4 rows gives the same 0.6517).
- No formula missing from A: the exercises use linearity of expectation (A.8), the design effect/cluster-robust variance and power formulas taught in 11.3.2/11.4.2, Kish's number (11.2.2), congruences (11.2.2).

#### Expected `check-book.mjs` errors

None from chapter 11: the appendices cite chapter-11 exercises only by number in prose, not by anchor.

## Chapter 12


Files changed: `docs/book/12-research-method.md`, `docs/book/solutions/12-research-method.md`, `docs/book/tools/examples/ch12.py`.

### Counts

| Ch. | Before (CY / PP / code) | After (CY / PP / code) | Map of §4 followed |
|---|---|---|---|
| 12 | 13 (6 / 4 / 3) | 6 (0 / 4 / 2) | yes: 12.7r→12.1, 12.8→12.2, 12.9r→12.3, 12.10→12.4, 12.12r→12.5, 12.13r→12.6 |

The `### Check yourself` H3 is dropped (no question left). The NOT-ADOPTED 12.x was not added.

Reading time ("plus … for the exercises"): 1 hour → about 1 hour 30 minutes. Fewer exercises, but two of them (12.5 audit, 12.6 rule script) are now real investigations and 12.3 is a three-part derivation.

### Chapter prose knock-ons

- `:127` "(Exercise 12.11 regenerates …)" → points to the "Run it yourself" box of section 12.5.3 (linked).
- `:365` "Exercise 12.9 measures it" → "Exercise 12.3 measures it" (still true: 12.3(b) gives +106 for a chain of two promotions of equal candidates, which supports "selection alone could make a chain of no real progress read +98").
- Sources rows: the 12.12 row drops "(exercise 12.12)"; the start-file row drops "153 starts and 130 clusters from seed 10002" and "(exercise 12.11)", citing the 12.5.3 box instead; the `elo` row drops "exercise 12.13". The confirmation run's +44, −2 … +86, +5 … +79 already have a sources row (`opening-confirmation/README.md:45-63, 97-130`), so no row was added.
- §5: the wrong 12.11 solution ("every line's seed number") is gone with the cut.

### Numbers checked

All recomputed in Python; the pen-and-paper ones are registered in `tools/examples/ch12.py` as `12.1-sol`, `12.2-sol`, `12.3-sol` (path `solutions/12-research-method.md`) and pass `worked.py --check`.

- **12.1 (old 12.7):** α′ = 1 − 0.975^{1/4} = 0.00631; z ≈ 2.49 by interpolation between Φ(2.4) and Φ(2.5) (exact 2.494). Added (new, not in the review): the cost of the correction, power for +20 at 400 games 0.209 → ≈ 0.09.
- **12.2 (old 12.8, kept):** 8.69, 17.02, −0.343, 0.634, 25.2 re-verified and now checked by `worked.py`.
- **12.3 (old 12.9):** +77.7, SE 35.6, chain +155.4, SE 50.4, half-width 98.7; σ = 694.87 × 0.05 = 34.74 (694.87 = (400/ln 10)/0.25, the Elo slope at p = 0.5, as in the 12.2 solution); b = 34.86; a = 1.003; mean among passes +53 (52.98 with table values, 53.08 exact), chain +106; at +40: a = −0.148, +64.5, chain +129. All as in the review. Solution adds: selection explains ≈ 49 of the 75-Elo excess, the rest ≈ ½ SE; and that the normal model passes an equal candidate with 0.159 vs the exact binomial 0.1841 of 6.4.2.
- **12.5 (old 12.12):** all four git commands run at this revision; the solution shows their real output (diff lines shortened with "[...]").
- **12.6 (old 12.13):** `bot-tune` built in this worktree at the book pin's source (HEAD's `src/ app/ tune/` identical to 84a9a61); `elo --clusters` re-run (0.36 s): +44, +5 … +79 over seeds, −2 … +86 over clusters, 29 clusters; the Python rule script written and run; its real output is in the solution (clusters → rule 3, seeds → rule 1).

#### Reviewer claims that were wrong or incomplete (12.5 / old 12.12)

1. **"Ten changed lines".** `git diff --numstat fd2d5f0 af81b35` gives **6 added, 5 removed**: five lines replaced and one added. The review's list also missed two of the changes: the opening paragraph (which now discloses the amendment) and the **compute estimate** (3–5 h → 4–6 h, quoting the speed of "the first games", itself evidence the match was running). It also missed that "Rules 1–3 are not applied" became "Rules 1–4" (the first version left open whether rule 4 applies to invalid games: a totality gap).
2. **"All ancestors".** fd2d5f0 → af81b35 → 8fd64e1 is a chain on the branch, but **none of them is an ancestor of the pin 84a9a61**: the main line holds the note only as the squash commit 9ddff75 (13:52). The solution says this and why it matters. There is also a fourth branch commit, 33c6fe3 (13:37:42, follow-up seeds 9601–9800), which the `git log` command prints.
3. New inference (not in the review): the Results section says the job took 5.9 h and the results were committed at 13:37, so the job started at about 07:43, within minutes of fd2d5f0; af81b35 (07:54) fell inside the run.

### Deviations from the review

1. **12.5 (old 12.12) text** keeps the old exercise's explanation of `@@` hunk headers and `--numstat` (the rewrite needs it too) and adds a hint that the Results section gives the job's duration, so part (c) can be answered from the repository.
2. **12.6 (old 12.13) script** reads the `elo` output on standard input (`… elo … > /tmp/elo.txt; python3 rule.py < /tmp/elo.txt`) instead of calling `cabal run` itself; the solution's "choices left open" list adds two the review did not name (the order of rules 2 and 4; trusting the committed `classes.out`), and notes that the elo header's "29 clusters" (after the degenerate filter) would be the safer source.
3. **12.1 (old 12.7)** solution adds the power cost of the correction (0.209 → 0.09), which the review only described qualitatively.

### What the root must change in the shared files

#### Appendix E §E.9 (`appendix-e-running-the-code.md:193–194`)

Replace the two chapter-12 rows by:

| Chapter | Box or exercise | Needs | Time |
|---|---|---|---|
| 12 | box in [12.5.3](../12-research-method.md#1253-case-study-the-record-of-one-run) (`starts`, `elo`) | bot-tune | under a second each |
| 12 | exercise 12.6 (`elo --clusters` on the confirmation run, a rule script) | bot-tune, Python | under a second each |
| 12 | exercise 12.5 (audit of a pre-registration) | git, with the branch `feat/issue-274-opening-confirmation` fetched | seconds |

#### Appendix F §F.2 (`appendix-f-solutions.md:28`)

| 12 | [Lessons on research method](../solutions/12-research-method.md) | 4 (12.1–12.4) | 2 (12.5–12.6) | git (the study's branch `feat/issue-274-opening-confirmation`) for 12.5; bot-tune (`elo`) and Python for 12.6's script |

Contribution to the book total: 4 pen-and-paper (unchanged count) and 2 code (was 3).

#### Appendix C (`appendix-c-notation.md`)

- Line 232, $b$, $a$ (section 12.3.2): "the bar $1.96\sigma$ a result must pass" — exercise 12.3 uses $b$ for the gate's bar, the Elo of a 55% score. Suggest: "the bar a result must pass ($1.96\sigma$ in section 12.3.2; the gate's 55% in exercise 12.3), and $(b - \Delta)/\sigma$".
- Add $\alpha'$: "the per-test level that keeps several tests at a joint level (exercise 12.1)", chapter 12 (unless Appendix C already lists $\alpha'$ from chapter 3; it does not for chapter 12).

#### Appendix A (`appendix-a-mathematics.md`)

- **A.10, Φ table.** The solutions read Φ by linear interpolation: $\Phi(2.49) \approx 0.9937$ (exact 0.99361) for the 2.49 SE of exercise 12.1, $\Phi(1.34) \approx 0.9096$ (exact 0.90988) for its power, $\Phi(0.15) \approx 0.5596$ (exact 0.55962) in exercise 12.3; $\Phi(1.0) = 0.8413$ is in the table. Either add "between two rows of the table, interpolate linearly" (also asked by the chapter 3–5 report) or add rows 2.49 / 0.9936 and 0.15 / 0.5596 labelled "exercises 12.1, 12.3".
- **Formulas.** The truncated-normal mean $E[\hat D \mid \hat D > b] = \Delta + \sigma\varphi(a)/(1-\Phi(a))$ is derived in 12.3.2 itself; nothing missing from A.
- **Citations of old chapter-12 exercise numbers in Appendix A:** none (grep).

#### Expected `check-book.mjs` errors

None from chapter 12: no problem reported in `12-research-method.md` or its solutions (chapter 12 at 13 784 words). The appendices cite chapter-12 exercises only by number in prose (E.9, F.2), not by anchor, so they do not fail the checker; they are out of date until the lists above are applied. (At the time of the run, the checker reported problems in chapters 9–11 files that other forks were still editing.)

## Combined list for the root (paste-ready, paths relative to `docs/book/`)

### Appendix E §E.9 (`appendix-e-running-the-code.md`, rows of chapters 9–12, lines 187–194)

```markdown
| 9 | box in 9.4.3; exercise 9.8 (`tournament`, `from-positions`, then a short Python bootstrap) | bot-tune, Python | about 15 s for the match, 40 s for the replays |
| 9 | exercise 9.7 (a copy of `analyse.py` that simulates other clocks) | Python | about a second |
| 10 | box in 10.2.3; exercises 10.5, 10.6 (`bench`, three runtime settings in 10.6) | bot-tune (as `$B`) | about 10 s a run |
| 10 | exercise 10.7 (the profile) | Python | under a second |
| 11 | box in 11.2.3 (`classes.py`); exercise 11.7 (a cluster-robust SE script) | Python | under a second |
| 11 | box in 11.3.3 (`elo --clusters`, `starts`); exercise 11.6 (`starts`, plus a few lines of Python over `/tmp/s.csv`) | bot-tune | seconds |
| 12 | box in [12.5.3](12-research-method.md#1253-case-study-the-record-of-one-run) (`starts`, `elo`) | bot-tune | under a second each |
| 12 | exercise 12.6 (`elo --clusters` on the confirmation run, a rule script) | bot-tune, Python | under a second each |
| 12 | exercise 12.5 (audit of a pre-registration) | git, with the branch `feat/issue-274-opening-confirmation` fetched | seconds |
```

Removed: 9.13, 10.12, 11.13, 12.11 (cut). Renumbered: 9.11 → 9.7, 9.12 → 9.8, 10.11 → 10.5, 10.13 → 10.6, 10.14 → 10.7, 11.12 → 11.6, 11.14 → 11.7, 12.12 → 12.5 (now on `feat/issue-274-opening-confirmation`, not `feat/issue-278-opening-clock4`), 12.13 → 12.6.

### Appendix F §F.2 (`appendix-f-solutions.md:25–28`)

```markdown
| 9 | [Where does the bot lose?](solutions/09-where-does-the-bot-lose.md) | 4 (9.3–9.6) | 2 (9.7–9.8) | Python only; bot-tune (`tournament`, `from-positions`) for exercise 9.8 |
| 10 | [Speed is strength](solutions/10-speed-is-strength.md) | 3 (10.2–10.4) | 3 (10.5–10.7) | bot-tune (`bench`) for exercises 10.5 and 10.6; Python only for 10.7 |
| 11 | [Openings and the limits of measurement](solutions/11-openings-and-limits.md) | 4 (11.2–11.5) | 2 (11.6–11.7) | bot-tune (`starts`) for exercise 11.6; Python only for exercise 11.7 |
| 12 | [Lessons on research method](solutions/12-research-method.md) | 4 (12.1–12.4) | 2 (12.5–12.6) | git (the study's branch `feat/issue-274-opening-confirmation`) for 12.5; bot-tune (`elo`) and Python for 12.6's script |
```

(Keep the existing link texts of the four rows if they differ.) Contribution of chapters 9–12 to the book total: 15 pen-and-paper (was 18) and 9 code (was 13), consistent with the review's 45 and 26.

### Appendix C (`appendix-c-notation.md`, local symbols)

- Chapter 10: add "the times $T_1, \dots, T_4$ after each speed-up step in exercise 10.2, and the correlation $r$ of exercise 10.3".
- Chapter 12: re-word $b$ ("the bar a result must pass: $1.96\sigma$ in section 12.3.2, the Elo of the gate's 55% in exercise 12.3") and add $\alpha'$ ("the per-test level that keeps several tests at a joint level, exercise 12.1").
- Chapters 9 and 11: nothing new (optionally the residuals $e_a, e_b$ of exercise 11.1).

### Appendix A (`appendix-a-mathematics.md`)

- **A.10 Φ table, old 11.9 rows:** drop `0.482 | 0.6851` and `0.576 | 0.7177`; relabel `1.2816 | 0.9000` as "90% power; equivalence with probability 0.80 (exercise 11.3)"; add `0.39 | 0.6517` (the two-move power ceiling, exercise 11.3).
- **A.10 interpolation:** the solutions read Φ(2.28), Φ(2.09) (9.4), Φ(2.49) ≈ 0.9937, Φ(1.34) ≈ 0.9096 (12.1) and Φ(0.15) ≈ 0.5596 (12.3) by linear interpolation. Add one sentence, "between two rows of the table, interpolate linearly" (the chapters 3–5 report asks for the same), or add rows 2.49 / 0.9936 and 0.15 / 0.5596.
- **Optional "Used in":** A.1 (log₂) exercise 9.6; A.8 (covariance) exercise 10.3; A.11 and A.12 exercise 9.8.
- **Citations of old chapter 9–12 exercise numbers in Appendix A:** only the Φ-table labels for old 11.9 above.

### Expected `check-book.mjs` errors

None: `node .github/scripts/check-book.mjs` reports `39 file(s), 13 chapter(s) OK` after these commits. The appendices cite chapters 9–12 exercises by number in prose only, so they are stale until the lists above are applied, but they do not fail the checker.
