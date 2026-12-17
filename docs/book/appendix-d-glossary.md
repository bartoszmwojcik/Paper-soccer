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
| Evaluation function | A function that scores a position without looking ahead. | 2 |
| Feature | A number computed from a position that an evaluation or a model uses as input. | 2 |
| Elo | A rating scale on which a difference of $D$ points predicts an expected score of $1/(1+10^{-D/400})$. | 3 |
| Bootstrap | Estimating the uncertainty of a statistic by recomputing it on many samples drawn with replacement from the data. | 3 |
| Decision rule | A rule that says, before the data is seen, which result leads to which decision. | 3 |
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
| `ab-retreat4` | level 3: the retreat bot | chapters 0, 2 |
| `search-access` | level 4: the goal-access search | chapters 0, 2 |
| `search-learned-mlp` | level 5: the learned search | chapters 0, 5 |
| `mcts` | the Monte Carlo tree search bot (level 3 at first; the running example's opponent) | chapters 0, 1 |
| `strong` | the trap-aware search | chapters 1, 2 |
| `master` | the search with the endgame solver | chapter 1 |
| G3, `search-learned-g3` | the first linear learned evaluation | chapter 4 |
| `it24` | the linear loop's last champion | chapter 6 |
| `it08`, `mlp-a` | the released network | chapters 5, 6 |
| `mlp-b` | the network started from the linear weights | chapter 6 |
| gate (loop) | the acceptance match of a new generation | chapter 6 |
| gate (test suite) | the ordering test of the levels | chapter 3 |
| `bot-tune` | the project's offline tool for matches, tournaments, Elo, fitting and benchmarks | chapter 3, Appendix E |
| prodesk1 | the project's 4-core development machine | chapter 10 |
| pod, RunPod | a rented cloud machine | chapter 6 |
| owner | the person who owns the project and takes its decisions | chapter 0 |
