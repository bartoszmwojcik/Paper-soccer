# Chapter 3. Measuring strength

**Prerequisites:** [chapter 0](00-preface-and-the-game.md), and from your courses: the binomial distribution, expectation and variance, the normal approximation, logarithms, and partial derivatives. Chapters [1](01-games-as-search.md) and [2](02-evaluation-by-hand.md) (search and evaluation) help but are not needed: this chapter says in one sentence what each bot is.
**Reading time:** about 1 h 30 min, plus about 1 h for the exercises.

## Learning objectives

After this chapter you can:

- compute a win rate, its binomial standard error, and the noise of a match of $n$ games;
- convert a score into an Elo difference and back;
- write down the Bradley–Terry model, derive its maximum-likelihood condition, and run its MM iteration by hand;
- design a round robin with paired openings, and say why degenerate openings are dropped;
- compute a percentile bootstrap interval and choose the unit to resample (game, seed, or cluster of seeds);
- estimate a match's resolution in Elo, and the games a given resolution needs;
- write a decision rule before the results, and recognise peeking, multiple comparisons and timed games compared across machines;
- check with χ² whether one rating per player explains a win matrix.

## Summary

To know whether a change made a bot stronger, you make bots play and count, and the count is noisy. This chapter teaches how to separate strength from noise: the win rate and its standard error, Elo, the Bradley–Terry model fitted by maximum likelihood, tournaments with every opening played twice with colours swapped, bootstrap intervals that resample whole openings, the number of games a question needs, decision rules written before the first game, and a check that one number per bot honestly summarises a table of results. Two cases carry the chapter: the tournament of 2026-11-30, which put the project's hand-written bots on one scale, and the release of the faster level 5 on 2026-12-16, which a rule fixed before the match let through at +60 Elo, with a 95% interval of +28 to +98.

## 3.1 Win rates and their noise

### 3.1.1 Intuition: the coin that might be bent

Someone hands you a coin and says it is bent towards heads. You toss it twenty times and get 14 heads. Is it bent? Perhaps. But a fair coin gives 14 or more heads in twenty tosses about once in seventeen tries, so a fair coin would sometimes fool you. Get 280 heads in four hundred tosses, and nobody will doubt you.

A match between two bots is the same experiment. Each game is a toss; "heads" is a win for the first bot. The share of games it wins, its *win rate*, is our estimate of how often it would win if they played forever. Two facts about it matter:

1. **It is noisy**, and the noise is larger than intuition suggests. Twenty games tell you little.
2. **The noise shrinks slowly.** To halve it you need four times as many games, not twice as many.

A third fact is special to programs: deterministic bots play the same game from the same opening every time ([chapter 0, section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)). Such a match is repeatable, not precise: one sample of openings, frozen.

### 3.1.2 The mathematics: the binomial model and its standard error

Two bots, $A$ and $B$, play $n$ games. Paper soccer has no draws ([chapter 0](00-preface-and-the-game.md#022-the-rules-precisely)), so each game is a win for one of them. (The project's matches stop a game after 300 complete moves and count it half to each side, but no game in this chapter's data reached that limit, so we can ignore it.) We model the games as **independent** and each won by $A$ with the same probability $p$, the *true win rate*. The number of games $A$ wins, $k$, is then a binomial random variable:

$$
P(k = j) = \binom{n}{j} p^j (1 - p)^{n - j}, \qquad j = 0, 1, \dots, n.
$$

The **measured win rate** (also called the *score*) is $\hat{p} = k / n$. From the binomial distribution, $\mathbb{E}[k] = np$ and $\mathrm{Var}(k) = np(1 - p)$, so

$$
\mathbb{E}[\hat{p}] = \frac{np}{n} = p, \qquad \mathrm{Var}(\hat{p}) = \frac{np(1-p)}{n^2} = \frac{p(1 - p)}{n}.
$$

The first equation says $\hat{p}$ is *unbiased*: on average it is right. The second says how far it typically misses. The square root of the variance of an estimate is its **standard error**:

$$
\mathrm{SE}(\hat{p}) = \sqrt{\frac{p(1 - p)}{n}}.
$$

We do not know $p$, so in practice we put $\hat{p}$ in its place. Note the $\sqrt{n}$ in the denominator: four times the games, half the standard error. This is fact 2 of the intuition.

For $n$ of a few dozen or more, the central limit theorem says $\hat{p}$ is roughly normal with mean $p$ and standard deviation $\mathrm{SE}$. A normal variable lies within $1.96$ standard deviations of its mean with probability 0.95, so

$$
\hat{p} \pm 1.96 \, \mathrm{SE}(\hat{p})
$$

is an approximate **95% confidence interval** for $p$ (section 3.5 says exactly what "95%" means there).

**Worked example (`worked.py` example 3.2).** How noisy is a match between two *equal* bots, $p = 0.5$? Then $p(1-p) = 0.25$ and $1.96 \sqrt{0.25 / n}$ is, in percentage points:

| games $n$ | $1.96\,\mathrm{SE}$ |
|---|---|
| 20 | ±21.9 points |
| 40 | ±15.5 points |
| 60 | ±12.7 points |
| 100 | ±9.8 points |
| 400 | ±4.9 points |

So a 20-game match between equal bots can, one time in twenty, end further from 50% than 28% or 72%. The project's notes give this table rounded: "at 20 games one result is noisy by about ±22 points (95%), at 40 by ±15, at 60 by ±13, at 100 by ±10". Another note counts in games instead: at 40 games one standard deviation of a win count is $\sqrt{40 \cdot 0.25} =$ 3.16 games, "about ±3 games".

> [!WARNING]
> **Pitfall: the model's assumptions.** The binomial model assumes independent games with one fixed $p$. Two games of a project match that start from the same opening are not independent (section 3.4), and a fixed $p$ assumes the two bots do not change between games. Every interval in this section is only as good as those assumptions. Section 3.5 removes the first one.

### 3.1.3 Case study: the ordering test of the levels

**The question.** The app has five bot levels ([chapter 0, section 0.4.1](00-preface-and-the-game.md#041-the-five-levels-of-the-app)). The project wanted an automatic test, run with the rest of its test suite before any change is accepted, that fails if a change makes a level weaker than the one below it. The project calls it "the gate"; we call it **the ordering test of the levels**.

**The method.** For each pair of neighbouring levels, the test suite (`test/BotSpec.hs`) plays a **seeded series**: one game on each seed from 1 to 20. Each seed fixes four random opening passes, so the twenty games start from different positions, and the seed's parity (even or odd) decides which of the two bots moves first, so each bot moves first in about half the games. In the test the search levels think by a node budget (200 000 positions per move), not by the clock, so the games are deterministic. The stronger level must win a set number of the twenty games:

- for most pairs, **more than half**: 11 of 20;
- when the stronger level is one of the engine's *full searches*, **70%**: 14 of 20 ([chapter 1](01-games-as-search.md#143-case-study-the-engines-search) explains the full search). One exception, the pair level 3 < level 4, needs only more than half: the owner chose level 3's bot for its measured strength, and the search above it beats it clearly in longer matches but not by 70% of twenty games.

Excerpt: `test/BotSpec.hs@84a9a61:294-298`

```haskell
requiredWins :: Level -> Level -> Int -> Int
requiredWins weak strong n = case (levelAlgorithm weak, levelAlgorithm strong) of
  (AlphaBetaRetreat _, _) -> n `div` 2 + 1
  (_, Search _) -> (7 * n + 9) `div` 10
  _ -> n `div` 2 + 1
```

1. `requiredWins` takes the weaker level, the stronger level and the number of games $n$, and returns the number of wins the stronger level needs (types and signatures: [Appendix B](appendix-b-reading-haskell.md#b2-types-and-type-signatures)).
2. It looks at the pair of algorithms with a `case`. `levelAlgorithm` reads a level's algorithm: `AlphaBetaRetreat _` is level 3's retreat bot, `Search _` is the full search (levels 4 and 5), and `_` matches anything ([Appendix B, section B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
3. If the weaker level is the retreat bot (level 3), any stronger level needs $\lfloor n/2 \rfloor + 1$ wins, that is more than half. `div` is integer division ([Appendix B, section B.5](appendix-b-reading-haskell.md#b5-applying-functions-operators-and-precedence)).
4. Otherwise, if the stronger level is a full search, it needs $\lfloor (7n + 9)/10 \rfloor$ wins. Adding 9 before the integer division rounds $0.7n$ *up*: for $n = 20$, $(140 + 9) \,\mathrm{div}\, 10 =$ 14 wins (`worked.py` example 3.3).
5. Every other pair needs more than half.

**The result.** On 2026-11-30 the trap-aware search (`strong`, a full search with the trap-aware evaluation of [chapter 2](02-evaluation-by-hand.md#223-case-study-the-trap-aware-evaluation-in-the-search)) was level 4, and the goal-access search (`search-access`) was about to become level 5 (it is level 4 today). In their pair of the test, the goal-access search moved first on the even seeds only. It won **15 of 20**, where 14 were needed. The project also played the other twenty games, each opening with the colours the other way round (section 3.4 explains this pairing); over all 40 games it won 28. Today the top pair is level 4 against level 5, the released network, with the same 70% bar, and the network "wins 14 of 20 here (14 needed)".

**Worked example (`worked.py` example 3.1).** What does 15 of 20 say about the true win rate? $\hat{p} = 15/20 = 0.75$, $\mathrm{SE} = \sqrt{0.75 \cdot 0.25 / 20} = \sqrt{0.009375} = 0.0968$, and the normal interval is $0.75 \pm 1.96 \cdot 0.0968$, that is **0.560 to 0.940**. Twenty games cannot tell a bot that wins 56% of its games from one that wins 94%.

**What it means, and what it does not.** How well does such a test sort levels? Suppose the games were independent with a fixed $p$. The probability of passing is a binomial tail, $P(k \ge k_{\min}) = \sum_{j = k_{\min}}^{20} \binom{20}{j} p^j (1-p)^{20-j}$ (`worked.py` example 3.3):

| true win rate $p$ | needs 11 of 20 | needs 14 of 20 |
|---|---|---|
| 0.50 (the levels are equal) | 0.4119 | 0.0577 |
| 0.70 | — | 0.6080 |
| 0.75 | — | 0.7858 |

(A dash: not computed; the more-than-half bar applies to pairs where neither level is a full search.)

Under "more than half", two *equal* levels pass 41% of the time. Under the 70% bar, a level that truly wins 70% of its games fails 39% of the time. Neither bar is a precise instrument; both are cheap alarms that catch a gross regression.

But the test does not fail at random: it plays the same twenty games on every run. The randomness in the table is in *which twenty openings* seeds 1–20 happen to give. The project knows its margin is thin: "the gate is deterministic, but the margin is one game: a change to either bot re-measures the pair before it touches the bar."

> [!WARNING]
> **Pitfall: deterministic games that do not vary.** A deterministic test with fixed seeds gives the same answer every time, which feels like certainty; the noise is still there, frozen into the choice of seeds. [Chapter 11](11-openings-and-limits.md#112-games-that-do-not-vary) measures how much variety the project's openings really give.

## 3.2 Elo and the expected score

### 3.2.1 Intuition: a ruler for strength

A win rate belongs to a pair, and ten bots make forty-five pairs. We would rather give each bot **one number**, a *rating*, so that the difference between two ratings predicts how their match goes. Chess does this with the **Elo** scale, named after its designer, Arpad Elo. A rating difference of 0 predicts an even match; a difference of a hundred or so points predicts that the stronger side scores about two games in three; a difference of several hundred predicts a rout.

The scale has no natural zero; only differences mean something. A tournament therefore fixes one player at 0, the **anchor**, and gives every other player's rating relative to it. The project's tournament anchors its simplest bot, a search with no evaluation at all, at 0; it is also the weakest of the six.

### 3.2.2 The mathematics: the expected score

Write $R_A$ and $R_B$ for the ratings and $D = R_A - R_B$ for their difference. The Elo model says the **expected score** of $A$ (its expected share of the games) is

$$
E(D) = \frac{1}{1 + 10^{-D/400}}.
$$

Check its shape. At $D = 0$, $10^0 = 1$ and $E = 1/2$. As $D \to +\infty$, $10^{-D/400} \to 0$ and $E \to 1$; as $D \to -\infty$, $E \to 0$. And $E(-D) = 1 - E(D)$: multiply numerator and denominator of $E(-D) = 1/(1 + 10^{D/400})$ by $10^{-D/400}$ to get $10^{-D/400}/(10^{-D/400} + 1)$, which is $1 - E(D)$, because $1 - E(D) = \frac{(1 + 10^{-D/400}) - 1}{1 + 10^{-D/400}}$. The two players' expected scores add up to 1, as they must.

The numbers 400 and 10 are conventions: they set the units. With them, a difference of 400 points means the odds of winning are 10 to 1. To see this, compute the **odds** $E/(1 - E)$:

$$
1 - E(D) = \frac{10^{-D/400}}{1 + 10^{-D/400}}, \qquad \frac{E(D)}{1 - E(D)} = \frac{1}{10^{-D/400}} = 10^{D/400}.
$$

So the odds multiply by 10 for every 400 points, and the **log-odds** are linear in $D$: $\log_{10} \frac{E}{1-E} = D / 400$. Solving for $D$ gives the inverse, the Elo difference that corresponds to a score $p$ (a score is a win rate, so it gets the letter of one):

$$
D(p) = 400 \log_{10} \frac{p}{1 - p}.
$$

Written with the natural logarithm and the logistic function $\sigma(z) = 1/(1 + e^{-z})$ ([chapter 4](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient) makes it the centre of logistic regression), $E(D) = \sigma(D \ln 10 / 400)$, because $10^{-D/400} = e^{-D \ln 10 / 400}$. The Elo curve is a logistic curve with its horizontal axis stretched. Figure 3.1 draws it.

![The expected score as a function of the Elo difference](figures/03-expected-score.svg)

*Figure 3.1.* The Elo expected score $E(D) = 1/(1 + 10^{-D/400})$ for differences from −400 to +400, with three points of this chapter: a 54% score is +27.9, the faster level 5's score of 220 of 376 games (58.5%) is about +60, and the 70% bar of the ordering test is +147.2. Made with `python3 docs/book/tools/examples/ch03.py figures`.

**Worked example: an Elo difference from a 54% score (`worked.py` example 3.4).** A bot scores $p = 0.54$.

1. The odds: $0.54 / 0.46 = 1.1739$.
2. Their base-10 logarithm: $\log_{10} 1.1739 = 0.06964$.
3. Times 400: $400 \cdot 0.06964 = 27.86$, that is **+27.9** Elo.

Going back: at $D = +100$, $E = 1/(1 + 10^{-0.25}) = 0.640$; at $D = +200$, $E = 0.760$. And the ordering test's 70% bar is $400 \log_{10}(0.7/0.3) =$ **+147.2** Elo: it asks a search level to be about 150 Elo above the level below it.

**Elo near 50%.** Near the middle the curve is almost straight. Its slope there tells you how many Elo points one percentage point of score is worth. Since $\log_{10} x = \ln x / \ln 10$ ([Appendix A.1](appendix-a-mathematics.md#a1-logarithms-and-exponentials)), $D(p) = \frac{400}{\ln 10} \left(\ln p - \ln(1 - p)\right)$. The derivative of $\ln p$ is $\frac1p$; by the chain rule that of $\ln(1-p)$ is $\frac{1}{1-p} \cdot (-1)$, so $-\ln(1-p)$ contributes $+\frac{1}{1-p}$; and $\frac1p + \frac{1}{1-p} = \frac{(1-p) + p}{p(1-p)}$:

$$
\frac{dD}{dp} = \frac{400}{\ln 10}\left(\frac{1}{p} + \frac{1}{1-p}\right) = \frac{400}{\ln 10 \; p(1-p)}.
$$

At $p = 0.5$ this is $400 / (2.302585 \cdot 0.25) =$ 694.9 Elo per unit of score, so **one percentage point is 6.95 Elo** (`worked.py` example 3.11). A 54% score is about $4 \cdot 6.95 = 27.8$ by the straight line, close to the exact 27.9. Far from 50% the slope grows without bound, which is why a small change in a lopsided score is a large change in Elo.

> [!TIP]
> **Key idea.** Elo is the log-odds of winning, in units of $400/\ln 10 \approx 174$ per unit of natural log-odds. Saying "+60 Elo" is saying "the odds of winning are $10^{60/400}$ times those of an even match", about 1.41 to 1.

### 3.2.3 Case study: the faster level 5's score

**The question.** In mid-December the project made level 5's search about twice as fast with the same results at a fixed node budget ([chapter 10](10-speed-is-strength.md#104-optimisation-that-keeps-behaviour)). Level 5 thinks for about one second per move, so a faster search looks deeper. Is the faster level 5 stronger on the clock than the one the server ran?

**The method.** A match of 400 games between the new build (`l5-new`) and the old one (`l5-old`), each thinking for about one second per move, on 200 seeds, each seed played twice with colours swapped. Section 3.7 gives the full rule the project fixed before the match.

**The result.** Twelve seeds were dropped as degenerate (section 3.4 explains why), leaving 376 games, of which the new build won **220** and the old one 156: a score of $220/376 = 0.5851$, which the report prints as 59%.

**Worked example (`worked.py` example 3.5).** The Elo difference from the raw score is $400 \log_{10}(220/156) =$ **+59.7**. The project's tool adds half a win to each side before taking the ratio (section 3.3.2 explains why): $400 \log_{10}(220.5/156.5) =$ **+59.6**, printed as +60. Half a win hardly matters in 376 games; it matters a great deal in a clean sweep, where $400 \log_{10}(20/0)$ would be infinite but $400 \log_{10}(20.5/0.5) =$ **+645.1**.

**What it means.** +60 Elo is the best single guess. How far off it might be is the subject of sections 3.5 and 3.6, which give the interval +28 to +98.

## 3.3 Many players at once: the Bradley–Terry model

### 3.3.1 Intuition: one strength per player

With two players, a rating difference is just a re-expressed win rate. With six players who all play each other, we have fifteen win rates and want six numbers (five, really, once one player is fixed as the anchor). The **Bradley–Terry model** assumes that each player $i$ has a hidden positive *strength* $\pi_i$, and that $i$ beats $j$ with probability

$$
P(i \text{ beats } j) = \frac{\pi_i}{\pi_i + \pi_j}.
$$

Think of each game as a lottery: $i$ holds $\pi_i$ tickets, $j$ holds $\pi_j$, and one ticket is drawn. A player with twice the tickets of another wins two games in three against it. The model is **transitive**: if $A$ is usually better than $B$ and $B$ than $C$, then $A$ is better than $C$, by a margin the model predicts. Whether real bots behave like that is a question we check in section 3.8.

We cannot see the strengths. We **fit** them: choose the strengths under which the games that were actually played are as probable as possible.

### 3.3.2 The mathematics: the likelihood and its maximum

**The link to Elo.** Write $\pi_i = e^{\beta_i}$; $\beta_i$ is the *log-strength*. Dividing numerator and denominator by $\pi_i$,

$$
P(i \text{ beats } j) = \frac{1}{1 + \pi_j / \pi_i} = \frac{1}{1 + e^{-(\beta_i - \beta_j)}} = \sigma(\beta_i - \beta_j).
$$

Compare with section 3.2.2, $E(D) = \sigma(D \ln 10 / 400)$: the two agree when $D = \frac{400}{\ln 10}(\beta_i - \beta_j) = 400 \log_{10}(\pi_i / \pi_j)$. So the **Elo rating** of player $i$, with an anchor $a$ at 0, is

$$
R_i = 400 \log_{10} \frac{\pi_i}{\pi_a}.
$$

Bradley–Terry is the Elo model for a whole table at once.

**Only ratios matter.** Multiplying every $\pi_i$ by the same constant leaves every probability $\pi_i / (\pi_i + \pi_j)$ unchanged. The data can fix the strengths only up to such a factor, which is why ratings need an anchor (or, inside the fitting algorithm, a normalisation).

**The likelihood.** Let $w_{ij}$ be the number of games $i$ won against $j$, and $n_{ij} = w_{ij} + w_{ji}$ the number of games they played. If the games are independent, the probability of the observed results, as a function of the strengths, is the **likelihood**

$$
\mathcal{L}(\pi) = \prod_{i \ne j} \left(\frac{\pi_i}{\pi_i + \pi_j}\right)^{w_{ij}}.
$$

(The order in which the games were won does not matter, and the binomial coefficients do not depend on $\pi$, so we leave them out.) The **maximum-likelihood estimate** is the $\pi$ that makes $\mathcal{L}$ largest. Products are awkward, so we maximise the logarithm, which has its maximum at the same place. The logarithm of a product is the sum of the logarithms, and $\ln\frac{a}{b} = \ln a - \ln b$, so $\ln \mathcal{L} = \sum_{i \ne j} w_{ij}\left[\ln \pi_i - \ln(\pi_i + \pi_j)\right]$. Each unordered pair $\{i, j\}$ appears twice in this sum, as $(i, j)$ and as $(j, i)$; the two terms share $\ln(\pi_i + \pi_j)$, whose coefficients add up to $w_{ij} + w_{ji} = n_{ij}$. Taking each unordered pair once,

$$
\ln \mathcal{L}(\pi) = \sum_{i < j} \left[ w_{ij} \ln \pi_i + w_{ji} \ln \pi_j - n_{ij} \ln(\pi_i + \pi_j) \right].
$$

**The condition at the maximum.** At an interior maximum every partial derivative is zero. Player $i$ appears in the terms of its pairs with every $j$. In the term of a pair $\{i, j\}$, whichever of the two is written first, $\pi_i$ appears as $w_{ij} \ln \pi_i$ and inside $-n_{ij} \ln(\pi_i + \pi_j)$. Differentiating $w_{ij} \ln \pi_i$ gives $w_{ij}/\pi_i$, and differentiating $-n_{ij} \ln(\pi_i + \pi_j)$ gives $-n_{ij}/(\pi_i + \pi_j)$. Summing over $j$ and writing $W_i = \sum_j w_{ij}$ for $i$'s total wins,

$$
\frac{\partial \ln \mathcal{L}}{\partial \pi_i} = \frac{W_i}{\pi_i} - \sum_{j \ne i} \frac{n_{ij}}{\pi_i + \pi_j} = 0
\quad\Longleftrightarrow\quad
W_i = \sum_{j \ne i} n_{ij} \frac{\pi_i}{\pi_i + \pi_j}.
$$

The right-hand side is the number of games the model *expects* $i$ to win. So:

> [!TIP]
> **Key idea.** At the Bradley–Terry maximum-likelihood fit, every player's actual number of wins equals the number of wins the model expects for it.

This is one equation per player, and the equations are not independent. Add them all: the left sides give $\sum_i W_i$, the total number of games; on the right, the pair $\{i, j\}$ contributes $n_{ij}\frac{\pi_i}{\pi_i+\pi_j} + n_{ij}\frac{\pi_j}{\pi_i+\pi_j} = n_{ij}$, so the right sides also give the total number of games, whatever $\pi$ is. One equation is therefore implied by the others, which is the algebraic form of "only ratios matter".

Conversely, any strengths that satisfy the condition are a maximum-likelihood fit, and the only one up to the common factor when every two players are linked by a chain of pairs that played. The reason is that $\ln \mathcal{L}$ is concave in the log-strengths $\beta_i$, so a point where its gradient is zero is its global maximum ([the proof is in the solutions](solutions/03-measuring-strength.md#why-the-bradleyterry-condition-gives-the-maximum)).

**When there is no maximum.** If a player won every game it played, the left side $W_i$ is all its games, and the right side reaches it only as $\pi_i \to \infty$: the maximum does not exist. More generally, the maximum exists exactly when the players cannot be split into two groups one of which never lost a game to the other (the condition of Ford, 1957, used by Hunter, 2004); a single unbeaten player is the simplest such split. The project's tool `bot-tune elo` (its offline tool for matches, tournaments and analysis) avoids this by adding **half a win each way to every pair that played**: $w_{ij} \to w_{ij} + \tfrac12$. This removes every such split, provided every two players are linked by a chain of pairs that played. It pulls the ratings slightly towards each other, by an amount that depends on the games per pair: by about 0.2 Elo in the 376-game release match (section 3.2.3), but by 3 Elo at the top of the tournament of section 3.3.3, where each pair played 94 games (+245.9 without it, +242.9 with it).

**Minorization–maximization.** The condition above has no closed-form solution with more than two players, but it suggests an iteration: move $\pi_i$ to the left and update

$$
\pi_i^{\text{new}} = \frac{W_i}{\sum_{j \ne i} \dfrac{n_{ij}}{\pi_i + \pi_j}},
$$

using the current strengths on the right. A fixed point of this update satisfies the maximum-likelihood condition. Better, every step increases $\ln \mathcal{L}$. Here is why. The logarithm is concave, so it lies below its tangent at any point $y > 0$: $\ln x \le \ln y + (x - y)/y$. Multiply by $-1$:

$$
-\ln x \ \ge\ -\ln y - \frac{x}{y} + 1.
$$

Apply this to each $-\ln(\pi_i + \pi_j)$ with $y = \pi_i^{t} + \pi_j^{t}$, the current values. This gives a function $\mathcal{M}(\pi \mid \pi^t)$ that is everywhere **below** $\ln \mathcal{L}$ (it *minorizes* $\ln \mathcal{L}$) and equal to it at $\pi = \pi^t$:

$$
\mathcal{M}(\pi \mid \pi^t) = \sum_{i<j}\left[w_{ij}\ln\pi_i + w_{ji}\ln\pi_j - n_{ij}\frac{\pi_i + \pi_j}{\pi_i^t + \pi_j^t}\right] + \text{const},
$$

where the constant, $\sum_{i<j} n_{ij}\left(1 - \ln(\pi_i^t + \pi_j^t)\right)$, does not depend on $\pi$. $\mathcal{M}$ separates into one function per player. Regroup the sum by player: the pair $\{i, j\}$ gives $w_{ij}\ln\pi_i$ to $i$ and $w_{ji}\ln\pi_j$ to $j$, and its last term splits into a part in $\pi_i$ and a part in $\pi_j$. So $\mathcal{M} = \sum_i f_i(\pi_i) + \text{const}$ with $f_i(x) = W_i \ln x - c_i x$, where $c_i = \sum_{j \ne i} n_{ij}/(\pi^t_i + \pi^t_j)$ is fixed by the current strengths. Each $f_i$ is maximised on its own, all at once. Since $f_i''(x) = -W_i/x^2 < 0$, $f_i$ is concave, and its only stationary point, where $f_i'(x) = W_i/x - c_i = 0$, is its maximum: $x = W_i/c_i$, exactly the update above. Then $\ln \mathcal{L}(\pi^{t+1}) \ge \mathcal{M}(\pi^{t+1} \mid \pi^t) \ge \mathcal{M}(\pi^t \mid \pi^t) = \ln \mathcal{L}(\pi^t)$: the likelihood never decreases. This is **minorization–maximization** (MM), a general recipe for maximising a function through a sequence of simpler ones. After each round the project rescales the strengths so that their geometric mean is 1, which changes no ratio.

**Worked example: Bradley–Terry by hand (`worked.py` example 3.6).** The project's tests contain a hand-made file with three players whose strengths should come out exactly as $4 : 2 : 1$. It has eight games: A beat B once and one A–B game was cut off; B beat C once and one B–C game was cut off; A beat C three times and one A–C game was cut off. A game cut off counts half to each side, so the raw counts are A–B 1.5 : 0.5, B–C 1.5 : 0.5, A–C 3.5 : 0.5. After half a win is added each way, the win counts are:

| | wins against A | wins against B | wins against C | total $W_i$ |
|---|---|---|---|---|
| A | — | 2 | 4 | 6 |
| B | 1 | — | 2 | 3 |
| C | 1 | 1 | — | 2 |

So $n_{AB} = 3$, $n_{BC} = 3$, $n_{AC} = 5$.

1. **Check the claimed answer.** At $\pi = (4, 2, 1)$, A's expected wins are $3 \cdot \frac{4}{6} + 5 \cdot \frac{4}{5} = 2 + 4 = 6$, its actual wins. The same holds for B ($3 \cdot \frac{2}{6} + 3 \cdot \frac{2}{3} = 1 + 2 = 3$) and C ($5 \cdot \frac15 + 3 \cdot \frac13 = 2$). The condition holds for everyone: **6 and 6** for A. So $4 : 2 : 1$ is the maximum-likelihood fit.
2. **Run one MM round from equal strengths** $\pi = (1, 1, 1)$. Every denominator $\pi_i + \pi_j$ is 2. For A: $W_A / (3/2 + 5/2) = 6/4 = 1.5$. For B: $3/(3/2 + 3/2) = 1$. For C: $2/(5/2 + 3/2) = 0.5$. Before scaling: **A 1.50, B 1.00, C 0.50**.
3. **Rescale** to geometric mean 1: $(1.5 \cdot 1 \cdot 0.5)^{1/3} = 0.75^{1/3} = 0.9086$, so the strengths become **A 1.6510, B 1.1006, C 0.5503**.
4. After one round the ratio $A : C$ is **3.0**, on its way to 4. The project's stopping rule (no strength moves by more than a factor $e^{10^{-10}}$) is reached after **32 rounds**.
5. In Elo with C at 0, A and B are $400 \log_{10} 4$ and $400 \log_{10} 2$, that is **+240.8 and +120.4**.

### 3.3.3 Case study: the tournament of 2026-11-30

**The question.** By the end of November the project had many bots, each measured in its own study against its own opponents, on overlapping seeds 1–100, some of which had been used to choose the bot. In the words of the spec: "There is no single scale." Which bot was really the strongest? The answer would decide which bot became the top public level.

**The bots.** Six bots took part. For this chapter you need only one sentence about each (chapters [1](01-games-as-search.md) and [2](02-evaluation-by-hand.md) explain them):

| Name in the text | Its id | What it is |
|---|---|---|
| the goal-access search (level 4 today) | `search-access:200000` | the engine's full search, examining 200 000 positions per move, with an evaluation that counts the ways into each goal |
| the phase-aware alpha-beta bot | `ab-phase:4` | a plain search four moves deep whose evaluation changes as the board fills |
| the goal-access alpha-beta bot | `ab-access:4` | the same plain search with the goal-access evaluation |
| the trap-aware search | `strong` | the full search at 200 000 positions with the trap-aware evaluation ([chapter 2](02-evaluation-by-hand.md#26-fitting-the-weights-to-game-results)), whose weights were fitted to game results |
| the trap-aware alpha-beta bot | `ab-trap:4` | the plain search with the trap-aware evaluation |
| the guard-only bot (the anchor) | `ab-guard:4` | the plain search with no evaluation at all; only the depth and the *guard* play (the guard, which all four alpha-beta bots here share, rejects moves that let the opponent score at once) |

**The method.** A round robin on seeds 1001–1050 (fresh seeds), every opening played twice with colours swapped (section 3.4), every bot by its node or depth budget, so the games are reproducible. The ratings come from a Bradley–Terry fit on all counted games at once, half a win added each way per pair, the guard-only bot at 0.

**The result.** 1410 counted games on 47 seeds:

| # | bot | Elo | 95% interval | score |
|---|---|---|---|---|
| 1 | the goal-access search | **+243** | +197 … +292 | 322/470 (69%) |
| 2 | alpha-beta, phase-aware | +181 | +140 … +226 | 276/470 (59%) |
| 3 | alpha-beta, goal access | +138 | +98 … +177 | 242/470 (51%) |
| 4 | the trap-aware search | +107 | +67 … +150 | 218/470 (46%) |
| 5 | alpha-beta, trap-aware | +102 | +57 … +151 | 214/470 (46%) |
| 6 | the guard-only bot | 0 | — | 138/470 (29%) |

Section 3.5 explains the intervals. Our own Python fit of the same files (`worked.py` example 3.7) gives the unrounded ratings: **+242.88**, **+181.17**, **+137.51**, **+106.90**, **+101.78** and **+0.00**, which round to the published table. The goal-access search came out on top, 136 Elo above the trap-aware search, which was level 4 at the time, and it became the app's top level (level 5 then, level 4 since the learned bots took the top).

**What it means, and what it does not.** The ratings put six bots on one scale, with intervals. They say nothing about opponents outside the panel, and close bots move when the panel changes (section 3.8).

**The code.** The fit in `bot-tune elo` is a port of the analysis script that produced the record, "down to its random numbers", so the committed files give the published table exactly. Its core is the MM iteration of section 3.3.2:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:115-135`

```haskell
-- | Bradley-Terry strengths by minorization-maximization, half a win added each
-- way to every pair that played, normalised to a geometric mean of 1, until no
-- strength moves by more than a factor e^1e-10 (at most 2000 rounds).
btStrengths :: Int -> Wins -> UArray (Int, Int) Int -> [Double]
btStrengths k w0 n = go (0 :: Int) (replicate k 1)
  where
    w i j = w0 ! (i, j) + (if n ! (i, j) > 0 then 0.5 else 0)
    is = [0 .. k - 1]
    go r p
      | r == 2000 = p
      | done = p'
      | otherwise = go (r + 1) p'
      where
        new =
          [ let d = neumaierSum [(w i j + w j i) / (pi' + pj) | (j, pj) <- zip is p, j /= i]
             in if d /= 0 then neumaierSum [w i j | j <- is, j /= i] / d else pi'
          | (i, pi') <- zip is p
          ]
        g = exp (neumaierSum (map log new) / fromIntegral k)
        p' = map (/ g) new
        done = maximum (zipWith (\a b -> abs (log (a / b))) p' p) < 1e-10
```

1. Lines 1–3: the comment. Line 4: `btStrengths` takes the number of players `k`, the win table `w0` and the table of games played `n` (both indexed by a pair of player numbers), and returns the list of strengths.
2. Line 5: start the loop `go` at round 0 with every strength 1 (`replicate k 1` is a list of `k` ones).
3. Line 7: `Wins` and `UArray (Int, Int) Int` are tables (arrays) indexed by a pair of numbers. `w i j` is the wins of `i` over `j` plus half a win if the two played at all; `w0 ! (i, j)` reads the table at row `i`, column `j`. Line 8: `is` lists the players, `0` to `k - 1`.
4. Lines 9–12: the loop, written with guards ([Appendix B, section B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)): stop after 2000 rounds, or return the new strengths `p'` when `done`, else go round again with `p'`.
5. Lines 14–18 compute the MM update for every player `i` with current strength `pi'` (a name may end in a prime, `'`; `pi'` is just a name): `d` is $\sum_{j \ne i} (w_{ij} + w_{ji}) / (\pi_i + \pi_j)$, the denominator of the update, and the new strength is $W_i / d$ (the sum of `w i j` over $j \ne i$). `neumaierSum` is a compensated sum (less rounding error), chosen so the result matches the original Python script bit for bit.
6. Line 19: `g` is the geometric mean of the new strengths, the exponential of the mean of their logarithms.
7. Line 20: divide every strength by `g`. Line 21: `done` when the largest change, measured as $\lvert \ln(\pi^{\text{new}}_i / \pi_i) \rvert$, is below $10^{-10}$.

Turning strengths into ratings is one line per player:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:145-148`

```haskell
eloFrom :: [String] -> String -> [Double] -> [Double]
eloFrom bots anchor p = map (\x -> 400 * c_log10 (x / pa)) p
  where
    pa = maybe 1 (p !!) (lookup anchor (zip bots [0 ..]))
```

1. `eloFrom` takes the bots' names, the anchor's name and the strengths, and returns the ratings.
2. Each strength `x` becomes $400 \log_{10}(x / \pi_a)$: the formula $R_i = 400 \log_{10}(\pi_i/\pi_a)$ of section 3.3.2. `c_log10` is the C library's `log10`, again for bit-for-bit agreement with Python.
3. `where` defines `pa`, the anchor's strength.
4. `lookup anchor (zip bots [0 ..])` finds the anchor's position in the list; `p !! i` is the element of `p` at index $i$ (counting from 0), and `(p !!)` is the function "index into `p`"; `maybe 1 …` uses 1 if the anchor is not found.

## 3.4 Designing a match: round robins, seeds and paired openings

### 3.4.1 Intuition: serve and return

In tennis the server wins most points; a fair format lets each side serve equally often.

Paper soccer's serve is the first move after the four random passes that open each game. Some openings favour the side to move; in a few, it scores at once. The project's answer is to play **each opening twice, with colours swapped**: on the same opening, $A$ moves first in one game and $B$ in the other. Whatever advantage the opening gives the first mover, each bot gets it once.

The second design choice is the **round robin**: every bot plays every other on the same openings. Then no bot's rating rests on an easier schedule.

### 3.4.2 The mathematics: pairing and its variance

**Counting games.** With $n_{\text{bots}}$ bots, a round robin has $\binom{n_{\text{bots}}}{2} = n_{\text{bots}}(n_{\text{bots}}-1)/2$ pairs. On $n_{\text{seeds}}$ seeds, two games per seed and pair, it has $n_{\text{bots}}(n_{\text{bots}}-1)\,n_{\text{seeds}}$ games, and each bot plays $2(n_{\text{bots}}-1)\,n_{\text{seeds}}$ of them (`worked.py` example 3.8). For the tournament of section 3.3.3: six bots on 50 seeds is **1500 games**, played in two rounds, **1000 games** among the first five bots and then **500 games** of the sixth against them. After three seeds are dropped, 47 seeds remain: **1410 games**, **470 games** per bot.

**Why pairing helps.** Let $X_1, X_2 \in \{0, 1\}$ be $A$'s results in the two games of one opening, $A$ first in game 1 and second in game 2. $A$'s points on the opening are $X_1 + X_2$, with

$$
\mathrm{Var}(X_1 + X_2) = \mathrm{Var}(X_1) + \mathrm{Var}(X_2) + 2\,\mathrm{Cov}(X_1, X_2).
$$

If the two games were independent, the covariance would be 0. With colours swapped it tends to be **negative**: an opening that strongly favours the first mover makes $A$ win game 1 and lose game 2, so $X_1$ and $X_2$ move in opposite directions, and $A$'s total for the opening is pulled towards 1 of 2. Negative covariance lowers the variance of the total, so paired openings measure strength with less noise than the same number of independent games. (Section 3.5.2 measures it on real data.) The extreme case is an opening where the side to move scores at once: the pair always ends 1–1, whoever plays. Such a pair carries no information about strength at all.

**Seeds as the unit.** Because the bots are deterministic at a fixed budget, the seed fixes the opening, the seats and the random choices of any bot that makes some (the Monte Carlo bot does), so "the same seed and the same pair always give the same game". A tournament is then a function of its seed range: replaying it gives the same games (60 games of round 1, replayed with the patched engine of round 2, matched "move for move"), and a later round can add a bot without replaying the old games.

### 3.4.3 Case study: the plan and the dropped seeds

**The plan.** `bot-tune tournament` builds the list of games to play from the bots and the seeds:

Excerpt: `src/PaperSoccer/Tournament.hs@84a9a61:55-63`

```haskell
-- | Every game of a round robin, in playing order: seed by seed, every unordered
-- pair of the (deduplicated) ids, each in both argument orders, so the two games
-- of a pair and seed are the same opening with colours swapped. With
-- @Just w@ only the pairs containing @w@ are played.
tournamentPlan :: Maybe String -> [String] -> [Int] -> [GameKey]
tournamentPlan with ids seeds =
  [(x, y, sd) | sd <- seeds, (a, b) <- pairs, (x, y) <- [(a, b), (b, a)]]
  where
    pairs = [(a, b) | (a : bs) <- tails (nub ids), b <- bs, maybe True (`elem` [a, b]) with]
```

1. Lines 1–4: the comment states the design (`@Just w@` is the comment's markup for code): every unordered pair, both orders, the same opening with colours swapped.
2. Line 5: the plan takes an optional bot `with` (a `Maybe String`) (for a later round that adds one bot), the list of bot ids and the list of seeds, and returns a list of games of type `GameKey`, each a triple (first argument, second argument, seed).
3. Line 7: a list comprehension with three generators ([Appendix B, section B.7](appendix-b-reading-haskell.md#b7-lists-comprehensions-and-the-standard-functions)): for each seed, for each pair $(a, b)$, emit $(a, b, \text{seed})$ and $(b, a, \text{seed})$. The seat of the first argument depends on the seed's parity, so swapping the arguments swaps the colours.
4. Line 9: the pairs. `nub ids` removes repeated ids; `tails` gives the list and each of its suffixes, so `(a : bs) <- tails …` takes each id `a` with the ids after it, `bs`; `b <- bs` then gives each unordered pair once. The last condition keeps every pair when `with` is `Nothing`, and only pairs that contain `w` when it is `Just w`. ``(`elem` [a, b])`` is the test "is in the list $[a, b]$".

**Degenerate seeds.** On three tournament seeds, 1001, 1008 and 1015, "the side to move scores at once, so every game of that seed ends after one move, 1–1 in every pair". Those 90 games are dropped before the fit. The rule is mechanical:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:70-73`

```haskell
-- | The seeds whose every game ended after at most one move: the side to move
-- scores at once, whoever plays, so they say nothing about strength.
degenerateSeeds :: [Row] -> [Int]
degenerateSeeds rows = Map.keys (Map.filter (all ((<= 1) . rowMoves)) (bySeed rows))
```

1. The comment gives the reason: such seeds "say nothing about strength".
2. `degenerateSeeds` takes the rows of the game files (a `Row` is one game: its bots, seed, winner, length and times) and returns a list of seeds.
3. `bySeed rows` groups the rows into a map (a dictionary, from the module `Data.Map` imported as `Map`) from seed to that seed's games. `Map.filter` keeps the seeds whose games all (`all`) satisfy "at most one move": `rowMoves` reads a game's length and `(<= 1)` tests it; `.` composes the two ([Appendix B, section B.5](appendix-b-reading-haskell.md#b5-applying-functions-operators-and-precedence)). `Map.keys` returns the seeds that remain.

Dropping a seed after seeing its games might look like the peeking that section 3.7 warns against. It is not, for two reasons: the rule (drop a seed whose every game ended after one move) does not look at who won, and such a seed is 1–1 in every pair, so keeping it would only add the same even result to every pair and shrink every rating difference towards 0, without changing the order. The order is safe because every pair played the same number of games: in such a round robin the fitted strengths are in the order of the total wins ([proof in the solutions](solutions/03-measuring-strength.md#why-a-11-result-in-every-pair-keeps-the-order-of-a-round-robin)), and a 1–1 result in every pair adds the same number to every $W_i$. Refitting with the three seeds kept gives +226, +169, +128, +99 and +95: the same order, every difference smaller. The release match of section 3.2.3 dropped 12 seeds the same way, 24 games.

> [!WARNING]
> **Pitfall: seeds that chose the candidate.** Before the tournament, several studies measured a bot on the seeds that had been used to pick or tune it; the project's summary marks each such result and says "read such a result as optimistic". Fresh seeds avoid this, but even they can repeat old openings: a later tournament noted that four seeded passes give only about 60 different openings, all met by the learned bots in training. Its intervals were fair "for these openings, but this is not a test on unseen ones."

## 3.5 Confidence intervals and the bootstrap

### 3.5.1 Intuition: replaying the tournament in your head

The tournament gave the goal-access search +243 Elo. Fifty other openings would give other games and a somewhat different rating: +230, perhaps, or +260. A **confidence interval** answers the question "how different?": it is a range that, under the method used, covers the true value in most imagined repetitions of the whole experiment.

The **bootstrap** imitates such repetitions without playing them. Our 47 openings are a sample from the population of all openings. If we draw 47 openings *from our own 47, with replacement* (so some appear twice and some not at all), we get a new tournament that is about as different from ours as a fresh one would be. Do this a thousand times, refitting each time; the middle 95% of the thousand ratings is the interval.

The one decision that matters is **what to draw**. The bootstrap assumes the units it draws are independent. Two games of one opening are not (section 3.4.2), so the project draws whole openings, with all their games, never single games.

### 3.5.2 The mathematics: the percentile bootstrap

**Confidence intervals.** Let $\theta$ be an unknown quantity (a rating) and $\hat\theta$ its estimate from data. A procedure that turns the data into an interval $[\theta_-, \theta_+]$ is a **95% confidence interval** if, over repetitions of the experiment, $P(\theta_- \le \theta \le \theta_+) \approx 0.95$. The 95% is a property of the procedure, not of one interval: a given interval either contains $\theta$ or does not. The normal interval of section 3.1.2 is one such procedure, for a win rate under the binomial model.

**The bootstrap principle.** The spread of $\hat\theta$ depends on the unknown distribution $F$ the data came from. The bootstrap replaces $F$ by the **empirical distribution** $\hat F$, which puts probability $1/n$ on each of the $n$ observed units. Drawing a sample of size $n$ from $\hat F$ is drawing $n$ units from the data with replacement. The algorithm:

1. From the data $x_1, \dots, x_n$, draw $n$ units with replacement: $x_1^*, \dots, x_n^*$.
2. Compute the statistic on them: $\hat\theta^*_j$.
3. Repeat for $j = 1, \dots, B$ ($B$ is the number of **resamples**, typically 1000).
4. Sort the $B$ values. The **percentile interval** at 95% runs from the value with 2.5% of the resamples below it to the value with 97.5% below it.

The spread of the $\hat\theta^*$ around $\hat\theta$ imitates the spread of $\hat\theta$ around $\theta$. The method needs no formula for the standard error, which is why it suits a statistic as complicated as a Bradley–Terry rating fitted by iteration. It does assume the units are independent and that $n$ is not tiny; with very few units the empirical distribution is a poor stand-in for $F$.

The interval also has **Monte Carlo error**: with $B = 1000$, the 2.5% point is the 26th of 1000 sorted values, and a different random draw would give a slightly different one. More resamples reduce this error but not the real uncertainty, which comes from the $n$ units.

**Which unit: games, seeds or clusters.** If units are dependent, drawing them independently gets the spread wrong. The fix is to draw **clusters**: groups of observations that may depend on each other inside, but are independent of other groups. The project's unit is the **seed**: "all games of a seed are resampled together". This is the **clustered bootstrap**, with one seed per cluster. When several seeds can share the same start (as they did in the project's later opening experiments, where a start and its mirror image are the same game in effect), the cluster becomes a *group of seeds*; the tool takes a label per seed (`bot-tune elo --clusters FILE`) and draws whole groups. [Chapter 11](11-openings-and-limits.md#113-random-starts-and-clusters-of-games) goes deeper into clusters and shows when they widen an interval a lot.

**Worked example: a bootstrap interval from a small table (`worked.py` example 3.9).** The ordering test's pair of 2026-11-30, the goal-access search against the trap-aware search on seeds 1–20, both colours: the goal-access search's wins on each seed, seeds 1 to 20 in order, are

```text
2 2 0 2 1 1 1 2 1 2 2 2 2 1 1 1 2 1 1 1
```

Counting them, the seeds with 0, 1, 2 wins number 1, 10, 9: **28 of 40** in total. (The test itself counts only the games where the goal-access search is the first argument: **15 of 20**.) The statistic is the score, total wins divided by twice the number of seeds.

1. Draw 20 seeds from the 20, with replacement. For example the draw $\{3, 3, 5, 8, \dots\}$ contributes $0 + 0 + 1 + 2 + \dots$ wins.
2. Divide the total by 40.
3. Repeat 1000 times (the book's helper `bootstrap` in `tools/worked.py`, seed 1), sort, and take the 2.5% and 97.5% points.

The result is **0.575 to 0.825**. Drawing single games instead, as if the 40 games were independent, gives **0.550 to 0.850**, a wider interval. Here the seed-level interval is *narrower*, because the two games of a seed are negatively correlated, as section 3.4.2 predicted: the variance of a seed's wins is **0.34**, where two independent games at $p = 0.7$ would give $2 \cdot 0.7 \cdot 0.3 =$ **0.42**. With twenty seeds this is a hint, not a proof; but it shows that clustering is about getting the variance right, which can go either way.

### 3.5.3 Case study: the interval of the faster level 5

**The question.** Section 3.2.3 found +60 Elo for the faster level 5. How precisely?

**The method.** `bot-tune elo match.csv --anchor l5-old --boot 1000`: the Bradley–Terry fit (with two players, simply $400 \log_{10}$ of the ratio of wins after half a win each way) and a percentile bootstrap over the 188 counted seeds, 1000 resamples. The random draws are those of Python's `random.Random(1)`, the generator of the original analysis script: the Haskell tool reimplements that generator, so anyone can reproduce the draws in Python.

**The result.** **+60, 95% interval +28 … +98.** We reproduced it in Python (`worked.py` example 3.10): **188 seeds counted, 12 dropped**; the point estimate is **+59.6**; taking the counted seeds in increasing order and calling `random.Random(1).choice` on that list 188 times per resample, 1000 resamples in a row, and sorting the 1000 ratings, the 26th and 976th values are **+27.7 and +98.4**. Figure 3.2 shows the thousand resampled ratings.

![A histogram of 1000 bootstrap Elo values of the release match](figures/03-bootstrap-release.svg)

*Figure 3.2.* The bootstrap distribution of the faster level 5's Elo: 1000 resamples of the 188 counted seeds of the release match, in bins of 5 Elo, with the point estimate and the 2.5% and 97.5% points. The bars are uneven because a resample's Elo can take only the values given by whole numbers of wins. Made with `python3 docs/book/tools/examples/ch03.py figures`.

Which order statistic is "the 2.5% point" is a convention; the project's is in this excerpt.

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:215-219`

```haskell
      ci k = case samples Map.! k of
        [] -> Nothing
        xs ->
          let m = length xs
           in Just (xs !! truncate (0.025 * fromIntegral m :: Double), xs !! min (m - 1) (truncate (0.975 * fromIntegral m :: Double)))
```

1. `ci k` is the interval of bot `k`. `samples Map.! k` looks up the bot's sorted bootstrap ratings.
2. With no resamples (`--boot 0`) there is no interval.
3. Otherwise, with $B$ = `m` sorted values `xs`, the interval is the element at index $\lfloor 0.025B \rfloor$ and the one at $\min(B-1, \lfloor 0.975B \rfloor)$, counting from 0: for $B = 1000$, the 26th and 976th. `truncate` rounds towards zero; `xs !! i` is the element at index `i`; `:: Double` says the product is a floating-point number.

**What it means.** The interval lies wholly above 0, so the match is strong evidence that the faster level 5 is not weaker, and good evidence that it is stronger. It does not pin the gain down: anything from about +28 to +98 is consistent with the games. The project had expected about 119 Elo per doubling of speed, $119 \log_2$ of the speed-up, from an earlier measurement of what speed is worth ([chapter 10](10-speed-is-strength.md#1013-case-study-what-twice-the-nodes-is-worth)); for a speed-up of 2.05 that is $119 \cdot 1.036 \approx$ +123, which lies outside the interval, so the expectation was too optimistic, but "that expectation was not a criterion" (section 3.7).

> [!NOTE]
> **Run it yourself.** Build `bot-tune` ([Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) describes the set-up; in short, with GHC 9.10 and `cabal` installed, run `cabal build exe:bot-tune` in the repository root) and run, from the repository root:
>
> ```bash
> cabal run -v0 bot-tune -- elo --anchor l5-old --boot 1000 \
>     .ai/specs/research/2026-12-16-faster-l5-release/match/match.csv
> ```
>
> In under a second it prints, among other tables (seed 9401 is one of the dropped ones, so the counted seeds start at 9402):
>
> ```text
> games: 376 on 188 seeds (9402-9600); dropped degenerate seeds: [9401, 9408, 9415, 9457, 9464, 9471, 9513, 9520, 9527, 9569, 9576, 9583] (24 games); cut off at 300 moves: 0
> | 1 | `l5-new` | +60 | +28 … +98 | 220/376 (59%) |
> | 2 | `l5-old` | 0 | — | 156/376 (41%) |
> ```
>
> The same numbers without Haskell: `python3 docs/book/tools/worked.py 3.10`.

**A correction: seeds that repeat openings.** The release note says its seeded passes "give 200 different openings". The code says otherwise. The four opening passes of a seed are chosen by the seed modulo the number of legal passes, so seeds that differ by a multiple of 56 usually get the same four passes ([chapter 11](11-openings-and-limits.md#1122-the-mathematics-distinct-games-and-the-effective-number) shows that the exact period is 168 and that the rule of 56 holds for 9 643 of the first 10 000 seeds). The twelve dropped seeds show it: 9401, 9457, 9513, 9569 are 56 apart, and likewise from 9408 and from 9415. Seeds 9401–9600 give only 60 distinct openings, and the 188 counted seeds fall into 57 groups of up to 4 seeds that share an opening. Two clock games from the same opening are far from independent, so the right unit is the group of seeds with the same opening. Bootstrapping over those groups gives **+13 … +109**. The interval is wider, and still wholly above 0, so the release verdict stands. (The tournament of section 3.3.3 is not affected: its 50 seeds give 50 distinct openings.) ([Chapter 11](11-openings-and-limits.md#1123-case-study-the-games-are-few-distinct-lines) meets the same effect.)

> [!NOTE]
> **How this was produced.** The seeds were grouped by opening position with the engine's own functions in `cabal repl` at the pin, and the groups passed to `bot-tune elo` as a cluster file (`moves` is not read):
>
> ```text
> import qualified PaperSoccer.Bitboard as B
> import qualified PaperSoccer.Tournament as T
> import PaperSoccer.Board
> import qualified Data.Map as M
> let key sd = show (B.stateKey (T.randomOpening 0 Size10x8 sd))
> let ids = M.fromList (zip (map key [9401..9600]) [0 :: Int ..])
> writeFile "/tmp/starts.csv" (unlines ("seed,moves,cluster" : [show s ++ ",-," ++ show (ids M.! key s) | s <- [9401..9600]]))
> ```
>
> Then `cabal run -v0 bot-tune -- elo --anchor l5-old --boot 1000 --clusters /tmp/starts.csv .ai/specs/research/2026-12-16-faster-l5-release/match/match.csv` prints "57 clusters, largest 4 seeds" and `l5-new` +60, +13 … +109. The cluster file is not in the repository. `M.size ids` is 60; the same count over seeds 1001–1050 is 50.

**Differences between two bots.** Each rating's interval is relative to the anchor. To compare two bots that both played the same openings, the right interval is that of their **difference**, computed from the same resamples: in each resample, subtract one bot's rating from the other's, then take percentiles of the differences. Because the two bots met the same openings in each resample, much of the noise cancels. The project's script `diff.py` does this: on the tournament of 2026-11-30, the goal-access search minus the trap-aware search is **+136 (95% +89 to +181)**. A later tournament added two bots with a *learned* evaluation ([chapter 4](04-supervised-learning.md#483-case-study-the-linear-learned-evaluation-from-the-first-fit-to-the-final-tournament)): the search with *the linear loop's last champion* (`search-learned:200000`) and with *the first linear learned evaluation* (`search-learned-g3:200000`), played once by node budget and once on the one-second clock. The linear loop's last champion minus the trap-aware search was **+133 (+99 to +169)** by node count, clearly above zero. The first linear learned evaluation minus the goal-access search was **+57 (+15 to +99)** by node count, but **+34 (−11 to +81)** on the clock, an interval that includes zero, so "a small loss there cannot be ruled out".

> [!WARNING]
> **Pitfall: overlapping intervals.** Two ratings whose intervals overlap may still differ clearly. Each rating's interval contains noise that the two bots share (both are measured against the same anchor, on the same openings), and that shared noise cancels in their difference. Do not compare two bots by eye from their intervals against the anchor; compute the interval of their difference from the same resamples (Exercise 3.15 shows a case).

## 3.6 Sample size and the resolution of a match

### 3.6.1 Intuition: the ruler's finest mark

A match is a ruler for strength, and its finest mark, its **resolution**, is set by the number of games: 400 games can tell +60 from 0 but not from +80. Before a match, ask whether its resolution suits the question.

### 3.6.2 The mathematics: from score noise to Elo noise

An Elo difference is a function of the score, $D = g(\hat{p})$ with $g(x) = 400 \log_{10}\frac{x}{1-x}$. If $\hat{p}$ varies a little around $p$, a first-order Taylor expansion gives $g(\hat{p}) \approx g(p) + g'(p)(\hat{p} - p)$: a constant plus the number $g'(p)$ times the random $\hat p$. A constant does not change a variance, and $\mathrm{Var}(a + b\hat p) = b^2\,\mathrm{Var}(\hat p)$. Taking square roots, with $g'(p) > 0$,

$$
\mathrm{SE}(D) \approx g'(p)\, \mathrm{SE}(\hat{p}) = \frac{400}{\ln 10\; p(1-p)} \sqrt{\frac{p(1-p)}{n}}.
$$

(This is the **delta method**.) The half-width of a 95% interval is $1.96\,\mathrm{SE}(D)$. Its value depends on the score through $g'(p)$ and on $n$ through $1/\sqrt{n}$. At $p = 0.5$, $g'(0.5) = 694.9$ (section 3.2.2), and (`worked.py` example 3.11):

- **400 games at 50%:** $1.96 \cdot 694.9 \cdot \sqrt{0.25/400} = 1.96 \cdot 694.9 \cdot 0.025 =$ **±34.0 Elo**. This is the project's rule of thumb, "400 games resolve about ±35 Elo".
- **376 games at the release score** $p = 220/376 = 0.5851$: the slope is larger away from 50%, $400/(2.302585 \cdot 0.5851 \cdot 0.4149) = 715.6$, the standard error of the score is $\sqrt{0.5851 \cdot 0.4149/376} = 0.0254$, and the half-width is $1.96 \cdot 715.6 \cdot 0.0254 =$ **±35.6 Elo**, the half-width of the bootstrap interval of section 3.5.3 within a point: $(98 - 28)/2 = 35$.
- **20 games at 50%:** **±152 Elo** by the delta method. Here the straight line is already rough: the ±21.9 points of section 3.1.2, converted exactly with $D(p)$, are $400 \log_{10}(0.719/0.281) = \pm 163$ Elo. Either way, a 20-game series is a very coarse ruler.

Turn the formula round to plan a match. For a half-width $h$ at $p \approx 0.5$, solve $h = 1.96 \cdot 694.9 \cdot 0.5/\sqrt{n}$ for $n$:

$$
n = \left(\frac{1.96 \cdot 0.5 \cdot 694.9}{h}\right)^2.
$$

For $h = 20$ Elo, **1160 games**; for $h = 10$, **4638 games**. Halving the half-width quadruples the games, as the $\sqrt{n}$ law says.

Two corrections to this formula matter in the project. First, the games are clustered by seed, so the real precision depends on how the games of a seed correlate (section 3.5.2): the formula is a guide, the bootstrap the measurement. Second, the formula assumes many independent openings; if the openings repeat, the effective $n$ is smaller than the game count. [Chapter 11](11-openings-and-limits.md#114-statistical-power) turns this into the notion of **statistical power** (the chance that a match detects a difference of a given size) and shows a case where it mattered.

### 3.6.3 Case study: what the release match could and could not show

**The question.** Before the release match, the project had to decide how many games to play, and what the match was *for*. The decision would rest on a benchmark of speed (section 3.7), run on the morning of the match; it found that the new build searches 2.05 times as many positions per second. The match's only job was to catch a surprise: a change in speed that somehow made level 5 play worse.

**The method.** The project wrote, before any game: "400 games resolve about ±35 Elo, so the match cannot confirm the expected gain. It is there to catch a regression the benchmark misses." The 400 one-second games took 69 minutes on the project's 4-core development machine.

**The result.** +60, interval +28 … +98, a half-width of about 35, as predicted for independent openings. Clustered by repeated opening (section 3.5.3), +13 … +109, a half-width of 48: coarser than planned, and the verdict still held.

**Other matches, other resolutions.** Earlier screenings used 20 games per pair, ±22 points of noise. At the other extreme, the networks' final tournament ([chapter 5](05-neural-networks.md#5103-case-study-the-final-tournament-of-the-networks)) counted **16 740 games on 186 openings**; the released network's +403 had an interval of +384 to +422, fine enough to show that two variants of the network were level: their difference was −2 (−21 to +15).

## 3.7 Decision rules committed before the results

### 3.7.1 Intuition: call your shot

A man fires at a barn, then paints a target around each bullet hole: every shot a bull's-eye. Decide what counts as success after seeing the results, and you will almost always find *some* reading under which your idea worked.

The cure is to **write the rule down first**: which number will be measured, how, and which value leads to which decision. Then play and apply the rule, whatever it says. The project committed such rules before the first game.

### 3.7.2 The mathematics: error rates and multiple comparisons

A decision rule maps data to a decision. Like any test it can be wrong in two ways: it can act when it should not (a **false positive**) or fail to act when it should (a **false negative**). For a rule based on a 95% interval, the false positive rate is controlled. A rule "act if the interval lies wholly above 0" acts, when the truth is 0, only if the lower end lands above 0, which happens with probability about 2.5%.

That guarantee holds **for one test, chosen in advance**. Suppose you test $M$ things, each at a false positive rate $\alpha$, and nothing is really there. If the tests are independent, the chance that at least one of them "succeeds" is

$$
1 - (1 - \alpha)^M.
$$

**Worked example (`worked.py` example 3.12).** A normal variable lies more than 2 standard deviations from its mean with probability **0.0455**. A tournament of six bots has 15 pairs. If the Bradley–Terry model were exactly right, the chance that at least one pair deviates by more than 2 standard deviations is $1 - (1 - 0.0455)^{15} =$ **0.50**, and on average **0.68** pairs would. (The 15 pairs are not quite independent, but the order of magnitude stands.) Finding one such pair in the tournament (section 3.8) is therefore no surprise. And if you try five variants of an idea and test each at 5%, the chance that at least one passes by luck alone is $1 - 0.95^5 =$ **0.226**. Peeking at a running match and stopping when it looks good is the same problem in time: each peek is another test.

> [!WARNING]
> **Pitfall: peeking at results before writing the rule.** Every look at the data before the rule is fixed is a chance to choose the rule that suits the data. Write the rule, commit it, then play. If you must change it after seeing data, say so, and treat the result as a new hypothesis for a fresh match.

> [!WARNING]
> **Pitfall: timed games compared across machines.** A bot on a clock plays better on a faster machine. A match on the clock is therefore a fact about one machine under one load, and cannot be replayed exactly. The project keeps clock series in files of their own, notes that its move times "compare bots within one file, not across machines", and plays both sides of a timed match on the same machine at the same time. Matches by node budget do not have this problem: they give the same games on any computer.

### 3.7.3 Case study: the release rule of the faster level 5

**The question.** Should the faster level 5 replace the one on the server?

**The rule.** The note that answers it begins with a sentence that is the point of this section: "The sections up to and including 'Release rule' were committed and pushed before any match game started." The rule, decided by the owner on 2026-12-15, has three parts (1–3) and a list of what does not count (4):

1. **The bar decides the release.** The combined speed-up is the ratio of the new build's median rate (a benchmark program searches 300 fixed positions with a fixed node budget and reports the positions examined per second) to the old build's, three runs each, interleaved, on an idle machine. Release only if the speed-up is at least 1.1 and every run gives the same checksum of the search's results (move, score, depth and nodes per position) as the reference ([chapter 10](10-speed-is-strength.md#1042-the-mathematics-identity-checksums-and-floating-point) explains the checksum). Otherwise, no release.
2. **The guard can only stop the release.** The timed match gives the new build's Elo against the old one with a 95% interval from 1000 bootstrap resamples over seeds. "Release unless the whole interval lies below 0, that is, unless its upper end is < 0."
3. **Validity.** The match counts if all 400 games finish and the referee (a small program that plays the two builds against each other, described below) never finds that the two builds disagree about the current position; "nothing else is a reason to discard or replay games".
4. **Reported only, not part of the rule:** nodes per move, depth, time per move, score by game length.

After the rule the note adds an expectation, "about +38" for a 1.25× speed-up or "about +119" for 2×, explicitly "not a decision criterion".

Look at the shape of the guard. It is deliberately one-sided and lenient: a negative point estimate whose interval reaches 0 still releases. If the new build were truly equal to the old, the guard would stop it only about 2.5% of the time (section 3.7.2). If it were truly 35 Elo *weaker*, the point estimate would sit near −35 and the upper end near 0, so the guard would stop it about half the time: a 400-game guard catches only large regressions. That is acceptable here because the bar, not the guard, carries the decision, and the bar's checksum shows that the faster build gives the same results as the old one on the benchmark positions at a fixed node budget.

**The method.** The benchmark ran three rounds on the development machine, before and after builds interleaved. The match was played on seeds 9401–9600, a range "no research note or committed CSV uses", by a small referee program that linked both builds into one process, gave them the same clock as the server, and checked after every move that both builds saw the same position.

**The result.**

1. **Bar: met.** The speed-up is $519\,085 / 253\,097 =$ 2.05× (at least 1.1 was needed), and every run gave the reference checksum.
2. **Guard: passed.** +60, 95% interval +28 … +98: the upper end is not below 0.
3. **Validity: valid.** 400 of 400 games, no position mismatch.

"By the rule fixed above", the faster build went to the server.

**What it means.** The verdict did not depend on anyone's reading of the numbers after the fact. The note reported a result below its own expectation (+60 against +123) without changing the decision: the expectation had been labelled "not a criterion" in advance.

## 3.8 Does one number fit? The χ² check

### 3.8.1 Intuition: a map that does not quite fold

One number per bot works only if strength is one-dimensional: if a bot that beats the field also beats each opponent by the predicted margin. Real players have *styles*. A bot that wins short, sharp games and loses long ones will do well against slow opponents and badly against patient ones, and no single number can describe both. So compare the table the model predicts with the table that was played, cell by cell.

### 3.8.2 The mathematics: residuals and the χ² statistic

For each pair $i < j$ the model predicts $i$'s expected score $e_{ij} = E(R_i - R_j)$ and so $e_{ij} n_{ij}$ wins in $n_{ij}$ games, with binomial standard deviation $\sqrt{n_{ij} e_{ij}(1 - e_{ij})}$. The standardised **residual** of the pair is

$$
z_{ij} = \frac{w_{ij} - n_{ij} e_{ij}}{\sqrt{n_{ij}\, e_{ij}(1 - e_{ij})}}.
$$

If the model is right and $n_{ij}$ is large, each $z_{ij}$ is roughly a standard normal variable. The sum of their squares,

$$
\chi^2 = \sum_{i<j} z_{ij}^2,
$$

then follows roughly a **χ² distribution**. A sum of $k$ independent squared standard normals has a χ² distribution with $k$ degrees of freedom, mean $k$ and variance $2k$. Our residuals are not quite independent: the ratings were fitted to the same data, and each of the $m - 1$ free ratings (one is the anchor) uses up one degree of freedom. So the statistic is compared with a χ² distribution on

$$
\text{dof} = \binom{m}{2} - (m - 1)
$$

degrees of freedom. (We state this correction without proof; it is the standard result for a χ² statistic whose expectations come from parameters fitted to the same data.) A value near dof, within a couple of $\sqrt{2\,\text{dof}}$, says the ratings explain the table about as well as chance allows; a value far above says there is structure the ratings miss. The **p-value**, $P(\chi^2_{\text{dof}} \ge \text{observed})$, is the probability of a misfit at least this large if the model were right; a small p-value (say below 0.05) means the model is hard to believe. For even dof it has a closed form, $e^{-x/2}\sum_{k=0}^{\text{dof}/2 - 1}\frac{(x/2)^k}{k!}$: integrating the χ² density by parts $\text{dof}/2 - 1$ times gives it, and it is also the probability that a Poisson variable with mean $x/2$ is at most $\text{dof}/2 - 1$. This is what `worked.py` uses.

The same caveats as before apply: games of one seed are correlated, so the binomial standard deviation is only approximately right, and the half win added each way shifts the ratings slightly. Read χ² as a diagnostic, not a precise test.

**Worked example: the largest residual of the tournament (`worked.py` example 3.13).** In the tournament of 2026-11-30, the goal-access alpha-beta bot won 29 of its 94 games against the phase-aware alpha-beta bot.

1. The ratings are +137.51 and +181.17, a difference of $D =$ **-43.66**.
2. The expected score: $E(-43.66) = 1/(1 + 10^{43.66/400}) =$ **0.4375**.
3. The expected wins: $94 \cdot 0.4375 =$ **41.13**.
4. The standard deviation: $\sqrt{94 \cdot 0.4375 \cdot 0.5625} =$ **4.81**.
5. The residual: $(29 - 41.13)/4.81 =$ **-2.52**.

Summing the squared residuals over all 15 pairs gives $\chi^2 =$ **18.66**, on **15 - 5 = 10** degrees of freedom, with a p-value of **0.045**.

### 3.8.3 Case study: styles hidden behind one number

**The tournament of 2026-11-30.** The project's report: "χ² = 18.7 on 10 degrees of freedom: close to transitive", where about $10 \pm 4$ is expected. One pair deviated by more than two standard deviations, the one computed above. By the arithmetic of section 3.7.2, one pair in fifteen beyond 2σ is about what chance alone gives, and a p-value of 0.045 for the whole table is borderline. The ratings are a fair summary, with a hint of style.

The hint becomes clear when the games are split by length, counted in complete moves after the opening (four of the six bots shown; the record has all six):

| bot | under 30 | 30–44 | 45 and more |
|---|---|---|---|
| the goal-access search | 20/45 (44%) | 43/88 (49%) | 259/337 (77%) |
| alpha-beta, phase-aware | 4/56 (7%) | 74/89 (83%) | 198/325 (61%) |
| alpha-beta, goal access | 1/81 (1%) | 11/94 (12%) | 230/295 (78%) |
| the trap-aware search | 111/111 (100%) | 39/44 (89%) | 68/315 (22%) |

The trap-aware search wins every short game and loses most long ones; the goal-access alpha-beta bot is the reverse. "One Elo number hides the styles below." The project also noted an **intransitivity**: the goal-access search leads the table but beat the phase-aware alpha-beta bot only 50 of 94. [Chapter 6](06-self-play.md#65-non-transitivity-beating-the-latest-champion-is-not-beating-all) returns to non-transitivity, where it decides whether beating the latest champion means beating all.

**The final tournament of the first learned evaluations (2026-12-04).** With the two learned bots of section 3.5.3 added to the six, eight bots on the same 47 openings, 2632 counted games, the fit was poor: "χ² = 51.7, where about 21 ± 6 is expected." The largest residual explains it: the trap-aware alpha-beta bot, a weak bot overall, won 42 of 94 against the first linear learned evaluation, "where its rating predicts 28" ($|z| = 3.2$). The learned bots had a **blind spot**, which a rating alone would have hidden, and which nothing in the linear loop's training would have found: its panel of control opponents had no such bot. A poor fit also has a practical consequence the project wrote down: "The order of close bots therefore depends on who else plays." In this larger panel, the goal-access alpha-beta bot fell from +138 to +124 and below the trap-aware alpha-beta (+135), although not one of their games against each other changed.

> [!TIP]
> **Key idea.** Ratings answer "who is stronger on average against this panel". The win matrix and its residuals answer "against whom, and how". Always look at both.

The χ² computation in `bot-tune elo`:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:259-272`

```haskell
      resid =
        [ (abs z, i, j, wi, n, e * fromIntegral n)
        | i <- order
        , j <- order
        , i < j
        , let g = pairGames i j
              n = length g
              wi = neumaierSum (map (score i) g)
              e = expect i j
              z = (wi - e * fromIntegral n) / sqrt (fromIntegral n * e * (1 - e))
        , n > 0
        ]
      chi2 = neumaierSum [z * z | (z, _, _, _, _, _) <- resid]
      dof = length resid - (length bots - 1)
```

1. `resid` is a list with one entry per pair that played: $\lvert z \rvert$, the two bots, $i$'s points, the games, and the expected wins.
2. Lines 3–5: for each pair of bots `i`, `j` with `i < j` (each unordered pair once).
3. Lines 6–10: `let` inside a comprehension defines local names: the pair's games `g`, their number `n`, `i`'s points `wi` (a win is 1, a game cut off at 300 moves is a half), the expected score `e` from the fitted ratings, and the residual `z` of section 3.8.2.
4. Line 11: pairs that never played are skipped.
5. Line 13: χ² is the sum of the squared residuals. The pattern `(z, _, _, _, _, _)` takes the first field of each entry and ignores the rest.
6. Line 14: degrees of freedom, the number of pairs minus the number of free ratings.

## Key takeaways

- A win rate over $n$ independent games has standard error $\sqrt{p(1-p)/n}$: about ±22 points at 20 games, ±5 at 400 (95%).
- Elo is log-odds: $E(D) = 1/(1 + 10^{-D/400})$; a score $p$ is $400 \log_{10}\frac{p}{1-p}$ Elo; 54% is +27.9.
- Bradley–Terry gives each player one strength; at its maximum-likelihood fit expected wins equal actual wins; MM finds it; half a win each way keeps sweeps finite; an anchor fixes the zero.
- A fair tournament is a round robin on fresh openings, each played twice with colours swapped; openings decided in the first move are dropped by a rule that ignores who won.
- The bootstrap gives an interval for any statistic; resample the largest unit within which games may depend on each other (a seed, or seeds sharing an opening).
- 400 games resolve about ±35 Elo; ±20 needs about 1 160 games. Decide what a match is for before choosing its length.
- Write the decision rule before the first game and keep to it.
- One rating per bot is a summary; check it against the win matrix with χ².

## Exercises

### Check yourself

**Exercise 3.1.** Why does a 400-game match not resolve a 20 Elo difference?

<details><summary>Answer</summary>

Because its 95% resolution is about ±35 Elo (section 3.6.2): a true +20 would typically be measured somewhere from −15 to +55, with an interval that usually includes 0. Even a half-width of ±20 Elo, about 1 160 games at an even score, only just excludes 0 when the estimate is +20; reliably *detecting* a 20-Elo difference needs more still ([chapter 11](11-openings-and-limits.md#1142-the-mathematics-power-detectable-effects-and-sample-size), statistical power).

</details>

**Exercise 3.2.** The tournament gives the guard-only bot a rating of 0. Does that mean it has no strength?

<details><summary>Answer</summary>

No. Elo ratings are defined only up to an additive constant (Bradley–Terry strengths up to a common factor), so one player is fixed at 0, the anchor. 0 means "the reference point", and every other rating is a difference from it. The guard-only bot was chosen as the anchor because it is the simplest bot, a search with no evaluation (it is also the weakest of the six).

</details>

**Exercise 3.3.** Why does the project play every opening twice, with colours swapped?

<details><summary>Answer</summary>

Because an opening can favour the side to move. Playing it once with each bot first gives each the same advantage, so the advantage cancels from the comparison. The two results of an opening are then negatively correlated, which reduces the variance of the bot's total on the opening (section 3.4.2).

</details>

**Exercise 3.4.** Why are the two games of a seed resampled together in the bootstrap, and not separately?

<details><summary>Answer</summary>

Because they are not independent: they share an opening, and their results are correlated. The bootstrap assumes the units it draws are independent, so the unit must be the seed (or a cluster of seeds if several seeds share a start). Drawing single games would get the variance wrong, in either direction.

</details>

**Exercise 3.5.** The release rule says a negative point estimate whose interval reaches 0 "still releases". Is that a mistake?

<details><summary>Answer</summary>

No, it is the design. The decision rests on the benchmark bar, which measured the speed-up and checked that the moves did not change; the match only guards against a large regression the benchmark could miss, and a 400-game match cannot resolve small ones.

</details>

**Exercise 3.6.** A tournament's χ² is 51.7 on 21 degrees of freedom. What does this tell you about the ratings?

<details><summary>Answer</summary>

That one number per bot does not explain the win matrix well: about $21 \pm 6$ would be expected if strength were transitive, and 51.7 is $(51.7 - 21)/\sqrt{42} = 4.7$ standard deviations above that. Some pairs do much better or worse than their ratings predict (styles, blind spots), and the order of close bots may change with the panel.

</details>

### Pen and paper

**Exercise 3.7.** (a) Starting from $E(D) = 1/(1 + 10^{-D/400})$, derive $D(p) = 400 \log_{10}\frac{p}{1-p}$. (b) Compute the Elo difference for scores of 59%, 70% and 220/376. (c) Show that $E(D) + E(-D) = 1$.

**Exercise 3.8.** Two players met; player 1 won $k_1$ games and player 2 won $k_2$. Write the Bradley–Terry log-likelihood, set its derivative to zero, and show that the maximum-likelihood Elo difference is $400 \log_{10}(k_1/k_2)$. Then show that one MM round from $\pi = (1, 1)$, followed by rescaling, already reaches it. What happens when $k_2 = 0$, and how does adding half a win each way fix it?

**Exercise 3.9.** The ordering test needs 14 of 20 for a search level. (a) Compute the probability that a level whose true win rate is 0.5 passes, and the probability that a level whose true win rate is 0.8 fails. (b) How many wins out of 40 would keep the same 70% bar, and what is the probability that a level at 0.5 passes it? (c) Why does the test nevertheless give the same answer on every run?

**Exercise 3.10.** Using the delta method, (a) compute the 95% half-width in Elo of a 100-game match at an even score; (b) find how many games give ±35 Elo at a score of 75%; (c) explain why the answer to (b) is larger than 400.

**Exercise 3.11.** In the tournament of 2026-11-30 the goal-access search won 50 of 94 against the phase-aware alpha-beta bot, and the fitted ratings are +242.88 and +181.17. Compute the model's expected wins and the residual $z$ for this pair. Is it one of the pairs beyond 2σ?

### With the code

**Exercise 3.12.** Build `bot-tune` ([Appendix E](appendix-e-running-the-code.md#e6-building-the-engine); in short, with GHC 9.10 and `cabal` installed, `cabal build exe:bot-tune` in the repository root; the build does not count towards the ten minutes). Reproduce the tournament's table from the committed files:

```bash
T=.ai/specs/research/2026-11-30-bot-tournament
cabal run -v0 bot-tune -- elo $T/round1.csv $T/round2.csv
```

Then run it again with `--boot 200` and `--boot 5000`. Which numbers change, which do not, and why?

**Exercise 3.13.** With the same tool, fit (a) `round1.csv` alone (five bots, before the goal-access search joined) and (b) the tournament files together with the two files of the learned bots' final tournament, `.ai/specs/research/2026-12-learned-eval/final/counts-learned.csv` and `counts-g3.csv`. Compare the order and ratings of the goal-access alpha-beta bot, the trap-aware search and the trap-aware alpha-beta bot across the three fits. What does this tell you about ratings of close bots?

**Exercise 3.14.** Write a short Python script (standard library only) that reads the release match, `.ai/specs/research/2026-12-16-faster-l5-release/match/match.csv`, drops the degenerate seeds (the file has one row per game with, among others, the columns `seed`, `winner` (`l5-new` or `l5-old`) and `moves`, the game's length in complete moves), and computes a 95% percentile bootstrap interval of the faster level 5's Elo (half a win each way) twice: resampling seeds, and resampling single games. Use 1000 resamples and `random.Random(1)`; to reproduce the project's draws, take the counted seeds in increasing order and call `choice` once per seed of a resample. Compare the two intervals with each other and with the published +28 … +98.

**Exercise 3.15.** Run the project's script for differences on the tournament files:

```bash
T=.ai/specs/research/2026-11-30-bot-tournament
python3 .ai/specs/research/2026-12-learned-eval/final/diff.py \
    search-access:200000 strong ab-phase:4 -- $T/round1.csv $T/round2.csv
```

Compare the interval of each difference with the two bots' individual intervals in the tournament table. For which pair do the individual intervals overlap, and is the difference nevertheless clear?

## Sources

| Claim | Source |
|---|---|
| Ordering test: seeds, bars, reasons, level 5's 14 of 20 | `test/BotSpec.hs:263-298`, `test/BotSpec.hs:316-321` |
| Gate pair of 2026-11-30: 15 of 20, 28 of 40, deterministic | `.ai/specs/research/2026-11-30-bot-tournament/README.md:138-145` |
| ±22/15/13/10 points; screening at 20 games | `docs/engine.md:228` |
| About ±3 games at 40 | `docs/engine.md:370` |
| Example values 3.1–3.3 | derived: `worked.py` examples 3.1, 3.2, 3.3 |
| Example values 3.4, 3.11 | derived: `worked.py` examples 3.4, 3.11 |
| Release match: 220/376, +60, +28 … +98, dropped seeds | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:86-95`, `.ai/specs/research/2026-12-16-faster-l5-release/match/elo.txt:1-9` |
| Example values 3.5 | derived: `worked.py` example 3.5 |
| `bot-tune elo`: method; port of the analysis script | `docs/engine.md:155`, `src/PaperSoccer/TournamentElo.hs:1-18` |
| MM iteration | `src/PaperSoccer/TournamentElo.hs:115-135` |
| Ratings from strengths | `src/PaperSoccer/TournamentElo.hs:145-148` |
| The 4 : 2 : 1 file | `test/TournamentEloSpec.hs:38-60` |
| Example values 3.6 | derived: `worked.py` example 3.6 |
| Published table, χ², "about 10 ± 4" reproduced | `test/TournamentEloSpec.hs:114-131` |
| "There is no single scale" | `.ai/specs/2026-11-30-tournament-and-search-access.md:19` |
| Results on seeds that chose the candidate are optimistic | `.ai/specs/research/2026-11-30-bot-tournament/history.md:8` |
| Tournament method | `.ai/specs/research/2026-11-30-bot-tournament/README.md:9-40` |
| Replay check: 60 games | `.ai/specs/research/2026-11-30-bot-tournament/README.md:16` |
| Times compare bots within one file | `.ai/specs/research/2026-11-30-bot-tournament/README.md:66` |
| Tournament table | `.ai/specs/research/2026-11-30-bot-tournament/README.md:70-79` |
| Example values 3.7 | derived: `worked.py` example 3.7 |
| Half win: about 0.2 Elo in the release match; +245.9 without it | derived: `worked.py` examples 3.5 and 3.7, the latter refitted without the half win |
| Existence of the maximum (Ford, 1957; Hunter, 2004) | derived: Hunter (2004), [Appendix G](appendix-g-bibliography.md) |
| Order kept; +226 … +95 with the dropped seeds kept | derived: [solutions](solutions/03-measuring-strength.md#derivations-referred-to-from-the-chapter); `worked.py` example 3.7 refitted on all 50 seeds |
| +136 over `strong`; levels then and now | `.ai/specs/2026-11-30-tournament-and-search-access.md:9`, `docs/engine.md:55` |
| The six bots | `docs/engine.md:272-278`, `docs/engine.md:300-305` |
| χ² 18.7, the 2σ pair, 50 of 94 | `.ai/specs/research/2026-11-30-bot-tournament/README.md:85-93` |
| Score by game length | `.ai/specs/research/2026-11-30-bot-tournament/README.md:95-104` |
| Example values 3.8 | derived: `worked.py` example 3.8 |
| Tournament plan | `src/PaperSoccer/Tournament.hs:55-63` |
| Degenerate-seed rule | `src/PaperSoccer/TournamentElo.hs:70-73` |
| Seats by seed parity | `src/PaperSoccer/Tournament.hs:164-169` |
| Percentile indices | `src/PaperSoccer/TournamentElo.hs:215-219` |
| Clustered bootstrap, `--clusters` | `src/PaperSoccer/TournamentElo.hs:150-162`, `docs/engine.md:22` |
| Example values 3.9 | derived: `worked.py` example 3.9 from `.ai/specs/research/2026-11-30-bot-tournament/gate.csv` |
| Example values 3.10 | derived: `worked.py` example 3.10 from `.ai/specs/research/2026-12-16-faster-l5-release/match/match.csv` |
| +136 (+89 to +181) | derived: `python3 .ai/specs/research/2026-12-learned-eval/final/diff.py search-access:200000 strong -- round1.csv round2.csv` (the tournament files) |
| "200 different openings" | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:50` |
| Opening passes chosen by the seed modulo the legal passes | `src/PaperSoccer/Tournament.hs:117-123` |
| Dropped seeds 56 apart | `.ai/specs/research/2026-12-16-faster-l5-release/match/elo.txt:2` |
| 60 and 50 distinct openings; 57 clusters; +13 … +109 | derived: the `cabal repl` script and `bot-tune elo --clusters` of section 3.5.3 |
| Period 168; 56 apart for 9 643 of seeds 1–10 000 | derived: the `cabal repl` count of [section 11.2.2](11-openings-and-limits.md#1122-the-mathematics-distinct-games-and-the-effective-number) |
| Learned bots' differences | `.ai/specs/research/2026-12-learned-eval/README.md:395-406` |
| Openings not new to the learned bots | `.ai/specs/research/2026-12-learned-eval/README.md:350` |
| Learned bots' tournament: 2632 games, blind spot, χ² 51.7 | `.ai/specs/research/2026-12-learned-eval/README.md:360-381` |
| +124, +135; z of 3.2 | `.ai/specs/research/2026-12-learned-eval/final/counts-elo.md:1-35` |
| Example values 3.11; ±163 | derived: `worked.py` example 3.11; $400 \log_{10}(0.719/0.281)$ |
| Network tournament: 16 740 games, +403, −2 | `.ai/specs/research/2026-12-learned-eval/README.md:582`, `.ai/specs/research/2026-12-learned-eval/README.md:589-599`, `.ai/specs/research/2026-12-learned-eval/README.md:615-621` |
| Release rule, seeds, 69 min, bar, verdict | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:5`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:14-23`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:51`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:82`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:117-123` |
| Disturbances reported, not corrected | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:20`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:110-115` |
| Timed games not reproducible | `src/PaperSoccer/Tournament.hs:98-102` |
| Example values 3.12 | derived: `worked.py` example 3.12 |
| Example values 3.13 | derived: `worked.py` example 3.13 |
| χ² code | `src/PaperSoccer/TournamentElo.hs:259-272` |
| Figures 3.1, 3.2 | derived: `python3 docs/book/tools/examples/ch03.py figures` |
