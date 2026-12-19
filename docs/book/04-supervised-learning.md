# Chapter 4. Supervised learning

**Prerequisites:** [chapter 0](00-preface-and-the-game.md) (the game, positions, the running example) and [chapter 3](03-measuring-strength.md) (measuring strength: win rates and Elo); [chapter 2](02-evaluation-by-hand.md) helps, above all its [section 2.6](02-evaluation-by-hand.md#26-fitting-the-weights-to-game-results) on fitting weights to game results. From your courses: derivatives and the chain rule, vectors and dot products, the Bernoulli distribution and expectations.
**Reading time:** about 1 hour 15 minutes, plus 2 hours for the exercises.

## Learning objectives

After this chapter you can:

- state a supervised learning problem: data, labels, model, parameters, loss;
- derive the log-loss from maximum likelihood and its gradient, and compute both for one position;
- take a gradient-descent step by hand, choose a stable learning rate, and explain feature scaling;
- split data without leakage, explain cross-validation, and say why the project split by game;
- explain overfitting, the bias–variance trade-off and L2 regularisation;
- measure a model's calibration and AUC and say what each tells you;
- compute the linear learned evaluation's win probability for a position.

## Summary

Supervised learning fits a model to examples whose correct answers are known. In this project an example is a position, its answer is whether the side to move went on to win, and the model is a weighted sum of 15 features turned into a probability by the sigmoid: logistic regression. The chapter derives the log-loss, minimises it on scaled features, shows what goes wrong when a model fits its training data too well, and judges a model honestly: on unseen games, by its calibration and its AUC. The case throughout is the project's linear learned evaluation, a model with one weight set for each of four kinds of position. Fitted once to 14 616 games, it was the strongest of eight bots in the study's final tournament, by node count. We compute its verdict on the running example by hand: the bot to move had a 4.45% chance, and it lost.

## 4.1 Supervised learning: data, labels, model and loss

### 4.1.1 Intuition: learning from worked answers

A student preparing for an exam with past papers and their answers reads a question, writes an answer, compares it with the correct one, and adjusts how they think when the two differ.

Supervised learning is that loop, done by a computer. The past papers are the **data**. The correct answers are the **labels**. The student's way of thinking is the **model**: a formula with adjustable numbers in it, the **parameters**. "How far off was I?" is the **loss**. Learning is changing the parameters to make the loss small. The word *supervised* means that a teacher, here the record of what actually happened, supplies the correct answer for every example.

The goal is not to do well on the past papers, which a student could memorise, but on *new* questions. Most of this chapter is about that difference.

In paper soccer, a question is a position, and the answer is "will the side to move win?". The past papers are games the bot played against itself. A model that learns to answer this question from the position's features is an evaluation function ([section 2.1](02-evaluation-by-hand.md#21-what-an-evaluation-function-does)) that nobody had to write by hand.

### 4.1.2 The mathematics: examples, a model family and a loss

**The data.** A data set is a list of $m$ examples $(\mathbf{x}_i, y_i)$, $i = 1, \dots, m$. The input $\mathbf{x}_i \in \mathbb{R}^{n_f}$ is a **feature vector**: $n_f$ numbers that describe example $i$ ([section 2.1.2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores) defined features). The **label** $y_i$ is the answer. When the label is one of two classes, coded $y \in \{0, 1\}$, the problem is called **binary classification**. Our label is 1 if the side to move went on to win the game and 0 if it lost. ([Chapter 2](02-evaluation-by-hand.md#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent) wrote it $r_i$.)

**The model.** A model is a function $\hat{y} = h_\theta(\mathbf{x})$ with parameters $\theta$, a vector of real numbers. A **model family** is the set of all functions $h_\theta$ as $\theta$ ranges over its possible values. Choosing the family (linear? a network?) is a design decision made before learning; learning chooses $\theta$ within it. For a binary label we want the model to output a probability, $p = \hat{P}(y = 1 \mid \mathbf{x})$, the model's estimate of the chance that the label is 1. The hat says "estimated by a model".

**The loss.** A **per-example loss** $\ell(p, y) \ge 0$ says how bad prediction $p$ was when the label turned out to be $y$; it is 0 for a perfect prediction. The **loss** of the model on a data set is the average:

$$
L(\theta) = \frac{1}{m} \sum_{i=1}^{m} \ell\bigl(h_\theta(\mathbf{x}_i), y_i\bigr).
$$

**Learning** is finding the $\theta$ that makes $L(\theta)$ small on the data we have, the **training set**. What we want is a small loss on *new* examples from the same source: the expected loss $\mathbb{E}[\ell(h_\theta(\mathbf{x}), y)]$ over examples we have not seen, called the **generalisation error** or **risk**. The training loss is a biased estimate of it (section 4.5).

**Assumptions.** The theory assumes the examples are drawn **independently** from **one fixed distribution**, the same for the training set and for the new examples. Both fail here: positions of one game share its result (section 4.5), and a tournament's positions differ from those of self-play (section 4.7).

> [!TIP]
> **Key idea.** Supervised learning = a model family + a loss + data with labels. Learning minimises the loss on the training data; success is a small loss on data the model has never seen.

### 4.1.3 Case study: the rows of the learned evaluation

**The question.** In December 2026 the project asked whether a bot could learn its own evaluation from its own games and play as well as the bots with hand-written evaluations of [chapter 2](02-evaluation-by-hand.md). Before any learning, it had to decide what an example is.

**The method.** An example is one position from a game the bot played against itself, taken at the start of a complete move (where a player begins their turn). [Chapter 6](06-self-play.md#63-self-play-and-the-generation-loop) tells how those games are generated; here they are simply our data. The self-play tool writes one **row** per such position:

- the game's seed, the move number, the side to move;
- the **seal state** (section 4.8): whether the goal the side to move defends, the goal it attacks, both or neither can no longer be reached by the ball;
- the **15 features** of the position, for the side to move;
- the **label**: the game's result for the side to move, 1 for a win, 0 for a loss, and 0.5 for a game cut off at 300 moves without a winner.

The 15 features are those of the hand-written evaluation of [section 2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example) without its constant tempo feature (nine), the goal-access features of [section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow) for both goals (four: [chapter 2](02-evaluation-by-hand.md#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow)'s number of edge-disjoint paths $\kappa$, capped at 3, and pass distance $\delta$, capped at 20, named `k` and `d` in the code, each for the own goal and the goal attacked), and two new endgame features: `space`, the number of undrawn segments the ball can still reach, capped at 255, and its parity. Here is how the engine computes the vector:

Excerpt: `src/PaperSoccer/Features.hs@84a9a61:97-110`

```haskell
featureVector :: B.Position -> (SealState, [Int])
featureVector p = (state, e08 <> access <> [space, space `mod` 2])
  where
    me = B.toMove p
    own = attacks (other me)
    att = attacks me
    (kOwn, dOwn) = B.goalAccess 3 p own
    (kAtt, dAtt) = B.goalAccess 3 p att
    state = sealOf (kOwn == 0) (kAtt == 0)
    -- the E08 features without tempo (always 1, the bias instead)
    e08 = take 9 (E.featureList (E.features p))
    dist = maybe 0 (min distanceCap)
    access = [kOwn, kAtt, dist dOwn, dist dAtt]
    space = min spaceCap (B.freeSpace p)
```

1. `featureVector` takes a position (`B.` is a module prefix, [Appendix B.1](appendix-b-reading-haskell.md#b1-files-modules-and-comments)) and returns a pair: the seal state and the list of features, three lists joined with `<>`: nine hand-written features, four goal-access features, and `space` with its parity (`` `mod` 2``).
2. `me` is the side to move, `own` the goal it defends (the one the other player attacks), `att` the goal it attacks.
3. `B.goalAccess 3 p g` returns, for goal `g`, the number of edge-disjoint paths from the ball (at most 3) and the pass distance, `Nothing` when the goal is sealed. The seal state follows from which path count is 0.
4. `e08` takes the first nine hand-written features, dropping tempo, which was always 1: the model's bias takes its role (section 4.2).
5. `dist` turns a `Maybe` distance into a number: `maybe 0 f m` is 0 for `Nothing` and `f x` for `Just x`; here `f` is `min distanceCap`, `min` with its first argument given (a partial application, [Appendix B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures)), so the distance is capped at 20. `space` is capped at 255 the same way.

**The result.** The first data set of this kind, made to test the pipeline, held 15 000 games of the hand-written evaluation (with the fitted weights of [section 2.6](02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation)) playing itself at 10 000 positions searched per move. 14 616 of them gave rows, **642 008 rows** in all, about 44 per game.

**What it means.** Three properties of these rows matter for everything that follows.

1. **The label is very noisy.** A position early in a game between equal players is close to a coin toss, and the label records only one toss.
2. **The rows of one game are not independent.** They share the game's result, as 1 or 0 by the side to move. Section 4.5 shows why this decides how the data must be split.
3. **One feature carries nothing.** `mobility`, the number of free directions at the ball, is constant in the rows (7 at the start of every move; only the empty board, not a row, has 8: [exercise 5.8](05-neural-networks.md#pen-and-paper)), so no model can learn a weight for it (section 4.4).

> [!NOTE]
> **How this was produced.** The 15 000 games were played on a rented cloud machine with 32 virtual CPUs, in 24 minutes of a block of 0.442 hours. The rows are not in the repository; the fitted model, its training log and its checks are (`learn/runs/g3-sanity/`). The exercises use another committed file with the same 15 features: 43 816 positions of 940 games among five hand-written bots, round 1 of the project's tournament of 2026-11-30 (`mobility` varies in a few of its rows) (`.ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz`, section 4.7).

## 4.2 Logistic regression and the log-loss

### 4.2.1 Intuition: a weighted vote turned into a probability

A linear evaluation adds up evidence into a sum that can be any number. The **sigmoid** squeezes the number line into the interval from 0 to 1, keeping the order and treating both players alike: a sum of 0 gives one half. Figure 4.1(a) shows its S shape.

How should we score a probability once the game is over? A forecaster who said "90% rain" on a dry day was wrong, but less wrong than one who said "99.9%". The **log-loss** punishes confident mistakes hard: it is the "surprise" of the outcome under the forecast, $-\ln$ of the probability the forecaster gave to what actually happened. Figure 4.1(b) shows the curves. Section 4.2.2 shows that this choice is what maximum likelihood gives.

![The sigmoid, and the log-loss against the squared error](figures/04-sigmoid-and-losses.svg)

*Figure 4.1.* (a) The sigmoid $\sigma(z)$, with the running example's value under the first linear learned evaluation marked. (b) The log-loss of a prediction $p$ when the label is 1 ($-\ln p$) and when it is 0 ($-\ln(1-p)$), and the squared error $(1 - p)^2$ of [chapter 2](02-evaluation-by-hand.md#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent) for a label of 1: the squared error never exceeds 1, however confident and wrong the prediction. Made with `python3 docs/book/figures/04-figures.py`.

### 4.2.2 The mathematics: the sigmoid, the likelihood and the gradient

**The logit and the sigmoid.** Logistic regression computes a **logit**, a weighted sum of the features plus a constant,

$$
z = \mathbf{w}^\top \mathbf{x} + w_0 = \sum_{j=1}^{n_f} w_j x_j + w_0,
$$

and turns it into a probability with the **sigmoid** (also called the logistic function):

$$
p = \sigma(z) = \frac{1}{1 + e^{-z}}.
$$

The constant $w_0$ is the **bias**: the logit of a position whose features are all 0. The parameters are $\theta = (w_0, w_1, \dots, w_{n_f})$.

**Four properties of the sigmoid**, each with its derivation:

1. *Range and order.* $e^{-z} > 0$, so the denominator exceeds 1 and $0 < \sigma(z) < 1$. As $z$ grows, $e^{-z}$ falls, so $\sigma$ increases. $\sigma(0) = 1/(1 + 1) = 1/2$.
2. *Symmetry.* $1 - \sigma(z) = \dfrac{1 + e^{-z} - 1}{1 + e^{-z}} = \dfrac{e^{-z}}{1 + e^{-z}}$; multiplying top and bottom by $e^{z}$ gives $\dfrac{1}{e^{z} + 1} = \sigma(-z)$. So if the logit for one player is $z$ and for the other $-z$, their probabilities add to 1, as zero-sum scores require ([section 2.1.2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores)).
3. *The inverse is the log-odds.* The **odds** of $p$ are $p/(1 - p)$. From (2), $\dfrac{\sigma(z)}{1 - \sigma(z)} = \dfrac{1/(1 + e^{-z})}{e^{-z}/(1 + e^{-z})} = e^{z}$, so $z = \ln\dfrac{p}{1 - p}$. The logit *is* the natural logarithm of the odds, which gives it its name. One more unit of feature $j$ adds $w_j$ to the logit and so multiplies the odds by $e^{w_j}$.
4. *The derivative.* By the chain rule, $\dfrac{d}{dz}(1 + e^{-z})^{-1} = -(1 + e^{-z})^{-2} \cdot (-e^{-z}) = \dfrac{e^{-z}}{(1 + e^{-z})^2} = \dfrac{1}{1 + e^{-z}} \cdot \dfrac{e^{-z}}{1 + e^{-z}}$, and by (2) the second factor is $1 - \sigma(z)$:

$$
\sigma'(z) = \sigma(z)\,\bigl(1 - \sigma(z)\bigr).
$$

**Chapter 2's logistic is the same function.** [Chapter 2](02-evaluation-by-hand.md#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent) wrote $p = 1/(1 + 10^{-f/K})$ for a score $f$ and a scale $K$. Since $10^{a} = e^{a \ln 10}$, this is $\sigma(z)$ with $z = f \ln 10 / K$: the score in points, rescaled into natural-log odds. With $K = 6000$ (`worked.py` example 4.1): the factor is ln 10 / 6000 = 0.000384, so the running example's fitted score of −475 is a logit of z = -0.18229, and sigma(z) = 0.4546, the probability chapter 2 found.

**Maximum likelihood.** Read the model as a probability model of the label: given $\mathbf{x}$, the label is a Bernoulli random variable that is 1 with probability $p = \sigma(z)$. The probability of observing label $y \in \{0, 1\}$ is then

$$
P(y \mid \mathbf{x}; \theta) = p^{\,y} (1 - p)^{1 - y},
$$

which is $p$ when $y = 1$ and $1 - p$ when $y = 0$. If the examples are independent, the probability of all the labels of the data set is the product, the **likelihood** of $\theta$:

$$
\mathcal{L}(\theta) = \prod_{i=1}^{m} p_i^{\,y_i} (1 - p_i)^{1 - y_i}, \qquad p_i = \sigma(\mathbf{w}^\top \mathbf{x}_i + w_0).
$$

The principle of **maximum likelihood** says: choose the parameters under which the observed data were most probable. The logarithm is increasing, so maximising $\mathcal{L}$ is the same as maximising $\ln \mathcal{L}$, which turns the product into a sum; and maximising a function is minimising its negative. Dividing by $m$ changes nothing about where the minimum is. So maximum likelihood minimises

$$
L(\theta) = -\frac{1}{m} \ln \mathcal{L}(\theta) = \frac{1}{m} \sum_{i=1}^{m} \ell(p_i, y_i), \qquad \ell(p, y) = -\bigl[\, y \ln p + (1 - y) \ln(1 - p) \,\bigr].
$$

This $\ell$ is the **log-loss**. It is also the **cross-entropy** $-\sum q \ln \hat{q}$ between the label's distribution $q = (y, 1 - y)$ over win and loss and the prediction $\hat{q} = (p, 1 - p)$; read that way it also covers the label 0.5 of a game cut off without a winner.

**The baseline.** A model that knows nothing predicts $p = 1/2$ everywhere and pays $\ell = -\ln \tfrac12 = \ln 2$ on every example, whatever the label: a coin, p = 0.5, costs ln 2 = 0.6931 (`worked.py` example 4.4). Any useful model must have an average log-loss below 0.6931 on new data.

**The log-loss in terms of the logit.** The trainer works with $z$, not $p$. By the definition, $\ln p = -\ln(1 + e^{-z})$, and by property (2) $\ln(1 - p) = \ln \dfrac{e^{-z}}{1 + e^{-z}} = -z - \ln(1 + e^{-z})$. Substituting,

$$
\ell = y \ln(1 + e^{-z}) + (1 - y)\bigl(z + \ln(1 + e^{-z})\bigr) = \ln(1 + e^{-z}) + z - yz = \ln(1 + e^{z}) - yz,
$$

where the last step uses $\ln(1 + e^{-z}) + z = \ln\bigl(e^{z}(1 + e^{-z})\bigr) = \ln(e^{z} + 1)$. This form never computes $\ln 0$, even for a huge $|z|$, which is why the project's trainer uses it (section 4.2.3).

**The gradient.** Differentiate $\ell = \ln(1 + e^{z}) - yz$ with respect to $z$:

$$
\frac{\partial \ell}{\partial z} = \frac{e^{z}}{1 + e^{z}} - y = \sigma(z) - y = p - y,
$$

since $e^{z}/(1 + e^{z}) = 1/(e^{-z} + 1)$. The logit depends on weight $j$ through $\partial z / \partial w_j = x_j$ (and $\partial z / \partial w_0 = 1$), so by the chain rule

$$
\frac{\partial \ell}{\partial w_j} = (p - y)\, x_j, \qquad \frac{\partial \ell}{\partial w_0} = p - y, \qquad \nabla_\theta L = \frac{1}{m} \sum_{i=1}^{m} (p_i - y_i)\, \tilde{\mathbf{x}}_i,
$$

where $\tilde{\mathbf{x}}_i = (1, x_{i1}, \dots, x_{in_f})$ is the feature vector with a 1 in front for the bias. The **gradient** $\nabla_\theta L$ is the vector of all the partial derivatives. In words: each example pushes the weights along its features, by its error $p - y$.

**Convexity.** Differentiate once more. In $\partial \ell / \partial w_j = (p - y)\, x_j$ only $p$ depends on the weights, and by the chain rule $\partial p / \partial w_k = \sigma'(z)\, x_k = p(1 - p)\, x_k$, so $\partial^2 \ell / \partial w_j \partial w_k = p(1 - p)\, x_j x_k$ (with $x_0 = 1$ for the bias): the $(j, k)$ entry of $p(1 - p)\, \tilde{\mathbf{x}} \tilde{\mathbf{x}}^\top$. Averaged over the examples, the matrix of second derivatives (the **Hessian**) of $L$ is $H = \frac{1}{m} \sum_i p_i (1 - p_i)\, \tilde{\mathbf{x}}_i \tilde{\mathbf{x}}_i^\top$. For any vector $\mathbf{v}$, $\mathbf{v}^\top H \mathbf{v} = \frac{1}{m} \sum_i p_i(1 - p_i) (\mathbf{v}^\top \tilde{\mathbf{x}}_i)^2 \ge 0$, so $H$ is positive semi-definite and $L$ is **convex**: it has no local minimum that is not a global one. Whatever method we use to go downhill cannot get stuck in a bad valley. Convexity does not promise that a minimum exists, though: if some weights separate the wins from the losses perfectly, the loss keeps falling as those weights grow (Exercise 4.9(c)), and only a penalty (section 4.6) restores a minimum. [Chapter 2](02-evaluation-by-hand.md#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent)'s coordinate descent on the squared error had no such guarantee.

**Why not the squared error?** [Chapter 2](02-evaluation-by-hand.md#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent) used $(y - p)^2$. With $p = \sigma(z)$ its derivative is $-2\,(y - p)\, p(1 - p)$. When the model is confidently wrong, say $y = 1$ and $p = 0.001$, the factor $p(1 - p)$ is about 0.001: the error that most needs correcting barely moves the weights, while the log-loss gradient is $p - y \approx -1$. And the squared error of a sigmoid is not convex in $z$ (Exercise 4.6).

**A worked example: the log-loss of one position.** Section 4.2.3 computes that the first linear learned evaluation gives the bot to move in the running example a probability of 0.0445 of winning. The bot lost, so $y = 0$ (`worked.py` example 4.4):

- the bot lost (y = 0): -ln(1 - 0.0445) = 0.0456, a small cost: the model was confident and right;
- had the bot won (y = 1): -ln(0.0445) = 3.1116, more than four times the coin's 0.6931;
- for comparison, the squared error would have been 0.0020 if lost and 0.9129 had it won.

**What an average log-loss means.** An average log-loss $\bar\ell$ is the negative logarithm of the *geometric mean* of the probabilities the model gave to what happened: $\bar\ell = -\frac{1}{m}\sum \ln q_i = -\ln\bigl(\prod q_i\bigr)^{1/m}$, where $q_i$ is $p_i$ if $y_i = 1$ and $1 - p_i$ if $y_i = 0$. So $e^{-\bar\ell}$ is that geometric mean (`worked.py` example 4.5): for the first linear learned evaluation's held-out log-loss of 0.639, exp(-0.6390) = 0.5278; for the coin, exp(-0.6931) = 0.5000. On a typical self-play position the model puts about 53% on what actually happens, against the coin's 50%.

> [!TIP]
> **Key idea.** Logistic regression is a linear score passed through the sigmoid. Maximum likelihood gives the log-loss $\ln(1 + e^{z}) - yz$, which is convex, and whose gradient is the error times the features: $(p - y)\,\tilde{\mathbf{x}}$.

### 4.2.3 Case study: the running example under the first linear learned evaluation

**The question.** The project's first linear learned evaluation (G3 in the project) was fitted once, by logistic regression, to the 642 008 rows of section 4.1.3. What does it say about the running example ([section 0.5](00-preface-and-the-game.md#05-the-running-example))?

**The method.** Three steps: compute the 15 features and the seal state, pick the weight set of that seal state from the model file, and compute $z = w_0 + \mathbf{w}^\top \mathbf{x}$ and $\sigma(z)$. The project's code does the last step in two functions:

Excerpt: `src/PaperSoccer/Learned.hs@84a9a61:177-191`

```haskell
modelScore :: Model -> B.Position -> Int
modelScore m p = round (max (negate cap) (min cap (1000 * uncurry (modelLogit m) (featureVector p))))
  where
    -- clamped before rounding, so a huge score cannot overflow 'Int'
    cap = fromIntegral leafCap :: Double

-- | The logit for the side to move, from the seal state and the feature
-- vector: the linear part (M1), plus the network's output for an MLP (N2).
modelLogit :: Model -> SealState -> [Int] -> Double
modelLogit m s xs = case mdNet m of
  Nothing -> v
  Just net -> v + netOutput net s xs
  where
    WeightSet b ws = weightSet m s
    v = b + sum (zipWith (\w x -> w * fromIntegral x) ws xs)
```

1. `modelScore` turns a position into the integer score the search uses at its leaves. From the inside out: `uncurry f (a, b)` is `f a b`; the logit is multiplied by 1000, clamped between `negate cap` and `cap` (100 000, as a `Double`) by `max` and `min`, and rounded.
2. `modelLogit` is read line by line in [Appendix B.6](appendix-b-reading-haskell.md#b6-let-where-and-local-definitions): the seal state's bias `b` plus the sum of weight times feature. A linear model has no network (`Nothing`).

So the leaf score is $\mathrm{round}(1000\, z)$; the factor only keeps three decimals of the logit in an integer, since the search only compares scores.

**The result.** The running example's seal state is **attacked**: the goal the bot attacks (the top one) can no longer be reached, while its own is open with at least three edge-disjoint paths (the count is capped at 3). Its features are

```text
progress centre mobility reply_best reply_average few_replies all_own_half own_goal_density
   0       -2      7         5            9            0            0              7
their_goal_density k_own k_attacked d_own d_attacked space space_parity
        15           3       0        6       0       156       0
```

The first nine are the features [chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example) computed by hand; $k$ and $d$ of the sealed goal are 0, as the code defines. The weight set "attacked" of the model file gives, term by term for the non-zero products (`worked.py` example 4.2):

- bias of the attacked set: -1.2055
- centre: 0.2060 x -2 = -0.4120
- reply_best: 0.3521 x 5 = 1.7603
- reply_average: -0.0273 x 9 = -0.2460
- own_goal_density: -0.0088 x 7 = -0.0615
- their_goal_density: -0.0203 x 15 = -0.3050
- k_own: -0.6499 x 3 = -1.9498
- d_own: -0.0510 x 6 = -0.3061
- space: -0.0022 x 156 = -0.3406

(Weights shown rounded, products from the exact ones; `mobility` has weight 0 and the other features are 0.) The sum is the logit, z = -3.0661, and the bot's win probability is p = 0.0445: odds of p / (1 - p) = 0.0466, about 1 to 21. The leaf score is -3066.

The linear loop's last champion (`it24`, section 4.8), trained from zero on the loop's own games, agrees (`worked.py` example 4.3): z = -2.8750, p = 0.0534. After the bot's actual move `N SW`, with the owner to move, the first linear learned evaluation gives the owner z = 3.1733, p = 0.9598 (Exercise 4.7), and the champion z = 2.6047, p = 0.9312.

**What it means.** First, the model had judged the game long before the blunder. From the sealing of the attacked goal, 72 passes in, it gave the bot between about 3% and 9% at every one of its moves (`worked.py` example 4.12 has the logits). The largest term, three ways into its own goal costing 1.9498 of logit, says that the owner still had an open target while the bot had none.

Second, the probability does not choose a move. Score each of the bot's 185 moves as a search of depth one would ([chapter 1](01-games-as-search.md#122-the-mathematics-minimax-negamax-and-the-horizon)): the first linear learned evaluation's score for the owner after the move, negated. 51 moves end the game at once (all losses, the attacked goal being sealed); of the other 134 the model ranks the safe move `SE S S E NE E NW` first, at −2658 (after it the owner's logit is z = 2.6576, p = 0.9345). But it puts the other 14 safe moves between 49th and 133rd, and the losing `N SW` 101st. Bots using the model find safe moves because their search examines the owner's replies.

> [!NOTE]
> **Run it yourself.** In GHCi over the library at the book pin (after the build described in [section 2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example), `cabal build lib:paper-soccer exe:bot-tune`, which [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) describes; a session starts in a few seconds). Run `cabal repl -v0 lib:paper-soccer` and type the lines below. Besides some warnings, it prints the seal state and features above, the two logits `-3.066073187704` and `-2.875019717239999`, the pair `(-3066,-2875)`, `185`, the ranks of the safe moves `[1,49,50,52,66,109,110,118,123,124,125,128,129,132,133]`, `51` (moves that end the game), `(-2658,[SE,S,S,E,NE,E,NW])` and `[101]` (the rank of `N SW`).

```text
import PaperSoccer.Board
import qualified PaperSoccer.Bitboard as B
import qualified PaperSoccer.Features as F
import qualified PaperSoccer.Learned as Ln
import qualified PaperSoccer.Ladder as L
import Data.List (sortOn)
toks <- fmap (words . unlines . drop 2 . lines) (readFile "test/fixtures/owner-trap-1.txt")
let dir t = [d | d <- [minBound .. maxBound :: Direction], show d == t] !! 0
let at n = either (error . show) id (B.replay Size10x8 (map dir (take n toks)))
let p = at 148
F.featureVector p
Right g3 <- Ln.readModel "learn/runs/g3-sanity/models/it02.json"
Right l24 <- Ln.readModel "learn/runs/linear/models/it24.json"
uncurry (Ln.modelLogit g3) (F.featureVector p)
uncurry (Ln.modelLogit l24) (F.featureVector p)
(Ln.modelScore g3 p, Ln.modelScore l24 p)
let Just (ms, _) = L.exhaustiveMoves (const False) 10000000 p
length ms
let safe = [[SE,S,W,NW],[SE,S,S,E,NE,N],[SE,S,S,E,NE,NW,E],[SE,S,S,E,NE,W,NE],[SE,S,S,E,NE,E,NW],[SE,S,S,E,NE,NE],[SE,S,S,E,NE,E,N],[SE,S,S,E,NE,E,NE,W],[SE,S,SW,NW],[SE,S,S,E,NE,E,NE,S],[SE,S,S,E,NE,E,E],[SE,S,S,E,NE,E,NE,SE,W],[SE,S,SW,W],[SE,S,SW,SE,SW,NW],[SE,S,SW,SE,S,NW]]
let ranked = sortOn (negate . fst) [(negate (Ln.modelScore g3 q), m) | (m, q) <- ms, B.ending q == Nothing]
[i | (i, (_, m)) <- zip [1 :: Int ..] ranked, m `elem` safe]
length [() | (_, q) <- ms, B.ending q /= Nothing]
head ranked
[i | (i, (_, m)) <- zip [1 :: Int ..] ranked, m == [N,SW]]
```

The trainer computes the summed log-loss in the form derived above:

Excerpt: `learn/train.py@84a9a61:66-68`

```python
def log_loss(z: np.ndarray, y: np.ndarray) -> float:
    """The summed cross-entropy of the logits z against the results y."""
    return float(np.sum(np.logaddexp(0.0, z) - y * z))
```

1. The function takes a vector of logits `z` and a vector of labels `y` (NumPy arrays: element-wise arithmetic on whole vectors).
2. `np.logaddexp(0.0, z)` is $\ln(e^0 + e^{z}) = \ln(1 + e^{z})$, computed without overflow for large $z$; minus $yz$ gives $\ell$ for every row, and `np.sum` adds them. It is the *sum*, not the mean; section 4.6 shows why that matters for the penalty.

## 4.3 Gradient descent and the learning rate

### 4.3.1 Intuition: walking downhill in fog

In fog on a hillside you cannot see the valley, but you can feel the slope: step where the ground falls most steeply, feel again, and stop when it is flat.

That is **gradient descent**. The hillside is the loss as a function of the parameters; the slope under your feet is the gradient; the length of your step is the **learning rate**. Too short a step takes forever; too long a step jumps over the valley, higher each time.

### 4.3.2 The mathematics: the update rule and its step size

**The rule.** Start from some $\theta^{(0)}$ (for us, all zeros) and repeat

$$
\theta^{(t+1)} = \theta^{(t)} - \eta\, \nabla_\theta L\bigl(\theta^{(t)}\bigr),
$$

where $\eta > 0$ is the **learning rate**. Each repetition is a **step**; one pass over all the training data is an **epoch** (here, with the full data in every step, a step is an epoch). Stop after a fixed number of steps, or when the loss stops falling.

**Why it goes downhill.** For a small vector $\boldsymbol{\delta}$, the first-order Taylor expansion gives $L(\theta + \boldsymbol{\delta}) \approx L(\theta) + \nabla L(\theta)^\top \boldsymbol{\delta}$. With $\boldsymbol{\delta} = -\eta \nabla L$, the change is $-\eta\, \lVert \nabla L \rVert^2$, negative unless the gradient is zero. No step of the same length decreases it more: by the Cauchy–Schwarz inequality, $\lvert \mathbf{a}^\top \mathbf{b} \rvert \le \lVert \mathbf{a} \rVert\, \lVert \mathbf{b} \rVert$, every step $\boldsymbol{\delta}$ of length $r$ changes the approximation by $\nabla L^\top \boldsymbol{\delta} \ge -\lVert \nabla L \rVert\, r$, with equality only when $\boldsymbol{\delta}$ points along $-\nabla L$. "Small" is the catch: the approximation holds only for steps short compared with how fast the slope changes.

**The step size on a quadratic.** Take the simplest valley, $L(w) = \tfrac{c}{2} w^2$ with curvature $c = L''(w) > 0$ and minimum at $w = 0$. The gradient is $c w$, so a step gives $w \leftarrow w - \eta c w = (1 - \eta c)\, w$. After $t$ steps, $w^{(t)} = (1 - \eta c)^t w^{(0)}$, which goes to 0 if and only if $\lvert 1 - \eta c \rvert < 1$, that is

$$
0 < \eta < \frac{2}{c}.
$$

With $c = 4$ and $w^{(0)} = 1$ (`worked.py` example 4.7): at eta = 0.1, factor 0.6, and after 3 steps w = 0.216 (slow but sure); at eta = 0.25, factor 0.0, the minimum in one step ($\eta = 1/c$ is ideal); at eta = 0.45, factor -0.8, the iterate jumps from side to side but closes in; at eta = 0.55, factor -1.2, and after 3 steps w = -1.728: it diverges. Near a minimum $\theta^\ast$ every smooth loss looks like a quadratic, $L(\theta) \approx L(\theta^\ast) + \tfrac12 (\theta - \theta^\ast)^\top H (\theta - \theta^\ast)$, whose gradient is $H(\theta - \theta^\ast)$, so a step multiplies $\theta - \theta^\ast$ by $I - \eta H$. Along an eigenvector of $H$ ([Appendix A.7](appendix-a-mathematics.md#a7-eigenvalues-of-a-symmetric-matrix)) with eigenvalue $\lambda_k > 0$, that is multiplication by $1 - \eta \lambda_k$: the one-dimensional case with $c = \lambda_k$. Every component shrinks if and only if $\eta < 2/\lambda_k$ for every $k$: $\eta$ must be below $2/\lambda_{\max}$, for the largest eigenvalue of the Hessian, the largest curvature among all directions.

**The curvature of logistic regression.** At $\theta = 0$ every $p_i = 1/2$, so the Hessian of section 4.2.2 is $\frac14 \cdot \frac{1}{m}\sum_i \tilde{\mathbf{x}}_i \tilde{\mathbf{x}}_i^\top$. Its diagonal entry for feature $j$ is $c_j = \frac14 \mathbb{E}[x_j^2]$, the average of $x_j^2$ over the data times one quarter. A feature with large values makes the valley steep in its direction. Section 4.4 shows what this does to the project's features. Why at $\theta = 0$? Because the curvature is largest there: $p(1 - p) \le \tfrac14$ for every $p$, so for every θ and every direction $\mathbf{v}$, $\mathbf{v}^\top H(\theta) \mathbf{v} = \frac1m \sum_i p_i(1 - p_i) (\mathbf{v}^\top \tilde{\mathbf{x}}_i)^2 \le \mathbf{v}^\top H(0)\, \mathbf{v}$. A learning rate below $2/\lambda_{\max}$ of $H(0)$ is therefore safe at every point of the descent, not only at its start.

**A worked example: one step by hand.** Take two positions from the running example's game and one feature, the best reachable end point (`reply_best`): the running example itself, $x_1 = 5$, the bot lost, $y_1 = 0$; and the position after `N SW`, $x_2 = 10$, the owner won, $y_2 = 1$. The model is $z = b + w x$, starting from $b = w = 0$, with $\eta = 0.1$ (`worked.py` example 4.6).

1. At zero both predictions are $\sigma(0) = 0.5$; the loss at zero is $\ln 2$ = 0.6931.
2. The errors are $p_1 - y_1 = 0.5$ and $p_2 - y_2 = -0.5$. The gradient: $\partial L/\partial b = \tfrac12(0.5 - 0.5) = 0$ and $\partial L/\partial w = \tfrac12(0.5 \cdot 5 - 0.5 \cdot 10) = -1.25$, so the gradient is dL/db = 0.000, dL/dw = -1.250.
3. The step: $b \leftarrow 0 - 0.1 \cdot 0$, $w \leftarrow 0 - 0.1 \cdot (-1.25)$, so the new weights are b = 0.000, w = 0.125.
4. The new logits are $0.125 \cdot 5$ and $0.125 \cdot 10$: 0.625 and 1.250; the new probabilities 0.6514 and 0.7773.
5. The new loss is $\tfrac12\bigl(-\ln(1 - 0.6514) - \ln 0.7773\bigr)$ = 0.6528, down from 0.6931.

The step raised both predictions, because both features are positive. The second position is now better predicted, the first worse. The next gradient is dL/db = 0.2143, dL/dw = 0.5149: the bias now wants to go *down* to bring the first prediction back. Exercise 4.9 takes the second step, and asks what happens with $\eta = 1$ instead of 0.1, and where this descent ends (the answer is surprising: nowhere).

**Newton's method.** Gradient descent uses only the slope. If the curvature is known, we can do better: on the quadratic above, the step $\eta = 1/c$ reaches the minimum at once. In many dimensions, minimise the second-order Taylor model $L + \mathbf{g}^\top\boldsymbol{\delta} + \tfrac12\boldsymbol{\delta}^\top H \boldsymbol{\delta}$ (with $\mathbf{g} = \nabla L$): its gradient $\mathbf{g} + H\boldsymbol{\delta}$ vanishes at $\boldsymbol{\delta} = -H^{-1}\mathbf{g}$. This is **Newton's method**,

$$
\theta \leftarrow \theta - H^{-1} \nabla_\theta L,
$$

a gradient step whose matrix "learning rate" scales each direction by its own curvature. Near the minimum it converges in a handful of iterations, but each costs about $n^3$ operations for $n$ parameters: trivial for 16, impossible for millions. So the project fits its linear model by Newton's method and its network ([chapter 5](05-neural-networks.md#55-stochastic-and-mini-batch-gradient-descent-and-adam)) by gradient descent.

### 4.3.3 Case study: how the project's trainer fits

**The question.** The trainer must fit one logistic regression for each of the four seal states, on up to about 650 000 rows, reproducibly, in seconds.

**The method.** The trainer (`learn/train.py`, NumPy only) standardises the features (section 4.4), then runs Newton's method with a safeguard, on the log-loss plus an L2 penalty (section 4.6):

Excerpt: `learn/train.py@84a9a61:71-101`

```python
def fit(x: np.ndarray, y: np.ndarray, l2: float) -> tuple[float, np.ndarray, float]:
    """The L2 logistic regression of y on x: (bias, weights for the raw
    features, the length of the standardised weights). A feature that is
    constant in x gets weight 0."""
    mean, sd = x.mean(axis=0), x.std(axis=0)
    live = sd > 1e-9
    a = np.column_stack([np.ones(len(y)), (x[:, live] - mean[live]) / sd[live]])
    pen = np.full(a.shape[1], l2)
    pen[0] = 1e-6  # only so that a state with one result only stays finite

    def loss(w: np.ndarray) -> float:
        return log_loss(a @ w, y) + 0.5 * float(np.sum(pen * w * w))

    w = np.zeros(a.shape[1])
    now = loss(w)
    for _ in range(100):
        p = 1.0 / (1.0 + np.exp(-np.clip(a @ w, -500, 500)))
        grad = a.T @ (p - y) + pen * w
        hess = (a * (p * (1 - p))[:, None]).T @ a + np.diag(pen)
        step = np.linalg.solve(hess, grad)
        t = 1.0
        while (new := loss(w - t * step)) > now and t > 1e-10:
            t /= 2
        if new >= now:
            break
        w, gain, now = w - t * step, now - new, new
        if gain < 1e-12 * max(1.0, now):
            break
    weights = np.zeros(x.shape[1])
    weights[live] = w[1:] / sd[live]
    return float(w[0] - weights @ mean), weights, float(np.linalg.norm(w[1:]))
```

1. `fit` takes the features `x` (one row per position), the labels `y` and the penalty `l2`, and returns the bias, the weights for the *raw* features, and the length of the standardised weights (the training log records it).
2. `live` marks the features whose standard deviation exceeds $10^{-9}$. `a` is the design matrix: a column of ones, then the live features standardised (section 4.4).
3. `pen` is `l2` for every weight and $10^{-6}$ for the bias (Exercise 4.8 says why). `loss(w)` is the summed log-loss plus $\tfrac12 \sum_j \text{pen}_j w_j^2$.
4. From zero weights, at most 100 iterations: the predictions `p` (logits clipped to ±500 so `np.exp` cannot overflow); the summed gradient plus the penalty's `pen * w`; the Hessian $\sum_i p_i(1 - p_i)\, \mathbf{a}_i \mathbf{a}_i^\top$ plus the penalty's diagonal (`(a * (p * (1 - p))[:, None])` multiplies each row of `a` by its $p_i(1 - p_i)$); the Newton step, by solving $H\,\text{step} = \text{grad}$.
5. A **line search**: halve the step while the loss would rise; stop if even a tiny step does not help, or when the gain is below $10^{-12}$ of the loss.
6. The last three lines undo the standardisation (section 4.4): raw weights, 0 for a dead feature, and the matching bias.

**The result.** The fit converges in a few iterations. The project's tests check that it is the minimum: at the returned weights, the gradient of the penalised loss is zero to $10^{-4}$ (Exercise 4.14 runs that test). The trainer also sorts the rows by seed before fitting and runs NumPy's linear algebra on one thread, so the same data give the same model file, byte for byte, on any machine.

**What it means.** For a convex problem with 16 parameters per seal state, Newton's method is the right tool: no learning rate, an exact minimum. Gradient descent earns its place when the model is too large for a Hessian: [chapter 5](05-neural-networks.md#52-the-multilayer-perceptron)'s network.

## 4.4 Feature scaling

### 4.4.1 Intuition: one step size for all directions

Imagine a valley that is a long, narrow trench: steep across, nearly flat along. The steepest direction points mostly across, and a step small enough not to overshoot across is far too small to make progress along: the walker zigzags and crawls.

Features on very different scales make exactly such a trench. Our `space` ranges up to 255; its parity is 0 or 1. Changing the weight of `space` by 0.01 moves the logit by up to 2.55; changing the parity weight by 0.01 moves it by at most 0.01. The loss curves tens of thousands of times more sharply in one direction than the other (section 4.4.2 measures it). A common scale makes the valley round.

### 4.4.2 The mathematics: standardisation and its inverse

**Standardisation.** For each feature $j$, let $\mu_j$ and $\sigma_j$ be its mean and standard deviation over the training rows. The **standardised** feature is

$$
x'_j = \frac{x_j - \mu_j}{\sigma_j},
$$

with mean 0 and standard deviation 1 over those rows. Then $\mathbb{E}[x_j'^2] = \mathrm{Var}(x'_j) + (\mathbb{E}[x'_j])^2 = 1$, so at $\theta = 0$ the diagonal curvature of section 4.3.2 is $\tfrac14$ for *every* standardised feature, and the largest safe learning rate is of the same order for all of them. (Correlated features can still make the Hessian's largest eigenvalue exceed its diagonal entries; scaling helps, it does not guarantee.)

**The project's numbers.** On the committed bot-game rows of section 4.1.3 (`worked.py` example 4.8; 43816 rows):

| Feature | mean, sd | curvature $c_j = \tfrac14 \mathbb{E}[x_j^2]$ | largest stable $\eta$ alone, $2/c_j$ |
|---|---|---|---|
| `space` | 211.62, 58.12 | 1.204e+04 | 0.0001661 |
| `k_own` | 2.50, 1.02 | 1.821 | 1.098 |
| `space_parity` | 0.74, 0.44 | 0.184 | 10.87 |

One learning rate must be stable for `space`, so below 0.0001661; at that rate the parity weight moves more than four orders of magnitude slower than it could. After standardisation every diagonal curvature is $\tfrac14$, the largest eigenvalue of $H(0)$ is 1.109, so any rate below $2/1.109 = 1.80$ is safe, and a learning rate of 1 works (Exercise 4.13 tries both).

**Mapping the weights back.** A model fitted on standardised features computes

$$
z = b' + \sum_j w'_j \,\frac{x_j - \mu_j}{\sigma_j} = \Bigl(b' - \sum_j \frac{w'_j \mu_j}{\sigma_j}\Bigr) + \sum_j \frac{w'_j}{\sigma_j}\, x_j .
$$

This is a linear model in the raw features with

$$
w_j = \frac{w'_j}{\sigma_j}, \qquad b = b' - \sum_j w_j \mu_j .
$$

So the same predictions can be written either way, and the engine never needs to know the means and standard deviations: the trainer writes raw weights to the model file. These are the last lines of `fit` above: `weights[live] = w[1:] / sd[live]` and `w[0] - weights @ mean`.

**A worked example.** The running example has `space` = 156. Standardised with the bot-game rows' mean and standard deviation (`worked.py` example 4.8): (156 - 211.62) / 58.12 = -0.96, about one standard deviation below the average position: the running example is late in its game. (The trainer uses its own training rows, which are not committed.)

**A constant feature** ($\sigma_j = 0$) cannot be standardised and only shifts every logit alike, as the bias does; the trainer drops it (`live`) and gives it weight 0.

**Scaling and the penalty.** The penalty of section 4.6, $\tfrac{\lambda}{2}\sum_j w_j^2$, would on raw features punish small-valued features (which need large weights) most. On standardised features every weight is "logit per standard deviation", and the penalty treats all alike.

### 4.4.3 Case study: the features as the trainer sees them

**The question.** Do the project's features need scaling, and what happens to a feature that cannot be scaled?

**The method.** Look at the ranges of the 15 features and at what the fitted models did with them (the project's feature guide, `docs/learned-features.md`).

**The result.**

- The ranges differ by more than two orders of magnitude: parity is 0 or 1, the path counts 0 to 3, distances up to 20, densities up to about 45, `space` up to 255.
- `mobility` is 7 in every training row (the empty board, with 8, is not among them), so `live` drops it and every model gives it weight 0 (the running example's sum has no `mobility` term, although its value is 7).
- The weights in the model file are raw, so they cannot be compared directly. In the running example, `space`'s weight of −0.002183 looks negligible, yet times 156 it contributes −0.3406, more than `d_own`'s −0.0510 times 6.

**What it means.** Scaling serves the optimiser and the penalty; the family of functions is the same. To *read* a linear model, compare contributions for real positions, as in section 4.2.3.

> [!WARNING]
> **Pitfall: a feature that never varies in the training data.** `mobility` varies at the leaves of the search, but rows are taken at the start of a move, where it is constant, so the model learned nothing about it ([section 5.7.3](05-neural-networks.md#573-case-study-the-training-log-of-the-from-scratch-run): nor did the network). Check the spread of every feature *in the training data* before fitting.

## 4.5 Training, validation and test sets

### 4.5.1 Intuition: an exam with questions you have seen

An exam set from the homework rewards memorising it. So machine learning keeps three piles of examples. The **training set** is the homework: the model is fitted to it. The **validation set** is the practice exam: we use it to make choices about the model, such as how strong the penalty should be or when to stop training. The **test set** is the final exam, used once, at the end. Once a choice has been made by looking at a set, that set no longer gives an unbiased score.

A subtler trap: an exam question that is a near copy of a homework question. The positions of one game are such near copies.

### 4.5.2 The mathematics: held-out estimates, cross-validation and leakage

**Why the training loss is optimistic.** Let $\hat\theta$ minimise the training loss $L_{\text{train}}$. For a fixed $\theta$, the average loss over independent examples is an unbiased estimate of the risk $R(\theta)$. But $\hat\theta$ was chosen to make *these* examples' loss small, noise included, so $L_{\text{train}}(\hat\theta)$ is typically below $R(\hat\theta)$; the difference is the **generalisation gap**. An example that played no part in choosing $\hat\theta$ gives an unbiased estimate of $R(\hat\theta)$.

**Three sets.** Split the data at random into a training set, a validation set and a test set (for example 80%, 10%, 10%).

1. Fit the parameters $\theta$ on the training set.
2. Choose everything else, the **hyperparameters** (the penalty $\lambda$, the learning rate, the number of epochs, the features, the model family), by the loss on the validation set.
3. Report the loss of the final model on the test set, once.

**Cross-validation.** With little data, a single validation set is small and its loss noisy. **$k$-fold cross-validation** splits the training data into $k$ parts (**folds**) of nearly equal size. For each fold $f = 1, \dots, k$, fit on the other $k - 1$ folds and compute the loss $L_f$ on fold $f$. The cross-validation estimate is the average,

$$
\mathrm{CV} = \frac{1}{k} \sum_{f=1}^{k} L_f ,
$$

in which every example is held out exactly once. It costs $k$ fits. Choose the hyperparameter with the lowest $\mathrm{CV}$, then refit on all the training data. A common choice is $k = 5$ or $10$.

**Groups and leakage.** All of this assumes independent examples. Our rows come in **groups**: the about 44 rows of a game share its result, and they share most of their drawn lines and therefore many feature values. If the split is by row, most held-out rows have siblings from the same game in the training set, with the same label. A model that has learned something specific to that game, rather than to paper soccer, is then rewarded on the held-out rows too. This is **leakage**: information about the held-out labels reaching the fit through a path the real use of the model will not have. (A bot meets new games, not new positions of old games.) The cure is to split **by group**: every row of a game goes to the same side. For cross-validation this is **grouped $k$-fold**, with folds made of whole games.

Grouping has a second effect: rows from 100 held-out games carry roughly the information of 100 games, not of thousands of positions, so the held-out loss varies between splits more than a row count suggests. ([Section 3.5.2](03-measuring-strength.md#352-the-mathematics-the-percentile-bootstrap) meets the same effect in matches.)

**A worked example: which games are held out.** The project's trainer holds out one game in ten, chosen by a fixed hash of the game's seed (excerpt below). Among the seeds 100000 to 100029, the held-out one is 100011 alone; of the 5 000 seeds 100000 to 104999 of the first iteration, 494 of 5000 (`worked.py` example 4.9), close to the intended 10%.

### 4.5.3 Case study: how the project held data out, and what it could not hold out

**The question.** How did the project measure its linear model on data it had not seen, and how trustworthy was that measurement?

**The method.** The trainer holds out 10% of the games, whole:

Excerpt: `learn/train.py@84a9a61:56-63`

```python
def held_out(seeds: np.ndarray) -> np.ndarray:
    """Which rows belong to held-out games: a fixed hash of the seed. Not the
    seed modulo ten: the openings are chosen by the seed modulo small numbers."""
    h = seeds.astype(np.uint64) * np.uint64(0x9E3779B97F4A7C15)
    h ^= h >> np.uint64(32)
    h *= np.uint64(0xBF58476D1CE4E5B9)
    h ^= h >> np.uint64(29)
    return h % np.uint64(HELD_OUT) == 0
```

1. The function maps each row's seed to `True` (held out) or `False`. Every row of a game has the game's seed, so a game is held out whole.
2. The comment explains why not simply "seed modulo 10": the openings of the self-play games are chosen from the seed modulo small numbers, so a held-out set of "seeds ending in 0" would hold out particular openings, not a random tenth of the games.
3. The next four lines mix the bits of the seed: multiply by a large odd constant (unsigned 64-bit integers, which wrap around), fold the high half onto the low one with an exclusive or (`^`) of a right shift (`>>`), and again. Nearby seeds give unrelated answers. A game is held out when the hash is divisible by `HELD_OUT`, 10.

The loss of the fitted model on those games is the **held-out log-loss**. There was no validation set for the linear model, since no hyperparameter was chosen by data: the penalty was fixed at 10 in advance. ([Chapter 5](05-neural-networks.md#572-the-mathematics-weight-decay-and-early-stopping)'s network trainers keep one.)

The real **test set** was games: the control matches and the final tournament of section 4.8, on seeds outside the training range 100000–499999, which the trainer enforces by refusing any other row.

**The result.**

- The first linear learned evaluation's held-out log-loss was **0.639**, against 0.693 for a coin.
- The linear loop (section 4.8) fitted 25 models, each on a *window*, the games of the three latest iterations (fewer for the first two; Figure 4.2). After iteration 0 the held-out loss stayed between 0.62 and 0.65, and in several iterations it is *below* the training loss: in iteration 24, 0.62337 against 0.62987.
- The self-play games repeated themselves. With a deterministic search and only about 60 seeded openings, about 65% of an iteration's games were different, and as few as 39% of a window's, so held-out games were sometimes copies of training games: the record calls the held-out loss "a little optimistic". Four random opening moves instead of two (from iteration 19) made 94–96% different.
- Even the test games were not wholly new. The final tournament's 47 openings all occur among the loop's self-play starts and acceptance matches: fair for comparing bots, but "not a test on unseen ones".

![Training and held-out log-loss of the linear loop, iterations 0 to 24](figures/04-loop-losses.svg)

*Figure 4.2.* The mean log-loss of each of the linear loop's 25 models on its training rows and on its held-out rows (10% of the games, by seed). The vertical lines mark the loop's changes of setting (iterations 12 and 19). From `learn/runs/linear/log.csv`; made with `python3 docs/book/figures/04-figures.py`.

**What it means.** A held-out loss below the training loss is not a miracle. The held-out games are a different 10%, a little easier or harder to predict; with about 1 400 of them per window, and fewer distinct ones, that variation is larger than the generalisation gap. A rough count shows by how much. For a maximum-likelihood fit of $k$ parameters to $m$ rows, the expected gap in mean log-loss is about $k/m$ (Akaike's argument): $64/500\,000 \approx 0.0001$ here. The held-out mean over about 1 400 games varies from window to window by about $s/\sqrt{1400}$, where $s$ is the spread of one game's mean loss; even $s = 0.1$ gives 0.003, more than twenty times the gap. The difference in iteration 24, 0.0065, is of that second size. Exercise 4.13 shows the other side on the committed bot-game rows: split by game, the held-out loss is above the training loss in every split and varies between splits; split by row, the two are nearly equal. The row split looks more precise and is less honest.

> [!WARNING]
> **Pitfall: comparing losses across different data.** The held-out log-loss of iteration 24 (0.62337) is lower than that of iteration 0 (0.65219). That does not show that the later model is better: each was measured on held-out games of its *own* window, played by a different champion, with different openings. A loss can only be compared between models evaluated on the *same* rows. In the record's words, it "depends on the games of the window, so it says nothing about strength".

> [!WARNING]
> **Pitfall: leakage through siblings.** Splitting positions at random, rather than games, puts siblings of every held-out position into the training set. The project split by the game's seed from the start. Repeated games are a second, quieter path: two games with the same seed-chosen opening, played by the same deterministic bot, are the same game, and a split by seed cannot separate them. Only more varied games (more random opening moves) closed that path.

## 4.6 Overfitting, the bias–variance trade-off and L2 regularisation

### 4.6.1 Intuition: the stiff ruler and the wet noodle

Draw a curve through noisy points. A stiff ruler misses the bends but barely changes on a fresh scatter; a wet noodle passes through every point, and on a fresh scatter its wiggles are in the wrong places. The first error is **bias**: the model family cannot express the truth. The second is **variance**: the fitted model depends too much on the particular sample. Fitting the noise of the training data, so that the model does worse on new data, is **overfitting**.

Or keep the noodle and charge it for every bend, so it bends only where the data insist: **regularisation**.

### 4.6.2 The mathematics: a decomposition and a penalty

**The bias–variance decomposition.** The clean version is for a real-valued target and the squared error. Suppose $Y = f(\mathbf{x}) + \varepsilon$, where $f$ is the true function and the noise $\varepsilon$ has mean 0 and variance $\sigma_\varepsilon^2$ and is independent of everything else. A training set $D$ is drawn at random and gives a fitted function $\hat f_D$. Fix a point $\mathbf{x}$ and write $f = f(\mathbf{x})$, $\hat f = \hat f_D(\mathbf{x})$ and $\bar f = \mathbb{E}_D[\hat f]$, the average prediction over training sets. Then

$$
Y - \hat f = \underbrace{(Y - f)}_{\varepsilon} + (f - \bar f) + (\bar f - \hat f).
$$

Square and take the expectation over the noise and over $D$. The three cross terms vanish:

- $\mathbb{E}[\varepsilon (f - \bar f)] = (f - \bar f)\,\mathbb{E}[\varepsilon] = 0$, since $f - \bar f$ is a constant;
- $\mathbb{E}[\varepsilon (\bar f - \hat f)] = \mathbb{E}[\varepsilon]\,\mathbb{E}[\bar f - \hat f] = 0$, since the new example's noise is independent of the training set;
- $\mathbb{E}[(f - \bar f)(\bar f - \hat f)] = (f - \bar f)\,(\bar f - \mathbb{E}_D[\hat f]) = 0$, by the definition of $\bar f$.

What is left is

$$
\mathbb{E}\bigl[(Y - \hat f)^2\bigr] = \underbrace{\sigma_\varepsilon^2}_{\text{noise}} + \underbrace{(f - \bar f)^2}_{\text{bias}^2} + \underbrace{\mathbb{E}_D\bigl[(\hat f - \bar f)^2\bigr]}_{\text{variance}} .
$$

The noise is the floor no model can go below. A simpler family usually has more bias and less variance; a richer one the reverse. The best family for a given amount of data balances the two, and more data lowers the variance, so it shifts the balance towards richer families. The log-loss has no decomposition this clean, but the same three sources of error are at work: in our problem the noise is large (the coin-like label), and section 4.6.3 shows both bias and variance.

**L2 regularisation.** Add to the loss a penalty on the size of the weights:

$$
L_\lambda(\theta) = L(\theta) + \frac{\lambda}{2} \sum_{j=1}^{n_f} w_j^2 .
$$

The **strength** $\lambda \ge 0$ is a hyperparameter. The bias $w_0$ is usually not penalised: shifting every logit by a constant is not a sign of fitting noise. The penalty's gradient is $\lambda w_j$, so a gradient step becomes

$$
w_j \leftarrow w_j - \eta\Bigl(\frac{\partial L}{\partial w_j} + \lambda w_j\Bigr) = (1 - \eta\lambda)\, w_j - \eta \frac{\partial L}{\partial w_j},
$$

which shrinks every weight by the factor $1 - \eta\lambda$ before the usual step; hence its other name, **weight decay**. A weight survives only if the data keep pushing it out.

**The penalty as a prior.** If before seeing data we believe each weight is normal with mean 0 and variance $1/\lambda$ (density proportional to $e^{-\lambda w_j^2 / 2}$), Bayes' rule says the posterior density of θ is proportional to likelihood times prior, $\mathcal{L}(\theta) \prod_j e^{-\lambda w_j^2 / 2}$: the weights' priors are independent, so their densities multiply, and the bias gets a flat prior, which is why it is not penalised. Taking $-\ln$ turns the product into a sum, the unknown normalising constant into $+\,\text{const}$, and each factor into $\frac{\lambda}{2} w_j^2$: the negative log of the posterior is $-\ln \mathcal{L}(\theta) + \frac{\lambda}{2}\sum_j w_j^2 + \text{const}$. Minimising the penalised *summed* log-loss gives the most probable weights after the data (the **maximum a posteriori** estimate).

**Sum or mean?** The trainer penalises the *summed* log-loss, $\sum_i \ell_i + \frac{\lambda}{2}\lVert\mathbf{w}\rVert^2$. Dividing by the number of rows $m$ gives the mean loss plus $\frac{\lambda}{2m}\lVert\mathbf{w}\rVert^2$, so the effective strength per row is $\lambda / m$: the prior counts for little when there are many rows and for much when there are few. This is exactly the Bayesian behaviour: plentiful data overrule the prior.

**A worked example.** The trainer uses $\lambda = 10$. In the first linear learned evaluation's data, the four seal states had very different numbers of rows (`worked.py` example 4.10):

| Seal state | Rows | $\lambda / m$ |
|---|---|---|
| neither goal sealed | 597 721 | `10 / 597721 = 1.67e-05` |
| own goal sealed | 20 868 | `10 / 20868 = 4.79e-04` |
| attacked goal sealed | 21 641 | `10 / 21641 = 4.62e-04` |
| both goals sealed | 1 778 | `10 / 1778 = 5.62e-03` |

(The row counts include the 10% held out, which the fit does not see, so the true values are about a ninth larger.) The penalty is 336 times stronger, per row, in the endgame state than in the common one.

### 4.6.3 Case study: variance in the endgame, bias in the middle game

**The question.** Where did the project's linear models overfit, and where were they too simple?

**The method.** Compare two models fitted on different games: the first linear learned evaluation and the linear loop's last champion (section 4.8). Where the two fits disagree, the weights are mostly variance.

**The result.**

- **Where data are plentiful, the fits agree.** With both goals open (over 90% of the rows), each path into the own goal costs about 0.4 of logit (−0.40 in the first linear learned evaluation, −0.46 in the champion) and each path into the attacked goal gains (+0.25 and +0.17). Both models found, from game results alone, the rule that [chapter 2](02-evaluation-by-hand.md#253-case-study-candidate-c-and-the-goal-access-search)'s goal-access evaluation wrote by hand.
- **Where data are scarce, they contradict each other.** With both goals sealed, only 1 778 rows (0.28% of the first linear learned evaluation's data), the weight of `space_parity` has opposite signs (`worked.py` example 4.11): its 0.6687, odds times exp(0.6687) = 1.95, against the champion's -0.6753, odds times exp(-0.6753) = 0.51. One model says an odd number of free segments doubles the side to move's odds, the other that it halves them. At most one can be right; the disagreement is variance, the noodle following the noise. In the training log the both-sealed state's standardised weights are also the longest: 1.97505 against 0.65085 with both goals open.
- **Chapter 2's four-game fit** ([section 2.6.3](02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation)) showed the extreme: ten weights fitted to four games reached the thousands.
- **Bias.** The loop under three settings and the first linear learned evaluation all ended at about the same strength (section 4.8): "a linear model on these 15 features seems to end here". More and more varied data did not help, so the limit is the model family: bias. [Chapter 5](05-neural-networks.md)'s network is the next step.

**What it means.** Overfitting is a property of a model *and the amount of data in each region of the input*: the same 16 weights are a stiff ruler with 600 000 rows and a noodle with 1 778. The penalty cannot create information the data lack.

> [!WARNING]
> **Pitfall: reading noise as knowledge.** A fitted weight is an estimate with an error bar the model file does not show. Before interpreting it, ask how many rows determined it, and whether another fit agrees. Here: 1 778 rows, and no.

## 4.7 Calibration and AUC

### 4.7.1 Intuition: a forecaster's two virtues

A forecaster can be good in two ways. **Calibration**: of all the days on which they said "70% rain", it rained on about 70%. **Discrimination**: they say high numbers on the days it rains and low numbers on the days it does not. "30%" every day, where it rains 30% of the time, is calibrated and useless; "99%" on rainy days and "98%" on dry ones discriminates perfectly and is badly calibrated. The log-loss rewards both; we measure them separately to see which is missing.

A bot's search needs mainly discrimination: the better position must score higher. A reported probability needs calibration too.

### 4.7.2 The mathematics: reliability tables, the ROC curve and the AUC

**Calibration.** A model is **calibrated** if, among all examples to which it gives probability $q$, the share with label 1 is $q$: $P(y = 1 \mid p = q) = q$ for every $q$. To check it on data, sort the examples into **bins** by their prediction (for example ten bins of width 0.1), and for each bin compare the mean prediction with the share of label 1. The table of these pairs is a **reliability table**; plotted, a **reliability diagram**. A calibrated model lies on the diagonal.

**Maximum likelihood is calibrated on average.** At the minimum of the unpenalised log-loss, the derivative with respect to the bias is zero: $\partial L / \partial w_0 = \frac1m \sum_i (p_i - y_i) = 0$, so $\frac1m\sum_i p_i = \frac1m\sum_i y_i$. The mean prediction equals the mean label on the training data, whatever the features. That is the reason the trainer leaves the bias almost unpenalised. Calibration within each bin is not guaranteed; on new data from another distribution, not even the average is.

**The ROC curve.** Choose a threshold $t$ and call every example with $p \ge t$ a predicted win. The **true positive rate** $\mathrm{TPR}(t)$ is the share of actual wins ($y = 1$) predicted as wins; the **false positive rate** $\mathrm{FPR}(t)$ the share of actual losses predicted as wins. As $t$ falls from above 1 to 0, both rates rise from 0 to 1. The curve of $\mathrm{TPR}$ against $\mathrm{FPR}$ is the **ROC curve** (receiver operating characteristic, a name from radar). A useless model's curve is the diagonal.

**The AUC.** The **area under the ROC curve** has a direct meaning:

$$
\mathrm{AUC} = P\bigl(p_{+} > p_{-}\bigr) + \tfrac12 P\bigl(p_{+} = p_{-}\bigr),
$$

where $p_{+}$ is the prediction for a randomly chosen positive example (label 1) and $p_{-}$ for a randomly chosen negative one, drawn independently. Why: sort the examples by decreasing prediction and lower the threshold past them one by one. A negative moves the curve right by $1/n_0$ ($n_0$ negatives), a positive moves it up by $1/n_1$ ($n_1$ positives). Now compute the area by horizontal strips instead of vertical ones. When a positive is passed, the curve stands at an FPR equal to the share of negatives scored above it. The curve only goes up and to the right, so the strip of height $1/n_1$ from there to the right edge, $\mathrm{FPR} = 1$, lies under the curve, and its width, $1 - \mathrm{FPR}$, is the share of negatives scored *below* this positive. These strips tile the area under the curve. Summed over the positives, that is the probability that a random positive outscores a random negative. (Where scores tie, the curve moves diagonally and the area counts each tied pair as one half.) On data, count the pairs:

$$
\mathrm{AUC} = \frac{1}{n_1 n_0} \sum_{i:\,y_i = 1} \; \sum_{k:\,y_k = 0} \Bigl( [\,p_i > p_k\,] + \tfrac12 [\,p_i = p_k\,] \Bigr),
$$

with $[\cdot]$ equal to 1 when the condition holds and 0 otherwise. (This is the Mann–Whitney statistic divided by the number of pairs.) An AUC of 0.5 is a coin; 1 is perfect separation; 0 is perfect separation the wrong way round.

**What AUC ignores.** The AUC depends only on the *order* of the predictions. Any increasing transformation of them, for example doubling every logit, leaves it unchanged, while it can ruin the calibration. So the AUC measures discrimination alone; the reliability table measures calibration; the log-loss measures both.

**A worked example by hand.** Four positions of the running example's game, with the first linear learned evaluation's logits: the first two moves (the bot to move at the start, $z = 0.0792$, it lost; then the owner, $z = -0.0458$, the owner won), and the running example and the position after it ($z = -3.0661$, the bot, lost; $z = 3.1733$, the owner, won). The positives are the owner's two positions. The four pairs (positive, negative):

1. owner's first, $-0.0458$, against the bot's first, $0.0792$: wrong order, 0;
2. owner's first, $-0.0458$, against the running example, $-3.0661$: right, 1;
3. owner's last, $3.1733$, against the bot's first: right, 1;
4. owner's last against the running example: right, 1.

So $\mathrm{AUC} = 3/4$: four positions, AUC = 0.75 (`worked.py` example 4.12). Over all 52 move starts of the game, the AUC over the game is 0.9423 and the log-loss over the game 0.3135. Split in two: the log-loss of the 24 moves before the bot's attacked goal was sealed is 0.6183, little better than a coin, and that of the 28 moves after, 0.0522. Once the goal was sealed the model was almost certain, and right; before, it knew little.

### 4.7.3 Case study: two checks of the first linear learned evaluation

**The question.** Is the first linear learned evaluation calibrated, and how well does it discriminate, on its own kind of data and on data of another kind?

**The method.** Two checks.

1. **On its own held-out games.** The project's sanity check (`learn/signs.py`) asked whether the model had learned that a sealed own goal is good and a sealed attacked goal bad, comparing its mean prediction with the actual share of wins on the held-out positions of each state.
2. **On other bots' games.** The book's own check: the model's log-loss, AUC and reliability table on the 43 816 committed positions of 940 games among five hand-written bots, computed with `worked.py` example 4.13 (and Exercise 4.12).

**The result.** On its own held-out games, the model is well calibrated in both sealed states:

| Held-out positions | Rows | Mean prediction | Share won |
|---|---|---|---|
| own goal sealed | 2 212 | 0.970 | 0.977 |
| attacked goal sealed | 2 294 | 0.039 | 0.034 |

On the bot games, where the side to move won a share of 0.5030 of the positions, the three linear models compare as follows:

| Model | Log-loss | AUC |
|---|---|---|
| the first linear learned evaluation | 0.5958 | 0.7246 |
| the linear loop's last champion | 0.5951 | 0.7196 |
| the loop's first model (iteration 0) | 0.6404 | 0.6243 |

and its reliability table (Figure 4.3):

| Predicted | Positions | Mean prediction | Share won |
|---|---|---|---|
| 0.0–0.1 | 4543 | 0.044 | 0.082 |
| 0.1–0.2 | 303 | 0.149 | 0.165 |
| 0.2–0.3 | 1388 | 0.264 | 0.336 |
| 0.3–0.4 | 2463 | 0.347 | 0.331 |
| 0.4–0.5 | 10869 | 0.467 | 0.466 |
| 0.5–0.6 | 15099 | 0.538 | 0.523 |
| 0.6–0.7 | 1517 | 0.640 | 0.711 |
| 0.7–0.8 | 2252 | 0.760 | 0.694 |
| 0.8–0.9 | 871 | 0.820 | 0.672 |
| 0.9–1.0 | 4511 | 0.960 | 0.921 |

![Reliability diagram of the first linear learned evaluation on the bot-game positions](figures/04-calibration-g3.svg)

*Figure 4.3.* The first linear learned evaluation's reliability diagram on 43 816 positions of games among five hand-written bots: for each bin of width 0.1, the mean predicted probability against the share of those positions won by the side to move; the numbers are the positions in some of the bins. Made with `python3 docs/book/figures/04-figures.py`.

**What it means.**

- **Calibrated on its own games, overconfident on these.** In the middle bins, which hold most positions, the model is close to the diagonal. At both ends it is too confident (0.082 won where it predicted 0.044): 0.921 won against 0.960 predicted, and 0.672 against 0.820 in the 0.8–0.9 bin. A possible reading (ours): a weak bot loses positions that look won to a model trained on equal players.
- **A lower loss on other data is not a better model.** The log-loss on the bot games, 0.5958, is *lower* than the model's held-out log-loss on its own kind of games, 0.639. These are other games (many between unequal bots), so the comparison is the pitfall of section 4.5.3. The project would not *train* on these rows; we use them, on purpose, to measure models on games of another kind.
- **The two fitted models are close, the loop's first model is not.** On the same rows the comparison is fair: the first linear learned evaluation and the loop's champion differ by 0.0007 in log-loss and 0.005 in AUC, while the loop's first model, fitted to the games of a bot that searched with zero weights, is far behind on both.
- Chapter 2 used the AUC to ask from which move on a feature separated wins from losses ([section 2.4.3](02-evaluation-by-hand.md#243-case-study-the-battle-test-of-2026-11-30)).

> [!NOTE]
> **Run it yourself.** `python3 docs/book/tools/worked.py 4.13` reads the committed file of bot-game positions with the Python standard library and prints every number of this section in about a second.

## 4.8 A piecewise model: one weight set per seal state

### 4.8.1 Intuition: different rules for different situations

A player's judgement changes when the situation changes in kind. With both goals open the race is about paths; with the attacked goal sealed you can only hope the opponent gets stuck; with both sealed the game is a counting puzzle.

A single weighted sum cannot express "this feature is good in one situation and bad in another": its weight has one sign. The project used four weighted sums, and the seal state chooses one.

### 4.8.2 The mathematics: a linear model per region

**The model.** Let $s \in \{\text{neither}, \text{own}, \text{attacked}, \text{both}\}$ be the seal state of a position. Each state has its own bias and weights, $(b_s, \mathbf{w}_s)$, and

$$
z = b_s + \mathbf{w}_s^\top \mathbf{x}, \qquad p = \sigma(z).
$$

The model is linear within each state and **piecewise linear** over the whole input. It has `4 x (15 + 1) = 64` parameters.

**It is still logistic regression.** Define one-hot indicators $e_k = 1$ if $s = k$ and 0 otherwise, and the extended feature vector with 64 entries, $(e_k, e_k x_1, \dots, e_k x_{15})$ for each of the four $k$. Then $z = \sum_k (b_k e_k + \mathbf{w}_k^\top e_k \mathbf{x})$ is an ordinary linear model in the extended features, with **interaction features** $e_k x_j$. Everything of sections 4.2–4.7 applies unchanged.

**It fits as four separate problems.** Each row touches only the parameters of its own state, so the loss splits:

$$
\sum_{i=1}^{m} \ell_i = \sum_{k} \; \sum_{i:\, s_i = k} \ell\bigl(\sigma(b_k + \mathbf{w}_k^\top \mathbf{x}_i),\, y_i\bigr),
$$

and the penalty splits the same way. The $k$-th inner sum depends only on $(b_k, \mathbf{w}_k)$, so minimising the total means minimising each inner sum separately: four independent logistic regressions, one per state, on that state's rows. That is how the trainer does it: a loop over the four states, each calling `fit` on its own rows.

**Information moved into the state.** In the state "attacked", the attacked goal's $k$ and $d$ are 0 in every row, so their weights are 0 (a constant feature, section 4.4). The information moved into the choice of weight set, above all its bias. The four biases of the first linear learned evaluation (`worked.py` example 4.14): 0.460 for neither goal sealed, 4.942 for the own goal sealed, -1.206 for the attacked goal sealed, -7.043 for both. The biases differ by up to 12 logits between states, far more than the features usually move the logit with both goals open: from −1.26 to +0.78 for nine bot-game rows in ten (the 5th to 95th percentile; section 4.4.2's rows). But a bias cannot be read alone. Within a sealed state the features move the logit by several logits: with both goals sealed they add between +0.26 and +9.51, largely cancelling that state's bias. A weight set is read as bias and weights together.

**The price.** The common state keeps over 90% of the rows, the endgame 0.28% (section 4.6.3). A piecewise model trades bias (one sign for every situation) for variance (too few rows in the rare pieces).

### 4.8.3 Case study: the linear learned evaluation, from the first fit to the final tournament

**The question.** With the learned evaluation inside the same search, could a bot play at least as well as the trap-aware search (`strong`) and, as a stretch, better than level 4, the goal-access search (`search-access`), the best bot before the study?

**The method.**

1. **The first linear learned evaluation.** Fit once to the rows of section 4.1.3, check the known signs (section 4.7.3), then play a **control match** at 200 000 positions per move, 60 games against each of three reference bots, on seeds never used for training.
2. **The linear loop.** Start from zero weights and repeat: play 5 000 games of the current model against itself, fit a new model to the last three iterations' games, and keep it if it beats the current one in a 100-game match ([chapter 6](06-self-play.md#63-self-play-and-the-generation-loop) explains this loop, [its acceptance gate and its champions](06-self-play.md#64-the-acceptance-gate-and-the-champion)). Control matches against fixed reference bots measure progress; stop after three in a row without a gain. 25 iterations were run; we call the last champion (`it24`) the linear loop's last champion.
3. **The final tournament.** Both learned bots against the six hand-written ones, on 47 openings, both colours, by node count and on a 1-second clock.

Strength is in **Elo** ([chapter 3](03-measuring-strength.md#32-elo-and-the-expected-score)): higher is stronger, and an interval of a difference that contains 0 does not separate two bots.

**The result.**

- **The fit and the checks.** Held-out log-loss 0.639; the known signs were learned, and the path counts got the expected signs although the hand-written weights the games came from ignored goal access.
- **The control match.** The first linear learned evaluation won 131 of 180 games: 35 of 60 against the goal-access search, 44 of 60 against the trap-aware search, 52 of 60 against the guard-only bot (`ab-guard:4`), which anchors the scale at 0. That is +314 Elo (+250 to +384).
- **The loop from zero** rose to about the level of the goal-access search within six iterations and stayed there. Its control results, +236 to +282 Elo, overlap widely: the curve is flat.
- **The final tournament, by node count:** the first linear learned evaluation was the strongest of all eight bots, at +285 (+245 to +331), and the loop's champion second, at +242 (+206 to +279), against +229 for the goal-access search. The champion was +133 Elo above the trap-aware search (+99 to +169): the primary goal was met. Its lead over the goal-access search, +13 (−24 to +54), was within the noise. It was 44 Elo above the champion (+3 to +89 by the record's summary), and 57 above the goal-access search (+15 to +99).
- **On the 1-second clock** the two learned bots could not be told apart.

**What it means.**

- **A loss is not a strength.** The champion's held-out log-loss was lower than the first linear learned evaluation's (0.62337 against 0.639), yet it played 44 Elo weaker by node count. The losses were measured on different games, and on the same games (section 4.7.3) they differ by less than a thousandth. A bot needs to rank the positions its search compares, so the project judged models by play.
- **The data, not only the model, made the difference.** The first linear learned evaluation and the champion have the same 15 features and the same 64-parameter form. Only their training games differed. [Chapter 8](08-diagnosing-a-model.md#85-learning-curves-does-more-data-help) returns to the question of which data teach a model most.
- **What it took.** In the record's words: "Fifteen hand-made features, 64 linear weights and six iterations of about 5 000 games." The project then asked whether a non-linear model on the same features could pass the linear ceiling: [chapter 5](05-neural-networks.md)'s network.

> [!NOTE]
> **How this was produced.** The loop's self-play ran on a rented cloud machine in blocks of 1.83, 4.60 and 1.16 hours (after a discarded first attempt of 1.78),; the final tournament ran on the project's 4-core development machine. Every model, training log, control and tournament file is committed (`learn/runs/`, `.ai/specs/research/2026-12-learned-eval/`); the self-play rows are not. Replaying the tournament takes about 6 hours; its Elo is recomputed from the committed games in seconds ([chapter 3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model)).

## Key takeaways

- Supervised learning fits a model family to labelled examples by minimising a loss; success is a small loss on examples the model has not seen.
- Logistic regression passes a linear logit through the sigmoid. Maximum likelihood gives the log-loss, $\ln(1 + e^{z}) - yz$: convex, with gradient $(p - y)\,\tilde{\mathbf{x}}$. A coin scores $\ln 2 = 0.6931$.
- Gradient descent steps against the gradient; the learning rate must stay below $2/c$ for the steepest curvature $c$. Standardised features make one learning rate fit all directions. Newton's method uses the curvature itself and suits small convex problems such as the project's.
- Hold data out by *group*: the rows of one game share its result. A held-out loss can be compared only between models measured on the same rows.
- Overfitting depends on the data per region: the same 16 weights are stable with 600 000 rows and contradictory with 1 778. L2 regularisation shrinks weights, most where rows are few.
- Calibration (do the probabilities mean what they say?) and AUC (does the order separate wins from losses?) are different virtues; the log-loss mixes both.
- The project's linear learned evaluation, 64 parameters in four seal states, gives the running example's bot a 4.45% chance, and was the strongest bot of its final tournament by node count. A lower loss did not mean a stronger bot: models were judged by play.

## Exercises

### Check yourself

**Exercise 4.1.** Why is the log-loss of a model on its own training rows an optimistic estimate of its log-loss on new games?

<details><summary>Answer</summary>

Because the parameters were chosen to make exactly those rows' loss small, noise included. A fixed model's average loss on random examples is unbiased; the fitted model is not fixed with respect to its training rows.

</details>

**Exercise 4.2.** A model predicts 0.503 for every position of the bot-game file of section 4.7.3. What are its calibration (on average) and its AUC?

<details><summary>Answer</summary>

On average it is perfectly calibrated: the side to move won a share of 0.5030 of these positions. Its AUC is 0.5: every pair of a win and a loss is a tie, counted as one half. It has no discrimination.

</details>

**Exercise 4.3.** Why did the project hold out whole games rather than a random 10% of the positions?

<details><summary>Answer</summary>

The rows of a game share its result and many feature values. Held-out positions with siblings in the training set would be predicted partly from that game's own rows (leakage), so the held-out loss would be optimistic and would look more precise than it is.

</details>

**Exercise 4.4.** Why does every linear model of the project give `mobility` the weight 0?

<details><summary>Answer</summary>

The rows are taken at the start of a move, where `mobility` is 7 (only the empty board, which is not a row, has 8; [exercise 5.8](05-neural-networks.md#pen-and-paper) proves it). A constant feature has standard deviation 0; the trainer drops it before the fit (its effect, a constant shift of the logit, belongs to the bias) and writes 0.

</details>

**Exercise 4.5.** The held-out log-loss of the linear loop fell from 0.65219 at iteration 0 to 0.62337 at iteration 24. Does that show the bot got stronger?

<details><summary>Answer</summary>

No. Each loss was measured on held-out games of its own window, played by a different champion with different openings; losses on different rows cannot be compared. Strength was measured by play, and the control matches showed a flat curve after iteration 5.

</details>

### Pen and paper

**Exercise 4.6.** (a) Show that $\sigma'(z) = \sigma(z)(1 - \sigma(z))$ and that $\partial \ell / \partial z = p - y$ for the log-loss $\ell = -[y \ln p + (1 - y)\ln(1 - p)]$, by the chain rule through $p$ (not through the form $\ln(1 + e^{z}) - yz$). (b) Show that the Hessian of the mean log-loss is positive semi-definite. (c) Show that for $p = \sigma(z)$ the squared error $(y - p)^2$ is not convex in $z$.

**Exercise 4.7.** The position after the bot's move `N SW` has seal state "own" for the owner, and features $(0, -3, 7, 10, 31, 0, 0, 15, 7, 0, 3, 0, 6, 154, 0)$ in the order of section 4.1.3. The weight set `own` of the first linear learned evaluation (`learn/runs/g3-sanity/models/it02.json`, rounded to four places) is

```text
bias 4.9422; weights -0.1543 -0.1107 0 -0.1963 0.0341 0.5994 0.5071 -0.0076 0.0518 0 0.3457 0 -0.4005 -0.0005 -0.3389
```

Compute the logit term by term, the owner's win probability and the log-loss of this position (the owner won).

**Exercise 4.8.** (a) Show that at the minimum of the unpenalised log-loss of a logistic regression with a bias, the mean prediction equals the mean label. (b) The trainer penalises the bias with $10^{-6}$. Why at all? Consider a seal state whose rows all have $y = 1$.

**Exercise 4.9.** Continue the worked example of section 4.3.2. (a) Take the second step with $\eta = 0.1$ from $b = 0$, $w = 0.125$ and compute the new loss. (b) Start again from zero with $\eta = 1$ and take two steps. What happens to the loss? (c) Show that the loss on these two positions has no minimum: find parameters with a loss below any $\varepsilon > 0$. What would L2 regularisation change? Relate this to [chapter 2](02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation)'s four-game fit.

**Exercise 4.10.** The first six move starts of the running example's game have logits under the first linear learned evaluation $0.0792, -0.0458, 0.1454, -0.1546, 0.2647, -0.1792$; the bot was to move at the first, third and fifth, and the owner won the game. Compute the six probabilities, the AUC and the mean log-loss. What does the result say about the model in the opening?

### With the code

**Exercise 4.11.** After the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) (`cabal build lib:paper-soccer exe:bot-tune`, as in [section 2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)), run the GHCi session of section 4.2.3. Then compute the features and the first linear learned evaluation's logit of the position after the safe move `SE S S E NE E NW` (`B.replay Size10x8 (map dir (take 148 toks) ++ [SE,S,S,E,NE,E,NW])`) and check `worked.py` example 4.3. Which features differ from the position after `N SW`, and how much of the difference in the logit does each explain?

**Exercise 4.12.** Write a NumPy script that reads `.ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz` (gzip CSV with a header; the columns `seal`, 0 to 3 for neither, own, attacked, both; the 15 features from `progress` on; and the label `result`, last) and a linear model file (JSON: `sets.<state>.bias` and `sets.<state>.weights`), and prints its log-loss, its AUC (ties counted half) and its reliability table with ten bins. Run it on the three models of section 4.7.3 (`learn/runs/g3-sanity/models/it02.json`, `learn/runs/linear/models/it24.json`, `learn/runs/linear/models/it00.json`) and check the numbers of the chapter. Which bins of the loop's first model are furthest from the diagonal?

**Exercise 4.13.** On the same file, fit the piecewise model of section 4.8 (64 parameters) by gradient descent on the *mean* log-loss: 64 columns (a 0/1 bias column and 15 feature columns per seal state), each non-bias column standardised on the training rows (constant ones left as they are), $\eta = 1$, 300 steps, from zero. A game is identified by the first three columns (`a`, `b`, `seed`). Hold out 20% (a) of the games and (b) of the rows, each for five random splits, and print the training and held-out log-losses. Then fit once more on raw features with $\eta = 10^{-4}$ and $10^{-5}$. Explain the results with sections 4.4 and 4.5. (Under a minute.)

**Exercise 4.14.** Run the trainer's tests, `python3 learn/test_loop.py Train` (NumPy only, a few seconds). Read `test_the_fit_is_the_minimum` in `learn/test_loop.py` and explain, with section 4.3.3, why the expression it checks must be zero at the minimum, and why it multiplies the raw weights by the standard deviations.

## Sources

| Claim | Source |
|---|---|
| The features, the seal state; the logit, leaf score and cap | `src/PaperSoccer/Features.hs:71-121`, `src/PaperSoccer/Learned.hs:145-191`, `.ai/specs/2026-12-01-learned-eval-bot.md:56-57` |
| Rows at the start of a move, labels 1, 0, 0.5; seed ranges | `.ai/specs/2026-12-01-learned-eval-bot.md:63-73` |
| The trainer: Newton's method, L2 = 10, bias 1e-6, held-out hash, seed range, one thread; its tests | `learn/train.py:1-101`, `learn/test_loop.py:174-200` |
| Block R1: 15 000 games, 0.442 h; 14 616 games, 642 008 rows; held-out 0.639; coin 0.693; `mobility` 0; 1 778 rows (0.28%); −0.40, +0.25 | `.ai/specs/research/2026-12-learned-eval/README.md:208-234` |
| Rows per state and weight norms (1.97505, 0.65085) | `learn/runs/g3-sanity/log.csv:2` |
| The sealed-state check: 2 212, 2 294; 0.970/0.977, 0.039/0.034 | `learn/runs/g3-sanity/signs.txt:1-6` |
| The weights of the three linear models | `learn/runs/g3-sanity/models/it02.json`, `learn/runs/linear/models/it24.json`, `learn/runs/linear/models/it00.json` |
| Feature ranges, `space` at its cap, reading raw weights, state biases | `docs/learned-features.md:13-143` |
| Control match: 131 of 180, 35/44/52, +314 (+250 to +384) | `.ai/specs/research/2026-12-learned-eval/README.md:236-252` |
| The loop: +236 to +282, flat; 5 000 games, 100-game gate; held-out 0.62–0.65; repeated games 65%, 39%, 94–96%; block hours; the linear ceiling | `.ai/specs/research/2026-12-learned-eval/README.md:259-335` |
| Training and held-out losses per iteration (0.65219, 0.62987, 0.62337) | `learn/runs/linear/log.csv:1-26` |
| Final tournament: openings, +285, +242, +229, differences; weights learned (−0.46, +0.17; −0.68 and +0.67); answer to Q1; 6 hours to replay | `.ai/specs/research/2026-12-learned-eval/README.md:342-457` |
| The bot-game rows: 940 games, 43 816 positions; epochs chosen by validation; `result` "kept for reference only" | `.ai/specs/research/2026-12-13-a-more/README.md:206-230`, `.ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz`, `src/PaperSoccer/SelfPlay.hs:724-732` |
| The running example: 148 passes, 185 moves, 15 safe moves | `test/fixtures/owner-trap-1.txt`, `test/fixtures/tactics.txt:3` |
| Features, logits and move ranks of the running example; logits of every move start | derived: the GHCi session of section 4.2.3 at the pin |
| Every hand computation and the bot-game measures | derived: `worked.py` examples 4.1–4.14 |
| Largest eigenvalue of $H(0)$, 1.109, on the standardised bot-game rows | derived: NumPy `eigvalsh` on the rows of `worked.py` example 4.8 |
| Gap $k/m \approx 0.0001$; window spread 0.003 | derived: section 4.5.3's 64 parameters, half a million rows and 1 400 games |
| Feature parts of the logit per seal state (−1.26 … +0.78; +0.26 … +9.51) | derived: `learn/runs/g3-sanity/models/it02.json` on the rows of `worked.py` example 4.8 |
| Figures 4.1–4.3 | derived: `python3 docs/book/figures/04-figures.py` |
