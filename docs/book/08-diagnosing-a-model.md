# Chapter 8. Diagnosing a learned model

**Prerequisites:** chapters [3](03-measuring-strength.md) (win rates, the bootstrap, decision rules), [4](04-supervised-learning.md) (log-loss, held-out sets, AUC), [5](05-neural-networks.md) (the released network) and [6](06-self-play.md) (Monte Carlo value targets, self-play); [chapter 7](07-representations.md) (features) is helpful, not required. From your courses: variance and expectation, conditional expectation, the chain rule.
**Reading time:** about 1 hour 15 minutes, plus 1 hour for the exercises.

## Learning objectives

After this chapter you can:

- explain why a model trained on game results cannot reach a log-loss of zero, and estimate the *noise ceiling* of a data set from the spread of its positions' true values;
- separate the spread of true values from binomial noise in repeated playouts, and say what fraction of a label is signal;
- compute Kendall's rank correlation (tau-a and tau-b) by hand, relate it to the AUC, and say when a rank measure is the right one;
- use playouts as ground truth, and say what such a truth depends on;
- describe teacher–student training (distillation) and test whether a teacher is worth learning from before paying for it;
- design a move-ranking diagnostic with a split-half noise ceiling and read its verdict;
- read a learning curve (here, two or three points of one) and a paired comparison of two fits, and decide whether more data is worth its cost;
- explain auxiliary training targets, and why a target the network learns well can still make the main output worse.

## Summary

A learned model can fall short because its labels are too noisy, its inputs miss what matters, its data are too few, or it learns the wrong thing. Diagnosis asks which, with measurements cheaper than the cure. This chapter teaches six such measurements on the project's released network. *Label noise* sets a floor under any model's loss, a *noise ceiling*; playing positions out many times showed that early positions do have values, which the network barely sees. *Rank correlation*, Kendall's tau, measures what a search needs from an evaluation: the right order of moves, not the right values. *Playouts* give a ground truth for both, and a deeper search can *teach* a *student* network if it is sharper; early, it was sharper only where it could prove a win. A *move-ranking* study then found that neither the network nor its deep search orders early moves the way the playouts do. *More data* helped a little, almost all of it late in the game; *extra training targets* made the model slightly worse. On the running example the network puts all 15 safe moves among its top 35 of 134; the first linear learned evaluation scored them worse than chance. Most verdicts are negative, and each is taught as a result.

## 8.1 Label noise and the noise ceiling

The project's network predicts, for a position, the probability that the side to move wins ([section 6.1](06-self-play.md#61-reinforcement-learning-learning-from-consequences)). By mid-December 2026 it was the strongest bot the project had ([chapter 5](05-neural-networks.md#510-what-the-network-bought)), and the project wanted more. Figure 8.1 shows the order in which it asked what to fix; the sections of this chapter follow it.

```mermaid
flowchart TD
  Q0["Are early positions decided?<br/>(playouts, 8.1)"] --> Q1["Is a deeper search a sharper teacher?<br/>(step 0, 8.3)"]
  Q1 --> Q2["Does the model order early moves right?<br/>(move ranking, 8.4)"]
  Q1 --> Q3["Does more data help?<br/>(8.5)"]
  Q1 --> Q4["Do extra targets help?<br/>(8.6)"]
  Q2 --> N["Next: where does the bot lose?<br/>(chapter 9)"]
  Q3 --> N
  Q4 --> N
```

*Figure 8.1.* The diagnosis of the released network, 12–14 December 2026, as a chain of questions. Each box is a research note with its own decision rule; [chapter 9](09-where-does-the-bot-lose.md) takes up the last arrow.

### 8.1.1 Intuition: grading a forecaster by single days

Imagine judging a weather forecaster by one day only. On a day when the true chance of rain was 70%, a perfect forecaster says "70%", and it rains or it does not. Either way the forecaster is "wrong" by 30 or 70 points. No forecaster, however good, can do better on that day, because the day itself is uncertain. That uncertainty is **label noise**: the label (rain or not) is a random draw from the truth, not the truth itself.

A game result is such a label. From an early position, thirty or forty more complete moves follow, each of which can go either way. The result tells us who won *this time*, not how good the position was. A model fitted to results learns, at best, the probability of winning, and even a model that knew that probability exactly would still be "wrong" on every single game by the amount the game was uncertain. The best achievable loss is not zero; it is a **floor** set by the noise in the labels, and we call how far a model can go the **noise ceiling** (a floor for a loss, a ceiling for a score: the same limit seen from two sides).

A model near the floor can be improved only by better labels; a model far above it, by a better model. If every model scores about the same, either all are near the floor or all miss the same thing; to tell which, we need the floor.

### 8.1.2 The mathematics: true values, label variance and the floor

**The true value and the label.** Fix the policy that plays (both sides, as in self-play). For a position $s$ let $v(s)$ be the probability that the side to move wins: the value function $v_\pi(s)$ of [section 6.1.2](06-self-play.md#612-the-mathematics-agent-environment-reward-return-and-value), with the subscript dropped (not chapter 1's minimax value). A label $y$ from one game through $s$ is a Bernoulli variable with mean $v(s)$: $y = 1$ with probability $v(s)$, else 0. Its conditional variance is $v(s)(1 - v(s))$.

**Splitting the variance of the labels.** Over a set of positions, $y$ varies for two reasons: positions differ in $v$, and each label is a coin flip around its $v$. The law of total variance (from your probability course: $\mathrm{Var}(y) = \mathrm{Var}(E[y \mid s]) + E[\mathrm{Var}(y \mid s)]$) gives

$$
\mathrm{Var}(y) = \underbrace{\mathrm{Var}\bigl(v(s)\bigr)}_{\text{signal}} + \underbrace{E\bigl[v(s)(1 - v(s))\bigr]}_{\text{noise}} .
$$

Since $y$ is 0 or 1 with mean $\bar v = E[v(s)]$, the left side is also $\bar v (1 - \bar v)$. The **share of signal** in a label is the first term divided by the left side, $\mathrm{Var}(v)/(\bar v(1-\bar v))$. Write $\sigma_v$ for the standard deviation of the true values, $\sigma_v^2 = \mathrm{Var}(v)$; we call $\sigma_v$ the **spread** (the subscript keeps it apart from the sigmoid $\sigma$). (The project's notes call it "tau"; this book keeps $\tau$ for Kendall's tau of section 8.2.)

**The floor of the log-loss.** For one position with true value $v$, the expected log-loss of a prediction $q$ is

$$
\ell(q; v) = -v \ln q - (1 - v) \ln (1 - q).
$$

[Section 6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise) showed (with its $q$ for the truth and $\hat v$ for the prediction) that this is smallest at $q = v$. Its value there is the **binary entropy**

$$
H(v) = -v \ln v - (1 - v) \ln (1 - v).
$$

Subtracting, the loss of any $q$ is the floor plus a non-negative gap:

$$
\ell(q; v) = H(v) + \Bigl[ v \ln \tfrac{v}{q} + (1 - v) \ln \tfrac{1 - v}{1 - q} \Bigr].
$$

(Expand the bracket: $v \ln v - v \ln q + (1-v)\ln(1-v) - (1-v)\ln(1-q) = -H(v) + \ell(q; v)$, so the two sides agree.) The bracket is the **Kullback–Leibler divergence** of $q$ from $v$; it is zero only at $q = v$. Averaging over positions,

$$
E[\ell] = \underbrace{E\bigl[H(v(s))\bigr]}_{\text{noise floor}} + \underbrace{E\bigl[\mathrm{KL}(v(s) \,\Vert\, q(s))\bigr]}_{\text{what a better model can remove}} .
$$

A model's held-out log-loss estimates the left side. Only the second term can be reduced by a better model on the same labels.

**Worked example (`worked.py` example 8.3).** A coin, $v = 0.5$, has $H = \ln 2 = $ 0.6931: the log-loss of any prediction on a truly balanced position is at least that. A position worth $v = 0.7$ has $H(0.7) = -0.7 \ln 0.7 - 0.3 \ln 0.3 = $ 0.6109. Suppose half the early positions were worth 0.342 and half 0.658 (the mean 0.5 plus or minus a spread of 0.158; we will meet this number in section 8.1.3). A perfect model scores $H(0.342) = H(0.658) = $ 0.6424 on them; a model that always says 0.5 scores $\ln 2 = 0.6931$. The difference, 0.0508, is all that a perfect evaluation could gain there, and it is the second term above for the coin-like model: that model pays $\ell(0.5; v) = -v \ln 0.5 - (1-v) \ln 0.5 = \ln 2$ whatever $v$ is, so by the decomposition its KL term is $\ln 2 - H(v)$, here $0.6931 - 0.6424 = $ 0.0508, which is also $0.342 \ln\frac{0.342}{0.5} + 0.658 \ln\frac{0.658}{0.5}$.

**Measuring the spread with playouts.** We cannot see $v(s)$, but we can estimate it: play the position out $n$ times with the same policy and count the wins, $\bar y = (\text{wins})/n$. Then $E[\bar y \mid s] = v$ and $\mathrm{Var}(\bar y \mid s) = v(1-v)/n$ (the binomial model of [section 3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error)). Over many positions the observed $\bar y$ vary for both reasons again:

$$
\mathrm{Var}(\bar y) = \sigma_v^2 + E\bigl[v(1 - v)\bigr]/n .
$$

To remove the second term we need $E[v(1-v)]$, which we cannot see either. But $\bar y(1-\bar y)$ estimates it, with a known bias. For one position,

$$
E[\bar y(1 - \bar y) \mid s] = E[\bar y \mid s] - E[\bar y^2 \mid s] = v - \Bigl(v^2 + \frac{v(1-v)}{n}\Bigr) = v(1 - v)\Bigl(1 - \frac1n\Bigr) = v(1-v)\,\frac{n-1}{n},
$$

using $E[\bar y^2] = (E[\bar y])^2 + \mathrm{Var}(\bar y)$. So $v(1-v)/n = E[\bar y(1-\bar y)]/(n-1)$, and an estimate of the spread is

$$
\hat\sigma_v^2 = \widehat{\mathrm{Var}}(\bar y) - \frac{\overline{\bar y(1-\bar y)}}{n - 1},
$$

the sample variance of the observed win rates minus their average $\bar y(1-\bar y)$ divided by $n - 1$ (set to 0 if negative). The first term alone would mistake playout noise for real differences: with $n = 24$ playouts, a position worth exactly 0.5 still shows a standard deviation of $\sqrt{0.25/24} = $ 0.102.

> [!TIP]
> **Key idea.** A label is the truth plus noise. The noise sets a floor under every model's loss; only the distance above the floor can be removed by a better model. Repeated playouts measure the truth's spread once the binomial noise is subtracted.

### 8.1.3 Case study: are early positions decided?

**The question.** [Chapter 7](07-representations.md#733-case-study-the-offline-comparison-of-2026-12-11) compared the 15 designed features with a richer description of the board (the "node matrix"). Along the way it measured held-out log-loss by the move's place in the game, on 1 400 self-play games of the window that trained the released network: the tenth of the games the training loop itself had held out. The models: a linear model of the 15 features refitted on the same games (*the linear model*); a network of the released shape refitted on them (*the refitted network*, 64 hidden units; the note's *model A*); its twin with 128 units (*the wider refitted network*); and a richer-input network. With $k$ the number of a *searched move* in its game, that is a complete move chosen by the search, counting both sides' moves, from 0 after the four random opening moves (a coin scores 0.6931):

| searched move $k$ | rows | linear | wider refitted network | richer input |
|---|---|---|---|---|
| 0–4 | 6 621 | 0.6945 | 0.6913 | 0.6935 |
| 5–9 | 6 523 | 0.6946 | 0.6934 | 0.6970 |
| 10–19 | 12 949 | 0.6972 | 0.6920 | 0.6942 |
| 20–29 | 12 302 | 0.6789 | 0.6739 | 0.6795 |
| 30–44 | 14 495 | 0.5932 | 0.5803 | 0.5922 |
| 45 or later | 3 721 | 0.3137 | 0.2744 | 0.3227 |

For the first 20 searched moves, about half a game, **no model is more than 0.002 better than a coin**. Do early positions then not matter? The note named two possible causes, which the table cannot tell apart:

1. the early position does not decide the game: two equal bots keep it balanced, and the result comes from later errors (all early $v(s)$ near 0.5, the floor near $\ln 2$); or
2. it does decide it, and none of these models can see how (the $v(s)$ spread, and every model sits above the floor).

**The method.** Measure the spread $\sigma_v$ directly, without any model: play positions out.

- **Positions.** 100 *early* positions ($k$ 0–19) and 50 *late* ones ($k$ 30–44), one per test game, drawn with a fixed seed. The late group is a **control**: the models do predict there, so the method must show a spread there, or it cannot be trusted early.
- **Playouts.** The champion that had played these games (the network of iteration 6, *it06*: the *playing champion*) against itself at 10 000 nodes per move, 24 playouts per position. Since the search is deterministic, each complete move is, with probability 0.1, replaced by a random move that does not lose at once; "worth" means "worth under this slightly noisy self-play".
- **Two arms.** In the first (*BotFirst*), the first move is the bot's own; in the second (*RandomFirst*), it is one random move that does not lose at once, the same for every playout of the position. The difference measures what the bot's first move is worth.

**The rule, committed before the playouts.**

- **Control:** the method counts only if the late group's spread has a 95% lower bound above 0.10.
- **Early positions:** *balanced* if the upper bound of the early spread is at most 0.10 (a typical early position within about ±10 points of 50%); *decided* if the lower bound is at least 0.10; *inconclusive* otherwise.
- **Early first move:** *changes nothing* if the 95% interval of BotFirst minus RandomFirst lies within ±0.05; *matters* if its lower bound is above 0.05; *inconclusive* otherwise.

Intervals are percentile bootstraps over positions, 2 000 resamples ([section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)).

**The code.** The spread estimator of section 8.1.2, as the project wrote it:

Excerpt: `learn/early_positions.py@84a9a61:121-125`

```python
def tau(w: np.ndarray, n: int) -> float:
    """The standard deviation of the true win rates behind observed rates w,
    each from n playouts: var(w) minus the binomial part, mean(w(1-w))/(n-1)."""
    t2 = np.var(w, ddof=1) - np.mean(w * (1 - w)) / (n - 1)
    return float(np.sqrt(max(t2, 0.0)))
```

1. **Lines 1–3.** The inputs: the observed win rates `w` of a group's positions (a numpy array) and the playouts `n` per position; the docstring states the formula of section 8.1.2.
2. **Line 4.** `np.var(w, ddof=1)` is the sample variance with the divisor $m - 1$ for $m$ positions (the unbiased one); from it the code subtracts the mean of $\bar y(1-\bar y)$ over $n - 1$, our estimate of the binomial part.
3. **Line 5.** A negative difference (possible when the true spread is near 0) is set to 0 before the square root.

**The result.** On 2026-12-12, 150 positions × 2 arms × 24 playouts, 7 200 games, about 70 minutes on 3 cores of the development machine:

| | early ($k$ 0–19) | late ($k$ 30–44, control) |
|---|---|---|
| positions | 100 | 50 |
| mean win rate of the side to move (BotFirst) | 0.541 | 0.575 |
| spread $\sigma_v$ | **0.158** (0.117 to 0.188) | 0.357 (0.310 to 0.390) |
| playout noise of a 50/50 position (24 games) | ±0.102 | ±0.102 |
| positions at ≤ 30% or ≥ 70% | 27% | 82% |
| first-move value, BotFirst − RandomFirst | **+0.062** (+0.014 to +0.105) | +0.272 (+0.169 to +0.374) |
| the wider refitted network: Pearson correlation with the win rate (section 8.3.2) | 0.46 (0.18 to 0.63) | 0.58 (0.33 to 0.76) |
| the wider refitted network: mean distance from 50%, the average of $\lvert p - 0.5 \rvert$ | 0.020 | 0.186 |

The early spread by hand (`worked.py` example 8.1): the sample variance of the 100 early win rates is 0.0344, the binomial part is 0.0093, and their difference is $0.0344 - 0.0093 = 0.0251$, square root 0.158. Late: $0.1322 - 0.0050 = 0.1272$, square root 0.357. Figure 8.2 shows the two distributions of win rates.

![Histograms of the early and late positions' playout win rates](figures/08-playout-spread.svg)

*Figure 8.2.* The win rate of the side to move over 24 playouts, for the 100 early and 50 late positions. Late positions spread across the whole range; early ones cluster around one half but much more widely than the ±0.102 of playout noise alone. Made with `python3 docs/book/tools/examples/ch08.py figures` from the committed `early/playouts.csv` of the node-matrix note.

**The verdict by the rule.** Control: passes (the late lower bound 0.310 is above 0.10). Early positions: **decided** (the lower bound 0.117 is above 0.10). Early first move: **inconclusive** (the interval excludes 0 but reaches below +0.05).

**What it means.**

- **Early positions are not alike.** A typical one is worth 50% ± 16 points under this policy, and about a quarter are at 30/70 or beyond. Cause 2 holds: the coin-like log-loss early is a limit of the models, not of the game.
- **The labels are very noisy early.** By `worked.py` example 8.2, the signal variance is $0.158^2 = $ 0.0250, and the label variance at the mean win rate is $0.541 \times 0.459 = $ 0.2483; the share of signal is 0.101. With the note's round label variance of 0.25 it is 0.100: **each early label carries about a tenth of a clean label**: by variance, one part signal to nine parts noise. Averaging $k$ labels of the same position divides the noise by $k$, so the share of signal in the average is $\sigma_v^2/(\sigma_v^2 + E[v(1-v)]/k)$: 0.10 for one label, about 0.5 for nine and about 0.9 for eighty. Only a label carrying the true value has share 1.
- **The models are far too timid.** The wider refitted network points the right way (correlation 0.46) but moves only 0.020 from 50% on average, where the true spread is 0.158. The note estimated, by shrinking the observed win rates towards their mean until their spread was $\sigma_v$ and averaging their binary entropy, that an evaluation knowing each early position's worth would score about 0.635 on these playouts, against about 0.692 for the models: the floor is well below them.

> [!WARNING]
> **Pitfall: a measurement with no control.** "Balanced" is easy to get by accident: too few playouts, or a policy so noisy that every position drifts to 50%. The late group, known to be "spread", guards against that. Give every measurement a case whose answer you know.

## 8.2 Rank correlation: Kendall's tau

### 8.2.1 Intuition: two judges and a row of cakes

Two judges taste six cakes and each lists them from best to worst. How much do they agree? Their marks may be on different scales, so comparing them directly is unfair. Compare instead **every pair of cakes**: for each pair, do both judges prefer the same one? Count the pairs they agree on and the pairs they disagree on. That count does not change if a judge doubles every mark or adds five to each: only the order matters.

A search needs exactly this. Alpha-beta ([chapter 1](01-games-as-search.md#13-alpha-beta-pruning-and-move-ordering)) uses only the *order* of its leaf scores (apart from proved wins and losses); any strictly increasing change of the evaluation leaves its choice unchanged ([section 2.1.2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores)). An evaluation that says about 51% for every early position, but always gives the better move the slightly higher number, would guide a search perfectly. "Does the model predict the result?" (log-loss) and "does it order the moves?" (rank correlation) are different questions, and the second is closer to strength.

### 8.2.2 The mathematics: concordant pairs, tau-a, tau-b and the AUC

**Pairs.** Take $n$ items with two numbers each, $x_i$ (a model's score) and $y_i$ (the truth, for example a win rate). A pair $i < j$ is

- **concordant** if $x$ and $y$ order it the same way: $(x_i - x_j)(y_i - y_j) > 0$;
- **discordant** if they order it oppositely: the product is negative;
- **tied** if $x_i = x_j$ or $y_i = y_j$.

Let $n_{\mathrm{c}}$ and $n_{\mathrm{d}}$ be the numbers of concordant and discordant pairs; there are $n_{\mathrm{p}} = n(n-1)/2$ pairs in all.

**Kendall's tau.** Without ties, **tau-a** is

$$
\tau_a = \frac{n_{\mathrm{c}} - n_{\mathrm{d}}}{n_{\mathrm{p}}}.
$$

It is 1 when the two orders agree completely, −1 when one is the reverse of the other, and near 0 when they are unrelated. Since $n_{\mathrm{c}} + n_{\mathrm{d}} = n_{\mathrm{p}}$ without ties, $n_{\mathrm{c}}/n_{\mathrm{p}} = (1 + \tau_a)/2$: **the share of pairs ordered right is $(1 + \tau)/2$**. A tau of 0.2 means 60% of pairs right, not 20%.

**Ties.** With ties, $\tau_a$ cannot reach 1 even for perfect agreement, since tied pairs count in $n_{\mathrm{p}}$ but in neither $n_{\mathrm{c}}$ nor $n_{\mathrm{d}}$. **Tau-b** corrects for this:

$$
\tau_b = \frac{n_{\mathrm{c}} - n_{\mathrm{d}}}{\sqrt{(n_{\mathrm{p}} - n_x)(n_{\mathrm{p}} - n_y)}},
$$

where $n_x$ is the number of pairs tied in $x$ and $n_y$ the number tied in $y$. The denominator is the geometric mean of the numbers of pairs each variable actually orders. Without ties $\tau_b = \tau_a$. If either variable is constant, the project's code returns 0 (no order to agree with).

**Invariance.** $\tau$ depends only on the signs of differences, so replacing $x$ by $g(x)$ for any strictly increasing $g$ (a sigmoid, a doubling, a shift) leaves it unchanged. The **Pearson correlation**, $r = \mathrm{Cov}(x, y)/(\mathrm{sd}(x)\,\mathrm{sd}(y))$, measures how well a *straight line* fits, and changes under such a $g$. Use $r$ when the values matter (is the probability right?), $\tau$ when only the order matters (does the search pick the better move?).

**Tau and the AUC.** When the truth $y$ has only two values (a move is safe or unsafe), only the pairs with one item of each kind can be concordant or discordant. With $n_1$ items of the higher kind and $n_2$ of the lower, the [AUC of section 4.7.2](04-supervised-learning.md#472-the-mathematics-reliability-tables-the-roc-curve-and-the-auc) is the share of those $n_1 n_2$ pairs in which the higher kind scores higher (ties half). With $t$ such pairs tied in $x$, $\mathrm{AUC} \cdot n_1 n_2 = n_{\mathrm{c}} + t/2$ and $(1 - \mathrm{AUC})\, n_1 n_2 = n_{\mathrm{d}} + t/2$; subtracting,

$$
n_{\mathrm{c}} - n_{\mathrm{d}} = (2\,\mathrm{AUC} - 1)\, n_1 n_2 .
$$

Kendall's tau and the AUC are two normalisations of the same count of pairs ordered right.

**Worked example (`worked.py` example 8.4).** One early position of the move-ranking study (section 8.4), the game of seed 1072329 before its searched move 8. Its six children (the positions after six different first moves) have these win rates over 48 playouts each, and these static scores by the released network, from the mover's view:

| child | 1 (the bot's move) | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| win rate $y$ | 0.333 | 0.521 | 0.625 | 0.646 | 0.583 | 0.562 |
| score $x$ | −102 | −206 | −79 | 26 | −48 | −39 |

There are $6 \times 5/2 = 15$ pairs. Order the children by win rate: 1, 2, 6, 5, 3, 4 (0.333 < 0.521 < 0.562 < 0.583 < 0.625 < 0.646). Their scores in that order are −102, −206, −39, −48, −79, 26. A pair is concordant when the later child (higher win rate) also has the higher score. Going through the list: child 1 (−102) is below every later score except −206, so 4 concordant, 1 discordant; child 2 (−206) is below all four later scores, 4 concordant; child 6 (−39) is above −48 and −79 but below 26, 1 concordant, 2 discordant; child 5 (−48) is above −79 and below 26, 1 and 1; child 3 (−79) is below 26, 1 concordant. In all, $n_{\mathrm{c}} = 4 + 4 + 1 + 1 + 1 = 11$ and $n_{\mathrm{d}} = 1 + 2 + 1 = 4$, with no ties, so $\tau = (11 - 4) / 15 = 0.467$ and the share of pairs ordered right is 11/15 = 0.733. On this position the network's order is good. Section 8.4 shows it is an exception.

### 8.2.3 Case study: the running example's 185 moves under the released network

**The question.** In the running example ([section 0.5](00-preface-and-the-game.md#05-the-running-example)) the bot had 185 distinct complete moves, of which 15 are **safe**, proved by exhaustive enumeration ([section 1.8.3](01-games-as-search.md#183-case-study-the-running-example-and-the-tactical-suite)), and the bot chose the losing `N SW`. [Chapter 5](05-neural-networks.md#533-case-study-the-released-networks-verdict-on-the-running-example) gave the released network's verdict on the position: about a 7% chance for the bot. But an order, not a value, chooses a move. How does the network *order* the 185 moves, against the first linear learned evaluation, which [chapter 4](04-supervised-learning.md#423-case-study-the-running-example-under-the-first-linear-learned-evaluation) ranked the same way? Here the truth is not a noisy playout but a proof: a move is safe or it is not.

**The method.** As in chapter 4, score every move as a search of depth one would: the model's leaf score of the position after the move, which is from the owner's view (the owner is to move there), negated to the bot's view. The 51 moves that end the game at once all lose (the bot's attacked goal is sealed, so it cannot score) and are put last. The other 134 are sorted from best to worst; a move's *rank* is its place in that order. The measures: the ranks of the 15 safe moves, and the AUC of the score for "safe" against "unsafe"; for comparison, Kendall's tau-b of the score against the safe-or-not label.

> [!NOTE]
> **Run it yourself.** In GHCi over the library at the book pin (built as in [section 2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example); set-up in [Appendix E](appendix-e-running-the-code.md#e8-ghci-sessions)), run `cabal repl -v0 lib:paper-soccer` and type the lines below. Besides warnings it prints `185`, `134`, the ranks of the safe moves `[3,7,10,11,16,17,18,19,21,22,23,24,29,31,35]`, the three best moves `[(-2447,[SE,S,SW,S]),(-2469,[SE,S,SW,SE,W]),(-2474,[SE,S,SW,SE,S,NW])]`, the rank of `N SW`, `[109]`, and `(1619.0,0.9070028011204482)`: the number of (safe, unsafe) pairs ordered right and the AUC. Replace the model file by `learn/runs/g3-sanity/models/it02.json` for chapter 4's ranking, or by any model file of `learn/runs/`.

```text
import PaperSoccer.Board
import qualified PaperSoccer.Bitboard as B
import qualified PaperSoccer.Learned as Ln
import qualified PaperSoccer.Ladder as L
import Data.List (sortOn)
toks <- fmap (words . unlines . drop 2 . lines) (readFile "test/fixtures/owner-trap-1.txt")
let dir t = [d | d <- [minBound .. maxBound :: Direction], show d == t] !! 0
let at n = either (error . show) id (B.replay Size10x8 (map dir (take n toks)))
let p = at 148
Right net <- Ln.readModel "learn/runs/mlp-a/models/it08.json"
let Just (ms, _) = L.exhaustiveMoves (const False) 10000000 p
length ms
let safe = [[SE,S,W,NW],[SE,S,S,E,NE,N],[SE,S,S,E,NE,NW,E],[SE,S,S,E,NE,W,NE],[SE,S,S,E,NE,E,NW],[SE,S,S,E,NE,NE],[SE,S,S,E,NE,E,N],[SE,S,S,E,NE,E,NE,W],[SE,S,SW,NW],[SE,S,S,E,NE,E,NE,S],[SE,S,S,E,NE,E,E],[SE,S,S,E,NE,E,NE,SE,W],[SE,S,SW,W],[SE,S,SW,SE,SW,NW],[SE,S,SW,SE,S,NW]]
let ranked = sortOn (negate . fst) [(negate (Ln.modelScore net q), m) | (m, q) <- ms, B.ending q == Nothing]
length ranked
[i | (i, (_, m)) <- zip [1 :: Int ..] ranked, m `elem` safe]
take 3 ranked
[i | (i, (_, m)) <- zip [1 :: Int ..] ranked, m == [N,SW]]
let sc = [(s, m `elem` safe) | (s, m) <- ranked]
let good = sum [if a > b then 1 else if a == b then 0.5 else 0 | (a, True) <- sc, (b, False) <- sc] :: Double
(good, good / fromIntegral (15 * 119))
```

The lines replay the first 148 passes, list every distinct complete move with chapter 1's `exhaustiveMoves`, and sort the moves that do not end the game by the network's score for the bot; `safe` is the third line of `test/fixtures/tactics.txt`. The last three lines count, over every (safe, unsafe) pair, 1 if the safe move scores higher and one half for a tie: the numerator of the AUC.

**The result** (`worked.py` example 8.5). Of the 134 moves that do not end the game, the network ranks the 15 safe ones **3, 7, 10, 11, 16, 17, 18, 19, 21, 22, 23, 24, 29, 31, 35**: all of them in its top 35. The losing `N SW` is 109th (three moves tie on its score, −3092, with 108 above them). The two moves the network likes best, `SE S SW S` and `SE S SW SE W`, are unsafe; its third, `SE S SW SE S NW`, is safe. Over the $15 \times 119 = 1\,785$ (safe, unsafe) pairs:

| model | (safe, unsafe) pairs ordered right | AUC | tau-b, score against safe or not |
|---|---|---|---|
| the released network | 1619 of 1785 | **0.9070** | 0.368 |
| the first linear learned evaluation (chapter 4) | 457 of 1785 (456 right, 2 tied) | **0.2560** | −0.220 |

Counting the 51 moves that end the game too, which every model puts last, the network orders 2384 of 2550 pairs right, an AUC of 0.9349. Figure 8.3 draws both orders.

![The running example's 134 moves ranked by each model, safe moves marked](figures/08-running-example-ranking.svg)

*Figure 8.3.* The bot's 134 moves that do not end the game in the running example, best first from left to right by each model's depth-one score; a tall green mark is one of the 15 proved safe moves. The network gathers them at the left; the first linear learned evaluation scatters them, mostly to the right. Made with `python3 docs/book/tools/examples/ch08.py figures` from the scores of the GHCi session above.

Why is tau-b only 0.368 when the AUC is 0.9070? Its numerator is $1619 - 166 = $ 1453, but its denominator also counts the (unsafe, unsafe) and (safe, safe) pairs that the score orders and the label cannot judge: of the $n_{\mathrm{p}} = $ 8911 pairs, the score orders 8752 and the label 1785, so $\tau_b = 1453/\sqrt{8752 \times 1785}$. With a two-valued truth, report the AUC; tau suits a truth with many values, as in section 8.4.

**What it means.**

- **The network ranks this late position well.** A static score, with no look-ahead, puts every safe move in the top 35 of 134, roughly the top quarter. The first linear learned evaluation ranked its single favourite correctly (rank 1) and the other 14 safe moves between 49th and 133rd: worse than a random order, since an AUC of 0.2560 is below one half. The network's gain over the linear model is visible here as a gain in *ordering*.
- **A value can be right and an order wrong, or the reverse.** The linear model also gave the bot a small chance in this position (chapter 4); it was not miscalibrated so much as unable to tell the safe moves from the unsafe ones.
- **It is not enough to play from.** The two best-scored moves are unsafe; the search, which examines the owner's replies, must reject them.
- **One position, late in a game,** where section 8.1 found the models know something. Section 8.4 asks the same of early positions.

## 8.3 Playouts as ground truth; teacher and student

### 8.3.1 Intuition: ask the masters, then learn from them

How good is a chess position? Hand it to two strong players and let them play it out fifty times; count the wins. That is a **playout** estimate: expensive, but it needs no model and no theory. It answers "how good is this position *for players like these*", which is the question a bot cares about.

Playouts are too slow to label millions of positions. A cheaper judge may do: a **deep search**, whose score the network learns to predict instead of the noisy result. The deep search is the **teacher**, the network the **student**, and the method is **distillation**: the knowledge of an expensive model distilled into a cheap one. A student cannot know more than its teacher, but learns faster from careful judgements than from raw outcomes. Before hiring a teacher, check that it knows more than the student: the check is cheap, the training is not.

### 8.3.2 The mathematics: what a playout estimates, and soft targets

**Playouts estimate a value under a policy.** With $n$ playouts of position $s$ under policy $\pi'$, the win rate $\bar y$ is an unbiased estimate of $v_{\pi'}(s)$ with standard error $\sqrt{v(1-v)/n}$. Three choices define the truth:

1. **The policy $\pi'$.** The project used the champion that had played the games, at 10 000 nodes per move. A stronger player gives other values, and the truth is that player's, not perfect play's (chapter 6 makes the same point about $v_\pi$ and the true value $V$).
2. **The noise.** A deterministic bot playing itself from one position plays one game. The project's playouts replace each move, with probability $\varepsilon = 0.1$, by a random move that does not lose at once; $\varepsilon$ is part of the definition of the value measured.
3. **$n$.** The standard error falls as $1/\sqrt n$: from ±0.102 at 24 playouts for a 50/50 position to ±0.072 at 48.

**Soft targets.** The teacher gives a score $u(s)$ on the engine's scale (the logit times 1 000), turned into a probability $p_T(s) = \sigma(u(s)/1000)$; a proved win or loss gives exactly 1 or 0. The student $q_\theta$ is trained with the log-loss against this **soft target** instead of the 0-or-1 result:

$$
L(\theta) = -\frac1m \sum_{i=1}^m \Bigl[ p_T(s_i) \ln q_\theta(s_i) + (1 - p_T(s_i)) \ln (1 - q_\theta(s_i)) \Bigr].
$$

By the derivation of [section 6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise) with $p_T(s)$ in place of $v(s)$, each term is smallest at $q = p_T(s)$: the student aims at the teacher. The gain is in the noise: given $s$, the target $p_T(s)$ is a fixed number, with variance 0, where a result has variance $v(1-v)$, close to 0.25 for early positions. The price is **bias**: the student inherits every error of the teacher. If the teacher's $p_T(s)$ is no closer to $v(s)$ than the student already is, the soft labels carry no new information.

**Testing a teacher.** Before labelling, compare the teacher with the playouts on positions whose truth was measured. Two numbers per group of positions: the **Pearson correlation** of $p_T$ with the win rate $\bar y$ (does the teacher point the right way?), and the **mean distance from 50%**, $\frac1m \sum_i \lvert p_T(s_i) - 0.5 \rvert$ (does it dare to say anything?). The second matters because section 8.1 found the student's fault to be timidity.

**A trap in the correlation.** A Pearson correlation is dominated by extreme points. If a few positions have $\bar y \approx 1$ and $p_T = 1$, while on the rest both are near 0.5 and unrelated, the correlation over all can be high. Check the measure without the extreme cases.

### 8.3.3 Case study: step 0, is the teacher sharper early?

**The question.** The project's brief of 2026-12-13 proposed **search-score labels**: the released network searching each training position deeply (200 000 or 1 000 000 nodes) as the teacher of a student of the same shape, at up to about three days of CPU for 100 000–150 000 positions. A cheap *step 0* asked: on the 150 positions of section 8.1, is the teacher sharper than the student-like models already are?

**The rule, committed before the runs.** A search depth **passes** if, on the **early** group, both its correlation with the playout win rate is above the wider refitted network's (0.4622) and its mean distance from 50% is above that network's (0.0200), by point estimates. Positions the search proves won or lost (*forced*) count as scored (1 or 0). If a depth passes, bulk labelling uses the cheapest passing depth; if neither passes, the labelling stops there.

**The method.** `bot-tune score` (a command of the project's offline tool `bot-tune`, chapter 0) replays each position's game and searches the position with the released network at 200 000 and at 1 000 000 nodes, each with an empty transposition table so the score does not depend on earlier positions. The win rates are the BotFirst playouts of section 8.1, not played again. The playouts are made by this function:

Excerpt: `src/PaperSoccer/SelfPlay.hs@84a9a61:565-583`

```haskell
playoutFrom :: Level -> Double -> Player -> B.Position -> Int -> (Double, Int)
playoutFrom lvl eps me first seed = go (mkSMGen (fromIntegral seed)) first 1
  where
    apply p m = foldl (flip B.passUnchecked) p m
    go :: SMGen -> B.Position -> Int -> (Double, Int)
    go g p !n = case B.ending p of
      Just e -> (if winner e == me then 1 else 0, n)
      Nothing
        | n >= moveCap -> (0.5, n)
        | otherwise ->
            let (u, g1) = nextDouble g
                (i, g2) = nextInt g1
             in if u < eps
                  then case safeMoves p of
                    [] -> (0.5, n)
                    ms -> go g2 (snd (ms !! (i `mod` length ms))) (n + 1)
                  else case chooseMove lvl 0 p of
                    Nothing -> (0.5, n)
                    Just m -> go g2 (apply p m) (n + 1)
```

1. **Line 1.** The inputs: the bot playing both sides, the noise $\varepsilon$ (`eps`), the player `me`, the position `first` after `me`'s first move, and a seed; the output: `me`'s result (1, 0 or 0.5) and the moves played ([B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures)).
2. **Lines 2–4.** Start the local loop `go` (defined after `where`, [B.6](appendix-b-reading-haskell.md#b6-let-where-and-local-definitions)) with a generator made from the seed, with 1 move played; `apply p m` plays the passes of move `m` from `p`.
3. **Lines 5–7.** `go` looks at the position: if the game has ended (`Just e`), return 1 if `me` won and 0 otherwise ([B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)). The `!` makes the counter strict ([B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)).
4. **Lines 8–9.** Otherwise, a game that reached the cap of 300 complete moves (`moveCap`) counts one half.
5. **Lines 10–12.** Draw `u` uniform in [0, 1) and an integer `i`, keeping the new generator `g2`.
6. **Lines 13–16, the noise.** With probability `eps` play the move at index `i mod` the number of `safeMoves p`, the moves that do not lose at once (all moves, if every one loses).
7. **Lines 17–19, the policy.** Otherwise play the bot's own choice (`chooseMove`); `Nothing` counts one half. Either way `go` continues with one more move counted.

Every playout can be repeated exactly from its seed ([section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)).

**The result.** Run on 2026-12-13 on a home machine through the project's job runner, 3 cores, 12 minutes in all (61 s of scoring at 200 000 nodes, 231 s at 1 000 000):

| | early: correlation | early: mean distance from 50% | late: correlation | late: mean distance | passes |
|---|---|---|---|---|---|
| the wider refitted network | 0.462 (0.18 to 0.63) | 0.020 | 0.582 | 0.186 | — |
| released network, 200 000 nodes | **0.649** (0.44 to 0.77) | **0.0465** (0.023 to 0.072) | 0.857 | 0.275 | **yes** |
| released network, 1 000 000 nodes | **0.652** (0.44 to 0.77) | **0.046** (0.024 to 0.072) | 0.858 | 0.278 | **yes** |

(`worked.py` example 8.6 recomputes the 200 000-node row from the committed files: early 0.6494 and 0.0465, late 0.8571 and 0.2754. The note's table rounds the early mean distance to 0.047; its report file has 0.04648.)

**The verdict by the rule: pass; bulk labelling would use 200 000 nodes, the cheapest passing depth.** A million nodes added nothing over 200 000.

**Reported only: where the margin comes from.** The search proved a forced result in **7 of the 100 early positions** (16 of the 50 late), the same ones at both depths. Six of the seven are at $k = 0$: the four random opening moves had handed the side to move a forced win. The playouts agree (win rate 1.00 for six, 0.83 for the seventh); the wider refitted network gave them 0.49 to 0.68 (as the note rounds them). Without them (`worked.py` example 8.6 recomputes the 200 000-node row: early 0.0839 and 0.0123, late 0.6650 and 0.1697):

| | early, 93 open positions: correlation | mean distance | late, 34 open: correlation | mean distance |
|---|---|---|---|---|
| the wider refitted network | 0.026 | 0.014 | 0.535 | 0.168 |
| released network, 200 000 nodes | 0.084 | 0.012 | 0.665 | 0.170 |
| released network, 1 000 000 nodes | 0.118 | 0.012 | 0.668 | 0.173 |

**What it means.**

- **The rule passed, and the pass was hollow.** Both early correlations (0.46 and 0.65) came almost entirely from seven forced wins: the trap of section 8.3.2. On the 93 open early positions both are about a coin.
- **The teacher's edge is tactical**: forced wins, and open late positions (0.665 against 0.535), not open early ones (mean distance 0.012 against 0.014).
- **So search-score labels were unlikely to fix the early predictions.** The bulk labelling was not run at the book pin. The note proposed four cheap next steps instead; sections 8.4–8.6 are three of them (the fourth, training on the search's chosen moves, waited on section 8.4).

> [!WARNING]
> **Pitfall: a rule that measures the wrong thing passes for the wrong reason.** Step 0's correlation over all early positions was carried by seven forced wins, which were not the problem; only the measures reported without them showed it. When you write a rule, ask which cases could carry the measure.

## 8.4 Move ranking as a diagnostic

### 8.4.1 Intuition: a compass, not a map

A hiker needs no map with every altitude; a compass that points the right way at each fork is enough. A search is such a hiker. Section 8.3 measured whether the network knows the *value* of early positions (it does not). But section 8.2 argued that a search needs only the *order*: at each position, which move leads somewhere better. An evaluation that is coin-like in value could still be a good compass.

So: from an early position, does the network order its children (the positions after each move) the way the playouts do? And how well *could* any scorer do, given noisy playouts? Without that second number a low score cannot be read.

### 8.4.2 The mathematics: a split-half noise ceiling

**The measure.** For a position with several children, let $x_j$ be a scorer's score of child $j$ (from the mover's view) and $\bar y_j$ the child's win rate over its playouts. Compute $\tau_b(x, \bar y)$ for the position, then average over positions.

**The noise ceiling.** Even a perfect scorer, one that knew the true values $v_j$, would not reach $\tau = 1$ against the observed $\bar y_j$, because the $\bar y_j$ are noisy: two children worth 0.55 and 0.57 swap order in many samples of 48 playouts. How high could a scorer get? Split each child's $n$ playouts at random into two halves of $n/2$, compute the two halves' win rates $a_j$ and $b_j$, and take $\tau_b(a, b)$. Two independent halves of the same truth agree only as far as the truth is visible through the noise. Averaged over many random splits and over positions, this is the **split-half ceiling** $\bar\tau^\ast$.

- If $\bar\tau^\ast$ is near 0, the children are about equal, or the playouts too few to tell them apart: no scorer can be judged. That is the "inconclusive" case.
- If $\bar\tau^\ast$ is clearly above 0, the children differ, and a scorer's $\tau$ can be compared with it.

**Like with like.** The ceiling compares two noisy halves of $n/2$ playouts each. A scorer has no playout noise, so the fair comparison is the scorer against **one half** (averaged over both halves of the same splits), not against all $n$ playouts: then the noise on the truth side is the same as in the ceiling.

**A perfect scorer is above the ceiling.** Ignore ties, and take a pair of children; let $p \ge \tfrac12$ be the chance that one half of the playouts orders it the true way. A scorer that knew the true order agrees with a half with probability $p$, so the pair adds $p - (1-p) = 2p - 1$ to its expected tau. Two *independent* halves agree when both are right or both wrong, with probability $p^2 + (1-p)^2$, so the pair adds $p^2 + (1-p)^2 - 2p(1-p) = (2p-1)^2$ to the ceiling. Since $0 \le 2p - 1 \le 1$, $(2p-1)^2 \le 2p - 1$. And by the Cauchy–Schwarz inequality the mean of $2p - 1$ over pairs is at most the square root of the mean of $(2p-1)^2$. So a perfect scorer lies between $\bar\tau^\ast$ and about $\sqrt{\bar\tau^\ast}$. A ratio $\tau/\bar\tau^\ast$ of 1 therefore means "as good as an independent half of the playouts", not "as good as possible".

**Worked example: the share of pairs.** With 6 children there are 15 pairs per position, and $(1 + \tau)/2$ of them are ordered right (up to ties, section 8.2.2). A ceiling of 0.238 means two independent halves of the playouts order 62% of the pairs the same way (`worked.py` example 8.7); a coin would order 50%.

### 8.4.3 Case study: the move-ranking study

**The question.** From an open early position, does the released network order the children the way their playouts do, how close is that to the ceiling, and does its search at level 5's budget do better? If only the search orders them well, its chosen move would be a good training target (the fourth step of section 8.3.3).

**The method.**

- **Positions.** The first 50 early positions of section 8.1's sample that the 200 000-node search did *not* prove forced ($k$ 0 to 19).
- **Children.** Six per position: after the bot's own move, and after five distinct random moves that do not lose at once, each from a fixed seed.
- **Truth.** 48 playouts per child, with the policy of section 8.1 (the playing champion at 10 000 nodes against itself, $\varepsilon = 0.1$): $50 \times 6 \times 48 = 14\,400$ games.
- **Scorers.** The released network's static evaluation of each child (no search), its search at 10 000 nodes, and its search at 200 000 nodes, the budget of level 5 in the project's tests (in play, level 5 has one second, about 75 000 nodes). A child that ends the game is forced: plus or minus the win score.
- **Measure.** Per position, $\tau_b$ of each scorer against one half of the playouts, averaged over 200 random splits, then over positions; the ceiling $\bar\tau^\ast$ from the same 200 splits; 95% intervals by a bootstrap over positions, reported only.

**The rule, committed before the runs.** With point estimates $\bar\tau^\ast$ and $\bar\tau(x)$ for scorer $x$:

1. **Inconclusive** if $\bar\tau^\ast < 0.10$ or the lower end of $\bar\tau^\ast$'s interval is at or below 0.
2. **No ranking gap** if $\bar\tau(\text{static}) \ge 0.75\,\bar\tau^\ast$: the evaluation orders early children close to what the playouts can resolve, and the coin-like value is not the bottleneck.
3. **Ranking gap, the search closes it** if $\bar\tau(\text{static}) < 0.75\,\bar\tau^\ast$ and either $\bar\tau(200\text{k}) \ge 0.75\,\bar\tau^\ast$ or $\bar\tau(200\text{k}) - \bar\tau(\text{static}) \ge 0.25\,\bar\tau^\ast$. Then the search's chosen move is a useful target: the ranking-target work **may start**.
4. **Ranking gap in both** otherwise: the ranking-target work is not started.

**The code.** The project's tau-b, and the inner loop of the ceiling:

Excerpt: `learn/early_positions.py@84a9a61:269-281`

```python
def kendall_tau_b(x, y) -> float:
    """Kendall's tau-b of two equally long sequences; 0 when either is
    constant (no order to agree with)."""
    x = np.asarray(x, dtype=float)
    y = np.asarray(y, dtype=float)
    i, j = np.triu_indices(len(x), 1)
    dx = np.sign(x[i] - x[j])
    dy = np.sign(y[i] - y[j])
    nx = np.count_nonzero(dx)
    ny = np.count_nonzero(dy)
    if nx == 0 or ny == 0:
        return 0.0
    return float(np.sum(dx * dy) / np.sqrt(nx * ny))
```

1. **Lines 1–5.** The function takes two sequences of equal length and turns them into numpy arrays of floats.
2. **Line 6.** `np.triu_indices(len(x), 1)` lists every pair $i < j$ (the upper triangle of a square matrix above the diagonal) as two arrays of indices.
3. **Lines 7–8.** For every pair, the sign of the difference: +1, −1, or 0 for a tie.
4. **Lines 9–10.** `nx` and `ny` count the pairs *not* tied in $x$ and in $y$: the $n_{\mathrm{p}} - n_x$ and $n_{\mathrm{p}} - n_y$ of section 8.2.2.
5. **Lines 11–12.** A constant sequence has no order: return 0.
6. **Line 13.** `dx * dy` is +1 for a concordant pair, −1 for a discordant one and 0 for a tie, so its sum is $n_{\mathrm{c}} - n_{\mathrm{d}}$; divided by the geometric mean of the untied counts, it is $\tau_b$.

The ceiling (lines 337–345 of the same file): for each of 200 splits, each child's playouts are shuffled, the two halves give two win rates per child, and their tau-b is one sample of the ceiling; each scorer's tau-b against each half, averaged, is its like-with-like measure.

**The result.** Run on 2026-12-13 on a home machine, 3 cores: about 2 hours 3 minutes for the 14 400 playouts and a few minutes for the scores. All 50 positions counted.

| | mean tau-b against one half | ratio to the ceiling | against all 48 playouts |
|---|---|---|---|
| ceiling (half against half) | **0.238** (0.152 to 0.323) | 1 | — |
| static evaluation | **0.043** (−0.043 to 0.128) | **0.18** (−0.19 to 0.52) | 0.043 (−0.058 to 0.142) |
| search, 10 000 nodes | 0.012 (−0.087 to 0.107) | 0.05 (−0.40 to 0.45) | 0.016 (−0.110 to 0.142) |
| search, 200 000 nodes | **0.095** (0.008 to 0.180) | **0.40** (0.03 to 0.80) | 0.140 (0.028 to 0.252) |

For every scorer, the interval of its tau minus the ceiling lies wholly below 0.

**The verdict by the rule** (`worked.py` example 8.7). The ceiling, 0.238, has an interval above 0: not inconclusive. $\bar\tau(\text{static})/\bar\tau^\ast = 0.043/0.238 = 0.18$, below 0.75: a ranking gap. $\bar\tau(200\text{k})/\bar\tau^\ast = $ 0.40, below 0.75, and the search's gain over the static evaluation is $0.40 - 0.18 = 0.22$ of the ceiling, below 0.25. **Ranking gap in both (rule 4): the ranking-target work is not started.**

**Reported only.**

- **In shares of pairs** (`worked.py` example 8.7): half against half orders 62% of the pairs alike, the static evaluation 52%, the 10 000-node search 51%, the 200 000-node search 55%, against 50% for a coin.
- **What a perfect scorer would reach.** By section 8.4.2, between 0.238 and $\sqrt{0.238} = $ 0.49 against one half; the study's normal-approximation estimate is 0.41, a ratio of about 1.7. So rule 2's bar, $0.75\,\bar\tau^\ast$, asks for about 43% of what perfect knowledge would score, and the static evaluation reaches about a tenth of it.
- **The bot's own move is no better than a random safe move early.** The mean win rate after the bot's move was 0.509, after the random ones 0.511. By the playouts the bot's move was the best of six (ties counted as best) in 11 of 50 positions, about the one in six chance would give.
- **How much a better choice is worth.** Pick, in each position, the child with the best win rate in one half of its playouts and measure it on the other half (so the picking and the measuring never use the same games), against the bot's child on the same half. The mean gain is **+0.081 (0.039 to 0.130)**: a scorer that could see the playouts' order would win about 8 points more often than the bot's own early move. The ceiling says the children differ; this says by how much.
- **Some of the deep search's gain is proofs**: it proved 16 children lost for the mover, and in four of them the playouts, at 10 000 nodes, missed the opponent's forced win: there the playouts are the weaker judge.

**What it means.** On open early positions the children really differ (choosing well is worth about 8 points), but the released network hardly sees it, statically or after 200 000 nodes. "Coin-like in value" (section 8.1) extends to "coin-like in order", and the deep search's chosen move is not a better training target. Contrast this with the running example of section 8.2.3: late, with a goal sealed, the same network ranked the safe moves with an AUC of 0.9070. The model's knowledge is in the second half of the game.

> [!NOTE]
> **Run it yourself.** The study's statistics from its committed files, with numpy, in about 6 seconds:
>
> ```bash
> M=.ai/specs/research/2026-12-13-move-ranking
> python3 learn/early_positions.py ranking $M/playouts.csv \
>     static=$M/score-static.csv 10k=$M/score-10k.csv 200k=$M/score-200k.csv
> ```
>
> It prints a JSON report identical to the committed `report.json`: `"ceiling": 0.23820951238927665`, the three scorers' taus, and the verdict `"ranking gap in both"`.

## 8.5 Learning curves: does more data help?

### 8.5.1 Intuition: more past papers

A student practising on past exam papers learns a lot from the first ten, less from the next ten, and little from the hundred-and-first. The mark plotted against the number of papers is a **learning curve**: it rises, then flattens. If it is still rising, more papers help; if it has flattened below full marks, the limit is elsewhere.

The project's network was trained on one window of about 14 000 self-play games, while more than seven times as many sat on disk. Each early label is about a tenth of a clean label (section 8.1), and more labels average away more noise. Would more games help, and where in the game?

### 8.5.2 The mathematics: noise that averages away, and a paired comparison

**Estimation noise falls with the data.** A model fitted to $m$ labelled rows errs for two reasons: its form cannot represent the truth (bias, [section 4.6](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)), and its parameters are estimated from noisy labels (variance). For a mean of $m$ independent labels the standard error falls as $1/\sqrt m$; the same holds for the fitted parameters of a model with a fixed number of parameters, by the standard theory of maximum likelihood (stated here, not derived). So multiplying the data by $c$ divides the parameters' standard errors by $\sqrt c$: 7.9 times the rows give $\sqrt{7.9} = $ 2.81. The extra held-out loss due to estimation then falls about $c$-fold. Why: let $\theta^\ast$ minimise the expected held-out loss $L$. Then $\nabla L(\theta^\ast) = 0$, and a second-order Taylor expansion gives $L(\hat\theta) - L(\theta^\ast) \approx \tfrac12 (\hat\theta - \theta^\ast)^\top H (\hat\theta - \theta^\ast)$, with $H$ the Hessian (the matrix of second derivatives) of $L$: a squared error. The variances of the errors $\hat\theta - \theta^\ast$ shrink like $1/m$, so the expected excess does too. This assumes a large $m$ and a fit that really minimises the training loss; early stopping makes it a guide, not a law. With rows of a game sharing one result, the independent unit is the game, not the row; the games grew in about the same ratio as the rows.

**What more data cannot do.** It cannot lower the noise floor $E[H(v)]$ of section 8.1.2, and it cannot remove bias. A learning curve that flattens above the floor says the model's form or its inputs are the limit.

**A learning curve from few points.** The full curve needs fits at many sizes. A cheaper version compares two or three sizes on the same test set. With so few points, the question becomes: is the larger fit's test loss lower than the smaller one's by more than chance? Both fits are scored on the *same* test rows, so we use the **paired difference** per row,

$$
D_{\text{more}} = \frac{1}{m_{\text{test}}} \sum_{i} \bigl( \ell_i^{\text{more}} - \ell_i^{\text{base}} \bigr),
$$

which cancels the noise that both share (a hard row is hard for both). Its interval comes from a bootstrap that resamples **whole test games** with all their rows ([section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)), since rows of one game are not independent. The project's function for it is `paired` in `learn/matrix_compare.py` (2 000 resamples).

**A margin worth acting on.** [Chapter 7](07-representations.md#733-case-study-the-offline-comparison-of-2026-12-11)'s comparison calibrated the log-loss against play: on the same test games the linear model scored 0.64079 and the refitted network 0.63230, a gap of **0.00849** (95% interval 0.00582 to 0.01112), while in the final tournament the first linear learned evaluation and the network of this shape were about 110 Elo apart (chapters 5 and 6); the comparison let the two refits stand for them. That gives a rough exchange rate, from one pair of models only: about 0.0085 of log-loss for 110 Elo. The project's margin for "worth control matches" is a third of the gap, chosen as the smallest gain worth confirming in games (about 35 Elo, the size a short control match can see) (`worked.py` example 8.8): $\Delta = 0.00849 / 3 = $ 0.00283, very roughly 35 Elo. The rate assumes that Elo is *proportional* to the log-loss gained: a line through zero, the same for every pair of models, which one pair cannot test. A gain in one phase of the game, or in values but not in the order of moves (section 8.2), could be worth more or less.

### 8.5.3 Case study: more of the same games, and other bots' positions

**The question.** The released network was trained on the games of three iterations of its run (iterations 6–8, 13 816 games). The run had 23 iterations on disk, every row with its features and result. Does the same model fitted on many more of them ("A-more", for model A of the comparison) predict the held-out games of the released network's window better, overall and early? And, as a second part, do positions from games of *other* bots add to it?

**The method, part 1.**

- **Train sets.** *base*: the train rows of iterations 6–8 (442 150 rows), exactly the comparison's model A. *more6-22*: those plus every kept game of iterations 9–22 (2 948 274 rows, 6.7 times the base). *more3-22*: as more6-22 plus iterations 3–5 (3 493 400 rows, 7.9 times; `worked.py` example 8.8). The first three iterations, played by the start model and the weakest early champions, were left out. Games identical to an earlier one (8 165 of them, about 9% of each iteration) were dropped, so no test game re-enters training under another seed.
- **Fixed test.** The same validation (1 367 games) and test (1 400 games, 56 611 rows) as section 8.1, for every fit.
- **Fit.** Model A with 64 hidden units, every setting as before (Adam, 30 epochs, the epoch with the lowest validation loss kept, chapter 5). The base fit reproduced the earlier test log-loss (0.63230) to five decimals.

**The rule, committed before the fits.** The A-more fit is whichever of more3-22 and more6-22 has the lower **validation** loss (the test set never chooses). With $D_{\text{more}}$ its paired test difference against base and its 95% interval:

1. **better, worth control matches** if the interval lies below 0 and $D_{\text{more}} \le -\Delta$;
2. **better, small** if the interval lies below 0 and $D_{\text{more}} > -\Delta$;
3. **no gain** if the interval contains 0;
4. **worse** if it lies above 0.

A second verdict applies the same $D_{\text{more}}$ to the early test rows ($k$ 0–19): *improves* if its interval lies below 0, *worse* if above, *no change* otherwise.

**The result, part 1.** Run on 2026-12-13/14 on a home machine, 3 cores, 1.9 hours for part 1.

| model | train rows | epoch kept | validation | test | early test ($k$ 0–19) |
|---|---|---|---|---|---|
| base | 442 150 | 30 | 0.62746 | 0.63230 | 0.69226 |
| **more3-22** | 3 493 400 | 17 | **0.62610** | 0.63129 | 0.69213 |
| more6-22 | 2 948 274 | 28 | 0.62621 | 0.63134 | 0.69219 |

| difference against base (test, per row) | estimate | 95% interval |
|---|---|---|
| **more3-22, all test rows** | **−0.00101** | **−0.00182 to −0.00022** |
| more3-22, early rows | −0.00013 | −0.00062 to +0.00038 |

**The verdict by the rule: better, small; early: no change.** The interval lies below 0, so the gain is real; but $D_{\text{more}} = -0.00101$ is 0.36 of the margin (`worked.py` example 8.8), and by the rough exchange rate worth about $0.00101 / 0.00849 \times 110 = $ 13.1 Elo (the note says "very roughly 10–15"). Control matches were not proposed on this alone.

**Reported only: where the gain is.** By searched move $k$, almost all the gain is after move 20 (at $k$ 20–29, 0.6735 for base against 0.6729; at 30–44, 0.5808 against 0.5785; at 0–4, 0.6915 against 0.6926). On the playout positions of section 8.1, the early correlation with the win rate *fell*, from 0.51 for base to 0.12 for more3-22, while the late one stayed at 0.58; on the move-ranking children of section 8.4, no fit ordered early children better than chance (more3-22: tau −0.022, −0.098 to 0.056). The note's untested reading: the extra games were played by other champions, under whose play early positions are worth other amounts, diluting the early signal.

**The method and result, part 2: other bots' positions.** Round 1 of the tournament of 2026-11-30 (chapter 3), 1 000 games among five hand-written bots up to 181 Elo apart, was replayed exactly from its seeds, giving 43 816 positions that self-play never reaches. Their results say more about who played than about the position, so each was labelled by a teacher, the released network searching 10 000 nodes, as in section 8.3. Their 39 152 training positions (the rest held out), added to A-more's train set (1.1% more rows), changed the test log-loss by **+0.00004 (−0.00036 to +0.00045)**: **no effect** by the same kind of rule. The fit did learn them (its loss on held-out bot positions fell by 0.00158, −0.00220 to −0.00100), but that did not transfer to the self-play test.

**What it means.** More of the same self-play is a real but small lever, about a third of the bar, all of it after the opening, not where the weakness is. In the terms of section 8.5.2: late, the curve was still rising; early, it is flat at a coin, and the limit there is not the number of 0-or-1 labels.

> [!WARNING]
> **Pitfall: duplicates across the split.** Deterministic bots repeat games ([section 6.6](06-self-play.md#66-exploration-through-random-openings)). A test game that reappears in training under another seed makes the test measure memory, not prediction. The project dropped repeated games *before* splitting, and found that "identical" needs care: a check on the saved columns alone would have dropped 723 games, though only 85 were true repeats; the rest agreed in every saved column but differed in their moves.

## 8.6 Auxiliary (extra) training targets

### 8.6.1 Intuition: learning to drive by predicting the traffic

A learner driver told only "did you arrive safely?" gets one bit per trip. A better instructor also asks at every corner "where will that cyclist be in three seconds?": a quick, clean answer that makes the learner notice what matters. That is the hope behind **auxiliary targets** (**multi-task learning**): train one network on several related questions, so its shared part learns a richer description of the input, and use only the main answer. The hope can fail: an extra question easy to answer from what the learner already sees teaches nothing, and a small learner attending to two things may do each a little worse.

The owner's rule of thumb was "minimise access to my own goal, keep access to the opponent's". The features describe the access *now* (edge-disjoint paths into each goal, chapter 2); its value a few moves later the network must learn to foresee.

### 8.6.2 The mathematics: shared layers, several heads, one weighted loss

**The architecture.** Chapter 5's network computes a hidden layer $\mathbf{h} = \mathrm{ReLU}(\mathbf{W}^{(1)} \mathbf{a} + \mathbf{b}^{(1)})$ of 64 units from the inputs $\mathbf{a}$, and the value logit from it. An auxiliary model adds a second output layer, a **head**, on the same $\mathbf{h}$:

$$
z = z_{\text{lin}} + \mathbf{w}^{(2)\top} \mathbf{h} + b^{(2)} \quad \text{(the value)}, \qquad \mathbf{o} = \mathbf{U} \mathbf{h} + \mathbf{c} \quad \text{(the extra outputs)}.
$$

Only $z$ is exported and used in play; $\mathbf{o}$ exists during training only, so the engine, the model file and the cost of a leaf do not change.

**Targets with classes: the softmax.** Some extra targets take one of $n_{\text{class}}$ classes (the number of paths into a goal, capped at 3, has $n_{\text{class}} = 4$ values: 0, 1, 2, 3). For such a target, $n_{\text{class}}$ outputs $o_1, \dots, o_{n_{\text{class}}}$ are turned into probabilities by the **softmax**,

$$
\hat q_c = \frac{e^{o_c}}{\sum_{c'=1}^{n_{\text{class}}} e^{o_{c'}}}, \qquad c = 1, \dots, n_{\text{class}},
$$

which are positive and sum to 1; with $n_{\text{class}} = 2$ it reduces to the sigmoid: dividing the numerator and denominator by $e^{o_2}$, $\hat q_2 = e^{o_2}/(e^{o_1} + e^{o_2}) = 1/(1 + e^{-(o_2 - o_1)}) = \sigma(o_2 - o_1)$, and $\hat q_1 = 1 - \hat q_2$. Adding the same constant to every $o_c$ changes nothing, so only differences matter, which is why two classes need one logit (chapter 4). The loss for a true class $c^\ast$ is the cross-entropy $-\ln \hat q_{c^\ast}$, chapter 4's log-loss for more than two outcomes. A target with a number as its answer (the moves left in the game) uses the squared error instead.

**The combined loss.** With the value loss $L_v$ (log-loss against the game result), $J$ extra losses $L_1, \dots, L_J$ (indexed by $r$) and a weight $\omega \ge 0$ (the project's notes call it λ; in this book $\lambda$ is the strength of L2 regularisation),

$$
L = L_v + \omega \cdot \frac1J \sum_{r=1}^J L_r + (\text{the L2 term}).
$$

A row whose target lies beyond the end of its game has no target and is left out of that loss (a *masked* target), not filled in.

**What the shared layer feels.** By the chain rule ([section 5.4](05-neural-networks.md#54-backpropagation-and-the-computational-graph)), the gradient of $L$ with respect to a first-layer weight $W^{(1)}_{jk}$ is

$$
\frac{\partial L}{\partial W^{(1)}_{jk}} = \frac{\partial L_v}{\partial W^{(1)}_{jk}} + \frac{\omega}{J} \sum_{r=1}^{J} \frac{\partial L_r}{\partial W^{(1)}_{jk}},
$$

because $L$ is a sum and each term depends on $W^{(1)}$ through the same $\mathbf{h}$. Write $\mathbf{g}_v$ for the gradient of $L_v$ and $\mathbf{g}_x = \frac1J \sum_r \nabla L_r$ for that of the mean extra loss, as vectors over all shared weights. A small plain gradient step (Adam's steps differ, but the first-order argument is the same in spirit) $-\eta(\mathbf{g}_v + \omega \mathbf{g}_x)$ changes the value loss by about

$$
\Delta L_v \approx -\eta\, \mathbf{g}_v^\top (\mathbf{g}_v + \omega \mathbf{g}_x) = -\eta \bigl( \lVert \mathbf{g}_v \rVert^2 + \omega\, \mathbf{g}_v^\top \mathbf{g}_x \bigr)
$$

(the first-order Taylor expansion, $L_v(\theta + \Delta\theta) \approx L_v(\theta) + \mathbf{g}_v^\top \Delta\theta$). When $\mathbf{g}_v^\top \mathbf{g}_x > 0$, the two tasks pull the shared weights the same way and the extra task speeds the value's learning. When it is negative, the extra task pulls against the value, and a large $\omega$ can make the value worse. Over a whole fit the same holds in a softer form: 64 units can represent only so much, and units spent on the extra targets are not spent on the value.

### 8.6.3 Case study: future goal access as extra targets

**The question.** Does a model fitted with extra targets predict game results better than the same model without them, on the same data and test games?

**The method.**

- **Data.** The released network's window again (iterations 6–8, 554 665 rows after duplicates, the split of section 8.5). No game is played or replayed.
- **Extra targets, per row,** all computable from the saved rows: for 2 and 6 complete moves of the same side later (the row 4 or 12 rows on, since rows alternate sides), the side's number of paths into its own goal, into the attacked goal (each 0–3) and its seal state (4 classes); and the moves left in the game (standardised, squared error). Seven extra losses. The targets 2 moves on exist for 91% of the rows, 6 moves on for 72%.
- **Fits.** `learn/train_mlp.py` with the released network's settings, 64 hidden units, the epoch chosen by the validation loss *of the value*: $\omega = 0$ (model A again, fitted this time by the training loop's own trainer: float64, without mirroring, from the run's start model; its test loss, 0.63263, is close to but not equal to the 0.63230 of section 8.5) and $\omega = $ 0.1, 0.3, 1 and 3, fixed before any run.

The extra losses, as the trainer computes them:

Excerpt: `learn/train_mlp.py@84a9a61:237-247`

```python
def extra_losses(out: torch.Tensor, cls: torch.Tensor, left: torch.Tensor) -> torch.Tensor:
    """The extra losses (E45), one per target: the cross-entropy of each class
    target over the rows that have it (0 when none has), then the squared
    error of the standardised moves left."""
    losses = []
    for j in range(cls.shape[1]):
        c = cls[:, j]
        sum_ = torch.nn.functional.cross_entropy(out[:, CLASSES * j : CLASSES * (j + 1)], c, ignore_index=-1, reduction="sum")
        losses.append(sum_ / max(int((c >= 0).sum()), 1))
    losses.append(((out[:, -1] - left) ** 2).mean())
    return torch.stack(losses)
```

1. **Line 1.** The inputs for one mini-batch (`torch.Tensor` is the library's array type): the head's outputs `out`, the class targets `cls` (−1 where missing) and the standardised moves left `left`.
2. **Lines 5–9.** For each of the six class targets, the softmax cross-entropy of section 8.6.2 on the head's four outputs for it (`CLASSES` is 4), summed over the rows that have the target (`ignore_index=-1` is the masking) and divided by their number.
3. **Line 10.** The seventh loss: the mean squared error of the last output against the moves left.
4. **Line 11.** The seven losses as one tensor. In the training loop the loss of a batch is the value's log-loss plus `lam` times the mean of these seven plus the L2 term: the formula of section 8.6.2 with $J = 7$.

**The rule, committed before any full run.** $\omega^\ast$ is the $\omega > 0$ with the lowest validation loss of the value; $D_{\text{aux}} = \mathrm{LL}(\omega^\ast) - \mathrm{LL}(\text{A})$, the difference of the test log-losses (LL) per row, with its 95% bootstrap interval over games; $\Delta = 0.00283$.

1. **Help** if the upper end of $D_{\text{aux}}$'s interval is below 0 and $D_{\text{aux}} \le -\Delta$;
2. **help, below the control-match margin** if the upper end is below 0 but $D_{\text{aux}} > -\Delta$;
3. **hurt** if the lower end of the interval is above 0;
4. **no measurable effect** otherwise.

**The result.** Run on 2026-12-13 on the development machine, 3 cores, 11 minutes in all:

| model | epoch | validation | test | $D_{\text{aux}}$ = test − A (95%) |
|---|---|---|---|---|
| A ($\omega = 0$) | 28 | 0.62770 | 0.63263 | — |
| **$\omega = 0.1$** ($\omega^\ast$) | 28 | **0.62846** | 0.63342 | **+0.00079 (+0.00047 to +0.00109)** |
| $\omega = 0.3$ | 28 | 0.62874 | 0.63378 | +0.00115 (+0.00077 to +0.00151) |
| $\omega = 1$ | 28 | 0.62983 | 0.63468 | +0.00204 (+0.00158 to +0.00253) |
| $\omega = 3$ | 28 | 0.63054 | 0.63536 | +0.00273 (+0.00207 to +0.00339) |

**The verdict by the rule: extra targets hurt (rule 3).** The lower end of $D_{\text{aux}}$'s interval, +0.00047, is above 0. The loss is small, 0.28 of the margin (`worked.py` example 8.9), but reliable, and it grows with $\omega$.

**Reported only: the heads did learn.** At the chosen epoch, the validation losses of the extra heads, against what a prediction from the train frequencies alone (without the position) would score:

| target | without the position | $\omega = 0.1$ | $\omega = 3$ |
|---|---|---|---|
| paths into own goal, 2 moves on | 0.434 | 0.217 | 0.195 |
| paths into the attacked goal, 2 moves on | 0.481 | 0.264 | 0.242 |
| seal state, 2 moves on | 0.345 | 0.138 | 0.127 |
| paths into own goal, 6 moves on | 0.513 | 0.358 | 0.345 |
| moves left (squared error, standard units) | 1.005 | 0.364 | 0.355 |

At $\omega = 0.1$ the head halves the uncertainty about one's own goal access two moves on ($0.217/0.434 = $ 0.50; six moves on, 0.70; the moves left, 0.36; `worked.py` example 8.9). Most of the increase in the value's loss was late (on each game's last move, 0.134 for A against 0.136 to 0.179); early, every model stayed within 0.002 of a coin, and the move-ranking taus of section 8.4 did not move.

**What it means.**

- **A head that learns is not a head that helps.** The shared layer learned to foresee goal access, yet that did not improve the prediction of the result, and the capacity it took cost a little, mostly in the endgame.
- **A likely reading** (the note's inference, not tested): future access is largely predictable from today's features (the current paths and distances say most of what they will be two moves later), so learning it adds little the value could not already read, and the 64 units are split between two jobs. (In the terms of section 8.6.2, untested: $\mathbf{g}_v^\top \mathbf{g}_x < 0$ on average.)
- **What it does not test.** The targets shaped a representation; they did not change what the search optimises. A bot that used future access *in its search* would be a different experiment.

> [!NOTE]
> **How this was produced.** Every run used the project's own machines, from 11 minutes to about 2 hours each. **Not** in the repository: the self-play rows the fits read (about 106 000 games, 65 MB) and the fitted models of section 8.6. Committed: the notes, reports, scripts, the models of section 8.5 (`.ai/specs/research/2026-12-13-a-more/s01/`) and the playout and score files of sections 8.1, 8.3 and 8.4. The exercises recompute statistics; they never replay games.

## Key takeaways

- A game result is a noisy label. The best achievable log-loss is the average binary entropy of the true values, a **noise floor**; only the distance above it can be removed by a better model.
- **Playouts** measure the spread of true values once the binomial noise $E[v(1-v)]/n$ is subtracted. Early positions were decided (spread 0.158), yet each early label carried about a tenth of a clean label, and every model sat at a coin.
- **Kendall's tau** counts pairs ordered alike, $(1 + \tau)/2$ of them right, and ignores increasing transformations: what a search needs. With a two-valued truth, use the AUC.
- A **teacher** is worth distilling only where it is sharper than the student. The deep search passed its test only through seven forced wins. Check a measure without the cases that could carry it.
- Against a **split-half noise ceiling**, the released network ordered open early moves at 0.18 of the ceiling, its 200 000-node search at 0.40: a ranking gap in both.
- On the running example, a late position, the network put all 15 safe moves in its top 35 of 134 (AUC 0.9070); the first linear learned evaluation scored them worse than chance (0.2560).
- **More data** helped by about a third of the bar, almost all after move 20; **other bots' positions** had no effect; **extra targets** made the value slightly worse although their heads learned. Together these rule-fixed verdicts located the problem: the early game.

## Exercises

### Check yourself

**Exercise 8.1.** A perfect model, which knows every position's true win probability, is evaluated on early positions whose true values are all exactly 0.5. What is its log-loss, and why is it not 0?

<details><summary>Answer</summary>

$\ln 2 = 0.6931$, the binary entropy $H(0.5)$. The model predicts 0.5, which is right, but each label is still a coin flip, and the log-loss charges $-\ln 0.5$ on every row whichever way the game went. That is the noise floor of section 8.1.2: no model can go below it on these labels.

</details>

**Exercise 8.2.** A model's scores are replaced by their sigmoids, $\sigma(z/1000)$. Which of these change: its Kendall tau against a set of win rates, its Pearson correlation with them, its AUC for safe moves?

<details><summary>Answer</summary>

Only the Pearson correlation can change. The sigmoid is strictly increasing, so it keeps the order of the scores; Kendall's tau and the AUC depend only on that order. Pearson's $r$ measures how well a straight line fits, and a sigmoid bends the scale.

</details>

**Exercise 8.3.** In the move-ranking study, why is a scorer compared with **one half** of each child's playouts rather than with all 48?

<details><summary>Answer</summary>

Because the ceiling is measured half against half: two sets of 24 playouts. Comparing a scorer with one half of 24 playouts puts the same amount of noise on the truth's side as in the ceiling, so the ratio of the two compares like with like. Against all 48 the truth is less noisy, and the scorer's tau would rise for that reason alone.

</details>

**Exercise 8.4.** Step 0's rule passed. Why did the project nevertheless conclude that search-score labels were unlikely to fix the early predictions?

<details><summary>Answer</summary>

Because the pass came from 7 forced wins among the 100 early positions, which the search proves and the playouts confirm. On the 93 open positions the teacher's correlation was 0.084 and its mean distance from 50% 0.012, against the student-like model's 0.026 and 0.014: both about a coin. Early, the teacher is sharper only where it can prove a result, not where the weakness lies.

</details>

**Exercise 8.5.** With extra targets, the heads learned to predict future goal access well (the uncertainty two moves on halved), yet the value output got worse. How can both be true?

<details><summary>Answer</summary>

The heads and the value share one hidden layer of 64 units. If what the extra targets teach it does not help predict the result (future access is largely predictable from the current features), the value loses capacity, or the extra gradient pulls the shared weights away from what it needs ($\mathbf{g}_v^\top \mathbf{g}_x < 0$ in section 8.6.2). A good auxiliary head is necessary for a gain, not sufficient.

</details>

### Pen and paper

**Exercise 8.6.** (a) A position has true value $v$ and is played out $n$ times; $\bar y$ is the win rate. Show that $E[\bar y(1 - \bar y)] = v(1 - v)(n - 1)/n$. (b) The 50 late positions of section 8.1 have a sample variance of win rates of 0.1322 and an average $\bar y(1-\bar y)/(n-1)$ of 0.0050 with $n = 24$. Estimate their spread. (c) How many playouts per position would make the binomial part of a 50/50 position's variance a tenth of the early group's signal variance, 0.0250?

**Exercise 8.7.** Four moves have scores $x = (3, 1, 2, 2)$ and win rates $y = (0.6, 0.4, 0.5, 0.7)$. (a) List the six pairs and classify each as concordant, discordant or tied. (b) Compute $\tau_a$ and $\tau_b$. (c) Which single change of one score would make $\tau_b$ as large as possible, and what is $\tau_b$ then?

**Exercise 8.8.** Half of a set of positions are worth $v = 0.2$ and half $v = 0.8$. (a) What is the noise floor of the log-loss on them? (b) What does a model that always predicts 0.5 score, and how much of its loss could a perfect model remove? (c) What share of the variance of the labels is signal? Compare with the project's early positions.

**Exercise 8.9.** A shared weight vector $\theta$ has value gradient $\mathbf{g}_v = (2, 1)$ and extra-target gradient $\mathbf{g}_x = (-2, 1)$. (a) For a step $-\eta(\mathbf{g}_v + \omega \mathbf{g}_x)$ with $\eta = 0.01$, compute the first-order change of the value loss for $\omega = 0.1$, $1$ and $3$. (b) For which $\omega$ does the first-order change of $L_v$ become positive? (c) Relate the result to the table of section 8.6.3.

### With the code

**Exercise 8.10.** Reproduce step 0's verdict from its committed files (numpy only, about 2 seconds):

```bash
E=.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early
S=.ai/specs/research/2026-12-13-search-score-step0
python3 learn/early_positions.py teacher $E/playouts.csv $E/report.json \
    200000=$S/score-200k.csv 1000000=$S/score-1m.csv --sample $S/a128-sample.npz
```

Find in the output the early correlation and mean distance at each depth, the number of forced positions, the measures without them, and the verdict. Then, in a few lines of Python, recompute the early correlation without the forced positions by reading `score-200k.csv` and the BotFirst rows of `playouts.csv` yourself.

**Exercise 8.11.** Run the section 8.4 command (Run it yourself box) and check its numbers against the chapter. Then add the static scores of the more-data fits as extra scorers, for example `base64=.ai/specs/research/2026-12-13-a-more/s01/score-base-64.csv more=.ai/specs/research/2026-12-13-a-more/s01/score-more3-22-64.csv`, and say whether more data closed the ranking gap.

**Exercise 8.12.** (Needs the build of section 2.2.2, which [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) describes; under a minute.) In the GHCi session of section 8.2.3, replace the released network by the linear loop's last champion (chapter 6), `learn/runs/linear/models/it24.json`. Report the ranks of the safe moves, the rank of `N SW` and the AUC. Where does the champion stand between the first linear learned evaluation and the network, and what does that suggest about what the network gained?

## Sources

| Claim | Source |
|---|---|
| The diagnosis followed the node-matrix comparison; its questions and order; the next step asked where level 5 loses | `.ai/specs/research/2026-12-13-search-score-step0/README.md:96-232`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:3` |
| Test log-loss by searched move $k$ for the linear model, the wider refitted network and the richer input; no model better than a coin for the first 20 moves; the two possible causes | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:224-253`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:108` |
| The playout test: positions, it06 at 10 000 nodes, 24 playouts, noise 0.1, two arms, the measures | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:255-266` |
| The playout rule (control, balanced/decided, first move) | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:268-279` |
| The playout results: 7 200 games, 70 minutes; spreads, noise, shares, first-move values, the wider refitted network's correlation and distance; verdicts; the 0.635 estimate; the caveats | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:281-314`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/report.json` |
| The spread estimator | `learn/early_positions.py:121-125` |
| Early spread 0.0344 − 0.0093, late 0.1322 − 0.0050; 27% and 82%; ±0.102 | derived: `worked.py` example 8.1 from `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/playouts.csv` |
| About a tenth of a clean label (the share is recomputed in example 8.2 of worked.py) | `.ai/specs/research/2026-12-13-search-score-step0/README.md:131` |
| Share of signal in the mean of $k$ early labels: 0.10, 0.5, 0.9 at $k$ = 1, 9, 80 | derived: $\sigma_v^2 = 0.0251$, $E[v(1-v)] = 0.2235$ from the playouts, as in `worked.py` example 8.1 |
| Binary entropies 0.6931, 0.6109, 0.6424; excess 0.0508 | derived: `worked.py` example 8.3 |
| Kendall's tau-b of one position (seed 1072329, $k$ 8): win rates, static scores, 11 and 4 pairs | derived: `worked.py` example 8.4 from `.ai/specs/research/2026-12-13-move-ranking/playouts.csv` and `score-static.csv` |
| The running example: 185 moves, 15 safe; the safe list | `test/fixtures/tactics.txt:3`, `test/fixtures/owner-trap-1.txt` |
| The released network's model file; its verdict of about 7% | `learn/runs/mlp-a/models/it08.json`; derived: chapter 5, section 5.3.3 |
| The network's ranks of the safe moves, `N SW` 109th, the best three moves, AUC 0.9070 (1619 of 1785) and 0.9349 over 185; the first linear learned evaluation's AUC 0.2560; tau-b 0.368 and −0.220 | derived: the GHCi session of section 8.2.3 at the pin (`learn/runs/mlp-a/models/it08.json`, `learn/runs/g3-sanity/models/it02.json`), `worked.py` example 8.5 |
| The first linear learned evaluation's ranks of the safe moves (1, then 49th to 133rd) | derived: chapter 4, section 4.2.3, and the GHCi session of section 8.2.3 with `learn/runs/g3-sanity/models/it02.json` |
| The search-score brief: teacher, cost, the label scale, the 0.0028 margin, the known limits | `.ai/specs/briefs/2026-12-13-search-score-labels.md:9-55`, `.ai/specs/briefs/2026-12-13-search-score-labels.md:79`, `.ai/specs/briefs/2026-12-13-search-score-labels.md:95-100` |
| Step 0: question, method, rule, limits | `.ai/specs/research/2026-12-13-search-score-step0/README.md:7-43` |
| Step 0 results: 12 minutes, 61 s and 231 s; the table; the verdict; the forced positions and the measures without them; what it means | `.ai/specs/research/2026-12-13-search-score-step0/README.md:45-80`, `.ai/specs/research/2026-12-13-search-score-step0/step0.log`, `.ai/specs/research/2026-12-13-search-score-step0/report.json` |
| Step 0 recomputed: early 0.6494 and 0.0465, late 0.8571 and 0.2754; without forced 0.0839 and 0.0123 | derived: `worked.py` example 8.6 from `score-200k.csv` and the playouts |
| The playout function | `src/PaperSoccer/SelfPlay.hs:565-583` |
| The cap of 300 complete moves (`moveCap`) | `src/PaperSoccer/SelfPlay.hs:171-172` |
| ±0.072 at 48 playouts | derived: $\sqrt{0.25/48}$ |
| The released network as the strongest bot; level 5 at 1 s, about 75 000 nodes in play | `docs/engine.md:55`, `.ai/specs/briefs/2026-12-13-search-score-labels.md:79` |
| The bulk labelling was not run at the book pin | `.ai/specs/research/2026-12-13-search-score-step0/README.md:80`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:3`, `.ai/specs/backlog.md:92-110` (only the later steps are filed); no research note of it at the pin |
| The four cheap next steps; the search uses only the order of leaf scores | `.ai/specs/research/2026-12-13-search-score-step0/README.md:96-232` |
| The move-ranking study: question, method, rule, limits | `.ai/specs/research/2026-12-13-move-ranking/README.md:5-46` |
| Its results, verdict and reported-only numbers (pairs, bot's move, +0.081, proofs) | `.ai/specs/research/2026-12-13-move-ranking/README.md:48-90`, `.ai/specs/research/2026-12-13-move-ranking/report.json` |
| Kendall's tau-b and the split-half loop | `learn/early_positions.py:269-281`, `learn/early_positions.py:337-345` |
| Ratios 0.18 and 0.40, gain 0.22; 62%, 52%, 51%, 55% | derived: `worked.py` example 8.7 |
| A perfect scorer between 0.238 and 0.49; estimate 0.41, ratio 1.7; the bar 43% of it; static a tenth | `.ai/specs/research/2026-12-13-move-ranking/report.json` (`ceiling_vs_half_estimate` 0.4133), `learn/early_positions.py:378-383`; derived: section 8.4.2, $0.4133/0.2382$, $0.75 \cdot 0.238/0.4133$, $0.043/0.4133$ |
| The paired bootstrap over games, 2 000 resamples | `learn/matrix_compare.py:233-244`, `.ai/specs/research/2026-12-13-a-more/README.md:36` |
| The linear-to-network gap 0.00849 (0.00582 to 0.01112), about 110 Elo; the margin 0.00283, about 35 Elo | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:110-118`, `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:184-200` |
| More data: question, data, fits, rule | `.ai/specs/research/2026-12-13-a-more/README.md:5-54` |
| More data, part 1: rows, check, tables, verdict, phases, playout correlations, ranking taus, the reading | `.ai/specs/research/2026-12-13-a-more/README.md:119-212` |
| Part 2: round 1 replayed, 43 816 positions, labels by the teacher, +0.00004, the held-out bot rows | `.ai/specs/research/2026-12-13-a-more/README.md:56-91`, `.ai/specs/research/2026-12-13-a-more/README.md:214-266` |
| 0.36 of the margin; 13.1 Elo; 6.7 and 7.9 times the rows; 2.81 | derived: `worked.py` example 8.8 |
| Duplicates: 723 games by the saved columns, 85 true repeats; dropped before the split | `.ai/specs/research/2026-12-13-a-more/README.md:19-20`, `.ai/specs/research/2026-12-13-extra-targets/README.md:16`, `.ai/specs/research/2026-12-13-extra-targets/README.md:93` |
| Extra targets: question, data, models, measures, rule, limits | `.ai/specs/research/2026-12-13-extra-targets/README.md:7-62` |
| Extra targets: results, verdict, phases, heads, reading | `.ai/specs/research/2026-12-13-extra-targets/README.md:74-174` |
| The extra losses in the trainer; the training loss with `lam` | `learn/train_mlp.py:237-247`, `learn/train_mlp.py:305-307` |
| Head ratios 0.50, 0.70, 0.36; 0.28 of the margin | derived: `worked.py` example 8.9 |
| Machines, hours, what is and is not committed | `.ai/specs/research/2026-12-13-a-more/README.md:121`, `.ai/specs/research/2026-12-13-extra-targets/README.md:76-91`, `.ai/specs/research/2026-12-13-move-ranking/README.md:50`, `.ai/specs/research/2026-12-13-search-score-step0/README.md:103` |
