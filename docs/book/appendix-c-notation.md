# Appendix C. Notation

The symbols the book uses, with the chapter that defines each. A symbol in these tables means the same thing in every chapter. Vectors are bold lower case ($\mathbf{x}$), matrices bold upper case ($\mathbf{W}$), scalars plain ($x$). Logarithms are natural ($\ln$) unless the base is written ($\log_{10}$).

**Local symbols.** A few letters are used only inside one derivation, example or exercise, and are introduced where they are used: the bound variable of a sum or a maximum ($i$, $j$, $k$ as indices), a dummy argument of a function defined to be differentiated ($g(x)$ in section 3.6.2), a value named in one proof ($x$ and $u$ in the alpha-beta proof of section 1.3.2), a count used in one argument only (the $n$ positions of the collision bound in section 1.6.2, the first $k$ moves of exercise 1.13), the moves $m_1, m_2, \dots$ or children $A$, $B$, $C$ of a small hand-drawn tree, the players $A$, $B$, $C$ of a small example, and the vertices $s$, $t$, $a$, $b$, $c$, $d$ of the small graph of Figure 2.2 ($s$ there is the source, not a position). They mean nothing outside the place that defines them.

## C.1 Games and search

| Symbol | Meaning | Defined in |
|---|---|---|
| $s$ | a position (the state of a game: drawn segments, the ball, the side to move) | chapter 0 |
| $a$ | a complete move (all the passes of one turn) | chapter 0 |
| $A(s)$ | the set of distinct legal complete moves in position $s$ | chapter 0 |
| $s \cdot a$ | the position after move $a$ is played in $s$ | chapter 0 |
| $\mathcal{E}$ | the set of drawn segments of a position; $\lvert\mathcal{E}\rvert$ their number | chapter 0 |
| $(x, y)$ | a grid point: $x$ across the board (0 to the width), $y$ from the top goal line (0) to the bottom one (the length); $(x_b, y_b)$ is the ball's point | chapter 0 |
| $\mathrm{length}$, $\mathrm{width}$ | the board's length (10) and width (8) | chapter 2 |
| $P$, $\bar{P}$ | a player, and the other player | chapters 1, 2 |
| $b$ | the branching factor: the number of moves in a position, or its average | chapter 1 |
| $d$ | the search depth, in complete moves (plies) | chapter 1 |
| $t$ | a step count: the ply of a position, counted from the root of a search (chapter 1); the round of an iterative fit, as in $\pi^t$ (chapter 3) | chapters 1, 3 |
| $V(s)$ | the true value of $s$ for the side to move: +1 a win, −1 a loss with best play | chapter 1 |
| $V_d(s)$ | the depth-limited negamax value of $s$: depth $d$, the static evaluation at the leaves | chapter 1 |
| $v(s)$, $v$ | the minimax value of $s$ from the root player's view; $v$ alone, a value at the root | chapter 1 |
| $\mathrm{winScore}$ | 1 000 000; a win at ply $t$ scores $\mathrm{winScore} - t$, a loss $t - \mathrm{winScore}$ | chapter 1 |
| $\alpha$, $\beta$ (in search) | the lower and upper bounds of the alpha-beta window | chapter 1 |
| $h(s)$ | the Zobrist hash (64-bit key) of $s$ | chapter 1 |
| $Z_{\text{ball}}$, $Z_{\text{seg}}$, $Z_{\text{side}}$ | the random Zobrist keys of a ball point, a segment and the second player to move | chapter 1 |
| $\oplus$ | exclusive or (XOR), bit by bit | chapter 1 |
| $\nu$ | a node rate: nodes per second | chapter 1 |
| $\mathcal{B}$ | a node budget | chapter 1 |
| $W_i$ | the wins of $i$: of child $i$ in Monte Carlo tree search (chapter 1); of player $i$ over all its games, $\sum_j w_{ij}$ (chapter 3) | chapters 1, 3 |
| $n_i$ | the visits of child $i$ in Monte Carlo tree search | chapter 1 |
| $N$ | the visits of the parent node in Monte Carlo tree search, $\sum_i n_i$ | chapter 1 |
| $c$ | the exploration constant of UCT (the project uses 0.7) | chapter 1 |

## C.2 Evaluation

| Symbol | Meaning | Defined in |
|---|---|---|
| $f(s)$ | a static evaluation: a score for $s$ from the side to move's view, computed without search (chapter 1 names it in one sentence) | chapter 2 |
| $f_P(s)$ | the score of $s$ from player $P$'s view | chapter 2 |
| $\mathbf{x}(s) \in \mathbb{R}^{n_f}$, $x_j(s)$ | the feature vector of position $s$ with $n_f$ features, and its $j$-th feature ($\mathbf{x}_i$: the features of the $i$-th position of a data set) | chapter 2 |
| $\mathbf{w}$, $w_j$, $w_0$ | the weights of a linear evaluation or model, the $j$-th weight, and the bias (chapter 2 uses the tempo feature, always 1, as the bias) | chapter 2 |
| $\rho(y)$ | the number of rows from the side to move's own goal line to row $y$ | chapter 2 |
| $\mathcal{R}$ | the set of points on which the side to move's next move could end | chapter 2 |
| $A_{\text{safe}}(s)$ | the moves of $s$ that do not concede a goal (the no-concede guard) | chapter 2 |
| $T$ | the phase threshold of the phase-aware evaluation, in drawn segments | chapter 2 |
| $\Gamma(s)$, $\mathcal{V}$, $\mathcal{O}(s)$ | the goal-access graph of $s$, its nodes (the field and goal points) and its edges (the open segments) | chapter 2 |
| $g$ | a goal (top or bottom) | chapter 2 |
| $\delta_g(s)$ | the pass distance from the ball to goal $g$ ($\infty$ when the goal is sealed) | chapter 2 |
| $\kappa_g(s)$, $\kappa$ | the number of edge-disjoint paths from the ball to goal $g$ (the code's `k`) | chapter 2 |
| $S$, $G$ | the sealed-goal and bottleneck scores of the goal-access evaluation (20 000 and 2 000) | chapter 2 |
| $\phi$ | the number of fresh points in the ball's region (a draft proposal) | chapter 2 |
| $K$ | the scale of the logistic of a score, $p = 1/(1 + 10^{-f/K})$ | chapter 2 |
| $r_i$ | the result for the side to move in position $i$ (1 won, 0 lost); chapter 4 calls it the label $y$ | chapter 2 |
| $Q(\mathbf{w})$ | the mean squared error of the logistic predictions over a data set | chapter 2 |

## C.3 Learning

| Symbol | Meaning | Defined in |
|---|---|---|
| $m$ | the size of a data set (the positions of a fit) or of a mini-batch | chapters 2, 4 |
| $z$ | a logit: $z = \mathbf{w}^\top \mathbf{x} + w_0$, a score on the scale $(-\infty, \infty)$ | chapter 4 |
| $\sigma(z)$ | the logistic (sigmoid) function, $1 / (1 + e^{-z})$ (chapter 3 meets it first, in the Elo curve) | chapter 4 |
| $y \in \{0, 1\}$ | the label: 1 if the side to move went on to win the game (in a formula about the board, $y$ is instead the row of a point, always beside its $x$ or with a subscript such as $y_b$) | chapter 4 |
| $p = \hat{P}(y = 1 \mid \mathbf{x})$ | the model's predicted probability that the side to move wins ($p_i$ for position $i$) | chapters 2, 4 |
| $L$ | a loss: the average of a per-example loss $\ell$ over a data set | chapter 4 |
| $\theta$ | the parameters of a model, as one vector; $\hat\theta$ an estimate of them from data (chapter 3 uses $\theta$ for any quantity being estimated, such as a rating) | chapters 3, 4 |
| $\nabla_\theta L$ | the gradient of $L$ with respect to $\theta$ | chapter 4 |
| $\eta$ | the learning rate (step size) of gradient descent | chapter 4 |
| $\lambda$ | the strength of L2 regularisation | chapter 4 |
| $\mathbf{W}^{(l)}$, $\mathbf{b}^{(l)}$ | the weight matrix and bias vector of layer $l$ of a network | chapter 5 |
| $\mathbf{h}^{(l)}$ | the activations of layer $l$ | chapter 5 |
| $\mathrm{ReLU}(z)$ | $\max(0, z)$ | chapter 5 |
| $\gamma$ | a discount factor (theory only; the project does not discount) | chapter 6 |
| $\tau$ | Kendall's rank correlation | chapter 8 |

## C.4 Measurement

| Symbol | Meaning | Defined in |
|---|---|---|
| $n$ | the number of games in a match; in the bootstrap, the number of units (games or clusters) resampled | chapter 3 |
| $k$, $k_1$, $k_2$ | the number of games won (a draw does not occur in paper soccer); the wins of players 1 and 2 | chapter 3 |
| $p$ | a win probability, or a score (a win rate) converted to Elo | chapter 3 |
| $\hat{p} = k / n$ | the measured win rate (score) | chapter 3 |
| $\mathrm{SE}$ | a standard error | chapter 3 |
| $R_i$, $R_A$ | the Elo rating of player $i$ (or $A$), relative to the anchor | chapter 3 |
| $D = R_A - R_B$ | an Elo difference between players $A$ and $B$ | chapter 3 |
| $E(D)$ | the expected score of the stronger side, $1 / (1 + 10^{-D/400})$ | chapter 3 |
| $\pi_i$ | the Bradley–Terry strength of player $i$, $\pi_i = e^{\beta_i}$ | chapter 3 |
| $\beta_i$ | the Bradley–Terry log-strength of player $i$: $P(i \text{ beats } j) = \sigma(\beta_i - \beta_j)$ | chapter 3 |
| $w_{ij}$, $n_{ij}$ | the wins of $i$ over $j$, and the games between them (for $W_i$ see C.1) | chapter 3 |
| $e_{ij}$ | the model's expected score of $i$ against $j$ | chapter 3 |
| $\mathcal{L}(\pi)$, $\ln \mathcal{L}(\pi)$ | the likelihood of the observed results as a function of the strengths, and its logarithm | chapter 3 |
| $\mathcal{M}(\pi \mid \pi^t)$ | the function that minorizes $\ln \mathcal{L}$ at the current strengths (the MM algorithm) | chapter 3 |
| $z_{ij}$, $\chi^2$ | the standardised residual of a pair, and the sum of their squares | chapter 3 |
| $n_{\text{bots}}$, $n_{\text{seeds}}$ | the number of bots and of seeds of a round robin | chapter 3 |
| $X_1$, $X_2$ | a bot's results (0 or 1) in the two games of one opening | chapter 3 |
| $F$, $\hat{F}$ | the distribution the data came from, and the empirical distribution of the data | chapter 3 |
| $B$ | the number of bootstrap resamples | chapter 3 |
| $\hat\theta^*$, $\hat\theta^*_j$ | a statistic computed on a bootstrap resample (the $j$-th) | chapter 3 |
| $[\theta_-, \theta_+]$ | the ends of a confidence interval | chapter 3 |
| $\alpha$ (in testing) | the chance that one test passes by luck (its false-positive rate) | chapter 3 |
| $M$ | the number of tests run | chapter 3 |
