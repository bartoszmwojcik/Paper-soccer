# Appendix C. Notation

The symbols the book uses, with the chapter that defines each. A symbol in these tables means the same thing in every chapter, except the few in [the list of symbols with two meanings](#symbols-with-two-meanings), whose meaning is fixed by the chapter or by the form in which they appear. Vectors are bold lower case ($\mathbf{x}$), matrices bold upper case ($\mathbf{W}$), scalars plain ($x$). Logarithms are natural ($\ln$) unless the base is written ($\log_{10}$, $\log_2$).

**Expectation and probability.** $\mathbb{E}[X]$ is the expected value of a random quantity $X$ (also $\mathbb{E}_D[\cdot]$, the expectation over random training sets $D$, in [section 4.6](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)); $\mathrm{Var}(X)$ its variance; $P(\cdot)$ a probability. The plain letter $E$ is not an expectation: $E(D)$ is the Elo expected score of [chapter 3](03-measuring-strength.md#32-elo-and-the-expected-score), a function of an Elo difference $D$.

**The letter $y$.** From chapter 4 on, $y$ is the **label** of a training example (1 if the side to move went on to win). In a formula about the board, $y$ is the **row of a grid point**, and then it always stands beside its $x$, as in $(x, y)$, or carries a subscript, as in $y_b$ (the ball's row) or $\rho(y)$. The two never meet in one formula. Chapter 2 writes the result of a game $r_i$, not $y_i$, for this reason.

**Local symbols.** A few letters are used only inside one derivation, example or exercise, and are introduced where they are used: the bound variable of a sum or a maximum ($i$, $j$, $k$ as indices), a dummy argument of a function defined to be differentiated ($g(x)$ in section 3.6.2), a value named in one proof ($x$ and $u$ in the alpha-beta proof of section 1.3.2), a count used in one argument only (the $n$ positions of the collision bound in section 1.6.2, the beam width $k$ of exercise 1.1, the number $r^\ast$ of replies to the best move in exercise 1.4), the moves $m_1, m_2, \dots$ or children $A$, $B$, $C$ of a small hand-drawn tree (exercises 1.3 and 1.6), the players $A$, $B$, $C$ of a small example, and the vertices $s$, $t$, $a$, $b$, $c$, $d$ of the small graph of Figure 2.2, with the vertex $e$ that exercise 2.3 adds ($s$ there is the source, not a position). Later chapters add: the curvature $c$, $c_j$ of a one-dimensional loss, the fold index $k$ and the recalibration factor $a$ of exercise 4.5 (the new logit is $a z$) ([chapter 4](04-supervised-learning.md)); the output weights $o_1, o_2$ and bias $c$ of the tiny network of [section 5.4.2](05-neural-networks.md#54-backpropagation-and-the-computational-graph); the block quantities $n_{\text{sp}}$, $\rho$, $n_c$, $h_b$, $c_b$ of [section 6.7](06-self-play.md#67-the-compute-budget-of-training) and the total loss $\ell$ of the AlphaZero sketch in section 6.9.2, and the bar $c$ of a gate on the score scale in exercise 6.2 (not the curvature $c$ of chapter 4); the predicted probability $q$ of the floor derivation in [section 7.1](07-representations.md#71-what-a-representation-is), the number $t$ of complete moves in section 7.6.2 and the function $h$ of the refinement argument, and the averaged weights $\bar w_i$ of exercise 7.5; the deviation $h$ of a true value from one half, $v = 0.5 + h$, in exercise 8.4; the share $\omega$ and factor $\mu$ of Amdahl's law in [section 10.3](10-speed-is-strength.md#103-profiling-where-does-the-time-go) and the two estimates $X$, $Y$ of section 10.6.2, the times $T_1, \dots, T_4$ after each speed-up step in exercise 10.2 and the correlation $r$ of exercise 10.3; the half-width $h$ of an interval and the move number $k$ in [chapter 11](11-openings-and-limits.md), with the residuals $e_a$, $e_b$ of a start and its mirror in exercise 11.1; the per-test level $\alpha'$ that keeps several tests at a joint level in exercise 12.1. They mean nothing outside the place that defines them.

## C.1 Games and search

| Symbol | Meaning | Defined in |
|---|---|---|
| $s$ | a position (the state of a game: drawn segments, the ball, the side to move) | chapter 0 |
| $\mathcal{S}$ | the set of positions | chapter 7 |
| $a$ | a complete move (all the passes of one turn); the bold $\mathbf{a}$ is a network's input vector (C.3) | chapter 0 |
| $A(s)$ | the set of distinct legal complete moves in position $s$ | chapter 0 |
| $s \cdot a$ | the position after move $a$ is played in $s$ | chapter 0 |
| $\mathcal{E}$ | the set of drawn segments of a position; $\lvert\mathcal{E}\rvert$ their number | chapter 0 |
| $(x, y)$ | a grid point: $x$ across the board (0 to the width), $y$ from the top goal line (0) to the bottom one (the length); $(x_b, y_b)$ is the ball's point | chapter 0 |
| $\mathrm{length}$, $\mathrm{width}$ | the board's length (10) and width (8) | chapter 2 |
| $\mathrm{mir}(s)$, $\mathrm{rot}(s)$ | the left–right mirror image of $s$; the board turned by 180° with the side to move swapped | chapter 7 |
| $P$, $\bar{P}$ | a player, and the other player | chapters 1, 2 |
| $b$ | the branching factor: the number of moves in a position, or its average | chapter 1 |
| $d$ | the search depth, in complete moves (plies) | chapter 1 |
| $t$ | a step count: the ply of a position, counted from the root of a search (chapter 1); the round of an iterative fit, as in $\pi^t$ (chapter 3); the step of an episode (chapter 6) or of an optimiser (chapter 5) | chapters 1, 3, 5, 6 |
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
| $N$ | the visits of the parent node in Monte Carlo tree search, $\sum_i n_i$ (for chapter 5's $N$, see [the list below](#symbols-with-two-meanings)) | chapter 1 |
| $c$ | the exploration constant of UCT (the project uses 0.7) | chapter 1 |

## C.2 Evaluation and representation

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
| $\phi$ | the number of fresh points in the ball's region (a draft proposal of chapter 2); in chapter 7, a value of a representation, $\phi = \Phi(s)$ | chapters 2, 7 |
| $K$ | the scale of the logistic of a score, $p = 1/(1 + 10^{-f/K})$ | chapter 2 |
| $r_i$ | the result for the side to move in position $i$ (1 won, 0 lost); chapter 4 calls it the label $y$ | chapter 2 |
| $Q(\mathbf{w})$ | the mean squared error of the logistic predictions over a data set | chapter 2 |
| $\Phi$, $\Psi$ | representations: functions from positions to model inputs ($\Psi$ finer than $\Phi$ when $\Phi$ can be computed from $\Psi$) | chapter 7 |
| $\omega(\phi)$ | the true share of wins among positions with representation value $\phi$ | chapter 7 |
| $L^\ast(\Phi)$ | the lowest expected log-loss any model on $\Phi$ can reach (the floor of the representation) | chapter 7 |
| $c_0(u)$, $e_s(u)$, $v_s(u)$ | the directions allowed at point $u$ on the empty board; the drawn segments ending at $u$; the node-matrix value $c_0(u) - e_s(u)$ | chapter 7 |
| $\bar z(s)$ | the logit averaged over $s$ and its mirror image | chapter 7 |
| $\mu_g(s)$ | the distance in moves from the ball to goal $g$ (the code's `m`) | chapter 7 |
| $N_{\text{free}}(s)$ | the free field points: no drawn segment touches them and they are not on a side | chapter 7 |
| $r_g = \mu_g / \delta_g$, $q_g = \mu_g / N_{\text{free}}$ | the two relative distances | chapter 7 |
| $\mathrm{LL}(X)$ | the mean held-out log-loss per row of model $X$ | chapter 7 |
| $\Delta$ (in chapters 7, 8) | the margin of the offline comparisons, a third of the calibration gap, 0.00283 of log-loss (the research notes call it $\delta$) | chapter 7 |

## C.3 Learning

| Symbol | Meaning | Defined in |
|---|---|---|
| $m$ | the size of a data set (the positions of a fit) or of a mini-batch | chapters 2, 4 |
| $z$ | a logit: $z = \mathbf{w}^\top \mathbf{x} + w_0$, a score on the scale $(-\infty, \infty)$ | chapter 4 |
| $\sigma(z)$ | the logistic (sigmoid) function, $1 / (1 + e^{-z})$ (chapter 3 meets it first, in the Elo curve); always written with its argument | chapter 4 |
| $`y \in \{0, 1\}`$ | the label: 1 if the side to move went on to win the game (see the paragraph on the letter $y$ above) | chapter 4 |
| $p = \hat{P}(y = 1 \mid \mathbf{x})$ | the model's predicted probability that the side to move wins ($p_i$ for position $i$) | chapters 2, 4 |
| $\tilde{\mathbf{x}}$ | the feature vector with a leading 1 for the bias | chapter 4 |
| $L$ | a loss: the average of a per-example loss $\ell$ over a data set | chapter 4 |
| $\theta$ | the parameters of a model, as one vector; $\hat\theta$ an estimate of them from data (chapter 3 uses $\theta$ for any quantity being estimated, such as a rating) | chapters 3, 4 |
| $\nabla_\theta L$ | the gradient of $L$ with respect to $\theta$ | chapter 4 |
| $H$ | the Hessian (matrix of second derivatives) of a loss | chapter 4 |
| $\eta$ | the learning rate (step size) of gradient descent (also the step size of TD learning, chapter 6) | chapter 4 |
| $\lambda$ | the strength of L2 regularisation ($\lambda'$: the weight decay of an optimiser, $10^{-4}$ for the network, chapter 5) | chapters 4, 5 |
| $\mu_j$, $\sigma_j$; $x'_j$ | a feature's mean and standard deviation over the training rows; the standardised feature $(x_j - \mu_j)/\sigma_j$ | chapter 4 |
| $\tilde{\mathbf{w}}$ | the standardised linear weights (the trainer's `v`) | chapter 5 |
| $b_s$, $\mathbf{w}_s$ | the bias and weights of seal state $s$ (one weight set per seal state; see [the list below](#symbols-with-two-meanings)) | chapter 4 |
| $R(\theta)$ | the risk: the expected loss on new examples | chapter 4 |
| $\mathrm{TPR}$, $\mathrm{FPR}$ | true and false positive rates (the ROC curve) | chapter 4 |
| $\sigma_\varepsilon^2$, $\varepsilon$ | the noise variance of the bias–variance decomposition, and the noise | chapter 4 |
| $\hat y$ | the output of a perceptron (0 or 1) | chapter 5 |
| $\mathbf{a}$ | the input vector of a network's first layer (for the project: 15 features and the one-hot seal state, 19 numbers) | chapter 5 |
| $\mathbf{W}^{(l)}$, $\mathbf{b}^{(l)}$ | the weight matrix and bias vector of layer $l$ of a network | chapter 5 |
| $\mathbf{h}^{(l)}$, $h_j$ | the activations of layer $l$; of hidden unit $j$ | chapter 5 |
| $n_h$ | the number of units of a hidden layer (64 in the released network) | chapter 5 |
| $u_j$ | the pre-activation of hidden unit $j$ (its weighted sum before the activation) | chapter 5 |
| $g(u)$ | an activation function | chapter 5 |
| $\mathrm{ReLU}(u)$ | $\max(0, u)$ | chapter 5 |
| $\mathrm{net}(\mathbf{a})$, $\mathrm{net}(\mathbf{x}, s)$ | the network's output (a correction to the logit) | chapter 5 |
| $z_{\text{lin}}$ | the linear part of the released model's logit, $b_s + \mathbf{w}_s^\top \mathbf{x}$ | chapter 5 |
| $\delta_q$ | the error signal $\partial L / \partial q$ of a quantity $q$ in backpropagation | chapter 5 |
| $\mathbf{1}[\cdot]$ | the indicator: 1 if the condition holds, 0 otherwise | chapter 5 |
| $\mathbf{g}$ | a gradient estimated from a mini-batch | chapter 5 |
| $m_t$, $v_t$, $\hat m_t$, $\hat v_t$ | Adam's running means of the gradient and of its square, and their bias-corrected forms | chapter 5 |
| $\beta_1$, $\beta_2$, $\epsilon$ | Adam's constants (0.9, 0.999, $10^{-8}$) | chapter 5 |
| $L_{\text{held}}(e)$ | the held-out loss after epoch $e$ | chapter 5 |
| $\pi$, $\pi(a \mid s)$ | a policy; the probability it chooses $a$ in $s$ | chapter 6 |
| $r_t$ | the reward received at step $t$ | chapter 6 |
| $G_t$ | the return from step $t$: the (discounted) sum of the rewards still to come; in a game, the final result for the side to move | chapter 6 |
| $\gamma$ | a discount factor (theory only; the project does not discount) | chapter 6 |
| $v_\pi(s)$ | the value of $s$ under policy $\pi$: the expected return; in a game, the probability that the side to move wins (contrast $V(s) = \pm 1$ under perfect play, C.1) | chapter 6 |
| $\hat v(s; \theta)$ | a learned estimate of the value | chapter 6 |
| $\delta_t$ | the TD error, $r_{t+1} + \gamma \hat v(s_{t+1}) - \hat v(s_t)$ | chapter 6 |
| $k_{\min}$ | the points a candidate needs to pass a gate | chapter 6 |
| $\mathbf{p}$, $P(s, a)$, $N(s, a)$, $Q(s, a)$, $U(s, a)$, $c_{\text{puct}}$ | AlphaZero (theory): the network's move probabilities, a move's prior, visit count, mean value and exploration bonus, the PUCT constant | chapter 6 |
| $c_2$ | the L2 constant of AlphaZero's loss (theory) | chapter 6 |
| $\tau$ | Kendall's rank correlation | [chapter 8](08-diagnosing-a-model.md#82-rank-correlation-kendalls-tau) |
| $v(s)$ (as a label's mean) | the true probability that the side to move wins at $s$ under the policy that plays ($v_\pi(s)$ of chapter 6) | chapter 8 |
| $\sigma_v$ | the spread: the standard deviation of the true values $v(s)$ over a set of positions | chapter 8 |
| $\bar y$, $\bar y_j$ | a win rate over $n$ playouts (of a position, of child $j$) | chapter 8 |
| $H(v)$ | the binary entropy $-v \ln v - (1-v)\ln(1-v)$, the noise floor of the log-loss at true value $v$ (always with its argument; $H$ alone is the Hessian) | chapter 8 |
| $\mathrm{KL}(v \Vert q)$ | the Kullback–Leibler divergence of a prediction $q$ from a true value $v$ (Bernoulli) | chapter 8 |
| $\tau_a$, $\tau_b$ | Kendall's tau without and with the tie correction | chapter 8 |
| $n_{\mathrm{c}}$, $n_{\mathrm{d}}$ | the numbers of concordant and discordant pairs | chapter 8 |
| $n_{\mathrm{p}}$, $n_x$, $n_y$ | all pairs, the pairs tied in $x$, the pairs tied in $y$ (tau-b) | chapter 8 |
| $\bar\tau(x)$, $\bar\tau^\ast$ | a scorer's mean tau-b against one half of the playouts; the split-half noise ceiling | chapter 8 |
| $r$ (in chapter 8) | the Pearson correlation | chapter 8 |
| $p_T(s)$, $u(s)$ | the teacher's probability and score of $s$ | chapter 8 |
| $\varepsilon$ | the probability that a playout move is random ($\epsilon$, in Adam, is a small constant) | chapter 8 |
| $\omega$ (in chapter 8), $\omega^\ast$ | the weight of the extra (auxiliary) losses; the weight chosen by validation | chapter 8 |
| $J$ (in chapter 8) | the number of extra losses | chapter 8 |
| $\mathbf{o}$, $\mathbf{U}$, $\mathbf{c}$ | the extra outputs of the auxiliary head, its weights and biases | chapter 8 |
| $n_{\text{class}}$, $\hat q_c$ | the number of classes of a target; the softmax probability of class $c$ | chapter 8 |
| $\mathbf{g}_v$, $\mathbf{g}_x$ | the gradients of the value loss and of the extra losses with respect to the shared weights | chapter 8 |
| $D_{\text{more}}$, $D_{\text{aux}}$ | a paired difference of test log-loss per row: the more-data fit against the base fit; the extra-target fit against model A (chapter 7 writes $D_X$) | chapter 8 |

## C.4 Measurement

| Symbol | Meaning | Defined in |
|---|---|---|
| $n$ | the number of games in a match; in the bootstrap, the number of units (games or clusters) resampled | chapter 3 |
| $k$, $k_1$, $k_2$ | the number of games won (a draw does not occur in paper soccer); the wins of players 1 and 2 | chapter 3 |
| $p$ | a win probability, or a score (a win rate) converted to Elo | chapter 3 |
| $\hat{p} = k / n$ | the measured win rate (score) | chapter 3 |
| $\mathrm{SE}$ | a standard error | chapter 3 |
| $R_i$, $R_A$ | the Elo rating of player $i$ (or $A$), relative to the anchor | chapter 3 |
| $D = R_A - R_B$ | an Elo difference between players $A$ and $B$ ($\hat D$: a measured one) | chapter 3 |
| $E(D)$ | the expected score of $A$ against $B$ when $D = R_A - R_B$, $1 / (1 + 10^{-D/400})$ (above 0.5 exactly when $A$ is the stronger; not an expectation $\mathbb{E}$) | chapter 3 |
| $\pi_i$ | the Bradley–Terry strength of player $i$, $\pi_i = e^{\beta_i}$ | chapter 3 |
| $\beta_i$ | the Bradley–Terry log-strength of player $i$: $P(i \text{ beats } j) = \sigma(\beta_i - \beta_j)$ | chapter 3 |
| $w_{ij}$, $n_{ij}$ | the wins of $i$ over $j$, and the games between them (for $W_i$ see C.1) | chapter 3 |
| $e_{ij}$ | the model's expected score of $i$ against $j$ | chapter 3 |
| $\mathcal{L}(\pi)$, $\ln \mathcal{L}(\pi)$ | the likelihood of the observed results as a function of the strengths, and its logarithm | chapter 3 |
| $\mathcal{M}(\pi \mid \pi^t)$ | the function that minorizes $\ln \mathcal{L}$ at the current strengths (the MM algorithm) | chapter 3 |
| $z_{ij}$, $\chi^2$ | the standardised residual of a pair, and the sum of their squares | chapter 3 |
| $n_{\text{bots}}$, $n_{\text{seeds}}$ | the number of bots and of seeds of a round robin | chapter 3 |
| $X_i$ | a bot's result (0 or 1) in game $i$ ($X_1$, $X_2$: in the two games of one opening, chapter 3) | chapters 3, 11 |
| $F$, $\hat{F}$ | the distribution the data came from, and the empirical distribution of the data | chapter 3 |
| $B$ | the number of bootstrap resamples | chapter 3 |
| $`\hat\theta^*`$, $`\hat\theta^*_j`$ | a statistic computed on a bootstrap resample (the $j$-th) | chapter 3 |
| $[\theta_-, \theta_+]$ | the ends of a confidence interval | chapter 3 |
| $\alpha$ (in testing) | the chance that one test passes by luck (its false-positive rate) | chapter 3 |
| $M$ | the number of tests run | chapter 3 |
| $R(I)$, $I^\star$ | the Elo rating of a bot using implementation $I$ of an idea; the ideal implementation | chapter 11 |
| $\mathrm{play}(s_0, u)$ | a game as a function of its start $s_0$ and its random draws $u$ | chapter 11 |
| $N_s$ | the number of equally likely starts | chapter 11 |
| $\mathcal{K}$ | an opening book: a set of stored positions | chapter 11 |
| $\mathrm{gap}(k)$ | the gap between a bot's chances in its lost games and in all games, after $k$ complete moves | chapter 11 |
| $n_{\text{cl}}$, $m_j$, $\tilde m$ | the number of clusters, the games in cluster $j$, and $\sum_j m_j^2 / n$ | chapter 11 |
| $Y_j$ | the deep side's wins in cluster $j$ | chapter 11 |
| $\sigma^2$ | the variance of one game's result, $p(1-p)$ | chapter 11 |
| $\sigma_1$ | the Elo standard deviation of one game at an even score, 347.4 | chapter 11 |
| $\rho$ (in chapter 11) | the intra-cluster correlation of two games of one cluster | chapter 11 |
| $\mathrm{DEFF}$ | the design effect, $1 + \rho(\tilde m - 1)$ | chapter 11 |
| $n_{\text{eff}}$ | the effective sample size, $n/\mathrm{DEFF}$ ($n^2/\sum_j m_j^2$ when clusters are copies: Kish's effective number) | chapter 11 |
| $\Phi(\cdot)$ | the standard normal distribution function (always with an argument) | chapter 11 |
| $\Delta$ (in chapter 11) | a true Elo gain | chapter 11 |
| $\mathrm{pow}(\Delta)$ | the power of a match's rule at a true gain $\Delta$ | chapter 11 |
| $\Delta_{80}$, $n_{80}(\Delta)$ | the gain found with probability 0.8; the games needed for it | chapter 11 |
| $\delta_{\text{eq}}$ | an equivalence margin | chapter 11 |

## C.5 Speed

| Symbol | Meaning | Defined in |
|---|---|---|
| $q$ (in chapter 10) | a speed-up: the ratio of two node rates (new over old) on the same benchmark | chapter 10 |
| $\Delta_2$ | the Elo gained per doubling of the node budget (the project measured about 119 at 250 000 nodes) | chapter 10 |
| $R(\mathcal{B})$ | the Elo rating of a bot searching $\mathcal{B}$ nodes per move, against a fixed anchor | chapter 10 |
| $\mathcal{T}$, $\mathcal{T}_i$ | a running time; the search time of benchmark position $i$ | chapter 10 |
| $b_i$, $u_i$, $u'_i$ | in a benchmark: the nodes spent on position $i$; the cumulative node count; the count at the end of its last finished iteration | chapter 10 |
| $n_{\text{pos}}$ | the number of benchmark positions (300) | chapter 10 |
| $\nu_{\text{total}}$, $\nu_{\text{median}}$ | the total node rate of a benchmark (all nodes over all time) and the median of the per-position rates | chapter 10 |
| $\mathcal{A}$, $\mathcal{N}$ | the bytes a program allocates, and the size of the garbage collector's allocation area (nursery) | chapter 10 |
| $\zeta$ | a z-score: a difference divided by its standard error ($z$ is the logit) | chapter 10 |
| $a_i$, $v_i$, $d_i$ | in the identity tuple: the move, score and depth found for benchmark position $i$ | chapter 10 |

## C.6 Causal questions

| Symbol | Meaning | Defined in |
|---|---|---|
| $T$, $Y$ (in chapter 9) | a treatment (0 or 1) and an outcome (1 if our bot wins) | chapter 9 |
| $Y(1)$, $Y(0)$ | the potential outcomes of a unit with and without the treatment | chapter 9 |
| $\mathrm{ACE}$ | the average causal effect, $\mathbb{E}[Y(1)] - \mathbb{E}[Y(0)]$ | chapter 9 |
| $\mathrm{do}(T = t)$ | an intervention: $T$ set from outside | chapter 9 |
| $A$, $B$, $\mu_{ab}$, $I$ | the two factors of a 2 × 2 design (section 9.2 only), the expected score in cell $(a, b)$, and the interaction | chapter 9 |
| $J$ (in chapter 9) | the jitter: each move's node budget within $\pm J$ of the nominal | chapter 9 |
| $\mu(s)$ | the win chance of position $s$ for the bot under study, under jittered play of both sides | chapter 9 |
| $k$ (in chapter 9) | the number of complete moves before a replay starts | chapter 9 |
| $\bar\mu(k)$, $p_0$ | the cause profile (the mean win chance of the lost games' positions after $k$ moves) and the baseline (the bot's overall score) | chapter 9 |
| $\text{gap}(k)$ | $p_0 - \bar\mu(k)$; in expectation $\mathrm{Var}(\mu_k)/(1 - p_0)$ | chapter 9 |
| $n_L$, $G$ (in chapter 9), $\mathcal{G}_L$ | the number of lost games of a profile; the replays per point; the set of lost games | chapter 9 |
| $D_K$, $\rho$ (in chapter 9) | the Elo gain of a better evaluation at the same node budget; its cost ratio per node | chapter 9 |
| $t_c$ | a clock, in seconds per move | chapter 9 |
| $`\mathbb{1}\{\mathcal{A}\}`$ | the indicator of an event: 1 if it happens, 0 if not | chapter 9 |
| $\Delta_2$, $\Delta_4$ | the Elo gain of 2× and 4× the node budget (chapter 10 uses $\Delta_2$ as the Elo per doubling) | chapters 9, 10 |

## C.7 Research method (chapter 12 only)

These symbols are local to chapter 12; elsewhere the letters keep the meanings above.

| Symbol | Meaning | Defined in |
|---|---|---|
| $T(X)$ | the statistic a rule reads from the data $X$ | chapter 12 |
| $d$, $\mathcal{A}$ | a decision rule and the set of actions | chapter 12 |
| $h$ | a cryptographic hash function (SHA-256) | chapter 12 |
| $b$, $a$ (in section 12.3.2) | the bar $1.96\sigma$ a result must pass, and $(b - \Delta)/\sigma$ | chapter 12 |
| $\mu(C)$ | the expected score under conditions $C$ | chapter 12 |
| $p_i$, $G_i$, $c_i$ | an idea's chance of working, its gain, its cost | chapter 12 |
| $p$, $k$, $s$ (in section 12.8.2) | a check's chance of catching an error, the number of checks, the share of errors in a common blind spot | chapter 12 |

## Symbols with two meanings

A few letters are standard in two fields the book joins, and renaming either would make the reader's other textbooks harder to use. Each keeps one meaning per chapter, and the form in which it appears tells them apart.

| Symbol | Meaning 1 | Meaning 2 |
|---|---|---|
| $s$ | a position (chapters 0–11) | a seal state, in the piecewise model of section 4.8 and the network's formula in chapter 5: $b_s$, $\mathbf{w}_s$, $\mathrm{net}(\mathbf{x}, s)$ |
| $\sigma$ | $\sigma(z)$, the sigmoid, always with its argument (chapters 3–7) | $\sigma$, $\sigma^2$, $\sigma_j$: a standard deviation or variance (chapters 4, 5, 11) |
| $\pi$ | $\pi_i$, a Bradley–Terry strength, always with a player's index (chapter 3) | $\pi$, $\pi(a \mid s)$, a policy (chapter 6) |
| $\lambda$ | the L2 strength (chapters 4–6) | the $\lambda$ of TD($\lambda$), only inside that name (chapter 6) |
| $N$ | the visits of a parent node (chapter 1; $N(s, a)$ in chapter 6) | the number of training rows (chapter 5, the code's `n`; chapter 5 keeps $n$ for games and $m$ for a mini-batch) |
| $T$ | the phase threshold (chapter 2) | the last step of an episode, and in section 6.9 the temperature of a visit-count policy (chapter 6); a treatment (chapter 9) |
| $z$ | a logit (chapter 4 on); $z_{ij}$ a residual (chapter 3) | the game result $\pm 1$ in the AlphaZero sketch (section 6.9) |
| $\Phi$ | a representation (chapter 7) | $\Phi(\cdot)$, the standard normal distribution function (chapter 11) |
| $\Delta$ | the margin of the offline comparisons of chapters 7 and 8, a log-loss difference | a true Elo gain (chapter 11; $\Delta_2$ in chapter 10) |
| $\mu$ | $\mu_j$, the mean of feature $j$ (chapters 4, 5) | $\mu_g(s)$, the distance in moves to goal $g$ (chapter 7); $\mu(s)$, $\bar\mu(k)$, a win chance and the cause profile (chapter 9) |
| $k$ | the number of games won (chapter 3) | the searched move, the bot's move number in its game (chapter 8); the moves before a replay starts (chapter 9) |
| $J$ | the number of extra losses (chapter 8) | the jitter of a node budget (chapter 9) |
| $G$ | the bottleneck score (chapter 2); $G_t$, the return (chapter 6) | the replays per point of a cause profile (chapter 9) |
| $\omega$ | $\omega(\phi)$, a true share of wins (chapter 7); the weight of the extra losses (chapter 8) | the share of the time a part takes, in Amdahl's law (chapter 10) |
| $r$ | $r_i$, a game's result (chapter 2); $r_t$, a reward (chapter 6); $r_g$, a relative distance (chapter 7) | the Pearson correlation, without an index (chapter 8) |
| $D$ | $D = R_A - R_B$, an Elo difference (chapters 3, 9, 10); $D_K$, the Elo gain of better knowledge (chapter 9) | $D_X$, $D_{\text{more}}$, $D_{\text{aux}}$, a paired difference of log-loss (chapters 7, 8) |
| $B$ | the bootstrap resamples (chapter 3) | a factor of a 2 × 2 design (section 9.2) and the control opponent's points (section 9.6.3) |
| $\delta$ | $\delta_g(s)$, the pass distance (chapter 2) | $\delta_q$, an error signal (chapter 5); $\delta_t$, the TD error (chapter 6); $\delta_{\text{eq}}$, an equivalence margin (chapter 11): always with its subscript |
| $\rho$ | $\rho(y)$, rows from one's own goal line (chapter 2) | the intra-cluster correlation (chapter 11); the cost ratio per node of better knowledge (chapter 9) |
| $q$ | $q_g$, a relative distance (chapter 7) | a speed-up (chapter 10) |
| $R$ | $R_i$, $R(\mathcal{B})$, $R(I)$: an Elo rating (chapters 3, 10, 11) | $R(\theta)$, the risk of a model (chapter 4) |
| $g$ | a goal (chapter 2; $\mu_g$, $\delta_g$, $\kappa_g$) | $g(u)$, an activation function (chapter 5), and any model $g$ in the argument of section 7.1 |
| $c$ | the UCT constant (chapter 1) | $c_0(u)$ (chapter 7), $c_{\text{puct}}$, $c_2$ (chapter 6): always with a subscript |
