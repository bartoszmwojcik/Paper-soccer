# Appendix F. Solutions

Every chapter ends with exercises at up to three levels ([STYLE section 8](STYLE.md#8-exercises) has the rules). The answers to the *check yourself* questions are folded under each question, in the chapter itself. The solutions to the *pen and paper* and *with the code* exercises are in [`solutions/`](solutions/), one file per chapter, under a heading `Exercise N.k` for each exercise. This appendix is the index of those files.

## F.1 How to use the solutions

- **Try first.** Every exercise can be solved from its chapter and the earlier ones. A solution read before an attempt teaches much less than one read after it.
- **Pen-and-paper solutions** show every step of the derivation or the computation, with the project's numbers. Where a chapter's worked example does the same arithmetic, the solution names it, so you can check it with [`tools/worked.py`](tools/worked.py).
- **Code solutions** give the command, what it printed at the book pin and how to read it. Your node rates and run times will differ from those quoted; result lines, counts and checksums must not. If they do, check that you are at the pin ([Appendix E, section E.2](appendix-e-running-the-code.md#e2-the-repository-at-the-book-pin)).
- **What a code exercise needs** is in the last column of the table below, in the words of [Appendix E, section E.9](appendix-e-running-the-code.md#e9-what-each-chapter-needs), which lists every box and exercise with its time: *Python* is the standard library only; *NumPy* adds NumPy ([E.3](appendix-e-running-the-code.md#e3-python-and-numpy)); *bot-tune* is the project's tool after the build of [E.6](appendix-e-running-the-code.md#e6-building-the-engine); *GHCi* is a session over the library ([E.8](appendix-e-running-the-code.md#e8-ghci-sessions)), after the same build.

## F.2 The solutions, chapter by chapter

| Chapter | Solutions | Pen and paper | With the code | What the code exercises need |
|---|---|---|---|---|
| 0 | [The game and the running example](solutions/00-preface-and-the-game.md) | 3 (0.6–0.8) | 2 (0.9–0.10) | Python only (`board.py` and a short script) |
| 1 | [Games as search](solutions/01-games-as-search.md) | 5 (1.6–1.10) | 3 (1.11–1.13) | bot-tune (`tactics`); GHCi for the script that classifies the running example's 185 moves |
| 2 | [Evaluation functions by hand](solutions/02-evaluation-by-hand.md) | 5 (2.6–2.10) | 3 (2.11–2.13) | bot-tune (`tactics`, `fit`); GHCi |
| 3 | [Measuring strength](solutions/03-measuring-strength.md) | 5 (3.7–3.11) | 4 (3.12–3.15) | bot-tune (`elo`); Python only for the bootstrap script and `diff.py` |
| 4 | [Supervised learning](solutions/04-supervised-learning.md) | 5 (4.6–4.10) | 4 (4.11–4.14) | GHCi (exercise 4.11); NumPy for the others |
| 5 | [Neural networks](solutions/05-neural-networks.md) | 5 (5.6–5.10) | 3 (5.11–5.13) | NumPy (`mlp.py`); the test suite and GHCi for exercise 5.13 |
| 6 | [Self-play and reinforcement learning](solutions/06-self-play.md) | 4 (6.7–6.10) | 3 (6.11–6.13) | NumPy (the loop's tests); Python only for the others; no Haskell build |
| 7 | [Representations and features](solutions/07-representations.md) | 5 (7.7–7.11) | 3 (7.12–7.14) | GHCi (exercise 7.12); Python only for the others |
| 8 | [Diagnosing a learned model](solutions/08-diagnosing-a-model.md) | 4 (8.6–8.9) | 3 (8.10–8.12) | NumPy; GHCi for exercise 8.12 |
| 9 | [Where does the bot lose?](solutions/09-where-does-the-bot-lose.md) | 4 (9.7–9.10) | 3 (9.11–9.13) | Python only; bot-tune (`tournament`, `from-positions`) for exercise 9.12 |
| 10 | [Speed is strength](solutions/10-speed-is-strength.md) | 5 (10.6–10.10) | 4 (10.11–10.14) | bot-tune (`bench`) for exercises 10.11 and 10.13; Python only for the others |
| 11 | [Openings and the limits of measurement](solutions/11-openings-and-limits.md) | 5 (11.7–11.11) | 3 (11.12–11.14) | bot-tune (`starts`, `elo --clusters`); Python only for exercise 11.14 |
| 12 | [Lessons on research method](solutions/12-research-method.md) | 4 (12.7–12.10) | 3 (12.11–12.13) | bot-tune (`starts`, `elo`); git (the study's branch) for 12.12; Python only for 12.13's script |

In all, chapters 0–12 have 59 pen-and-paper and 41 code exercises. No code exercise needs a rented machine or more than ten minutes on a laptop CPU once the engine is built.

## F.3 Sources

| Claim | Source |
|---|---|
| The numbers and ranges of the exercises | derived: the `**Exercise N.k.**` lines under `### Pen and paper` and `### With the code` of each chapter |
| What each code exercise needs | derived: each exercise's text, and Appendix E, section E.9 |
