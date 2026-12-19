# Chapter 6. Self-play and reinforcement learning

**Prerequisites:** chapters [1](01-games-as-search.md) (search; Monte Carlo tree search in [section 1.9](01-games-as-search.md#19-monte-carlo-tree-search)), [2](02-evaluation-by-hand.md) (evaluation functions), [3](03-measuring-strength.md) (win rates, Elo, intervals), [4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) (a model fitted by log-loss) and [5](05-neural-networks.md#52-the-multilayer-perceptron) (the small neural network), and from your courses: expectation, the binomial distribution, conditional probability.
**Reading time:** about 1 hour 15 minutes, plus 1 hour for the exercises.

## Learning objectives

After this chapter you can:

- name the parts of a reinforcement-learning problem (agent, environment, reward, return, policy, value function) and map them onto a two-player game;
- compute Monte Carlo value targets from a game, and say which slice of reinforcement learning the project used;
- describe the generation loop of self-play (play, fit, gate, champion) and read it in the project's code;
- treat the acceptance gate as a statistical test: compute its false-promotion rate and power, and compare two gate designs;
- recognise non-transitivity in a table of results;
- explain why deterministic self-play needs exploration, and measure how much a set of games repeats;
- estimate the compute budget of a training run from a speed measurement and a ledger;
- carry out a temporal-difference update and a PUCT selection by hand, knowing that the project used neither.

## Summary

A program can learn to evaluate positions without a teacher: it plays itself, and the result of each game becomes the label of every position in it. This is a small slice of *reinforcement learning*: a *value function* learned from *Monte Carlo targets* (final results), without discounting, temporal-difference updates or a network that proposes moves. Around it the project built a *generation loop*: the best model so far, the *champion*, plays thousands of games; a new model is fitted to them; it replaces the champion if it wins an *acceptance gate*. From all-zero weights, a linear model reached the best hand-written bot's level within six generations and stopped there; a small network trained the same way went about 110 Elo above the best linear model and became level 5. The gate was the weak point: 100 games at 55% let in about one equal candidate in five, and because strength in self-play is not transitive, the network's run fell from +412 to +298 as it trained on. A stricter gate stopped the fall but did not lift the plateau. All of it used 23.556 hours of a rented cloud machine, about eleven dollars. Temporal-difference learning and AlphaZero-style search close the chapter as theory the project did not use.

## 6.1 Reinforcement learning: learning from consequences

### 6.1.1 Intuition: learning a game without a teacher

A child learning to ride a bicycle gets no table of correct handlebar angles. It tries, falls or does not, and slowly learns which situations lead to falling. The feedback is a *consequence*, and it comes late: the wobble that caused the fall happened a second before the ground arrived.

Supervised learning ([chapter 4](04-supervised-learning.md#41-supervised-learning-data-labels-model-and-loss)) has a teacher: every example comes with its correct answer, the *label*. In a game nobody knows the true value of a middle-game position; if we did, we would not need a bot. What we get, free and unlimited, is the consequence of play: who won. Reinforcement learning studies learning from such consequences. Two things make it harder than supervised learning:

1. **The feedback is delayed.** A game of paper soccer lasts about forty complete moves, and only the last says who won. Which move deserves the credit?
2. **The learner makes its own data.** A bot that never leaves the centre never learns what happens near the edges. Change the bot and the data changes.

### 6.1.2 The mathematics: agent, environment, reward, return and value

A reinforcement-learning problem has five ingredients:

- an **agent**, the learner that chooses actions;
- an **environment**, everything else, in some **state** $s$ (for us, a position, [chapter 0](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics));
- **actions** $a \in A(s)$ open to the agent in state $s$ (for us, complete moves);
- a **reward** $r$, a number the environment returns after each action;
- a **policy** $\pi$, the agent's rule for choosing actions: random, with $\pi(a \mid s)$ the probability of $a$ in $s$, or deterministic.

Play produces $s_0, a_0, r_1, s_1, a_1, r_2, \dots$ until a terminal state $s_T$ ends the *episode* (a game). The **return** from time $t$ is the reward still to come,

$$
G_t = r_{t+1} + \gamma r_{t+2} + \gamma^2 r_{t+3} + \dots + \gamma^{T-t-1} r_T,
$$

with a **discount factor** $\gamma \in [0, 1]$: with $\gamma < 1$ a reward now counts more than the same reward later. A game is finite, so $\gamma = 1$ is allowed, and we use it. The **value function** of a policy is the expected return from a state:

$$
v_\pi(s) = \mathbb{E}_\pi\left[\, G_t \mid s_t = s \,\right],
$$

the expectation being over everything random after $s$.

**A game in these terms.** Take the view of the *side to move* in every state: the agent is whoever is about to move, and the opponent is part of the environment. Every reward is 0 except the last, which is 1 for the winner and 0 for the loser (a game cut off after 300 complete moves, which the project's tools allow, gives $\tfrac12$ to each). With $\gamma = 1$, the return of a position is the final result for the side to move there, a number that is 0 or 1 (no game reached the cap), so its expectation is a probability:

$$
v_\pi(s) = P_\pi(\text{the side to move at } s \text{ wins}).
$$

Here $\pi$ is the policy of *both* players; in self-play both use the same one. This is not the *true* value of chapter 1, $V(s) = \pm 1$ under perfect play ([section 1.2](01-games-as-search.md#12-minimax-and-negamax)): a position a perfect player wins can have $v_\pi(s) = 0.3$ if the bot often misplays it. The value function depends on who plays.

**The value and the evaluation.** An evaluation function ([section 2.1](02-evaluation-by-hand.md#21-what-an-evaluation-function-does)) scores a position for the side to move. A learned evaluation is a model $\hat v(s; \theta)$ of a value function, with parameters $\theta$: [chapter 4's logistic model](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) $\sigma(\mathbf{w}^\top \mathbf{x} + w_0)$ on a feature vector $\mathbf{x}$, or [chapter 5's network](05-neural-networks.md#52-the-multilayer-perceptron). Write $z = \mathbf{w}^\top \mathbf{x} + w_0$, the *logit*, for the number inside $\sigma$. Since $\sigma$ is increasing, ordering positions by $\sigma(z)$ is ordering them by $z$, so the search can use $z$, scaled to an integer, as its leaf score; and since $\sigma(-z) = 1 - \sigma(z)$, negating $z$ turns the side to move's chance into the opponent's, the flip negamax makes.

**Two jobs.** Every reinforcement-learning method mixes **prediction** (for a fixed policy $\pi$, estimate $v_\pi$) and **control** (use the estimate to find a better policy). In a game with a search, control comes almost free: a search that scores its leaves with $\hat v$ is a policy, and a better $\hat v$ usually makes a better search (section 6.3).

> [!TIP]
> **Key idea.** With a reward only at the end and no discount, the value of a position is the probability that the side to move wins, *given how both sides play*. Learning an evaluation function is learning that probability.

### 6.1.3 Case study: the project's problem, in these words

**The question.** By late November 2026 the project's best bot, the goal-access search (`search-access`), used an evaluation written by hand ([section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)). The specification of 2026-12-01 asked (its question Q1) whether a bot that starts with no knowledge and learns only from its own games could reach the trap-aware search (`strong`; the *primary goal*), or even pass the goal-access search (the *stretch goal*). The owner fixed the method in advance:

- **D1, path A:** a learned evaluation inside the existing search. "AlphaZero-style policy/value networks with MCTS (path B) are out of scope" (section 6.9).
- **D2:** "The bot learns by self-play from zero weights. The features are designed by us; the weights come only from the bot's own games."

**The method, mapped onto the vocabulary.**

| Reinforcement learning | In the project |
|---|---|
| state $s$ | a position at the start of a complete move |
| action $a$ | a complete move |
| agent and policy $\pi$ | the engine's search ([chapter 1](01-games-as-search.md#143-case-study-the-engines-search)) at a node budget, with the learned model at its leaves |
| environment | the rules, and the opponent: the same bot on the other side |
| reward | 1 for a win, 0 for a loss, at the end only ($\tfrac12$ each for a game cut off at 300 moves) |
| discount $\gamma$ | 1 |
| value $\hat v(s; \theta)$ | first a linear model of 15 features with one weight set per *seal state* (whether each goal can still be reached), then the 19 → 64 → 1 network of [chapter 5](05-neural-networks.md#523-case-study-the-shape-of-the-projects-network) (its 19 inputs: the 15 features and the seal state as 4 zero-or-one numbers) |
| what is learned | the value only; the policy is always "search, and score the leaves with $\hat v$" |

**What it means: the slice the project used.**

- **Used:** a value function learned from **Monte Carlo targets** (section 6.2), from **self-play** games, in a **generation loop** with an **acceptance gate** (sections 6.3, 6.4), with **exploration** only through random moves at the start of each game (section 6.6).
- **Not used:** discounting; **temporal-difference learning** (section 6.8); a **policy network**, which proposes moves; **tree search guided by a network**, AlphaZero's method (section 6.9). These are taught as theory, marked "not used in this project", and [chapter 12](12-research-method.md#127-the-paths-not-taken) counts them among the paths not taken.

The training step itself, a log-loss fit of labelled rows, is [chapter 4's supervised learning](04-supervised-learning.md#41-supervised-learning-data-labels-model-and-loss). Reinforcement learning enters through *where the labels come from*: the learner's own games, so each new model changes the data the next one learns from.

## 6.2 Monte Carlo value targets: training on final results

### 6.2.1 Intuition: judging a position by how games from it ended

How good is a chess opening for White? Open a database of a thousand master games that reached it and count: White won 540, lost 460. The opening is worth about 54% for White, *for players like those*. That is a Monte Carlo value estimate: **the value of a position is the average result of games that passed through it** (the name comes from the casino: an answer computed by averaging random samples). It is honest, because each result is a real outcome, and noisy, because a position early in a game is followed by forty moves that can each go either way.

Positions are rarely repeated exactly, so a learned model counts more cleverly: each position is described by features and labelled with the result of its game, and a model fitted to predict the label lets positions with similar features share their evidence.

### 6.2.2 The mathematics: the target, its expectation and its noise

**The target.** For each position $s_t$ of a game, the **Monte Carlo target** is its return $G_t$: the final result for the side to move at $s_t$. The labels of one game alternate with the side to move.

**Worked example (`worked.py` example 6.1).** A game has five complete moves after its random opening moves (a *ply* is one complete move by one side). The first player makes the first, third and fifth of them and wins. The targets are **1, 0, 1, 0, 1**. A real game gives more: the network run's first iteration produced 172 094 rows from 4 625 games, 37.2 rows per game.

**Why the target is right on average.** By the definition of the value function, $\mathbb{E}_\pi[\, G_t \mid s_t = s \,] = v_\pi(s)$: $G_t$ is an **unbiased** sample of $v_\pi(s)$. Each $G_t$ is 0 or 1 with mean $v_\pi(s)$, so the average of $n$ independent targets from games through $s$ has variance $v_\pi(s)(1 - v_\pi(s))/n$, the binomial model of [section 3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error), provided the games are independent and the policy stays the same.

**With a model.** We fit $\theta$ to $m$ rows $(\mathbf{x}_i, y_i)$, with $y_i$ the target of row $i$, by minimising [chapter 4's](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) **log-loss**,

$$
L(\theta) = -\frac{1}{m} \sum_{i=1}^{m} \Big[ y_i \ln \hat v_i + (1 - y_i) \ln (1 - \hat v_i) \Big], \qquad \hat v_i = \hat v(s_i; \theta),
$$

plus a regularisation term, a penalty on large weights ([chapter 4](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)). Why this loss? For one position whose label is 1 with probability $q$, the expected loss of a prediction $\hat v$ is $-q \ln \hat v - (1-q) \ln(1 - \hat v)$. Its derivative, $-q/\hat v + (1-q)/(1-\hat v)$, is zero when $q(1 - \hat v) = (1-q)\hat v$, that is at $\hat v = q$, and the second derivative $q/\hat v^2 + (1-q)/(1-\hat v)^2$ is positive, so it is a minimum. **The log-loss is minimised by predicting the true probability.** Over many positions the argument works position by position. By the law of total expectation the model's expected loss is the average, over positions $s$, of its expected loss at $s$ given that position; each such term is the one-position loss above with $q = v_\pi(s)$, smallest at $\hat v(s) = v_\pi(s)$. A model free to choose its prediction at every position minimises every term at once by predicting $v_\pi(s)$ everywhere: a model fitted to Monte Carlo targets aims at the value of the policy that played. (A model with few parameters may not be able to represent $v_\pi$ exactly; it then gets as close as its form allows, as measured by the log-loss.)

**Three cautions.**

1. **Rows of one game are not independent**: they share one result. This is the cluster problem of [section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap), and it is why the project holds out *whole games*, by seed, to measure error on unseen data.
2. **The policy changes.** Each fit uses the games of the last three iterations (a *window*), played by up to three champions, so the target mixes their values. That is harmless when the champions are similar.
3. **Early targets are noisy.** A position at move 5 of 40 is followed by 35 moves; its label says more about them than about it. [Chapter 8](08-diagnosing-a-model.md#81-label-noise-and-the-noise-ceiling) measures the project's label noise.

**Worked example: a value read from data (`worked.py` example 6.2).** In the first linear fit (section 6.2.3), 2 212 held-out positions had the side to move's *own* goal sealed: no path of undrawn segments led into it, so it could not concede ([section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)). Their average label was 0.977. Under the binomial model its standard error is $\sqrt{0.977 \times 0.023 / 2212} = $ 0.0032, a 95% interval of 0.971 to 0.983. The model predicted 0.970 on average, 0.007 lower. By caution 1 that interval is too narrow, since the positions came from fewer games; the project did not compute the honest one.

### 6.2.3 Case study: the rows of a self-play game

**The question.** What exactly does one game give the learner? The specification's rule S1: "one row per position at the start of a complete move after the last random one: seed, ply, side to move, seal state, feature vector, the game result for the side to move (1, 0, or 0.5 when cut off at 300 moves)".

**The method.** One pure function plays the game and writes its rows, so the same bot, number of random moves, board and seed give the same rows ([section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)).

Excerpt: `src/PaperSoccer/SelfPlay.hs@84a9a61:215-244`

```haskell
selfPlayTrace :: Level -> Int -> Size -> Int -> (SelfPlayGame, [B.Position])
selfPlayTrace lvl r s seed =
  let (final, n, starts) = play (mkSMGen (fromIntegral seed)) (opening seed (4 :: Int) (B.newGame s)) 0 []
      win = winner <$> B.ending final
      result side = case win of
        Nothing -> 0.5
        Just w -> if w == side then 1 else 0
      rows =
        [ Row seed k (sideNo side) (sealIndex st) xs (result side)
        | (k, side, (st, xs), _) <- reverse starts
        ]
      status
        | n <= 1 && isJust win = Degenerate
        | null rows = NoRows
        | otherwise = Kept
      kept = status == Kept
   in (SelfPlayGame seed n win status (if kept then rows else []), if kept then [p | (_, _, _, p) <- reverse starts] else [])
  where
    sideNo First = 1
    sideNo Second = 2
    play g p !n acc
      | isJust (B.ending p) || n >= moveCap = (p, n, acc)
      | n < r = case completeMoves p of
          [] -> (p, n, acc)
          ms ->
            let (i, g') = nextInt g
             in play g' (snd (ms !! (i `mod` length ms))) (n + 1) acc
      | otherwise = case chooseMove lvl (seed * 1000 + n) p of
          Nothing -> (p, n, acc)
          Just m -> play g (foldl (flip B.passUnchecked) p m) (n + 1) ((n, B.toMove p, featureVector p, p) : acc)
```

1. **Line 1.** The inputs: a bot (`Level`), the number `r` of random complete moves, the board size and the seed; the output: the game and the positions behind its rows ([B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures)).
2. **Lines 2–3.** The local function `play` (defined after `where`, [B.6](appendix-b-reading-haskell.md#b6-let-where-and-local-definitions)) plays the game from the position after four seeded opening passes, with a pseudo-random generator made from the seed (`mkSMGen`). It returns the final position, the number of complete moves `n`, and the list `starts` of positions where the bot moved.
3. **Line 4.** `win` is `Just` the winner, or `Nothing` if the game was cut off: `winner <$> …` applies `winner` inside the `Maybe` that `B.ending` returns ([B.3](appendix-b-reading-haskell.md#b3-data-types)).
4. **Lines 5–7, the Monte Carlo target.** `result side` is 0.5 with no winner, 1 if `side` won, 0 otherwise ([B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
5. **Lines 8–11, the rows.** A list comprehension ([B.7](appendix-b-reading-haskell.md#b7-lists-comprehensions-and-the-standard-functions)) makes one `Row` per recorded start: seed, ply `k` (the number of the complete move in the game, from 0, random moves included), side (1 or 2), seal state, features `xs`, target. `starts` was built by adding each entry at the front, newest first, so `reverse` restores game order.
6. **Lines 12–17.** A game decided in its first complete move is *degenerate* (its opening left a goal open) and gives no rows, as such openings are dropped from matches ([section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)); so does a game that ended during the random moves. Otherwise the rows are kept and returned.
7. **Lines 18–22.** `sideNo` turns a side into 1 or 2. `play` calls itself once per complete move and stops when the game has ended, reached `moveCap` (300 moves), or has no move (`[] ->`, `Nothing ->`). The `!` makes the counter strict ([B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)).
8. **Lines 23–27, exploration.** For the first `r` moves, `play` lists every complete move and plays the one at a random index (`ms !! i` is the element at index `i`): a uniformly random move. No row is recorded, because these moves are not the bot's policy.
9. **Lines 28–30, the bot's moves.** Then the bot chooses with its search (`chooseMove`; the number `seed * 1000 + n` seeds the bots that use random numbers, so every choice is repeatable, and `Nothing` means the game has ended), the move's passes are applied one by one (`foldl (flip B.passUnchecked) p m`), and the ply, side, features and position *before* the move are recorded.

**The result.** At the measurement of 2026-12-01 a game lasted "39–44 complete moves on average by series" and gave "38–43 rows". No game reached the cap. About 92.4% of rows had neither goal sealed and 0.5% both. The rows were stored as gzip CSV, about 0.54 MB per 1 000 games.

**A sanity check.** Before the loop, the project tested the pipeline once on a known bot. It played 15 000 games of an older fitted evaluation against itself, kept 14 616 games and 642 008 rows, and fitted the linear model once: *the first linear learned evaluation* (G3 in the project's notes). Its held-out log-loss was 0.639, against 0.693 ($\ln 2$) for a coin that always says 0.5. The specification asked that it learn "the known signs":

| seal state | held-out rows | model's average chance | actual result |
|---|---|---|---|
| own goal sealed | 2 212 | 0.970 | 0.977 |
| attacked goal sealed | 2 294 | 0.039 | 0.034 |

**What it means.** The Monte Carlo targets carried what a human would write down, and more: with both goals open the model learned that each way into its own goal counts against the side to move and each way into the attacked goal for it, although the weights it started from "say nothing about goal access". At 200 000 nodes it won 131 of 180 control games, +314 Elo on the scale of [chapter 3's tournament](03-measuring-strength.md#333-case-study-the-tournament-of-2026-11-30). It did not start from zero, so it did not answer Q1; the loop did.

> [!WARNING]
> **Pitfall: a feature that never varies.** The check found that `mobility` "is 0 in every row: it is constant at the start of a move, where rows are taken, so the model cannot learn a weight for it". A model learns only from variation in its data, and rows taken at one moment of each turn see a narrower world than the search sees at its leaves.

## 6.3 Self-play and the generation loop

### 6.3.1 Intuition: a sparring partner who is yourself

A boxer needs a sparring partner slightly better than herself: too weak and she learns nothing, too strong and she learns only to lose. In self-play the partner is the boxer herself, and improves with her.

The project's loop runs in **generations**. The best model so far, the **champion**, plays thousands of games against itself. A **candidate** is fitted to them. The two play a qualifying match, the **gate**; if the candidate wins clearly it becomes champion, otherwise the champion stays and plays more games. From time to time the champion also plays a fixed panel of outside bots, a **control match**, to show whether "better than the last champion" means "better". Figure 6.1 draws the loop.

```mermaid
flowchart LR
  C["Champion<br/>(start: all weights 0)"] --> P["Self-play<br/>5 000 games"]
  P --> D["Rows: features + final result<br/>(last 3 iterations)"]
  D --> F["Fit a candidate<br/>(log-loss)"]
  F --> G{"Gate: candidate vs champion<br/>enough points?"}
  G -- "yes" --> N["Candidate becomes champion"]
  G -- "no" --> K["Champion stays"]
  N --> M["Every 2nd new champion:<br/>control match vs a fixed panel"]
  N --> C
  K --> C
```

*Figure 6.1.* One generation of the project's loop, with the first gate design (the stricter gate of section 6.4.3 also plays older champions). The gate decides who plays the next games; the control match only measures, and decides when to stop.

### 6.3.2 The mathematics: policy evaluation, policy improvement and the loop

**Policy iteration** (Sutton and Barto, chapter 4) starts from any policy $\pi_0$ and repeats:

1. **Evaluate:** compute $v_{\pi_k}$.
2. **Improve:** let $\pi_{k+1}$ be *greedy* with respect to $v_{\pi_k}$: in every state, choose the action whose next state has the best value.

The **policy improvement theorem** (for a fixed environment) says the greedy policy is at least as good as $\pi_k$ everywhere, and strictly better somewhere unless $\pi_k$ is optimal. The idea: in one state, the greedy action's value is the largest over all actions, so at least that of $\pi_k$'s action; switching in that state and following $\pi_k$ afterwards cannot lose, and the argument extends state by state (Sutton and Barto, section 4.2, give the proof). With exact values and finitely many policies, policy iteration ends at an optimal policy. In a two-player game "best" is read with negamax ([section 1.2](01-games-as-search.md#12-minimax-and-negamax)): after my move the value of the next position is my *opponent's* chance, so the greedy move maximises $1 - v(s \cdot a)$.

**The loop as approximate policy iteration.**

- **Evaluate:** the champion $\pi_k$ plays $n_{\text{sp}} = 5\,000$ self-play games, and $\hat v(\cdot\,; \theta_{k+1})$ is fitted to their Monte Carlo targets, pooled with the previous two iterations': a noisy approximation of $v_{\pi_k}$.
- **Improve:** the candidate $\pi_{k+1}$ is the search with $\hat v(\cdot\,; \theta_{k+1})$ at its leaves, which looks several moves ahead (at 10 000 positions per move in self-play) rather than one.

Neither step is exact, so the theorem's guarantee is lost. Worse, in self-play the opponent changes too: even exact greedy steps guarantee only that $\pi_{k+1}$ does well against $\pi_k$, not against every earlier policy (section 6.5). And the fitted value has errors, and a search can steer towards positions the model overrates. Hence the gate (section 6.4): $\pi_{k+1}$ replaces $\pi_k$ only if it beats it.

**The start from zero.** With every weight 0 the model says $\sigma(0) = 0.5$ everywhere and the leaf score is 0, so the search sees only what it can prove within its horizon: a goal, a player stuck. The first champion is a pure tactician, and its games are the first data. Rule S4 of the specification: "The bot then sees only the game's end within its horizon".

**Seeds.** The loop uses three disjoint seed ranges: training games of iteration $i$ use $100\,000 + 10\,000\,i + j$, gates $500\,000 + 1\,000\,i + j$, control matches 3001–3030. The ranges allow 40 iterations, and a test checks that they never meet. (Section 6.6 shows that different seeds can still give the same opening.)

### 6.3.3 Case study: `learn/loop.py`, and the linear loop from zero

**The question.** Starting from all-zero weights, how far does a linear model get?

**The method.** The loop is a Python program, `learn/loop.py`, that calls the engine's tool `bot-tune` for games and a trainer for fits. Its main method:

Excerpt: `learn/loop.py@84a9a61:711-743`

```python
    def loop(self, iterations: int, hours: float, control_minutes: float) -> str:
        """Runs until something stops it, and says what."""
        self.check_run()
        t0 = time.monotonic()
        self.repair()
        longest, control_s, played = 0.0, control_minutes * 60, 0
        while True:
            if control_due(self.gates(), self.controls()):
                t = time.monotonic()
                self.control(self.champion())
                control_s = time.monotonic() - t
            if stalled(self.controls()):
                why = f"{CONTROLS_WITHOUT_GAIN} control matches in a row without a gain (L4)"
                break
            i = len(self.gates())
            if i >= ITERATIONS:
                why = f"iteration {ITERATIONS - 1} was the last one the seeds allow (S3)"
                break
            if played >= iterations:
                why = f"{iterations} iterations were asked for"
                break
            if time.monotonic() - t0 + longest + control_s > hours * 3600:
                why = f"another iteration and a control match do not fit in {hours:g} h"
                break
            t = time.monotonic()
            self.gate(i, self.train(i))
            longest = max(longest, time.monotonic() - t)
            played += 1
        name = self.champion()
        if name != "start" and all(c["model"] != name for c in self.controls()):
            self.control(name)
        self.say(f"stopped: {why}")
        return why
```

1. **Lines 3–6.** Check the run (a linear run must start from zero weights), repair files left half-written by an interruption, start the clocks. All state is read back from files (`gates.csv`, `control.csv`), so the same command resumes a stopped run.
2. **Lines 8–11.** After two new champions since the last control match (`control_due`), play one and time it.
3. **Lines 12–14.** Stop after three control matches in a row without a gain (`stalled`, section 6.4).
4. **Lines 15–24.** Stop if the seeds are used up (40 iterations), the requested iterations are done, or another iteration plus a control match would not fit in the hours allowed, judged by the longest iteration so far, so a block on a rented machine ends before its time runs out.
5. **Lines 25–28, one generation.** `self.train(i)` plays iteration $i$'s self-play if it is missing and fits the candidate; `self.gate(i, …)` plays the gate and records the decision.
6. **Lines 29–33.** The final champion gets a control match if it has none, and the loop says why it stopped.

We write it*NN* for the candidate fitted in iteration *NN* (and for the champion it may become). The linear loop ran on a rented machine on 2026-12-03 and 2026-12-04, in three blocks after a first attempt that stalled (the pitfall in section 6.7.3), with 5 000 games per iteration and a gate of 100 games at 55%. One setting changed at a time when the curve flattened: iterations 0–11 at a self-play budget of 10 000 nodes, 12–18 at 50 000, 19–24 at 10 000 with 4 random opening moves instead of 2.

**The result.** Control matches, 60 games against each of three bots (the goal-access search, the trap-aware search and the guard-only bot) on seeds 3001–3030 with both colours, put the champions on the scale of [chapter 3's tournament](03-measuring-strength.md#333-case-study-the-tournament-of-2026-11-30), guard-only bot at 0:

| champion (iteration) | self-play setting | Elo | 95% interval | a gain? |
|---|---|---|---|---|
| 5 | 10 000 nodes | +282 | +226 to +354 | yes (the first) |
| 11 | 10 000 nodes | +266 | +214 to +325 | no |
| 12 | 50 000 nodes | +236 | +178 to +298 | no |
| 24 | 10 000 nodes, 4 random moves | +272 | +217 to +334 | no |

"The loop learned from nothing to about the level of `search-access` within six iterations, and then stayed there": on the same scale the goal-access search stood at +237 and the trap-aware search at +139 (the control fit adds the control games to [chapter 3's tournament](03-measuring-strength.md#333-case-study-the-tournament-of-2026-11-30), so these differ a little from chapter 3's +243 and +107). The first linear learned evaluation of section 6.2.3 (+314), trained on an older bot's games, was "not measurably better or worse than the loop's champions"; it simply did not start from zero. Three control matches without a gain stopped the loop after iteration 24, whose champion (`it24`) we call *the linear loop's last champion*, as [chapter 3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) does. Neither more iterations, "nor five times the nodes, nor more varied games made it measurably stronger". In the final tournament of 2026-12-04, on 47 openings whose seeds no model had been trained, gated or chosen on (though the same starting positions had occurred in self-play, section 6.6), it was **133 Elo above the trap-aware search** by node count (95% interval +99 to +169) and 13 above the goal-access search (−24 to +54): Q1's primary goal met, the stretch goal "not shown".

**What it means.** A loop starting from nothing reached, in about six generations, the strength of the project's best hand-written evaluation. Then it stopped, and "a linear model on these 15 features seems to end here". The project kept the loop and the features and replaced the linear model by [chapter 5's network](05-neural-networks.md#523-case-study-the-shape-of-the-projects-network). Run the same way from zero (the run `mlp-a`), its control Elo rose to +332 after two iterations and to **+412** at iteration 8, above every linear model (a control-match Elo; the larger final tournament put it at +403); in its final tournament it was about 106 Elo above the first linear learned evaluation by node count (+88 to +123), and on 2026-12-07 it became level 5, *the released network* of this book. Figure 6.3 (section 6.5) shows the control curves.

> [!NOTE]
> **How this was produced.** `learn/loop.sh run learn/runs/<name>` on a rented 16-core cloud machine (blocks R2–R5 for the linear loop, A1 and A2 for the network). In the repository: every model (`learn/runs/*/models/`), every gate and control result and its games (`gates.csv`, `control.csv`, `gates/`, `control/`), the fit log (`log.csv`) and the ledger of hours. **Not** in it: the self-play rows, which can be played again from the models and seeds but only with hours of many cores. The exercises read the committed decisions instead.

## 6.4 The acceptance gate and the champion

### 6.4.1 Intuition: a qualifying match

A challenger takes the title only if it wins clearly. Why not "more than half"? Two equal players rarely finish a hundred games 50–50; one is ahead by luck, and if any lead were enough, a challenger no better than the holder would take the title half the time. A high bar has a price too: a slightly better challenger often fails it in a short match. A gate trades letting in impostors against keeping out real improvements, and only more games, or a bigger difference in strength, improves both. The project's first gate was 100 games at 55%; its second, from 2026-12-11, 400 games at 54%, also against older champions.

### 6.4.2 The mathematics: the gate as a statistical test

**The test.** The candidate plays the champion $n$ games and scores $k$ points. It is promoted if $k \ge k_{\min}$, the smallest score (points may be halves) with $100\,k_{\min} \ge \text{percent} \times n$. Model the games as independent, each won by the candidate with probability $p$ ([section 3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error)). Then

$$
P(\text{pass} \mid p) = P(k \ge k_{\min}) = \sum_{j = k_{\min}}^{n} \binom{n}{j} p^j (1 - p)^{n - j}.
$$

This is a one-sided test of $H_0: p = 0.5$ (the candidate is no better). Its **false-promotion rate** (its *size*, or type I error rate) is $P(\text{pass} \mid 0.5)$; its **power** at a better $p$ is $P(\text{pass} \mid p)$.

**Worked example: 100 games at 55% (`worked.py` example 6.3).** The bar is 55 of 100. Under $H_0$ the score's standard error is $\sqrt{0.25 / 100} = $ 0.050, so the bar is only 1.0 standard error above 0.5; in Elo ([section 3.2.2](03-measuring-strength.md#322-the-mathematics-the-expected-score)) a 55% score is $400 \log_{10}(0.55/0.45) = $ +34.9. Summing the 46 binomial terms:

| true win rate $p$ | $P(\text{pass})$, 100 games at 55% |
|---|---|
| 0.50 (equal) | 0.1841 |
| 0.55 | 0.5413 |
| 0.60 | 0.8689 |
| 0.65 | 0.9850 |

**An equal candidate passes 18% of the time**, and one that is truly +35 Elo better only about half the time. In the linear loop, 24 gates followed the first. Had every candidate been exactly as strong as its champion, we would expect $24 \times 0.1841 = $ 4.42 promotions; the loop promoted 5: it05, it11, it12, it20, it24. (From iteration 12 a candidate also had to score 50 of 100 against the previous champion, which an equal candidate does with probability $P(k \ge 50) = 0.5398$, more than one half because exactly 50 passes. If the two matches are independent, gates 1–11 promote an equal candidate with probability 0.1841 and the thirteen gates 12–24 with $0.1841 \times 0.5398 = 0.0994$, so the expectation is $11 \times 0.1841 + 13 \times 0.0994 = 3.32$.) The research record: "After iteration 0 the gates look like coin tosses. … In 24 gates that makes about 4 lucky champions, and there were 5." That does not prove every promotion was luck; it shows the gates are no evidence of progress.

**Worked example: 400 games at 54% (`worked.py` example 6.4).** The bar is 216 of 400. The standard error halves to 0.025, so the bar is 1.6 standard errors above 0.5, and +27.9 in Elo.

| true win rate $p$ | $P(\text{pass the champion})$, 400 games at 54% |
|---|---|
| 0.50 (equal) | 0.0605 |
| 0.55 | 0.6749 |
| 0.60 | 0.9935 |
| 0.65 | 1.0000 |

The four times larger sample cuts false promotions from 18% to 6% even with a lower bar, and the lower bar raises the power at $p = 0.55$ from 54% to 67% (at 55% of 400 games it would be 0.52). The candidate must also score 200 of 400 against each of up to two older champions, which an equal candidate does with probability 0.5199. If the three matches were independent and all equal, an impostor would pass all of them with probability $0.0605 \times 0.5199^2 = $ 0.0164. (They share the candidate and the seeds, so this is an order of magnitude only.) Figure 6.2 plots both gates' probability of passing.

![The probability of passing the gate against the candidate's true win rate, for 100 games at 55% and 400 games at 54%](figures/06-gate-power.svg)

*Figure 6.2.* The *power curve* of each gate: the probability of passing the match against the champion (the stricter gate also needs 50% against older champions) as a function of the candidate's true win rate against the champion, under the binomial model. At the dashed line (equal strength) the height is the false-promotion rate: 0.1841 for 100 games, 0.0605 for 400. Made with `python3 docs/book/tools/examples/ch06.py figures`.

**What the model leaves out.** A game cut off at 300 moves gives half a point to each side (no measured game reached it). Each seed is played twice with colours swapped ([section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)), so games are not independent. And a run plays a gate every iteration: even a 6% test, repeated 20 times on equal candidates, promotes one on average, the *multiple comparisons* problem of [section 3.7](03-measuring-strength.md#37-decision-rules-committed-before-the-results).

**The control match and the stop rule.** Progress is measured by the **control match**: after every second new champion, and at the end of each block, the champion plays a fixed panel on seeds 3001–3030, both colours, at 200 000 nodes, and its Elo is fitted together with [chapter 3's tournament](03-measuring-strength.md#333-case-study-the-tournament-of-2026-11-30) games, so every champion lands on one scale with an interval ([section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)). A control match is a **gain** if its Elo lies above the upper end of the 95% interval of the last champion that gained (the first always counts); three in a row without a gain stop the loop.

Excerpt: `learn/loop.py@84a9a61:206-219`

```python
def promoted(points: float, games: int, percent: float) -> bool:
    """L2: the candidate needs `percent` of the points, exactly that is enough."""
    return 100 * points >= percent * games


def is_gain(elo: float, controls: list[dict]) -> bool:
    """L4: above the interval of the last champion that gained."""
    ref = [c for c in controls if c["gain"] == "1"]
    return not ref or elo > float(ref[-1]["elo_high"])


def stalled(controls: list[dict]) -> bool:
    last = controls[-CONTROLS_WITHOUT_GAIN:]
    return len(last) == CONTROLS_WITHOUT_GAIN and all(c["gain"] == "0" for c in last)
```

1. **Lines 1–3.** Promotion if $100 \times \text{points} \ge \text{percent} \times \text{games}$: a multiplication, no division, so exactly 55 of 100 passes and 54.5 does not.
2. **Lines 6–9.** `ref` lists the earlier control results that were gains. With none, this one is a gain; otherwise its Elo must exceed the upper end (`elo_high`) of the last gain's interval (`ref[-1]`).
3. **Lines 12–14.** `controls[-3:]` is the last three results (`CONTROLS_WITHOUT_GAIN` is 3); the run has stalled if there are three and none was a gain.

Comparing with the *last gain*, not the last match, lets slow progress add up: three champions each 30 Elo above the one before are not gains one by one, but the third is 90 above the last gain and counts once that clears the gain's interval.

### 6.4.3 Case study: a stricter gate

**The question.** By 2026-12-11 the 100-game gate had let in weaker champions (section 6.5), and the owner asked for a stricter gate. Would 400 games at 54%, also against the two previous champions at 50%, with 2 random moves per gate game, keep weaker models out without stopping the learning?

**The method.** The experiment and its decision rule were fixed *before* any game ([section 3.7](03-measuring-strength.md#37-decision-rules-committed-before-the-results)):

- **Stage 1, a replay** on the development machine: the new gate applied in order to the 23 candidates the network's run had produced (iterations 0–22), with no self-play or training. It follows the original run faithfully only up to the first gate that decides differently, since later candidates were trained on the original champions' games; after that it only *ranks* the models.
- **Stage 2, one new run from zero** with the new gate, on the original training seeds, about 2.5 rented hours. Its first iteration had to reproduce the original's model and data byte for byte, "checked, not assumed".
- **The decision rule.** The new gate becomes the default if stage 2's best champion scores at least **+359** in its control match (the lower end of the iteration-8 champion's interval) and no later champion falls below the interval of an earlier one.

**The result.** *Stage 1* promoted it00, then it02 (225 of 400 against it00) and it04 (218 of 400 against it02); no later model reached 216 against it04.

| model | control Elo | 95% interval | under the 100-game gate | under the stricter gate |
|---|---|---|---|---|
| it04 | +413 | +354 to +490 | not promoted (51 of 100) | the replay's last champion |
| it08 | +412 | +359 to +467 | champion | not promoted (199/400) |
| it10 | +337 | +271 to +418 | champion | not promoted (212/400) |
| it16 | +298 | +257 to +350 | champion | not promoted (192/400) |

"The stricter gate keeps a model as strong as `it08`, and keeps out the two that fell back." *Stage 2* (block G1, 2.30 hours) promoted, after it00 (every run's first candidate beats the all-zero start), it03 and it05 in 12 iterations; then six candidates in a row failed against it05. Its control matches: it03 **+364** (+303 to +436), it05 +355 (+295 to +423). Both conditions of the rule held (+364 ≥ +359; +355 inside it03's interval), so the stricter gate became the default of `loop.sh init`.

**What it means.** "The rule is met narrowly. +364 against a bar of +359, with intervals of about ±65." Stage 2 shows only that the new gate does not let the curve fall, not that it learns faster; stage 1 is the stronger evidence. With "one run of each kind", a gate that differs only by luck cannot be ruled out. And "a stricter gate keeps the plateau from turning into a fall. It does not lift the plateau."

> [!WARNING]
> **Pitfall: reading the gate as a measurement.** A candidate that passes a gate has beaten one opponent in one short match. The project kept the two jobs apart: the gate only decides whose games come next ("the gate only keeps the loop moving", says the specification), and strength is read from control matches against a fixed panel, on seeds no model was trained or gated on.

## 6.5 Non-transitivity: beating the latest champion is not beating all

### 6.5.1 Intuition: rock, paper, scissors

Rock beats scissors, scissors beat paper, paper beats rock: no move is strongest, and no ranking of the three exists. Real players show milder versions: a wild attacker beats cautious players and loses to solid defenders, who lose to patient positional players. Strength is mostly one number, but partly *style*, and styles can form cycles.

Self-play is exposed to this. A model trained on its own games learns to beat *the bot that played them*; the next learns to beat *that* one. Each step can be real against the previous champion while the sequence drifts sideways, or backwards, against everyone else, forgetting what an older champion knew.

### 6.5.2 The mathematics: transitivity, and how to see its failure

The Elo and Bradley–Terry models ([sections 3.2](03-measuring-strength.md#32-elo-and-the-expected-score) and [3.3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model)) give each player one rating $R$ and predict every match from the difference, $P(A \text{ beats } B) = E(R_A - R_B)$ with chapter 3's expected score $E(D) = 1 / (1 + 10^{-D/400})$ (a function, not an expectation). Differences add up,

$$
R_A - R_C = (R_A - R_B) + (R_B - R_C),
$$

so if $A$ beats $B$ and $B$ beats $C$, the model predicts that $A$ beats $C$ by more than either. Results that contradict this fit no set of ratings: they show **non-transitivity**. Chapter 3 tests a whole table with χ² ([section 3.8](03-measuring-strength.md#38-does-one-number-fit-the-χ²-check)); here is the smallest case.

**Worked example: three gate results (`worked.py` example 6.5).** In the network's run, it16 scored 57 of 100 against it10, so $R_{16} - R_{10} = 400 \log_{10}(0.57/0.43) = $ +49.0; it18 scored 60 of 100 against it16, $R_{18} - R_{16} = $ +70.4. The model predicts $R_{18} - R_{10} = $ +119.4, an expected score of $E(119.4) = $ 0.665. In the same gate it18 also played it10 and scored 0.46. The standard error of a score near 0.46 over 100 games is $\sqrt{0.46 \times 0.54/100} = $ 0.050, so the prediction is 4.1 standard errors above the observation: it18 beats it16, it16 beats it10, it10 beats it18.

Treat that number with care: the 57 and the 60 are noisy too, and a pattern picked *because* it looks strange is more extreme than one chosen in advance. The example shows the *kind* of evidence, not a test.

**Remedies.** (1) **Measure against a fixed, diverse panel**: a drift that beats the latest champion but loses to everyone else shows as a falling control Elo. (2) **Gate against older champions too.** (3) **Train against a population** of earlier champions (a *league*), so the model cannot forget how to beat them. The project used the first two; changing self-play opponents was among the stricter gate's non-goals.

### 6.5.3 Case study: the fall of the network's run

**The question.** The network's run reached +412 with its iteration-8 champion and trained on. Did the later champions improve on it?

**The method.** The loop as before, gates of 100 games at 55%, control matches against five bots: the three of section 6.3.3, the first linear learned evaluation, and the trap-aware alpha-beta bot (`ab-trap:4`), a blind spot of the linear models (pitfall below). Block A1 ran iterations 0–9 on 2026-12-05; block A2 ran 10–22 on 2026-12-06.

**The result.** The champions after iteration 8 were it10 (57 of 100 against it08) and it16 (57 of 100 against it10). The control match of it16 gave **+298** (+257 to +350), against it08's **+412** (+359 to +467). Figure 6.3 shows the control matches of the three runs.

![Control Elo of the champions of three runs by iteration, with 95% intervals](figures/06-control-elo.svg)

*Figure 6.3.* The control Elo of each champion that had a control match, with its 95% interval, by the iteration in which it was promoted: the linear loop (5, 11, 12, 24), the network's run with the 100-game gate (1, 8, 16), and the network's run with the stricter gate (3, 5). The guard-only bot is at 0; the grey dashed lines mark the goal-access search (+237) and the trap-aware search (+139) on the same scale. The runs are shifted slightly sideways so their intervals do not overlap, and the dashed lines joining a run's points do not mean anything between them. Made with `python3 docs/book/tools/examples/ch06.py figures` from the runs' `control.csv` files.

**Worked example (`worked.py` example 6.6).** The difference is −114 Elo: under one rating per bot, it16 would score $E(-114) = $ 0.342 against it08. The intervals do not even overlap: it08's lower end, +359, is 9 Elo above it16's upper end (the record says they "barely touch"). The replay placed it10 at +337, between them: "the fall began with the first champion after `it08`."

The record's diagnosis: the same self-play cycle the linear loop had shown (it11 below it05): "beating the last champion in a 100-game gate does not mean beating an older one." From iteration 17, candidates also had to score 50 of 100 against it10; it18 then beat it16 60–40 but lost to it10 46–54 (example 6.5) and was refused. The run ended by its time budget after its twenty-third iteration (iteration 22) with it16 as champion: **training on had made the bot weaker**, and the released network is the champion of iteration 8, not the last one. The linear loop showed the same, more mildly: it11 (+266) below it05 (+282), within the noise; from iteration 12 its gates also played the previous champion, which turned it21 away (58 against it20, 45 against it12).

**What it means.** First, **self-play can go backwards**: each generation is fitted to its predecessor's games and judged against its predecessor, and nothing looks further back. A noisy gate plus a cycle replaced a good champion by a worse one, whose games then became the data. Second, **only the fixed panel showed it**: the gates recorded wins, 57 and 57. Why it16 was weaker, the project did not find out; [chapter 9](09-where-does-the-bot-lose.md#95-cause-profiles-where-a-bot-loses) studies where the released network loses, [chapter 8](08-diagnosing-a-model.md#81-label-noise-and-the-noise-ceiling) how noisy its labels were. The fix it adopted is section 6.4.3's stricter gate.

> [!WARNING]
> **Pitfall: one number hides styles.** In the final tournament of 2026-12-04 the trap-aware alpha-beta bot won 42 of 94 games against the first linear learned evaluation, where its rating predicted 28, and 45 of 94 against the linear loop's last champion, where it predicted 33. The table's χ² was 51.7 where about 21 ± 6 is expected if strength were transitive: with eight bots, 28 pairs minus 7 free ratings leave 21 degrees of freedom, and a χ² on 21 has mean 21 and standard deviation $\sqrt{2 \times 21} = 6.5$ ([section 3.8.2](03-measuring-strength.md#382-the-mathematics-residuals-and-the-χ²-statistic)). 51.7 is $(51.7 - 21)/6.5 = 4.7$ standard deviations above the mean, a p-value of about $2 \times 10^{-4}$. "Nothing in the loop would have found that: the control panel has no `ab-trap`." A panel catches only the weaknesses its members exploit.

## 6.6 Exploration through random openings

### 6.6.1 Intuition: a creature of habit

Someone who always takes the same route to work knows it perfectly and nothing else; to learn the city they must sometimes turn off, at a cost today. This is **exploration** against **exploitation**, which chapter 1 met at one node of a tree as the multi-armed bandit ([section 1.9.2](01-games-as-search.md#192-the-mathematics-bandits-ucb1-and-uct)).

A bot searching by a node budget is deterministic ([section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)). Two copies of it, from the same start, play the same game every time, so a thousand games from one start are one game a thousand times. The project's remedy is to **start every game somewhere different**: four seeded passes, then a few completely random complete moves, and only then do the bots think. The random moves give no rows; they only scatter the games.

### 6.6.2 The mathematics: the distribution of training positions

A model fitted by log-loss minimises its *average* error over the training rows, so it is accurate where the data is dense and may be badly wrong where it never looked. The training positions are those the champion's play reaches from the opening positions; with a deterministic champion and $u$ different openings there are at most $u$ different games.

Two standard ways widen the data:

- **Random actions during play** (*ε-greedy*: at each move, with a small probability $\varepsilon$, play a random move). This explores everywhere but spoils the targets: a game with a random blunder has a result that does not reflect the policy.
- **Random starts**: begin each episode in a random state, then play the policy. The targets stay clean, since every labelled position is followed only by the policy's moves, but exploration happens only at the start.

The project chose random starts (section 6.2.3, lines 23–27 of the excerpt).

**Measuring repetition.** The share of *distinct* games in a set (identical move sequences counted once) is the share that is new information; repeated games also weigh more in the fit.

**Worked example (`worked.py` example 6.7).** A window of the linear loop with 2 random moves (it09–it11) held 5 783 of 14 645 = 39.5% distinct games; one with 4 random moves (it22–it24), 12 970 of 13 856 = 93.6%. The record rounds them to 39% and 94%.

**Repetition also leaks.** The project holds out 10% of games, chosen by seed, to measure error on unseen data ([chapter 4](04-supervised-learning.md#45-training-validation-and-test-sets)). If two seeds give the same game, a copy of a training game can land in the held-out set, and the held-out error comes out too low: *leakage*. The record noted it: "some of them are copies of training games, and the held-out log-loss is a little optimistic."

### 6.6.3 Case study: the self-play games repeat

**The question.** The specification's Q6: "2 uniformly random complete moves after the seeded opening (S1). Raise to 4 if the gate games repeat." Did games repeat, and did it matter?

**The method.** The project counted distinct games per iteration and per window of three (of 5 000 seeds per iteration, degenerate and row-less games are dropped, so fewer were "played").

**The result.**

| games of | played | different |
|---|---|---|
| one iteration (0, 1, 6, 12, 18; 12 and 18 at 50 000 nodes), 2 random moves | 4 863–4 879 | 3 119–3 211 (about 65%) |
| a window of three, it09–it11 | 14 645 | 5 783 (39%) |
| a window of three, it16–it18 | 14 630 | 5 846 (40%) |
| one iteration (19, 23), 4 random moves | 4 621, 4 629 | 4 457, 4 458 (96%) |
| a window of three, it22–it24 | 13 856 | 12 970 (94%) |

Why: "The search is deterministic and the seeded openings give only about 60 different starts", and "while the champion stays the same, the next iteration plays many of the same games again". The gate games, which Q6 named, did not repeat ("the 50 openings of every gate are different"); the self-play games did. On 2026-12-04 the owner decided to continue with 4 random moves (iterations 19–24).

**What it means.** With 4 random moves a window held more than twice as many different games, and its champion, the linear loop's last, was "as strong as the earlier ones" (+272): "the missing variety was a fault of the data, but not what held the model back." The network runs used 4 random moves from the start, and the stricter gate plays 2 in its own games, which without them start from "about 60 different openings". [Chapter 11](11-openings-and-limits.md#112-games-that-do-not-vary) measures the same limit for the project's tournaments.

> [!NOTE]
> **Run it yourself.** Every run's gate decisions are committed. This prints each run's promoted candidates, in under a second:
>
> ```bash
> for r in linear mlp-a mlp-b mlp-a-gate mlp-a-strict; do
>   python3 -c "import csv,sys; g=list(csv.DictReader(open(sys.argv[1]))); p=[x['candidate'] for x in g if x['promoted']=='1']; print(sys.argv[1], len(g), 'gates,', len(p), 'promoted:', ' '.join(p))" learn/runs/$r/gates.csv
> done
> ```
>
> The first line is `learn/runs/linear/gates.csv 25 gates, 6 promoted: it00 it05 it11 it12 it20 it24`.

## 6.7 The compute budget of training

### 6.7.1 Intuition: a recipe that needs a bigger kitchen

Self-play is data-hungry: each generation needs thousands of games, each game dozens of searches, each search thousands of positions. The cost of learning is mostly the cost of *playing*: fitting a small model to a few hundred thousand rows takes seconds, the games take an hour. A self-play project must plan its computing like a budget: games per hour, games per generation, generations per question, and the price. The project had a 4-core development machine that also served the app, and a fixed budget of hours on a rented cloud machine.

### 6.7.2 The mathematics: a cost model of one generation

The time of one generation is

$$
t_{\text{gen}} = \frac{n_{\text{sp}}}{\rho} + t_{\text{fit}} + \frac{n_{\text{gate}}}{\rho_{\text{gate}}} + \frac{t_{\text{control}}}{2},
$$

with $n_{\text{sp}}$ self-play games at $\rho$ games per hour, $n_{\text{gate}}$ gate games at their own rate, and a control match at most every other generation (hence the $\tfrac12$, an upper bound). The money is $\sum_b h_b c_b$, the hours $h_b$ of each block $b$ times its price per hour $c_b$.

Games are independent, so they parallelise perfectly across processes: $n_c$ cores running one single-threaded process each (the "split" layout) play about $n_c$ times one core's games. One process with $n_c$ threads was slower, because the Haskell runtime's garbage collector "makes all threads wait for each other, which costs little on 3 cores and a lot on 16".

**Worked example (`worked.py` example 6.8).** At 10 000 nodes with zero weights, the development machine played 7 060 games per hour on 3 cores, split, and the rented 16-core machine 63 080. A generation's $n_{\text{sp}} = 5\,000$ games take $5000/7060 \times 60$ and $5000/63080 \times 60$ minutes: 42.5 min at home and 4.8 min on the rented machine, a ratio of 8.9. At \$0.48 an hour the rented machine played 131 417 games per dollar. The linear loop's 9.360 rented hours would have taken $9.360 \times 63\,080 / 7\,060$, about 84 h at home.

**Worked example: the ledger (`worked.py` example 6.9).** Every rented block has a row in `learn/runpod-hours.csv`: start, end, machine type, price per hour, hours. At the book pin it has 39 rows, 20 of them with 0 hours (attempts that found no machine in stock):

| block(s) | what | hours |
|---|---|---|
| R0 | measurement and tests of the safety switch | 0.847 |
| R1 | data for the first linear fit | 0.442 |
| R2–R5 | the linear loop | 9.360 |
| A1, A2, B1 | the network from zero (A1, A2) and started from the first linear evaluation's weights (B1) | 6.427 |
| FT | the network's final tournament | 4.184 |
| G1 | the stricter gate's run | 2.296 |
| **total** | | **23.556 h of 30** |

The total cost is `$11.21`, with 6.444 h left. Block A1, ten iterations with their gates and control matches, took 2.092 hours at \$0.48 an hour: `12.6 min, $0.10` per iteration.

### 6.7.3 Case study: measuring first, then spending

**The question.** How to spend 30 rented hours in December 2026? The specification decided to measure first and to recompute the plan from the measured speed.

**The method and the result.** *At home (2026-12-01)*, self-play ran on 3 of 4 cores, so the app's 1-second bots stayed playable (a move took 1.00 s on average both idle and under load), at 5 744 games per hour at 10 000 nodes with default settings (7 060 after enlarging the runtime's memory area and running one process per core, example 6.8). The owner chose 10 000 nodes and 5 000 games per iteration, about 55 minutes per iteration at home.

*On rented machines (block R0, 2026-12-02)* the same compiled program (one file with its libraries built in) and the same seeds ran on three rented machine types and at home, and a fingerprint of each series' results showed that every machine played the same games. In the split layout:

| machine | price per hour | games per hour | against home |
|---|---|---|---|
| development machine, 3 cores | — | 7 060 | 1× |
| 16-core CPU machine (`cpu3c-16-32`), first run | \$0.48 | 63 080 | 8.9× |
| the same type, second run | \$0.48 | 58 420 | 8.3× |
| 16-core CPU machine (`cpu5c-16-32`) | \$0.56 | 59 970 | 8.5× |
| GPU machine, 32 virtual cores | \$0.50 | 61 026 | 8.6× |

Self-play is search, which runs on the processor, so the GPU did not help. The project took the cheapest machine that was as fast and available at once. R0 used 0.847 of its planned hour, about \$0.30 (part of its tests, 0.281 of those hours, ran on a 2-core machine at \$0.06 an hour). At about 10 minutes per iteration, "the limit is no longer the hours", and the plan moved hours into a reserve.

**What stopping a machine taught.** Renting by the hour adds a risk: forgetting to stop. Tests before any real block showed that the provider's own automatic time limit was not enforced: a machine ran more than 5 minutes past it. So the project put a *dead-man switch* on the machine itself, a small program (a watchdog) that removes it when its time is up whatever the controlling computer does; with the script and its watchdog killed, the machine still "removed itself within 17 s of its limit". Every block also reserved 15 minutes of grace. And the first GPU job failed after 20 s because the runtime started a thread for each of the host's 256 CPUs; the job now sets its thread count.

**What it means.** All the rented computing cost \$11.21, because the project measured before it spent and its model was small. The larger price was time on the development machine (the stricter gate's replay about 8 h, the first final tournament 5.8 h, the network's tournament on the one-second clock about 13 h) and the wait for results. A study that needs 84 hours of a home machine per question will ask fewer questions.

> [!WARNING]
> **Pitfall: one slow move can hold up a whole machine.** In the first attempt at the linear loop (block R2), "single moves took minutes and stalled it". The first iteration of the search's deepening ignores the node budget so that a move always comes back, and late in a game checking the threats after thousands of moves cost up to 2 million nodes: "a single move took up to 137 s, at a budget of 10 000 nodes. One game could hold up a whole pod" (a rented machine). The fix stops that check once the first iteration has spent 20 budgets, at a price: "in about 3% of self-play games at 10 000 nodes a bot then missed that a move loses at once". The attempt's 1.78 hours were spent and its data not used. In a parallel run the slowest case sets the pace.

> [!NOTE]
> **How this was produced.** Speeds: `learn/measure.sh` at home and `learn/pod-block.sh` running `learn/job-r0.sh` on each rented machine (raw output under `.ai/specs/research/2026-12-learned-eval/`). The loop: `learn/pod-loop.sh` makes and sends a bundle (binary, scripts, run directory), `learn/pod-block.sh` starts the machine, and `learn/job-loop.sh` runs `learn/loop.sh` on all cores; no source code and no credentials go to the machine. The ledger is written by the block script and committed. None of this can be rerun on a laptop, and none of it needs to be: the ledger and reports are committed.

## 6.8 Temporal-difference learning (theory, not used in this project)

> [!NOTE]
> **Not used in this project.** The project trained only on final results. Temporal-difference learning is taught here because it is central to reinforcement learning and to famous game programs, and [chapter 12](12-research-method.md#127-the-paths-not-taken) counts it among the paths not taken.

### 6.8.1 Intuition: update a guess from the next guess

On Monday a forecaster gives Friday a 0.6 chance of sun; on Tuesday, with more data, 0.8. She need not wait until Friday to learn that Monday's forecast was low: she can move it towards Tuesday's at once. That is **temporal-difference (TD) learning**: use the *next position's estimated value* as the target for this one. It learns before the game ends, but its target is a guess, so it inherits the guess's errors. Learning from one's own estimates is called *bootstrapping* (not [chapter 3's statistical bootstrap](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)).

### 6.8.2 The mathematics: TD(0), the TD error, and the two-player target

Write the estimate as a table, one number $\hat v(s)$ per state. After a game, the **Monte Carlo update** moves each visited state towards its return, with step size $\eta \in (0, 1]$ ([chapter 4's learning rate](04-supervised-learning.md#43-gradient-descent-and-the-learning-rate)):

$$
\hat v(s_t) \leftarrow \hat v(s_t) + \eta \,\big[\, G_t - \hat v(s_t) \,\big].
$$

**TD(0)** replaces $G_t$ by the reward just received plus the discounted value of the next state:

$$
\hat v(s_t) \leftarrow \hat v(s_t) + \eta \, \delta_t, \qquad \delta_t = r_{t+1} + \gamma\, \hat v(s_{t+1}) - \hat v(s_t),
$$

where $\delta_t$ is the **TD error** and a terminal state's value is 0. Why is this sensible? Use $G_t = r_{t+1} + \gamma G_{t+1}$ and linearity of expectation: $v_\pi(s) = \mathbb{E}[r_{t+1} \mid s_t = s] + \gamma\, \mathbb{E}[G_{t+1} \mid s_t = s]$. In the second term, first condition on the next state (the law of total expectation, or *tower property*): $\mathbb{E}[G_{t+1} \mid s_t = s] = \mathbb{E}\big[\, \mathbb{E}[G_{t+1} \mid s_{t+1}, s_t = s] \,\big|\, s_t = s \big]$. The future depends on the past only through the current state (the *Markov property*), so the inner expectation depends only on $s_{t+1}$; and since the policy and the rules are the same at every step, it is the same function at every $t$: $\mathbb{E}[G_{t+1} \mid s_{t+1}] = v_\pi(s_{t+1})$. Together they give the **Bellman equation**

$$
v_\pi(s) = \mathbb{E}_\pi[\, r_{t+1} + \gamma\, v_\pi(s_{t+1}) \mid s_t = s \,].
$$

The TD target is a one-sample version of its right-hand side, with $\hat v$ for $v_\pi$; if $\hat v = v_\pi$, TD errors average zero.

**Worked example: a toy chain (`worked.py` example 6.10).** A one-player game always goes $A \to B \to C \to$ end and always ends in a win (reward 1 at the end, 0 before). Start with $\hat v = 0.5$ everywhere, $\eta = 0.1$, $\gamma = 1$.

- *Monte Carlo, one game:* every return is 1, so each value moves a tenth of the way: $0.5 + 0.1 \times 0.5$. After one game: A 0.550, B 0.550, C 0.550.
- *TD(0), game 1, in order:* $A$'s target is $\hat v(B) = 0.5$, error 0, no change; the same for $B$; $C$'s next state is terminal, so its target is the reward 1 and $\hat v(C) = 0.5 + 0.1 \times 0.5$. After game 1: A 0.5000, B 0.5000, C 0.5500.
- *Game 2:* $A$ unchanged; $B$'s target is 0.55, so $\hat v(B) = 0.5 + 0.1 \times 0.05$; $\hat v(C) = 0.55 + 0.1 \times 0.45$. After game 2: A 0.5000, B 0.5050, C 0.5950. After game 3: A 0.5005, B 0.5140, C 0.6355.

Under TD(0) the news of the win travels back one state per game, while Monte Carlo moves every state at once; on this chain, where every game ends the same way, Monte Carlo is faster. TD's advantage shows when results are noisy: its target depends on one random step rather than all of them to the end, so it has **lower variance** (less scatter around its average), at the price of **bias** (its average differs from $v_\pi$ when $\hat v$ is wrong), [chapter 4's bias–variance trade-off](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation) in a new place.

**The two-player target.** With values *for the side to move*, the next position belongs to the opponent, so my chance there is $1 - \hat v(s_{t+1})$, and the TD target of a non-final position is $1 - \hat v(s_{t+1})$ (the reward is 0). At the last step there is no flip: the target is the final reward alone, 1 if my move wins.

**Worked example (`worked.py` example 6.11).** My position has $\hat v(s_t) = 0.45$; after my move the opponent's has $\hat v(s_{t+1}) = 0.60$. My target is $1 - 0.60 = $ 0.40, the TD error $0.40 - 0.45 = $ −0.05, and with $\eta = 0.1$ my new value is 0.445: the negamax flip again.

**With a model, and TD(λ).** With a model $\hat v(s; \theta)$, TD updates $\theta \leftarrow \theta + \eta\, \delta_t \nabla_\theta \hat v(s_t; \theta)$, treating the target as a constant ($\nabla_\theta \hat v$ is the gradient of the model's output, which [chapter 5](05-neural-networks.md#54-backpropagation-and-the-computational-graph) computes by backpropagation). Between TD(0) and Monte Carlo lies **TD(λ)**, whose target mixes the $k$-step returns $G_t^{(k)} = r_{t+1} + \dots + \gamma^{k-1} r_{t+k} + \gamma^k \hat v(s_{t+k})$ with weights $(1 - \lambda)\lambda^{k-1}$, which add up to 1 (a geometric series). In a game that ends at step $T$, every $k$-step return with $k \ge T - t$ is the full return $G_t$ (no later estimate is left to use), so the target is $G_t^\lambda = (1 - \lambda) \sum_{k=1}^{T-t-1} \lambda^{k-1} G_t^{(k)} + \lambda^{T-t-1} G_t$. At $\lambda = 0$ only $G_t^{(1)}$ remains, the TD(0) target; at $\lambda = 1$ only $G_t$, the Monte Carlo target (this $\lambda$ is not [chapter 4's](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation) L2 strength). Tesauro's backgammon program TD-Gammon, described in Tesauro (1995), learned a network evaluation by TD(λ) from self-play. Sutton and Barto (2018), chapters 6, 7 and 12, teach it in full.

### 6.8.3 In this project: why final results, and what TD would have changed

**What the project did.** Every label is its game's final result, and the fit is a batch fit to a fixed window of rows: **batch Monte Carlo**, the $\lambda = 1$ end of the family.

**Why that fits the design** (reasons read from the design; the specification does not argue them): Monte Carlo targets are facts about real games, while with all weights zero every TD target would be 0.5 except at a game's end; the search already looks several moves ahead, which is TD's strength; and a batch log-loss fit is [chapter 4's supervised learning](04-supervised-learning.md#41-supervised-learning-data-labels-model-and-loss), with held-out games and a reproducible result.

**What TD might have changed.** The project's labels are noisy, most of all early in a game ([chapter 8](08-diagnosing-a-model.md#813-case-study-are-early-positions-decided)), and lower variance is what TD offers. A related idea, training on the search's own scores of positions, was tested cheaply first; the test suggested it would not fix the early game, and the full run was not made ([chapter 8](08-diagnosing-a-model.md#833-case-study-step-0-is-the-teacher-sharper-early)). TD proper was never run; [chapter 12](12-research-method.md#127-the-paths-not-taken) lists it among the paths not taken.

## 6.9 AlphaZero-style search with policy and value networks (theory, not used in this project)

> [!NOTE]
> **Not used in this project.** The owner ruled it out at the start (decision D1: "AlphaZero-style policy/value networks with MCTS (path B) are out of scope"). It is taught as theory because it is the best-known way to learn a game by self-play, and [chapter 12](12-research-method.md#127-the-paths-not-taken) counts it among the paths not taken.

### 6.9.1 Intuition: a network that suggests and a search that checks

A strong player does not consider every move: a glance suggests the two or three worth a look, and thinking them through sometimes overturns the first impression. AlphaGo Zero (2017) and its successor AlphaZero (2018), by Silver and colleagues, build both halves from one neural network. It reads the board and returns a **policy**, a probability for each legal move saying how promising it looks, and a **value**, the chance of winning. A Monte Carlo tree search ([section 1.9](01-games-as-search.md#19-monte-carlo-tree-search)) spends its effort mostly on moves the policy likes and, instead of playing random games to the end, asks the network's value at each new leaf. The moves the search visited most form a *better* policy than the network's first impression, and training teaches the network to predict them and the game's result. The search improves the network; the network improves the search.

### 6.9.2 The mathematics: one network, PUCT, and the training loss

**The network** maps a position to move probabilities and a value,

$$
f_\theta(s) = (\mathbf{p}, \hat v), \qquad \mathbf{p} = (P(s, a))_{a \in A(s)}, \quad \sum_a P(s, a) = 1, \quad \hat v \in [-1, 1],
$$

the value on [chapter 1's](01-games-as-search.md#12-minimax-and-negamax) $\pm 1$ scale ($\hat v = 2q - 1$ for a win probability $q$). A network that returns only $\mathbf{p}$ is a **policy network**, a model that proposes moves. The project never had one: its models only score positions, and its search tries every move. Learning a policy directly is a branch of its own (*policy-gradient* methods, Sutton and Barto, chapter 13), listed among the topics this book does not cover.

**The search: PUCT.** Each node keeps, per move $a$, a visit count $N(s, a)$, the mean value $Q(s, a)$ of the simulations through it, and the prior $P(s, a)$. A simulation walks down from the root choosing the move that maximises

$$
Q(s, a) + U(s, a), \qquad U(s, a) = c_{\text{puct}}\, P(s, a)\, \frac{\sqrt{N(s)}}{1 + N(s, a)},
$$

with $N(s) = \sum_b N(s, b)$ and a constant $c_{\text{puct}}$ (AlphaGo Zero's form; AlphaZero lets it grow slowly with $N(s)$). Like UCT's bonus ([section 1.9.2](01-games-as-search.md#192-the-mathematics-bandits-ucb1-and-uct)) the exploration term shrinks with visits, but it is scaled by the prior, so moves the network likes are explored far more. At a new leaf the network evaluates it, the leaf's children are added with their priors, and $\hat v$ is passed back up the path, flipping sign at each level as in negamax.

**Worked example: one choice (`worked.py` example 6.12).** $N(s) = 100$, $c_{\text{puct}} = 1.5$. Move $a$: $Q = 0.60$, $P = 0.20$, 40 visits. Move $b$: $Q = 0.50$, $P = 0.50$, 10 visits. With $\sqrt{100} = 10$:

- $a$: $0.60 + 1.5 \times 0.20 \times 10 / 41 = $ 0.60 + 0.073 = 0.673;
- $b$: $0.50 + 1.5 \times 0.50 \times 10 / 11 = $ 0.50 + 0.682 = 1.182.

The search visits $b$: lower mean so far, but the network likes it and it was tried four times less.

**The improved policy and the loss.** After the search, the root's visit counts define a policy $\boldsymbol{\pi}$, $\pi(a) \propto N(s, a)^{1/T}$ with a *temperature* $T$ ($T = 1$ samples moves in proportion to visits, which explores; $T \to 0$ takes the most visited). Self-play records $\boldsymbol{\pi}$ for each position and, at the end, the result $z \in \{-1, +1\}$ (and 0 for a draw in chess) for that position's side to move ($z$ here is a result, not a logit; $T$ here is a temperature, not the last step). The network minimises

$$
\ell(\theta) = (z - \hat v)^2 \;-\; \boldsymbol{\pi}^\top \ln \mathbf{p} \;+\; c_2\,\lVert \theta \rVert^2 .
$$

The first term is a **Monte Carlo value target**, the project's kind; the second, a cross-entropy (the log-loss of [chapter 4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) for more than two outcomes), teaches the network to suggest what the search preferred; the third, with a small constant $c_2$, is L2 regularisation, a penalty on large weights ([chapter 4](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)). AlphaZero's value learning is the project's slice; what it adds is the policy and a search that uses it. AlphaZero trained one network continually, with no gate; AlphaGo Zero still promoted a new network only after it won a match against the current best, a gate like section 6.4's.

### 6.9.3 In this project: path B, and why it was not taken

**The reasons on record.** The specification's Q2 asked "Hand-designed features or the raw board?" and answered (a *convolutional network* is one built for grid-like inputs such as images): "The model learns how much each feature is worth, but it cannot discover a concept that no feature carries. The raw board (about 400 edges) needs a convolutional network and much more data, which is path B." A policy output is also awkward here: a position has from 8 to more than 100 000 distinct complete moves ([section 0.3.2](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)), so a network cannot output one probability per move from a fixed list. The project's alpha-beta search was strong and fast, while its earlier Monte Carlo bot, with random playouts and no network, had been weak ([section 1.9.3](01-games-as-search.md#193-case-study-the-monte-carlo-bot-and-the-running-example)): path A changed one function of a good search, path B would have replaced it. And the budget was 30 rented hours on processors, for a network of about 1 400 parameters ([chapter 5](05-neural-networks.md#523-case-study-the-shape-of-the-projects-network)).

**What it means.** Path A answered its question: a learned value inside alpha-beta, trained by Monte Carlo self-play from zero, became the project's strongest bot. Whether path B would have gone further is unknown. [Chapter 12](12-research-method.md#127-the-paths-not-taken) returns to it, with TD targets, training against older champions, and features learned from the raw board ([chapter 7](07-representations.md#72-designed-features-against-raw-input)).

## Key takeaways

- With a reward only at the end, the **value** of a position is the probability that the side to move wins, *given how both sides play*; a learned evaluation approximates it.
- The project used one slice of reinforcement learning: **Monte Carlo value targets** from **self-play**, in a **generation loop** with an **acceptance gate**. No discounting, TD learning, policy networks or network-guided tree search.
- The log-loss is minimised by the true probability, so a fit to Monte Carlo targets aims at the playing policy's value. The targets are unbiased but noisy, and rows of one game share one result.
- From zero weights the linear loop reached the best hand-written bot's level in about six generations and stopped; the network went about 110 Elo above the best linear model.
- A gate is a **statistical test**: 100 games at 55% promote an equal candidate 18% of the time, 400 games at 54% only 6%, with more power. Gates decide who plays next; **control matches on a fixed panel** measure progress.
- Self-play strength is **not transitive**: the network's run fell from +412 to +298 as it trained on, visible only on the fixed panel. Gating against older champions stopped the fall but did not lift the plateau.
- A deterministic bot needs **exploration**: random opening moves made the training windows 94% distinct instead of 39%, without making the linear model stronger.
- **Measure before you spend**: the project measured speeds first, kept a ledger, and used 23.556 rented hours, about eleven dollars, in all.

## Exercises

### Check yourself

**Exercise 6.1.** Why is each row labelled with the result *for the side to move*, not for the first player?

<details><summary>Answer</summary>

Because the model scores a position from the side to move's view, as every evaluation in a negamax search does ([chapter 1](01-games-as-search.md#12-minimax-and-negamax)). With that label one model serves both colours, and the labels of one game alternate 1, 0, 1, 0, … (example 6.1).

</details>

**Exercise 6.2.** A candidate passes the 100-game gate at 55%. What does that show, and what not?

<details><summary>Answer</summary>

That it scored at least 55 of 100 in one match. Not that it is stronger: an equal candidate passes 18% of the time (example 6.3), and one truly +35 Elo better only about half the time. Nor anything about older champions or other bots (section 6.5).

</details>

**Exercise 6.3.** The fit inside the loop is supervised learning. In what sense is the whole loop reinforcement learning?

<details><summary>Answer</summary>

The labels are consequences (game results) of the learner's own play, not a teacher's answers, and each new champion changes which positions are played and labelled next. A value function and a policy (the search using it) improve each other through the learner's own experience; the fit is a supervised sub-step.

</details>

**Exercise 6.4.** Why do the random opening moves not spoil the labels?

<details><summary>Answer</summary>

No row is recorded during them (lines 23–27 of the excerpt in section 6.2.3). From the first labelled position on, both sides play the champion's policy, so every label is that policy's result. The random moves only choose where games start.

</details>

**Exercise 6.5.** Why were control matches needed, if every champion had already won a gate?

<details><summary>Answer</summary>

A gate compares a candidate with one opponent in a short, noisy match. With 18% false promotions and non-transitive strength, a run can drift backwards while every gate is "won". Control matches against a fixed panel, on seeds never used for training or gates, put every champion on one scale, and showed it16 (+298) below it08 (+412).

</details>

**Exercise 6.6.** Under TD(0), what is the target of the last position of a game that the side to move wins with its move?

<details><summary>Answer</summary>

The final reward, 1: the next state is terminal, with value 0, so the target is $1 + 0$. At the last step TD(0) and Monte Carlo agree.

</details>

### Pen and paper

**Exercise 6.7.** (a) Approximate the false-promotion rate of the 100-game gate at 55% with the normal distribution and a continuity correction (treat "at least 55" as "more than 54.5"). (b) Do the same for 400 games at 54%. (c) How many games would put a 54% bar 2 standard errors above 0.5 under $H_0$? Compare (a) and (b) with examples 6.3 and 6.4.

**Exercise 6.8.** Continue the toy chain of example 6.10 for game 4 under TD(0), and give the Monte Carlo values after two games. After how many games does $\hat v(A)$ first change under TD(0), and why?

**Exercise 6.9.** In the linear loop, it20 scored 59 of 100 against it12 in gate 20; in gate 21, it21 scored 58 of 100 against it20 and 45 of 100 against it12. (a) Predict it21's expected score against it12 from the first two results with the Elo model. (b) How many standard errors is 0.45 below the prediction? (c) Give two reasons why this is weaker evidence of non-transitivity than the number suggests.

**Exercise 6.10.** Block A2 (13 iterations, 10–22) took 2.149 hours at \$0.48 an hour. (a) What did it cost, and how many minutes did an iteration take? (b) With 6.444 hours left in the ledger and 15 minutes of grace per block, how many iterations at A2's pace fit in one block of 2.5 hours (grace included)? (c) Why, by this chapter's record, would they probably not have produced a stronger champion?

### With the code

**Exercise 6.11.** Run the tests of the loop's decision rules (Python 3 and numpy; no Haskell build needed):

```bash
cd learn && python3 -m unittest test_loop -k gate -k stop -k cycle
```

(`-k` selects the tests whose names contain the word.) How many tests run, and how long do they take? Then read `test_the_gate_passes_at_55_and_not_at_54` in `learn/test_loop.py` and explain its four assertions with the rule of `promoted` (section 6.4.2). Why is `loop.promoted(11, 20, 55)` true?

**Exercise 6.12.** The replay of section 6.4.3 (stage 1) is `learn/runs/mlp-a-strict/`; its `gates.csv` has one row per gate, with columns `iteration`, `candidate`, `champion`, `points` (against the champion, of `games`), `older`, `older_points` and `promoted`. List the points each candidate from it05 to it22 scored against the replay's champion it04, and find the best. Under the binomial model, what is the probability that the best of 18 equal candidates scores at least that much? (Compute $P(k \ge k^\ast)$ for one candidate at $p = 0.5$, then $1 - (1 - P)^{18}$, assuming independence.)

**Exercise 6.13.** Recompute example 6.9 from `learn/runpod-hours.csv` (columns `block`, `start`, `end`, `pod_type`, `usd_per_h`, `hours`; blocks such as `R0-switch-1` belong to R0) with a short Python script: total hours, total cost, hours per block group, rows with 0 hours. Then compute the cost of block FT and its share of the total.

## Sources

| Claim | Source |
|---|---|
| Q1, D1, D2, the 30-hour budget | `.ai/specs/2026-12-01-learned-eval-bot.md:11-36`, `.ai/specs/2026-12-01-learned-eval-bot.md:155-159` |
| Q2 and Q6 | `.ai/specs/2026-12-01-learned-eval-bot.md:160-164` |
| Model, features, rows, seeds, zero start, training, gate, control, stop rule, risks | `.ai/specs/2026-12-01-learned-eval-bot.md:40-90`, `.ai/specs/2026-12-01-learned-eval-bot.md:182-183` |
| Rented machine: switch, ledger, plan | `.ai/specs/2026-12-01-learned-eval-bot.md:108-135` |
| The stricter gate's design, rule (+359), non-goals | `.ai/specs/2026-12-01-learned-eval-bot.md:363-406` |
| `selfPlayTrace` and its rows | `src/PaperSoccer/SelfPlay.hs:8-15`, `src/PaperSoccer/SelfPlay.hs:215-244` |
| The loop's excerpts and constants | `learn/loop.py:711-743`, `learn/loop.py:206-219`, `learn/loop.py:122-127` |
| 172 094 rows, 4 625 games | `learn/runs/mlp-a/log.csv:2` |
| Game length, rows, seal shares, 0.54 MB | `.ai/specs/research/2026-12-learned-eval/README.md:45-46`, `.ai/specs/research/2026-12-learned-eval/README.md:68-72` |
| The first linear fit, its table, +314 | `.ai/specs/research/2026-12-learned-eval/README.md:204-252` |
| The linear loop and its control table; +237, +139; the one-shot fit not measurably different | `.ai/specs/research/2026-12-learned-eval/README.md:259-280`, `.ai/specs/research/2026-12-learned-eval/README.md:330-335`, `learn/runs/linear/control.csv`, `learn/runs/linear/config.json` |
| The linear loop's gates and quotes | `.ai/specs/research/2026-12-learned-eval/README.md:282-294`, `learn/runs/linear/gates.csv` |
| Repeated self-play games | `.ai/specs/research/2026-12-learned-eval/README.md:296-309` |
| The stall: 137 s, 20 budgets, 3%, 1.78 h | `.ai/specs/research/2026-12-learned-eval/README.md:311-328` |
| The tournament of 2026-12-04, the blind spot, χ², the answer to Q1 | `.ai/specs/research/2026-12-learned-eval/README.md:350-354`, `.ai/specs/research/2026-12-learned-eval/README.md:380-381`, `.ai/specs/research/2026-12-learned-eval/README.md:398-408`, `.ai/specs/research/2026-12-learned-eval/README.md:437-441` |
| The network's run: A1, A2, the fall | `.ai/specs/research/2026-12-learned-eval/README.md:497-521`, `.ai/specs/research/2026-12-learned-eval/README.md:548-562`, `learn/runs/mlp-a/gates.csv`, `learn/runs/mlp-a/control.csv` |
| The network's final tournament (about 110, +106, +403), level 5, 13 h | `.ai/specs/research/2026-12-learned-eval/README.md:564-566`, `.ai/specs/research/2026-12-learned-eval/README.md:585-596`, `.ai/specs/research/2026-12-learned-eval/README.md:615-641` |
| The stricter gate's results | `.ai/specs/research/2026-12-learned-eval/README.md:644-711`, `learn/runs/mlp-a-strict/gates.csv`, `learn/runs/mlp-a-gate/gates.csv`, `learn/runs/mlp-a-gate/control.csv` |
| Home measurement, 5 744 games/h, 1.00 s, G2 | `.ai/specs/research/2026-12-learned-eval/README.md:25-47`, `.ai/specs/research/2026-12-learned-eval/README.md:81-112` |
| Block R0, speeds, prices, stopping a machine | `.ai/specs/research/2026-12-learned-eval/README.md:114-200` |
| The ledger | `learn/runpod-hours.csv` |
| Every worked example's result | derived: `worked.py` examples 6.1–6.12 (`docs/book/tools/examples/ch06.py`) |
| 5.8 h; a fit in seconds | `.ai/specs/research/2026-12-learned-eval/README.md:354`, `.ai/specs/research/2026-12-learned-eval/README.md:489` |
| The loop on a rented machine | `learn/job-loop.sh:1-19`, `learn/loop.sh:1-8` |
| The network has about 1 400 parameters | `README.md:95` |
| Over 100 000 moves | `docs/engine.md:90` |
| The second gate: $P(k \ge 50) = 0.5398$, 0.0994, 3.32; χ² on 21: 6.5, 4.7, $2 \times 10^{-4}$ | derived: binomial sum for $n = 100$, $p = 0.5$; $\sqrt{42}$, $(51.7 - 21)/\sqrt{42}$, $P(\chi^2_{21} \ge 51.7) = 0.00021$ (numerical integration) |
| 8 moves on the empty board | derived: chapter 0, [section 0.3.2](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics) |
