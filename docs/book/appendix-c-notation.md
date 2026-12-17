# Appendix C. Notation

The symbols the book uses, with the chapter that defines each. A symbol means the same thing in every chapter. Vectors are bold lower case ($\mathbf{x}$), matrices bold upper case ($\mathbf{W}$), scalars plain ($x$). Logarithms are natural ($\ln$) unless the base is written ($\log_{10}$).

## C.1 Games and search

| Symbol | Meaning | Defined in |
|---|---|---|
| $s$ | a position (the state of a game: drawn segments, the ball, the side to move) | chapter 0 |
| $a$ | a complete move (all the passes of one turn) | chapter 0 |
| $A(s)$ | the set of distinct legal complete moves in position $s$ | chapter 0 |
| $s \cdot a$ | the position after move $a$ is played in $s$ | chapter 0 |
| $\mathcal{E}$ | the set of drawn segments of a position | chapter 0 |
| $c$, $r$ | (chapter 0 only) free continuations at each bounce point, and the length of a chain | chapter 0 |
| $b$ | the branching factor: the number of moves in a position, or its average | chapter 1 |
| $d$ | the search depth, in complete moves | chapter 1 |
| $V(s)$ | the true value of $s$ for the side to move: +1 a win, −1 a loss with best play | chapter 1 |
| $f(s)$ | a static evaluation: a score for $s$ from the side to move's view, computed without search | chapter 2 |
| $\alpha$, $\beta$ (in search) | the lower and upper bounds of the alpha-beta window | chapter 1 |

## C.2 Learning

| Symbol | Meaning | Defined in |
|---|---|---|
| $\mathbf{x} \in \mathbb{R}^{n_f}$ | the feature vector of a position, $n_f$ features ($n$ alone is a number of games) | chapter 2 |
| $\mathbf{w}$, $w_0$ | the weights and the bias of a linear model | chapter 2 |
| $z$ | a logit: $z = \mathbf{w}^\top \mathbf{x} + w_0$, a score on the scale $(-\infty, \infty)$ | chapter 4 |
| $\sigma(z)$ | the logistic (sigmoid) function, $1 / (1 + e^{-z})$ | chapter 4 |
| $y \in \{0, 1\}$ | the label: 1 if the side to move went on to win the game | chapter 4 |
| $p = \hat{P}(y = 1 \mid \mathbf{x})$ | the model's predicted probability that the side to move wins | chapter 4 |
| $L$ | a loss: the average of a per-example loss $\ell$ over a data set | chapter 4 |
| $\theta$ | all the parameters of a model, as one vector | chapter 4 |
| $\nabla_\theta L$ | the gradient of $L$ with respect to $\theta$ | chapter 4 |
| $\eta$ | the learning rate (step size) of gradient descent | chapter 4 |
| $\lambda$ | the strength of L2 regularisation | chapter 4 |
| $m$ | the size of a data set or a mini-batch | chapter 4 |
| $\mathbf{W}^{(l)}$, $\mathbf{b}^{(l)}$ | the weight matrix and bias vector of layer $l$ of a network | chapter 5 |
| $\mathbf{h}^{(l)}$ | the activations of layer $l$ | chapter 5 |
| $\mathrm{ReLU}(z)$ | $\max(0, z)$ | chapter 5 |
| $\gamma$ | a discount factor (theory only; the project does not discount) | chapter 6 |
| $\tau$ | Kendall's rank correlation | chapter 8 |

## C.3 Measurement

| Symbol | Meaning | Defined in |
|---|---|---|
| $n$ | the number of games in a match | chapter 3 |
| $k$ | the number of games won (a draw does not occur in paper soccer) | chapter 3 |
| $\hat{p} = k / n$ | the measured win rate (score) | chapter 3 |
| $\mathrm{SE}$ | a standard error | chapter 3 |
| $D = R_A - R_B$ | an Elo difference between players $A$ and $B$ | chapter 3 |
| $E(D)$ | the expected score of the stronger side, $1 / (1 + 10^{-D/400})$ | chapter 3 |
| $\beta_i$ | the Bradley–Terry log-strength of player $i$: $P(i \text{ beats } j) = \sigma(\beta_i - \beta_j)$ | chapter 3 |
| $B$ | the number of bootstrap resamples | chapter 3 |
