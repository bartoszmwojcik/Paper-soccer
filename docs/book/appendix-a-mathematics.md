# Appendix A. Mathematics refresher

The book assumes a first course in calculus, linear algebra and probability ([chapter 0](00-preface-and-the-game.md#013-who-you-are)). This appendix restates, briefly, the part of those courses that the chapters use, so that you can check a half-remembered rule without leaving the book. It is a reminder, not a course: each item has a short statement, one example (with the project's numbers where one fits), and the sections that use it. Where a chapter teaches a topic in full (maximum likelihood, the bootstrap, gradient descent), this appendix only points there.

The notation is that of [Appendix C](appendix-c-notation.md): vectors bold lower case ($\mathbf{x}$), matrices bold upper case ($\mathbf{W}$), scalars plain; $\ln$ is the natural logarithm. The expectation of a random variable $X$ is written $\mathbb{E}[X]$. Two chapters write it with a plain letter: [section 3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error) writes $E[k]$ and chapter 6 ([section 6.1.2](06-self-play.md#612-the-mathematics-agent-environment-reward-return-and-value), [section 6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise)) writes $`E_\pi[\,\cdot\,]`$; they mean the same expectation. Do not confuse it with chapter 3's $E(D)$ (round brackets, argument an Elo difference $D$), which is the **Elo expected score** $1/(1 + 10^{-D/400})$ of [section 3.2.2](03-measuring-strength.md#322-the-mathematics-the-expected-score), a function, not an expectation operator.

Every number in this appendix is computed from the formula beside it; the [last section](#a13-sources) says how.

## A.1 Logarithms and exponentials

**Statement.** For $`b > 0`$, $b \ne 1$, $\log_b x$ is the number $y$ with $b^y = x$ (for $`x > 0`$). Three bases appear: $\ln = \log_e$ ($e \approx 2.71828$), $\log_{10}$ (Elo) and $\log_2$ (doublings). The rules:

$$
\log_b (xy) = \log_b x + \log_b y, \qquad \log_b \frac{x}{y} = \log_b x - \log_b y, \qquad \log_b x^a = a \log_b x, \qquad \log_b x = \frac{\ln x}{\ln b}.
$$

The exponential $e^x$ (also written $\exp x$) is the inverse of $\ln$: $e^{\ln x} = x$, $e^{a+b} = e^a e^b$, and $10^x = e^{x \ln 10}$. A logarithm turns products into sums (a likelihood, a product over games, becomes a sum of log-terms) and turns "times $q$" into "plus $\log q$" (each doubling of a budget adds 1 to $\log_2$ of it).

**Example.** The Elo difference that gives a score $s$ is $D = 400 \log_{10} \frac{s}{1-s}$. For $s = 0.54$: $0.54/0.46 = 1.1739$, $\log_{10} 1.1739 = 0.06964$, so $D = 27.85$, the +27.9 Elo for a 54% score of [section 3.2.2](03-measuring-strength.md#322-the-mathematics-the-expected-score). Changing the base: $\log_{10} 1.1739 = \ln 1.1739 / \ln 10 = 0.16034 / 2.302585 = 0.06964$. The same curve in base $e$: $1/(1 + 10^{-D/400}) = 1/(1 + e^{-D \ln 10 / 400})$, which is the sigmoid $\sigma(z) = 1/(1 + e^{-z})$ at $z = D \ln 10 / 400$.

**Exponential growth and the geometric series.** A tree with $b$ children per node has $b^d$ nodes at depth $d$, and $`\sum_{k=1}^{d} b^k = b\,(b^d - 1)/(b - 1)`$. Take logarithms to see the growth as a straight line: $\log_{10} b^d = d \log_{10} b$.

**Used in:** the tree's size, [1.1.2](01-games-as-search.md#112-the-mathematics-trees-branching-factor-depth), [1.4.2](01-games-as-search.md#142-the-mathematics-the-cost-of-deepening-null-windows-and-reductions) (the geometric series); UCB1's $\ln N$, [1.9.2](01-games-as-search.md#192-the-mathematics-bandits-ucb1-and-uct); Elo and the logistic curve, [3.2.2](03-measuring-strength.md#322-the-mathematics-the-expected-score); the log-likelihood, [3.3.2](03-measuring-strength.md#332-the-mathematics-the-likelihood-and-its-maximum), [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient); Elo per doubling ($\log_2$), [10.1.2](10-speed-is-strength.md#1012-the-mathematics-elo-per-doubling).

## A.2 Derivatives and the chain rule

**Statement.** The derivative $f'(x) = \frac{df}{dx}$ is the slope of $f$ at $x$: $f'(x) = \lim_{h \to 0} (f(x+h) - f(x))/h$. The rules the book uses:

| Function | Derivative |
|---|---|
| $x^a$ | $a x^{a-1}$ |
| $e^x$ | $e^x$ |
| $\ln x$ | $1/x$ |
| $\log_{10} x$ | $1/(x \ln 10)$ |
| $\max(0, x)$ (ReLU) | 0 for $`x < 0`$, 1 for $`x > 0`$ (undefined at 0; code picks 0 or 1) |
| $f(x) + g(x)$ | $f'(x) + g'(x)$ |
| $`f(x)\,g(x)`$ | $`f'(x)\,g(x) + f(x)\,g'(x)`$ |

The **chain rule**: if $y = f(u)$ and $u = g(x)$, then

```math
\frac{dy}{dx} = \frac{dy}{du} \cdot \frac{du}{dx} = f'(g(x))\, g'(x).
```

If $f'(x) = 0$ and $`f''(x) > 0`$, then $f$ has a *local* minimum at $x$ (the second derivative $f''$, the derivative of $f'$, measures the curvature). The test is sufficient, not necessary: $x^4$ has its minimum at 0 although $f''(0) = 0$. A local minimum is the global one when $f$ is convex ([A.7](#a7-eigenvalues-of-a-symmetric-matrix)).

**Example.** The sigmoid $\sigma(z) = (1 + e^{-z})^{-1}$ is $u^{-1}$ with $u = 1 + e^{-z}$. The chain rule gives $`\sigma'(z) = -u^{-2} \cdot (-e^{-z}) = \frac{e^{-z}}{(1 + e^{-z})^2} = \frac{1}{1 + e^{-z}} \cdot \frac{e^{-z}}{1 + e^{-z}} = \sigma(z)\,(1 - \sigma(z))`$, since $1 - \sigma(z) = \frac{(1 + e^{-z}) - 1}{1 + e^{-z}} = \frac{e^{-z}}{1 + e^{-z}}$. It is $\tfrac14$ at $z = 0$. A second example from chapter 3: the Elo difference as a function of the score, $`g(x) = 400 \log_{10}\frac{x}{1-x} = 400\,(\log_{10} x - \log_{10}(1-x))`$, has a derivative found term by term. By the table, $\frac{d}{dx}\log_{10} x = \frac{1}{x \ln 10}$; for $\log_{10}(1-x)$ take $u = 1 - x$, $du/dx = -1$, so the chain rule gives $\frac{d}{dx}\log_{10}(1 - x) = \frac{-1}{(1 - x)\ln 10}$. Subtracting it turns its minus into a plus, and $\frac{1}{x} + \frac{1}{1-x} = \frac{(1-x) + x}{x(1-x)} = \frac{1}{x(1-x)}$, so $`g'(x) = \frac{400}{\ln 10}\left(\frac{1}{x} + \frac{1}{1-x}\right) = \frac{400}{\ln 10 \; x(1-x)}`$; at $x = 0.5$ this is $400 / (2.302585 \cdot 0.25) = 694.9$ Elo per unit of score.

**Used in:** the derivative of the sigmoid and the log-loss, [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient); the curvature of a quadratic and the step size, [4.3.2](04-supervised-learning.md#432-the-mathematics-the-update-rule-and-its-step-size); the slope of the Elo curve, [3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise); the minimum of the expected log-loss, [6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise); backpropagation, which is the chain rule applied along a graph, [5.4.2](05-neural-networks.md#542-the-mathematics-the-chain-rule-on-a-graph).

## A.3 Partial derivatives and gradients

**Statement.** For a function of several variables, $L(\theta_1, \dots, \theta_n)$, the **partial derivative** $\partial L / \partial \theta_j$ is the derivative with respect to $\theta_j$ with every other variable held fixed. The **gradient** collects them in a vector,

$$
\nabla_\theta L = \left(\frac{\partial L}{\partial \theta_1}, \dots, \frac{\partial L}{\partial \theta_n}\right),
$$

which points in the direction in which $L$ rises fastest; $-\nabla_\theta L$ points downhill. At a minimum of a smooth function every partial derivative is zero. The **chain rule** in several variables: if $L$ depends on $\theta_j$ only through $z$, then $\partial L / \partial \theta_j = (dL/dz)(\partial z / \partial \theta_j)$; if it depends on $\theta_j$ through several intermediate values, add one such product per path (this sum over paths is backpropagation). The matrix of second partial derivatives, $H_{jk} = \partial^2 L / \partial \theta_j \partial \theta_k$, is the **Hessian**; it plays the role of $f''$ (section [A.7](#a7-eigenvalues-of-a-symmetric-matrix) says how its curvature is read).

**Example.** The two-position fit of section 4.3.2 has the mean log-loss $L(b, w) = \frac1m \sum_i \ell_i$ of the model $z = b + wx$, over $m$ positions with labels $`y_i \in \{0, 1\}`$. Here $p_i = \sigma(z_i)$ and the log-loss of position $i$ is $\ell_i = -\bigl[y_i \ln p_i + (1 - y_i)\ln(1 - p_i)\bigr]$. By A.2, $\frac{d\ell}{dp} = -\frac{y}{p} + \frac{1-y}{1-p} = \frac{p - y}{p(1-p)}$ and $\frac{dp}{dz} = p(1-p)$ (the sigmoid example), so the chain rule gives $\partial \ell_i / \partial z_i = p_i - y_i$; with $\partial z_i / \partial b = 1$ and $\partial z_i / \partial w = x_i$, $\frac{\partial L}{\partial b} = \frac1m \sum_i (p_i - y_i)$ and $`\frac{\partial L}{\partial w} = \frac1m \sum_i (p_i - y_i)\,x_i`$. With $m = 2$, at $b = w = 0$, $p_1 = p_2 = 0.5$, $(x_1, y_1) = (5, 0)$ and $(x_2, y_2) = (10, 1)$:

$$
\frac{\partial L}{\partial b} = \tfrac12\big(0.5 + (-0.5)\big) = 0, \qquad \frac{\partial L}{\partial w} = \tfrac12\big(0.5 \cdot 5 + (-0.5) \cdot 10\big) = -1.25,
$$

so $\nabla L = (0, -1.25)$: raising $w$ lowers the loss, and moving $b$ alone does not change it to first order.

**Used in:** the Bradley–Terry likelihood's maximum, [3.3.2](03-measuring-strength.md#332-the-mathematics-the-likelihood-and-its-maximum); the gradient and Hessian of logistic regression, [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient); gradient descent, [4.3.2](04-supervised-learning.md#432-the-mathematics-the-update-rule-and-its-step-size); the L2 penalty's gradient, [4.6.2](04-supervised-learning.md#462-the-mathematics-a-decomposition-and-a-penalty); backpropagation, [5.4.2](05-neural-networks.md#542-the-mathematics-the-chain-rule-on-a-graph); the coordinate descent of chapter 2, which changes one weight at a time, [2.6.2](02-evaluation-by-hand.md#262-the-mathematics-a-logistic-of-the-score-squared-error-coordinate-descent).

## A.4 Taylor's approximation

**Statement.** Near a point $a$, a smooth function is close to its tangent line (the **first-order** Taylor approximation):

```math
f(a + h) \approx f(a) + f'(a)\, h,
```

with an error of order $h^2$. In several variables, $L(\theta + \boldsymbol{\delta}) \approx L(\theta) + \nabla L(\theta)^\top \boldsymbol{\delta}$. The **second-order** version adds the curvature: $f(a + h) \approx f(a) + f'(a) h + \tfrac12 f''(a) h^2$, or $L + \nabla L^\top \boldsymbol{\delta} + \tfrac12 \boldsymbol{\delta}^\top H \boldsymbol{\delta}$.

**Example.** The **delta method** of chapter 3. If a score $\hat{p}$ varies a little around $p$, then $g(\hat{p}) \approx g(p) + g'(p)(\hat{p} - p)$, so the Elo difference $g(\hat{p})$ varies $g'(p)$ times as much as the score. In this line $g(p)$ and $p$ are constants, so $g(\hat p)$ is approximately a constant plus $g'(p)$ times the random $\hat p$. A constant shifts a random variable without spreading it ([A.8](#a8-random-variables-expectation-and-variance): $`\mathrm{Var}(aX + c) = a^2\,\mathrm{Var}(X)`$), so $`\mathrm{Var}(g(\hat p)) \approx g'(p)^2\,\mathrm{Var}(\hat p)`$ and $`\mathrm{SE}(D) \approx \lvert g'(p)\rvert\, \mathrm{SE}(\hat{p})`$. At $p = 0.5$ over 400 games, $\mathrm{SE}(\hat{p}) = \sqrt{0.25/400} = 0.025$ and $\mathrm{SE}(D) \approx 694.9 \cdot 0.025 = 17.37$ Elo (with $g'(0.5)$ from [A.2](#a2-derivatives-and-the-chain-rule)); times 1.96, about ±34 Elo.

**Used in:** the delta method, [3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise); why gradient descent goes downhill, and Newton's method (second order), [4.3.2](04-supervised-learning.md#432-the-mathematics-the-update-rule-and-its-step-size); the Elo-per-doubling line as a first-order approximation, [10.1.2](10-speed-is-strength.md#1012-the-mathematics-elo-per-doubling); the standard error of an Elo difference in the power calculation, [11.4.2](11-openings-and-limits.md#1142-the-mathematics-power-detectable-effects-and-sample-size).

## A.5 Vectors, the dot product and norms

**Statement.** A vector $\mathbf{x} \in \mathbb{R}^n$ is a list of $n$ numbers $(x_1, \dots, x_n)$, written as a column. Vectors add component by component and scale by a number. The **dot product** (inner product) of two vectors of the same length is

$$
\mathbf{w}^\top \mathbf{x} = \sum_{j=1}^{n} w_j x_j ,
$$

where $^\top$ (transpose) turns the column $\mathbf{w}$ into a row. The **Euclidean norm** (length) is $\lVert \mathbf{x} \rVert = \sqrt{\mathbf{x}^\top \mathbf{x}} = \sqrt{\sum_j x_j^2}$, and $\lVert \mathbf{x} \rVert^2 = \sum_j x_j^2$ is its square, the quantity an L2 penalty adds to a loss. The **Cauchy–Schwarz inequality** says $`\lvert \mathbf{w}^\top \mathbf{x} \rvert \le \lVert \mathbf{w} \rVert\, \lVert \mathbf{x} \rVert`$, with equality when one vector is a multiple of the other.

**Example.** A linear evaluation is a dot product of weights and features. With three weights $\mathbf{w} = (2, -1, 0.5)$ and features $\mathbf{x} = (3, 4, 2)$, $\mathbf{w}^\top \mathbf{x} = 6 - 4 + 1 = 3$. The norms are $\lVert \mathbf{w} \rVert = \sqrt{4 + 1 + 0.25} = 2.291$ and $\lVert \mathbf{x} \rVert = \sqrt{9 + 16 + 4} = 5.385$, and indeed $3 \le 2.291 \cdot 5.385 = 12.34$.

**Used in:** the linear evaluation $\mathbf{w}^\top \mathbf{x}(s)$, [2.1.2](02-evaluation-by-hand.md#212-the-mathematics-features-weights-and-zero-sum-scores), [2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example); the logit $z = \mathbf{w}^\top \mathbf{x} + w_0$, [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient); $\lVert \nabla L \rVert^2$ and Cauchy–Schwarz in gradient descent, [4.3.2](04-supervised-learning.md#432-the-mathematics-the-update-rule-and-its-step-size); the L2 penalty $\lambda \lVert \mathbf{w} \rVert^2$, [4.6.2](04-supervised-learning.md#462-the-mathematics-a-decomposition-and-a-penalty), [5.7.2](05-neural-networks.md#572-the-mathematics-weight-decay-and-early-stopping); the perceptron, [5.1.2](05-neural-networks.md#512-the-mathematics-the-perceptron-and-its-limit).

## A.6 Matrices and the matrix–vector product

**Statement.** A matrix $\mathbf{W} \in \mathbb{R}^{H \times n}$ has $H$ rows and $n$ columns; $W_{jk}$ is the entry in row $j$, column $k$. Its product with a vector $\mathbf{a} \in \mathbb{R}^n$ is the vector in $\mathbb{R}^H$ whose $j$-th component is the dot product of row $j$ with $\mathbf{a}$:

```math
(\mathbf{W}\mathbf{a})_j = \sum_{k=1}^{n} W_{jk}\, a_k .
```

It costs $H \cdot n$ multiplications. The transpose $\mathbf{W}^\top$ swaps rows and columns. The **outer product** $\mathbf{x}\mathbf{x}^\top$ of a vector with itself is the $n \times n$ matrix with entries $x_j x_k$. A matrix is **symmetric** if $\mathbf{W}^\top = \mathbf{W}$ (a Hessian is). The identity matrix $\mathbf{I}$ has ones on the diagonal and zeros elsewhere, and $\mathbf{H}^{-1}$ is the inverse with $\mathbf{H}^{-1}\mathbf{H} = \mathbf{I}$.

**Example.** A hidden layer of two units on three inputs:

```math
\mathbf{W} = \begin{pmatrix} 1 & 0 & -1 \\ 2 & 1 & 0 \end{pmatrix}, \quad \mathbf{a} = \begin{pmatrix} 3 \\ 4 \\ 2 \end{pmatrix}, \quad \mathbf{W}\mathbf{a} = \begin{pmatrix} 3 + 0 - 2 \\ 6 + 4 + 0 \end{pmatrix} = \begin{pmatrix} 1 \\ 10 \end{pmatrix}.
```

The project's network has $\mathbf{W}^{(1)} \in \mathbb{R}^{64 \times 19}$, so one forward pass of its hidden layer is $64 \cdot 19 = 1216$ multiplications (with the 64 weights of the output layer, the 1280 multiplications that section 5.8.2 counts for the whole network).

**Used in:** the layers of a network, $\mathbf{u} = \mathbf{W}^{(1)}\mathbf{a} + \mathbf{b}^{(1)}$, [5.2.2](05-neural-networks.md#522-the-mathematics-layers-activations-capacity), [5.3.2](05-neural-networks.md#532-the-mathematics-the-forward-pass-step-by-step); the work per leaf, [5.8.2](05-neural-networks.md#582-the-mathematics-work-per-leaf); the Hessian $\frac1m\sum_i p_i(1-p_i)\tilde{\mathbf{x}}_i\tilde{\mathbf{x}}_i^\top$ and Newton's method, [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient), [4.3.2](04-supervised-learning.md#432-the-mathematics-the-update-rule-and-its-step-size).

## A.7 Eigenvalues of a symmetric matrix

The book uses eigenvalues in one place only: the step size of gradient descent and why feature scaling helps (chapter 4).

**Statement.** A number $\lambda$ is an **eigenvalue** of a square matrix $\mathbf{H}$, with **eigenvector** $\mathbf{v} \ne \mathbf{0}$, if $\mathbf{H}\mathbf{v} = \lambda \mathbf{v}$: in the direction $\mathbf{v}$, multiplying by $\mathbf{H}$ only stretches. A symmetric $n \times n$ matrix has $n$ real eigenvalues, with eigenvectors at right angles to each other. For a Hessian, the eigenvalues are the curvatures of the loss along those directions. The matrix is **positive semi-definite** if $\mathbf{v}^\top \mathbf{H} \mathbf{v} \ge 0$ for every $\mathbf{v}$, which is the same as all its eigenvalues being $\ge 0$; a function whose Hessian is positive semi-definite everywhere is **convex** (a bowl, with no local minimum that is not global). For a diagonal matrix the eigenvalues are the diagonal entries; in general the largest eigenvalue is at least the largest diagonal entry, and can be larger.

**Example.** $`\mathbf{H} = \begin{pmatrix} 2 & 1 \\ 1 & 2 \end{pmatrix}`$: $\mathbf{H}(1, 1)^\top = (3, 3)^\top$, so $\lambda = 3$ with $\mathbf{v} = (1, 1)$, and $\mathbf{H}(1, -1)^\top = (1, -1)^\top$, so $\lambda = 1$ with $\mathbf{v} = (1, -1)$. The diagonal entries are 2, but the largest curvature is 3, along the diagonal direction where the two (correlated) features move together. Gradient descent on a loss with this Hessian converges only for $`\eta < 2/3`$, not $`\eta < 2/2 = 1`$. Why: on the quadratic loss $L = \tfrac12 \boldsymbol\theta^\top \mathbf{H} \boldsymbol\theta$ the gradient is $\mathbf{H}\boldsymbol\theta$, so a step gives $\boldsymbol\theta \leftarrow (\mathbf{I} - \eta\mathbf{H})\boldsymbol\theta$. Along an eigenvector with eigenvalue $\lambda$ this multiplies the component by $1 - \eta\lambda$ at every step, and the component shrinks to 0 exactly when $`\lvert 1 - \eta\lambda \rvert < 1`$, that is $`0 < \eta < 2/\lambda`$. All directions at once need $`\eta < 2/\lambda_{\max}`$: here $2/3$, set by the eigenvalue 3 along $(1, 1)$, not by the diagonal entries.

**Used in:** the largest safe learning rate, $`\eta < 2/\lambda_{\max}`$, [4.3.2](04-supervised-learning.md#432-the-mathematics-the-update-rule-and-its-step-size); convexity of the log-loss, [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient); correlated features after scaling, [4.4.2](04-supervised-learning.md#442-the-mathematics-standardisation-and-its-inverse).

## A.8 Random variables, expectation and variance

**Statement.** A **random variable** $X$ is a number whose value depends on chance, such as the result of one game (1 a win, 0 a loss). For a discrete $X$ taking values $x$ with probabilities $P(X = x)$:

```math
\mathbb{E}[X] = \sum_x x\, P(X = x), \qquad \mathrm{Var}(X) = \mathbb{E}\big[(X - \mathbb{E}[X])^2\big] = \mathbb{E}[X^2] - (\mathbb{E}[X])^2 .
```

The **standard deviation** is $\sqrt{\mathrm{Var}(X)}$, in the units of $X$. The rules, for numbers $a$, $b$ and random variables $X$, $Y$:

- $`\mathbb{E}[aX + bY] = a\,\mathbb{E}[X] + b\,\mathbb{E}[Y]`$ (always: linearity);
- $\mathrm{Var}(aX + c) = a^2 \mathrm{Var}(X)$ for numbers $a$, $c$ (adding a constant does not change the spread);
- $`\mathrm{Var}(X + Y) = \mathrm{Var}(X) + \mathrm{Var}(Y) + 2\,\mathrm{Cov}(X, Y)`$, where the **covariance** $`\mathrm{Cov}(X, Y) = \mathbb{E}[XY] - \mathbb{E}[X]\,\mathbb{E}[Y]`$ measures whether $X$ and $Y$ move together (positive) or in opposite directions (negative);
- $X$ and $Y$ are **independent** if knowing one says nothing about the other; then $\mathrm{Cov}(X, Y) = 0$ and variances add.

The **correlation** $`\mathrm{Cov}(X, Y)/\sqrt{\mathrm{Var}(X)\,\mathrm{Var}(Y)}`$ is the covariance rescaled to lie between −1 and 1. The **conditional expectation** $\mathbb{E}[X \mid A]$ is the expectation computed only over the outcomes in which $A$ happens.

**The law of total variance.** When $X$ depends on a second random variable $S$ (a label $y$ on the position $s$ it came from), $\mathbb{E}[X \mid S]$ is itself a random variable, the mean of $X$ for the $S$ that occurred, and so is $\mathrm{Var}(X \mid S)$, the spread of $X$ around that mean. Then

$$
\mathrm{Var}(X) = \mathrm{Var}\big(\mathbb{E}[X \mid S]\big) + \mathbb{E}\big[\mathrm{Var}(X \mid S)\big] :
$$

the spread *between* the groups plus the average spread *within* them. Proof sketch: write $m(S) = \mathbb{E}[X \mid S]$ and $X - \mathbb{E}[X] = (X - m(S)) + (m(S) - \mathbb{E}[X])$. Square and take expectations. The first square averages to $\mathbb{E}[\mathrm{Var}(X \mid S)]$; the second is $\mathrm{Var}(m(S))$, since $\mathbb{E}[m(S)] = \mathbb{E}[X]$; and the cross term vanishes, because for each fixed $S$ the factor $X - m(S)$ averages to zero while $m(S) - \mathbb{E}[X]$ is fixed. For example, if half the positions are won with probability 0.9 and half with 0.1, a label $`y \in \{0, 1\}`$ has $\mathrm{Var}(y) = 0.25$, of which $\mathrm{Var}(\mathbb{E}[y \mid s]) = 0.16$ comes from the positions and $\mathbb{E}[\mathrm{Var}(y \mid s)] = 0.9 \cdot 0.1 = 0.09$ from the coin flip of each game.

**Example.** A bot plays the two games of one opening, colours swapped, each won with probability 0.5: $X_1$, $`X_2 \in \{0, 1\}`$, each with variance $0.5 \cdot 0.5 = 0.25$. If the games were independent, its points on the opening would have $\mathrm{Var}(X_1 + X_2) = 0.5$. If the opening favours the first mover so that $\mathrm{Cov}(X_1, X_2) = -0.1$, the variance falls to $0.25 + 0.25 - 0.2 = 0.3$: paired openings measure with less noise. Why negative: averaged over the random openings each game is a coin flip, but within one opening the bot moves first in one game and second in the other. An opening that favours the first mover makes $X_1 = 1$, $X_2 = 0$ likely, and one that favours the second mover the reverse. So when $X_1$ is above its mean, $X_2$ tends to be below its mean, and $`\mathbb{E}[X_1 X_2] < \mathbb{E}[X_1]\,\mathbb{E}[X_2]`$. A covariance of $-0.1$ means both games are won with probability $\mathbb{E}[X_1 X_2] = 0.25 - 0.1 = 0.15$.

**Used in:** the binomial model, [3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error); pairing and its covariance, [3.4.2](03-measuring-strength.md#342-the-mathematics-pairing-and-its-variance); the expected loss and the bias–variance decomposition, [4.1.2](04-supervised-learning.md#412-the-mathematics-examples-a-model-family-and-a-loss), [4.6.2](04-supervised-learning.md#462-the-mathematics-a-decomposition-and-a-penalty); standardisation ($\mathbb{E}[x'^2] = \mathrm{Var}(x') + \mathbb{E}[x']^2$), [4.4.2](04-supervised-learning.md#442-the-mathematics-standardisation-and-its-inverse); the value as an expected return, [6.1.2](06-self-play.md#612-the-mathematics-agent-environment-reward-return-and-value), [6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise); the ratio of two noisy timings, [10.6.2](10-speed-is-strength.md#1062-the-mathematics-comparing-two-measurements); the split of the labels' variance into a learnable part and noise (the law of total variance), [8.1.2](08-diagnosing-a-model.md#812-the-mathematics-true-values-label-variance-and-the-floor); correlated games within a cluster and the design effect, [11.3.2](11-openings-and-limits.md#1132-the-mathematics-starts-clusters-and-the-design-effect).

## A.9 The Bernoulli and binomial distributions

**Statement.** A **Bernoulli** variable is 1 with probability $p$ and 0 otherwise: $\mathbb{E}[X] = p$, $\mathrm{Var}(X) = p(1 - p)$. The number of 1s in $n$ independent Bernoulli trials with the same $p$ is **binomial**:

```math
P(k = j) = \binom{n}{j} p^j (1 - p)^{n - j}, \qquad \binom{n}{j} = \frac{n!}{j!\,(n - j)!}, \qquad \mathbb{E}[k] = np, \qquad \mathrm{Var}(k) = np(1 - p).
```

The mean and variance follow from A.8: $k$ is a sum of $n$ independent Bernoulli variables, so the means add and the variances add. The coefficient $\binom{n}{j}$ ("$`n`$ choose $j$") counts the ways to pick $j$ items of $n$; $\binom{n}{2} = n(n-1)/2$ counts pairs.

**Example.** A candidate exactly as strong as the champion ($p = 0.5$) plays a 100-game gate. Its points $k$ have mean 50 and standard deviation $\sqrt{100 \cdot 0.25} = 5$. The chance that it scores at least 55 is the binomial tail $\sum_{j=55}^{100} \binom{100}{j} 2^{-100} = 0.1841$ (chapter 6's example 6.3; [A.10](#a10-the-normal-distribution-and-a-table-of-φz) approximates it with the normal table).

**Used in:** win counts, [3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error); counting the pairs of a round robin, [3.4.2](03-measuring-strength.md#342-the-mathematics-pairing-and-its-variance); the label as a Bernoulli variable, [4.2.2](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient); the gate as a test, [6.4.2](06-self-play.md#642-the-mathematics-the-gate-as-a-statistical-test); the noise of a Monte Carlo target, [6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise).

## A.10 The normal distribution and a table of Φ(z)

**Statement.** The **normal** (Gaussian) distribution with mean $\mu$ and standard deviation $\sigma$ has the bell-shaped density $\frac{1}{\sigma\sqrt{2\pi}} e^{-(x - \mu)^2 / (2\sigma^2)}$. If $X$ is normal, $Z = (X - \mu)/\sigma$ is **standard normal** (mean 0, standard deviation 1). Its distribution function is

$$
\Phi(z) = P(Z \le z),
$$

and by symmetry $\Phi(-z) = 1 - \Phi(z)$, so $`P(Z > z) = 1 - \Phi(z)`$ and $P(\lvert Z \rvert \le z) = 2\Phi(z) - 1$. There is no closed formula for $\Phi$; use the table below or Python's `statistics.NormalDist().cdf(z)`. Between two rows of the table, interpolate linearly: $`\Phi(2.37) \approx 0.9893 + 0.7\,(0.9918 - 0.9893) = 0.9911`$, against the exact 0.99111. Near $z = 0$, where the curve is almost straight, this is good to about three decimals; in the tails, to about four.

**Continuity correction.** A count $k$ is whole, so when a normal curve approximates $P(k \ge 55)$, treat "at least 55" as "more than 54.5".

**Example.** The gate of [A.9](#a9-the-bernoulli-and-binomial-distributions): $k$ has mean 50 and standard deviation 5, so $`P(k \ge 55) \approx P(Z > (54.5 - 50)/5) = P(Z > 0.9) = 1 - \Phi(0.9) = 1 - 0.8159 = 0.1841`$, the exact binomial value to four decimals. For 400 games at 54%, mean 200 and standard deviation 10: $`P(Z > 1.55) = 1 - 0.9394 = 0.0606`$, against the exact 0.0605.

**Table of $\Phi(z)$** for $z \ge 0$ (for $`z < 0`$ use $`\Phi(-z) = 1 - \Phi(z)`$):

| $z$ | $\Phi(z)$ | $z$ | $\Phi(z)$ | $z$ | $\Phi(z)$ |
|---|---|---|---|---|---|
| 0.0 | 0.5000 | 1.1 | 0.8643 | 2.1 | 0.9821 |
| 0.1 | 0.5398 | 1.2 | 0.8849 | 2.2 | 0.9861 |
| 0.2 | 0.5793 | 1.3 | 0.9032 | 2.3 | 0.9893 |
| 0.3 | 0.6179 | 1.4 | 0.9192 | 2.4 | 0.9918 |
| 0.4 | 0.6554 | 1.5 | 0.9332 | 2.5 | 0.9938 |
| 0.5 | 0.6915 | 1.6 | 0.9452 | 2.6 | 0.9953 |
| 0.6 | 0.7257 | 1.7 | 0.9554 | 2.7 | 0.9965 |
| 0.7 | 0.7580 | 1.8 | 0.9641 | 2.8 | 0.9974 |
| 0.8 | 0.7881 | 1.9 | 0.9713 | 2.9 | 0.9981 |
| 0.9 | 0.8159 | 2.0 | 0.9772 | 3.0 | 0.9987 |
| 1.0 | 0.8413 | | | | |

The values the chapters' exercises and power calculations use, and three standard ones (a one-sided 5% and 1% test, a two-sided 99% interval):

| $z$ | $\Phi(z)$ | Where it is used |
|---|---|---|
| 0.39 | 0.6517 | the power ceiling of a run with two random moves (exercise 11.3) |
| 0.809 | 0.7907 | the power for +20 in [11.4.2](11-openings-and-limits.md#1142-the-mathematics-power-detectable-effects-and-sample-size) ($\Phi(-0.809) = 0.2093$) |
| 0.8416 | 0.8000 | 80% power |
| 0.9 | 0.8159 | the gate's false promotions (the example above) |
| 1.2816 | 0.9000 | 90% power; an equivalence shown with probability 0.80 (exercise 11.3) |
| 1.55 | 0.9394 | 400 games at 54% (the example above) |
| 1.645 | 0.9500 | a one-sided 5% test |
| 1.96 | 0.9750 | a two-sided 95% interval: $P(\lvert Z \rvert \le 1.96) = 0.95$ |
| 2.326 | 0.9900 | a one-sided 1% test |
| 2.576 | 0.9950 | a two-sided 99% interval |

**Used in:** the 95% interval $`\hat p \pm 1.96\,\mathrm{SE}`$, [3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error), [3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise); standardised residuals and the χ² check, [3.8.2](03-measuring-strength.md#382-the-mathematics-residuals-and-the-χ²-statistic); the gate's false promotions and its design (exercise 6.2), [6.4.2](06-self-play.md#642-the-mathematics-the-gate-as-a-statistical-test); comparing two measurements, [10.6.2](10-speed-is-strength.md#1062-the-mathematics-comparing-two-measurements); power, [11.4.2](11-openings-and-limits.md#1142-the-mathematics-power-detectable-effects-and-sample-size); the ordering test at 40 games with a continuity correction (exercise 3.4); the normal tails of exercises 9.4, 12.1 and 12.3.

## A.11 The central limit theorem and the standard error

**Statement.** Let $X_1, \dots, X_n$ be independent and identically distributed, with mean $\mu$ and finite standard deviation $\sigma$, and let $\bar X = \frac1n \sum_i X_i$ be their mean. By A.8, $\mathbb{E}[\bar X] = \mu$ and $\mathrm{Var}(\bar X) = \sigma^2/n$. The **standard error** of an estimate is its standard deviation; for the mean,

$$
\mathrm{SE}(\bar X) = \frac{\sigma}{\sqrt{n}} .
$$

The **central limit theorem** says that, for large $n$, $\bar X$ is approximately normal with that mean and standard deviation, whatever the distribution of each $X_i$. So $`\bar X \pm 1.96\,\mathrm{SE}`$ covers $\mu$ about 95% of the time. In practice $\sigma$ is unknown and is replaced by its estimate from the same data (for a win rate, $\sqrt{\hat p(1 - \hat p)}$); for large $n$ this changes the interval little. The $\sqrt{n}$ is the law the book keeps meeting: four times the data, half the standard error. "Large" depends on the case; for a win rate not near 0 or 1, a few dozen games is enough. When the $X_i$ are not independent (games from the same opening, positions from the same game), $\sigma/\sqrt{n}$ is too small; chapters 3 and 11 deal with that.

**Example.** A win rate is the mean of $n$ Bernoulli results, with $\sigma = \sqrt{p(1-p)}$. For two equal bots ($p = 0.5$) over 400 games, $\mathrm{SE} = 0.5/\sqrt{400} = 0.025$, and the 95% half-width is $1.96 \cdot 0.025 = 0.049$: ±4.9 percentage points, the last row of the table in section 3.1.2.

**Used in:** the standard error of a win rate and the 95% interval, [3.1.2](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error); sample size, [3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise); the noise of an average label, [6.2.2](06-self-play.md#622-the-mathematics-the-target-its-expectation-and-its-noise); the gate's standard errors, [6.4.2](06-self-play.md#642-the-mathematics-the-gate-as-a-statistical-test); the noise of a timing, [10.6.2](10-speed-is-strength.md#1062-the-mathematics-comparing-two-measurements); the effective number of games, [11.2.2](11-openings-and-limits.md#1122-the-mathematics-distinct-games-and-the-effective-number), [11.3.2](11-openings-and-limits.md#1132-the-mathematics-starts-clusters-and-the-design-effect); power, [11.4.2](11-openings-and-limits.md#1142-the-mathematics-power-detectable-effects-and-sample-size).

## A.12 Sampling with replacement

**Statement.** To draw a sample of size $n$ **with replacement** from $n$ items, pick one item uniformly at random $n$ times, putting it back each time. An item can be drawn several times or not at all. Each item is missed by one draw with probability $1 - 1/n$, and the draws are independent, so it is absent from the whole sample with probability $(1 - 1/n)^n = e^{n \ln(1 - 1/n)}$. Since $\ln(1 - 1/n) \approx -1/n$ for large $n$ ([A.4](#a4-taylors-approximation)), the exponent tends to $-1$ and the probability to $e^{-1} = 0.368$. Adding up, over the items, the probability that each is present (linearity of expectation, [A.8](#a8-random-variables-expectation-and-variance)), a sample with replacement holds *on average* $`n\bigl(1 - (1 - 1/n)^n\bigr) \approx 0.632\,n`$ distinct items, about 63%, some of them repeated; one sample varies around this. This is the resampling step of the **bootstrap**, which [chapter 3](03-measuring-strength.md#352-the-mathematics-the-percentile-bootstrap) teaches in full: resample the data many times, recompute the statistic each time, and read an interval from the spread.

**Example.** The release match of chapter 3 counts 188 seeds. In one bootstrap resample a given seed is absent with probability $(1 - 1/188)^{188} = 0.3669$, so a resample contains on average $188 \cdot 0.6331 = 119$ distinct seeds, the rest repeats.

**Used in:** the percentile bootstrap and the clustered bootstrap, [3.5.1](03-measuring-strength.md#351-intuition-replaying-the-tournament-in-your-head), [3.5.2](03-measuring-strength.md#352-the-mathematics-the-percentile-bootstrap); the bootstrap over clusters of starts, [11.3.3](11-openings-and-limits.md#1133-case-study-the-confirmation-run).

## A.13 Sources

Every number in this appendix is derived from the formula beside it; none is a measurement.

| Claim | Source |
|---|---|
| $D = 27.85$ for a 54% score; $\log_{10} 1.1739 = 0.06964$ | derived: $400 \log_{10}(0.54/0.46)$; the chapter's version is `worked.py` example 3.1 |
| $g'(0.5) = 694.9$ | derived: $400/(\ln 10 \cdot 0.25)$, as in section 3.6.2 |
| The gradient $(0, -1.25)$ of the two-position fit | derived: section 4.3.2's worked example (`worked.py` example 4.6) |
| $\mathrm{SE}(D) = 17.37$ Elo at 400 games | derived: $694.9 \cdot \sqrt{0.25/400}$, as in section 11.4.2 |
| The dot-product, matrix and eigenvalue examples | derived: by hand in the text |
| The network's hidden layer is 64 × 19 | derived: section 5.2.3 (19 inputs, 64 hidden units) |
| The binomial tails 0.1841 (100 games, at least 55) and 0.0605 (400 games, at least 216) | derived: exact binomial sums at $p = 0.5$; chapter 6's examples 6.3 and 6.4 |
| Every value of $\Phi$ | derived: `python3 -c "from statistics import NormalDist as N; print(N().cdf(0.9))"` and likewise, rounded to four decimals |
| $(1 - 1/188)^{188} = 0.3669$; 188 counted seeds of the release match | derived: the formula; the seed count from section 3.5.3 |
| Both games of an opening won with probability 0.15 when the covariance is $-0.1$ | derived: $\mathbb{E}[X_1 X_2] = \mathrm{Cov}(X_1, X_2) + 0.5 \cdot 0.5 = 0.15$ |
| Gradient descent on the example's Hessian converges for $`\eta < 2/3`$ | derived: $2/\lambda_{\max}$ with $\lambda_{\max} = 3$; checked numerically at $\eta = 0.66$ (converges) and $0.67$ (diverges) |
| A resample holds on average $`0.632\,n`$ distinct items | derived: $1 - e^{-1} = 0.632$ |
