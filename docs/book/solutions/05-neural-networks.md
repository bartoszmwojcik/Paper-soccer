# Solutions to chapter 5

Solutions to the pen-and-paper and code exercises of [chapter 5](../05-neural-networks.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; the Python commands run in under a second, and the GHCi session starts in a few seconds once the library is built.

## Exercise 5.2

The network of section 5.4.2: $u_j = w_{j1} x_1 + w_{j2} x_2 + b_j$, $h_j = \max(0, u_j)$, $z = o_1 h_1 + o_2 h_2 + c$, $p = \sigma(z)$, and the log-loss $L$.

**(a) Forward.** With $\mathbf{x} = (0, 4)$:

- $u_1 = 0.5 \cdot 0 + 0.25 \cdot 4 + 0 = 1$ and $u_2 = -1 \cdot 0 + 0.25 \cdot 4 + 0 = 1$: both units are active, $h = (1, 1)$;
- $z = 0.5 \cdot 1 + 0.5 \cdot 1 + 0 = 1$, $p = \sigma(1) = 0.7311$;
- with $y = 0$, $L = -\ln(1 - p) = -\ln 0.2689 = 1.3133$.

**(b) Backward.**

- $\delta_z = p - y = 0.7311$;
- $\partial L/\partial o_1 = \delta_z h_1 = 0.7311$, $\partial L/\partial o_2 = \delta_z h_2 = 0.7311$, $\partial L/\partial c = \delta_z = 0.7311$;
- $`\delta_{u_1} = \delta_z\, o_1\, \mathbf{1}[u_1 > 0] = 0.7311 \cdot 0.5 = 0.3655`$, and $\delta_{u_2} = 0.3655$ in the same way;
- $\partial L/\partial w_{11} = \delta_{u_1} x_1 = 0$, $\partial L/\partial w_{12} = \delta_{u_1} x_2 = 0.3655 \cdot 4 = 1.4621$, $\partial L/\partial b_1 = \delta_{u_1} = 0.3655$;
- $\partial L/\partial w_{21} = 0$, $\partial L/\partial w_{22} = 1.4621$, $\partial L/\partial b_2 = 0.3655$.

$w_{11}$ and $w_{21}$ get no gradient because their input $x_1$ is 0: a weight's gradient is its unit's error signal times its input (section 5.4.2), and a weight that multiplied 0 had no effect on this example's loss. The two units get identical gradients because a unit's gradients depend on it only through $`\mathbf{1}[u_j > 0]`$, $o_j$ and the inputs: both units are active, $o_1 = o_2$, and they see the same input. Their first-layer weights differ, but $w_{11} \neq w_{21}$ multiplied the zero input, so on this example the two units computed the same $u_j$ and are indistinguishable.

**(c) One step, $\eta = 0.5$.** Every parameter moves by $-0.5$ times its gradient:

- $w_{12} = w_{22} = 0.25 - 0.5 \cdot 1.4621 = -0.4811$;
- $b_1 = b_2 = -0.5 \cdot 0.3655 = -0.1828$;
- $o_1 = o_2 = 0.5 - 0.5 \cdot 0.7311 = 0.1345$;
- $c = -0.5 \cdot 0.7311 = -0.3655$;
- $w_{11} = 0.5$ and $w_{21} = -1$ do not move.

Forward again on $(0, 4)$: $u_1 = u_2 = -0.4811 \cdot 4 - 0.1828 = -2.107$. Both units are now inactive, $h = (0, 0)$, $z = c = -0.3655$ and $p = \sigma(-0.3655) = 0.4096$; the loss falls from 1.3133 to $-\ln(1 - 0.4096) = 0.5270$.

On the chapter's input $(1, 2)$: $u_1 = 0.5 - 0.4811 \cdot 2 - 0.1828 = -0.645$ and $u_2 = -1 - 0.4811 \cdot 2 - 0.1828 = -2.145$. Before the step unit 1 was active there ($u_1 = 1$); now both units are inactive on both examples, and the network outputs $\sigma(c)$ whatever the input.

At the next step, on these two examples, every $`\mathbf{1}[u_j > 0]`$ is 0 and every $h_j$ is 0, so every first-layer weight, both hidden biases and both output weights get zero gradient: only $c$ can learn. One large step made both units dead on the data they have seen, which is the pitfall of section 5.4.2. The loss fell, so nothing in the loss alone warns of it; the price is that the hidden layer has stopped learning from these examples, and it will learn again only from an input that switches a unit back on.

**(d) Finite difference.** With $w_{12} = 0.251$: $u_1 = 1.004$, $z = 1.002$, $L = 1.3147242$. With $w_{12} = 0.249$: $u_1 = 0.996$, $z = 0.998$, $L = 1.3118000$. The quotient is $(1.3147242 - 1.3118000)/0.002 = 1.4621$, the backpropagated value.

## Exercise 5.3

**(a)** By section 0.2.2, mobility is 7 in every row (the empty board, the only start of a move with 8, is not a row). So in every seal state the feature has spread 0 over the rows. The linear part's trainer standardises each feature by its spread (section 4.4.2) and marks a feature whose spread is at most $10^{-9}$ as not live (the `live` mask of section 4.3.3; the network's trainer does the same for the linear part, `learn/train_mlp.py`, lines 152–158). A feature that is not live is left out of the fit, and its exported weight is set to 0.0 (its only possible effect, a constant shift of the logit, belongs to the bias). So the weight is exactly 0.0 in all four seal states, by construction, not by fitting.

**(b)** For the network the trainer replaces the zero spread by 1, so the standardised input is $a_{\text{mob}} = (7 - 7)/1 = 0$ in every row. By section 5.4.2, the gradient of a first-layer weight is $`\partial L/\partial W^{(1)}_{jk} = \delta_{u_j}\, a_k`$, the unit's error signal times its input. With $a_{\text{mob}} = 0$ in every row, each of the 64 mobility weights gets gradient 0 from every row, and so from every mini-batch, whatever the error signals.

**(c)** The only gradient left is the weight decay, $g = 10^{-4}\theta$ (section 5.7.2). Plain gradient descent would multiply the weight by $1 - \eta \cdot 10^{-4} = 1 - 10^{-7}$ per step, and after 12 770 steps ($26 \times 491$) by $`(1 - 10^{-7})^{12\,770} = 0.99872`$: a shrinkage of 0.13%, and the weight would stay near its random start.

Adam divides the step by the gradient's own recent size (section 5.5.2). It works in two phases.

- **At first, a step of about $\eta$.** While the gradient is consistent, $\hat m_t/\sqrt{\hat v_t} \approx 1$ (exercise 5.4), so the weight moves towards 0 by about $\eta = 10^{-3}$ per step, however small its gradient $10^{-4}\theta$ is. A weight of about 0.2 (the start's first-layer weights lie within $\pm 1/\sqrt{19} = \pm 0.23$) reaches the neighbourhood of 0 within a few hundred steps.
- **Then, a geometric shrinkage.** Once $\theta$ is small, its gradient $10^{-4}\theta$ is tiny next to the larger gradients of its own past that $v_t$ still remembers ($\beta_2 = 0.999$ forgets them only slowly). Then $\sqrt{\hat v_t}$ is set by the past and the step is about $\eta \cdot 10^{-4}\theta/\sqrt{\hat v_t}$: proportional to $\theta$. A step proportional to the value is a geometric shrinkage, $`\theta_{t+1} \approx (1 - r_t)\,\theta_t`$, and as the remembered gradients themselves shrink, $\sqrt{\hat v_t}$ falls and the rate $r_t$ grows.

A few lines of Python that apply the update of section 5.5.2 to one weight, with $g = 10^{-4}\theta$, $\eta = 10^{-3}$, $\beta_1 = 0.9$, $\beta_2 = 0.999$, $\epsilon = 10^{-8}$, not part of the repository (illustration):

```python
import math
th, m, v = 0.2, 0.0, 0.0
for t in range(1, 12771):
    g = 1e-4 * th
    m = 0.9 * m + 0.1 * g
    v = 0.999 * v + 0.001 * g * g
    th -= 1e-3 * (m / (1 - 0.9 ** t)) / (math.sqrt(v / (1 - 0.999 ** t)) + 1e-8)
    if t in (100, 1000, 5000, 12770):
        print(t, th)
```

print

```text
100 0.10988961741048106
1000 9.318678770668277e-09
5000 5.663742329448664e-99
12770 3.088346541941051e-276
```

So about 0.11 after 100 steps, $9.3 \times 10^{-9}$ after 1 000, $5.7 \times 10^{-99}$ after 5 000 and $3.1 \times 10^{-276}$ after 12 770: below $10^{-270}$, like the weights in the file. (Between the printed steps the weight even overshoots 0 and changes sign, which a geometric shrinkage with a step a little too long does.) It is not exactly 0 because each step removes only a fraction of what is left, and a geometric sequence never reaches 0; only the floating-point underflow below about $10^{-308}$ would end it, and the run stopped before. At export the weights are divided by the replaced spread 1, and the bias absorbs $-W \times 7$, which is negligible.

The lesson: a feature that never varies teaches the model nothing. The linear trainer recognised it and wrote an exact 0; the network let its weights fade, at a speed set by Adam's normalisation rather than by the decay rate.

## Exercise 5.4

**First step.** With $m_0 = v_0 = 0$: $m_1 = (1 - \beta_1) g_1$ and $v_1 = (1 - \beta_2) g_1^2$. The bias corrections give $\hat m_1 = m_1 / (1 - \beta_1) = g_1$ and $\hat v_1 = v_1 / (1 - \beta_2) = g_1^2$, so $\sqrt{\hat v_1} = \lvert g_1 \rvert$ and

$$
\lvert \theta_1 - \theta_0 \rvert = \eta \frac{\lvert g_1 \rvert}{\lvert g_1 \rvert + \epsilon}.
$$

For $\lvert g_1 \rvert \gg \epsilon = 10^{-8}$ the fraction is almost exactly 1, so the step is $\eta$.

**The bias correction at every step.** Unrolling $m_t = \beta_1 m_{t-1} + (1 - \beta_1) g_t$ from $m_0 = 0$ gives

$$
m_t = (1 - \beta_1) \sum_{i=1}^{t} \beta_1^{t-i} g_i ,
$$

a weighted sum of the gradients so far, whose weights add up to $(1 - \beta_1)(1 + \beta_1 + \dots + \beta_1^{t-1}) = 1 - \beta_1^t$ (a geometric series). Dividing by $1 - \beta_1^t$ makes the weights add up to 1, so $\hat m_t$ is a true weighted average of the gradients. The same argument with $\beta_2$ and $g_i^2$ gives $\hat v_t$. As $t$ grows, $\beta^t \to 0$ and the corrections fade: for $\beta_1 = 0.9$ within a few dozen steps ($0.9^{30} = 0.04$), for $\beta_2 = 0.999$ only after a few thousand ($0.999^{3000} = 0.05$).

**Constant gradient.** If $g_t = g$ for every $t$, then by induction $`m_t = (1 - \beta_1^t)\, g`$: true for $t = 1$, and $m_{t+1} = \beta_1 (1 - \beta_1^t) g + (1 - \beta_1) g = (1 - \beta_1^{t+1}) g$. In the same way $`v_t = (1 - \beta_2^t)\, g^2`$. So $\hat m_t = g$ and $\hat v_t = g^2$ at every step, and every step has the size of the first, $\eta \lvert g \rvert / (\lvert g \rvert + \epsilon)$.

**Tiny gradients.** A parameter with a small but consistent gradient moves almost as fast as one with a large gradient: Adam normalises the step by the gradient's own recent size. That helps weights that the data pushes only weakly, such as those of a unit that is active in few positions. It also means that Adam keeps moving parameters whose gradient is pure noise of a small size, which is one reason a small learning rate and weight decay go with it. Only when $\lvert g \rvert$ is comparable to $\epsilon$ does the step shrink, to about $\eta \lvert g \rvert / \epsilon$.

## Exercise 5.5

```console
$ for s in 0 1 2 3; do
>   python3 learn/mlp.py logit learn/runs/mlp-a/models/it08.json $s 0 -2 7 5 9 0 0 7 15 3 0 6 0 156 0
> done
1.1586650343069305 1159
0.6017120075270551 602
-2.560375921577421 -2560
-3.3836271315926814 -3384
```

| Seal state | Logit | $p = \sigma(z)$ |
|---|---|---|
| 0, neither sealed | 1.1587 | 0.7611 |
| 1, own sealed | 0.6017 | 0.6460 |
| 2, attacked sealed (the real one) | −2.5604 | 0.0717 |
| 3, both sealed | −3.3836 | 0.0328 |

The real state is 2, "attacked": the goal the bot attacks is sealed, which is why `k_attacked` and `d_attacked` are 0.

The other three are impossible with these features. "Neither" and "own" say the attacked goal is open, but then `k_attacked` would be at least 1 and `d_attacked` positive. "Own" and "both" say the own goal is sealed, but `k_own` is 3 and `d_own` is 6. The network has never seen a training row with such contradictory inputs, so its output there is an *extrapolation*: a value of the fitted function where no data constrained it. The change from −2.56 to +1.16 does not say "the bot would be favourite if its attacked goal were open"; it says what this particular function does in a region it was never trained on. To ask that question properly you would need a real position whose attacked goal is open.

## Exercise 5.6

A script written for this exercise, not part of the repository (illustration), run from the repository's root:

```python
import json, sys
import numpy as np
sys.path.insert(0, "learn")
import mlp

m = json.load(open("learn/runs/mlp-a/models/it08.json"))
x = np.array([0, -2, 7, 5, 9, 0, 0, 7, 15, 3, 0, 6, 0, 156, 0], dtype=float)
(w1, b1), (w2, b2) = mlp.check(m)
a = np.concatenate([x, np.eye(4)[2]])       # the 15 features, then seal state 2 one hot
active = w1 @ a + b1 > 0
lin = np.array(m["sets"]["attacked"]["weights"])
grad = lin + (w2[0] * active) @ w1[:, :15]  # the chain rule, input by input
z0 = mlp.logits(m, np.array([2]), x[None, :])[0]
print("active", int(active.sum()), "logit", z0)
for k, name in enumerate(mlp.FEATURES):
    up = x.copy(); up[k] += 1
    step = mlp.logits(m, np.array([2]), up[None, :])[0] - z0
    flips = int(((w1 @ np.concatenate([up, np.eye(4)[2]]) + b1 > 0) != active).sum())
    print(f"{name:20s} {grad[k]:+.4f} {step:+.4f} {flips}")
```

It prints, in under a second (the columns: the derivative of (b), the unit step of (c), and the number of hidden units the step switches on or off):

```text
active 36 logit -2.560375921577421
progress             -0.0815 -0.0839 1
centre               -0.0574 -0.0743 2
mobility             +0.0000 +0.0000 0
reply_best           +0.5372 +0.5450 2
reply_average        -0.0347 -0.0347 0
few_replies          -0.1101 -0.0889 3
all_own_half         +0.2190 +0.1955 3
own_goal_density     +0.1246 +0.1246 0
their_goal_density   -0.0110 -0.0110 0
k_own                -0.9614 -0.9720 5
k_attacked           -0.4929 -0.3935 5
d_own                -0.0397 -0.0397 0
d_attacked           -0.0434 -0.0434 0
space                +0.0174 +0.0174 0
space_parity         -0.1195 -0.1476 2
```

**(a)** 36 of the 64 hidden units are active, as in section 5.3.3.

**(b)** Why the formula. The logit is the linear part plus the network: $`z = b_s + \sum_k w_{s,k} x_k + \sum_j W^{(2)}_j h_j + b^{(2)}`$, with $h_j = \max(0, u_j)$ and $`u_j = \sum_k W^{(1)}_{jk} x_k + \dots`$ (the network takes the raw features, since the standardisation is folded into its first layer, section 5.6.2). By the chain rule of section 5.4.2, $`\partial z/\partial x_k = w_{s,k} + \sum_j W^{(2)}_j \cdot \mathbf{1}[u_j > 0] \cdot W^{(1)}_{jk}`$: the error signal is passed back through the output weights and the active units only, and then multiplied by the weight from input $k$, exactly as for a weight's gradient, with the roles of input and weight swapped. Mobility's derivative is 0 to four places: its linear weight is exactly 0 and its first-layer weights are below $10^{-270}$ (exercise 5.3). The linear weights of `k_attacked` and `d_attacked` are 0 in this state too: when the attacked goal is sealed both are always 0, so the linear trainer found no spread there.

**(c)** Seven features give the same number both ways: for them no unit changes state, so the network is a single linear function along the whole step, and the change over a step of 1 is the derivative. Eight differ, by between 0.002 (`progress`) and 0.099 (`k_attacked`), and they are exactly the eight whose step switches one or more units on or off. A ReLU network is *piecewise linear* (section 5.2.2): the derivative holds within the region where the same units are active, and a step that crosses into another region picks up a different slope on its far side. The more units switch, the larger the gap can be: `k_own` and `k_attacked` switch five each.

**Steps that cannot occur.** Four of the unit steps describe inputs that no position has:

- `k_own` from 3 to 4: the count of paths is capped at 3 (section 5.2.3);
- `k_attacked` from 0 to 1 in seal state "attacked": the state says the attacked goal is sealed, and a sealed goal has no path;
- `mobility` from 7 to 8: at the start of a move the ball has 7 legal passes everywhere but on the empty board (section 0.2.2), and this is not the empty board;
- `space` from 156 to 157, or `space_parity` from 0 to 1, each alone: the parity is the space modulo 2, so one cannot change without the other.

On these the network is being asked about an input outside its training data, an extrapolation as in exercise 5.5, and the two largest responses of the table, to `k_own` and `k_attacked`, are among them. The derivative is no safer than the step: it is the slope of the network's function at the real input, but it, too, says nothing about what a real change of position would do, since a real position cannot change one feature alone.

## Exercise 5.7

**The prediction.** Section 5.9.3 says that the fast pass adds its numbers in exactly the order of the reference and that its one-hot shortcut is exact (adding a seal weight times 1, and nothing times 0, gives the same bits as the full sum, signed zeros included). So the two outputs should be the same `Double`, and the comparison `True`.

**The run.** In the GHCi session of section 5.3.3, after the lines of the box:

```text
let Just net = mdNet Mlp.releaseModel
(netOutput net s xs, netOutputReference net s xs, netOutput net s xs == netOutputReference net s xs)
```

prints, after a warning that the pattern `Just net` does not cover `Nothing` (harmless here),

```text
(-1.8666331470234212,-1.8666331470234212,True)
```

(output at the book pin, not re-run for this revision). The value is the network's output of section 5.3.3, −1.8666; added to the linear part, −0.6937, it gives the logit −2.5604.

**Why two standards of equality.** Floating-point addition is not associative (section 5.9.2): $(a + b) + c$ and $a + (b + c)$ can differ in the last bit. The two Haskell passes are written to perform the same additions in the same order, so the project can demand, and its property tests in `test/NetOutputSpec.hs` do demand, identical bits, signed zeros included. It needs them: the search rounds the logit to a leaf score and compares scores, so a last-bit difference could, rarely, change a rounding or a tie, then a move, then a whole game, and the speed work was checked by requiring that the faster engine play exactly the same moves (section 5.9.3).

numpy's matrix product does not promise an order of additions: it calls a linear-algebra library that may add in blocks, in vectorised lanes, or differently on another machine. Its sums can differ from the Haskell ones in the last bits, so a test against numpy can only demand near-equality; a relative error of $10^{-9}$ is far above rounding (about $10^{-16}$ per operation) and far below any difference that could matter to the model. The optional run of `cabal test --test-options='-p "/forward pass/"'` shows both kinds of test: the property tests of the fast pass ("bit-identical to the reference") and the test "the forward pass agrees with numpy (learn/mlp.py) within 1e-9".

## Proof: a threshold on one weighted sum (section 5.1.2)

Section 5.1.2 proves that no perceptron computes XOR. Take any model that answers 1 when $`f(z) > c`$, where $z = w_1 x_1 + w_2 x_2 + w_0$ and $f$ is non-decreasing. Because $f$ never decreases, the set $`\{z : f(z) > c\}`$ is an interval that runs to $+\infty$: either $(t, \infty)$ or $[t, \infty)$ for some threshold $t$ (or empty, or everything, and then the model answers the same on all four points and is wrong on two). So the model answers 1 exactly when $`z > t`$ (or $z \ge t$), that is when $`w_1 x_1 + w_2 x_2 + (w_0 - t) > 0`$ (or $\ge 0$). In the first case it is a perceptron with bias $w_0 - t$, which section 5.1.2 ruled out. In the second the same argument works with $\ge$ and $`<`$ in place of $`>`$ and $\le$: from $(0, 0)$, $`w_0' < 0`$; adding the conditions of $(1, 0)$ and $(0, 1)$ gives $`w_1 + w_2 + w_0' \ge -w_0' > 0`$; but $(1, 1)$ needs $`w_1 + w_2 + w_0' < 0`$. Logistic regression with the rule $`p > 1/2`$ is the case $f = \sigma$, $c = 1/2$, $t = 0$.
