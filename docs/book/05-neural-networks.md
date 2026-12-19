# Chapter 5. Neural networks

**Prerequisites:** [chapter 4](04-supervised-learning.md) (logistic regression, the sigmoid, log-loss, gradient descent, feature scaling, training and held-out data, L2 regularisation, one weight set per seal state), [chapter 2](02-evaluation-by-hand.md) (features and evaluation functions), [chapter 1](01-games-as-search.md) (the search, nodes per second) and [chapter 3](03-measuring-strength.md) (Elo and confidence intervals); from your courses, the chain rule, matrix–vector products and floating-point numbers.
**Reading time:** about 1 hour 15 minutes, plus 1 hour for the exercises.

## Learning objectives

After this chapter you can:

- explain why a linear model cannot represent XOR and how one hidden layer of ReLU units can;
- compute the forward pass of a multilayer perceptron, count its parameters, and compute one hidden unit of the released network by hand;
- derive every gradient of a small network by backpropagation and check one by finite differences;
- state and apply the updates of mini-batch gradient descent and Adam;
- explain random initialisation, the zero output layer, and folding a standardisation into the first layer;
- tell weight decay from early stopping, and say why the held-out loss did not choose the released network;
- relate the cost of a forward pass to the measured cost per search node;
- explain why bit-for-bit reproducible training needs every sum in the same order.

## Summary

A linear evaluation gives each feature one fixed effect, everywhere; but a feature can help in one kind of position and hurt in another. A *neural network*, layers of weighted sums each followed by a simple non-linear function, can learn such interactions from data. This chapter goes from the *perceptron* to the *multilayer perceptron* with ReLU units, derives *backpropagation*, and teaches *mini-batch gradient descent*, *Adam*, *initialisation* and *regularisation*. The case is the project's released network: 19 inputs, 64 hidden units, 1 output, added to a linear part, about 1 400 parameters. We follow it from training in Python to a forward pass written by hand in Haskell, compute its verdict on the running example (a 7% chance for the bot), its cost per search node (about 13% more than a linear evaluation) and its gain (about 110 Elo over the best linear model), and see why the project required that the same data give the same model, bit for bit.

## 5.1 From a weighted sum to a perceptron

### 5.1.1 Intuition: a vote with a threshold

Picture a committee that accepts a proposal if its votes for, minus its votes against, pass a threshold, each member's votes counting the same whatever the others think: a *linear* decision.

The linear evaluations of [chapter 2](02-evaluation-by-hand.md) and the logistic regression of [chapter 4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss) work like this committee: each feature has a weight, and the evaluation is the weighted sum. It is easy to fit, but it cannot express "this feature is good *unless* that one is high". In paper soccer a ball deep in the opponent's half is usually good; with the goal you attack sealed off, so that you can never score there, it may mean nothing at all. The first remedy is old and simple: put a threshold after the weighted sum and call the result a *neuron*.

### 5.1.2 The mathematics: the perceptron and its limit

**The perceptron.** Given an input vector $\mathbf{x} \in \mathbb{R}^{n_f}$, a weight vector $\mathbf{w}$ and a bias $w_0$, the perceptron outputs

$$
\hat{y} = \begin{cases} 1 & \text{if } \mathbf{w}^\top \mathbf{x} + w_0 > 0, \\ 0 & \text{otherwise.} \end{cases}
$$

The set where $\mathbf{w}^\top \mathbf{x} + w_0 = 0$ is a *hyperplane* (a line when $n_f = 2$), and the perceptron answers 1 on one side of it and 0 on the other. A data set is *linearly separable* when some hyperplane puts all its 1s on one side and all its 0s on the other.

**The perceptron learning rule.** Go through the examples $(\mathbf{x}_i, y_i)$ one at a time. When the perceptron answers wrongly, move the weights towards the right answer: $\mathbf{w} \leftarrow \mathbf{w} + \eta\,(y_i - \hat{y}_i)\,\mathbf{x}_i$ and $w_0 \leftarrow w_0 + \eta\,(y_i - \hat{y}_i)$, with a learning rate $\eta > 0$. A correct answer changes nothing. Why "towards"? The update changes the example's sum $z_i = \mathbf{w}^\top \mathbf{x}_i + w_0$ by $\eta\,(y_i - \hat y_i)(\lVert \mathbf{x}_i \rVert^2 + 1)$: up if the answer should have been 1, down if it should have been 0. One update need not fix the example, but it pushes its sum the right way. If the data are linearly separable, this rule stops making mistakes after finitely many updates (the perceptron convergence theorem; Bishop (2006), section 4.1.7, states it and points to proofs); if not, it never settles.

**Logistic regression is a smooth perceptron.** Replace the step by the sigmoid, $\sigma(z) = 1/(1 + e^{-z})$, and the output becomes a probability $p = \sigma(\mathbf{w}^\top \mathbf{x} + w_0)$ instead of a hard 0 or 1. That is the logistic regression of [chapter 4](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient). The smoothness matters: the step's derivative is 0 almost everywhere, which gives gradient descent nothing to follow. The boundary $p = 1/2$ is still the same hyperplane.

**The limit: XOR.** Take two inputs $x_1, x_2 \in \{0, 1\}$ and the target "exactly one of them is 1", the exclusive or (XOR): $y = 1$ for $(0, 1)$ and $(1, 0)$, $y = 0$ for $(0, 0)$ and $(1, 1)$. No line separates these four points. Suppose one did, with $w_1 x_1 + w_2 x_2 + w_0 > 0$ exactly on the 1s. From $(0, 0)$, whose sum is just $w_0$ and whose target is 0: $w_0 \le 0$. From $(1, 0)$ and $(0, 1)$: $w_1 + w_0 > 0$ and $w_2 + w_0 > 0$. Adding these two gives $w_1 + w_2 + 2 w_0 > 0$; subtracting $w_0$ from both sides, $w_1 + w_2 + w_0 > -w_0$, and $-w_0 \ge 0$. But $(1, 1)$ needs $w_1 + w_2 + w_0 \le 0$. The contradiction proves that no perceptron computes XOR. Nor does a logistic regression that answers 1 when $p > 1/2$, since $\sigma$ is increasing with $\sigma(0) = 1/2$: that happens exactly when the sum is positive. The same holds for any threshold on a non-decreasing function of one weighted sum ([proof](solutions/05-neural-networks.md#proof-a-threshold-on-one-weighted-sum-section-512)).

XOR is the simplest *interaction*: the effect of $x_1$ depends on the value of $x_2$. Raising $x_1$ from 0 to 1 helps when $x_2 = 0$ and hurts when $x_2 = 1$. A linear model gives each feature one effect, everywhere.

### 5.1.3 Case study: a hand-made interaction, the seal states

**The question.** The project's first learned evaluations were linear ([chapter 4](04-supervised-learning.md#483-case-study-the-linear-learned-evaluation-from-the-first-fit-to-the-final-tournament)). They were learned by *self-play* ([chapter 6](06-self-play.md#63-self-play-and-the-generation-loop)): in each *iteration* the best model so far, the *champion*, plays thousands of games against itself; every position where a move starts becomes a training *row*, labelled with the game's result; and a new model fitted to the last three iterations' rows (the *window*) replaces the champion only if it beats it in a match. How did the linear models express an interaction?

**The method.** It split the positions by hand. Chapter 2 introduced the *sealed* goal: a goal that no path of undrawn segments can reach from the ball any more, so that it stays unreachable for the rest of the game ([section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)). From the side to move's view a position is in one of four *seal states*: neither goal sealed, only its own goal sealed, only the goal it attacks sealed, or both. The linear model keeps one weight set per seal state, so a feature's weight can differ between, say, "neither sealed" and "the goal I attack is sealed". [Chapter 4](04-supervised-learning.md#482-the-mathematics-a-linear-model-per-region) teaches this piecewise model; the engine computes it in `modelLogit`:

Excerpt: `src/PaperSoccer/Learned.hs@84a9a61:185-191`

```haskell
modelLogit :: Model -> SealState -> [Int] -> Double
modelLogit m s xs = case mdNet m of
  Nothing -> v
  Just net -> v + netOutput net s xs
  where
    WeightSet b ws = weightSet m s
    v = b + sum (zipWith (\w x -> w * fromIntegral x) ws xs)
```

1. The type: the function takes a model, a seal state and the list of feature values (whole numbers, `Int`), and returns a `Double`, the logit. ([Appendix B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures) explains type signatures.)
2. `case mdNet m of`: look at the model's optional network ([Appendix B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
3. A linear model has no network (`Nothing`): the logit is `v`, the linear part.
4. A model with a network adds the network's output on the same seal state and features. This line is the whole of section 5.2.3's design, in one addition.
5. `where` introduces local definitions ([Appendix B.6](appendix-b-reading-haskell.md#b6-let-where-and-local-definitions)).
6. Pick the weight set of the seal state: its bias `b` and its weights `ws`.
7. The linear part: the bias plus the sum of weight times feature, the feature converted to a `Double` by `fromIntegral`. `zipWith` pairs the two lists element by element and applies the function written after the backslash (a lambda, an unnamed function).

**The result.** Four weight sets let a feature's weight change with the seal state: one interaction, with a variable chosen by hand. Inside a seal state the model is still one weighted sum. Section 5.10 shows how far a network on *the same* inputs went beyond it.

**What it means.** Splitting by hand is the cheapest non-linearity, when you know which variable matters. A network finds such splits itself, for any combination of features.

## 5.2 The multilayer perceptron

### 5.2.1 Intuition: a committee of detectors

Go back to the committee, and add a first round. Before the final vote, sixty-four sub-committees each look at the whole position and answer one question of their own, as a number: "how strongly does this position look like the kind I watch for?" A sub-committee that sees nothing of its kind says 0, not a negative number. The final vote then weighs the sub-committees' answers.

That is a *multilayer perceptron* (MLP). Each sub-committee is a *hidden unit*: a weighted sum of the inputs followed by a *threshold-like* function. No one tells the units what to watch for: training makes them whatever detectors help the final vote most. Because a unit answers 0 below its threshold and grows above it, the final vote can treat a feature differently depending on whether a unit is "on", and that is how interactions appear.

### 5.2.2 The mathematics: layers, activations, capacity

**One hidden layer.** Let the input be $\mathbf{a} \in \mathbb{R}^{n}$. A hidden layer of $n_h$ units has a weight matrix $\mathbf{W}^{(1)} \in \mathbb{R}^{n_h \times n}$ and a bias vector $\mathbf{b}^{(1)} \in \mathbb{R}^{n_h}$. Unit $j$ computes its *pre-activation* $u_j$ and its *activation* $h_j$:

$$
u_j = b^{(1)}_j + \sum_{k=1}^{n} W^{(1)}_{jk}\, a_k, \qquad h_j = g(u_j),
$$

where $g$ is the *activation function*. In vector form, $\mathbf{u} = \mathbf{W}^{(1)} \mathbf{a} + \mathbf{b}^{(1)}$ and $\mathbf{h}^{(1)} = g(\mathbf{u})$, with $g$ applied to each component. The output layer is one more weighted sum, without an activation:

$$
\mathrm{net}(\mathbf{a}) = b^{(2)} + \sum_{j=1}^{n_h} W^{(2)}_{j}\, h_j .
$$

Here $\mathbf{W}^{(2)}$ is a row of $n_h$ weights and $b^{(2)}$ a single number. The output is a logit, which the sigmoid turns into a probability, as in [chapter 4](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient). Computing the output from the input, layer by layer, is the *forward pass*. Deeper networks repeat the hidden layer: $\mathbf{h}^{(l)} = g(\mathbf{W}^{(l)} \mathbf{h}^{(l-1)} + \mathbf{b}^{(l)})$ with $\mathbf{h}^{(0)} = \mathbf{a}$.

**Why the activation must be non-linear.** Without $g$, the network would be $\mathbf{W}^{(2)} (\mathbf{W}^{(1)} \mathbf{a} + \mathbf{b}^{(1)}) + b^{(2)} = (\mathbf{W}^{(2)} \mathbf{W}^{(1)}) \mathbf{a} + (\mathbf{W}^{(2)} \mathbf{b}^{(1)} + b^{(2)})$, which is again one weighted sum of the inputs, with weights $\mathbf{W}^{(2)} \mathbf{W}^{(1)}$. Any number of linear layers collapses into one. The activation is what makes depth worth having.

**Activation functions.** Three are common:

| Name | $g(u)$ | $g'(u)$ | Range |
|---|---|---|---|
| sigmoid | $1/(1+e^{-u})$ | $g(u)\,(1 - g(u))$ | $(0, 1)$ |
| tanh | $(e^{u} - e^{-u})/(e^{u} + e^{-u})$ | $1 - g(u)^2$ | $(-1, 1)$ |
| ReLU | $\max(0, u)$ | 1 if $u > 0$, 0 if $u < 0$ | $[0, \infty)$ |

The *rectified linear unit*, $\mathrm{ReLU}(u) = \max(0, u)$, is the default of modern networks and the project's choice. It is cheap, its derivative is 0 or 1, so gradients pass through an active unit undiminished, and it does not *saturate* like the sigmoid, whose derivative is at most $1/4$ and tends to 0 at both ends. At $u = 0$ code uses the derivative 0; an exact 0 is rare. A unit with $u < 0$ is *inactive*: it outputs 0 and, as section 5.4 shows, passes no gradient back.

**XOR with two ReLUs.** Take $h_1 = \mathrm{ReLU}(x_1 + x_2)$, $h_2 = \mathrm{ReLU}(x_1 + x_2 - 1)$ and the output $h_1 - 2 h_2$ (`worked.py` example 5.1):

| $(x_1, x_2)$ | $(h_1, h_2)$ | $h_1 - 2 h_2$ |
|---|---|---|
| (0, 0) | (0, 0) | 0 |
| (0, 1) | (1, 0) | 1 |
| (1, 0) | (1, 0) | 1 |
| (1, 1) | (2, 1) | 0 |

The second unit switches on only when both inputs are 1, and its weight of −2 cancels the first unit's excess there. One hidden layer did what no single weighted sum can.

**Piecewise linear functions.** A ReLU network is linear on each region of input space where the same units are active, and bends where a unit switches on or off. With enough units it can follow any continuous function on a bounded region as closely as you like (the *universal approximation theorem*); the theorem says such weights exist, not that training finds them, nor how many units, the *width*, are enough.

**Counting parameters.** A *dense* (fully connected) layer, in which every output unit sees every input, with $n$ inputs and $n_h$ outputs has $n\,n_h$ weights and $n_h$ biases. The project's network has 19 inputs, 64 hidden units and 1 output, which we write 19 → 64 → 1 (`worked.py` example 5.2):

| Part | Count |
|---|---|
| first layer: $19 \times 64 + 64$ | 1280 |
| output layer: $64 + 1$ | 65 |
| the network | 1345 |
| the four linear weight sets: $4 \times (15 + 1)$ | 64 |
| the whole model | 1409 |

That is the "about 1 400 parameters" of the project's README. A forward pass costs one multiplication per weight: 1280 multiplications for the plain pass (1216 in the first layer, 64 in the output layer), plus the 15 of the linear part. Section 5.8 shows how the engine saves some of them.

### 5.2.3 Case study: the shape of the project's network

**The question.** Once the linear models had stopped improving, the project's specification asked whether more *capacity* on the same inputs would help.

**The method.** The specification fixes four things.

1. **The inputs.** The 15 features of the linear model, raw (not rescaled), followed by the seal state *one-hot*: four numbers, all 0 except a 1 for the position's state, so $15 + 4 = 19$ inputs. One-hot coding treats the states as unrelated categories; one number 0–3 would wrongly suggest that "both sealed" is three times "own sealed".
2. **The size.** One hidden layer of 64 ReLU units, 19 → 64 → 1. Two layers of 32 were the fallback if one layer underfitted; the runs used one layer of 64.
3. **A linear part plus a network,** in the formula below. The search wants whole-number scores, so the leaf score is $\mathrm{round}(1000\,z)$, clamped to $\pm 100\,000$, far below the search's score for a won game.
4. **No raw board.** The network sees only the features, so "the only difference between the linear and the MLP models is capacity". [Chapter 7](07-representations.md#72-designed-features-against-raw-input) asks what a richer input would have done.

The logit for the side to move, with $s$ the seal state, $b_s$ and $\mathbf{w}_s$ its weight set and $\mathbf{x}$ the 15 features, is

$$
z = \underbrace{b_s + \mathbf{w}_s^\top \mathbf{x}}_{\text{linear part}} + \mathrm{net}(\mathbf{x}, s).
$$

Figure 5.1 draws the model.

```mermaid
flowchart LR
  X["15 features x<br/>(raw)"] --> L["linear part<br/>b_s + w_s · x<br/>(4 weight sets)"]
  S["seal state s"] --> L
  X --> A["19 inputs<br/>x and one-hot(s)"]
  S --> A
  A --> H["64 hidden units<br/>ReLU(W1 a + b1)"]
  H --> N["net = W2 h + b2<br/>(1 output)"]
  L --> Z(("z = linear + net"))
  N --> Z
  Z --> P["p = σ(z)<br/>leaf score round(1000 z)"]
```

*Figure 5.1.* The released model: a linear part of the form of [chapter 4](04-supervised-learning.md#482-the-mathematics-a-linear-model-per-region)'s model (top) and the 19 → 64 → 1 network (bottom) add their outputs into one logit $z$.

Why keep the linear part? When the network's output layer is zero, $\mathrm{net} = 0$ everywhere and the model *is* the linear model. That gives each training run an exact, known start (section 5.6), and leaves the network to learn mainly "what the linear model cannot": it is a *residual*, a correction added to a simpler model. The two parts are trained together, by one fit.

The 15 features are those of [chapter 4](04-supervised-learning.md#413-case-study-the-rows-of-the-learned-evaluation)'s linear model: the nine hand-written features of [chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example) without tempo (which becomes the bias); for each goal, chapter 2's edge-disjoint paths $\kappa$ (`k_own`, `k_attacked`, capped at 3) and pass distance $\delta$ (`d_own`, `d_attacked`, capped at 20, and 0 when sealed) from [section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow); and *space*, the number of undrawn segments the ball can still reach (capped at 255), with its parity (1 if odd). Section 5.3.3 lists their values.

The file the trainer writes and the engine reads lists the layers in order, each with its rows of weights (one row per output, one number per input) and its biases. The reference forward pass, in Python with numpy, is short enough to read whole:

Excerpt: `learn/mlp.py@84a9a61:89-102`

```python
def logits(model: dict, seal: np.ndarray, x: np.ndarray) -> np.ndarray:
    """The logit of each row (N2): seal is (n,) in 0-3, x is (n, 15) raw features."""
    layers = check(model)
    seal = np.asarray(seal, dtype=np.int64)
    x = np.asarray(x, dtype=np.float64).reshape(len(seal), FEATURE_COUNT)
    bias = np.array([model["sets"][s]["bias"] for s in STATES], dtype=np.float64)
    weights = np.array([model["sets"][s]["weights"] for s in STATES], dtype=np.float64)
    linear = bias[seal] + np.einsum("ij,ij->i", weights[seal], x)
    h = np.column_stack([x, np.eye(len(STATES))[seal]])
    for k, (w, b) in enumerate(layers):
        h = h @ w.T + b
        if k < len(layers) - 1:
            h = np.maximum(h, 0.0)
    return linear + h[:, 0]
```

| Lines | What they do |
|---|---|
| 1–2 | The logits of many positions at once: `seal` holds one seal state (0–3) per position, `x` one row of 15 features. |
| 3–5 | `check` validates the file and returns the layers as (weight matrix, bias vector) pairs; the inputs become numpy arrays. |
| 6–8 | The linear part: each row's bias and weight set chosen by its seal state, dotted with its features (`einsum("ij,ij->i")` multiplies element by element and sums each row). |
| 9 | The 19 inputs: the features, then row $s$ of the $4 \times 4$ identity matrix, the one-hot code. |
| 10–13 | Each layer: $\mathbf{h} \leftarrow \mathbf{h}\mathbf{W}^\top + \mathbf{b}$ (positions are rows, so the matrix is applied from the right; `@` is the matrix product), then ReLU except after the last. |
| 14 | The logit: linear part plus the last layer's single output. |

**What it means.** The project's network is a textbook MLP whose forward pass is fourteen lines; the linear part beside it is a design for *training*.

## 5.3 The running example through the network

### 5.3.1 Intuition: asking the expert

Let us ask the network about the book's running example ([section 0.5](00-preface-and-the-game.md#05-the-running-example)): the position after 148 passes of the owner's game against the Monte Carlo bot, with the bot to move, 185 possible moves and only 15 safe ones. The bot then chose a losing move. What does the released network think of the bot's chances before it moves?

### 5.3.2 The mathematics: the forward pass, step by step

The forward pass on one position has five steps:

1. compute the features $\mathbf{x}$ and the seal state $s$;
2. the linear part, $z_{\text{lin}} = b_s + \mathbf{w}_s^\top \mathbf{x}$;
3. the 64 pre-activations $u_j = b^{(1)}_j + \sum_k W^{(1)}_{jk} a_k$ on the 19 inputs $\mathbf{a} = (\mathbf{x}, \text{one-hot}(s))$, and $h_j = \mathrm{ReLU}(u_j)$;
4. the network's output, $\mathrm{net} = b^{(2)} + \sum_j W^{(2)}_j h_j$;
5. the logit $z = z_{\text{lin}} + \mathrm{net}$, and the probability $p = \sigma(z)$ that the side to move wins.

Step 3 simplifies because of the one-hot code: of the four seal inputs only one is 1, so the sum over them is just one weight, the column of the position's seal state:

$$
u_j = b^{(1)}_j + \sum_{k=1}^{15} W^{(1)}_{jk}\, x_k + W^{(1)}_{j,\,16+s} .
$$

Here the features are columns 1 to 15 and the seal inputs columns 16 to 19, and $s \in \{0, 1, 2, 3\}$ numbers the states in the order neither, own, attacked, both, as the code and the model file do.

### 5.3.3 Case study: the released network's verdict on the running example

**The question.** What is the released network's logit for the running example, and how does it arise?

**The method.** The features come from the engine's own function `featureVector`, run in a GHCi session over the library at the book pin; the forward pass from the committed model file `learn/runs/mlp-a/models/it08.json`, the file from which the engine's compiled-in level 5 model (`src/PaperSoccer/Learned/Mlp.hs`) was generated. Both are deterministic, so you can repeat them (box below).

**Step 1: the inputs.** The seal state is **attacked**: the goal the bot attacks, the top one, is sealed, so the bot can no longer score; it can only win if the owner scores an own goal or gets stuck. The 15 features are:

| progress | centre | mobility | best end | average end | few ends | all own half | own-goal density | their-goal density | `k_own` | `k_attacked` | `d_own` | `d_attacked` | space | parity |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | −2 | 7 | 5 | 9 | 0 | 0 | 7 | 15 | 3 | 0 | 6 | 0 | 156 | 0 |

The first nine are the values [chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example) computed by hand for the same position. `k_attacked` and `d_attacked` are 0 because the attacked goal is sealed. The own goal has at least three edge-disjoint paths from the ball (chapter 2 found 7; the feature caps them at 3) at a distance of 6 passes. The ball can still reach 156 undrawn segments, an even number. The 19 inputs are these 15 numbers followed by $(0, 0, 1, 0)$.

**Step 2: the linear part.** With the "attacked" weight set the linear part is $z_{\text{lin}} = -0.6937$ (`worked.py` example 5.3). Alone, it would give the bot a probability of $\sigma(-0.6937) = 0.3332$, about one chance in three.

**Step 3: the hidden layer.** Of the 64 hidden units, **36 of 64** are active (positive pre-activation); the other 28 output 0. Here is one active unit in full, unit 44 (numbered from 0, as in the file), the one that pushes the logit down the most (`worked.py` example 5.4). Only the non-zero features contribute. The weights are shown to four significant digits and the products to four decimals; every product and sum is computed with the file's full weights, so a product of rounded numbers can differ in the last digit (the same holds for every worked example of this chapter):

| Feature | Value | Weight $W^{(1)}_{44,k}$ | Product |
|---|---|---|---|
| bias $b^{(1)}_{44}$ | | | 4.2012 |
| centre | −2 | 0.053 | -0.1060 |
| mobility | 7 | 4.04e-277 | 0.0000 |
| best end | 5 | -0.09825 | -0.4913 |
| average end | 9 | -0.006489 | -0.0584 |
| own-goal density | 7 | -0.01654 | -0.1158 |
| their-goal density | 15 | -0.01278 | -0.1916 |
| `k_own` | 3 | -0.1771 | -0.5312 |
| `d_own` | 6 | 0.02355 | 0.1413 |
| space | 156 | -0.007347 | -1.1461 |
| sum of the feature products | | | -2.4992 |
| seal weight, state "attacked" | | | 0.0892 |
| pre-activation $u_{44}$ | | | 1.7912 |

So $u_{44} = 4.2012 - 2.4992 + 0.0892 = 1.7912$, positive, and $h_{44} = \mathrm{ReLU}(1.7912) = 1.7912$, the largest activation of all 64 units. Its output weight is $W^{(2)}_{44} = -0.3713$, so this unit contributes $-0.3713 \times 1.7912 = -0.6650$ to the network's output. The mobility weight, $4.04 \times 10^{-277}$, is in effect zero; section 5.7.3 explains why.

**Step 4: the output.** The active units' contributions $W^{(2)}_j h_j$ add up to 3.1966 from the units with a positive output weight and -5.0729 from those with a negative one; the most positive is unit 7, with 1.2398. With the output bias 0.0097, the network's output is $\mathrm{net} = 0.0097 + 3.1966 - 5.0729 = -1.8666$.

**Step 5: the verdict.** The logit is $z = -0.6937 + (-1.8666) = -2.5604$ (computed from the unrounded parts), so

$$
p = \sigma(-2.5604) = \frac{1}{1 + e^{2.5604}} = 0.0717 .
$$

The network gives the bot about a **7% chance** of winning from here, against the linear part's 33%. The leaf score the search would use is $\mathrm{round}(1000 \times (-2.5604)) = -2560$.

> [!NOTE]
> **Run it yourself.** The features, in GHCi over the library at the book pin (build it once with `cabal build lib:paper-soccer`; [Appendix E](appendix-e-running-the-code.md#e8-ghci-sessions) describes the set-up). Run `cabal repl -v0 lib:paper-soccer` in the repository and type:
>
> ```text
> import PaperSoccer.Board
> import qualified PaperSoccer.Bitboard as B
> import PaperSoccer.Features
> import PaperSoccer.Learned
> import qualified PaperSoccer.Learned.Mlp as Mlp
> toks <- fmap (words . unlines . drop 2 . lines) (readFile "test/fixtures/owner-trap-1.txt")
> let dir t = [d | d <- [minBound .. maxBound :: Direction], show d == t] !! 0
> let p = either (error . show) id (B.replay Size10x8 (map dir (take 148 toks)))
> let (s, xs) = featureVector p
> (s, xs)
> modelLogit Mlp.releaseModel s xs
> ```
>
> The lines replay the first 148 passes of the game record and compute the features, as in [chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)'s session; you need not follow their syntax. After two warnings about optimisation flags it prints `(SealAttacked,[0,-2,7,5,9,0,0,7,15,3,0,6,0,156,0])` and `-2.560375921577421`. The same logit from the model file, with numpy (the seal state "attacked" is 2):
>
> ```bash
> python3 learn/mlp.py logit learn/runs/mlp-a/models/it08.json 2 0 -2 7 5 9 0 0 7 15 3 0 6 0 156 0
> ```
>
> prints `-2.560375921577421 -2560`: the logit and the leaf score. The two implementations agree to the last digit.

**What it means, and what it does not.** The network's judgement is much gloomier than the linear part's, and the game agrees with it: the owner won. That is one position, not evidence that the network is right in general; [chapter 8](08-diagnosing-a-model.md#83-playouts-as-ground-truth-teacher-and-student) asks how well its probabilities match what happens when such positions are played out. No single unit decides: 36 units nudge the logit up and down, with no "rule" you can read off.

## 5.4 Backpropagation and the computational graph

### 5.4.1 Intuition: passing the blame back

Suppose the bot had won the running example, to which the network gave 7%. Which of the 1409 numbers should change, and by how much? Think of a factory line where a customer complains about the product. The last worker says how much of the fault is theirs and how much came with the part they received; the worker before splits that share again, and so on back along the line, each knowing only what they did. That is *backpropagation*: the error at the output is passed backwards, layer by layer, and each weight learns its share of the blame from local information. All 1409 shares come out of one backward pass, at a small multiple of the forward pass's cost.

### 5.4.2 The mathematics: the chain rule on a graph

**The computational graph.** Write the computation as a directed graph: each node is one elementary operation (a sum, a product, a ReLU, a sigmoid, a log), and its edges come from its inputs. The loss is the last node. Figure 5.2 shows the graph of a tiny network with two inputs, two hidden ReLU units and one output, followed by the sigmoid and the log-loss.

```mermaid
flowchart LR
  x1((x1)) --> u1["u1 = w11 x1 + w12 x2 + b1"]
  x2((x2)) --> u1
  x1 --> u2["u2 = w21 x1 + w22 x2 + b2"]
  x2 --> u2
  u1 --> h1["h1 = ReLU(u1)"]
  u2 --> h2["h2 = ReLU(u2)"]
  h1 --> z["z = o1 h1 + o2 h2 + c"]
  h2 --> z
  z --> p["p = σ(z)"]
  p --> L["L = −y ln p − (1−y) ln(1−p)"]
```

*Figure 5.2.* The computational graph of the tiny network of `worked.py` example 5.5: the forward pass runs left to right, backpropagation right to left.

**The chain rule.** If the loss $L$ depends on a quantity $q$ only through the nodes $r_1, \dots, r_m$ that use $q$, then

$$
\frac{\partial L}{\partial q} = \sum_{i=1}^{m} \frac{\partial L}{\partial r_i}\,\frac{\partial r_i}{\partial q}.
$$

This is the multivariable chain rule. Backpropagation visits the nodes in reverse order of the forward pass, so that when it reaches $q$ it already knows every $\partial L / \partial r_i$; it multiplies each by the *local* derivative $\partial r_i / \partial q$, which depends only on the node $r_i$ and the values computed in the forward pass, and adds. We write $\delta_q = \partial L / \partial q$ and call it the *error signal* at $q$.

**The output: sigmoid and log-loss together.** [Chapter 4](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient) derives the gradient of the log-loss of a logistic regression; we need the same step here. With $p = \sigma(z)$ and $L = -y \ln p - (1 - y) \ln (1 - p)$:

$$
\frac{\partial L}{\partial p} = -\frac{y}{p} + \frac{1 - y}{1 - p}, \qquad \frac{dp}{dz} = \sigma(z)\,(1 - \sigma(z)) = p\,(1 - p).
$$

The second follows from $\sigma(z) = (1 + e^{-z})^{-1}$ by the chain rule: $w \mapsto w^{-1}$ has derivative $-w^{-2}$, and $w = 1 + e^{-z}$ has derivative $-e^{-z}$, so the two minus signs cancel and $\sigma'(z) = e^{-z} (1 + e^{-z})^{-2} = \sigma(z) \cdot \frac{e^{-z}}{1 + e^{-z}}$. The second factor is $1 - \sigma(z)$, because $1 - \frac{1}{1 + e^{-z}} = \frac{e^{-z}}{1 + e^{-z}}$. Multiplying, $p$ cancels in the first term and $1 - p$ in the second:

$$
\delta_z = \left(-\frac{y}{p} + \frac{1 - y}{1 - p}\right) p\,(1 - p) = -y\,(1 - p) + (1 - y)\,p = -y + yp + p - yp = p - y .
$$

The error signal at the logit is simply *prediction minus label*. This is why the project computes the sigmoid and the log-loss together from the logit (section 5.4.3).

**The output layer.** $z = \sum_j o_j h_j + c$, so $\partial z / \partial o_j = h_j$, $\partial z / \partial c = 1$ and $\partial z / \partial h_j = o_j$:

$$
\frac{\partial L}{\partial o_j} = \delta_z\, h_j, \qquad \frac{\partial L}{\partial c} = \delta_z, \qquad \delta_{h_j} = \delta_z\, o_j .
$$

**Through the ReLU.** $h_j = \mathrm{ReLU}(u_j)$ has derivative $\mathbf{1}[u_j > 0]$, which is 1 when the unit is active and 0 otherwise:

$$
\delta_{u_j} = \delta_{h_j}\, \mathbf{1}[u_j > 0] .
$$

An inactive unit stops the error signal: nothing it is fed by gets any gradient from this example.

**The first layer.** $u_j = \sum_k W_{jk} a_k + b_j$, so

$$
\frac{\partial L}{\partial W_{jk}} = \delta_{u_j}\, a_k, \qquad \frac{\partial L}{\partial b_j} = \delta_{u_j} .
$$

**The project's network.** Put the pieces together for the 19 → 64 → 1 network with its linear part, $z = b_s + \mathbf{w}_s^\top \mathbf{x} + b^{(2)} + \sum_j W^{(2)}_j\, \mathrm{ReLU}(u_j)$. For one position with label $y$:

$$
\begin{aligned}
\delta_z &= p - y, \\
\frac{\partial L}{\partial b_s} &= \delta_z, \qquad \frac{\partial L}{\partial w_{s,k}} = \delta_z\, x_k \quad (\text{only the position's own seal state } s), \\
\frac{\partial L}{\partial b^{(2)}} &= \delta_z, \qquad \frac{\partial L}{\partial W^{(2)}_j} = \delta_z\, h_j, \\
\delta_{u_j} &= \delta_z\, W^{(2)}_j\, \mathbf{1}[u_j > 0], \\
\frac{\partial L}{\partial b^{(1)}_j} &= \delta_{u_j}, \qquad \frac{\partial L}{\partial W^{(1)}_{jk}} = \delta_{u_j}\, a_k .
\end{aligned}
$$

For a batch of positions the loss is the mean of the per-position losses, so each gradient is the mean of the per-position gradients.

So a first-layer weight learns only from positions where its unit is active *and* its input is non-zero, and only while its unit's output weight is non-zero: its gradient is the product $\delta_z\, W^{(2)}_j\, \mathbf{1}[u_j > 0]\, a_k$ (section 5.6.2 uses the factor $W^{(2)}_j$). The backward pass touches each weight once, costing a small multiple of the forward pass (one-sided finite differences would need 1409 extra forward passes per position).

**A worked step.** Take the tiny network of Figure 5.2 with input $\mathbf{x} = (1, 2)$, label $y = 1$ and the weights $w_{11} = 0.5$, $w_{12} = 0.25$, $w_{21} = -1$, $w_{22} = 0.25$, $b_1 = b_2 = 0$, $o_1 = o_2 = 0.5$, $c = 0$ (an illustration, not project data; `worked.py` example 5.5).

*Forward.*

- $u_1 = 0.5 \cdot 1 + 0.25 \cdot 2 + 0 = 1.0000$, so $h_1 = 1.0000$;
- $u_2 = -1 \cdot 1 + 0.25 \cdot 2 + 0 = -0.5000$, so $h_2 = 0.0000$: unit 2 is inactive;
- $z = 0.5 \cdot 1 + 0.5 \cdot 0 + 0 = 0.5000$;
- $p = \sigma(0.5) = 0.6225$;
- $L = -\ln 0.6225 = 0.4741$.

*Backward.*

- $\delta_z = p - y = 0.6225 - 1 = -0.3775$;
- $\partial L / \partial o_1 = \delta_z h_1 = -0.3775$, $\partial L / \partial o_2 = \delta_z h_2 = 0.0000$, $\partial L / \partial c = -0.3775$;
- $\delta_{h_1} = \delta_z o_1 = -0.1888$ and $\delta_{h_2} = \delta_z o_2 = -0.1888$;
- $\delta_{u_1} = -0.1888 \cdot 1 = -0.1888$ (active), $\delta_{u_2} = -0.1888 \cdot 0 = 0.0000$ (inactive);
- $\partial L / \partial w_{11} = \delta_{u_1} x_1 = -0.1888$, $\partial L / \partial w_{12} = \delta_{u_1} x_2 = -0.3775$, $\partial L / \partial b_1 = -0.1888$;
- $\partial L / \partial w_{21} = \partial L / \partial w_{22} = \partial L / \partial b_2 = 0.0000$.

*Check.* A finite difference confirms one of them: change $w_{12}$ by $\pm 10^{-6}$, recompute $L$ both times, and divide the difference by $2 \times 10^{-6}$. It gives -0.3775, the backpropagated value. This *gradient check* is the standard test of a hand-written backward pass.

*Update.* One step of gradient descent with $\eta = 0.5$ moves each parameter against its gradient: $w_{11} = 0.5 + 0.5 \cdot 0.1888 = 0.5944$, $w_{12} = 0.4388$, $b_1 = 0.0944$, $o_1 = 0.6888$, $c = 0.1888$; $w_{21}$, $w_{22}$, $b_2$ and $o_2$ stay at -1.0000, 0.2500, 0.0000 and 0.5000. Run forward again: $z$ rises from 0.5 to 1.2676, $p$ to 0.7803, and the loss falls from 0.4741 to 0.2480. The inactive unit learned nothing, not even $o_2$.

> [!WARNING]
> **Pitfall: dead units.** A ReLU unit whose pre-activation is negative on *every* training example gets no gradient from any of them, so it can never switch on again: it is *dead*. Large learning rates and bad initial weights can kill many units at once. The project's start (section 5.6) and its small learning rate keep this rare, and the running example shows the healthy case: 36 of the 64 units active on one position.

### 5.4.3 Case study: gradients in the trainer

**The question.** The project trains its network in Python with PyTorch, a library for numerical computing that builds the computational graph as the forward pass runs and backpropagates through it on request (*automatic differentiation*). How does the trainer use it, and how was the learning checked?

**The method.** The trainer's model (`learn/train_mlp.py`, lines 180–195) computes the logit as section 5.2.3 does, linear part plus network, except that it standardises the features first (section 5.6). The training step (section 5.5.3) computes `binary_cross_entropy_with_logits(z, y)`, the mean log-loss taken directly from the logits, which uses the simplification $\delta_z = p - y$ and never takes $\ln p$ of a $p$ that rounds to 0. Then `loss.backward()` backpropagates through the graph that the forward pass recorded, filling in the gradient of every parameter.

The project tests that the network learns. One test, `test_the_network_learns_what_the_linear_part_cannot` (`learn/test_train_mlp.py`), makes synthetic rows whose results come from a linear part plus "an interaction no linear model has", trains on them, and checks that the held-out log-loss falls below 0.6 and that the network's output weights have moved away from zero.

**What it means.** PyTorch carries out the derivation of section 5.4.2; knowing it explains why the error signal is $p - y$, why inactive units do not learn, and why a constant input gets no gradient (section 5.7.3).

## 5.5 Stochastic and mini-batch gradient descent, and Adam

### 5.5.1 Intuition: walking downhill in fog

Gradient descent ([chapter 4](04-supervised-learning.md#43-gradient-descent-and-the-learning-rate)) walks downhill on the loss, a step at a time against the gradient. The exact gradient needs a pass over all the training rows, half a million for the released network. A hiker in fog glances at the ground nearby and steps; each direction is a little wrong, but the steps are cheap and, on average, downhill. That is *stochastic* gradient descent: estimate the gradient from a small random sample, the *mini-batch*, and step at once.

Some parameters have steep, consistent gradients and others shallow, noisy ones, so one learning rate for all is too big for some and too small for others. *Adam* gives every parameter its own step size, scaled by its recent gradients, and smooths the direction with momentum, like a heavy ball that does not change course at every bump.

### 5.5.2 The mathematics: mini-batches, epochs and Adam

**Mini-batch gradient descent.** Let the training loss be the mean over $N$ rows, $L(\theta) = \frac{1}{N} \sum_{i=1}^{N} \ell_i(\theta)$, where $\theta$ holds all the parameters. Draw a mini-batch $B$ of $m$ rows and use

$$
\mathbf{g} = \frac{1}{m} \sum_{i \in B} \nabla_\theta \ell_i(\theta), \qquad \theta \leftarrow \theta - \eta\, \mathbf{g} .
$$

Write $\mathbf{g} = \frac{1}{m} \sum_{i=1}^{N} \mathbf{1}[i \in B]\, \nabla_\theta \ell_i(\theta)$. If $B$ is a uniformly random set of $m$ of the $N$ rows, each row is in it with probability $m/N$, so by linearity of expectation $\mathbb{E}[\mathbf{g}] = \frac{1}{m} \sum_{i=1}^{N} \frac{m}{N} \nabla_\theta \ell_i(\theta) = \nabla_\theta L(\theta)$: $\mathbf{g}$ is an *unbiased* estimate of the full gradient. Its variance falls like $1/m$. Let $s^2$ be the variance, in some coordinate, of the gradient of one row chosen uniformly at random; the mean of $m$ rows drawn independently (with replacement) has variance $s^2/m$. The trainer draws without replacement (below), which multiplies this by $\frac{N - m}{N - 1}$: 0.998 for $m = 1024$ and the fit's $N \approx 502\,000$ rows, no real difference. So a batch of 1024 gives an estimate whose standard deviation is $1/32$ of one row's, at about 1/500th of the cost of a full pass over the released network's half a million rows. $m = 1$ is *stochastic gradient descent* (SGD) in the strict sense; "SGD" usually means mini-batches too. In practice the rows are shuffled once per *epoch*, a full pass over the training data, and cut into consecutive batches: an epoch of $N$ rows is $\lceil N/m \rceil$ steps.

**Adam.** Adam keeps, for every parameter, a running mean of its gradient, $m_t$, and of its squared gradient, $v_t$. (These $m_t$ and $v_t$ are Adam's own; in this subsection only, $m$ without an index is still the batch size.) With the gradient $g_t$ of step $t$, and starting from $m_0 = v_0 = 0$:

$$
\begin{aligned}
m_t &= \beta_1 m_{t-1} + (1 - \beta_1)\, g_t, & v_t &= \beta_2 v_{t-1} + (1 - \beta_2)\, g_t^2, \\
\hat{m}_t &= \frac{m_t}{1 - \beta_1^t}, & \hat{v}_t &= \frac{v_t}{1 - \beta_2^t}, \\
\theta_t &= \theta_{t-1} - \eta\, \frac{\hat{m}_t}{\sqrt{\hat{v}_t} + \epsilon} .
\end{aligned}
$$

The usual constants, which the project's trainer leaves unchanged, are $\beta_1 = 0.9$, $\beta_2 = 0.999$ and $\epsilon = 10^{-8}$.

- $m_t$ is *momentum*: an exponentially weighted average of past gradients, which keeps the direction when they agree and cancels noise when they do not.
- $v_t$ estimates the gradient's typical square; dividing by $\sqrt{\hat v_t}$ makes the step size roughly independent of the gradient's scale.
- The *bias corrections* undo the start at zero: $m_1 = (1 - \beta_1) g_1$ is ten times too small, and dividing by $1 - \beta_1^1 = 0.1$ restores it. At every step $m_t$ is a weighted sum of the gradients so far whose weights add up to $1 - \beta_1^t$, so dividing by $1 - \beta_1^t$ makes it a true weighted average; likewise for $v_t$ ([solution 5.10](solutions/05-neural-networks.md#exercise-510) unrolls the recursion). As $\beta^t \to 0$ the corrections fade.

**A worked step.** Take one parameter $\theta$, the output weight $o_1$ of the tiny network, whose gradient was $g_1 = -0.3775$, and a learning rate of $10^{-3}$ (`worked.py` example 5.6). Below, $m_t$ and $v_t$ are Adam's averages, not network weights.

- Step 1: $m_1 = 0.1 \times (-0.3775) = -0.037750$, $v_1 = 0.001 \times 0.3775^2 = 0.00014251$; corrected, $\hat m_1 = -0.3775$ and $\hat v_1 = 0.142506$. The change is $-10^{-3} \times (-0.3775) / (\sqrt{0.142506} + 10^{-8}) = +0.001000$. On its first step Adam moves a parameter by $\eta\,\lvert g_1 \rvert / (\lvert g_1 \rvert + \epsilon)$ against its gradient (exercise 5.10): almost exactly the learning rate whenever $\lvert g_1 \rvert \gg \epsilon$, whatever the gradient's size. A parameter whose gradient is zero, such as $o_2$ of the tiny network, does not move.
- Step 2, with a gradient ten times smaller, $g_2 = -0.03775$: $m_2 = 0.9 \times (-0.037750) + 0.1 \times (-0.03775) = -0.037750$, $v_2 = 0.00014379$, $\hat m_2 = -0.1987$, $\hat v_2 = 0.071930$, and the change is $+0.000741$. The momentum keeps the step large although the new gradient is small.
- Plain gradient descent at the same rate would have moved $\theta$ by $+0.000378$ on the first step.

**Weight decay inside Adam.** PyTorch's Adam with a `weight_decay` of $\lambda'$ adds $\lambda' \theta$ to the gradient before the update, which is the gradient of an extra loss term $\frac{\lambda'}{2} \lVert \theta \rVert^2$: L2 regularisation ([chapter 4](04-supervised-learning.md#462-the-mathematics-a-decomposition-and-a-penalty)) on the chosen parameters. Section 5.7 returns to it.

### 5.5.3 Case study: the settings of the fit

**The question.** Which optimiser, batch size and number of epochs did the project use?

**The method.** The specification fixed them before the first run: Adam, learning rate $10^{-3}$, batches of 1024, at most 30 epochs, and the epoch with the lowest held-out log-loss is written. These are common defaults for a small network.

Excerpt: `learn/train_mlp.py@84a9a61:281-282`

```python
    opt = torch.optim.Adam([{"params": decay, "weight_decay": DECAY}, {"params": rest, "weight_decay": 0.0}], lr=LR)
    gen = torch.Generator().manual_seed(iteration)
```

1. Adam on two groups of parameters: the network's weight matrices (`decay`) with a weight decay of `DECAY` = $10^{-4}$, and everything else (`rest`: the linear part's weights and biases, the network's biases) without it. The learning rate `LR` is $10^{-3}$. $\beta_1$, $\beta_2$ and $\epsilon$ are not given, so PyTorch's defaults apply.
2. A random-number generator for the shuffling, seeded with the iteration number (section 5.9).

Excerpt: `learn/train_mlp.py@84a9a61:297-317`

```python
    best, best_epoch, best_state = held_loss(), 0, snapshot()
    curve = [best]
    best_extra = held_extra() if use_extra else None
    for epoch in range(1, epochs + 1):
        order = torch.randperm(n, generator=gen)
        for k in range(0, n, BATCH):
            at = order[k : k + BATCH]
            opt.zero_grad()
            if use_extra:
                z, out = model.both(ts[at], tx[at])
                loss = mean_loss(z, ty[at]) + lam * extra_losses(out, tc[at], tl[at]).mean() + l2 / (2 * n) * model.penalty()
            else:
                loss = mean_loss(model(ts[at], tx[at]), ty[at]) + l2 / (2 * n) * model.penalty()
            loss.backward()
            opt.step()
        now = held_loss()
        curve.append(now)
        if now < best or len(hy) == 0:
            best, best_epoch, best_state = now, epoch, snapshot()
            best_extra = held_extra() if use_extra else None
    model.load_state_dict(best_state)
```

| Lines | What they do |
|---|---|
| 1–3 | Measure the start model's held-out loss and keep it as the best so far (epoch 0). Line 3, and lines 9–11 below, concern the extra targets of [chapter 8](08-diagnosing-a-model.md#86-auxiliary-extra-training-targets), unused here. |
| 4–7 | Each epoch: a random permutation of the `n` training rows ($N$ in the text) from the seeded generator, cut into batches of `BATCH` = 1024. `ts`, `tx`, `ty` are the training rows' seal states, features and labels. |
| 8 | Clear the previous step's gradients (PyTorch accumulates them). |
| 12–15 | The batch loss (mean log-loss plus the linear part's L2, section 5.7), backpropagation, one Adam step. |
| 16–20 | After each epoch, the held-out log-loss; if it is the best so far (or there are no held-out labels, `len(hy) == 0`), keep the epoch and a copy of all parameters. |
| 21 | At the end, restore the parameters of the best epoch. |

**The result.** The released network's fit used the rows of three iterations of self-play, 13 816 games and 557 749 positions, of which about 10% of the games were held out. (The log counts only games that gave rows; the held-out games are picked by a fixed hash of each game's seed, the *seed hash*, so the same games are always held out.) That leaves about 501 974 training rows, so about 491 batches per epoch and about 14 730 Adam steps in 30 epochs (`worked.py` example 5.7; approximate, because the held-out share depends on which games the seed hash picked). The best held-out loss came at epoch 26. In the project's first test of the tools, on 500-game iterations, a fit took about 4 seconds. A network this small needs no graphics card; [chapter 6](06-self-play.md#67-the-compute-budget-of-training) accounts for the compute.

**What it means.** Default Adam trained the model without trouble; the hard parts, what data to train on and how to tell a better model from a worse one, are [chapter 6](06-self-play.md)'s.

## 5.6 Initialisation, standardisation and a start that plays like a known model

### 5.6.1 Intuition: identical twins never disagree

If every hidden unit started with the same weights, they would compute the same thing, receive the same error signal and change alike at every step: 64 units would be worth one. So hidden weights start *random*, at a scale chosen so that a unit's input sum is neither huge nor negligible.

The project added one twist: its output layer starts at exactly zero, so the model starts as precisely the linear model beside it, like an apprentice who watches before speaking.

### 5.6.2 The mathematics: symmetry, scale and folding

**Symmetry.** Suppose units $j$ and $j'$ have equal incoming weights, equal biases and equal output weights. Then $u_j = u_{j'}$ on every input, so $h_j = h_{j'}$, and by the formulas of section 5.4.2 $\delta_{u_j} = \delta_z W^{(2)}_j \mathbf{1}[u_j > 0] = \delta_{u_{j'}}$. Their gradients are equal, so after the update their weights are equal again, and by induction at every step. Random initialisation breaks this symmetry.

**Zero output layer, random hidden layer.** The project starts the output layer at $\mathbf{W}^{(2)} = \mathbf{0}$, $b^{(2)} = 0$. At the first step $\delta_{u_j} = \delta_z W^{(2)}_j \mathbf{1}[u_j > 0] = 0$, so the hidden weights get no gradient from the loss. (The weight decay of section 5.7.2 still gives each a gradient $10^{-4}\theta$, so Adam's first step moves each about $\eta = 10^{-3}$ towards zero: a slight shrinking that carries nothing from the data.) But $\partial L / \partial W^{(2)}_j = \delta_z h_j$ is not zero, because the random hidden layer gives non-zero $h_j$ that differ from unit to unit. So the output weights receive different gradients, and once they are non-zero, the hidden units' different activations give them different error signals: the symmetry is broken by the random hidden layer. (Had the hidden layer also started at zero, every $u_j$ and $h_j$ would be 0, and so would every gradient of the network except the output bias's, $\partial L / \partial b^{(2)} = \delta_z$ (the ReLU's derivative is $\mathbf{1}[0 > 0] = 0$ there). The network could learn only a constant, which the linear part's biases already provide.)

**Scale.** A common default draws each weight of a layer with $n$ inputs uniformly from $[-1/\sqrt{n}, 1/\sqrt{n}]$. A uniform variable on $[-a, a]$ has variance $a^2/3$, so each weight has variance $1/(3n)$. If the $n$ inputs are independent with mean 0 and variance 1, and the weights are drawn independently of each other and of the inputs, each term $W_{jk} a_k$ has mean $\mathbb{E}[W_{jk}]\,\mathbb{E}[a_k] = 0$ and variance $\mathbb{E}[W_{jk}^2]\,\mathbb{E}[a_k^2] = \frac{1}{3n}$. The terms are independent, so their variances add: the sum $\sum_k W_{jk} a_k$ has variance $n \times \frac{1}{3n} = \frac{1}{3}$, whatever $n$ is: the scale of a unit's input does not grow with the number of inputs. For the project's first layer, $n = 19$: the bound is $1/\sqrt{19} = 0.2294$, a weight's variance $1/57 = 0.0175$, and the sum's variance $19/57 = 0.3333$ (`worked.py` example 5.8). (Deep ReLU networks usually use the *He initialisation*, variance $2/n$, because ReLU zeroes about half of the units.)

**Standardisation.** The variance argument assumes inputs of about unit size. The project's raw features are not: `space` runs to 255 and `k_own` only to 3. So the trainer *standardises* each feature, $a_k = (x_k - \mu_k)/\sigma_k$, with the mean $\mu_k$ and standard deviation $\sigma_k$ of the training rows (a subscripted $\sigma_k$ is a standard deviation; $\sigma(z)$ with an argument stays the sigmoid; [chapter 4](04-supervised-learning.md#44-feature-scaling) explains why scaling also speeds up gradient descent).

**Folding the scaling into the weights.** The engine should not have to standardise. Since a unit's sum is linear in its inputs, the scaling can be moved into its weights and bias:

$$
b_j + \sum_k W_{jk} \frac{x_k - \mu_k}{\sigma_k} = \underbrace{\left(b_j - \sum_k W_{jk} \frac{\mu_k}{\sigma_k}\right)}_{b'_j} + \sum_k \underbrace{\frac{W_{jk}}{\sigma_k}}_{W'_{jk}} x_k .
$$

So the exported first layer has weights $W'_{jk} = W_{jk}/\sigma_k$ and biases $b'_j = b_j - \sum_k W_{jk} \mu_k / \sigma_k$, and it gives the same sums on raw features. A one-number example (`worked.py` example 5.9): a standardised weight of 0.5 on a feature with mean 4 and standard deviation 2, and a bias of 0.1, become a raw weight $0.5/2 = 0.25$ and a raw bias $0.1 - 0.5 \times 4/2 = -0.9$. At $x = 7$ both give $0.1 + 0.5 \times (7 - 4)/2 = -0.9 + 0.25 \times 7 = 0.85$. A folded bias absorbs the features' means, which is how a first-layer bias such as unit 44's 4.2012 in section 5.3.3 can be large.

### 5.6.3 Case study: the start models and the export

**The question.** How does the project start its network, and how does a model trained on standardised features become a file that takes raw ones?

**The method.** Each training run starts from a *start model*, written once by `learn/mlp.py start` (`learn/mlp.py`, lines 132–146). Its hidden weights and biases are drawn uniformly from $[-1/\sqrt{n}, 1/\sqrt{n}]$ with a seeded generator, as in section 5.6.2; because the file takes raw features, the first layer's weights are also divided by rough spreads of the features (from 1 to 100), so that a random unit sees inputs of about unit size. The output layer is zero. The released network's run started from the *variant from zero*, whose linear weights are 0 too, so its first games are played by a search whose leaves all look equal. The hidden layer is random all the same, because "ReLU units that all start equal never become different" (the specification), but with the output layer at zero it never changes play.

Every fit starts again from the start model's linear part, a *fresh* random hidden layer drawn by PyTorch (its default draws from the same interval $\pm 1/\sqrt{n}$) from a seed equal to the iteration number, in the standardised space, and an output layer of 0. Starting each fit from the same place, not from the previous champion, makes a model depend only on its data and its seed (section 5.9).

At the end of a fit, `export` writes the model over raw features:

Excerpt: `learn/train_mlp.py@84a9a61:214-230`

```python
    def export(self, round_to: bool = True) -> tuple[dict, list]:
        """(sets, layers) over raw features: the scaling folded back (N1, N4)."""
        r = train.tidy if round_to else float
        with torch.no_grad():
            w = (self.v * self.live / self.sd_s + self.fixed).numpy()
            b = (self.bias - (self.v * self.live / self.sd_s * self.mu_s).sum(1)).numpy()
            sets = {s: {"bias": r(b[k]), "weights": [r(v) for v in w[k]]} for k, s in enumerate(STATES)}
            layers = []
            for k, layer in enumerate(self.layers):
                lw, lb = layer.weight.numpy().copy(), layer.bias.numpy().copy()
                if k == 0:
                    n = mlp.FEATURE_COUNT
                    sd, mu = self.sd.numpy(), self.mu.numpy()
                    lb = lb - lw[:, :n] @ (mu / sd)
                    lw[:, :n] = lw[:, :n] / sd
                layers.append({"weights": [[r(v) for v in row] for row in lw], "bias": [r(v) for v in lb]})
        return sets, layers
```

| Lines | What they do |
|---|---|
| 3–4 | Round every number to ten significant digits (`train.tidy`), so the file is the same text on every machine; no gradients are needed. |
| 5–7 | The linear part, folded per seal state: raw weight $\tilde w_k/\sigma_k$, where $\tilde w$ is the standardised weight (the code's `v`, times `live`, 0 for a feature that does not vary), plus `fixed` (raw weights kept from the start model by a seal state without training rows); raw bias $b - \sum_k \tilde w_k \mu_k/\sigma_k$. The suffix `_s` marks per-seal-state means and spreads; `mu` and `sd` are the network's, over all rows; `.sum(1)` sums each row. |
| 9–15 | For each layer, copy its weights and biases; for the first only, fold the standardisation of the 15 feature columns, $b' = b - W(\mu/\sigma)$, then $W' = W/\sigma$ (section 5.6.2). The seal columns are left alone. |
| 16 | Write the layer as rows of weights and a bias list. |

**The result.** Tests check that the file's logits equal the trainer's (`test_the_fold_gives_the_torch_logits`) and that a start with a zero output layer scores exactly its linear part (`test_a_start_with_output_0_scores_its_linear_part`).

**What it means.** Each run starts from a model whose play is known exactly, and the engine reads raw weights without knowing the trainer's scaling.

## 5.7 Regularisation and early stopping

### 5.7.1 Intuition: do not memorise the exam

A network with enough parameters can fit the noise of its training data ([chapter 4](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)'s *overfitting*): it learns that *this* position, which happened to be won, is a win. [Chapter 4](04-supervised-learning.md#45-training-validation-and-test-sets)'s remedies, a held-out set to detect it and a penalty on large weights to discourage it, apply to networks too, with a third: stop early. When the held-out loss stops falling, keep the model from that moment.

### 5.7.2 The mathematics: weight decay and early stopping

**L2 on the linear part.** [Chapter 4](04-supervised-learning.md#433-case-study-how-the-projects-trainer-fits) fits the linear model by minimising the *summed* log-loss plus $\frac{\lambda}{2} \lVert \tilde{\mathbf{w}} \rVert^2$ on the standardised weights $\tilde{\mathbf{w}}$ (the code's `v`), with $\lambda = 10$. The network's trainer works with the *mean* loss of a batch. Dividing the whole objective by the number $N$ of training rows (the code's `n`) does not move its minimum:

$$
\frac{1}{N}\left(\sum_{i=1}^{N} \ell_i + \frac{\lambda}{2} \lVert \tilde{\mathbf{w}} \rVert^2\right) = \frac{1}{N}\sum_{i=1}^{N} \ell_i + \frac{\lambda}{2N} \lVert \tilde{\mathbf{w}} \rVert^2 .
$$

The training step works on a batch, with objective $\frac{1}{m} \sum_{i \in B} \ell_i + \frac{\lambda}{2N} \lVert \tilde{\mathbf{w}} \rVert^2$. A random batch's mean is an unbiased estimate of the mean over all $N$ rows (section 5.5.2), so the expected batch objective is exactly the divided objective above. The penalty is therefore divided by $N$, not by the batch size $m$; with $\lambda/(2m)$ it would be $N/m \approx 490$ times too strong. That is why the training step of section 5.5.3 adds `l2 / (2 * n) * model.penalty()` to the batch's mean loss: the same L2 as the linear model, on the scale of a mean.

**Weight decay on the network.** For the network's weight matrices the trainer uses Adam's `weight_decay` of $10^{-4}$, which adds $10^{-4} \theta$ to each weight's gradient (section 5.5.2): a steady pull towards zero, opposed by the data's gradient. A weight whose input never varies has nothing opposing the pull. With Adam such a weight first steps towards zero by about $\eta$ per step; once its gradient is small next to the larger gradients Adam remembers in $v_t$, its step becomes proportional to its size, and it shrinks geometrically (exercise 5.8). The biases are not decayed, as is usual.

**Early stopping.** Let $L_{\text{held}}(e)$ be the held-out loss after epoch $e$, with $e = 0$ the start. Early stopping keeps the parameters of $e^* = \arg\min_e L_{\text{held}}(e)$. It regularises because the parameters move away from the simple start a little each epoch, and stopping limits how far, much as a penalty would. The chosen epoch is itself fitted to the held-out data, so its held-out loss is slightly optimistic; an untouched *test set* ([chapter 4](04-supervised-learning.md#452-the-mathematics-held-out-estimates-cross-validation-and-leakage)) gives an unbiased estimate.

**A scale for the loss.** A model that always says $p = 1/2$ has log-loss $\ln 2 = 0.6931$ on every row. The released network's held-out log-loss, 0.6325, is 8.7% lower (`worked.py` example 5.10). That is small because the label is the result of a whole game played afterwards, much of which the position does not decide. [Chapter 8](08-diagnosing-a-model.md#81-label-noise-and-the-noise-ceiling) studies how much of this noise is irreducible.

### 5.7.3 Case study: the training log of the from-scratch run

**The question.** Did the network overfit? Did early stopping do anything? And did the held-out loss pick the best model?

**The method.** The trainer writes one line per iteration to `learn/runs/mlp-a/log.csv`: the number of games and rows, the training and held-out log-loss, the epoch chosen and the length of the network's weight vector.

**The result.** Over the run's 23 iterations (0–22) the chosen epoch was between 24 and 30 of 30, and 26 for the released network. The training and held-out losses stay close: for the released network 0.62789 on the training rows and 0.63251 on the held-out games. With 1409 parameters and half a million rows there is little room to memorise. The log keeps only the chosen epoch, not the whole curve, so it does not show how much early stopping changed.

The held-out loss did *not* pick the released network. By held-out loss the best fits were iterations 5 and 6 (0.62054 and 0.62095); the released iteration 8 is worse, 0.63251, as are nine other iterations. The research record explains why this says little: after iteration 6 the window of three iterations holds the games of stronger champions, which are harder to predict. A loss is comparable only on the same data, and each iteration's held-out games are new. The project chose its model by playing it (section 5.10 and [chapter 6](06-self-play.md#64-the-acceptance-gate-and-the-champion)).

One more thing in the file is worth seeing. The linear weight of *mobility* is exactly 0.0 in all four seal states, and its 64 first-layer weights are all smaller than $10^{-270}$ in size. In the training rows, mobility never varied: at the start of a move it is always 7, except on the empty board, which is not among the rows (exercise 5.8 asks you to prove why). Exercise 5.8 explains, with section 5.7.2, why that leaves the linear weight exactly 0 and the network's weights tiny.

> [!WARNING]
> **Pitfall: the loss is not the goal.** The held-out log-loss measures how well a model predicts *its own window's* games, so across iterations a lower loss is not a stronger bot. Measure strength by matches, as [chapter 3](03-measuring-strength.md) teaches.

## 5.8 Exporting the model and the cost of a forward pass

### 5.8.1 Intuition: translating the recipe

The network is trained in Python but plays inside the Haskell engine, at every leaf of a search that visits tens of thousands of positions per second. So the model is *exported* as plain numbers to a file, from which a Haskell module is generated, and a forward pass is written by hand in Haskell. Two questions follow, as for [chapter 0](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules)'s two engines: is the translation faithful, and is it fast enough?

### 5.8.2 The mathematics: work per leaf

A forward pass of an MLP costs about one multiply-add per weight. For the 19 → 64 → 1 network that is $19 \times 64 + 64 = 1280$ multiplications, plus 15 for the linear part. The one-hot shortcut of section 5.3.2 saves the multiplications by the three zero seal inputs and replaces the fourth by an addition: $15 \times 64 + 64 = 1024$ multiplications (`worked.py` example 5.2). Either is small next to computing the features, which needs goal-access searches and flood fills on the board.

What matters to the search is the cost per *node*: a search on the clock examines as many nodes as it can in its time ([section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)), so a dearer evaluation means fewer nodes. If a node costs $t$ microseconds, the search examines $10^6 / t$ nodes per second.

### 5.8.3 Case study: the leaf cost, and the forward pass in Haskell

**The question.** Before paying for training, would a network at every leaf slow the search too much? The bar, fixed in advance: an MLP search costing more than 1.5 times the linear one per 200 000 nodes goes to the owner.

**The method.** `bot-tune leafcost --nodes 200000` searched 64 positions (every 8th complete move of 10 games) with each evaluation at the leaves, on one otherwise idle core. The networks were start models with random hidden layers and a random non-zero output layer, so that their cost and their effect on the tree were real.

**The result.**

| Leaf evaluation | µs per call | µs per node | nodes per second |
|---|---|---|---|
| the linear loop's last champion | 13.7 | 9.24 | 108 000 |
| the first linear learned evaluation | 13.7 | 11.72 | 85 000 |
| MLP 19 → 64 → 1 | 17.5 | 13.26 | 75 000 |
| MLP 19 → 32 → 32 → 1 (the fallback) | 18.3 | 10.66 | 94 000 |

A call with the network costs $17.5 / 13.7 = 1.28$ times a linear call: the network adds 3.8 µs (`worked.py` example 5.11). (A node costs less than a call because not every node calls the evaluation.) Per node, the network's search costs $13.26 / 11.72 = 1.13$ times that of its twin, the same linear weights without a network (the random network also changes the tree somewhat): the "about 13% dearer" of the project's README. Against the linear loop's last champion, whose weights lead to a different tree, it is 1.43 times (the record's ratio of the seconds per 200 000 nodes, 2.65 against 1.85). At 13.26 µs per node the search examines $10^6 / 13.26 = 75 415$ nodes per second, the table's 75 000. All are below the bar of 1.5, so training went ahead. These start models were measured on 2026-12-05, before the speed work of [chapter 10](10-speed-is-strength.md); the released network costs the same multiplications, and today's engine is faster ([chapter 1](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate)).

The first version was too slow: a forward pass over Haskell's ordinary linked lists cost 23 µs per call. Rewritten with strict loops over *unboxed vectors* (arrays of raw machine numbers) and compiled with full optimisation, the network's part fell to about 4 µs.

**The code.** The engine keeps two forward passes: a plain reference, and a fast version that must give the same numbers bit for bit. The reference is the clearest:

Excerpt: `src/PaperSoccer/Learned.hs@84a9a61:266-286`

```haskell
netOutputReference :: Net -> SealState -> [Int] -> Double
netOutputReference (Net layers) s xs = go layers (referenceInput s xs)
  where
    go [l] h = dot l 0 h
    go (l : ls) h = go ls (VU.generate (VU.length (lyBias l)) (\i -> max 0 (dot l i h)))
    go [] _ = 0 -- never: 'decodeModel' requires an output layer

-- | The first layer's input as the reference builds it: the features, then
-- the seal state one hot (N1).
referenceInput :: SealState -> [Int] -> VU.Vector Double
referenceInput s xs = VU.fromListN netInputCount (map fromIntegral xs <> replicate (length sealStates) 0) VU.// [(featureCount + sealIndex s, 1)]

-- | Output i of a layer: its bias plus row i of the weights times the input.
dot :: Layer -> Int -> VU.Vector Double -> Double
dot (Layer n w b) i h = loop 0 (VU.unsafeIndex b i)
  where
    base = i * n
    loop !j !acc
      | j >= n = acc
      | otherwise = loop (j + 1) (acc + VU.unsafeIndex w (base + j) * VU.unsafeIndex h j)
{-# INLINE dot #-}
```

| Lines | What they do |
|---|---|
| 1–2 | The network's output. `(Net layers)` unpacks the list of layers; `go` runs through them from the 19 inputs. `VU` is the library of unboxed vectors (`Data.Vector.Unboxed`). |
| 4 | The last layer (a one-element list `[l]`): its output 0, the network's single output. |
| 5 | Any other layer: each unit's sum through `max 0` (ReLU), into a new vector (`VU.generate k f` builds a vector of length `k` whose element `i` is `f i`); then the remaining layers `ls`. |
| 6 | No layers: cannot happen for a file the engine accepted. |
| 10–11 | The 19 inputs (`netInputCount`): `VU.fromListN` makes a vector of the features as `Double`s followed by four zeros (`<>` joins two lists, `replicate 4 0` is four zeros); `VU.//` then sets element `featureCount + sealIndex s` to 1, where `sealIndex` numbers the seal states 0–3. |
| 14–17 | `dot l i h`, unit `i` of layer `l`. The pattern `(Layer n w b)` names the layer's fields: its number of inputs `n`, its weights `w` and its biases `b` (`lyBias` in line 5 is the field `b`). Start at bias `i`; the weights are row `i`, stored from position `i * n` of the one flat vector `w`. |
| 18–20 | Loop over the inputs `j = 0 … n-1`, adding weight times input to `acc`. The `!` marks make the loop *strict* ([Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)); `unsafeIndex` reads without a bounds check, safe because the shapes were checked at load time. |
| 21 | Ask the compiler to inline `dot` into its callers. |

The fast version, `netOutput`, does the same sums in the same order but skips the one-hot input (a first-layer unit adds its seal weight, as in section 5.3.2) and computes the output as the hidden units are produced, storing no hidden vector. Property tests check that the two agree bit for bit on random networks and inputs, and on the shipped networks; another test checks the Haskell pass against the numpy reference on 200 committed feature vectors per fixture model, to within $10^{-9}$ (relative to the logit's size when it exceeds 1).

**What it means.** The network is cheap because it is small and reads features already computed for the linear part. The lesson: measure the cost before paying for training, against a bar fixed in advance, and test the fast version against a slow reference.

## 5.9 Floating-point determinism

### 5.9.1 Intuition: the order of the sums

On paper, $a + b + c$ is the same whichever pair you add first. On a computer it is not always: every floating-point addition rounds its result, and rounding at different moments gives different answers. Two training runs that add in a different order (another number of threads, another library, another shuffle) give models that differ in the last digits, and after thousands of steps in more.

### 5.9.2 The mathematics: rounding, association and signed zeros

A `Double` (IEEE 754 double precision) stores a number as a sign, a 53-bit significand and an exponent. Each arithmetic result is rounded to the nearest such number, with a relative error of at most $2^{-53} \approx 1.1 \times 10^{-16}$. Addition is commutative ($a + b = b + a$ exactly) but not associative. Two examples (`worked.py` example 5.12):

| Expression | Result |
|---|---|
| $(0.1 + 0.2) + 0.3$ | 0.6000000000000001 |
| $0.1 + (0.2 + 0.3)$ | 0.6 |
| $(10^{16} + 1) - 10^{16}$ | 0.0 |
| $(10^{16} - 10^{16}) + 1$ | 1.0 |

In the first pair, $0.1 + 0.2$ rounds up and the error survives. In the second, $2^{53} < 10^{16} < 2^{54}$, so numbers near $10^{16}$ have 53 significant bits spread over 54 bits of magnitude: their spacing is $2^{54-53} = 2$. The exact sum $10^{16} + 1$ lies halfway between the neighbouring doubles $10^{16}$ and $10^{16} + 2$, and IEEE 754 breaks such ties towards the neighbour whose last significand bit is 0 (*round half to even*), here $10^{16}$: the 1 is lost. A long sum therefore depends on the order of its terms, and a parallel sum, which adds partial sums from several threads, can depend on the number of threads.

There is also a *signed zero*: IEEE 754 has both $+0$ and $-0$, equal when compared but distinguishable (for example $1/{+0} = +\infty$ and $1/{-0} = -\infty$). $w \times 0$ is $-0$ when $w < 0$. $\max(0, x)$ for $x = -0$ may return either zero, depending on how the function compares, and so on the order of its arguments.

**Determinism** here means: the same inputs give the same bits. Seeds fix the random choices ([section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)); the order of the sums must be fixed too.

### 5.9.3 Case study: the same data gives the same model

**The question.** The specification required that training on the same window twice gives the same bytes. Why, and how?

**Why.** A self-play run is a chain: each model plays the games from which the next is trained. Without reproducible fits nobody can rebuild a model from the data and seeds, or tell a change of method from noise in the arithmetic.

**The method.** The trainer fixes every source of variation it can:

Excerpt: `learn/train_mlp.py@84a9a61:258-259`

```python
    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
```

1. One thread, so every sum is done in one fixed order.
2. Ask PyTorch to refuse any operation that has no deterministic implementation, rather than silently use one.

Beyond these lines, the linear-algebra libraries are limited to one thread before they load; the hidden layer's start and the shuffles come from generators seeded with the iteration; the rows are sorted by their game's seed, so the order in which files were read does not matter; all arithmetic is 64-bit; and the exported numbers are rounded to ten significant digits. A test (`test_two_runs_give_the_same_bytes`) trains twice, once on the rows split over files in another order, and compares the files byte for byte. The README states the result: "the same data gives the same model, byte for byte".

**In the engine.** The fast forward pass had to give exactly the reference's bits, because the project's speed work checked that a faster engine plays exactly the same moves ([chapter 10](10-speed-is-strength.md#104-optimisation-that-keeps-behaviour)). The comment above `netOutput` gives the argument. Every sum keeps the reference's order. The shortcut that adds the seal weight $w_s$ instead of four one-hot products $w_k \times 0$ and $w_s \times 1$ is exact: each $w_k \times 0$ is a signed zero, and adding a zero to a non-zero sum leaves it unchanged, while $w_s \times 1 = w_s$ exactly. (The comment also covers the corner cases: a zero sum before $w_s$ is absorbed when $w_s \neq 0$, and a sum that cancels to zero at $w_s$ is $+0$, which later zeros keep.) Only when $w_s$ is itself zero could the sign of a zero differ, so such a unit takes the reference path. Even the ReLU is written `max 0 v`, with its arguments in the reference's order, because for zeros of opposite sign the result of `max` depends on the order.

**What it means.** Reproducibility cost a single thread and an argument about signed zeros.

> [!WARNING]
> **Pitfall: a seed is not enough.** A seed fixes the random numbers, not the order of the arithmetic: runs on 8 threads and on 1, with the same seed, can give different models. Fix the threads, the library versions and the order of the data too, and test by running twice.

## 5.10 What the network bought

### 5.10.1 Intuition: more capacity on the same information

The network saw nothing the linear model did not. If it played better, it was because it could combine the same information in ways a weighted sum cannot: an experiment on capacity alone.

### 5.10.2 The mathematics: nested models

The model class of section 5.2.3 contains the linear model: a network whose weights are all zero *is* its linear part, with the same loss and no extra penalty. So the network with the lowest possible training loss is never worse on that loss than the best linear model. A fit need not find that network: its loss is not convex in the weights, Adam stops wherever its steps lead, and early stopping chooses the epoch. And even the best network can play worse: the loss is only a proxy for strength (section 5.7.3), a larger model can overfit ([chapter 4](04-supervised-learning.md#46-overfitting-the-biasvariance-trade-off-and-l2-regularisation)), and in self-play each model chooses the games its successor learns from ([chapter 6](06-self-play.md#63-self-play-and-the-generation-loop)). So the comparison is made in matches, with intervals ([chapter 3](03-measuring-strength.md#32-elo-and-the-expected-score)).

### 5.10.3 Case study: the final tournament of the networks

**The question.** Does a network on the same 15 features beat the linear models, and by how much?

**The method.** The from-scratch run (`mlp-a`) trained by the self-play of section 5.1.3, with 5 000 games per iteration at 10 000 nodes per move; a new model became champion only if it won at least 55% of a 100-game match. A second run (`mlp-b`) started from the first linear learned evaluation's weights. The released network is the champion of iteration 8 of the from-scratch run (counted from 0), after about 45 000 games. In a *control match* against a fixed panel of five bots (60 games each, rated on the scale of the project's reference tournament, on which the guard-only bot is 0) it rated +412 (95% interval +359 to +467), the best of the run's champions measured (iteration 1 had +332, iteration 16 +298), against +282 for the best champion of the linear loop and +314 for the first linear learned evaluation (these two measured against three of the five panel bots).

The verdict came from a final tournament: ten bots in 16 740 games by node count (200 000 nodes per move) on 186 openings, and six of them in 2 850 counted games on the one-second clock, rated by Elo with bootstrap intervals over the openings' seeds ([chapter 3](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)).

**The result.**

| Bot | Elo by node count | Elo on the 1 s clock |
|---|---|---|
| the released network (from scratch) | +403 (+384 to +422) | +283 (+251 to +321) |
| the first linear learned evaluation | +297 (+280 to +315) | +167 (+137 to +198) |
| the linear loop's last champion | +274 (+255 to +294) | +166 (+138 to +198) |
| level 4, the goal-access search | +219 (+204 to +237) | |

The two columns have different zero points (the guard-only bot by node count, the trap-aware search on the clock), so compare within a column. The difference that answers the question:

| | by node count | on the 1 s clock |
|---|---|---|
| released network − first linear learned evaluation | **+106** (+88 to +123) | **+116** (+84 to +151) |
| released network − network from the linear weights | −2 (−21 to +15) | +11 (−14 to +36) |

**What it means.** The network gained about 110 Elo over the best linear model, with intervals far from zero, by node count and on the clock. The clock column includes the dearer leaf (section 5.8.3), which "cost it nothing measurable". The research record concludes: "The linear models' plateau was a limit of the linear form, not of the features." The two networks cannot be told apart. On 2026-12-07 the released network became level 5.

What it does not mean: that a network is always worth it, or that 64 units is the right width (one shape, one game); nor that training longer helps: the from-scratch run went on to iteration 22, and its later champions measured, iterations 10 and 16 (+337 and +298), were weaker. [Chapter 6](06-self-play.md#653-case-study-the-fall-of-the-networks-run) tells why a self-play loop can go backwards.

## Key takeaways

- One weighted sum cannot represent interactions such as XOR; a hidden layer of non-linear units can. Without activations, layers collapse into one.
- The released model is a linear part plus a 19 → 64 → 1 ReLU network, 1409 parameters. On the running example it gives the bot 7%.
- Backpropagation is the chain rule run backwards; the error at the logit is $p - y$, and an inactive ReLU passes no gradient. Check it with finite differences.
- Mini-batches give a cheap, unbiased gradient; Adam adds momentum and per-parameter step sizes.
- Random hidden weights break symmetry; a zero output layer makes every fit start as its linear part; the standardisation is folded into the first layer.
- Held-out losses compare fits only on the same data; the released network was chosen by matches.
- The network makes a search node about 13% dearer, under a bar fixed before training.
- The same data gives the same model only if every sum is done in the same order.
- On the same features the network finished about 110 Elo above the best linear model: the linear plateau was a limit of the model's form.

## Exercises

### Check yourself

**Exercise 5.1.** A colleague proposes a "deep" model: three layers of weighted sums, with no activation function, to capture interactions between features. What does it compute?

<details><summary>Answer</summary>

One weighted sum. The composition of affine maps is affine: $\mathbf{W}_3(\mathbf{W}_2(\mathbf{W}_1 \mathbf{x} + \mathbf{b}_1) + \mathbf{b}_2) + \mathbf{b}_3 = (\mathbf{W}_3 \mathbf{W}_2 \mathbf{W}_1)\mathbf{x} + \text{const}$. It can represent no interaction that a single linear model cannot (section 5.2.2).

</details>

**Exercise 5.2.** The project's network starts every fit with its output layer at zero. Why does this not stop the hidden layer from learning?

<details><summary>Answer</summary>

At the first step the hidden weights get no gradient from the loss, since $\delta_{u_j} = \delta_z W^{(2)}_j \mathbf{1}[u_j > 0] = 0$. But the output weights do, $\partial L / \partial W^{(2)}_j = \delta_z h_j$, and these differ from unit to unit because the hidden layer is random. After one step the output weights are non-zero and different, so the hidden units receive different error signals from then on (section 5.6.2).

</details>

**Exercise 5.3.** On the running example, 28 of the 64 hidden units are inactive. If this position were a training row, what gradient would the first-layer weights of those 28 units receive from it?

<details><summary>Answer</summary>

Zero. For an inactive unit $\mathbf{1}[u_j > 0] = 0$, so $\delta_{u_j} = 0$ and every $\partial L / \partial W^{(1)}_{jk} = \delta_{u_j} a_k = 0$ (section 5.4.2). Their output weights also get zero gradient, since $h_j = 0$. Those units learn only from positions where they are active.

</details>

**Exercise 5.4.** By held-out log-loss, iterations 5 and 6 of the from-scratch run were better than iteration 8. Why did the project release iteration 8 anyway?

<details><summary>Answer</summary>

Because each iteration's held-out loss is measured on different games, from a different window of self-play; later windows hold stronger champions' games, which are harder to predict. A loss compares models only on the same data. The project measured strength by matches, and iteration 8 had the best control match of the run's champions and then tied with the other network at the top of the final tournament (sections 5.7.3 and 5.10.3).

</details>

**Exercise 5.5.** Why does the fast Haskell forward pass have to add its numbers in exactly the order of the reference, when the difference would be around $10^{-16}$?

<details><summary>Answer</summary>

Because the search turns the logit into a whole-number leaf score and compares scores to choose moves; a tiny difference can, rarely, change a rounding or a tie, and so a move, and then the whole game. The project's speed work checked that the faster engine plays exactly the same moves as the old one, and that check needs the same bits (section 5.9.3).

</details>

### Pen and paper

**Exercise 5.6.** The fallback shape of the network was 19 → 32 → 32 → 1. Count its parameters, with and without the four linear weight sets, and the multiplications of one forward pass, plain and with the one-hot shortcut of section 5.3.2. Compare with the 19 → 64 → 1 network, and with the measured cost per call in section 5.8.3.

**Exercise 5.7.** Repeat the worked backpropagation step of section 5.4.2 with the label $y = 0$ instead of $y = 1$ (same input and weights, $\eta = 0.5$). Give $\delta_z$, every gradient, the parameters after one step, and the new loss. Which parameters move, and in which direction? Then verify $\partial L / \partial w_{11}$ by a finite difference with step $10^{-3}$ (keep seven decimals in the two losses, or the difference drowns in rounding).

**Exercise 5.8.** Prove that the feature *mobility* (the number of legal passes from the ball) equals 7 in every position where a complete move starts, except the empty board at the start of the game. Use the rules of [section 0.2.2](00-preface-and-the-game.md#022-the-rules-precisely). Then explain, using the formulas of sections 5.4.2 and 5.7.2, why the released model's linear mobility weight is exactly 0 and its first-layer mobility weights are tiny but not zero. (The trainer replaces a zero spread by 1 when it standardises the network's inputs.) What does the exactly-zero weight tell you about the training rows?

**Exercise 5.9.** Write the fold of section 5.6.2 for a whole layer in matrix form: given $\mathbf{u} = \mathbf{W} \mathbf{D}^{-1} (\mathbf{x} - \boldsymbol{\mu}) + \mathbf{b}$, with $\mathbf{D} = \mathrm{diag}(\sigma_1, \dots, \sigma_{15})$, find $\mathbf{W}'$ and $\mathbf{b}'$ with $\mathbf{u} = \mathbf{W}' \mathbf{x} + \mathbf{b}'$, and match them to lines 14–15 of the `export` excerpt. What goes wrong if a feature has $\sigma_k = 0$, and what does the trainer do about it?

**Exercise 5.10.** Show that Adam's first update of a parameter has size $\eta \lvert g_1 \rvert / (\lvert g_1 \rvert + \epsilon)$, so that it is almost exactly $\eta$ for any gradient much larger than $\epsilon$. Then show that if the gradient is the same, $g$, at every step, every later update has the same size too. What does this mean for parameters whose gradients are tiny?

### With the code

**Exercise 5.11.** Using `learn/mlp.py` (Python 3 with numpy; under a second), compute the released network's logit on the running example in each of the four seal states, keeping the 15 features fixed:

```bash
for s in 0 1 2 3; do
  python3 learn/mlp.py logit learn/runs/mlp-a/models/it08.json $s 0 -2 7 5 9 0 0 7 15 3 0 6 0 156 0
done
```

Turn each logit into a probability. Which seal state is the real one, and which of the others are impossible with these feature values? Why must you be careful interpreting the network's output on them?

**Exercise 5.12.** Write a short Python script (numpy only) that loads `learn/runs/mlp-a/models/it08.json` with `mlp.check` and `mlp.logits` from `learn/mlp.py`, and on the running example (seal state 2, the features above) prints (a) the number of active hidden units, and (b) for each of the 15 features, the change in the logit when that feature alone is raised by 1. Which three features move the logit most? Is the network's response to a change in `k_own` trustworthy here? Then run `python3 learn/test_mlp.py` and say what its first test checks.

**Exercise 5.13.** Run the test that compares the Haskell forward pass with numpy (it needs the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine), or [chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)'s build command `cabal build lib:paper-soccer exe:bot-tune`; the first compilation takes about a minute). The option `-p '/forward pass/'` runs only the tests whose name, or whose group's name, contains "forward pass":

```bash
cabal test --test-options='-p "/forward pass/"'
```

Read `test/fixtures/mlp-1x64-logits.csv`: what does one row hold? Then, in the GHCi session of section 5.3.3, compare `netOutput` and `netOutputReference` (both exported by `PaperSoccer.Learned`) on the running example for the released network, `let Just net = mdNet Mlp.releaseModel`. Are they equal?

## Sources

| Claim | Source |
|---|---|
| The model, its inputs, size, fallback, no raw board, leaf score; the file format | `.ai/specs/2026-12-01-learned-eval-bot.md:212-246`, `.ai/specs/2026-12-01-learned-eval-bot.md:254`, `learn/mlp.py:11-17`, `src/PaperSoccer/Learned.hs:379-395` |
| About 1 400 parameters, 13% dearer per node, same data same model; promotion at 55% of 100 games; self-play settings | `README.md:95`, `README.md:100-102`, `.ai/specs/2026-12-01-learned-eval-bot.md:293-295` |
| The features, caps, seal states, space | `src/PaperSoccer/Features.hs:7-15`, `src/PaperSoccer/Features.hs:36-46`, `src/PaperSoccer/Features.hs:96-111`, `src/PaperSoccer/Bitboard.hs:734-742` |
| The released network is `it08.json`, level 5 | `docs/engine.md:53`, `src/PaperSoccer/Ladder.hs:393-395`, `src/PaperSoccer/Ladder.hs:428`, `src/PaperSoccer/Learned/Mlp.hs:333` |
| The running example: 148 passes, 185 moves, 15 safe; the owner won; chapter 2's features and seven paths | `test/fixtures/tactics.txt:3`, `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`; derived: chapter 2, [section 2.2.2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example) |
| Its seal state, features, logit and leaf | derived: GHCi session of section 5.3.3; `python3 learn/mlp.py logit …` |
| Every worked number (parameters, forward pass, unit 44 and its mobility weight, XOR, backpropagation, Adam, batches, initialisation, fold, ln 2, leaf-cost ratios, floating point) | derived: `worked.py` examples 5.1–5.12, on `learn/runs/mlp-a/models/it08.json` where needed |
| Batch 1024: 1/32, about 1/500 of a pass, 0.998, 490; the $2^{53}$ spacing, round half to even | derived: $\sqrt{1024}$, $1024/501\,974$, $(N - m)/(N - 1)$, $N/m$ with $N = 501\,974$; IEEE 754 |
| Adam's first step; decay at step 1 | derived: solution 5.10; `learn/train_mlp.py:281` |
| PyTorch: Adam's defaults, coupled weight decay, `nn.Linear`'s bound $1/\sqrt n$ | derived: PyTorch's documentation; `learn/train_mlp.py:281` sets only the rate and the decay |
| Fit settings, the trainer's model, loop, L2, optimiser, export, determinism | `learn/train_mlp.py:16-31`, `learn/train_mlp.py:63-64`, `learn/train_mlp.py:80`, `learn/train_mlp.py:152-176`, `learn/train_mlp.py:180-230`, `learn/train_mlp.py:258-259`, `learn/train_mlp.py:281-317`, `learn/train_mlp.py:336-337`, `.ai/specs/2026-12-01-learned-eval-bot.md:261-271` |
| Held-out games by seed hash; games with rows | `learn/train.py:11-12`, `learn/load.py:30` |
| The released fit and the other iterations | `learn/runs/mlp-a/log.csv:1-24` |
| Start models; the variant from zero; spreads 1 to 100 | `learn/mlp.py:43-45`, `learn/mlp.py:132-146`, `.ai/specs/2026-12-01-learned-eval-bot.md:276-278` |
| Tests of the trainer, the fixture and the forward passes | `learn/test_train_mlp.py:102`, `learn/test_train_mlp.py:124-146`, `learn/test_train_mlp.py:178`, `learn/test_mlp.py:39`, `test/LearnedSpec.hs:274`, `.ai/specs/2026-12-01-learned-eval-bot.md:247-250` |
| A 4 s fit; the held-out loss after iteration 6 | `.ai/specs/research/2026-12-learned-eval/README.md:489`, `.ai/specs/research/2026-12-learned-eval/README.md:522` |
| Mobility's linear weights 0.0 | `src/PaperSoccer/Learned/Mlp.hs:21-46` |
| Adam decay of a weight without data gradient | derived: simulation of section 5.5.2's update (solution 5.8) |
| Leaf cost: bar, method, table, ratios, first version | `.ai/specs/2026-12-01-learned-eval-bot.md:251-253`, `.ai/specs/research/2026-12-learned-eval/README.md:461-478` |
| The forward passes and the signed-zero argument | `src/PaperSoccer/Learned.hs:185-191`, `src/PaperSoccer/Learned.hs:193-286` |
| Control matches (+332, +412, +282, +314, +298, +337); about 45 000 games | `.ai/specs/research/2026-12-learned-eval/README.md:513-516`, `.ai/specs/research/2026-12-learned-eval/README.md:558`, `.ai/specs/research/2026-12-learned-eval/README.md:641`, `.ai/specs/research/2026-12-learned-eval/README.md:668` |
| Final tournament, panels, ratings, differences, conclusions; level 5 on 2026-12-07 | `.ai/specs/research/2026-12-learned-eval/README.md:572-641`, `.ai/specs/research/2026-12-learned-eval/e34/final/counts-elo.md:3-5`, `docs/engine.md:55` |
| Later champions weaker | `.ai/specs/research/2026-12-learned-eval/README.md:560`, `README.md:105` |
