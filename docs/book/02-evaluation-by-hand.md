# Chapter 2. Evaluation functions by hand

**Prerequisites:** [chapter 0](00-preface-and-the-game.md) and [chapter 1](01-games-as-search.md) (search: game trees, alpha-beta, node budgets, the threat check and the trap filter); from your courses, linear algebra (vectors and the dot product), the definition of a graph and of breadth-first search, and basic probability.
**Reading time:** about 1 h 30 min, plus about 1 h 15 min for the exercises.

## Learning objectives

After this chapter you can:

- define an evaluation function, a feature and a linear evaluation, and compute a linear evaluation by hand from a feature vector and a weight vector;
- say when a score is zero-sum, check it for a given evaluation, and explain why a search that negates scores needs it;
- explain the retreat evaluation, the no-concede guard and leaf parity, and read an ablation that separates the two;
- compute the phase-aware ball weight for a given number of drawn segments, and show why it must round towards zero;
- model a position as a graph, decide whether a goal is sealed, and count edge-disjoint paths to it by augmenting paths;
- compute the ten features of the trap-aware evaluation for a position of the running example and its score;
- fit the weights of a hand-written evaluation to game results with the project's method (a logistic of the score, squared error, coordinate descent), and say what such a fit does and does not prove.

## Summary

A search cannot look to the end of a game, so at the edge of its tree it needs a number that says how good a position looks: an *evaluation function*. This chapter builds the project's hand-written evaluations one at a time: one that rewards progress towards the opponent's goal; one that adds up ten *features* of the position with ten *weights*; one that flips the sign of progress and adds a hard rule never to concede a goal (the rule turned out to carry most of its strength); one that changes its mind as the board fills up; and one that treats the board as a graph and asks whether a goal can still be reached, and by how many separate routes, a maximum-flow problem. Each is applied to the running example, and they disagree about it in instructive ways. Finally we fit the ten weights to the results of 240 self-played games, the project's first piece of learning. The fit lowered a squared error from 0.2456 to 0.2415, only a little better than guessing, and the fitted weights were kept because they won more games. [Chapter 4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) turns this fit into logistic regression.

## 2.1 What an evaluation function does

### 2.1.1 Intuition: judging a position at a glance

A strong chess player walking past a game can say within seconds "White is better". They do not calculate every continuation; they weigh a few impressions (material, king safety, active pieces) into one judgement. It can be wrong, but it is fast, and good enough to decide which lines deserve calculation.

A game program needs the same thing. The *search* of [chapter 1](01-games-as-search.md#11-game-trees) looks at its moves, the replies, its answers, and so on, a fixed number of complete moves deep (the *depth*). It cannot reach the end of the game, because the tree grows far too fast. At the bottom of the tree, at the *leaves*, it must stop and ask "how good does this position look?" The function that answers is the **evaluation function**. The search then assumes both sides play their best (*minimax*, [chapter 1](01-games-as-search.md#12-minimax-and-negamax)) and backs the leaf scores up to the root to choose a move. The evaluation is the program's judgement at a glance; the search is its calculation. [Chapter 9](09-where-does-the-bot-lose.md#96-knowledge-versus-search) asks which of the two the project's bots needed more.

### 2.1.2 The mathematics: features, weights and zero-sum scores

**Evaluation function.** An evaluation function is a function $f$ from positions to numbers. We write $f(s)$ for the score of position $s$ from the view of the *side to move*: the larger, the better for that side. It is *static*: it looks only at $s$, not at the moves that follow. The project's scores are integers; a game that is over scores $`+1\,000\,000`$ for the winner and $`-1\,000\,000`$ for the loser, far above any open position ([chapter 1](01-games-as-search.md#122-the-mathematics-minimax-negamax-and-the-horizon) shows how the search adjusts these to prefer faster wins).

**Feature.** A *feature* is a number computed from a position that describes one aspect of it: how far the ball is from a goal, how many directions are free at the ball. We write the features of $s$ as a vector $\mathbf{x}(s) = (x_1(s), \dots, x_{n_f}(s))$.

**Linear evaluation and weights.** The simplest way to combine features is a weighted sum:

```math
f(s) = \mathbf{w}^\top \mathbf{x}(s) = \sum_{j=1}^{n_f} w_j \, x_j(s).
```

The numbers $w_j$ are the **weights**: $w_j$ is the number of score points one unit of feature $j$ is worth. A feature that is always 1 makes its weight a constant term (the *bias*, $w_0$ in [Appendix C](appendix-c-notation.md)). Such an $f$ is a **linear evaluation**: linear in the features, which themselves can be complicated functions of $s$.

**Only the order matters to the search.** Minimax only ever compares scores. Replace $f$ by $g \circ f$ with $g$ strictly increasing (say $g(v) = 3v$): then $`f(s) < f(s')`$ exactly when $`g(f(s)) < g(f(s'))`$, so every maximum and minimum in the tree is taken at the same leaf, and the search chooses the same move. Only the *order* an evaluation puts positions in matters, not its size. (Two provisos: $g$ must keep open scores below the $`\pm 1\,000\,000`$ of finished games, and for a search that negates scores it must keep the zero-sum property, $g(-v) = -g(v)$, as $g(v) = 3v$ does.) Sections 2.5.3 and 2.6.2 use this.

**Points of view and zero-sum scores.** Write $f_P(s)$ for the score of $s$ from player $P$'s view, and $\bar{P}$ for the other player. An evaluation is **zero-sum** when one player's gain is exactly the other's loss:

$$
f_P(s) = -f_{\bar{P}}(s) \quad \text{for every position } s \text{ and player } P.
$$

The game is zero-sum (no draws; one player's win is the other's loss), but an evaluation need not be. Why care? *Negamax* ([chapter 1](01-games-as-search.md#12-minimax-and-negamax)) keeps one number per node, the score for the side to move there, and passes it up by negating it: the parent's score of a child is minus the child's own. That step *is* the identity above. With an evaluation that is not zero-sum, the negated number is not the parent's view, and the search silently mixes two questions. A simple way to get the property: compute a score $v(s)$ for the side to move and define

```math
f_P(s) = \begin{cases} v(s) & \text{if } P \text{ is to move in } s, \\ -v(s) & \text{otherwise.} \end{cases}
```

The ten-feature evaluation of section 2.2 is built this way.

### 2.1.3 Case study: the first evaluation, progress

**The question.** The first bots (levels 1 and 2, alpha-beta at depth 2 and 4) needed an evaluation on day one. The obvious idea: as in football, you want the ball near the opponent's goal.

**The method.** `evaluate` in `src/PaperSoccer/Bot.hs` scores the ball's progress towards the goal attacked, 100 points per unit (a unit is half a row, so 200 points a row), with a small pull towards the middle column:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:410-421`

```haskell
evaluate :: Player -> B.Position -> Int
evaluate pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing ->
    let (x, y) = B.ball p
        l = sizeLength (B.size p)
        w = sizeWidth (B.size p)
        towardsTop = (l + 1 - y) - (y + 1)
        progress = if attacks pl == TopGoal then towardsTop else negate towardsTop
     in progress * 100 - abs (x - w `div` 2) * 8
```

1. `evaluate` takes a player `pl` (whose view) and a position of the fast engine (`B.Position`, the bitboard engine of [chapter 0](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules)) and returns an integer.
2. `B.ending p` is a `Maybe`: `Just e` if the game ended with `e`, else `Nothing` ([Appendix B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
3. Lines 3–5: for an ended game the guards after `Just e` give `winScore` (one million) if `pl` won, its negative otherwise. A guard can follow a pattern in a `case` as it follows an equation.
4. Lines 6–9: for an open game, `(x, y)` is the ball, `l` the length (10), `w` the width (8).
5. `towardsTop` is the ball's distance to the bottom goal minus its distance to the top goal: $(\mathrm{length} + 1 - y) - (y + 1) = \mathrm{length} - 2y$, from $+10$ on the top goal line to $-10$ on the bottom one.
6. `progress` keeps that sign for the first player (who attacks the top goal) and flips it for the second.
7. The score: 100 per unit of progress, minus 8 per column away from the middle. Moving the ball one row changes $\mathrm{length} - 2y$ by 2, so a row is worth 200 points.

**The result on the running example.** In the running example ([section 0.5](00-preface-and-the-game.md#05-the-running-example)) the bot is the first player and the ball is at $(2, 5)$: $\mathrm{length} - 2y = 10 - 10 = 0$ units of progress, $|2 - 4| = 2$ columns from the middle (`worked.py` example 2.1):

- the bot's score: 0 x 100 - 2 x 8 = -16;
- the owner's score: 0 x 100 - 2 x 8 = -16, since the owner's progress is $-0 = 0$;
- their sum: -32, not 0.

So `evaluate` is **not zero-sum**: the centre pull is subtracted from both views, while the progress term alone would be. Levels 1 and 2 do not need the property, because their alpha-beta scores every node from the root player's view (plain minimax).

**What it means.** We ask every evaluation of this chapter the same question: of the bot's 185 distinct complete moves in the running example, which does it like best? Each move's position is scored from the bot's view, with the owner to move. A move's *rank* is one plus the number of moves that score strictly higher. Under `evaluate`, 15 moves share the best score, −24: all end with the ball at $(1, 5)$, one column further left on the middle row. The bot's actual move, `N SW` (north, then south-west), is one of them. The best of the 15 *safe* moves ([section 0.5.4](00-preface-and-the-game.md#054-was-it-avoidable)) ranks only 16th: every safe move takes the ball down towards the bot's own goal, which progress punishes. The Monte Carlo bot that played the game ordered its moves by this evaluation and kept the 10 best at each node ([chapter 1](01-games-as-search.md#193-case-study-the-monte-carlo-bot-and-the-running-example)); if its generator saw these moves, no safe one made its list.

> [!WARNING]
> **Pitfall: an evaluation that points the wrong way at the worst moment.** Progress is a sensible average rule, but here it ranks the losing move first. A static score is a guess about the future; what it cannot see (that the owner can bounce down into the bot's goal) must be found by the search or by a filter.

## 2.2 A linear evaluation of ten features

### 2.2.1 Intuition: a checklist with weights

A doctor judging a patient's risk goes through a checklist (age, blood pressure, smoking), gives each item a weight from experience, and adds up. One item can mislead; the sum is more robust. And when the doctor learns which patients fell ill, the weights can be adjusted.

The project's second evaluation, written for its main search (*the trap-aware search*, `strong`, [chapter 1](01-games-as-search.md#143-case-study-the-engines-search)), is such a checklist. It asks ten questions from the view of the side to move. How far has the ball progressed? How many directions are free? If I move now, on which free points could my move end, and how far up the board is the best of them? Is my own goal area crowded? Each answer is a feature; the evaluation is their weighted sum. It is called *trap-aware* because several features were chosen to notice positions in which a player is about to be trapped.

### 2.2.2 The mathematics: ten features of the running example

**The features.** Let $P$ be the side to move. Let $\rho(y)$ be the number of rows from $P$'s own goal line to row $y$: $\rho(y) = \mathrm{length} - y$ for the first player (who defends the bottom line $y = \mathrm{length}$) and $\rho(y) = y$ for the second. With the ball at $(x_b, y_b)$, the board's length, $\mathrm{length}$, and width, $\mathrm{width}$, the ten features of `src/PaperSoccer/Eval.hs` are:

| $j$ | Name | Definition |
|---|---|---|
| 1 | progress | $\rho(y_b) - (\mathrm{length} - \rho(y_b))$: rows to the own goal line minus rows to the goal line attacked |
| 2 | centre | $-\lvert x_b - \mathrm{width}/2 \rvert$ |
| 3 | mobility | the number of legal passes from the ball, 0 to 8 |
| 4 | best end | the largest $\rho(y)$ over the reachable end points $\mathcal{R}$ (below); 0 if $\mathcal{R}$ is empty |
| 5 | average end | $\lfloor 4 \sum_{(x, y) \in \mathcal{R}} \rho(y) / \lvert \mathcal{R} \rvert \rfloor$, four times the average, rounded down; 0 if $\mathcal{R}$ is empty |
| 6 | few ends | $\max(0, 3 - \lvert \mathcal{R} \rvert)$ |
| 7 | all own half | 1 if $\mathcal{R}$ is not empty and every end point lies in the own half (the best end is below $\mathrm{length}/2$), else 0 |
| 8 | own-goal density | the touched points within two rows of the own goal line, side points not counted |
| 9 | their-goal density | the same around the goal line attacked |
| 10 | tempo | always 1 |

**The reachable end points.** Features 4 to 7 need the set $\mathcal{R}$ of points on which $P$'s next move could end. Generating every complete move would be exact but can mean hundreds of thousands of moves, so the project uses a cheap *flood fill*. Start at the ball and follow every undrawn segment the rules allow. A segment into a goal is ignored. One that reaches an *occupied* point (touched by a drawn segment, or on a side) not seen before is a bounce: continue the fill from there. One that reaches a *free* point ends a move: put the point in $\mathcal{R}$ and stop there. Each point is visited at most once. The fill over-approximates: a real chain draws segments as it goes, which can block its own later passes, and the fill ignores this. Still, every real end point is in $\mathcal{R}$. Take a real move from the ball $p_0$ through $p_1, \dots, p_k$. A chain touches a point only by landing on it, and landing on a free point ends the move; so every $p_i$ with $`i < k`$ was occupied before the move, $p_k$ was free, and every segment $p_i p_{i+1}$ was undrawn. By induction the fill reaches every $p_i$: it starts at $p_0$, and from an occupied $p_i$ it follows every undrawn segment, $p_i p_{i+1}$ among them. So it reaches the free point $p_k$ and puts it in $\mathcal{R}$. But $\mathcal{R}$ may hold a few points that no real move reaches. The evaluation runs at every leaf, so cheap beats exact.

**The running example, by hand.** Below, the bot's reachable end points are marked `E`; `B` is the ball, `o` a touched point, `#` an untouched side point, `.` a free point, `G` a goal point.

```text
      x: 0  1  2  3  4  5  6  7  8
y = -1:           G  G  G
y =  0:  #  o  o  o  o  o  o  o  #
y =  1:  o  o  o  o  o  o  o  o  o
y =  2:  o  o  o  o  o  o  o  o  o
y =  3:  o  o  o  o  o  o  o  o  o
y =  4:  #  o  o  o  o  o  o  o  #
y =  5:  #  E  B  o  o  o  o  o  o
y =  6:  #  E  o  o  o  E  E  o  o
y =  7:  #  E  o  o  o  o  o  E  #
y =  8:  #  E  o  o  o  o  o  E  #
y =  9:  #  E  E  o  E  E  o  .  #
y = 10:  #  #  #  #  E  #  #  #  #
y = 11:           G  G  G
```

No free point lies above the middle row. The features, one at a time (the bot defends $y = 10$, so $\rho(y) = 10 - y$):

1. **Progress:** $\rho(5) - (10 - \rho(5)) = 5 - 5 = 0$.
2. **Centre:** $-\lvert 2 - 4 \rvert = -2$.
3. **Mobility:** the ball arrived along one segment, now drawn; the other seven directions are open: 7.
4. **Best end.** The fill finds 13 reachable end points (`worked.py` example 2.6): $(4, 10)$; $(1, 9), (2, 9), (4, 9), (5, 9)$; $(1, 8), (7, 8)$; $(1, 7), (7, 7)$; $(1, 6), (5, 6), (6, 6)$; $(1, 5)$. Their $\rho$ values are 0; four 1s; two 2s; two 3s; three 4s; and 5. The best is 5.
5. **Average end:** the $\rho$ values sum to $0 + 4 + 4 + 6 + 12 + 5 = 31$, so the feature is (4 x 31) div 13 = 9 (`div` rounds $124/13 = 9.54$ down).
6. **Few ends:** $\max(0, 3 - 13) = 0$.
7. **All own half:** the best end, 5, is not below $\mathrm{length}/2 = 5$, so 0.
8. **Own-goal density:** rows 8 to 10 without side points are 7 points in each of rows 8 and 9 plus the goal-line middle $(4, 10)$, which the area counts (the code does not treat it as a side point, since it is not occupied at the start). Touched: five in row 8, two in row 9: **7**.
9. **Their-goal density:** the same 15-point area at the top, all touched: **15**.
10. **Tempo:** 1.

So the feature vector is x = (0, -2, 7, 5, 9, 0, 0, 7, 15, 1).

**The two weight vectors.** The project has hand-picked weights and weights fitted to game results (section 2.6 explains how):

| Feature | progress | centre | mobility | best end | average end | few ends | all own half | own-goal density | their-goal density | tempo |
|---|---|---|---|---|---|---|---|---|---|---|
| hand-picked $\mathbf{w}$ | 100 | 8 | 10 | 40 | 6 | −60 | −80 | −12 | 12 | 20 |
| fitted $\mathbf{w}$ | −3 | 139 | −114 | 393 | −18 | 337 | −395 | 78 | −53 | −953 |

With the fitted weights, term by term: $0$; $139 \cdot (-2) = -278$; $-114 \cdot 7 = -798$; $393 \cdot 5 = 1965$; $-18 \cdot 9 = -162$; $0$; $0$; $78 \cdot 7 = 546$; $-53 \cdot 15 = -795$; $-953$. The sum is the fitted score: -475. With the hand-picked weights, $0 - 16 + 70 + 200 + 54 + 0 + 0 - 84 + 180 + 20$ gives a hand-picked score of 424 (`worked.py` example 2.6). The two disagree in sign. The hand-picked weights like the crowded area in front of the goal attacked (+180); the fitted ones punish it (−795) and also count tempo (−953) and mobility (−798) against the bot. Section 2.6.3 returns to these surprising signs.

**Scoring the moves.** A depth-1 search would score the position after each of the bot's moves. There the *owner* is to move, so the evaluation computes the owner's score $v$ and the bot's view is $-v$ (section 2.1.2). After `N SW` the ball is at $(1, 5)$; for the owner $\rho(y) = y$. The fill finds the same end points except $(1, 5)$, now occupied: 12 points, whose $\rho$ values have best 10, sum 94, average feature 31. The best end is $(4, 10)$, the middle of the bot's own goal line: the fill has found that the owner can bounce all the way down to the bot's goal line (it ignores the goal itself, but a ball on that point stands one pass from the goal). The owner's features are x = (0, -3, 7, 10, 31, 0, 0, 15, 7, 1), and (`worked.py` example 2.7):

- after N SW, fitted score for the owner: 2003, so -2003 for the bot;
- after N SW, hand-picked score for the owner: 556;
- after the safe move `SE S S E NE E NW` (ball at $(5, 6)$, owner's features (2, −1, 7, 7, 24, 0, 0, 15, 7, 1)), fitted score for the owner: 1222, so -1222 for the bot.

The fitted evaluation prefers the safe move by 781 points. Over all 185 moves the result is striking: the 14 moves it likes best are 14 of the 15 safe moves; `N SW` ranks 27th, and the last safe move 45th. A static score cannot *prove* a move safe, but here the opponent's best reachable end point carries most of the danger signal.

![The position after the bot's move N SW](figures/02-after-losing-move.svg)

*Figure 2.1.* The position after `N SW` (150 passes), the owner (red, attacking the bottom goal) to move from $(1, 5)$. From here the owner can bounce down through the touched points of the lower middle to the bottom goal line; in the real game the route was $(2, 6)$, $(2, 5)$, $(3, 6)$, $(3, 7)$, $(2, 8)$, $(3, 9)$, $(3, 10)$ and into the goal. Made with `python3 docs/book/tools/board.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json --passes 150 --labels --out docs/book/figures/02-after-losing-move.svg`.

Figure 2.1 shows the touched points of the lower middle that the fill bounces through, which is why the owner's best-end feature is 10, the largest possible.

**Where the ten features come from, and what can be claimed for them.** They were not derived; they were designed from a diagnosis. The owner beat the early bots mostly by trapping them, and the specification of the trap-aware search listed what the progress evaluation could not see. Each feature answers one item of that list:

| What the progress evaluation could not see | Features |
|---|---|
| (kept from section 2.1.3) where the ball stands | progress, centre |
| how many ways out the ball has | mobility |
| where the next move can end, and whether every end is near one's own goal | best end, average end, all own half |
| how close the mover is to being stuck | few ends |
| crowded lines near a goal, which give bounces and so chains | the two densities |
| whose turn it is | tempo |

Three questions can be asked of such a list, and they have answers of different kinds.

*Is it complete?* Not in any useful sense. The only exact evaluation is the true value $V(s)$ of section 1.1.2, and computing it is the search we cannot afford. Ten numbers compress a position of 99 points and a few hundred segments, so many positions share one feature vector, and nothing forces them to share a value: two positions that differ only in segments beyond the reach of the flood fill and away from both goal areas have the same ten features.

*Does each feature help?* For the fit of section 2.6, adding a feature can never make the best achievable error worse: the old weights, with weight 0 on the new feature, are still available, so the minimum over the larger set is at most the old one. But a lower fitting error is not a stronger bot (section 2.6.3), and for playing strength there is no theorem. That a feature helps is an empirical claim, settled only by an *ablation*: remove it, refit, play a match (section 2.3.3 runs one). The project never ablated these ten one by one; it measured the set as a whole against the progress evaluation (section 2.2.3). [Chapter 3](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise) shows the price: resolving a feature worth 20 Elo takes about 1 160 games, so ten such tests would take over 11 000.

*Do the weights say which features matter?* Not one at a time. Features that move together, such as the best and the average end, can trade weight with little change in the score, which is why section 2.6.3 warns against reading single weights. [Chapter 7](07-representations.md#78-what-helped-what-did-not-and-why-offline-is-not-enough) returns to which features were worth having.

> [!NOTE]
> **Run it yourself.** All the numbers of this section, in GHCi over the library at the book pin ([Appendix E](appendix-e-running-the-code.md#e8-ghci-sessions) describes the set-up; in short: install GHC 9.10 and `cabal`, then run `cabal build lib:paper-soccer exe:bot-tune` once in the repository; a session then starts in a few seconds). Run `cabal repl -v0 lib:paper-soccer` in the repository and type the lines below. After two warnings about optimisation flags (and one about an incomplete pattern in `let Just …`, harmless here) it prints the features, the pair `(424,-475)` (hand-picked, fitted), the 13 end points, `185`, and the three best moves by the fitted score, `[(-1222,[SE,S,S,E,NE,E,NW]),(-1319,[SE,S,W,NW]),(-1440,[SE,S,S,E,NE,NE])]`. Replace `Bot.trapAware` by `Bot.evaluate`, `Bot.retreat` or `Bot.accessEval Bot.defaultAccess` to rank by the other evaluations of this chapter; that is how every rank in the chapter was computed.

```text
import PaperSoccer.Board
import qualified PaperSoccer.Bitboard as B
import qualified PaperSoccer.Eval as E
import qualified PaperSoccer.Bot as Bot
import qualified PaperSoccer.Ladder as L
import Data.List (sortOn)
toks <- fmap (words . unlines . drop 2 . lines) (readFile "test/fixtures/owner-trap-1.txt")
let dir t = [d | d <- [minBound .. maxBound :: Direction], show d == t] !! 0
let at n = either (error . show) id (B.replay Size10x8 (map dir (take n toks)))
let p = at 148
E.features p
(E.score E.handWeights p, E.score E.fittedWeights p)
B.reachableEnds p
let Just (ms, _) = L.exhaustiveMoves (const False) 10000000 p
length ms
take 3 (sortOn (negate . fst) [(Bot.trapAware First q, m) | (m, q) <- ms])
```

### 2.2.3 Case study: the trap-aware evaluation in the search

**The question.** The trap-aware search ([chapter 1](01-games-as-search.md#143-case-study-the-engines-search)) first used the progress evaluation at its leaves. Would the ten features make it stronger, at an affordable cost in speed?

**The method.** The features, computed on the fast engine's bitboards:

Excerpt: `src/PaperSoccer/Eval.hs@84a9a61:122-145`

```haskell
features :: B.Position -> Features
features p =
  Features
    { fProgress = progress
    , fCentre = negate (abs (x - w `div` 2))
    , fMobility = popCount (B.legalMask p)
    , fReplyBest = if n == 0 then 0 else best
    , fReplyAverage = if n == 0 then 0 else (4 * total) `div` n
    , fFewReplies = max 0 (3 - n)
    , fAllOwnHalf = if n /= 0 && best < half then 1 else 0
    , fOwnGoalDensity = B.goalAreaDensity p (attacks (other me))
    , fTheirGoalDensity = B.goalAreaDensity p (attacks me)
    , fTempo = 1
    }
  where
    me = B.toMove p
    (x, y) = B.ball p
    l = sizeLength (B.size p)
    w = sizeWidth (B.size p)
    half = l `div` 2
    -- rows from the own goal line: the first player defends y = l
    fromOwn yy = if attacks me == TopGoal then l - yy else yy
    progress = fromOwn y - (l - fromOwn y)
    (n, total, best) = B.reachableEndRows fromOwn p
```

1. `features` builds a `Features` record ([Appendix B.3](appendix-b-reading-haskell.md#b3-data-types)), one field per feature.
2. `fProgress` and `fCentre` are features 1 and 2.
3. `fMobility` counts the 1 bits of the legal-pass mask, one bit per legal direction ([Appendix B.10](appendix-b-reading-haskell.md#b10-bits-and-bitboards)).
4. Features 4–7 come from `n`, `total`, `best`: the count, sum and maximum of `fromOwn` over the reachable end points.
5. Each density is one masked bit count, around the defended goal (`attacks (other me)`, the goal the opponent attacks) and the attacked one.
6. In the `where` block, `fromOwn` is our $\rho$; the last line runs the flood fill (`B.reachableEndRows`) and takes its summary apart.

The score is the dot product, made zero-sum as in section 2.1.2:

Excerpt: `src/PaperSoccer/Eval.hs@84a9a61:147-154`

```haskell
-- | The score of a position for the side to move.
score :: Weights -> B.Position -> Int
score wts p = sum (zipWith (*) (weightList wts) (featureList (features p)))

-- | The score from a given player's view (the 'Evaluator' shape the search
-- takes): the side to move's score, negated for the other player.
evaluateWith :: Weights -> Player -> B.Position -> Int
evaluateWith wts pl p = let v = score wts p in if pl == B.toMove p then v else negate v
```

1. `score` multiplies weights and features pairwise (`zipWith (*)`) and sums: $\mathbf{w}^\top \mathbf{x}(s)$.
2. `evaluateWith` returns `v` for the side to move and `negate v` for the other player.

**The result.** The search still orders its moves by the cheap progress score and uses the new score only at the leaves; ordering by the new score made it about four times slower per node. Measured on 10 × 8 (wins of the first-named bot):

| Match | Result |
|---|---|
| fitted weights against the progress evaluation, both searching 20 000 nodes | 25 of 40 |
| fitted against hand-picked weights, 20 000 nodes | 25 of 40 |
| the trap-aware search (fitted, 200 000 nodes) against the same search with the progress evaluation | 14 of 20, at 0.80 s per move against 0.77 s |
| tactical suite (44 cases), fitted and hand-picked weights at 200 000 nodes | 43 of 44 each |

**What it means.** The fitted evaluation won more than half its games against both the old evaluation and the hand-picked weights, at almost the same speed. The samples are small ([chapter 3](03-measuring-strength.md#31-win-rates-and-their-noise) shows how far 25 of 40 can stray from the truth by chance). Tactically the weight sets are equal: those cases are decided by the search and its trap filter. The evaluation's alpha-beta twin with the guard of the next section, *the trap-aware alpha-beta bot* (`ab-trap:4`), joined the panel of opponents every later candidate was tested against (section 2.4.3).

## 2.3 Retreat and the no-concede guard

### 2.3.1 Intuition: a plan and a rule

The project's owner proposed a counter-intuitive idea: keep the ball near your *own* goal. The opponent then starts every move deep in its attacking zone, where the lines are dense, and dense lines mean bounces and traps. On its own the idea is suicidal, since a ball near your goal invites a shot, so it came with a hard rule: **never play a move after which the opponent can score at once.**

These are two kinds of knowledge. Retreat is a *preference*, a score traded off against others. The rule is a *filter*, which removes moves before any score is looked at: a driver who prefers the scenic route but never runs a red light. Keeping them apart lets us ask which one did the work.

### 2.3.2 The mathematics: a sign flip, a filter and leaf parity

**The retreat evaluation.** It is the progress term with its sign flipped and no centre term:

$$
\text{retreat}_P(s) = -100 \cdot \text{progress}_P(s), \qquad \text{progress}_P(s) = \pm (\mathrm{length} - 2y_b),
$$

with $+$ for the first player and $-$ for the second. On the 10 × 8 board, for the first player (`worked.py` example 2.2):

- ball on the goal line attacked (y = 0): -1000;
- ball one row from the own goal line (y = 9): 800;
- ball on the own goal line (y = 10): 1000;
- running example, ball in row 5: 0.

Every point of a row scores the same. Retreat is zero-sum, since $\text{progress}_{\bar P} = -\text{progress}_P$; dropping the centre term made it so. In code it is `evaluate` with its last line replaced by `negate (progress * 100)` (`src/PaperSoccer/Bot.hs`, `retreat`).

**The guard.** A move $a$ in position $s$ *concedes* when in $s \cdot a$ the opponent has a complete move that ends in our goal. Let

```math
A_{\text{safe}}(s) = \{ a \in A(s) : \text{the game goes on after } a, \text{ and } a \text{ does not concede} \}.
```

The guard searches $A_{\text{safe}}(s)$, or all of $A(s)$ when it is empty (the bot must still move); a winning move is played at once. Checking "concedes" generates the opponent's moves until one scores, capped at 20 000 expanded positions, after the flood fill of section 2.2.2 has had a chance to prove cheaply that no goal is reachable. A capped check counts as "does not concede". The guard runs at every node of the alpha-beta tree, for both sides, before the *beam* (alpha-beta at these levels searches only the 12 best moves of each node by static score), and the leaves get a *threat check* one complete move deep: if the side to move there can score, the leaf counts as its win.

**Leaf parity.** As the pitfall of [section 1.2.3](01-games-as-search.md#123-case-study-minimax-in-the-engine-and-the-definition-of-safe) showed, the side to move alternates with the ply, so at even depth every leaf has the *root player* to move and at odd depth the *opponent*. At depth 4 retreat therefore rewards *starting our next move* near our own goal; at depth 3 it would score where the opponent starts. One formula, two plans. (The project's catalogue, its list of every bot worth playing, keeps a depth-3 progress bot only as a rejected entry, with exactly this note.)

### 2.3.3 Case study: the retreat experiment of 2026-11-28

**The question.** The owner's hypothesis: the retreat bot will make the opponent start deep in dense lines and lose to bounces and traps. The agent who wrote the specification predicted the opposite, weaker play than the progress bot at depth 4: a side near its own goal risks own goals and getting stuck. Either result would measure how much of the old bots' strength came from progress.

**The method.** Two *offline* bots (used by the project's tools, not by the app), retreat with the guard in alpha-beta at depth 4 (*the retreat bot*, `ab-retreat:4`) and in Monte Carlo tree search, identical to their progress twins except for the evaluation and the guard. The guard:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:471-488`

```haskell
guardCheck :: B.Position -> Maybe Bool
guardCheck q
  | B.ending q /= Nothing = Just False
  | not (B.goalMaybeReachable q) = Just False
  | otherwise = S.scoresWithin guardCap q

-- | Does the position, reached by a complete move, let the player to move
-- there score at once? A capped check counts as "no" (Q8).
concedes :: B.Position -> Bool
concedes q = guardCheck q == Just True

-- | The no-concede filter: the moves whose game is still on and that do not
-- concede, in order, or every move when none survives (Q4). Lazy: taking
-- @k@ moves walks only as far as the @k@-th safe one.
safeFilter :: [(Move, B.Position)] -> [(Move, B.Position)]
safeFilter ms = case [x | x@(_, q) <- ms, isNothing (B.ending q), not (concedes q)] of
  [] -> ms
  safe -> safe
```

1. `guardCheck q` judges a position `q` reached by our move, the opponent to move: `Just True` (it can score), `Just False` (it cannot) or `Nothing` (out of budget).
2. An ended game cannot concede; if the flood fill proves no goal reachable, the answer is `Just False` at once.
3. Otherwise `S.scoresWithin guardCap q` generates the opponent's moves until one scores, with at most `guardCap` (20 000) expanded positions.
4. `concedes q` is true only for a definite `Just True`, so a capped check counts as "no".
5. `safeFilter` keeps the moves whose game goes on and that do not concede, or all moves if none is left. The pattern `x@(_, q)` names the pair `x` and its position `q` ([Appendix B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).

The matches had 20 games on 10 × 8, colours alternating, each game starting from four seeded random passes so that games differ ([section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)).

**The result.** The wins of the retreat bots:

| Match | Retreat bot won |
|---|---|
| retreat, alpha-beta depth 4, against progress at depth 4 (level 2) | 15 of 20 |
| retreat, alpha-beta depth 4, against progress at depth 2 (level 1) | 14 of 20 |
| retreat, alpha-beta depth 4, against the Monte Carlo bot | 14 of 20 |
| retreat, alpha-beta depth 4, against the trap-aware search | 8 of 20 |
| retreat in Monte Carlo tree search (5000 iterations) against its progress twin | 8 of 20 |

In the tactical suite the retreat bot played the safe move in 42 of 44 cases, its progress twin in 2. Of 36 526 guard checks on the root moves of the four specification matches that needed full generation (a sample of the checks the search makes), none hit the cap.

The hypothesis won, for alpha-beta. But *why*? The project ran an **ablation**, removing one ingredient at a time ([chapter 9](09-where-does-the-bot-lose.md#92-interventions-and-ablations) teaches ablation as a tool of causal analysis), with temporary bots that are not in the repository, 20 games each against level 2:

| Bot | Won against level 2 | Tactical cases solved |
|---|---|---|
| progress with the guard | 12 of 20 | 40 of 44 |
| retreat without the guard | 5 of 20 | 14 of 44 |
| retreat with the guard (the retreat bot) | 15 of 20 | 42 of 44 |

and retreat with the guard beat progress with the guard 14 of 20.

**What it means.** The guard alone takes progress from 2 to 40 solved cases; the sign flip without the guard reaches 14. The guard carries most of the tactical gain. In games, retreat without the guard is *weaker* than plain progress (5 of 20), yet with the guard it beats progress with the guard (15 against 12 of 20 against level 2, and 14 of 20 head to head). The ingredients interact: retreat is a good plan only for a player who cannot be shot at. The same explains the Monte Carlo result: Monte Carlo tree search judges moves by thousands of quick random games, *playouts* ([chapter 1](01-games-as-search.md#19-monte-carlo-tree-search)), and its playouts are not guarded and hand the ball back near its own goal.

On the running example, retreat alone ranks `N SW` 120th of 185 and the safe moves 3rd to 25th, but its two favourite moves park the ball on $(4, 10)$, the middle of its own goal line, in front of the owner's shot. Without the guard, retreat walks into the very danger it means to exploit.

Re-measured, the retreat bot won 26 of 40 against the Monte Carlo bot, and the trap-aware search beat it only 23 of 40. It is **level 3** of the app, with a 2 s bound on the server, after which it plays the move its depth-2 search found.

> [!WARNING]
> **Pitfall: crediting the wrong ingredient.** The retreat bot changed two things at once. Its 15 of 20 looks like a victory for retreating; the ablation shows the guard did most of the work. Measure the parts of a change apart before you explain it. (The ablation's matches are small and their seeds were not recorded: a strong hint, not a proof.)

## 2.4 Phase-aware evaluation

### 2.4.1 Intuition: plans change as the board fills

Chess programs often use a *tapered* evaluation: one set of weights for the opening and one for the endgame (the king hides early and marches late), blended by how much material is left. Paper soccer has a natural clock too: the number of drawn segments only grows. An analysis on 2026-11-29 found that retreat wins through a plan, not a static truth: it fills its own half early, so late in the game the free points, where moves can end, lie in the opponent's half and the opponent runs out of room. But late in the game, keeping the ball home is no longer the point. So: retreat while the board is empty, progress once it has filled.

### 2.4.2 The mathematics: a weight that slides with the phase

Let $\lvert\mathcal{E}\rvert$ be the number of drawn segments ([section 0.3.2](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics) defines $\mathcal{E}$), $T$ a threshold, and $\text{prog}$ the progress, $\pm(\mathrm{length} - 2y_b)$ (two units per row) as before. The phase-aware ball term is

$$
\text{ball}(s) = \frac{100 \cdot \text{prog} \cdot \mathrm{clamp}(\lvert\mathcal{E}\rvert - T, -T, T)}{T},
$$

where $\mathrm{clamp}(v, a, b) = \max(a, \min(b, v))$ keeps $v$ inside $[a, b]$. Three points fix its shape:

- on the empty board, $\lvert\mathcal{E}\rvert = 0$: the clamp gives $-T$, and the term is $-100 \cdot \text{prog}$, pure retreat;
- at $\lvert\mathcal{E}\rvert = T$: the clamp gives 0, and the ball's position does not matter;
- from $\lvert\mathcal{E}\rvert = 2T$ on: the clamp gives $T$, and the term is $+100 \cdot \text{prog}$, pure progress.

In between, the weight per unit of progress, $100 (\lvert\mathcal{E}\rvert - T)/T$, is linear in the number of segments. The project chose $T = 120$, which its specification estimates at about move 35. The bot adds two *escape terms* for the side to move, features 6 and 7 of section 2.2: $-100$ per missing reachable end point under three, and $-300$ when all of them lie in its own half.

**Rounding must go towards zero.** Scores are integers, so the division by $T$ rounds. Rounding *down* breaks the zero-sum property, because $\lfloor -v \rfloor \ne -\lfloor v \rfloor$ when $v$ is not an integer; rounding *towards zero* (dropping the fraction, $\mathrm{trunc}$) satisfies $\mathrm{trunc}(-v) = -\mathrm{trunc}(v)$, and $\text{prog}$ flips sign between the players.

After the safe move `SE S S E NE E NW` there are 155 drawn segments and the ball is at $(5, 6)$, so for the bot $\text{prog} = 10 - 2 \cdot 6 = -2$, one row past the middle (`worked.py` example 2.3):

- clamp(155 - 120, -120, 120) = 35;
- exact value: 100 x (-2) x 35 / 120 = -58.33;
- rounded towards zero: -58 for the bot, 58 for the owner, which sum to 0;
- rounded down instead: -59 and 58, sum -1, no longer zero-sum.

In the running example itself $\text{prog} = 0$ and the escape terms are 0, so the phase-aware score is 0.

### 2.4.3 Case study: the battle test of 2026-11-30

**The question.** The analysis of 2026-11-29 (its harness and seeds are not in the repository) found:

- against a bot with the guard and *no evaluation* (every open position scores 0: *the guard-only bot*, `ab-guard`), retreat won 64 of 100 and progress 27 of 60, over depths 2, 3 and 4, with the same picture at each depth;
- in the guard-only bot's self-play nothing predicted the result before about move 20, while from about move 30 the split of free points between the halves did (by a measure [chapter 4](04-supervised-learning.md#472-the-mathematics-reliability-tables-the-roc-curve-and-the-auc) defines, the AUC, on which 0.5 means no better than chance and 1 a perfect separation: 0.83 at moves 30–40, 0.96 at 40–50);
- retreat lost almost every game under 30 moves (2–18 against the trap-aware evaluation with the guard) through own goals, getting stuck and traps near its goal, and won almost every game of 45 moves or more (27–4);
- the number of reachable end points, alone as an evaluation, won 41 of 60 against the guard-only bot, the best single feature.

Two candidate fixes followed: **A**, the phase-aware evaluation (*the phase-aware alpha-beta bot*, `ab-phase:4`), and **B**, retreat plus a filter against *stuck traps*, moves after which the opponent has a reply that leaves every move of ours losing at once (`ab-retreat-safe`). Was either stronger than the retreat bot?

**The method.** The *battle test*: a panel of four opponents (the retreat bot, the Monte Carlo bot, the trap-aware alpha-beta bot, the trap-aware search), a screening round to choose each candidate's best variant, and a decision round. The **acceptance rule was written before any game** ([chapter 3](03-measuring-strength.md#37-decision-rules-committed-before-the-results) explains why this matters). A candidate is accepted when:

- it beats the retreat bot in more than 55 of 100 games;
- against the trap-aware search and the Monte Carlo bot it does at least as well as the retreat bot did, within the noise (about ±10 points at 100 games; [chapter 3](03-measuring-strength.md#31-win-rates-and-their-noise) explains the noise);
- its time per move averages at most 0.5 s.

The phase term in code:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:906-910`

```haskell
phaseBall :: Int -> Int -> Int -> Int
phaseBall t s prog = (100 * prog * k) `quot` t'
  where
    t' = max 1 t
    k = max (negate t') (min t' (s - t'))
```

1. `phaseBall t s prog`: `t` the threshold, `s` the drawn segments, `prog` the progress.
2. ``(100 * prog * k) `quot` t'`` divides rounding towards zero; `div` ([Appendix B.5](appendix-b-reading-haskell.md#b5-applying-functions-operators-and-precedence)) would round down.
3. `t'` guards against a threshold of 0; `k` clamps `s - t'` to $[-t', t']$.

`phaseAware` (the lines after it) adds the escape terms for the side to move and negates them for the other player, the zero-sum construction of section 2.1.2.

**The result.** Screening (wins; 40 games against the retreat bot, 20 against each other opponent):

| Candidate | vs retreat bot (40) | vs Monte Carlo (20) | vs trap-aware alpha-beta (20) | vs trap-aware search (20) |
|---|---|---|---|---|
| A, $T = 120$ with the escape terms | 34 | 14 | 13 | 11 |
| A, $T = 100$, no escape terms | 32 | 15 | 4 | 7 |
| B, filter at the root only | 22 | 17 | 14 | 9 |
| B, filter within 3 rows of the own goal | 22 | 17 | 14 | 8 |
| the retreat bot itself, same seeds | — | 14 | 10 | 8 |

The decision round extended the series of the best variant of each candidate. Totals, including the screening games:

| Candidate | vs retreat bot | vs trap-aware search | vs Monte Carlo | Verdict |
|---|---|---|---|---|
| A, the phase-aware alpha-beta bot | **85 of 100** | 33 of 60 (retreat bot: 25 of 60) | 29 of 40 (retreat bot: 26 of 40) | **accepted** |
| B, root filter | 54 of 100 | 29 of 60 | 30 of 40 | **rejected** |

The phase-aware alpha-beta bot averaged about 0.3 s per move, under the bar (its slowest move took 19 s).

**What it means.** A passes every part of the rule: 85 of 100 is far above 55, and it is no worse than the retreat bot against the two opponents the rule names. The variant at $T = 100$ without the escape terms shows that the phase idea alone mostly exploits the retreat bot (32 of 40) while losing to the trap-aware alpha-beta bot (4 of 20): the escape terms are what make A strong, which echoes the ablation of section 2.3. B fails the first condition: "more than 55" means at least 56, and B won 54. That looks harsh, but it is the point of a rule fixed in advance: the project could not move the bar after seeing a near miss. B's filter fixes something real but rare (its root filter removed a stuck trap in 1–7% of the root moves that needed a full check).

Neither candidate is a final answer. The phase-aware alpha-beta bot still lost short games: against the trap-aware search it won 1 of its 15 games under 30 moves, and 21 of 24 of 45 moves or more.

> [!WARNING]
> **Pitfall: the seeds that chose also judged.** The decision totals include the screening games, which were used to choose the variant. History notes of the project mark such results as optimistic. On the seeds that did not screen, A beat the retreat bot 51 of 60, still far above the bar. When you select among variants on some games, judge the winner on others ([chapter 4](04-supervised-learning.md#45-training-validation-and-test-sets) makes this the rule of separate training, validation and test sets).

## 2.5 Goal access: sealed goals and maximum flow

### 2.5.1 Intuition: roads that only close

Think of the board as a road map: the grid points are towns, and every undrawn segment the rules allow is a road. Each pass drives along a road and closes it for good; nobody ever opens one. From the ball's town, can you still reach the goal at all? If not, **the goal is sealed**, and since roads only close, it stays sealed: nobody can score there again, own goals included. A player whose own goal is sealed can lose only by getting stuck. A finer question: by how many routes that share no road? One or two means a *bottleneck*, a narrow passage that a few segments could close; three or more means *wide* open. Counting such routes is a classic graph problem, solved by *maximum flow*.

### 2.5.2 The mathematics: reachability, edge-disjoint paths and max flow

**The graph.** For a position $s$, let $\Gamma(s) = (\mathcal{V}, \mathcal{O}(s))$ be the undirected graph whose nodes $\mathcal{V}$ are the field points and the goal points, and whose edges $\mathcal{O}(s)$ (the *open* segments) are the segments that are not yet drawn and that the geometry allows: not along a side, and into a goal only from that goal's line ([section 0.2.2](00-preface-and-the-game.md#022-the-rules-precisely)). Goal points are *sinks*: a path may end in one but not pass through it. The ball's future is one walk in $\Gamma(s)$ that never reuses an edge (a *trail*).

**Sealed goals stay sealed.** Moves only draw segments, so for any later position $s'$, $\mathcal{O}(s') \subseteq \mathcal{O}(s)$. The later ball got where it is along edges of $\Gamma(s)$, and any path in $\Gamma(s')$ is a path in $\Gamma(s)$. So if the later ball could reach goal $g$ in $\Gamma(s')$, the current ball could reach it in $\Gamma(s)$ by following the ball's route and then that path. Contrapositive: if $g$ is unreachable in $\Gamma(s)$, it stays unreachable. **Sealed is permanent.**

**The distance** $\delta_g(s)$ is the length in passes of a shortest path from the ball to goal $g$ ($\infty$ if sealed), found by breadth-first search.

**Edge-disjoint paths.** Paths are *edge-disjoint* when no two of them use the same edge (they may share points). Let $\kappa_g(s)$ be the largest number of edge-disjoint paths from the ball to goal $g$. The project calls the goal *sealed* when $\kappa_g = 0$, a *bottleneck* when $1 \le \kappa_g \le 2$, and *wide* when $\kappa_g \ge 3$.

A path through a point uses two of its edges, so a point with $q$ open edges is passed through by at most $\lfloor q/2 \rfloor$ edge-disjoint paths (the ball's point and the goal points, where paths start or end, are the exceptions), and a dead end with one open edge on none: exactly how often a ball could pass through it. The project calls this a point's *passability*.

**Cuts and Menger's theorem.** An *edge cut* is a set $C$ of edges whose removal leaves no path from the ball to $g$; with the ball where it is, removing a cut would seal the goal. Each of $\kappa$ edge-disjoint paths must lose an edge to $C$, and these edges are different because the paths share none, so $\lvert C \rvert \ge \kappa$ for every cut. **Menger's theorem** (1927) says that the largest number of edge-disjoint paths *equals* the size of the smallest cut. So a set of $\kappa$ paths together with a cut of size $\kappa$ proves both optimal, and $\kappa_g$ is the smallest number of open segments whose removal, with the ball where it is, would seal the goal. (Players can only draw segments by moving the ball, which moves the source too, so this is a measure of narrowness, not an exact count of moves.) The algorithm below always ends with such a pair, which proves the theorem.

**Maximum flow by augmenting paths.** Let every edge carry one unit of *flow* in either direction, from the ball (the *source*) to the goal (the *sink*):

1. Start with no flow.
2. Find, by breadth-first search, an *augmenting path* from source to sink in the *residual graph*, where an edge $`\{u, v\}`$ can be crossed from $u$ to $v$ if it carries no flow, or if it carries flow from $v$ to $u$ (crossing it *cancels* that flow).
3. If there is none, stop. Otherwise push one unit along it and go to step 2.

Each round adds one unit of flow, and the flow can never exceed the number of open edges at the source, so the loop stops. At the end the flow splits into edge-disjoint paths, and the edges leaving the points the last search reached form a cut of the same size (the proof is in any algorithms text, for example Cormen and others, *Introduction to Algorithms*, chapter on maximum flow). This is the *Ford–Fulkerson method*; using breadth-first search, so each augmenting path is a shortest one, is the *Edmonds–Karp* variant, which the project uses.

```mermaid
graph LR
  s((s: ball)) --- a((a))
  s --- c((c))
  a --- b((b))
  c --- b
  a --- d((d))
  b --- t((t: goal))
  d --- t
```

*Figure 2.2.* A small graph: the source $s$ (the ball), the sink $t$ (all goal points merged into one), four other points and seven open edges.

**A worked example.** Figure 2.2 has three shortest paths, each of 3 edges: $`s`$-$`a`$-$`b`$-$`t`$, $`s`$-$`a`$-$`d`$-$`t`$ and $`s`$-$`c`$-$`b`$-$`t`$. Suppose the first search finds $`s`$-$`a`$-$`b`$-$`t`$ (`worked.py` example 2.4):

- first augmenting path: s-a-b-t;
- the second search goes $s \to c \to b$; edge $`b`$-$`t`$ is used, but $`a`$-$`b`$ carries flow from $a$ to $b$, so it crosses back from $b$ to $a$, cancelling it, and continues to $d$ and $t$: second augmenting path: s-c-b-a-d-t;
- the flow now runs along $`s`$-$`a`$-$`d`$-$`t`$ and $`s`$-$`c`$-$`b`$-$`t`$: $\kappa = 2$;
- a third search cannot leave $s$, and the cut {s-a, s-c}: 2 edges, proves the maximum.

Without cancelling, the algorithm would have stopped at $\kappa = 1$: the first path blocks both other shortest paths. The residual graph lets a greedy choice be undone.

**The empty board and the running example.** On the empty board each goal is 6 passes away and $\kappa = 7$: the cut is the 7 segments into the goal, 2 + 3 + 2 = 7 from the posts and the middle, and the project's code finds 7 edge-disjoint paths, so the cut is a smallest one (`worked.py` example 2.5). In the running example, for the bot, the goal it attacks (the top one) is **sealed**, while its own goal is open with $\kappa = 7$ and $\delta = 6$. The bot can no longer score; it can win only by leaving the owner stuck, and can lose both ways. This is the most important fact about the running example, and none of the evaluations so far could see it.

**On bitboards.** The project computes this on *bitboards* ([chapter 1](01-games-as-search.md#15-bitboards)): the 10 × 8 board's points fit in 128 bits, and one breadth-first layer is eight shifts of the frontier, one per direction, each masked by the open edges in that direction:

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:611-626`

```haskell
goalDistance :: Position -> Goal -> Maybe Int
goalDistance p g
  | pEnding p /= Nothing = Nothing
  | otherwise = go 1 start start
  where
    t = pTables p
    cols = tCols t
    es = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    target = goalBB t g
    start = setBB emptyBB (pBall p)
    go !k visited frontier =
      let next = minusBB (stepArcs cols es es (minusBB frontier goals)) visited
       in if not (nullBB (andBB next target))
            then Just k
            else if nullBB next then Nothing else go (k + 1) (orBB visited next) next
```

1. `goalDistance p g` returns `Just` the distance, or `Nothing` when goal `g` is sealed or the game is over.
2. `es`: the open edges as four 128-bit sets, one per forward direction (each segment is stored once, at one of its ends, so four of the eight directions suffice); `target`: the points of goal `g`; `start`: the ball.
3. `go k visited frontier` is the breadth-first loop; `!` makes `k` strict ([Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)).
4. `next`: the points one open edge from the frontier (`stepArcs`, given the open edges twice, for each direction of travel), goal points removed from the frontier first (they are sinks), visited points removed (`minusBB` is set difference).
5. If `next` meets the target the distance is `k`; if it is empty the goal is sealed; otherwise the next layer.

`goalAccess cap p g` runs at most `cap` augmenting-path searches on the same bitboards and returns $\min(\kappa_g, \text{cap})$ with $\delta_g$, which the first search gives for free.

**The goal-access evaluation** turns these quantities into tiers, tried in order, from the view of a player $P$:

```mermaid
flowchart TD
  A{"game over?"} -- yes --> W["±1 000 000"]
  A -- no --> B{"which goals are sealed?"}
  B -- "own sealed, attacked open" --> S1["+S"]
  B -- "attacked sealed, own open" --> S2["−S"]
  B -- "both sealed" --> S3["−S/2 if P is to move, +S/2 otherwise"]
  B -- neither --> C{"bottleneck?"}
  C -- "own κ ≤ 2, attacked κ ≥ 3" --> G1["+G"]
  C -- "attacked κ ≤ 2, own κ ≥ 3" --> G2["−G"]
  C -- otherwise --> O["−100 × |δ(own goal) − target|"]
```

*Figure 2.3.* The tiers of the goal-access evaluation, first match wins. The defaults are $`S = 20\,000`$, $`G = 2\,000`$ and a target of 2 passes; $\kappa$ is capped at 3.

Figure 2.3 reads as a plan: a sealed goal nearly decides the game, so it scores $\pm S$, just below a win; with both sealed the side to move can only be stuck; a bottleneck at one goal while the other is wide scores $\pm G$; otherwise, in the opening, keep the ball **two passes** from the own goal, a modified retreat. The code is `accessScore` in `src/PaperSoccer/Bot.hs`, a `case` on the pair (own goal sealed?, attacked goal sealed?) with guards for the bottleneck tiers. The sealed and bottleneck tiers are zero-sum, since swapping the players swaps "own" and "attacked"; the opening tier is not, as it reads only one's own goal.

**On the running example** it gives the bot $`-S = -20\,000`$. Of its 185 moves, 51 lose at once (49 getting stuck, 2 own goals) and score $`-1\,000\,000`$; the other 134, the 15 safe ones and `N SW` among them, all score exactly $`-20\,000`$. The evaluation sees the trouble but cannot rank the moves; that is left to the search and the trap filter.

> [!NOTE]
> **The parity of fresh points (a draft, not built at the book pin).** With both goals sealed, call the field points the ball can still reach along open segments its *region*, and a point of the region *fresh* if no segment touches it and it is not on a side. Every completed move uses up exactly one fresh point: its passes land on occupied points until the last, which lands on a free point, and a segment touches only its two ends, so the only point that changes from untouched to touched is the move's end point, which was fresh. (A move can also cut fresh points off from the region without touching them; hence "if play uses them all".) So with $\phi$ of them the side to move makes the last move when $\phi$ is odd, if play uses them all. A draft specification (`.ai/specs/2026-12-09-sealed-goal-scores.md`) found "odd $\phi$ wins" right in 30 of 30 solved positions, and the same rule with the number of undrawn segments in place of $\phi$ right in 20 of the 30. It is exact only for $\phi \le 1$ (Exercise 2.4). The tier of Figure 2.3 for both goals sealed, $-S/2$ for the side to move, is a provisional value that this draft would replace.

### 2.5.3 Case study: candidate C and the goal-access search

**The question.** The owner's idea (2026-11-29): reachability of the goals, sealed goals scored very high and very low, and bottlenecks. An analysis of games already played (a harness not in the repository) found that one goal got sealed in 61 of 100 guard-only self-play games and 40 of 60 games of a set with the retreat bot, and that the side whose own goal was sealed won 58 of the 61 and 38 of the 40. Positions with only the own goal sealed were won by the side to move 97% and 95% of the time; with only the attacked goal sealed, 3% and 5%. The retreat bot won 30 of the 32 games in which its goal was sealed first, and lost 17 of the 20 in which none was: it wins by sealing its own goal, blindly. With neither goal sealed (60 or more segments), an own bottleneck against a wide attacked goal won 71–72% for the side to move, the reverse 29–34%. Would an evaluation that aims for this (*candidate C*, the goal-access alpha-beta bot, `ab-access:4`, alpha-beta at depth 4 with the guard) be stronger?

**The method.** First the primitives, each with a target and a test:

- **Correctness.** The bitboard functions were tested against a *reference* written from scratch on the readable engine's segment set (a map-based graph, a plain breadth-first search, a depth-first Ford–Fulkerson), on 300 random openings and game ends and every position of 12 bot games. [Chapter 0](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules)'s habit again: keep a slow, obviously correct version.
- **Cost.** A map-based prototype was far too slow (4 games did not finish in 20 minutes). The bitboard versions, measured with `bot-tune access --seeds 3` on one core over 648 positions:

| Function | Time per call | Target |
|---|---|---|
| sealed? (`goalSealed`) | 0.5 µs | under 5 µs |
| $\kappa$, capped at 3 (`goalPaths 3`) | 3.3 µs | under 20 µs |
| distance (`goalDistance`) | 0.5 µs | |
| $\kappa$ and distance together (`goalAccess 3`) | 4.0 µs | |
| the whole goal-access evaluation, from scratch | 7.7 µs | |

Then the battle test with the same rule, plus a *mechanism check*: is C's own goal sealed first more often than the opponent's, and do its short-game losses halve?

**The result.** Wins of candidate C:

| Opponent | C won | The retreat bot, for comparison |
|---|---|---|
| the retreat bot | **48 of 60** | |
| the Monte Carlo bot | 30 of 40 | 26 of 40 |
| the trap-aware alpha-beta bot | 21 of 40 | 20 of 40 |
| the trap-aware search | 16 of 40 | 17 of 40 |
| the phase-aware alpha-beta bot (A) | 13 of 40 | |
| retreat with the stuck-trap filter (B) | 30 of 40 | |

C was accepted: 48 of 60 is 80%, well above the rule's 55%, though measured over 60 games instead of 100. (Acceptance means joining the catalogue; C did not have to beat A, which won 27 of their 40 games.) The mechanism held halfway: its own goal was sealed first far more often (against the retreat bot, C's goal was sealed first in 29 games and the opponent's in 5; C won 27 of those 29), but its losses under 30 moves did not halve (13 against the trap-aware alpha-beta bot, as many as the retreat bot's).

A *sensitivity test* tried $`S \in \{10\,000, 20\,000\}`$, $`G \in \{1\,000, 2\,000, 4\,000\}`$ and target 2 or 3, 40 games each against the retreat bot: every variant won 32 of 40, and at each target every $S$ and $G$ played *the same games*, move for move. Section 2.1.2 explains why. Within a tier all positions score the same, so what matters is the order of the tiers: $`S > S/2 > G > 0 \ge \text{opening} > -G > -S/2 > -S`$. Every $S$ and $G$ tried keeps the outer links (the smallest $S/2$, 5 000, is above the largest $G$, 4 000). The opening term, $-100 \cdot \lvert\delta - \text{target}\rvert$, stays above $-G$ only while the distance to the own goal is under about 12 passes at the smallest $G$; the project notes it is at most a few hundred in practice, and in these games it was, since they were identical. Same order, same choices; but this is an observation about these games, not a guarantee.

**From candidate to the goal-access search.** C was weak in short games, where the trap-aware search was strong, so the goal-access evaluation went to the leaves of that search, with its root trap filter (which drops root moves that let the opponent score or leave us stuck, [chapter 1](01-games-as-search.md#18-threats-beyond-the-horizon-the-threat-check-and-the-root-trap-filter)): *the goal-access search* (`search-access`). In the round-robin tournament of 2026-11-30 (every bot against every other, 1410 games) it came first, at +243 Elo above the guard-only bot ([chapter 3](03-measuring-strength.md#333-case-study-the-tournament-of-2026-11-30) explains this number); it is **level 4** of the app. The tournament's wins by game length show what each kind of knowledge is good for:

| Bot | Games under 30 moves | 30–44 moves | 45 moves or more |
|---|---|---|---|
| the goal-access search | 20/45 | 43/88 | 259/337 |
| the phase-aware alpha-beta bot | 4/56 | 74/89 | 198/325 |
| candidate C | 1/81 | 11/94 | 230/295 |
| the trap-aware search | 111/111 | 39/44 | 68/315 |
| the trap-aware alpha-beta bot | 78/82 | 32/48 | 104/340 |
| the guard-only bot | 24/101 | 7/49 | 107/320 |

**What it means.** The trap-aware search won every short game; the goal-access and phase evaluations won the long ones, where the board's structure decides. Under the trap-aware search's machinery, candidate C's evaluation went from 1 of 81 short games to 20 of 45, and kept its long-game strength. Knowledge and search did different jobs; the best bot combined them ([chapter 9](09-where-does-the-bot-lose.md#96-knowledge-versus-search) measures the trade-off).

> [!WARNING]
> **Pitfall: correlation is not causation.** "The side whose own goal is sealed wins" (58 of 61 games) was measured in bots that did not *aim* for sealed goals; opponents of a bot that does may respond. The specification said so in advance: the battle test, not the analysis, decides. Indeed the mechanism held but did not deliver everything hoped for.

## 2.6 Fitting the weights to game results

### 2.6.1 Intuition: tune the recipe by what happened

The ten weights of section 2.2 were first picked by hand. Are they right? There is a source of truth the hand did not use: games, and how they ended. A good evaluation should score high the positions whose side to move went on to win. So we play many games, keep every position where a move starts with the side to move's result, and adjust the weights until the scores *predict* those results as well as possible, like a cook adjusting a recipe by which meals the guests finished. Two questions make this precise: how does a score such as −475 become a prediction, and how do we measure and reduce the error? The project's answers follow a method named after the chess program Texel, whose author published it.

### 2.6.2 The mathematics: a logistic of the score, squared error, coordinate descent

**The data.** $m$ positions with feature vectors $\mathbf{x}_i$ and results $r_i$: 1 if the side to move in position $i$ went on to win, 0 if it lost. ([Chapter 4](04-supervised-learning.md#412-the-mathematics-examples-a-model-family-and-a-loss) calls $r_i$ the *label* $y$; here $y$ is a row of the board.)

**From a score to a probability.** The score $f = \mathbf{w}^\top\mathbf{x}$ can be any integer; a probability must lie between 0 and 1. The project uses the *logistic* function with a scale $`K > 0`$:

$$
p(f) = \frac{1}{1 + 10^{-f/K}}.
$$

It is increasing in $f$, from 0 at $-\infty$ to 1 at $+\infty$; a score of 0 means a coin flip, $p(0) = 1/2$; and it agrees with zero-sum scores. Writing $1 - p(f)$ over the common denominator, then dividing top and bottom by $10^{-f/K}$ (using $1/10^{-f/K} = 10^{f/K}$), gives

$$
1 - p(f) = \frac{(1 + 10^{-f/K}) - 1}{1 + 10^{-f/K}} = \frac{10^{-f/K}}{1 + 10^{-f/K}} = \frac{1}{10^{f/K} + 1} = p(-f),
$$

so the two players' predicted chances add up to 1.

**The scale $K$ converts points into odds.** The *odds* of probability $p$ are $p/(1 - p)$. Here $p(f)/(1 - p(f)) = p(f)/p(-f) = (1 + 10^{f/K})/(1 + 10^{-f/K}) = 10^{f/K}$, multiplying top and bottom by $10^{f/K}$. So every $K$ points multiply the odds by 10, and one more unit of feature $j$ multiplies them by $10^{w_j/K}$.

**The error.** How good are the predictions $p_i = p(\mathbf{w}^\top \mathbf{x}_i)$? The project uses the mean *squared error*:

$$
Q(\mathbf{w}) = \frac{1}{m} \sum_{i=1}^{m} \bigl(r_i - p_i\bigr)^2.
$$

A perfect predictor has $Q = 0$. Predicting $p = 1/2$ everywhere gives $(1 - \tfrac12)^2 = (0 - \tfrac12)^2 = \tfrac14$ per position, so $Q = 0.25$ exactly, whatever the results: the baseline to beat. ([Chapter 4](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient) explains why machine learning usually prefers the log-loss for probabilities, and fits such models by gradient descent.)

**The scale and the weights are tied.** Multiplying every weight and $K$ by the same $`c > 0`$ leaves $f/K$, every prediction and $Q$ unchanged, so the data cannot tell them apart. The project therefore fixes $K$ first: it tries 100, 200, …, 1000, then 1500, 2000, …, 60 000, and keeps the value at which the *hand-picked* weights have the smallest error. Then it fits the weights with $K$ fixed, which keeps them in whole points on the hand-picked scale. (To the search the scale does not matter anyway, section 2.1.2.)

**Coordinate descent.** The weights are integers and $Q$ is cheap, so the project changes one weight (one coordinate) at a time:

1. Set the step to 16.
2. For each weight $j = 1, \dots, 10$ in turn, try $w_j + \text{step}$, then $w_j - \text{step}$, and keep the first that lowers $Q$; a kept change is used at once for the next weights.
3. If anything changed in the pass, repeat it with the same step; otherwise halve the step.
4. Stop when the step falls below 1.

$Q$ never increases. When the procedure stops, no single weight can move by 1 and lower $Q$: a *local minimum along the coordinates*, which need not be the best set of weights, since changing two weights together might still help. Nothing in the procedure bounds the weights: if ever larger weights kept fitting the data a little better, it would keep stepping outwards (the 4-game fit of section 2.6.3 shows weights in the thousands). On the project's data it stopped. Each pass costs about twenty evaluations of $Q$ over the whole data set.

**A worked example.** Take two positions of the running example's game: the running example itself, where the bot was to move and lost ($r_1 = 0$), and the position after `N SW`, where the owner was to move and won ($r_2 = 1$). With $K = 6000$, the project's scale (`worked.py` example 2.8):

- running example, the bot to move: p = 0.4546, from $p(-475) = 1/(1 + 10^{475/6000}) = 1/(1 + 1.2000)$;
- after N SW, the owner to move: p = 0.6832, from $p(2003)$;
- tempo alone: p = 0.4096, the prediction for the side to move when every other feature is 0, from $p(-953)$;
- one more row of the best end point: odds times 10^(393/6000) = 1.163.

The error of each weight vector on the two positions (`worked.py` example 2.9):

- a constant prediction of 0.5: error 0.2500;
- hand-picked weights: scores 424 and 556, error 0.2460, since $p(424) = 0.5406$ is on the wrong side for $r_1 = 0$;
- fitted weights: scores -475 and 2003, error 0.1535: $\tfrac12\bigl((0 - 0.4546)^2 + (1 - 0.6832)^2\bigr)$.

Now one pass of coordinate descent from the hand-picked weights at step 16, on these two positions only (`worked.py` example 2.10):

- start: error 0.24596;
- weights moved: centre -16, mobility -16, best end +16, average end +16, own-goal density +16, their-goal density -16, tempo -16;
- after one pass: error 0.21886.

Progress, few ends and all own half did not move: their features are 0 in both positions. The other seven moved; after the pass the scores are first still 424, second 556 to 1260 (`worked.py` example 2.10), so the gain came from raising the second, and the error fell fast. But weights that fit two positions mean nothing for a third: with 10 weights, the data must be far larger than 10 positions. [Chapter 4](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation) calls this *overfitting* and detects it with held-out data.

Here is the project's code for the error and the fit:

Excerpt: `src/PaperSoccer/Ladder.hs@84a9a61:476-502`

```haskell
texelError :: Double -> Weights -> [([Int], Double)] -> Double
texelError k w xs = sum [(r - predict f) ^ (2 :: Int) | (f, r) <- xs] / fromIntegral (max 1 (length xs))
  where
    ws = map fromIntegral (weightList w)
    predict f = 1 / (1 + 10 ** (negate (sum (zipWith (*) ws (map fromIntegral f))) / k))

-- | Texel-style fitting: coordinate descent on the weights, one weight at a
-- time up or down by a step that halves when no move improves, until the
-- step is below 1. Returns the weights and their error. The tempo weight
-- (the last) is a constant offset and is fitted like the others.
fitWeights :: Double -> Weights -> [([Int], Double)] -> (Weights, Double)
fitWeights k w0 xs = go (16 :: Int) w0 (err w0)
  where
    err w = texelError k w xs
    go stepSize w e
      | stepSize < 1 = (w, e)
      | otherwise =
          let (w', e', improved) = foldl tryOne (w, e, False) [0 .. length (weightList w) - 1]
           in if improved then go stepSize w' e' else go (stepSize `div` 2) w' e'
      where
        tryOne (cur, ce, imp) i =
          let candidates = [bump i d cur | d <- [stepSize, negate stepSize]]
              scored = [(c, err c) | Just c <- candidates]
           in case [(c, ec) | (c, ec) <- scored, ec < ce] of
                ((c, ec) : _) -> (c, ec, True)
                [] -> (cur, ce, imp)
    bump i d w = fromWeightList [if j == i then v + d else v | (j, v) <- zip [0 ..] (weightList w)]
```

1. `texelError k w xs` is $Q(\mathbf{w})$ with scale `k` ($K$); `xs` holds pairs of a feature list `f` and a result `r`.
2. It sums ``(r - predict f) ^ (2 :: Int)`` and divides by the number of positions. `^` is a whole power, `**` a floating-point one; `(2 :: Int)` fixes the type of the 2.
3. `predict f` is the logistic of the dot product.
4. `fitWeights` starts `go` with step 16. `go` stops below step 1; otherwise it makes one pass, `foldl tryOne … [0 .. 9]` over the weight indices ([Appendix B.7](appendix-b-reading-haskell.md#b7-lists-comprehensions-and-the-standard-functions); `foldl` is `foldl'` without the strictness), and repeats it or halves the step (`` `div` 2``).
5. `tryOne` tries `+step` then `-step` on weight `i` and keeps the first that lowers the error. `bump` adds `d` to one weight; `fromWeightList` returns a `Maybe`, and `Just c <- candidates` keeps the successful ones.

### 2.6.3 Case study: the fitted weights of the trap-aware evaluation

**The question.** Do the hand-picked weights of section 2.2 make the evaluation as good a predictor of game results as it can be? And does a better predictor make a stronger bot?

**The method.** The command `cabal run bot-tune -- fit --seeds 240` (in `tune/Main.hs`) played 240 games of the trap-aware search with the hand-picked weights against itself, at 20 000 nodes per move (`search-hand:20000`: a level id followed by its node budget), seeds 1 to 240. Every position where a move started, game still on, became a row: the ten features and the side to move's result. The tool stops a game at 300 moves, and such games, without a winner, gave none. Then it chose $K$ and ran the fit above.

**The result.** 11 956 positions; $K = 6000$; the error fell from 0.2456 (hand-picked) to 0.2415 (fitted). The fitted weights are those of section 2.2.2; in play they won 25 of 40 against the hand-picked ones and solved as many tactical cases (section 2.2.3).

**What it means.** First, the gain is small. Both errors are near the coin's 0.25: 0.0044 and 0.0085 below it (`worked.py` example 2.9). A static score predicts a self-play game's result only a little better than chance, which is no surprise: equal bots play balanced games, and most of a game lies ahead of any position.

Second, the weights tell a story the hand did not expect:

- **Progress drops to almost nothing** (100 to −3) and the **best reachable end point takes over** (40 to 393 a row): where the ball *could* go next matters, where it stands does not. This was one of the hints behind the retreat experiment of section 2.3.
- **Tempo turns strongly negative** (20 to −953): with every other feature 0, the side to move is predicted to win 0.4096 of the time (`worked.py` example 2.8). The project's reading: in a quiet position the side to move often has the harder task.
- **The densities change sign** (+78 in front of one's own goal, −53 in front of the goal attacked). One possible reading, ours and not the project's: a crowded area gives bounces to whoever arrives there, and in front of your own goal that is mostly you, moving away. With correlated features, single weights should not be read too literally.

Third, the project kept the weights *only because they won in play* and solved as many tactical cases. A lower prediction error is not the goal; winning is.

> [!NOTE]
> **Run it yourself.** The fit is deterministic: the same seeds give the same games and weights on any machine. The 240-game run exceeds this book's 10-minute limit, but smaller ones show how the fit depends on the amount of data. After the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine), these took about 5 s, 23 s and 50 s on a 4-core machine. With 4 games the fit "explains" the data well (0.11546) with absurd weights (−6965 and +6822 for the densities): it has memorised four games. With more games the error rises towards 0.25 and the weights settle; the best end point (420, 381, 411, and 393 with 240 games) and the negative tempo are stable from the start.

```console
$ cabal run -v0 bot-tune -- fit --seeds 4
151 positions from 4 games; scale k = 1000
hand-picked error 0.15830, fitted error 0.11546
fitted weights: [-143,35,28,420,39,-348,822,-6965,6822,-3537]
$ cabal run -v0 bot-tune -- fit --seeds 20
900 positions from 20 games; scale k = 3000
hand-picked error 0.23404, fitted error 0.22640
fitted weights: [144,-2,-46,381,-69,122,305,43,-39,-733]
$ cabal run -v0 bot-tune -- fit --seeds 40
1979 positions from 40 games; scale k = 5000
hand-picked error 0.24302, fitted error 0.24015
fitted weights: [57,109,-96,411,-46,51,-47,25,-2,-795]
```

> [!WARNING]
> **Pitfall: weights trusted only because they win.** A lower fitting error is not evidence of a better bot. It is measured on the games the weights were fitted to, so it is optimistic ([chapter 4](04-supervised-learning.md#452-the-mathematics-held-out-estimates-cross-validation-and-leakage): hold data out). The data come from one bot playing itself, so the fit learns what predicts *that bot's* games. And the 40-game series that judged the weights used seeds 1–40, among the 240 fitting seeds, so the project's history marks them as optimistic. Judging by play, and saying how the weights were chosen, was the right answer.

> [!NOTE]
> **How this was produced.** The 240-game fit's numbers are recorded in `docs/engine.md` and above the weights in `src/PaperSoccer/Eval.hs`; its rows are not committed (the command regenerates them). The smaller runs above were made for this book at the pin.

The project later learned a linear model of 15 features, with one weight set for each of four *seal states* (neither goal sealed, the own, the attacked, both), and then a small neural network, from self-play games. [Chapter 4](04-supervised-learning.md#48-a-piecewise-model-one-weight-set-per-seal-state) teaches that model and generalises this fit into logistic regression with the log-loss and gradient descent; [chapter 7](07-representations.md#78-what-helped-what-did-not-and-why-offline-is-not-enough) asks which features were worth having.

## Key takeaways

- An **evaluation function** scores a position without looking ahead; the search uses it at the leaves of its tree. A **linear evaluation** is a weighted sum $\mathbf{w}^\top\mathbf{x}(s)$ of **features**. To the search, only the order of the scores matters, not their size.
- An evaluation is **zero-sum** when $f_P = -f_{\bar P}$. A search that negates scores (negamax) needs it. The project's progress evaluation is not zero-sum (its centre term); retreat, the ten-feature evaluation and the phase evaluation are, the last only because it rounds towards zero.
- The **retreat** evaluation plus the **no-concede guard** beat its progress twin 15 of 20, but the **ablation** showed that the guard carried most of the tactical gain, and retreat without the guard lost. Measure the parts of a change apart.
- The **phase-aware** evaluation slides from retreat to progress as segments accumulate. It passed a rule fixed in advance (85 of 100 against the retreat bot); a rival candidate won 54 of 100, two games short of the bar, and was rejected.
- **Goal access** treats the board as a graph whose edges only disappear: a **sealed** goal stays sealed. The number of **edge-disjoint paths** to a goal equals the smallest cut (**Menger**) and is found by **augmenting paths** in the residual graph (max flow). In the running example the bot's attacked goal is already sealed.
- On the running example the evaluations disagree: progress ranks the losing move first, retreat's favourites park the ball in front of its own goal, goal access scores 134 moves the same, and the fitted ten-feature evaluation ranks 14 of the 15 safe moves at the top.
- The weights were **fitted** to self-play results with a logistic of the score, squared error and coordinate descent: error 0.2456 → 0.2415, barely below the coin's 0.25. They were kept because they **won in play**; [chapter 4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) turns this into logistic regression with held-out data.

## Exercises

### Check yourself

**Exercise 2.1.** Suppose the progress evaluation `evaluate` of [section 2.1.3](#213-case-study-the-first-evaluation-progress), which is not zero-sum, scored the leaves of the negamax search of chapter 1, each leaf for its own side to move. From the view of the player one ply above a leaf, what does the centre term $-8\lvert x - 4 \rvert$ reward? What does this mean for a search whose leaves have the opponent to move?

<details><summary>Answer</summary>

At a leaf, the side to move $Q$ scores $`100\,\text{progress}_Q - 8\lvert x - 4 \rvert`$. Negamax hands the player $P$ one ply above the negation, $`-100\,\text{progress}_Q + 8\lvert x - 4 \rvert = 100\,\text{progress}_P + 8\lvert x - 4 \rvert`$, since $\text{progress}_P = -\text{progress}_Q$. The progress term comes through correctly, but the centre term has flipped: from $P$'s view, a ball far from the middle column is *rewarded*. So wherever the leaves have the opponent to move (at odd depth, seen from the root), the search prefers to leave the ball near a side, the opposite of what the term was written for. This is why section 2.1.2 asks a negamax evaluation to be zero-sum, and why levels 1 and 2, which score every node from the root player's view, do not need the property.

</details>

### Pen and paper

**Exercise 2.2.** The fit of [section 2.6.2](#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent) lowers $Q(\mathbf{w}) = \frac1m \sum_i (r_i - p_i)^2$, with $p_i = p(f_i)$, $f_i = \mathbf{w}^\top \mathbf{x}_i$ and $p(f) = 1/(1 + 10^{-f/K})$.

1. Write $p(f) = \sigma(a f)$ with $\sigma(z) = 1/(1 + e^{-z})$, and find $a$. Using the derivative of the sigmoid ([Appendix A.2](appendix-a-mathematics.md#a2-derivatives-and-the-chain-rule)), show that $`dp/df = a\,p(1 - p)`$, and that it is largest at $f = 0$.
2. Show that $`\partial Q / \partial w_j = -\frac{2a}{m} \sum_i (r_i - p_i)\, p_i (1 - p_i)\, x_{ij}`$.
3. At $K = 6000$, compute the factor $`(r_i - p_i)\,p_i(1 - p_i)`$ for three positions: the two of the worked example of section 2.6.2 (the running example, $f = -475$, lost; after `N SW`, $f = 2003$, won), and an imagined third, scored $f = -6000$, whose side to move nevertheless won. Relative to how wrong its prediction is, which position pulls hardest on the weights, and which least? What weakness of the squared error does this show?

**Exercise 2.3.** Add to the graph of Figure 2.2 a new point $e$ with two edges, $`s`$-$`e`$ and $`e`$-$`d`$. The ball's point $s$ now has three open edges.

1. Find $\kappa$, the largest number of edge-disjoint paths from $s$ to $t$, by augmenting paths with breadth-first search as in [section 2.5.2](#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow), starting with $`s`$-$`a`$-$`b`$-$`t`$. At each round, give the path found.
2. When no augmenting path is left, list the points the last search reaches and the edges that leave them. Check that these edges form a cut of size $\kappa$.
3. Where is the bottleneck: at the ball or at the goal? Would more open edges at $s$ raise $\kappa$? What would sealing this goal take? (Keep in mind the caveat of section 2.5.2 about how segments get drawn.)

**Exercise 2.4.** Both goals are sealed, so the game can only end by a player being stuck. Let $\phi$ be the number of fresh points in the ball's region (section 2.5.2, the note on parity). (a) Show that with $\phi = 0$ the side to move loses. (b) Show that with $\phi = 1$ the side to move wins, assuming it can reach the fresh point. (c) Explain in words how, with $\phi = 2$, a move can change who makes the last move, so that "odd $\phi$ wins" is only a heuristic.

### With the code

**Exercise 2.5.** The tactical suite asks whether a bot plays a proved-safe move in each of 44 positions. `ab:2` is the algorithm of level 1 (`ab2`) played by its counts. Run (after the build described in the box of section 2.2.2; it takes a few seconds)

```bash
cabal run -v0 bot-tune -- tactics test/fixtures/tactics.txt ab:2 ab-retreat:2 ab-guard:2
```

`ab:2` is the progress evaluation at depth 2 without the guard (level 1), `ab-retreat:2` the retreat evaluation with the guard, `ab-guard:2` the guard with no evaluation at all. *Before you run it*, predict from the ablation of [section 2.3.3](#233-case-study-the-retreat-experiment-of-2026-11-28) roughly how many of the 44 cases each bot solves. Then run it: what does the output say about which ingredient of the retreat bot solves the tactical cases?

**Exercise 2.6.** Using the GHCi session of [section 2.2.2](#222-the-mathematics-ten-features-of-the-running-example), take the position after **145** passes of the running example's game (`let p = at 145`): three passes before the running example, with the owner to move. Print `E.features p`, `(E.score E.handWeights p, E.score E.fittedWeights p)` and `[(g, B.goalAccess 3 p g) | g <- [TopGoal, BottomGoal]]` (for each goal, $\kappa$ capped at 3 and the distance; `Nothing` when the goal is sealed). *Before you run it*, predict from section 2.5.2 what goal access will say about the owner's own goal, the top one, given what you know about the running example. Then:

1. convert the fitted score into the owner's predicted chance of winning at $K = 6000$;
2. say what the goal-access evaluation of Figure 2.3 scores for the owner;
3. explain which of the two evaluations shows that the bot's game was already very difficult before its mistake, and why no weighting of the ten features can express it.

## Sources

| Claim | Source |
|---|---|
| The ten features designed from a diagnosis of the early bots' losses (traps); the specification's list | `.ai/specs/2026-11-28-stronger-bot-level.md:7`, `.ai/specs/2026-11-28-stronger-bot-level.md:13`, `.ai/specs/2026-11-28-stronger-bot-level.md:40-46` |
| Depth in complete moves; the public levels and their evaluations | `docs/engine.md:43-53` |
| `evaluate`: 100 a row, 8 a column, ± one million | `src/PaperSoccer/Bot.hs:403-421` |
| Classic alpha-beta: root player's view, guard before the 12-move beam, leaf threat check | `src/PaperSoccer/Bot.hs:526-577`, `docs/engine.md:178` |
| The Monte Carlo bot: 10 best moves per node, progress evaluation | `docs/engine.md:66`, `docs/engine.md:286` |
| Ranks of the 185 moves under each evaluation; 51 lose at once (49 stuck, 2 own goals); 134 tie under goal access | derived: GHCi session of section 2.2.2 at the pin; safe moves from `test/fixtures/tactics.txt:3` |
| −16 and −16 for progress | derived: `worked.py` example 2.1 |
| The ten features, the flood fill, its over-approximation; up to hundreds of thousands of moves | `src/PaperSoccer/Eval.hs:50-74`, `src/PaperSoccer/Eval.hs:122-145`, `src/PaperSoccer/Bitboard.hs:392-442`, `docs/engine.md:101-109`, `docs/engine.md:90` |
| Goal-area masks | `src/PaperSoccer/Bitboard.hs:123-131`, `src/PaperSoccer/Bitboard.hs:444-452` |
| Hand-picked and fitted weights | `src/PaperSoccer/Eval.hs:90-112` |
| Score and `evaluateWith` | `src/PaperSoccer/Eval.hs:147-154` |
| Features, end points and scores of the running example and after two moves | derived: GHCi session of section 2.2.2; `worked.py` examples 2.6 and 2.7 |
| Ordering by the new score about four times slower per node | `docs/engine.md:109` |
| The battle-test panel, with the trap-aware alpha-beta bot | `docs/engine.md:226` |
| Fitted weights in play (25 of 40, 25 of 40, 14 of 20, 0.80 and 0.77 s, 43 of 44); trusted because they win; tempo reading | `docs/engine.md:111-115` |
| Retreat: formula, zero-sum, −1000 to +1000 | `src/PaperSoccer/Bot.hs:425-441`, `docs/engine.md:176` |
| Retreat values −1000, 800, 1000, 0 | derived: `worked.py` example 2.2 |
| The guard: flood fill first, 20 000 cap, capped counts as "no", fallback to all moves | `src/PaperSoccer/Bot.hs:462-488`, `docs/engine.md:177` |
| The hypothesis, the prediction, the leaf-parity risk; the fitted weights as a hint | `.ai/specs/2026-11-28-retreat-evaluation-experiment.md:14-17`, `.ai/specs/2026-11-28-retreat-evaluation-experiment.md:69` |
| Retreat matches, tactical suite, 36 526 root guard checks | `docs/engine.md:180-192` |
| The ablation (not committed, seeds not recorded) | `docs/engine.md:193`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:61-63` |
| Leaf parity; the rejected depth-3 bot | `docs/engine.md:194`, `docs/engine.md:287` |
| Unguarded Monte Carlo playouts | `docs/engine.md:179`, `docs/engine.md:195` |
| Promotion to level 3: 26 of 40, 23 of 40, 2 s, depth-2 fallback | `docs/engine.md:201-210`, `docs/engine.md:51` |
| The analysis of 2026-11-29 (not in the repository) | `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md:9`, `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md:18-23`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:72-86` |
| Phase formula, $T = 120$, escape terms, rounding towards zero | `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md:36-38`, `docs/engine.md:219`, `src/PaperSoccer/Bot.hs:896-933` |
| Phase term after the safe move (155 segments) | derived: `worked.py` example 2.3; `B.segmentCount` in the GHCi session |
| The acceptance rule | `.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md:53-56` |
| Battle test: tables, verdicts, times, 1–7%, short and long games | `docs/engine.md:226-251` |
| Decision totals include screening; 51 of 60 on other seeds | `.ai/specs/research/2026-11-30-bot-tournament/history.md:106-110` |
| Goal-access graph, sealed for good, $\kappa$, passability, bottleneck, wide | `.ai/specs/2026-11-29-goal-access-bot.md:9`, `.ai/specs/2026-11-29-goal-access-bot.md:40-53`, `docs/engine.md:313` |
| Bitboard breadth-first search and max flow; the first path is a shortest one | `docs/engine.md:319-321`, `src/PaperSoccer/Bitboard.hs:606-663` |
| Empty board: distance 6, $\kappa = 7$ | derived: `worked.py` example 2.5, from `docs/engine.md:322` |
| Running example: top goal sealed, bottom $\kappa = 7$ and distance 6, score −20 000 | derived: GHCi session (`B.goalAccess`, `Bot.accessEval`) |
| The max-flow example of Figure 2.2 | derived: `worked.py` example 2.4 |
| Correctness against the reference | `docs/engine.md:323-327` |
| Cost table; the slow prototype | `docs/engine.md:328-336`, `.ai/specs/2026-11-29-goal-access-bot.md:112` |
| Tiers and defaults; the opening tier is not zero-sum | `docs/engine.md:342-349`, `src/PaperSoccer/Bot.hs:997-999`, `src/PaperSoccer/Bot.hs:1061-1082` |
| The owner's idea and the analysis before C; correlation is not causation | `.ai/specs/2026-11-29-goal-access-bot.md:20-37`, `.ai/specs/2026-11-29-goal-access-bot.md:97-102`, `.ai/specs/2026-11-29-goal-access-bot.md:114`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:129-135` |
| C's battle test, mechanism check, matches against A and B | `docs/engine.md:374-379`, `docs/engine.md:386-403`, `docs/engine.md:428-433` |
| Sensitivity test; the opening term at most a few hundred | `docs/engine.md:405-424` |
| Tournament of 2026-11-30: 1410 games, +243, wins by game length | `docs/engine.md:443-467` |
| The goal-access search: level 4 (before 2026-12-05 the app's top seat, in place of the solver search) | `docs/engine.md:52`, `docs/engine.md:55`, `docs/engine.md:61` |
| Fresh-point parity: 30 of 30, 20 of 30; a draft | `.ai/specs/2026-12-09-sealed-goal-scores.md:5`, `.ai/specs/2026-12-09-sealed-goal-scores.md:41-66` |
| The fit: rows, labels, the logistic, squared error, coordinate descent | `src/PaperSoccer/Ladder.hs:458-502` |
| The `fit` command and its scale grid | `tune/Main.hs:483-495` |
| 240 games, 11 956 positions, $K = 6000$, 0.2456 → 0.2415 | `src/PaperSoccer/Eval.hs:106-112`, `docs/engine.md:111` |
| Fitting seeds contain the judging seeds | `.ai/specs/research/2026-11-30-bot-tournament/history.md:30-39` |
| Logistic, errors and coordinate descent on two positions; 0.4096; 1.163; 0.0044 and 0.0085 | derived: `worked.py` examples 2.8, 2.9 and 2.10 |
| Fits on 4, 20 and 40 games and their times | derived: `cabal run -v0 bot-tune -- fit --seeds 4` (also 20, 40) at the pin, 4-core machine |
| The learned linear model: 15 features, four seal states | `.ai/specs/2026-12-01-learned-eval-bot.md:212`, `docs/engine.md:512` |
