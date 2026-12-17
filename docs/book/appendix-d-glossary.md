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
| Decision rule | A rule that says, before the data is seen, which result leads to which decision. | 3 |
| Multiple comparisons | Running several tests, which raises the chance that one passes by luck. | 3 |
| χ² check | The sum of squared standardised residuals of a win matrix against a model's predictions, compared with its degrees of freedom. | 3 |
| Supervised learning | Fitting a model to examples whose correct output (the label) is known. | 4 |
| Log-loss | The negative log-probability a model gives to the observed label; also called cross-entropy. | 4 |
| Overfitting | A model fitting the noise of its training data, so it does worse on new data. | 4 |
| Neural network | A model built from layers of weighted sums followed by non-linear functions. | 5 |
| Backpropagation | Computing the gradient of a loss with respect to every weight of a network by the chain rule, from the output back. | 5 |
| Self-play | Generating training data from games a program plays against itself. | 6 |
| Value function | The expected result of a position for the side to move. | 6 |

Chapters add rows here as they are written.

## Index of project terms

The research notes, file names and commands use the project's own names. The text uses the descriptive names on the right; see [`STYLE.md`](STYLE.md#6-project-names-and-the-descriptive-names-the-text-uses).

| Project term | Descriptive name in the text | Where it is explained |
|---|---|---|
| E06, E43, … (epics); S01, … (stories); #123 (issues) | the work's subject, for example "the study of move ranking" | chapter 0 (how the project was organised) |
| level 1 … level 5 | the five bot levels of the app, weakest first | chapter 0 |
| `ab2`, `ab4` | level 1 and level 2: alpha-beta at depth 2 and depth 4 | chapters 0, 1 |
| `ab-retreat4`, `ab-retreat:D` | level 3: the retreat bot (`ab-retreat:D` is its offline twin, by depth) | chapters 0, 2 |
| `search-access` | level 4: the goal-access search | chapters 0, 2 |
| `search-learned-mlp` | level 5: the learned search | chapters 0, 5 |
| `mcts` | the Monte Carlo tree search bot (level 3 at first; the running example's opponent) | chapters 0, 1 |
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
| `it08`, `mlp-a` | the released network | chapters 5, 6 |
| `mlp-b` | the network started from the linear weights | chapter 6 |
| gate (loop) | the acceptance match of a new generation | chapter 6 |
| gate (test suite) | the ordering test of the levels | chapter 3 |
| `bot-tune` | the project's offline tool for matches, tournaments, Elo, fitting and benchmarks | chapter 3, Appendix E |
| prodesk1 | the project's 4-core development machine | chapter 10 |
| pod, RunPod | a rented cloud machine | chapter 6 |
| owner | the person who owns the project and takes its decisions | chapter 0 |
| (Q4), (Q8), … in code comments | the numbered questions of the specification the code implements | chapter 2 |
