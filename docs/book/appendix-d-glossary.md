# Appendix D. Glossary and index of project terms

Two lists. The **glossary** defines the book's terms in one or two lines each, with the chapter that teaches them. The **index of project terms** maps the project's shorthand, which you will meet in file names, commands and the research notes, to the descriptive names the text uses.

## Glossary

| Term | Meaning | Chapter |
|---|---|---|
| Bounce | Landing on a point that was occupied before the pass (touched by a drawn segment, or on a side of the board other than the middle of a goal line), which obliges the same player to pass again. | 0 |
| Complete move | All the passes a player makes in one turn, bounces included. The search counts depth in complete moves. | 0 |
| Determinism | The property that the same input (position, seed, settings) gives the same output. The project's bots are deterministic when they search by a node budget; on the clock their move depends on the machine's speed. | 0 |
| Game record | The list of a game's passes in order; replaying it reproduces every position. | 0 |
| Own goal | Passing the ball into one's own goal, which loses the game. | 0 |
| Pass | One step of the ball to a neighbouring grid point, drawing a segment. | 0 |
| Position | Everything that decides the rest of a game: the drawn segments, the ball's point, the side to move, and (in the middle of a move) that the mover must pass again. | 0 |
| Seed | A number that fixes the choices of a pseudo-random generator, so a "random" run can be repeated exactly. | 0 |
| Side to move | The player whose turn it is. Scores are usually given from this player's view. | 0 |
| Stuck | Having no legal pass on one's turn, which loses the game. | 0 |
| Leaf | A position where a search stops looking ahead and uses the static evaluation instead. | 1 |
| Node | A position the search expands (generates the moves of). Counting nodes measures the work of a search independently of the machine. | 1 |
| Node budget | The number of nodes a search may expand before it must answer. | 1 |
| Search | Looking ahead through possible moves and replies to choose a move. | 1 |
| Game tree | The tree of positions reachable from a root position, one complete move per edge. | 1 |
| Ply | One complete move of one side: one step down the game tree. Search depth is counted in plies. | 1 |
| Branching factor | The number of moves in a position, or its average over a tree. | 1 |
| Minimax, negamax | Valuing a position by assuming both sides play their best; negamax writes it as one rule, the maximum of the negated values of the children. | 1 |
| Mate score | The score of a proven win or loss at a known ply, $\pm(\mathrm{winScore} - t)$; a quicker win scores more. | 1 |
| Horizon, horizon effect | The depth where a search stops; the failure to see (or the pushing away of) an event just beyond it. | 1 |
| Leaf parity | At even search depth the root player is to move at every leaf, at odd depth the opponent; the same evaluation then means a different plan. | 1, 2 |
| Alpha-beta pruning | Skipping subtrees that provably cannot change the minimax value, using a window $(\alpha, \beta)$. | 1 |
| Beam | Searching only the best few moves of each node by a static score; unlike pruning, it can change the result. | 1 |
| Killer move | A move that caused a cut-off at the same ply elsewhere, tried early. | 1 |
| Iterative deepening | Searching to depth 1, 2, 3, … and keeping the last finished result. | 1 |
| Principal-variation search | Searching the first move with the full window and the others with a null window, re-searching only on a surprise. | 1 |
| Late-move reductions | Searching moves late in the order less deeply, and again in full only if they surprise. | 1 |
| Transposition table | A table of positions already searched, with their value, depth, bound and best move. | 1 |
| Zobrist hashing | A 64-bit key per position, the XOR of random keys of its facts, updated incrementally. | 1 |
| Bitboard | A set of board points stored as the bits of machine words. | 1 |
| Nodes per second | The rate at which a search expands positions; converts a node budget into time. | 1 |
| Threat check | At a leaf, checking whether the side to move can score, or must lose, with its next move. | 1 |
| Quiescence search | Extending the search at the leaves through "noisy" moves until the position is quiet. | 1 |
| Root trap filter | Removing, before the search, the root moves after which the opponent can score or trap us with one reply. | 1 |
| Monte Carlo tree search (MCTS), UCT | A search that grows a tree by repeated playouts, choosing children by an upper confidence bound. | 1 |
| Endgame solver | A search that only returns proven wins or losses, or "unknown". | 1 |
| Evaluation function, static evaluation | A function that scores a position without looking ahead; a search uses it at its leaves. | 2 |
| Feature | A number computed from a position that an evaluation or a model uses as input. | 2 |
| Linear evaluation | An evaluation that is a weighted sum of features, $\mathbf{w}^\top \mathbf{x}(s)$. | 2 |
| Weight | The number of score points one unit of a feature is worth in a linear evaluation. | 2 |
| Zero-sum score | A score with $f_P(s) = -f_{\bar P}(s)$: one player's gain is the other's loss. Negamax needs it. | 2 |
| Progress evaluation | The first evaluation: 100 points per unit of progress of the ball towards the goal attacked (200 per row), with a pull to the middle. | 2 |
| Retreat evaluation | The progress term with its sign flipped: the ball near one's own goal is good. | 2 |
| No-concede guard | A filter that drops every move after which the opponent can score at once (all moves are kept if none survives). | 2 |
| Phase-aware evaluation | An evaluation whose ball weight slides from retreat to progress as segments are drawn. | 2 |
| Sealed goal | A goal no path of undrawn segments reaches from the ball; it stays sealed for the rest of the game. | 2 |
| Goal access | How reachable a goal is: sealed or not, the pass distance, and the number of edge-disjoint paths. | 2 |
| Edge-disjoint paths | Paths that share no edge; their largest number equals the smallest edge cut (Menger's theorem). | 2 |
| Max flow | The largest flow from a source to a sink; with unit capacities, the number of edge-disjoint paths, found by augmenting paths. | 2 |
| Texel-style fitting | Fitting an evaluation's weights so that a logistic of the score predicts game results, by coordinate descent on the squared error. | 2 |
| Coordinate descent | Minimising a function by changing one variable at a time. | 2 |
| Win rate (score) | The share of games a player won, $k/n$; a game cut off counts half. | 3 |
| Standard error | The standard deviation of an estimate over repetitions of the experiment; for a win rate, $\sqrt{p(1-p)/n}$. | 3 |
| Elo | A rating scale on which a difference of $D$ points predicts an expected score of $1/(1+10^{-D/400})$. | 3 |
| Bradley–Terry model | A model that gives each player a strength $\pi_i$ and predicts $P(i \text{ beats } j) = \pi_i/(\pi_i + \pi_j)$; Elo ratings are $400\log_{10}$ of strength ratios. | 3 |
| Maximum likelihood | Choosing the parameters that make the observed data most probable. | 3 |
| Anchor | The player fixed at Elo 0; every other rating is a difference from it. | 3 |
| Round robin | A tournament in which every player meets every other on the same openings. | 3 |
| Paired openings | Each opening played twice with colours swapped, so a first-move advantage cancels. | 3 |
| Degenerate seed | A seed whose every game ended after one move (the side to move scores at once); dropped from the analysis. | 3 |
| Confidence interval | A range computed from data by a procedure that covers the true value in a stated share (for example 95%) of repetitions. | 3 |
| Bootstrap | Estimating the uncertainty of a statistic by recomputing it on many samples drawn with replacement from the data. | 3 |
| Clustered bootstrap | A bootstrap that resamples groups of observations that may depend on each other (the games of a seed, or a group of seeds) instead of single observations. | 3 |
| Resolution (of a match) | The half-width of its 95% interval: about ±35 Elo for 400 games at an even score. | 3 |
| Decision rule | A rule that says, before the data is seen, which result leads to which decision: a function from an experiment's possible results to actions. | 3, 12 |
| Pre-registration | Depositing the plan of analysis (the rule) somewhere tamper-evident before the data are collected. | 12 |
| Fork in the analysis (garden of forking paths) | A choice of statistic or subset made after seeing the data, which inflates the false-positive rate like a further test. | 12 |
| Cryptographic hash, digest | A function mapping bytes to a fixed-length fingerprint that changes completely with any change of input; SHA-256 gives 256 bits. | 12 |
| Commit hash, hash chain | git's name for a commit, a hash of its content and its parent's hash; it proves order and content, not wall-clock time. | 12 |
| Squash merge | Merging a branch as one commit, which drops the intermediate commits (and with them the evidence of order) from the main line. | 12 |
| Winner's curse | Estimates selected for passing a significance bar overstate the true effect on average. | 12 |
| File-drawer effect | The bias of a literature from which failed experiments are missing. | 12 |
| Known limits | A research note's section, written before the results, on what the design cannot show. | 12 |
| Path not taken | A direction set aside for a stated reason, often with a condition for revisiting it. | 12 |
| Multiple comparisons | Running several tests, which raises the chance that one passes by luck. | 3 |
| χ² check | The sum of squared standardised residuals of a win matrix against a model's predictions, compared with its degrees of freedom. | 3 |
| Supervised learning | Fitting a model to examples whose correct output (the label) is known. | 4 |
| Label | The known correct output of a training example; here 1 if the side to move went on to win. | 4 |
| Logistic regression | A model $p = \sigma(\mathbf{w}^\top\mathbf{x} + w_0)$ fitted by maximum likelihood. | 4 |
| Sigmoid | $\sigma(z) = 1/(1 + e^{-z})$, which maps a logit to a probability. | 4 |
| Logit | The log-odds $\ln(p/(1-p))$; the linear score before the sigmoid. | 4 |
| Log-loss | The negative log-probability a model gives to the observed label; also called cross-entropy. | 4 |
| Gradient descent | Repeatedly stepping the parameters against the gradient of the loss. | 4 |
| Learning rate | The step size $\eta$ of gradient descent. | 4 |
| Newton's method | A step $-H^{-1}\nabla L$ that uses the curvature; the project's linear trainer. | 4 |
| Feature scaling (standardisation) | Subtracting each feature's mean and dividing by its standard deviation. | 4 |
| Training, validation, test set | Data to fit on, to choose settings on, and to report on once. | 4 |
| Cross-validation | Averaging held-out losses over $k$ folds, each held out once. | 4 |
| Leakage | Information about held-out labels reaching the fit, for example positions of one game on both sides of a split. | 4 |
| Overfitting | A model fitting the noise of its training data, so it does worse on new data. | 4 |
| Bias–variance trade-off | Expected error = noise + bias² + variance; simpler models trade variance for bias. | 4 |
| L2 regularisation | A penalty $\tfrac{\lambda}{2}\lVert\mathbf{w}\rVert^2$ on the weights. | 4 |
| Calibration | Predicted probabilities matching observed frequencies. | 4 |
| AUC, ROC curve | The probability that a random positive example scores above a random negative one; the area under the curve of true against false positive rates. | 4 |
| Seal state | Which of the two goals (own, attacked, both, neither) the ball can no longer reach; it picks the weight set of the learned evaluation. | 4 |
| Neural network | A model built from layers of weighted sums followed by non-linear functions. | 5 |
| Perceptron | A unit that outputs 1 if a weighted sum of its inputs plus a bias is positive, else 0. | 5 |
| Linearly separable | A data set whose two classes some hyperplane separates. | 5 |
| Multilayer perceptron (MLP) | A network of dense layers, each a weighted sum followed by a non-linear activation, except the last. | 5 |
| Hidden unit | One weighted sum and activation inside a network, neither input nor output. | 5 |
| Activation function | The non-linear function applied to a unit's weighted sum (sigmoid, tanh, ReLU). | 5 |
| ReLU | The rectified linear unit, $\max(0, u)$. | 5 |
| Pre-activation | A unit's weighted sum before its activation. | 5 |
| Forward pass | Computing a network's output from its input, layer by layer. | 5 |
| Backpropagation | Computing the gradient of a loss with respect to every weight of a network by the chain rule, from the output back. | 5 |
| Computational graph | A computation written as a graph of elementary operations, through which gradients are propagated. | 5 |
| Error signal | The derivative of the loss with respect to an intermediate quantity, $\delta_q = \partial L / \partial q$. | 5 |
| Gradient check | Comparing backpropagated gradients with finite differences. | 5 |
| Dead unit | A ReLU unit inactive on every training example, so it gets no gradient and cannot recover. | 5 |
| Mini-batch | A small random subset of the training rows used for one gradient step. | 5 |
| Epoch | One pass over all the training rows. | 5 |
| Stochastic gradient descent (SGD) | Gradient descent with the gradient estimated from one row or a mini-batch. | 5 |
| Adam | An optimiser with momentum and a per-parameter step size from running means of the gradient and its square. | 5 |
| Momentum | An exponentially weighted average of past gradients used as the step direction. | 5 |
| Weight decay | A pull of each weight towards zero at every step; in PyTorch's Adam, L2 added to the gradient. | 5 |
| Early stopping | Keeping the parameters of the epoch with the lowest held-out loss. | 5 |
| Initialisation | The choice of a network's starting weights; hidden weights start random to break symmetry. | 5 |
| One-hot code | A category coded as a vector of zeros with a single 1. | 5 |
| Residual | A correction learned on top of a simpler model; the released network is a residual on the linear model. | 5 |
| Universal approximation theorem | A network with one hidden layer and enough units can approximate any continuous function on a bounded region. | 5 |
| Signed zero | IEEE 754's $+0$ and $-0$: equal in comparison, but they can give different results later. | 5, 10 |
| Floating-point determinism | The same inputs giving the same bits; it needs the same operations in the same order. | 5 |
| Leaf cost | The time an evaluation adds to each search node. | 5 |
| Extrapolation | A model's output on inputs unlike any it was trained on. | 5 |
| Reinforcement learning | Learning to act from the consequences (rewards) of one's own actions, without labelled examples. | 6 |
| Agent, environment | The learner that chooses actions; everything else, which responds with a new state and a reward. | 6 |
| Reward, return | The number received after an action; the (discounted) sum of rewards still to come. | 6 |
| Policy | A rule for choosing an action in each state; it may be random. | 6 |
| Value function | The expected result of a position for the side to move. | 6 |
| Monte Carlo target | The return actually obtained, used as the training label of a state; in a game, the final result. | 6 |
| Self-play | Generating training data from games a program plays against itself. | 6 |
| Generation loop | Self-play with the champion, a fit of a candidate to its games, a gate; repeated. | 6 |
| Window (of the loop) | The games of the last few iterations (three in the project) that a candidate is trained on. | 6 |
| Acceptance gate | A match the candidate must win by a set margin to replace the champion. | 6 |
| Champion | The current best model, whose games are the next training data. | 6 |
| Control match | A match of a champion against a fixed panel on held-out seeds, which measures progress on one scale. | 6 |
| Non-transitivity | Results that no single rating per player explains, such as A beats B, B beats C, C beats A. | 6 |
| Exploration | Trying actions or states other than the current best, to learn about them. | 6 |
| False-promotion rate, power (of a gate) | The probability that a gate promotes an equal candidate; that it promotes a better one. | 6 |
| Temporal-difference (TD) learning | Updating a state's value towards the reward plus the next state's estimated value (theory; not used). | 6 |
| Bellman equation | $v_\pi(s) = \mathbb{E}[r + \gamma v_\pi(s')]$: a value equals the expected reward plus the discounted value of the next state. | 6 |
| Policy network | A network that outputs a probability for each move (theory; the project has none). | 6 |
| AlphaZero, PUCT | Self-play with a tree search guided by a policy-and-value network; its selection rule $Q + c P \sqrt{N}/(1+n)$ (theory; not used). | 6 |
| Dead-man switch | A watchdog on a rented machine that removes it when its time is up, whatever the controlling computer does. | 6 |
| Representation | What a model receives of an input: a function from positions to numbers; a model can only be a function of it. | 7 |
| Raw input | A representation that describes the board directly, leaving the model to find what matters. | 7 |
| Designed feature | A feature chosen and computed by an expert, often by an algorithm (a flood fill, a max flow). | 7 |
| Node matrix | One number per field point: the directions still allowed there (0–8). | 7 |
| Mirror-invariant | Unchanged when the board is mirrored left to right. | 7 |
| Data augmentation | Adding transformed copies of training examples (here, mirror images) with the same labels. | 7 |
| Distance in moves | The fewest free points a path must stop on before entering a goal, bounces free; a lower bound on the moves needed. | 7 |
| 0-1 breadth-first search | A shortest-path search on a graph whose steps cost 0 or 1, by layers closed under the 0-cost steps. | 7 |
| Calibration (of a measure) | Checking that a measure detects a difference known to be real before using it to judge new ones. | 7 |
| Off-policy data | Data generated by one player (here, a bot on the 15 features) used to judge another representation or model; it can reject an input but not prove one stronger in play. | 7 |
| Label noise | The randomness of a label around the quantity it measures; for a game result, a 0/1 draw with mean the position's true value. | 8 |
| Noise floor, noise ceiling | The best loss (or score) any model can reach on noisy labels; for the log-loss, the average binary entropy of the true values. | 8 |
| Spread (of true values) | The standard deviation of positions' true values, estimated from playouts after subtracting the binomial noise. | 8 |
| Binary entropy | $H(v) = -v\ln v - (1-v)\ln(1-v)$: the expected log-loss of the right prediction $v$. | 8 |
| Kullback–Leibler divergence | The extra expected log-loss of predicting $q$ when the truth is $v$; zero only at $q = v$. | 8 |
| Kendall's tau (tau-a, tau-b) | A rank correlation: concordant minus discordant pairs, over all pairs (tau-a) or corrected for ties (tau-b). | 8 |
| Concordant, discordant pair | A pair of items ordered the same way, or oppositely, by two variables. | 8 |
| Pearson correlation | The covariance of two variables divided by the product of their standard deviations; measures a linear relation. | 8 |
| Playout | Playing a position out to the end with a fixed (here slightly noisy) policy; many playouts estimate its value under that policy. | 8 (chapter 1 for Monte Carlo tree search) |
| Teacher, student, distillation | Training a cheap model (the student) on the outputs of an expensive one (the teacher) instead of on raw outcomes. | 8 |
| Soft target | A label that is a probability rather than 0 or 1. | 8 |
| Split-half ceiling | The agreement between two independent halves of noisy measurements: what any scorer could reach. | 8 |
| Move ranking (as a diagnostic) | Measuring whether an evaluation orders a position's children as the truth does, instead of whether it predicts their values. | 8 |
| Learning curve | A model's held-out loss as a function of the amount of training data. | 8 |
| Paired difference | The per-row difference of two models' losses on the same test rows, which cancels the noise they share. | 8 |
| Auxiliary target, multi-task learning | An extra output trained alongside the main one on a shared layer, used only in training. | 8 |
| Softmax | $e^{o_c}/\sum_{c'} e^{o_{c'}}$: turns several outputs into probabilities that sum to 1. | 8 |
| Causal question | A question about what would happen if something were changed, as opposed to what goes with what in observed data. | 9 |
| Potential outcomes | The outcomes a unit would have under each treatment; only one is observed in the field, both can be played in a simulator. | 9 |
| Consistency (of potential outcomes) | The observed outcome is the potential outcome of the treatment the unit received. | 9 |
| Confounder | A variable that affects both the treatment (or the variable compared) and the outcome, so that an observed difference mixes their effects. | 9 |
| Selection bias | The part of an observed difference that is due to how the compared groups were selected, not to the treatment. | 9 |
| Intervention | Setting a variable from outside, written $\mathrm{do}(T = t)$, as opposed to observing it. | 9 |
| Ablation | Removing a component of a system to measure what it contributed; a special case of a factorial design. | 9 (used in 2) |
| Interaction | The amount by which the effect of one factor changes with the setting of another. | 9 |
| Operating point | The conditions a system actually runs under (for a bot on a clock, the node budget the clock buys on the machine). | 9 |
| Tower rule | The law of total expectation: the mean of the conditional means is the overall mean. | 9 |
| Jitter (of a node budget) | A seeded random change of each move's budget within $\pm J$ of the nominal, to make deterministic games vary in a controlled way. | 9 |
| Replay point | The number of complete moves $k$ after which the replays of a lost game start. | 9 |
| Cause profile | The win chance of a bot from the positions of its lost games, after each number of moves, against its baseline. | 9 |
| Cause point | The first point of a cause profile that is below the baseline by a committed margin with an interval wholly below it. | 9 |
| Control (probe) opponent | An opponent of a different style, played to reveal blind spots a standard panel cannot, and reported apart. | 9 |
| Benchmark | A fixed workload run the same way every time, so that two versions or settings of a program can be compared by their speed. | 10 |
| Baseline | The measurement of the unchanged program against which later changes are compared. | 10 |
| Total rate, median rate | The nodes of a whole benchmark over its whole time (a work-weighted harmonic mean of the per-position rates), and the median of the per-position rates. | 10 |
| Spread | (max − min) / median of repeated runs: the benchmark's noise. | 10 |
| Interleaving | Alternating the runs of the builds being compared, so that drift affects both alike. | 10 |
| Profile, cost centre | A breakdown of a program's time by function; a cost centre is a unit the profiler charges time to. Individual time is a function's own; inherited time includes everything it calls. | 10 |
| Amdahl's law | Making a share $\omega$ of the time $\mu$ times faster speeds the whole up by $1/((1-\omega)+\omega/\mu)$, at most $1/(1-\omega)$. | 10 |
| Behaviour-preserving change | An optimisation after which the search gives the same move, score, depth and node count in every benchmark position at a fixed node budget. | 10 |
| Identity checksum | A 64-bit FNV-1a hash of a benchmark's result lines: a fingerprint that must not change under a behaviour-preserving change. | 10 |
| Reference implementation | The old, obviously correct code kept beside a fast rewrite so that a property test can compare them. | 0, 10 |
| Garbage collector, allocation area (nursery) | The runtime part that reclaims unused memory; the area new values are allocated in, collected each time it fills. | 10 |
| Elo per doubling | The Elo gained by doubling a bot's node budget; under a log-linear model a speed-up $q$ is worth $\Delta_2 \log_2 q$. | 10 |
| Open addressing, linear probing | A hash table in one array: a key's slot comes from its hash, and a taken slot sends the key to the next one. | 10 |
| Ceiling (of an idea) | The best any implementation of an idea could do, measured with an ideal version before anything is built. | 11 |
| Opening book | A table, computed in advance, of the moves a deep search plays in stored opening positions. | 11 |
| Random start | A game begun with a few random complete moves from the empty board, so that games differ from the start. | 11 |
| Cluster (of games) | A group of games that may depend on each other (here: games from one start and its mirror image), resampled as one unit. | 11 |
| Intra-cluster correlation | The correlation between the results of two games of one cluster. | 11 |
| Design effect | The factor by which clustering multiplies the variance of an estimate, compared with independent observations. | 11 |
| Effective sample size | The number of independent observations that would give the same variance as the clustered ones. | 11 |
| Statistical power | The probability that a test detects an effect of a given size when it is there. | 11 |
| Minimum detectable effect | The effect a design detects with a stated power (often 80%). | 11 |
| Not proven | The verdict when an interval includes zero and is too wide to show equivalence: no effect shown, none excluded. | 11 |
| Equivalence margin | A size, fixed in advance, below which an effect does not matter; equivalence is shown when the whole interval lies inside it. | 11 |

Chapters add rows here as they are written. Maximum likelihood is taught first in chapter 3 and used throughout chapter 4.

## Index of project terms

The research notes, file names and commands use the project's own names. The text uses the descriptive names on the right; see [`STYLE.md`](STYLE.md#6-project-names-and-the-descriptive-names-the-text-uses).

| Project term | Descriptive name in the text | Where it is explained |
|---|---|---|
| E06, E43, … (epics); S01, … (stories); #123 (issues) | the work's subject, for example "the study of move ranking" | chapter 0 (how the project was organised) |
| level 1 … level 5 | the five seats of the app's menu, weakest first; in this book always the bot in the seat at the book pin, never an earlier occupant | chapter 0 |
| `ab2`, `ab4` | the progress alpha-beta bots (levels 1 and 2): alpha-beta at depth 2 and depth 4 | chapters 0, 1 |
| `ab-retreat4`, `ab-retreat:D` | the retreat bot, level 3 (`ab-retreat:D` is its offline twin, by depth) | chapters 0, 2 |
| `search-access` | the goal-access search, level 4 | chapters 0, 2 |
| `search-learned-mlp` | the learned search, level 5 | chapters 0, 5 |
| `mcts` | the Monte Carlo tree search bot (the running example's opponent; the app's third seat at the time) | chapters 0, 1 |
| `strong` | the trap-aware search | chapters 1, 2 |
| `search:N` | the trap-aware search at N nodes (`strong` is `search:200000`) | chapter 1 |
| `search-old:N` | the search with the progress evaluation | chapter 1 |
| `evaluate` | the progress evaluation | chapters 1, 2 |
| `ab:D` | alpha-beta at depth D with the progress evaluation | chapter 1 |
| `search-hand:N` | the trap-aware search with the hand-picked weights | chapter 2 |
| `ab-guard:D` (`zero-g`) | the guard-only bot (`ab-guard:4` is the anchor of the tournament of 2026-11-30) | chapters 2, 3 |
| `ab-trap:D` (`trap-g`) | the trap-aware alpha-beta bot | chapters 2, 3 |
| `ab-phase:D` (candidate A) | the phase-aware alpha-beta bot | chapters 2, 3 |
| `ab-retreat-safe:D` (candidate B) | retreat with a stuck-trap filter (rejected) | chapter 2 |
| `ab-access:D` (candidate C) | the goal-access alpha-beta bot | chapters 2, 3 |
| battle test (E19, E22) | the acceptance test of a candidate bot against a fixed panel | chapter 2 |
| `l5-new`, `l5-old` | the faster level 5, the old level 5 (the two builds of the release match) | chapter 3 |
| degenerate seed | a seed whose games all end after one move (see the glossary) | chapter 3 |
| `diff.py` | the script for Elo differences with intervals | chapter 3 |
| `master` | the search with the endgame solver | chapter 1 |
| G3, `search-learned-g3` | the first linear learned evaluation | chapters 3, 4 |
| `it24`, `search-learned` | the linear loop's last champion (`search-learned`: the search with it) | chapters 3, 6 |
| `it00` (`learn/runs/linear/models/it00.json`) | the loop's first model | chapter 4 |
| block R1 | the self-play block of the first linear learned evaluation (15 000 games) | chapter 4 |
| `bots.csv.gz` | the committed bot-game positions (43 816 positions of 940 games among five hand-written bots) | chapter 4 |
| `learn/train.py` | the trainer of the linear models | chapter 4 |
| `signs.py`, the G3 sanity check | the known-signs check | chapter 4 |
| `it08` | the released network (the champion of iteration 8 of the from-scratch network run) | chapters 5, 6 |
| `mlp-a` (the run), variant (a) | the from-scratch network run | chapters 5, 6 |
| `mlp-b`, variant (b) | the network started from the linear weights | chapters 5, 6 |
| `itNN` | the champion of iteration NN of a run (a short label inside chapter 6's case studies) | chapter 6 |
| `mlp.py`, `train_mlp.py`, `export.py` | the network's reference forward pass, its trainer, and the exporter to Haskell | chapter 5 |
| format 2 (model file) | the model file with `layers` | chapter 5 |
| `netOutput`, `netOutputReference` | the fast and the reference forward pass in Haskell | chapter 5 |
| `leafcost`, `bot-tune leafcost` | the leaf-cost measurement | chapter 5 |
| control match (`learn/runs/*/control*`) | a match of a candidate against a fixed panel of five bots, 60 games each | chapters 5, 6 |
| `mlp-a-strict` | the replay under the stricter gate | chapter 6 |
| `mlp-a-gate` | the network's run with the stricter gate (from zero) | chapter 6 |
| the stricter gate (#199) | 400 games at 54%, also against the two previous champions | chapter 6 |
| `L2`, `L4` (the loop's rules) | the gate, the stop rule | chapter 6 |
| path A, path B | a learned evaluation inside alpha-beta; an AlphaZero-style search (not taken) | chapters 6, [12](12-research-method.md#127-the-paths-not-taken) |
| D01 … D38 | the owner's decisions, in `.ai/specs/research/decisions/` (decision D04, …) | chapter 12 |
| R17 (with D23) | the success bar of the network (a requirement of the learned-evaluation specification) | chapter 12 |
| N08 | the product brief's out-of-scope item for path B (sources only) | chapter 12 |
| `feat/issue-278-opening-clock4` | the last opening run's branch (named in commands only) | chapter 12 |
| block R0 … R5, A1, B1, A2, FT, G1 | blocks of time on the rented machine | chapter 6 |
| `cpu3c-16-32` | the 16-core CPU machine (rented) | chapter 6 |
| `runpod-hours.csv` | the ledger of rented hours | chapter 6 |
| node matrix study (#202, #204) | the offline comparison of 2026-12-11 | chapter 7 |
| model A (`A64`, `A128`) | the network on the 15 features, with 64 or 128 hidden units | chapter 7 |
| model B (`B64`, …) | the node-matrix network with `k` | chapter 7 |
| model C | the node-matrix network with `k` and `d` | chapter 7 |
| `linear`, `linear-A` | the linear model on the 15 features, fitted on the comparison's training games | chapter 7 |
| #206; model N (`N64`, `N128`), `linear-N` | the move features (six: κ capped at 5, the distance in moves μ and r = μ/δ, per goal); their networks and linear model | chapter 7 |
| model AN (`AN128`), `linear-AN` | the 15 features plus the move features (21) | chapter 7 |
| model NB | the move features with the ball's place (eight) | chapter 7 |
| #209; models NQ, NQR, AQ | the move features with q = μ/N_free and the ball's place; the same with the reachable free points; the 15 plus κ₅, μ, q | chapter 7 |
| `search-moves:N`, `search-moves:N@FILE` | the bot with hand weights on the move features; the bot with the fitted linear model on them | chapter 7 |
| `search-moveq:N`, `search-moveq:N@FILE` | the same two bots on the move features with q | chapter 7 |
| `m`, `r`, `q`, `free_field`, `free_points` (data columns) | μ, μ/δ, μ/N_free, the free field points, the reachable free points | chapter 7 |
| δ (the margin in chapter 7's research notes) | the margin Δ | chapter 7 |
| model A, A64; A128 | the refitted network (the released shape, 64 hidden units, refitted on the released network's window); the wider refitted network (128 hidden units) | chapter 8 |
| A-more, `more3-22`, `more6-22`, `base` | the more-data fit (iterations 3–22 or 6–22), the base fit (the window alone) | chapter 8 |
| `it06` (of the network run) | the playing champion (it played the window's later games and the playouts) | chapter 8 |
| #205, "are early positions decided?" | the playout test | chapter 8 |
| step 0 (#218), E39, search-score labels | step 0; search-score labels (a deeper search as the teacher) | chapter 8 |
| E40–E42 | the bulk labelling and the student fits of the search-score programme (not run at the pin) | chapter 8 |
| E43 | the move-ranking study | chapter 8 |
| E44 | the more-data study (part 1: more self-play games; part 2: other bots' positions) | chapter 8 |
| E45 | the extra-targets study | chapter 8 |
| E46 | the ranking-target work (training on the search's chosen move; not started) | chapter 8 |
| `BotFirst`, `RandomFirst`, `Random2` … `Random5` | the arms of a playout: the bot's own first move; a random first move that does not lose at once | chapter 8 |
| "tau" of the playout note; λ of the extra-targets note | the spread $\sigma_v$; the weight $\omega$ of the extra losses | chapter 8 |
| `bot-tune score`, `bot-tune playouts` | the commands that score positions and play them out | chapter 8 |
| where-it08-loses note | the where-it-loses note (the study of where level 5 loses) | chapter 9 |
| measurement 2 | the planned cause profile (measurement 2b is the run that was made) | chapter 9 |
| cause point C, visibility point V | the cause point; the visibility point (defined, not measured) | chapter 9 |
| `bot-tune from-positions` | the tool that replays lost games from their positions | chapter 9 |
| `ab-retreat:4` as a probe (E47), `it08-probes.csv` | the retreat bot as a control opponent; its match file | chapter 9 |
| `probe/ClockNodes.hs`, `m1.sh`, `m1b.sh` | the clock probe; the scripts of the two doubling measurements | chapter 9 |
| E48 | the speed programme | chapter 10 |
| E49 | the later phase of behaviour-changing speed-ups and parallel search (parked) | chapter 10 |
| class 1, class 2 | a behaviour-preserving change, a behaviour-changing change | chapter 10 |
| `bot-tune bench`, `bot-tune corpus` | the benchmark; the drawing of the bench corpus | chapter 10 |
| `bench/corpus.csv` | the bench corpus (300 positions) | chapter 10 |
| `bench/ref-*-250000.csv` | the reference results (identity references) | chapter 10 |
| `-N`, `-N1`, `-A64m`, `-qg` (`+RTS … -RTS`) | runtime settings: all cores, one core, a 64 MiB allocation area, no parallel collector | chapter 10 |
| `l5match` | the referee of the release match | chapter 10 |
| measurement 1, measurement 1b | the first and second doubling measurements | chapters 9, 10 |
| measurement 2b | the study of where level 5 loses (replays of its lost games from given points) | chapters 9, 11 |
| E50; S01, S01b, S01c, S01d | the opening programme; the ceiling match, the confirmation run, the follow-up with three random moves, the last run at the server's budget | chapter 11 |
| `+open:K:N1` | the deep opening | chapter 11 |
| `--empty --random R` | random starts: R random complete moves from the empty board | chapter 11 |
| `bot-tune starts` | the command that lists each seed's random start and its cluster | chapter 11 |
| `classes.py` | the script that counts (seat, winner, length) classes | chapter 11 |
| hp-g6 | a laptop in the owner's household | chapter 11 |
| N1–N8, T4–T8, V1–V5 | items of a specification; not used in the text, only in sources | — |
| gate (loop) | the acceptance match of a new generation | chapter 6 |
| gate (test suite) | the ordering test of the levels | chapter 3 |
| `bot-tune` | the project's offline tool for matches, tournaments, Elo, fitting and benchmarks | chapter 3, [Appendix E](appendix-e-running-the-code.md#e7-running-bot-tune) |
| prodesk1 | the project's 4-core development machine | chapter 10 |
| pod, RunPod | a rented cloud machine | chapter 6 |
| owner | the person who owns the project and takes its decisions | chapter 0 |
| (Q4), (Q8), … in code comments | the numbered questions of the specification the code implements | chapter 2 |
