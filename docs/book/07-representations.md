# Chapter 7. Representations and features

**Prerequisites:** chapters 0 (the board and the running example), 2 (features, goal access, the reachable end points), 3 (intervals, the bootstrap over clusters, decision rules fixed in advance), 4 (log-loss, train/validation/test sets, overfitting, the seal state) and 5 (the multilayer perceptron and the cost of its forward pass); and from your courses: conditional probability, graphs and breadth-first search.
**Reading time:** about 1 hour 15 minutes, plus 1 hour for the exercises.

## Learning objectives

After this chapter you can:

- define a representation of the input of a model, and say which predictions it makes possible and which it rules out;
- prove that a model can never predict better than the best function of its representation, and explain why a richer representation can still predict worse on finite data;
- compute the node matrix of a position by hand, check it with the handshake count, and show that it does not determine the position;
- state when a feature is symmetric under the mirror image of the board, and use mirrored copies of data and averaged predictions to build a symmetric model;
- compute the distance to a goal in moves and in passes, and the two relative distances the project tested, $\mu/\delta$ and $\mu/N_{\text{free}}$;
- read an offline comparison of feature sets: the calibration, the margin, the decision rule and the verdict, and say why it may disagree with a match;
- weigh the cost of a feature at a leaf of the search against what it adds.

## Summary

A model never sees a position, only the numbers we compute from it: its *representation*. That choice limits what any model can learn, so it is a design decision as important as the model. This chapter first makes the limit precise: a model is a function of its representation, so two positions with the same representation always get the same prediction, and the best possible log-loss of a representation can only fall when it is refined. It then follows the project's four experiments with its inputs. The *node matrix*, a raw picture of the board with one number per point, lost the whole gain of the network over the linear model and cost three to six times as much per leaf: richer raw input was reliably worse. Six *move-distance* features did not replace the 15 hand-made ones, but added to them they gained about half that gap offline; in play a linear model on them stayed about 95 Elo below the linear model on the 15. A corrected reading of the *relative distance*, $\mu/N_{\text{free}}$, turned out to carry a hidden clock. Along the way the chapter treats symmetry as a property of features and the cost of a feature as a cost in search. The project's results are small and off-policy, and the chapter says so.

## 7.1 What a representation is

### 7.1.1 Intuition: what the model is allowed to see

A doctor who sees a patient in person can notice anything: the colour of the skin, the way they walk, a cough. A doctor who receives only a form with five numbers (age, weight, blood pressure, pulse, temperature) can use only those. If two patients have the same five numbers, the second doctor must give them the same advice, however different they are. The form is the doctor's *representation* of the patient.

A learned evaluation is the second doctor. The project's model never looks at the board. It receives 15 integers and the seal state ([section 4.1.3](04-supervised-learning.md#413-case-study-the-rows-of-the-learned-evaluation)) and must predict from them who will win. Everything it can ever learn is a pattern in those numbers. If two positions differ in a way the numbers do not show, the model cannot tell them apart, however much data and however large a network we give it.

There are two broad ways to fill the form. We can **design features**: ask an expert what matters (how far is the ball from the goal, how many ways lead into it) and compute those. Or we can give **raw input**: describe the board as directly as possible (which lines are drawn, where the ball is) and let the model find what matters. Designed features carry the expert's knowledge but also the expert's blind spots. Raw input hides nothing on purpose but makes the model do the expert's work, which needs more parameters and more data. This chapter is about that trade-off, measured on one game.

### 7.1.2 The mathematics: a model is a function of its representation

**Representation.** Let $\mathcal{S}$ be the set of positions. A *representation* is a function $\Phi : \mathcal{S} \to \mathcal{X}$ into a set of inputs, for example $\mathcal{X} = \mathbb{R}^{d}$ for $d$ numbers. The feature vector $\mathbf{x}(s)$ of [chapter 2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores) is one; the pair (seal state, 15 features) of chapter 4 is another. A *model on* $\Phi$ is any function $g : \mathcal{X} \to [0, 1]$; it predicts $p(s) = g(\Phi(s))$, the probability that the side to move in $s$ wins.

**The limit.** If $\Phi(s) = \Phi(s')$, then $g(\Phi(s)) = g(\Phi(s'))$ for every $g$: the two positions get the same prediction, whatever the model. The representation splits $\mathcal{S}$ into classes of positions it cannot separate. A representation is **injective** when no two positions share a value; then nothing is lost, and every class has one position.

**The best model on a representation.** Imagine the positions and labels drawn at random from the games we care about: a position $S$ and a label $Y \in \{0, 1\}$ (1 if the side to move went on to win). Fix one value $\phi$ of the representation and let $\pi(\phi) = P(Y = 1 \mid \Phi(S) = \phi)$ be the true share of wins among the positions with that value. A model predicts some $q$ for all of them. Its expected log-loss ([section 4.2](04-supervised-learning.md#42-logistic-regression-and-the-log-loss)) on them is

$$
\ell(q) = -\pi \ln q - (1 - \pi) \ln (1 - q),
$$

writing $\pi$ for $\pi(\phi)$. To find the best $q$, differentiate:

$$
\ell'(q) = -\frac{\pi}{q} + \frac{1 - \pi}{1 - q} = \frac{-\pi (1 - q) + (1 - \pi) q}{q (1 - q)} = \frac{q - \pi}{q (1 - q)}.
$$

The denominator is positive for $0 < q < 1$, so $\ell'(q) < 0$ for $q < \pi$ and $\ell'(q) > 0$ for $q > \pi$: the loss falls until $q = \pi$ and rises after. **The best prediction is the true share, $q = \pi(\phi)$.** The best model on $\Phi$ is therefore $g^\ast(\phi) = \pi(\phi)$, and no model on $\Phi$ has a lower expected log-loss than

$$
L^\ast(\Phi) = E\big[ -\pi(\Phi(S)) \ln \pi(\Phi(S)) - (1 - \pi(\Phi(S))) \ln (1 - \pi(\Phi(S))) \big].
$$

(This quantity is the *conditional entropy* of $Y$ given $\Phi(S)$; we will not need the name.) The representation fixes the floor; the model and the data decide how close to it we get.

**Refinement can only lower the floor.** Say a representation $\Psi$ is *finer* than $\Phi$ when $\Phi$ can be computed from $\Psi$: $\Phi = h \circ \Psi$ for some function $h$. Then every model on $\Phi$, $g \circ \Phi$, is also a model on $\Psi$, namely $(g \circ h) \circ \Psi$. The best model on $\Psi$ is at least as good as every model on $\Psi$, in particular as $g^\ast \circ h$, so

$$
L^\ast(\Psi) \le L^\ast(\Phi).
$$

Adding a feature makes a finer representation (drop the new coordinate to get the old one back), so **adding a feature never raises the floor**. Dropping a constant feature does not raise it either: a constant can be computed from anything. That is why `mobility`, the same 7 in every training row (section 4.1.3), carries nothing.

**But the floor is not what we get.** We fit $g$ on finite data. A finer representation has more classes, so fewer examples per class, and a model with more inputs has more parameters to estimate. Its fitted model can be further from its own floor than a coarser one is from a higher floor. This is the bias–variance trade-off of [section 4.6](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation) seen from the input side: a richer representation lowers the bias it permits and raises the variance of what we fit. And two representations neither of which is finer than the other (the case of this chapter's node matrix) cannot be ordered by the argument at all; only data can compare them.

**Measuring what a representation tells.** A model that knows nothing and says 50% scores $\ln 2 = 0.6931$ per position, whatever happens. The difference between that and a model's held-out log-loss is how much the model, on that representation, has learned about the result. On the project's test games (`worked.py` example 7.1):

- the linear model on the 15 features: test log-loss 0.64079, a gain of 0.05236 nats over the coin;
- the network with 128 hidden units on the same 15 (we call it the 15-feature network; the project's `A128`): 0.63209, a gain of 0.06106 nats, which is 16.6% more than the linear model's;
- a network of the same kind on the node matrix of section 7.3 (`B128`): a gain of 0.05242 nats.

(A *nat* is the unit of information when logarithms are natural; one bit is $\ln 2$ nats, so the network's gain is 0.0881 bits per position.) These gains look tiny because a position in the middle of a game says little about who will win in the end ([section 4.1.3](04-supervised-learning.md#413-case-study-the-rows-of-the-learned-evaluation) calls the label very noisy). Small as they are, they can be measured with intervals, as the case studies show.

### 7.1.3 Case study: the 15 features as a representation

**The question.** What does the representation of the released network keep of a position, and what does it throw away?

**The method.** Read the list in the code, and ask of each feature what distinguishes positions with the same value. The list is fixed: a model file must name exactly these features, in this order, or the engine refuses it.

Excerpt: `src/PaperSoccer/Features.hs@84a9a61:69-91`

```haskell
-- | The feature names, in vector order. A model file must list exactly
-- these (M3).
featureNames :: [String]
featureNames =
  [ "progress"
  , "centre"
  , "mobility"
  , "reply_best"
  , "reply_average"
  , "few_replies"
  , "all_own_half"
  , "own_goal_density"
  , "their_goal_density"
  , "k_own"
  , "k_attacked"
  , "d_own"
  , "d_attacked"
  , "space"
  , "space_parity"
  ]

featureCount :: Int
featureCount = length featureNames
```

1. Lines 1–2 are a comment ([Appendix B.1](appendix-b-reading-haskell.md#b1-files-modules-and-comments)); "M3" is the rule of the project's specification that a model's feature list must match.
2. `featureNames` is a list of 15 strings ([Appendix B.7](appendix-b-reading-haskell.md#b7-lists-comprehensions-and-the-standard-functions)), the names in the order in which `featureVector` (section 4.1.3) computes the values.
3. `featureCount` is its length, 15. The network's input size, 19, is this plus the four seal states ([section 5.2.3](05-neural-networks.md#523-case-study-the-shape-of-the-projects-network)).

**The result.** Grouped by what they describe:

| Group | Features | What positions with equal values can still differ in |
|---|---|---|
| The ball's place | `progress`, `centre` | everything but the ball's row, and its distance from the middle column (left and right are the same) |
| The next move's end points | `reply_best`, `reply_average`, `few_replies`, `all_own_half` | where the end points are, beyond the best, the average and the count |
| Crowding near the goals | `own_goal_density`, `their_goal_density` | which points near the goals are touched |
| Goal access | `k_own`, `k_attacked`, `d_own`, `d_attacked` | the routes themselves, beyond their number (capped at 3) and the shortest length (capped at 20) |
| The endgame | `space`, `space_parity` | everything, while `space` sits at its cap of 255 |
| Nothing | `mobility` | everything: it is 7 at the start of every move |

Three facts about this representation recur in this chapter.

1. **It is very coarse.** Positions with hundreds of drawn segments are reduced to 15 small integers. Many positions share a vector, so the floor $L^\ast$ is well above zero.
2. **It is oriented to the side to move.** Every feature is computed from the view of the player about to move: the own goal is the one it defends. One model serves both colours (chapter 6 uses this), and a position seen by the other player is a different input.
3. **It is symmetric under the left–right mirror.** No feature tells left from right: `centre` is $-\lvert x_b - 4\rvert$, and the others do not depend on the side. Section 7.4 makes this a property to design for.

**What it means.** The released network gained about 110 Elo over the linear model on the same 15 numbers ([section 5.10.3](05-neural-networks.md#5103-case-study-the-final-tournament-of-the-networks)), so the linear form, not the features, was the first limit. The next question is whether the 15 numbers had become the limit: would a model that saw more of the board do better? The project's owner thought that all but the four goal-access features were mostly noise, and proposed to replace them by a raw description of the board (`.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md`). Sections 7.3 to 7.6 test that idea and three of its successors.

> [!WARNING]
> **Pitfall: documentation that drifts from the code.** The project's cheat sheet of the features (`docs/learned-features.md`) gives the pitch as "L is the pitch length (8 on 10×8), W its width (10)". The board is 10 long and 8 wide (chapter 0), and the code computes `centre` from the width 8: $-\lvert x_b - 8/2 \rvert$. A reader who trusted the sheet would get the range of `centre` wrong ($-4$ to $0$, not $-5$ to $0$). When a description of a representation and the code that computes it disagree, the code is what the model saw.

## 7.2 Designed features against raw input

### 7.2.1 Intuition: ingredients or a prepared dish

Give a cook a prepared sauce and they can only season it; give them raw ingredients and they can make any sauce, if they know how and have time to experiment. Designed features are the prepared sauce: they put the expert's knowledge into the input, so the model has less to learn. Raw input is the ingredients: nothing is decided in advance, so in principle the model could find features nobody thought of. In practice it must find *every* feature itself, including the ones the expert would have given it, from the examples it has.

The history of machine learning moved from the first to the second as data and computing grew: early speech and image systems used hand-designed features; modern ones learn from raw sound and pixels, with millions of examples. Chess programs went the same way: hand-written evaluations of designed terms gave way, in AlphaZero (chapter 6), to networks on the raw board trained on millions of self-play games. A project with about 14 000 games per data set sits at the other end of that scale. Whether raw input helps there is an empirical question, and the project asked it.

### 7.2.2 The mathematics: inputs, parameters and data

**Parameters grow with the input.** A network with one hidden layer of $h$ units on $d$ inputs has $d h$ weights and $h$ biases in its first layer, and $h + 1$ in its output layer ([section 5.2](05-neural-networks.md#52-the-multilayer-perceptron)):

$$
\text{parameters} = d h + h + h + 1 = (d + 2) h + 1.
$$

The project's models also have a linear part, one bias and one weight per linear input for each of the four seal states. For the 15-feature network with 128 hidden units, $d = 19$ (15 features and 4 seal inputs) and the linear part has $4 \times (15 + 1) = 64$ numbers. For the network on the node matrix (section 7.3), $d = 3 \times 99 + 2 + 4 = 303$ (three numbers per point, two goal-access counts, four seal inputs), and its linear part reads only the two counts, $4 \times (2 + 1) = 12$ numbers. So (`worked.py` example 7.2):

- the 15-feature network, 128 units: $21 \times 128 + 1 + 64$ = 2753 parameters;
- the node-matrix network, 128 units: $305 \times 128 + 1 + 12$ = 39053 parameters, 14.2 times as many.

**Data per parameter.** Both were fitted on the same 442 150 training rows from 10 964 games. The rows of one game share their label (the game's result) and most of their lines, so they are far from independent ([section 4.5.2](04-supervised-learning.md#452-the-mathematics-held-out-estimates-cross-validation-and-leakage)); the number of independent results is closer to the number of games. Per training game, the 15-feature network has 0.25 parameters per game, the node-matrix network 3.56 parameters per game. With more parameters than independent labels by a factor of three and a half, a network can fit the games themselves, not the positions. Section 7.3.3 shows that this happened.

**What a raw input must learn.** A designed feature is often a complicated function of the board: `few_replies` needs a flood fill over the drawn lines ([section 2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)), `k_own` a maximum-flow computation ([section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)). A network with one hidden layer of ReLU units computes a piecewise-linear function of its inputs. To reproduce a flood fill, which follows chains of bounces of any length, it would have to approximate a function that depends on long-range connections in the drawing, with a fixed number of layers. That is possible in principle for a large enough network and impossible to learn from little data in practice. A feature computed by an algorithm is a way to give the model the result of a computation it could not easily do itself.

> [!TIP]
> **Key idea.** A designed feature is a piece of computation done for the model. Raw input asks the model to rediscover that computation from examples. With little data, the computation is worth more than the freedom.

### 7.2.3 Case study: what the owner proposed, and what the project tested

**The question.** In the owner's words, as the brief records them: the learned evaluation "sees a position only through 15 hand-made features". The owner "thinks that all but the goal-access ones are mostly noise, and wants to replace them with the node matrix". Before any change of the engine or any rented machine time, could a cheap test show whether a network on the matrix "predicts game results at least as well as the current features", and whether "that test can measure anything at all"?

**The method.** The brief fixed four things before any work (`.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md`):

1. **Offline, not in play.** Replay games that already exist, compute the new inputs for each of their positions, fit models on them, and compare held-out log-loss. No match, no self-play.
2. **Calibrate first.** The linear model and the 15-feature network are known to be about 110 Elo apart in matches. If held-out log-loss cannot see that gap, it cannot judge a new input either, and the test must fall back on matches.
3. **Same rows, same split, same fitting settings** for every model, and hidden sizes 64 and 128 for all, "so a win is not just 'the bigger network wins'".
4. **A decision rule written into the research note before any result.**

It also recorded a warning from the discussion, not adopted by the owner: `few_replies` had had a consistently large weight in the linear model and the network, and the matrix "cannot recover it, nor the other reply features, because they depend on which segments are drawn." Section 7.3 shows why.

**What it means.** The design separates two questions that are easy to mix: *is the measuring instrument sensitive enough?* (the calibration) and *does the new input pass?* (the rule). Section 7.3.3 gives the result; the same frame, with the same games and the same margin, served the two later experiments (sections 7.5 and 7.6).

## 7.3 The node matrix

### 7.3.1 Intuition: roads still open at each crossing

Picture the board as a town whose grid points are crossings and whose possible segments are roads. Each road can be used once. The node matrix writes, at every crossing, how many of its roads are still open, without saying which. At a fresh point in the middle all 8 are open. A point on a side has only 3 roads that stay inside the field. A point where two lines have been drawn has two roads fewer.

That one number per point tells a lot. A point with fewer than 8 open roads has been touched, or lies on the edge, so the ball bounces there. A point with no open road is a dead end: a ball that arrives there in the middle of a move is stuck. But the matrix does not say *which* roads are used, and a road map without the roads leaves out exactly the thing the next move depends on.

### 7.3.2 The mathematics: degrees, a handshake count, and what is lost

**Definition.** Number the field points row by row, $u = (x, y)$ with $x = 0, \dots, 8$ and $y = 0, \dots, 10$: $9 \times 11 = 99$ points (the goal points outside the field are left out). Let $c_0(u)$ be the number of directions the geometry allows at $u$ on the empty board, counting a pass along the goal line between the posts and a pass into a goal as allowed, and every direction along a side or off the board as used. Let $e_s(u)$ be the number of drawn segments with an end at $u$ in position $s$. The **node matrix** of $s$ is the vector

$$
v_s(u) = c_0(u) - e_s(u), \qquad u = 1, \dots, 99.
$$

On the empty 10 × 8 board $c_0$ is 8 for each of the $7 \times 9$ inner points, 3 for a side point, 1 for a corner, 6 for a goal post (3 into the field, 1 along the goal line to the middle, 2 into the goal) and 8 for the middle of a goal line (3 into the field, 2 along the line, 3 into the goal).

**The handshake count.** Every drawn segment has two ends, so it adds 1 to $e_s$ at two points. Summing over all points counts every segment twice:

$$
\sum_{u} e_s(u) = 2\,\lvert \mathcal{E}(s) \rvert \quad\Longrightarrow\quad \sum_u c_0(u) - \sum_u v_s(u) = 2\,\lvert \mathcal{E}(s) \rvert,
$$

where $\mathcal{E}(s)$ is the set of drawn segments ([section 0.3.2](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)). This is the *handshake lemma* of graph theory: the degrees of a graph sum to twice its edges. It is a quick check of a computed matrix.

**The running example.** On the empty board, $\sum_u c_0(u) = 504 + 64 + 54 + 4 = 626$: the 63 inner points give $63 \times 8 = 504$; the top and bottom rows without corners give $2 \times (3 + 3 + 6 + 8 + 6 + 3 + 3) = 64$; the left and right columns without corners give $2 \times 9 \times 3 = 54$; and the four corners 4. After the 148 passes of the running example the matrix sums to 330, and 626 - 330 = 296 = 2 x 148: each pass drew one segment (`worked.py` example 7.3). Figure 7.1 shows the matrix.

![The node matrix of the running example](figures/07-node-matrix.svg)

*Figure 7.1.* The node matrix of the running example (after 148 passes; the bot to move, the ball at $(2, 5)$, thick ring). Each circle is a field point with its value $v_s(u)$; an orange ring marks a value under 8, where the ball bounces; the faint lines are the drawn segments. Made with `python3 docs/book/figures/07-figures.py`, which computes the matrix from the committed game; the engine's `Bitboard.nodeMatrix` gives the same 99 numbers (Exercise 7.12).

Reading Figure 7.1 as the model would: the top half is a field of small numbers (0s, 1s and 2s), the bottom half mostly 8s with a band of 4s and 6s in the lower middle, the band through which the owner's winning chain ran ([section 0.5.3](00-preface-and-the-game.md#053-what-happened)). 85 of 99 points bounce. The ball's point has 7: it arrived along one segment.

**What the matrix keeps.**

1. *Bounces.* The ball bounces on $u$ exactly when $v_s(u) < 8$: a point is occupied when a drawn segment touches it ($e_s(u) \ge 1$) or it lies on a side ($c_0(u) < 8$). The middle of a goal line starts at 8 and so does not bounce until touched, as the rules say ([section 0.2.2](00-preface-and-the-game.md#022-the-rules-precisely)).
2. *Stuck.* A ball on a point with $v_s(u) = 0$ has no pass left.
3. *The ball, by parity.* The drawn segments form one continuous line from the kick-off point to the ball. At every point the line passes through, it arrives and leaves, using an even number of segments; only its two ends use an odd number. So the points with odd $e_s(u)$ are exactly the kick-off point $(4, 5)$ and the ball, unless the ball is back on the kick-off point, where every count is even and the ball is lost. In the running example the odd counts are at $(2, 5)$ and $(4, 5)$ (`worked.py` example 7.3).

**What the matrix loses: which segments.** The matrix is not injective. The smallest example needs four points at the corners of a unit square. Each of the three drawings in Figure 7.2 uses two segments and touches each corner once, so each corner's value falls by exactly 1. In the middle of the board all three give the same four values, 7, 7, 7, 7: three different drawings, one matrix.

![Three drawings with the same node matrix](figures/07-same-matrix.svg)

*Figure 7.2.* Three drawings on the four corners of one square of the grid, each of two segments: two opposite sides, the other two sides, the two diagonals. Every corner has one drawn segment, so all three give the value 7 at each corner (for inner points). Made with `python3 docs/book/figures/07-figures.py`.

(Figure 7.2 shows a pattern, not a game; a game's drawing is one connected line, but the same exchange works inside a longer line.) The counts grow fast. For three random positions with 12, 30 and 57 segments, the project counted exactly every set of segments with the same matrix: 32, 342 and 5,540 drawings, of which 32, 336 and 5,540 are single connected lines through the kick-off point, so a game could have drawn them (`.ai/specs/research/2026-12-11-node-degree-matrix/README.md`). The matrix also does not record whose turn it is, which depends on the order in which the line was drawn.

Since the legal passes depend on which segments are drawn, positions with the same matrix can have different legal moves, different end points of the next move, and different goal access. The features `reply_best`, `few_replies` and the other end-point features are functions of the drawing, not of the matrix; so are $\kappa$ and $\delta$. The matrix is therefore **neither finer nor coarser** than the 15 features: each separates positions the other does not. The refinement argument of section 7.1.2 cannot rank them, and the brief added `k` (and in a variant `d`) to the matrix because the matrix cannot give them.

### 7.3.3 Case study: the offline comparison of 2026-12-11

**The question.** Does a network on the node matrix plus the goal-access counts predict game results at least as well as today's 15 features? And can held-out log-loss tell such models apart at all? (`.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md`)

**The data.** The 15 000 self-play games that trained the released network: three data iterations of the from-scratch network run (chapter 6), played at 10 000 nodes per move after 4 random opening moves. A tool replayed each game exactly and wrote, next to each saved row, the node matrix after it.

- **Fidelity check, required:** every replayed row had to equal the saved row, or the comparison stopped. All 557 749 rows matched.
- **Duplicates:** 85 of the 13 816 games that gave rows were exact copies of another game (the same rows apart from the seed) and were dropped, leaving 554 665 rows.
- **Split by a hash of the seed:** a test set (the held-out tenth of the training loop, 1 400 games), a validation set (the next tenth, 1 367 games) and a training set (10 964 games), the same for every model ([section 4.5](04-supervised-learning.md#45-training-validation-and-test-sets)).

**The models.** Three inputs, each with 64 and 128 hidden units, all from the side to move's view (the board rotated by 180° when the second player is to move, so the side to move always attacks the top goal):

| Model | Linear part (per seal state) | Network input |
|---|---|---|
| A, the baseline | the 15 features | the 15 features and the seal state (today's network) |
| B, the owner's | `k_own`, `k_attacked` | the 99 matrix values, 99 bounce flags (value under 8), the ball as 99 numbers all 0 but one (*one-hot*), `k_own`, `k_attacked`, the seal state |
| C | `k` and `d` of both goals | as B, with `d_own` and `d_attacked` |

Every model was fitted the same way: Adam ([section 5.5](05-neural-networks.md#55-stochastic-and-mini-batch-gradient-descent-and-adam)), learning rate $10^{-3}$, batches of 1 024, weight decay $10^{-4}$, L2 strength 10 on the linear part, 30 epochs, keeping the epoch with the lowest **validation** loss (not test loss: the test set must not choose anything). Every training row also entered mirrored left to right (section 7.4).

**The decision rule**, committed before any result:

1. *Calibration, a gate.* On the test games, compute the per-row difference $\mathrm{LL}(\text{linear}) - \mathrm{LL}(A64)$ with a 95% interval from a bootstrap that resamples **games**, with all their rows ([section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap); the rows of a game are a cluster). The gate passes when the interval lies above zero. Then the **margin** is a third of that gap: $\Delta = (\mathrm{LL}(\text{linear}) - \mathrm{LL}(A64))/3$ (the note writes it $\delta$; we use $\Delta$, since $\delta$ is the pass distance).
2. For each of A, B, C, the hidden size with the lower validation loss is its entry.
3. **X holds** (for X = B or C) when the upper end of the interval of $D_X = \mathrm{LL}(X) - \mathrm{LL}(A)$ is at most $\Delta$: X is at most a third of the linear-to-network gap worse than A, at 95%.
4. If B or C holds, a separate decision follows (a specification and rented machine time for self-play with the matrix). If neither holds, "the record says so and the idea stops here."

Read rule 3 carefully: it is a test of *not much worse*, not of *better*. The burden is on the new input. A noisy result, with a wide interval, fails.

**The result: the instrument works.** The linear model scored 0.64079 on the test games and A64 0.63230. Their difference, +0.00849 (95% interval +0.00582 to +0.01112), lies above zero, so held-out log-loss does see the 110-Elo gap. The margin is $\Delta$ = 0.00849 / 3 = 0.00283 (`worked.py` example 7.9).

**The result: B and C do not hold.**

| Model | Hidden units | Epoch kept | Validation | Test |
|---|---|---|---|---|
| A | 64 | 30 | 0.62746 | 0.63230 |
| A | **128** | 30 | 0.62671 | 0.63209 |
| B | 64 | 1 | 0.63212 | 0.64059 |
| B | **128** | 1 | 0.63178 | 0.64072 |
| C | 64 | 2 | 0.63136 | 0.63854 |
| C | **128** | 1 | 0.63105 | 0.63921 |

| Difference (test, per row) | Estimate | 95% interval | Holds (upper end ≤ 0.00283)? |
|---|---|---|---|
| B128 − A128 | +0.00864 | +0.00504 to +0.01228 | no |
| C128 − A128 | +0.00713 | +0.00347 to +0.01073 | no |

In units of the calibration gap, B is 1.02 linear-to-network gaps worse than A, and C 0.84 gaps (`worked.py` example 7.9). The intervals lie wholly above zero: B and C are reliably *worse*, not merely not shown equal. B, the owner's proposal, is about as good as the linear model on the 15 features: replacing the 11 non-goal-access features by the matrix lost as much as dropping the network. C does a little better than B, so the pass distance $d$ adds something the matrix does not give.

**What the curves show.** The column "epoch kept" is the first sign of trouble: B and C were best after one or two epochs, A after 30. Figure 7.3 shows why.

![Validation log-loss by epoch for the three inputs](figures/07-validation-curves.svg)

*Figure 7.3.* Validation log-loss of the three 128-unit networks after each epoch of the comparison of 2026-12-11. The 15-feature network (A) improves to the end; the two networks on the node matrix (B, C) are best after the first epoch and then get steadily worse. Data: `validation-curves.csv` of the research note; made with `python3 docs/book/figures/07-figures.py`.

After one epoch B and C were slightly *ahead* of A (validation 0.63178 and 0.63105 against 0.63249). From the second epoch their validation loss rose, reaching about 0.683 by epoch 30, while A kept improving. This is overfitting in its textbook form ([section 4.6](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)): the training loss falls while the held-out loss rises. The note's reading, which it marks as an inference: with about 300 inputs and 11 000 games, "the network learns the games themselves, not the positions", and the shared settings did not stop it. The early lead is too small to matter: even at their best epoch the matrix models' validation loss (about 0.6318) trails A's (0.6267) by about 0.005, more than the margin.

**The verdict.** By the rule written in advance, neither B nor C holds, and "the idea of replacing the 15 features with the node matrix stops here. No spec and no pod hours follow from this run." The note adds: "Within this test (off-policy, game-result labels), the 11 non-goal-access features are not just noise."

**What it means, and what it does not.**

- It means that, for this game, this data size and these settings, a raw description of the board was worse than designed features: worse by about the whole gain of the network.
- It does not mean the matrix is useless with ten times the games, or with a network that has more regularisation or a design that shares weights between points (a convolutional network, which this book does not cover). The note says a test of either "is a different experiment. It would need its own decision rule written before its results."
- It is **off-policy**: every game was chosen by a bot on the 15 features. Such a test can reject an input, but it cannot prove one stronger in play.
- The likely reason, again an inference, is the reply features: they depend on which segments are drawn, and one matrix fits many drawings (section 7.3.2).

> [!WARNING]
> **Pitfall: a ruler you have not checked.** Had held-out log-loss been too noisy to see the 110-Elo gap between two known models, a tie between A and B would have meant nothing. Calibrating the measure on a known difference first, and fixing the margin from it, is what made "B is worse" a finding rather than a guess.

**The code.** The engine computes the matrix in one list comprehension:

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:770-780`

```haskell
nodeMatrix :: Position -> [Int]
nodeMatrix p =
  [ popCount (g .&. complement (usedMaskAt p i g))
  | y <- [0 .. sizeLength s]
  , x <- [0 .. sizeWidth s]
  , let i = indexOf t (x, y)
        g = tGeom t ! i
  ]
  where
    t = pTables p
    s = tSize t
```

1. `nodeMatrix` takes a position and returns a list of integers, one per field point.
2. Lines 3–7 are a list comprehension ([Appendix B.7](appendix-b-reading-haskell.md#b7-lists-comprehensions-and-the-standard-functions)): for each row `y` from 0 to the length and, inside it, each column `x` from 0 to the width (so row by row, as in the definition), compute one value. `let` inside a comprehension names local values for each point.
3. `i` is the point's index on the bitboard ([section 1.5](01-games-as-search.md#15-bitboards)); `g = tGeom t ! i` is an 8-bit mask of the directions the geometry allows at that point, one bit per direction (`!` reads an element of an array). Its number of 1 bits is $c_0(u)$.
4. `usedMaskAt p i g` is the mask of those directions in which a segment is already drawn. `complement` flips its bits and `.&.` keeps the allowed directions not yet used ([Appendix B.10](appendix-b-reading-haskell.md#b10-bits-and-bitboards)); `popCount` counts them: $c_0(u) - e_s(u)$.
5. Lines 8–10: `t` is the position's precomputed tables, `s` the board size.

For model B the list is then turned to the side to move's view and joined with the bounce flags, the one-hot ball and the counts, $3 \times 99 + 2 + 4 = 303$ inputs (`src/PaperSoccer/NodeMatrix.hs`).

## 7.4 Symmetry and mirror images

### 7.4.1 Intuition: a photograph and its mirror image

A photograph of a cat, flipped left to right, is still a photograph of a cat. An image classifier that called the original "cat" and the mirror image "dog" would be making a mistake we could have ruled out in advance. Image systems therefore train on flipped copies of their images, or are built so that a flip cannot change their answer.

Paper soccer has the same kind of symmetry. Flip the board left to right: the goals are in the middle of the short sides, so they stay where they are; every rule treats left and right alike; so the mirrored position is exactly as good for the side to move as the original. A second symmetry swaps the players: turn the board by 180° and swap who is to move, and the new side to move faces exactly the situation the old one faced. A representation can respect these symmetries, ignore them, or break them. Each choice has a price.

### 7.4.2 The mathematics: invariant features, augmentation and averaging

**The mirror.** On the 10 × 8 board, the mirror image $\mathrm{mir}(s)$ of a position $s$ moves every point $(x, y)$ to $(8 - x, y)$: the ball, and both ends of every drawn segment. Applying it twice gives back $s$. Because the board and the rules are symmetric, the side to move wins from $\mathrm{mir}(s)$ under perfect play exactly when it wins from $s$, and the same holds for bots that treat left and right alike.

**Invariant features.** A feature $x_j$ is **mirror-invariant** when $x_j(\mathrm{mir}(s)) = x_j(s)$ for every $s$. `centre` is: the ball at $x_b$ moves to $8 - x_b$, and $-\lvert (8 - x_b) - 4 \rvert = -\lvert 4 - x_b \rvert = -\lvert x_b - 4 \rvert$. Counts that do not refer to a side (the number of end points, the edge-disjoint paths, a distance) are invariant too, since the mirror maps paths to paths of the same length. All 15 features are mirror-invariant. Any model on invariant features is invariant: it cannot give a position and its mirror image different predictions.

**Inputs that are not invariant.** The node matrix is not invariant as a vector: the mirror moves its entries. Number the points $i = 9y + x$, row by row. The mirror sends the entry at $i$ to $9y + (8 - x)$. For the running example's ball at $(2, 5)$: $i$ = 9 x 5 + 2 = 47, and its mirror image is 9 x 5 + (8 - 2) = 51 (`worked.py` example 7.4). A network on the matrix is free to treat $s$ and $\mathrm{mir}(s)$ differently, and with little data it will, by chance.

There are two standard remedies, and the comparison of section 7.3 used both.

1. **Augmentation.** Add the mirror image of every training row, with the same label. The network then sees each pattern on both sides. This doubles the data cheaply, but only encourages symmetry; it does not guarantee it.
2. **Averaging the predictions.** Predict with the mean of the logits of the row and of its mirror:

$$
\bar z(s) = \tfrac{1}{2}\big( z(s) + z(\mathrm{mir}(s)) \big).
$$

Then $\bar z(\mathrm{mir}(s)) = \tfrac{1}{2}( z(\mathrm{mir}(s)) + z(\mathrm{mir}(\mathrm{mir}(s))) ) = \tfrac{1}{2}( z(\mathrm{mir}(s)) + z(s) ) = \bar z(s)$, using $\mathrm{mir} \circ \mathrm{mir} = \text{identity}$. The averaged model is exactly invariant, whatever $z$ is. For a model on invariant features, $z(\mathrm{mir}(s)) = z(s)$ and the average changes nothing.

**The other symmetry: orientation.** Let $\mathrm{rot}(s)$ turn the board by 180°, sending $(x, y)$ to $(8 - x, 10 - y)$, and swap the side to move. The new side to move attacks the goal the old one attacked, seen from its own end. Representing every position *from the side to move's view* builds this symmetry in: the 15 features are defined relative to "own goal" and "attacked goal", and the node matrix is turned by 180° whenever the second player is to move. On the row-by-row numbering the turn sends index $i$ to $98 - i$, so the list is simply reversed. The running example has the first player to move and is not turned; had the second player been to move, the ball's index would have been 98 - 47 = 51, the point (6, 5) (`worked.py` example 7.4). (That the mirror gives the same index here is a coincidence of the ball being on the middle row, $y = 5$.)

**The price of invariance.** An invariant representation cannot tell a position from its mirror image. That is what we want when the two really are equivalent. But it also merges any data that differ only by the mirror, which matters for bookkeeping: two games that are mirror images of each other look identical to an invariant representation. Section 7.4.3 shows the project meeting this.

### 7.4.3 Case study: the mirror in the comparison, and duplicates that were not

**The question.** How should models with and without invariant inputs be compared fairly?

**The method.** The comparison of section 7.3 fixed a scoring rule in advance: "Every train row also enters mirrored left to right (`x → 8 − x`) for all three models", and "a row's prediction is the mean of the logits of the row and of its mirror." The mirror of a matrix row is a reordering of its 99 entries:

Excerpt: `learn/matrix_compare.py@84a9a61:212-217`

```python
MIRROR = np.array([y * COLS + (WIDTH - x) for y in range(LENGTH + 1) for x in range(COLS)])


def mirror(m: np.ndarray, ball: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The matrix and the ball index mirrored left to right (x -> 8 - x)."""
    return m[:, MIRROR], MIRROR[ball]
```

1. `MIRROR` is an array of 99 indices built by a Python list comprehension over the rows `y` and columns `x` (`COLS` is 9, `WIDTH` 8, `LENGTH` 10): entry $9y + x$ holds $9y + (8 - x)$, the index of the mirror point.
2. `mirror` takes a table `m` of matrices (one row per position, 99 columns) and the ball indices. `m[:, MIRROR]` reorders the columns of every row at once: column $i$ of the result is column `MIRROR[i]` of the input, so the value at a point becomes the value at its mirror point. Since the mirror is its own inverse, it does not matter which way round the reordering is read.
3. `MIRROR[ball]` maps each ball index to its mirror, as in `worked.py` example 7.4.

**The result.** For A the mirror "only doubles the rows and the rule changes nothing", since its features are invariant; for B and C it doubles the data and makes the predictions exactly invariant. Section 7.3.3's verdict was reached under this rule, so the matrix models were not handicapped by an asymmetry the 15 features avoid by construction.

The second lesson came a day later, in the experiment of section 7.5. That experiment planned to use the same games, removing identical games the same way. Removed by its own columns (the six new features instead of the matrix), the duplicate check dropped **644** games, not the 85 of section 7.3. The note explains: "the six features cannot tell apart games that #204's matrix columns could (mirror images, for one)." Two games that are mirror images of each other give the same invariant rows, so the check took one for a copy of the other. The project noticed it before any fit finished, killed the first run, and kept exactly the 13 731 games of the earlier comparison, so both experiments used the same rows (`.ai/specs/research/2026-12-12-move-distance-features/README.md`).

**What it means.** Symmetry is a property of features, and a decision about it has consequences far from the model: here, in the step that removes duplicate games before a split. A coarser representation merges more positions, and a test that asks "are these the same?" through the representation inherits that coarseness.

> [!WARNING]
> **Pitfall: deciding "identical" through a representation.** Two items that look the same to a set of features need not be the same. Check duplicates on the raw data (here, the games' moves), not on the features you are about to compare.

## 7.5 Distance in moves

### 7.5.1 Intuition: counting changes, not kilometres

A journey by train is long or short in two senses: in kilometres, and in the number of times you must change trains. A trip of 600 km with no change can be easier than one of 60 km with three. In paper soccer the same holds. The pass distance $\delta$ of [chapter 2](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow) counts passes to a goal, like kilometres. But a pass that lands on an occupied point bounces and the same player goes on: it costs no turn. Only a pass that lands on a free point ends the move and hands the ball to the opponent. So what matters to the player who wants to score, or to the one who fears a goal, is how many *moves* the ball needs: how many free points a path must stop on before it reaches the goal.

After the owner's node matrix failed, the owner proposed exactly that: count the distance to each goal "not … as number of sections, but as number of still not occupied and unblocked nodes" (`.ai/specs/research/2026-12-12-move-distance-features/README.md`).

### 7.5.2 The mathematics: a shortest path with costs 0 and 1

**The graph.** Take chapter 2's goal-access graph of a position $s$: the field and goal points, joined by the segments that are not drawn and that the geometry allows ([section 2.5.2](02-evaluation-by-hand.md#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow)). Give each step a cost: a step onto an occupied point (touched by a drawn segment, or a side point) costs 0, a bounce; a step onto a free point costs 1, a move ends there. A step into a point of the goal ends the search. Goal points are never passed through.

**The distance in moves.** $\mu_g(s)$ is the smallest total cost of a path from the ball into goal $g$: the fewest free points to stop on before entering the goal. The code calls it `m`. $\mu_g = 0$ means a path into the goal with only bounces exists: "the goal may be reachable in the move being played now." A sealed goal has no path; the code then writes 0, as for $\delta$, and the seal state carries the information.

**Computing it: breadth-first search with costs 0 and 1.** Ordinary breadth-first search finds shortest paths when every step costs 1 ([section 2.5.2](02-evaluation-by-hand.md#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow)). With costs 0 and 1, process the points in *layers* by cost. Layer 0 is the ball and every point reachable from it by bounces alone; layer 1 is the free points one step from layer 0 and everything reachable from them by bounces; and so on. Each layer is first closed under cost-0 steps, then the free points it touches start the next. Every point gets the cost of the first layer that reaches it, which is its least cost, by the same argument as for breadth-first search: a cheaper path would have put it in an earlier layer. This is the *0-1 breadth-first search*.

**A lower bound.** Like $\delta$, $\mu$ ignores two things a real move must respect: a chain draws its segments as it goes and may block its own later passes, and a chain can get stuck. So every real sequence of moves into the goal is one of the paths the search considers, and $\mu_g(s)$ is at most the true number of moves needed. That gives an asymmetric guarantee:

- if $\mu_g(s) \ge 1$, the side to move **cannot** score into $g$ in the move now being played: a proof;
- if $\mu_g(s) = 0$, it **may** be able to, or may not.

**Relative distances.** The project tested two ratios.

1. $r_g = \mu_g / \delta_g$, the stops on the shortest path in moves over the passes of the shortest path in passes. A path of $\delta$ passes has $\delta - 1$ points between the ball and the goal, and each stop is one of them, so $\mu \le \delta - 1$ and $0 \le r < 1$. Near 1, almost every pass would end a move: there is room. Near 0, the path is mostly bounces: a long distance in passes may be crossed in one move. (The two minimums are taken separately, so $r$ compares the best path in moves with the best in passes, not one path's own counts.)
2. $q_g = \mu_g / N_{\text{free}}$, where $N_{\text{free}}(s)$ is the number of **free field points**: points no drawn segment touches and not on a side, reachable or not. These are exactly the points a move can end on. Section 7.6 studies $q$.

**The empty board, by hand.** From the centre $(4, 5)$ to the top goal: the ball must climb 5 rows to the goal line and one more pass into the goal, and a diagonal pass climbs one row like a straight one, so $\delta = 6$. On the empty board only the side points are occupied. A path up the middle stops on the free points of rows 4, 3, 2 and 1; at row 0 it can step onto a post, $(3, 0)$ or $(5, 0)$, which is a side point, so it bounces there and passes into the goal at no further cost. No path avoids stopping on some point of each of rows 4 to 1: the inner points of those rows are all free, and the side columns ($x = 0$ or $8$) are 4 columns away from the centre, too far to reach by row 1 while climbing a row per pass. So $\mu = 4$ (the middle of the goal line, $(4, 0)$, is free and would cost a fifth stop; the post saves it). Then (`worked.py` example 7.5):

- $r$ = m / d = 4/6 = 0.6667, that is $2/3$;
- $N_{\text{free}}$ = 7 x 9 + 2 = 65: the $7 \times 9$ inner points and the two middles of the goal lines, which are free at the start;
- $q$ = m / n = 4/65 = 0.0615;
- the number of edge-disjoint paths into each goal is 7 (the seven passes into a goal are the bottleneck), capped at 5 for these features: $\kappa$ = 7, capped at 5: 5.

The engine agrees: for the empty board it prints the raw values $\kappa = 5, 5$; $\mu = 4, 4$; $\delta = 6, 6$; 65 reachable free points and 65 free field points.

**The running example: a feature that sees the trap.** Chapter 1 sorted the bot's 185 moves in the running example: 51 lose at once, 119 let the owner score with a reply, 15 are safe ([section 1.8.3](01-games-as-search.md#183-case-study-the-running-example-and-the-tactical-suite)). For each of the 134 moves that do not end the game, compute the owner's $\mu$ to the goal it attacks (the bot's own goal), after the move. The result (`worked.py` example 7.6; the computation is Exercise 7.12):

- m = 1 after all 15 safe moves;
- m = 0 after all 119 unsafe moves.

The separation is perfect. The pass distance does not separate them: pass distance 3 to 6 after the safe moves, pass distance 1 to 6 after the unsafe moves, and 108 of the 119 unsafe moves have d >= 3. So $\delta$, a feature of the released network, says "the goal is 3 to 6 passes away" after most moves of both kinds, while $\mu$ says which ones leave a bounce route into the goal. After the bot's actual move, `N SW`, the owner's $\mu$ is 0; the owner's winning chain of eight passes was exactly such a route.

This is the lower bound at work. After each safe move, $\mu = 1$ proves the owner cannot score in one move. After each unsafe move, $\mu = 0$ only says it might; here, by chapter 1's exhaustive count, it always could. One position is not a statistic, and the search's threat check finds these replies exactly anyway ([section 1.8](01-games-as-search.md#18-threats-beyond-the-horizon-the-threat-check-and-the-root-trap-filter)). But it shows what a designed feature can do that neither the 15 features nor the node matrix do: compute, in one cheap search, the answer to a question the search would otherwise answer by generating moves.

### 7.5.3 Case study: six features in place of fifteen (2026-12-12)

**The question.** The owner proposed six features: per goal, $\kappa$ capped at 5 (`k5_own`, `k5_attacked`), $\mu$ (`m_own`, `m_attacked`, capped at 20) and $r = \mu/\delta$ (`r_own`, `r_attacked`); with the seal state, as before. Call this set the *move features* (the project's `N`). Three questions:

1. *Directly:* does a search with hand-chosen weights on the six play as well as level 4, the goal-access search (`search-access`)?
2. *Offline:* do the six predict game results as well as the 15, with a linear model and with a network? And do they add anything to the 15 (the 21 together, the project's `AN`)?
3. *Learned, in play:* does a search on a linear model of the six, fitted on the same games, play as well as the first linear learned evaluation (G3) on the 15?

**The data.** The games, rows, split and test set of section 7.3, replayed again with the new columns (every replayed row matched the saved one), keeping exactly the earlier 13 731 games (section 7.4.3). The fitting code and settings were those of section 7.3, so the calibration reproduced exactly: $\Delta = 0.00283$.

**The hand weights**, written before any data was seen, on the logit scale with both goals open: $\kappa$ of the own goal $-0.3$, of the attacked goal $+0.3$; $\mu_{\text{own}}$ $+0.25$, $\mu_{\text{attacked}}$ $-0.25$; $r_{\text{own}}$ $+1.0$, $r_{\text{attacked}}$ $-1.0$. The reasoning: every path into my goal costs, every move of distance from my goal helps, a path that is mostly bounces is a threat.

**The decision rule**, committed before any result, with the margin $\Delta$ of the calibration:

1. *The six hold (network)* when the upper end of the interval of $\mathrm{LL}(N) - \mathrm{LL}(A)$ is at most $\Delta$.
2. *The six hold (linear)*, the same for the linear models.
3. *The six add* when the whole interval of $\mathrm{LL}(AN) - \mathrm{LL}(A)$ lies below zero.
4. and 5. *Matches:* a difference of two bots' Elo is "better" when its 95% interval lies above zero, "worse" when below, "level" otherwise: the direct bot against level 4, the fitted bot against G3.

"The idea makes a promise" when 1, 2, 3 or 5 holds; then the note estimates the cost of a self-play run on the new features. The direct bot (4) "does not decide this: hand-made weights can fail where the features are good."

**The result offline.**

| Verdict | Difference (test, per row) | 95% interval | By the rule |
|---|---|---|---|
| 1. six hold (network): N128 − A128 | +0.00071 | −0.00173 to +0.00304 | no: upper end 0.00304 > 0.00283 |
| 2. six hold (linear) | +0.00077 | −0.00169 to +0.00317 | no: upper end 0.00317 > 0.00283 |
| 3. six add: AN128 − A128 | **−0.00419** | −0.00538 to −0.00304 | **yes** |

- **Alone, the six come close but miss the bar narrowly.** Their point estimate is a twelfth of the gap; the upper end exceeds the margin by 0.0002 (network) and 0.0003 (linear). By the rule they do not hold; "read with care, they are not shown worse either."
- **Added to the 15, they reliably help.** AN128 − A128 = −0.00419, with the whole interval below zero: 0.49 of the linear-to-network gap, by the note's rough exchange rate about 54 Elo (`worked.py` example 7.10; the note says "about 50 Elo"). The linear models gain the same amount (−0.00428), so "it is not the network: the six carry information the 15 do not."
- The hand weights predict badly (test log-loss 0.68653, near a coin): "their scale is off, not … their order." A search needs only the order of positions ([section 2.1.2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores)).

**Where the gain is.** The note split the test log-loss by the searched move's place in the game (planned after the fact, reported only, no intervals):

| Searched move | Rows | Linear on 15 | Linear on 6 | Network on 15 | Network on 6 | Network on 21 |
|---|---|---|---|---|---|---|
| 0–4 | 6 621 | 0.6945 | 0.6946 | 0.6913 | 0.6842 | 0.6832 |
| 10–19 | 12 949 | 0.6972 | 0.6959 | 0.6920 | 0.6926 | 0.6912 |
| 30–44 | 14 495 | 0.5932 | 0.5948 | 0.5803 | 0.5806 | 0.5732 |
| 45 or later | 3 721 | 0.3137 | 0.3235 | 0.2744 | 0.2968 | 0.2687 |

(Rows 5–9 and 20–29 are in the note.) Early in the game every model is near the coin's 0.6931; there the networks with the six features score a little lower, which the note calls "a hint, not a finding". Late in the game the six alone are worse: the 15 have the reply features, which matter when the ball is near a goal. The 21 take the better of the two almost everywhere. Chapter 8 asks why every model is near a coin early, and what labels could do about it.

**The result in play.** Each bot played 376 counted games by node count (200 000 nodes per move) against a panel of four, on the 47 usable openings of the project's tournament of 2026-11-30, both colours; Elo by `bot-tune elo` with intervals from a bootstrap over seeds ([chapter 3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model)), anchored as in that tournament.

| Bot | Elo | Difference that decides | 95% interval | Verdict |
|---|---|---|---|---|
| hand weights on the six (`search-moves:200000`) | +166 | against level 4: −44 | −92 to +9 | 4: level |
| fitted linear model on the six (`search-moves:200000@linear-N`) | +197 | against G3: −95 | −140 to −51 | 5: worse |

The hand-weighted bot sits between the trap-aware search (+131) and level 4 (+210) and is level with level 4 by the rule: six features with weights guessed in advance play about as well as the hand-made goal-access evaluation. The fitted linear bot is *worse* than G3, by about 95 Elo, although offline the two linear models are within 0.0008 of each other. The note offers two readings, neither tested: G3's weights came from another bot's games, these from the network's; and "log-loss of results averages over all positions; a search leans on the order of close alternatives. A feature set can predict results nearly as well and still order moves worse."

**The fitted weights.** One sign differed from the hand-made guess: with both goals open, $r_{\text{own}}$ came out $-0.23$ (hand $+1.0$): "a path to the own goal that is mostly bounces goes with *better* results, the opposite of the hand-made reasoning." The other signs agreed. Applied to the running example, the fitted model behaves sensibly. After `N SW` the owner (to move, its own goal sealed) has $\kappa_{\text{att}} = 5$, $\mu_{\text{att}} = 0$, $r_{\text{att}} = 0$; after the safe move `SE S S E NE E NW`, $\kappa_{\text{att}} = 4$, $\mu_{\text{att}} = 1$, $\delta_{\text{att}} = 6$, $r_{\text{att}} = 1/6$. With the weight set of that seal state, bias 4.4568, k5_attacked 0.0948, m_attacked -0.6370, r_attacked -1.5179 (`worked.py` example 7.7):

- after N SW, z = 4.9306, p = 0.9928 for the owner;
- after the safe move, z = 3.9458, p = 0.9810;

a difference of 0.9848 in the owner's logit, so the bot, minimising the owner's score, prefers the safe move. (Both probabilities are high: the owner's goal-to-be, with five paths in and the bot's goal sealed, is the position's real story, as in [section 4.2.3](04-supervised-learning.md#423-case-study-the-running-example-under-the-first-linear-model).)

**The follow-up: the ball's place.** The six have no coordinate of the ball. A follow-up committed its rule before its fits: add `progress` and `centre` to the six (8 features, the project's `NB`) and test whether they hold against the 15. They did, narrowly: network +0.00037 (−0.00193 to +0.00274), linear +0.00046 (−0.00187 to +0.00263), both upper ends under 0.00283. Eight cheap features predicted about as well as the 15, offline.

**The verdict**, by the rule: the idea "makes a promise, through one door of the three" (rule 3: the six add). The note's summary: "'Use following features only': not supported"; "the six features are real information"; the next step would be a network on all 21 features trained from zero by self-play, estimated at about 5–6 hours of a rented machine, about \$2.50–3.00.

**What it means.** A designed feature that encodes a real piece of the game's logic (bounces are free, stops are not) added information the 15 lacked, and the gain was the same in the linear and the network models. Alone, the six were nearly as good as the 15, and with the ball's place as good. But "nearly as good offline" became "95 Elo worse in play" for the linear model: offline log-loss and strength in a search are different measures (section 7.8).

**The code.** The distance in moves, on bitboards:

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:797-824`

```haskell
goalMoves :: Position -> Goal -> Maybe Int
goalMoves p g
  | pEnding p /= Nothing = Nothing
  | otherwise = layer 0 start start
  where
    t = pTables p
    cols = tCols t
    es = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    target = goalBB t g
    occupied = orBB (pTouched p) (tSide t)
    start = setBB emptyBB (pBall p)
    -- layer c: @frontier@ holds the points reached at cost c (the ball,
    -- then free points), all already in @visited@
    layer !c visited frontier = close visited frontier emptyBB
      where
        -- spread over bounces at cost c, collecting the free points found
        close vis fr free =
          let next = minusBB (stepArcs cols es es (minusBB fr goals)) vis
           in if not (nullBB (andBB next target))
                then Just c
                else
                  let bounce = minusBB (andBB next occupied) goals
                      free' = orBB free (minusBB (minusBB next occupied) goals)
                      vis' = orBB vis (minusBB next goals)
                   in if nullBB bounce
                        then if nullBB free' then Nothing else layer (c + 1) vis' free'
                        else close vis' bounce free'
```

Every value of type `BB` is a set of points stored as a bitboard ([section 1.5](01-games-as-search.md#15-bitboards)); `orBB` is union, `andBB` intersection, `minusBB a b` the points of `a` not in `b`, `nullBB` "is empty", `setBB emptyBB i` the set $\{i\}$.

| Lines | What they do |
|---|---|
| 1–4 | The result is `Maybe Int`: `Just` the distance, or `Nothing` for a sealed goal ([Appendix B.3](appendix-b-reading-haskell.md#b3-data-types)). A finished game gives `Nothing`; otherwise start layer 0 with the ball as both the visited set and the frontier. |
| 6–12 | `es`: the open segments; `goals`: the six goal points; `target`: the points of goal `g`; `occupied`: touched points and side points, where the ball bounces; `start`: the set holding the ball. |
| 15 | `layer c` closes layer `c` under bounces, starting with no free points found yet. The `!` makes `c` strict ([Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)). |
| 18–19 | `next`: the points one open segment away from the frontier (`stepArcs`), not visited before; goal points in the frontier are removed first, so a path never passes through a goal. |
| 20–21 | If `next` touches the target goal, the answer is the current cost `c`. |
| 23–25 | Otherwise split `next`: `bounce`, the occupied points (cost 0, same layer); `free'`, the free points found so far (cost 1, next layer); `vis'`, everything visited. |
| 26–28 | No more bounces: the layer is closed. If no free point was found either, the goal cannot be reached (`Nothing`); else start layer `c + 1` from the free points. With bounces left, continue closing the same layer from them. |

## 7.6 Relative distance as $\mu / N_{\text{free}}$, and a hidden clock

### 7.6.1 Intuition: room left, or time left?

The day after the move-feature results, the owner corrected the reading of one feature: the relative distance was meant as moves to the goal divided by the free points left on the field, not by the passes. The idea is appealing: five moves to my goal is a long way when the board is empty and a short one when only ten free points remain, because the game will end soon and every free point is a possible stop.

But the number of free points falls by one at every move, steadily, like a clock. A feature that divides by it may be telling the model *what time it is* as much as how much room there is. A good experiment has to tell the two apart.

### 7.6.2 The mathematics: a count that is a clock, and a product a linear model cannot form

**Free points fall by one per move.** Recall that a complete move ends on a free point and occupies it, and every bounce in it lands on a point already occupied ([section 0.2.2](00-preface-and-the-game.md#022-the-rules-precisely)). So a move removes exactly one free point. The kick-off point is free until the ball first leaves it, when it becomes touched too. Hence, in a game that starts on the empty board, after $t$ complete moves

$$
N_{\text{free}} = 65 - 1 - t \qquad (t \ge 1).
$$

In the running example 50 complete moves have been played (52 in the game, less the bot's `N SW` and the owner's winning reply that come after it), so n = 65 - 1 - 50 = 14 (`worked.py` example 7.8). The engine prints 14 too, and all 14 are still reachable from the ball.

In the self-play data the games open with a few random passes before the counted moves begin, so the constant differs a little between games. The note checked it on the data before any fit: $N_{\text{free}} + \text{ply}$ was 60 in 10 677 games and 61 in 3 054, nothing else (ply is the counted move number). **In this data, $N_{\text{free}}$ is the move number, shifted by at most one.**

**What $q$ gives a linear model.** A linear model on $q = \mu/N_{\text{free}}$ has a term $w_q\, \mu / N_{\text{free}}$. The effect of one more move of distance on the logit is

$$
\frac{\partial z}{\partial \mu} = \frac{w_q}{N_{\text{free}}},
$$

which grows as the game goes on. With the fitted weight of `q_own` (both goals open), w(q_own) = 4.0881, one more move of distance to the own goal adds (`worked.py` example 7.8):

- at n = 60 (the start): 0.0681 to z;
- at n = 30: 0.1363;
- at n = 14 (the running example's stage): 0.2920.

So $q$ lets the model say "distance from my goal matters more late in the game", an *interaction* between distance and time. A linear model on $\mu$ and on the move number separately cannot say that: in $z = a\mu + b\,t + c$ the effect of $\mu$ is $a$ at every $t$. (A product cannot be a sum: Exercise 7.10.) A network with hidden units can approximate products of its inputs, so for a network the ratio should matter less. That gives a prediction to test: if $q$ helps mainly as a hidden clock, it should help the linear model more than the network.

### 7.6.3 Case study: the owner's correction, tested (2026-12-13)

**The question.** Does the set with $q = \mu/N_{\text{free}}$ instead of $r$, plus the ball's place, predict as well as the 15? Which reading of the relative distance predicts better, $\mu/N_{\text{free}}$ or $\mu/\delta$? (`.ai/specs/research/2026-12-13-relative-distance-m-over-n/README.md`)

**The method.** The set, called NQ in the project and here *the move features with $q$*: `k5_own`, `k5_attacked`, `m_own`, `m_attacked`, `q_own`, `q_attacked`, `progress`, `centre`. The engine computes it as:

Excerpt: `src/PaperSoccer/MoveFeatures.hs@84a9a61:114-122`

```haskell
moveQFeatures :: B.Position -> (SealState, [Double])
moveQFeatures p = (state, take 4 xs <> [qOf own, qOf att, fromIntegral prog, fromIntegral cen])
  where
    (state, own, att, xs) = sixFeatures p
    n = B.freeFieldPoints p
    qOf a = case maMoves a of
      Just m | n > 0 -> fromIntegral m / fromIntegral n
      _ -> 0
    (prog, cen) = ballPlace p
```

1. The result is the seal state and eight numbers as `Double`s (floating point).
2. `take 4 xs` keeps the first four of the six features of section 7.5 ($\kappa$ and $\mu$ of both goals, dropping the two $r$); `<>` joins the lists; then $q$ for the own and the attacked goal, and the ball's place. `fromIntegral` converts an integer to a `Double`.
3. `sixFeatures p` computes the seal state, the raw access of each goal and the six features once; the tuple pattern names its four parts ([Appendix B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
4. `n` is $N_{\text{free}}$, the free points of the whole field.
5. `qOf`: if the goal's distance in moves is `Just m` and `n > 0` (a pattern guard on a `case` alternative, Appendix B.4), the result is $m / n$ with $m$ uncapped; otherwise (a sealed goal, or no free point) 0.
6. `ballPlace p` gives `progress` and `centre`, computed without the rest of the hand-written features (no flood fill).

Before any fit the note stated the clock and its consequence: "So 'NQ predicts as well as the 15' may come from the clock as much as from the reading of the owner's idea. The note reports the comparison with NB (the same features with `m / d`), which isolates the reading." A variant used the *reachable* free points instead of all of them (`NQR`), which is not a clock: a closed-off region drops out.

**The decision rule**, committed before any fit or match, with the same $\Delta = 0.00283$: (1) the set holds (network), (2) holds (linear), as before; (3) the 15 plus $\kappa_5$, $\mu$ and $q$ (21 features, `AQ`) add; (4) the reading: the interval of $\mathrm{LL}(NQ) - \mathrm{LL}(NB)$ decides "better", "worse" or "level", the network deciding, the linear model reported beside it; matches as in section 7.5.

**The result.**

| Verdict | Difference (test, per row) | 95% interval | By the rule |
|---|---|---|---|
| 1. holds (network): NQ128 − A128 | +0.00069 | −0.00141 to +0.00290 | no, narrowly (0.00290 > 0.00283) |
| 2. holds (linear) | −0.00187 | −0.00412 to +0.00050 | **holds** |
| 3. 21 add: AQ128 − A128 | −0.00422 | −0.00532 to −0.00308 | **yes** |
| 4. reading (network): NQ128 − NB128 | +0.00032 | −0.00063 to +0.00129 | level |
| 4. reading (linear) | −0.00234 | −0.00362 to −0.00100 | $\mu/N_{\text{free}}$ better |

The prediction of section 7.6.2 came true. In the linear model, $\mu/N_{\text{free}}$ beat $\mu/\delta$ with the whole interval below zero, and the linear model on these eight features was the first on 8 features to beat the linear model on the 15 on the point estimate. In the network the two readings are level. The note's reading: "The likely reason is the clock: `n` is the move count, so `q = m / n` gives the linear model a product of distance and game phase it cannot form itself. In the network the gain is gone." Three more observations:

- the reachable count gave the same as the whole-field count (+0.00004): "when the ball still has room, almost every free point is reachable";
- with the 15 present, $q$ adds no more than $r$ did ($\mathrm{LL}(AQ128) - \mathrm{LL}(AN128) = -0.00004$, −0.00049 to +0.00043);
- the fitted signs: `q_own` +4.09, `q_attacked` −4.16, the hand-made guesses had the right sign; `progress` near zero, since "`q` and `m` already say where the ball is."

**In play.** The hand-weighted bot on these features was *worse* than level 4 (−66, −115 to −17); the fitted linear bot was worse than G3 (−78, −118 to −41), and level with the fitted bot of section 7.5 (+10, −36 to +54). "So the better linear fit offline does not show in play."

**The verdict.** "Which reading of the relative distance is better. Neither, where it matters." The owner's idea is "sound but not new information: once the ball's place and `m` are known, dividing `m` by the room or by the passes changes little." Between the two 8-feature candidates, the note recommends the one with $\mu/\delta$ as "the safer of the two, its `r = m / d` does not depend on the opening being the same, while NQ's `q` leans on `n` being a clock."

**What it means.** A feature can carry information its designer did not intend. Here a count meant to measure *room* measured *time*, because in this game the two are almost the same number. The experiment caught it because the note looked at the data before the fits and wrote down what a clock would predict. The general lesson: before trusting a new feature's gain, ask what else it is correlated with, and include a comparison that isolates the intended reading.

> [!WARNING]
> **Pitfall: a proxy that is really something else.** A feature that "works" may work for a reason you did not intend. Here $N_{\text{free}}$ was the move number in disguise. A model trained on games from other openings, where the two differ, could lose the gain. Name the possible proxies before the fit, and design a comparison that separates them.

## 7.7 The cost of a feature against the speed of the search

### 7.7.1 Intuition: a better map that takes longer to read

A hiker with a detailed map walks more slowly than one with a sketch, because they stop to read it. On a short, tricky route the detailed map wins; on a long, easy one the sketch-reader covers more ground. A game program is that hiker. Its evaluation is called at every leaf of the search, tens of thousands of times a second. A feature that makes each call twice as slow halves the number of positions the search can look at in its time. Whether the feature pays depends on whether the knowledge it adds is worth more than the search it costs.

### 7.7.2 The mathematics: microseconds per leaf, and the share of a search

**Nodes for a given time.** If a node costs $t$ microseconds on average, a search with $T$ seconds examines about $T \cdot 10^6 / t$ nodes ([section 5.8.2](05-neural-networks.md#582-the-mathematics-work-per-leaf); [section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)). If a new leaf evaluation costs $k$ times the old one and the evaluation dominates the cost of a node, the search on the clock sees about $1/k$ of the nodes it saw before.

**A feature's cost is the cost of what it needs.** Features share computations. The 15 features need two goal-access searches (one per goal: $\kappa$ and $\delta$ together), the flood fill of the reachable end points (four features at once), and a second flood fill for `space` (two features). The cheap features (`progress`, `centre`, `mobility`) are arithmetic. So dropping one feature saves time only when it removes the last user of a computation: dropping `mobility` saves nothing, dropping all four end-point features saves a flood fill. The cost of a set of features is the cost of the union of the computations they need.

**The project's numbers** (one core, an idle machine, 279 positions; `matrixcost.txt` of the comparison note), in microseconds per call:

| Computation | µs |
|---|---|
| today's 15 features (`featureVector`) | 13.90 |
| today's whole leaf: the 15 features and the 19 → 64 → 1 network | 17.55 |
| the two flood fills B and C drop | 4.87 |
| the two goal-access searches | 5.09 |
| the node matrix and the ball | 12.62 |
| C's 305 inputs, all built | 19.44 |
| leaf B, 64 units / 128 units | 59.64 / 101.01 |
| leaf C, 64 units / 128 units | 60.27 / 101.36 |

From these (`worked.py` example 7.11):

- the network's part of today's leaf: 17.55 - 13.90 = 3.65 us for the network;
- what is left of the 15 features without the two goal-access searches and the two flood fills: 13.90 - 4.87 - 5.09 = 3.94 us (the hand-written features' arithmetic and bookkeeping);
- the matrix leaf at 64 units: 59.64 / 17.55 = 3.40 times today's leaf, so a search on the clock would reach about 29% of the leaves in the same time; at 128 units, 101.36 / 17.55 = 5.78;
- the matrix inputs alone, 19.44 us against 17.55, cost more than today's whole leaf.

Figure 7.4 shows the comparison.

![Leaf cost per call of today's leaf and the matrix leaves](figures/07-leaf-cost.svg)

*Figure 7.4.* The cost of one leaf evaluation, in microseconds per call on one core: today's leaf (the 15 features and the released network's shape) against the leaves of the node-matrix models B and C at 64 and 128 hidden units. Data: `matrixcost.txt` of the comparison note; made with `python3 docs/book/figures/07-figures.py`.

**Why the matrix leaf is dear.** A dense first layer on $d$ inputs with $h$ units costs about $d h$ multiplications: $303 \times 64 = 19\,392$ for B64, against $15 \times 64 = 960$ (plus the seal weight) for today's network ([section 5.8.2](05-neural-networks.md#582-the-mathematics-work-per-leaf) counts 1 024 multiplications with the output layer). The note lists faster designs it did not build: most of the inputs are 0 or 1, and a pass changes only two entries of the matrix, so a first layer could be updated instead of recomputed. None was built "because the accuracy test already fails": there was no point making a worse input fast.

**What speed is worth.** How many Elo a factor of speed is worth is the subject of chapter 10, where doubling the speed of level 5 (2.05 times the nodes in the same time, the same moves at a given node count) was worth +60 Elo, with interval +28 to +98 (`.ai/specs/research/2026-12-16-faster-l5-release/README.md`). A leaf 3.4 times dearer is a loss of the same kind, in the other direction; the project did not measure its size, and the rate of one release match should not be stretched to other factors.

### 7.7.3 Case study: measuring the cost before deciding

**The question.** Each new representation the project considered had a cost at the leaf. Was it measured, and did it decide anything?

**The method and the results**, case by case:

1. **The hand-written features in the search (2026-11-28).** When the ten features of chapter 2 replaced the progress evaluation, the project measured that ordering the moves of the search by the new score, rather than only scoring the leaves with it, "made the search about four times slower per node" (`docs/engine.md`). Moves are still ordered by the cheap old score; only the leaves use the new one: a feature can be worth its cost at the leaves and not in the move ordering.
2. **The network (2026-12-05).** Before training, a bar was fixed: a network leaf costing more than 1.5 times the linear one per 200 000 nodes would go to the owner. It cost 1.13 times its linear twin, and training went ahead ([section 5.8.3](05-neural-networks.md#583-case-study-the-leaf-cost-and-the-forward-pass-in-haskell)).
3. **The node matrix (2026-12-11).** Measured in the same run as the accuracy test (the table above). It did not decide the verdict, which the accuracy test settled, but it shows that even an equal-accuracy matrix model would have started 3.4 to 5.8 times slower per leaf.
4. **The move features (2026-12-12).** The six alone were "not more expensive at the leaf": 641 ms per move against 696 for level 4 and 668 for G3 in the same series. The 21 would add one more search per goal to today's leaf; the note marks that cost "not measured", to be checked with the project's leaf-cost tool before any rented machine. The 8-feature candidates would drop both flood fills and the end-point features.
5. **The relative distance (2026-12-13).** Times per move were *not* reported: "the six series ran side by side on one machine, so they say nothing about the leaf." A timing taken while other jobs share the machine is not a measurement of the code.

**What it means.** A representation is chosen for a search, not for a table of log-losses. Every one of the project's representation experiments either measured the leaf cost or said why it could not. The pattern to copy: put the cost next to the accuracy, before the expensive step, with a bar fixed in advance.

> [!WARNING]
> **Pitfall: timings from a shared machine.** Times per move measured while other processes run on the same cores depend on the load, not only on the code. Compare costs on an idle machine, one process per core, or count nodes instead of seconds ([section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)).

## 7.8 What helped, what did not, and why offline is not enough

### 7.8.1 Intuition: an exam is not the job

A student can do well on an exam and badly at the job the exam was meant to predict, if the exam measures something nearby. Held-out log-loss is the project's exam for a representation: it asks how well a model on the features predicts *who wins* from a position, averaged over all positions of many games. The job is different: inside a search, the evaluation must put the children of one node *in the right order*. Two feature sets can score the same on the exam and do the job differently.

### 7.8.2 The mathematics: a mean over positions against an order among siblings

Write the log-loss on a test set as a mean over all positions, $L = \frac{1}{m} \sum_i \ell_i$. Most positions are far from any decision the search must make, and in most the result is still near a coin toss (section 7.5.3's table: about 0.69 for the first 20 searched moves). A model's loss is dominated by how well it handles the common, uninformative positions and the late, decided ones.

A search, by contrast, compares the scores of positions that differ by one move, and only the order of those scores matters ([section 2.1.2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores)). Two evaluations $f$ and $f'$ with equal average loss can disagree on the order of many sibling pairs, if their errors are distributed differently: one can be well calibrated on average and still swap the order of close alternatives. A measure of agreement in *order*, Kendall's rank correlation, is the subject of chapter 8, which applies it to the project's move ranking.

There is a second gap. The test positions were all reached by a bot using the 15 features: the data is **off-policy** for any other representation. A bot on the move features would reach other positions, where its features might do better or worse. Only a match, or a self-play run that trains on its own games (chapter 6), measures that.

So the ladder of evidence for a new representation has three rungs, each dearer than the last: offline log-loss on existing games (hours of one machine), a match of a bot with fitted weights (a few hours more), and a self-play run on the new features (many hours, the project's rented machine). A representation that fails the first rung can be dropped; one that passes has earned the next test, not the verdict.

### 7.8.3 Case study: the four experiments side by side

**The question.** Taken together, what did the project's representation experiments show?

**The result.**

| Experiment | Representation | Offline verdict (rule fixed in advance) | In play | Decision |
|---|---|---|---|---|
| node matrix (2026-12-11) | raw board, 303 inputs | reliably worse: B +0.00864, C +0.00713, intervals above 0 | not played | stop |
| move features (2026-12-12) | six designed features | alone: not shown equal (narrowly); added to the 15: better (−0.00419) | hand: level with level 4; fitted: 95 Elo below G3 | "promising" through the gain of the 21 |
| move features with the ball (2026-12-13) | eight features | hold against the 15 (network and linear) | not played | a candidate for self-play |
| relative distance $\mu/N_{\text{free}}$ (2026-12-13) | eight features, $q$ for $r$ | linear holds, network misses narrowly; readings level in the network | hand: 66 below level 4; fitted: 78 below G3 | "sound but not new information" |

**What it means.**

1. **Richer raw input was reliably worse** for this game and this data: the node matrix lost the network's whole gain and would have cost several times more per leaf.
2. **Good designed features beat raw input,** and a feature that computes something real about the game (distance in moves) added information even to the 15.
3. **Offline gains did not turn into play** for the linear models: both fitted linear bots on new features were below G3, by about 95 and 78 Elo.
4. **Every verdict was a rule written in advance,** with a margin calibrated on a known difference. Two of the four outcomes were "no", and they were recorded as results.

**What is not known.** The step every note pointed to, a network on the 21 features trained from zero by self-play and then measured against the released network, **was not run by the book pin**. The project turned next to its labels: whether the scores of a deeper search could replace game results as training targets (chapter 8), and then to speed (chapter 10). So whether the move features make a stronger level 5 is an open question of this book's repository. The released network still sees the 15 features of section 7.1.3.

> [!NOTE]
> **How this was produced.** The three offline experiments replayed 15 000 self-play games each (3 h 17 min and 3 h 31 min on 3 cores of the project's 4-core development machine, and 2 h 45 min on 6 cores of a home machine for the third) and fitted the networks with PyTorch on one thread; the matches ran on the same machines. No rented machine was used. The replayed rows (about 555 000 per experiment) and the predictions are not in the repository; the notes, the per-model results (`report.json`), the validation curves, the fitted linear weights, the match files and the scripts are. The Python tools are `learn/matrix_compare.py` and `learn/move_features.py`; the fits need PyTorch, which the rest of the book's code does not.

## Key takeaways

- A model is a function of its representation: positions with the same representation always get the same prediction, and no model can beat the best function of the representation.
- Refining a representation (adding features) never raises that floor, but on finite data a richer input needs more parameters and more data, and can predict worse.
- Designed features hand the model the result of a computation (a flood fill, a maximum flow, a 0-1 shortest path); raw input asks it to learn that computation from examples.
- The node matrix keeps bounces, stuck points and (by parity) the ball, but not which segments are drawn; one matrix fits many drawings. On about 11 000 training games it overfitted after one epoch and lost the network's whole gain, while costing 3.4 to 5.8 times as much per leaf.
- Symmetry is a property of features: invariant features cannot tell mirror images apart; augmentation and averaged predictions make a non-invariant model symmetric. Invariance also merges mirror-image games in a duplicate check.
- The distance in moves counts free points to stop on, with bounces free; as a lower bound, $\mu \ge 1$ proves no goal this move. Added to the 15 it gained about half the linear-to-network gap offline.
- $\mu/N_{\text{free}}$ carried a hidden clock: the free points fall by one per move. It helped the linear model, not the network.
- A feature's cost is the cost of the computations it needs, paid at every leaf of the search; measure it beside the accuracy, before the expensive step.
- Offline log-loss on another bot's games is the first rung, not the verdict: two linear models within 0.0008 offline were about 95 Elo apart in play.

## Exercises

### Check yourself

**Exercise 7.1.** Why can no model learn a weight for `mobility` from the project's training rows, and why does removing it not raise the best achievable log-loss?

<details><summary>Answer</summary>

Every row is taken at the start of a complete move, when the ball has just arrived at a free point along one segment, so `mobility` is 7 in every row: a constant carries no information about the label. A constant can be computed from any representation, so the representation without it is just as fine as the one with it (section 7.1.2): the floor $L^\ast$ is the same.

</details>

**Exercise 7.2.** Name two things the node matrix of a position tells you, and two it does not.

<details><summary>Answer</summary>

It tells where the ball bounces (value under 8), whether the ball is stuck (value 0 at the ball), and, by the parity of the drawn-segment counts, where the ball is (unless it is back on the kick-off point). It does not tell which segments are drawn (one matrix fits many drawings) or whose turn it is; so it does not determine the legal passes or the end points of the next move.

</details>

**Exercise 7.3.** Why did the comparison of 2026-12-11 first compare the linear model with the 15-feature network, two models it already knew?

<details><summary>Answer</summary>

To check that its instrument, held-out log-loss on 1 400 test games, could see a difference known to be real (about 110 Elo in matches). Had it not separated those two, a tie between the matrix model and the baseline would have meant nothing, and the rule would have fallen back on matches. Its gap also set the margin: a third of it, 0.00283.

</details>

**Exercise 7.4.** In the comparisons, why are the intervals computed by resampling games rather than rows?

<details><summary>Answer</summary>

The rows of one game share its result and most of their lines, so they are not independent; resampling rows would treat 56 611 dependent test rows as independent and give intervals that are too narrow. The game is the cluster, and the clustered bootstrap of [section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap) resamples whole clusters.

</details>

**Exercise 7.5.** After a move, the opponent's distance in moves to the goal it attacks is $\mu = 1$. What can you conclude? What if it is $\mu = 0$?

<details><summary>Answer</summary>

$\mu$ is a lower bound on the moves the opponent needs, since it ignores that a chain uses up its own segments and can get stuck. So $\mu = 1$ proves the opponent cannot score in its next move. $\mu = 0$ only says a bounce route exists in the relaxed graph; a real chain may or may not be able to follow it. (In the running example it always could.)

</details>

**Exercise 7.6.** The linear model on the six move features was within 0.0008 of the linear model on the 15 in test log-loss, yet the bot using it was about 95 Elo below G3. Give two reasons the note offers.

<details><summary>Answer</summary>

First, the two fits used games of different bots (G3's came from the hand-written evaluation's games, the six's from the network's), and a single fit on another bot's games is off-policy either way. Second, log-loss averages over all positions, while a search relies on the order of close alternatives; a feature set can predict results nearly as well and still order moves worse.

</details>

### Pen and paper

**Exercise 7.7.** On the empty 10 × 8 board the first player passes from $(4, 5)$ to $(5, 4)$, then from $(5, 4)$ to $(4, 4)$, then from $(4, 4)$ back to $(4, 5)$. (a) Which of these passes bounce? (b) Give the node-matrix values of the three touched points and check the handshake count. (c) Where does the parity rule of section 7.3.2 place the ball, and why does it fail here? (d) Is there another set of drawn segments with the same node matrix? Argue from the values of the other points.

**Exercise 7.8.** (a) Count the parameters of the node-matrix networks B64 and C128 (C has 305 network inputs and a linear part on four counts per seal state), with the formula of section 7.2.2. (b) Express each per training game (10 964 games). (c) Why is the number of games, not the 442 150 rows, the better measure of the data here?

**Exercise 7.9.** (a) Show that $\mu \le \delta - 1$ for a goal that is not sealed, so $0 \le r < 1$. (b) On the empty board, why is $\mu$ to the top goal 4 and not 5? What would it be if the posts were free points? (c) Compute $r$ and $q$ for the empty board and for the running example's bot (its own goal: $\mu = 0$, $\delta = 6$; $N_{\text{free}} = 14$).

**Exercise 7.10.** (a) Show that no function of the form $z = a\mu + bN + c$ equals $\mu/N$ for all $\mu \in \{0, 1\}$ and $N \in \{1, 2\}$. (b) With the fitted weight $w_q = 4.0881$ of `q_own`, how much does one more move of $\mu_{\text{own}}$ change the logit at $N_{\text{free}} = 40$, and at $N_{\text{free}} = 20$? (c) Why does this explain that $q$ helped the linear model but not the network?

**Exercise 7.11.** Apply the decision rule of section 7.6.3 to the reported results, step by step: for rules 1 to 4, write the quantity compared, the threshold, and the verdict. Then convert $\mathrm{LL}(AQ128) - \mathrm{LL}(A128) = -0.00422$ into a share of the linear-to-network gap and a rough Elo figure, and give two reasons why that Elo figure is not a measurement.

### With the code

**Exercise 7.12.** In GHCi over the library at the book pin (it needs the build of Appendix E, `cabal build lib:paper-soccer`, as in [section 2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example); a session starts in a few seconds), compute for the running example: the node matrix and the handshake check against the empty board; the move-feature columns `B.moveRow`-style values of `MoveFeatures.moveRow` (κ capped at 5, μ, δ for both goals, reachable and whole-field free points); and, for each of the 134 bot moves that do not end the game, the owner's $\mu$ to the goal it attacks, tallied for the 15 safe moves and the 119 others. Start from the session of [section 4.2.3](04-supervised-learning.md#423-case-study-the-running-example-under-the-first-linear-model) (it loads the position and the list of safe moves).

**Exercise 7.13.** The node-matrix note's scripts are standalone Python 3 with no dependencies. Copy them to a temporary directory (they write files next to themselves) and run `gen.py` and `count.py`:

```bash
mkdir -p /tmp/ndm && cp .ai/specs/research/2026-12-11-node-degree-matrix/*.py /tmp/ndm/
cd /tmp/ndm && python3 gen.py && python3 count.py
```

Check the handshake count for each of the three positions, find the two points with odd counts in each, and confirm the numbers of drawings in section 7.3.2. Which of the three positions has a ball on a point with value 0, and what does that mean?

**Exercise 7.14.** Write a short Python script (standard library only) that reads the committed results `.ai/specs/research/2026-12-13-relative-distance-m-over-n/out/report.json` and prints, for each model, its test log-loss; then recomputes the margin $\Delta$ from the calibration and applies rules 1–3 of section 7.5.3 to the entries `N128-A128`, `linear-N-linear-A` and `AN128-A128` of its `primary` section. Do your verdicts match the note's?

## Sources

| Claim | Source |
|---|---|
| The 15 features, their order, the seal state, the caps | `src/PaperSoccer/Features.hs:69-121` |
| The cheat sheet's L and W, mobility dead, space capped, the cost table, the features are mirror-symmetric reading | `docs/learned-features.md:11-34`, `docs/learned-features.md:101-114` |
| The owner's view of the 11 features, the brief's design, rejected options, limits | `.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md:9-55`, `.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md:79-83` |
| The node matrix: encoding, empty board, properties, counts of drawings (32, 342, 5,540; 32, 336, 5,540), what it does not tell | `.ai/specs/research/2026-12-11-node-degree-matrix/README.md:5-74` |
| `nodeMatrix` | `src/PaperSoccer/Bitboard.hs:763-780` |
| Inputs of models B and C (303, 305) | `src/PaperSoccer/NodeMatrix.hs:33-61` |
| The comparison of 2026-12-11: question, data, inputs, models, mirroring, settings, calibration, rule | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:7-64` |
| Its results: fidelity, duplicates, split, calibration, the tables, the curves, the verdict, the reading, the caveats | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:98-218`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/report.json` |
| Validation curves (Figure 7.3) | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/validation-curves.csv` |
| Leaf costs (table of section 7.7.2, Figure 7.4), the faster designs not built | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/matrixcost.txt`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:155-172` |
| The mirror in code | `learn/matrix_compare.py:212-217` |
| Duplicate removal by game | `learn/matrix_compare.py:153-169` |
| The move features: definitions, empty board, questions, data, hand weights, bots, rule, limits | `.ai/specs/research/2026-12-12-move-distance-features/README.md:1-114` |
| The 644 duplicates and the kept 13 731 games | `.ai/specs/research/2026-12-12-move-distance-features/README.md:133-138` |
| Move features: offline results, phases, direct and fitted bots, signs, verdict, next step and its cost | `.ai/specs/research/2026-12-12-move-distance-features/README.md:140-261`, `.ai/specs/research/2026-12-12-move-distance-features/out/phases.csv` |
| The follow-up with the ball's place; the owner's correction | `.ai/specs/research/2026-12-12-move-distance-features/README.md:263-305` |
| The fitted weights of the six (example 7.7) | `.ai/specs/research/2026-12-12-move-distance-features/out/linear-N.txt` |
| `goalMoves` | `src/PaperSoccer/Bitboard.hs:784-824` |
| `freeFieldPoints` (65 on the empty board, one fewer per move) | `src/PaperSoccer/Bitboard.hs:846-864` |
| The six and the eight features in code | `src/PaperSoccer/MoveFeatures.hs:1-136` |
| The relative distance $\mu/N_{\text{free}}$: features, the clock, rule, results, play, verdict | `.ai/specs/research/2026-12-13-relative-distance-m-over-n/README.md:1-229`, `.ai/specs/research/2026-12-13-relative-distance-m-over-n/differences.txt` |
| Its fitted weights (example 7.8) and results (Exercise 7.14) | `.ai/specs/research/2026-12-13-relative-distance-m-over-n/out/linear-NQ.txt`, `.ai/specs/research/2026-12-13-relative-distance-m-over-n/out/report.json` |
| Ordering by the trap-aware score was four times slower per node | `docs/engine.md:109` |
| +60 Elo (+28 to +98) for 2.05 times the speed | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:90`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:119-120` |
| The project next turned to search-score labels | `.ai/specs/research/2026-12-13-search-score-step0/README.md:1-11` |
| The research-only modules; no public level reads them | `docs/engine.md:18-20` |
| The running example: 148 passes, 52 moves, 185 moves, 51/119/15 | `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`, `test/fixtures/owner-trap-1.txt`, `test/fixtures/tactics.txt` |
| The running example's node matrix, move-feature row `[5,0,0,0,6,0,14,14]`, empty board `[5,5,4,4,6,6,65,65]`, the owner's $\mu$ and $\delta$ after each of the 134 moves | derived: the `cabal repl` session of Exercise 7.12 (`docs/book/solutions/07-representations.md`) |
| Figures 7.1–7.4 | derived: `python3 docs/book/figures/07-figures.py` |
| Every worked example's result | derived: `worked.py` examples 7.1–7.11 (`docs/book/tools/examples/ch07.py`) |
