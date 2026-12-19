# Chapter 0. Preface and the game

**Prerequisites:** none. You need only curiosity and a pencil.
**Reading time:** about 45 minutes, plus 30 minutes for the exercises.

## Learning objectives

After this chapter you can:

- state the rules of paper soccer precisely, including bounces, the goal mouth and getting stuck;
- tell a pass from a complete move, and say why the difference matters to a program that plays the game;
- describe a position as data and replay a game from its record;
- explain why the project runs its experiments from seeds, and what a seed does and does not guarantee;
- tell the story of the project in a few sentences: from hand-written bots to a learned evaluation, then to speed and openings;
- find the book's running example in the repository, draw it, and say what went wrong in it.

## Summary

This book teaches machine learning through one small, real project: a web app for paper soccer, a pencil-and-paper game, and the bots that play it. This chapter says who the book is for and how to read it, teaches the rules of the game exactly, and fixes the vocabulary every later chapter uses: position, pass, complete move, game record, seed. It then tells the project's story in one page, from the first playable version on 2026-11-27 to the faster level 5 and the opening experiments of mid-December, so you know where each later chapter fits. Finally it introduces the running example: a position from a real game between the project's owner and a bot, in which the bot had 185 possible moves, only 15 of them safe, and chose a losing one. That position comes back in the chapters on search, evaluation, learning and diagnosis.

## 0.1 Who this book is for and how to read it

### 0.1.1 Why a game

Machine learning is easiest to learn where you can see the answer. In a game you can: a program either wins or loses, and you can make two programs play a thousand games and count. Games have served artificial intelligence this way since its beginnings (Russell and Norvig's textbook, chapter on games, tells the story). Programs for chess, checkers, backgammon and Go each taught the field something: how to search, how to learn an evaluation from experience, how to combine the two. The pioneers called chess the field's *Drosophila*, after the fruit fly that genetics studied because it breeds fast.

Paper soccer is a good fly. Its rules fit on a postcard, so you can hold the whole game in your head. Yet it is far from trivial: one turn can carry the ball across the whole board in a chain of bounces, so the number of possible turns in a position runs from a handful to hundreds of thousands. A naive program plays it badly, and a good one has to search, evaluate and learn, which is exactly what this book is about.

### 0.1.2 Why this project

This book is built on one repository. Over about three weeks its owner and a set of AI coding agents built a web app for paper soccer, wrote bots of increasing strength, trained a small neural network by self-play to evaluate positions, measured everything in thousands of bot-against-bot games, and recorded each experiment in a research note, including the many that failed. The repository holds the code, the data, the notes and the decisions.

That gives a student something textbooks rarely can: **the whole story of real machine-learning work**, with its numbers, its dead ends and its reasons. You will see a hand-written evaluation lose to a fitted one, a linear model lose to a small network, a promising idea end in "not proven", and a pure speed-up turn into a measurable gain in strength. Every number in the book comes from a file in the repository, and the end of each chapter tells you which.

The project is also small. Its experiments have hundreds to tens of thousands of games, its network has about 1 400 parameters, and its training ran on ordinary processors. That is a strength for learning, because you can read all of it, but it means its results are facts about this game and this code, not general laws of machine learning. The book says so where it matters.

### 0.1.3 Who you are

The book is written for an undergraduate in computer science who has taken a first course in calculus (derivatives, the chain rule), linear algebra (vectors, matrices, the dot product) and probability (random variables, expectation, the binomial distribution), and who has **not** studied machine learning. You do not need to know the language of the engine, Haskell: [Appendix B](appendix-b-reading-haskell.md) teaches what the excerpts use. The training code is in Python, which we assume you can read.

### 0.1.4 How each chapter teaches

Each topic is taught three times, from the general to the specific:

1. **Intuition.** The idea in plain words, with an everyday analogy and a picture, without formulas. If you stop here, you should still have the idea right.
2. **Mathematics.** Definitions, formulas and derivations. Every formula is applied once by hand to the project's own numbers, a *worked example*. The book's tool [`tools/worked.py`](tools/worked.py) computes every worked example too, so you can check the arithmetic.
3. **Case study.** One piece of the project's work: the question it asked and why, the method, the result with its real numbers, and what it means. Then the code that did it, quoted exactly and read line by line.

Every chapter begins with its prerequisites, its learning objectives and a summary, and ends with key takeaways, exercises and a sources table. The exercises come at up to three levels, and each is there because it teaches something the text does not: *check yourself* (the answer is folded right under the question), *pen and paper*, and *with the code*. Solutions to the last two are in [`solutions/`](solutions/). A code exercise needs only this repository, a laptop and at most ten minutes.

Three kinds of box interrupt the text:

> [!WARNING]
> **Pitfall.** A mistake that the project made or nearly made, or a classic one, with how to avoid it.

> [!NOTE]
> **Run it yourself.** A command you can run on a laptop in at most ten minutes, with what it prints. **How this was produced** boxes, in the same colour, say how a result in the text was made and what of it is not in the repository.

### 0.1.5 The book pin

Software changes; a textbook should not change under its reader. The book therefore describes the repository at **one commit**, the *book pin*, named in the [README](README.md). Every code excerpt is quoted from that commit, with its file and line numbers, and the book's checker verifies that the quote is exact. To see the repository as the book sees it, check that commit out with `git checkout 84a9a61`.

### 0.1.6 Reading paths

You need not read the chapters in order. The [README](README.md#reading-paths) gives three paths: one for machine learning (chapters 0, 3, 4, 5, 6, [8](08-diagnosing-a-model.md)), one for games and search (0, 1, 2, 3, 10) and one for research method (0, 3, [9](09-where-does-the-bot-lose.md), 11, 12), and a map of which chapter needs which. All of them start here.

## 0.2 The rules of paper soccer

### 0.2.1 Intuition: a football match on squared paper

Take a sheet of squared paper and draw a rectangle eight squares wide and ten long. In the middle of each short side, draw a small goal two squares wide. Put a dot, the ball, on the centre point.

Two players take turns to move the ball. On your turn you draw a line from the ball to one of the eight neighbouring grid points: up, down, left, right, or diagonally. The ball is now at the end of your line. Lines can never be drawn twice, and you cannot draw along the edge of the pitch. If the ball lands on a point that some line already touches, or on the edge, it *bounces*: you must draw again. Your turn ends when the ball lands on a fresh point.

You win by putting the ball into your opponent's goal. You lose if you put it into your own, and you also lose if, when you must draw, no line from the ball is allowed: you are *stuck*.

That is the whole game. What makes it interesting is the bounce. Early in a game few points are touched, so a turn is usually a single line. Later the middle of the board fills with lines, and a clever player can string together a long chain of bounces that carries the ball across the board, ideally into the opponent's goal, or into a corner where the opponent has nowhere to go.

![The empty 10 × 8 board with coordinates](figures/00-empty-board.svg)

*Figure 0.1.* The empty 10 × 8 board as the project draws it. The grid points are the light dots; the thick outline is the edge of the field and the two goal mouths. The ball (black) starts on the centre point, $(4, 5)$. The first player attacks the top goal, the second player the bottom one. Made with `python3 docs/book/tools/board.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json --passes 0 --labels --out docs/book/figures/00-empty-board.svg`.

### 0.2.2 The rules, precisely

A program cannot play "roughly" by the rules, so the project wrote them down exactly, as numbered rules R01, R02, … in its product brief (`.ai/specs/product-brief.md`). This section restates them in the form the code uses, and gives the rule numbers in parentheses so you can find them in the brief and in the code's comments. Figure 0.1 shows the board.

**The board** (rule R05). The project allows two sizes, 10 × 8 and 8 × 8 squares; the first number is the *length*, from goal to goal, the second the *width*. This book always uses 10 × 8 unless it says otherwise. A grid point is a pair $(x, y)$ of integers. $x$ runs across the board from 0 to the width (8); $y$ runs along it, from goal to goal, from 0 to the length (10). The line $y = 0$ is the top goal line and $y = 10$ the bottom one, so $y$ grows *downwards*, as on a computer screen. The centre is $(4, 5)$.

Each goal is two squares wide, centred on its goal line: its *posts* are the points $(3, 0)$ and $(5, 0)$ at the top, $(3, 10)$ and $(5, 10)$ at the bottom, and the middle of the goal line is $(4, 0)$ or $(4, 10)$. The goal itself is the three points just outside the field: $(3, -1)$, $(4, -1)$, $(5, -1)$ at the top and $(3, 11)$, $(4, 11)$, $(5, 11)$ at the bottom. Counting them is a first small exercise in describing the board as data. The field has $9 \times 11$ points, since $x$ takes 9 values and $y$ takes 11, and the goals add $2 \times 3$; on the 10 × 8 board that is **99 field points and 6 goal points** (on 8 × 8, 81 field points and 6 goal points; `worked.py` example 0.1).

**A pass** (rule R02) moves the ball from its point to one of its eight neighbours, along the segment between them, provided that:

- the segment has not been used before in this game;
- the segment does not run along a side of the board. Every segment between two neighbouring points of the same side counts as used from the start. The exception is the goal line between the posts: a pass may run along it, from a post to the middle or back (rule R12);
- the target is on the field, or is a goal point reached from that goal's line. A pass enters a goal only from a point of the goal line between the posts, that is a post or the middle point. From the middle the ball can enter the goal in three directions (straight or diagonally); from a post in two (straight, or diagonally towards the middle), since the third diagonal would leave the goal. On the empty board that makes 7 ways into each goal.

**Occupied points** (rule R03). A point is *occupied* if a used segment touches it, or if it lies on a side of the board. The middle of each goal line does not count as a side point, so it is not occupied at the start (R12); the posts are side points, so they are occupied.

**A move** (R03) is one player's sequence of passes. After a pass, if the ball lands on a point that was occupied *before that pass*, it bounces and the same player must pass again. The move ends when a pass lands on a point that was not occupied before. We will call such a move a **complete move**, to keep it apart from a single pass.

**Endings** (R04 says what wins and loses, R06 that a goal ends the game at once, R07 that being stuck does too). The game ends at once when:

- a pass enters the opponent's goal: the passer wins (a *goal*);
- a pass enters the passer's own goal: the passer loses (an *own goal*);
- the player who must pass has no legal pass: that player is *stuck* and loses.

There are no draws. Every pass draws a segment that can never be drawn again, and the board has finitely many segments, so every game ends after finitely many passes; and each of the three endings names a loser.

A subtle point follows from the rules: you can only be stuck **in the middle of a move**. A move always ends on a point $p$ that was free: not a side point, and touched by no segment. Now exactly one segment touches it, the one just drawn. If $p$ is inside the field ($1 \le x \le 7$, $1 \le y \le 9$), all eight neighbours are field points, and no segment from $p$ runs along a side, since a side segment joins two side points and $p$ is not one; so seven passes are legal. The only free points that are not inside are the goal-line middles $(4, 0)$ and $(4, 10)$, and from these the passes along the goal line and into the goal are allowed (R12), so again seven are legal. The next player always has a pass. In the middle of a move, though, a bounce can bring the ball to a point whose every segment is already drawn. The project's engines check after every pass, so such a bounce ends the game at that moment.

**Who moves first.** The first player attacks the top goal, $y = -1$; the second attacks the bottom goal, $y = 11$. In the app the human moves first by default, but may choose to let the bot start.

> [!TIP]
> **Key idea.** A position is decided completely by which segments are drawn, where the ball is, and whose turn it is (and, in the middle of a move, the fact that the mover must pass again; between moves this is never the case). Everything else, such as the order in which the segments were drawn, does not matter for the rest of the game.

### 0.2.3 Two engines for one set of rules

The project implements the rules twice. The *readable engine* stores the drawn segments as a set and has one function per rule; it is written to be checked by eye and is the reference. The *bitboard engine* stores the same information in a few 128-bit machine words and is built for speed; the bots search with it. A test suite plays random games on both and checks, after every pass, that they agree on the legal passes, the occupied points and the result. Only the empty-board geometry (where the sides and goals are) is shared code. [Chapter 1](01-games-as-search.md#15-bitboards) explains bitboards; for now the lesson is a habit you will meet again: **when you write a fast version of something, keep a slow, obviously correct version and test one against the other.**

## 0.3 Positions, moves and game records

### 0.3.1 Intuition: a game is a path

Think of all the positions of paper soccer as places on a vast map. The empty board is the starting place. Each complete move takes you from one place to another, and a game is a path from the start to an ending. A player's decision is a choice of road at each place. [Chapter 1](01-games-as-search.md#11-game-trees) will turn this map into a *game tree* and search it; this section fixes the words.

Two different roads can lead to the same place. Suppose that, in the middle of a move, the ball bounces on a point where two continuations are open, and both, after a few more bounces, end the move on the same point with the same set of drawn segments. These are two different *sequences of passes* but one *complete move*: they reach the same position, so for the rest of the game they are the same thing. A program that treated them as different would do the same work twice. The project's *move generators*, the functions that list the complete moves of a position, therefore merge pass orders that reach the same position.

### 0.3.2 Positions and moves as mathematics

We write $s$ for a position. On a board of a given size, $s$ consists of:

- the set $\mathcal{E}$ of drawn segments, each an unordered pair of neighbouring points;
- the ball's point;
- the side to move;
- whether the side to move is in the middle of a move (must pass again after a bounce).

We write $A(s)$ for the set of **distinct legal complete moves** in $s$, two moves being the same when they reach the same position, and $s \cdot a$ for the position after move $a \in A(s)$. A game is a sequence $s_0, s_1 = s_0 \cdot a_0, s_2 = s_1 \cdot a_1, \dots$ that stops at an ending. Notation is collected in [Appendix C](appendix-c-notation.md).

**How big is $A(s)$?** On the empty board it is small: the ball is on the centre, all eight neighbours are free, so every pass ends the move and $\lvert A(s_0) \rvert = 8$. Later it can be enormous. Suppose a move reaches a run of bounce points where, at each, the ball has a few free continuations, and the chain can be many passes long. The number of pass sequences then grows exponentially with the length of the chain: with 3 continuations at each bounce and a chain of 10 passes that is $3^{10} = 59\,049$ sequences. Many of them reach the same position, which is why merging matters, but the number of distinct complete moves can still be large. The project measured a dense random position with about 16 000 distinct complete moves, and in the densest random positions hundreds of thousands, that is more than 100 000. In such a position even the search's first, shallowest pass over the moves took about 18 seconds. [Chapter 1](01-games-as-search.md#173-case-study-the-clock-and-its-hard-cap) shows how the search copes.

This is the first way paper soccer differs from chess. In chess, by the usual textbook estimate, a position has about 35 legal moves on average, and a few hundred at the very most. In paper soccer the number of moves varies from a handful (7 after the very first pass, exercise 0.6) to more than 100 000, by four orders of magnitude, from position to position. A program cannot afford to treat every position alike.

### 0.3.3 Game records

A **game record** is the list of a game's passes in order. Replaying it from the empty board reproduces every position of the game, because the rules are deterministic. The project stores games in two forms.

The server saves a game as JSON. Each pass has its start and end point, who made it, which move it belongs to, and whether it bounced:

```json
{ "bounce": false, "by": "bot", "from": { "x": 4, "y": 5 }, "move": 0, "to": { "x": 3, "y": 4 } }
```

The test fixtures and the research tools use a shorter form: the board size, then one direction per pass, `N NE E SE S SW W NW`, starting from the centre. North is towards the top goal, so `N` decreases $y$. The record `NW NW NE E` means: from $(4, 5)$ to $(3, 4)$, to $(2, 3)$, to $(3, 2)$, to $(4, 2)$. A direction list does not say where moves end, because that follows from the rules.

### 0.3.4 Determinism and seeds

Every bot in the project is **deterministic** when it searches by a node budget (defined below): the same position and the same settings give the same move. Where a bot or an experiment needs randomness, for instance to open games with a few random passes so that two bots do not play the same game over and over, it draws its random numbers from a pseudo-random generator started from a **seed**, a number written down with the experiment. The same seed gives the same "random" choices, so the whole experiment can be repeated exactly, game for game.

There is one important exception. A bot can be limited in two ways: by a **node budget** (it may examine a fixed number of positions) or by a **clock** (it may think for a fixed time, such as one second). A run by node budget is reproducible on any computer. A run on the clock is not: a faster computer examines more positions in a second, and so may choose a different move. The app plays on the clock, because a human will not wait; the experiments mostly use node budgets, because they must be repeatable. [Chapter 1](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second) returns to this, and [chapter 10](10-speed-is-strength.md#101-what-speed-is-worth) measures what a faster computer is worth.

> [!WARNING]
> **Pitfall: games that do not vary.** Determinism has a cost. Two deterministic bots that start from the same position play the same game every time, so a "1000-game match" between them can be one game repeated a thousand times. The project avoids this by starting games from seeded random openings, and [chapter 11](11-openings-and-limits.md#112-games-that-do-not-vary) shows how it measured how much variety those openings really give.

## 0.4 The project in one page

This section is a map of the book's territory. Each step is told in full in a later chapter; here you only need the order of events and the shape of the story. Figure 0.2 draws it.

```mermaid
flowchart LR
  A["Rules and two engines<br/>first playable version<br/>(27 Nov)"] --> B["Hand-written bots<br/>alpha-beta, MCTS<br/>(chapters 1, 2)"]
  B --> C["Measuring strength<br/>tactical suite, tournament<br/>(30 Nov, chapter 3)"]
  C --> D["A learned evaluation<br/>linear, then a small network<br/>(1–7 Dec, chapters 4–6)"]
  D --> E["Diagnosis studies<br/>features, targets, data<br/>(11–14 Dec, chapters 7–9)"]
  E --> F["Speed<br/>2.05 times faster<br/>(16 Dec, chapter 10)"]
  E --> G["Openings<br/>not proven<br/>(15–16 Dec, chapter 11)"]
```

*Figure 0.2.* The project's story, with the chapters that tell each part. Dates are in 2026.

**The game and its engines (late November).** On 2026-11-27 the first playable version was in place: the rules as two engines (section 0.2.3), a web server, a browser front end, and the first bots. The weakest bots look a fixed number of complete moves ahead with *alpha-beta search* and score the positions they reach with a hand-written formula, an *evaluation*: a function that says how good a position looks without looking further ahead; another uses *Monte Carlo tree search*, which plays many quick random games from a position and prefers the moves whose games went well. [Chapter 1](01-games-as-search.md) teaches both.

**Hand-written knowledge.** The project then wrote better evaluations by hand: one that prefers to keep the ball near its own goal early in the game (the *retreat* evaluation), one that changes its mind as the board fills (*phase-aware*), one that counts how many ways the ball still has into each goal (*goal access*). It also fitted the weights of one evaluation to the results of games, the first appearance of learning in the project. [Chapter 2](02-evaluation-by-hand.md) teaches these.

**Measuring strength (end of November).** To know which bot is stronger you must make them play, many times, and count. The project built a suite of 44 tactical positions in which a program had proved which moves are safe ([section 0.5.4](#054-was-it-avoidable) defines "safe"), a tool that plays matches and tournaments, and a way to turn results into *Elo ratings*, a scale on which a difference in points predicts the share of games the stronger side wins, with *confidence intervals*, ranges that show how precisely a result was measured. A tournament on 2026-11-30 put the strongest bots on one scale. [Chapter 3](03-measuring-strength.md) teaches the statistics.

**A learned evaluation (early December).** Instead of writing the evaluation by hand, the project learned it from games the bot played against itself. First a linear model (a weighted sum of numbers that describe the position), then a small neural network ([chapter 5](05-neural-networks.md#523-case-study-the-shape-of-the-projects-network) explains its shape: 19 inputs, 64 hidden units, 1 output), trained from zero by *self-play*: play thousands of games, fit a model to their results, keep the new model only if it beats the old one. The network became **level 5**, the strongest of the app's five levels ([section 0.4.1](#041-the-five-levels-of-the-app)), on 2026-12-07; in a final tournament it finished about 110 Elo above the linear model it replaced. Chapters [4](04-supervised-learning.md#41-supervised-learning-data-labels-model-and-loss), [5](05-neural-networks.md#52-the-multilayer-perceptron) and [6](06-self-play.md#63-self-play-and-the-generation-loop) teach supervised learning, neural networks and self-play from this case.

**Diagnosis (mid-December).** Could the network be improved? The project asked several precise questions: would a richer description of the position help, or more data, or training the network to predict more than the game's result, or training it on the moves the search itself chose? Each question had a decision rule written down before the experiment ran. Most answers were "no gain" or "worse": more data helped a little, richer inputs and extra targets did not. A separate study asked [*where* level 5 loses its games](09-where-does-the-bot-lose.md). Chapters [7](07-representations.md#71-what-a-representation-is), [8](08-diagnosing-a-model.md) and [9](09-where-does-the-bot-lose.md) teach representation, diagnosis and experimental design from these studies, and treat the negative results as results.

**Speed and openings (mid-December).** Two last programmes asked about search rather than knowledge. Making the search faster without changing a single move it plays (checked by a [*checksum*](10-speed-is-strength.md#1042-the-mathematics-identity-checksums-and-floating-point), a short fingerprint of the move, score, depth and node count the search returns in 300 test positions, which must not change) gave a 2.05 times faster level 5. Of a 400-game match against the old one, 376 games counted ([chapter 3](03-measuring-strength.md#323-case-study-the-faster-level-5s-score) says why), and the faster level 5 won 220 of them, 58.5%, which is about +60 Elo; the 95% interval, the range of values consistent with the games, was +28 to +98, so the gain is real. [Chapter 3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) teaches how these numbers are computed. Giving level 5 more time for its first ten moves, on the other hand, looked like a clear gain in a first match, but that match turned out to repeat too few distinct games; three follow-up runs designed to fix this did not confirm the gain, and the programme ended "not proven". Chapters [10](10-speed-is-strength.md#106-from-the-benchmark-to-the-games-the-release) and [11](11-openings-and-limits.md#115-the-verdict-not-proven) tell these stories, and [chapter 12](12-research-method.md) draws the lessons on method.

**How the work was organised.** The owner decided what to build and accepted or rejected results; AI coding agents wrote most of the code, ran the experiments and wrote the notes. Work was planned as numbered *epics* and *stories*, which is why the repository's files are full of names like E43 and S01. The book uses descriptive names instead and maps the project's names in [Appendix D](appendix-d-glossary.md#index-of-project-terms).

### 0.4.1 The five levels of the app

At the book pin, the app offers five bot levels, weakest first:

| Level | Its id in the code | What it is | Chapter |
|---|---|---|---|
| 1 | `ab2` | alpha-beta search, 2 complete moves deep, with a simple evaluation | 1 |
| 2 | `ab4` | the same, 4 complete moves deep | 1 |
| 3 | `ab-retreat4` | alpha-beta, 4 deep, with the retreat evaluation and a guard against conceding a goal | 2 |
| 4 | `search-access` | the engine's full search ([chapter 1](01-games-as-search.md#143-case-study-the-engines-search)) with the goal-access evaluation, up to 1 s per move | 2 |
| 5 | `search-learned-mlp` | the same search with the learned evaluation (the released network), up to 1 s per move | 5 |

The Monte Carlo tree search bot (`mcts`), level 3 when the running example was played, was later replaced by the retreat bot.

A test in the repository checks that each level beats the one below it in a seeded series of games, so the order is measured, not assumed.

## 0.5 The running example

### 0.5.1 The game

On 2026-11-28 the project's owner played a game against the Monte Carlo tree search bot (`mcts`), which was then level 3. The bot moved first and so attacked the top goal; the owner attacked the bottom one. The game is committed as `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`, and the same passes, as directions, as `test/fixtures/owner-trap-1.txt`.

The game had **158 passes in 52 moves**, an average of **3.04 passes per move**. The bot made 92 passes in 26 moves, 3.54 per move; the owner made 66 passes in 26 moves, 2.54 per move. The longest move had 11 passes (`worked.py` example 0.2). The owner won with a goal.

### 0.5.2 The position

The book's running example is the position after the first **148 passes** of that game. The bot is to move. Figure 0.3 shows it.

![The running example: the position after 148 passes](figures/00-running-example.svg)

*Figure 0.3.* The running example: the owner's game against the Monte Carlo tree search bot after 148 passes, the bot (blue, attacking the top goal) to move, the ball (black) at $(2, 5)$. The owner's lines are red. Made with `python3 docs/book/tools/board.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json --passes 148 --labels --out docs/book/figures/00-running-example.svg`.

Look at Figure 0.3 the way a player would. The top half of the board, the bot's attacking half, is full of lines: the two players have fought there for most of the game. The bottom half, near the bot's own goal, is still nearly empty, apart from a few lines in the middle. The ball sits on the left, at $(2, 5)$, at the border between the crowded half and the empty one. Any move that leaves the ball on a point from which the owner can bounce down through the lines of the lower middle threatens the bot's own goal.

### 0.5.3 What happened

The bot played two passes: north to $(2, 4)$, a point already touched, so it bounced, and south-west to $(1, 5)$, a fresh point, which ended its move. The owner then found an **8-pass chain**: seven bounces down through the lines of the lower middle and then into the bottom goal at $(4, 11)$. Figure 0.4 shows the bot's move and the owner's reply as dashed lines.

![The end of the game: the bot's move and the owner's winning chain](figures/00-running-example-end.svg)

*Figure 0.4.* What happened next: the bot's two-pass move (blue, dashed) and the owner's eight-pass reply into the bottom goal (red, dashed). The circle marks where the ball ended, in the goal. Made with `python3 docs/book/tools/board.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json --passes 148 --then 10 --out docs/book/figures/00-running-example-end.svg`.

### 0.5.4 Was it avoidable?

Yes, and the project proved it. Its tactical suite ([chapter 1](01-games-as-search.md#183-case-study-the-running-example-and-the-tactical-suite)) contains this position under the name `owner-trap-1-148`. Say that a move *loses at once* if it ends the game against the mover: an own goal, or getting stuck. For every case in the suite, a program enumerated *every* distinct complete move and, for each, every reply of the opponent, and called a move **safe** if it wins, or if it does not lose at once and the opponent has no reply that scores, and no reply after which every one of the mover's moves loses at once. In the running example the bot had **185 distinct complete moves** (all of them, safe or not), and **15** of them were safe. Fifteen out of 185 is $15/185 = 0.081$, that is **8.1%**; the other **170 unsafe moves, 91.9%**, each either loses at once or allows the owner a winning reply (`worked.py` example 0.3).

So a bot choosing at random would pick an unsafe move more than nine times in ten: about one time in four ($51/185$) it would lose at once, and about two times in three ($119/185$) it would leave the opponent a winning reply. The Monte Carlo bot did not find one of the fifteen. Why not, and what a stronger bot does instead, is the question of the next chapters:

- **[Chapter 1](01-games-as-search.md#113-case-study-the-running-examples-tree)** draws the top of this position's search tree and [shows](01-games-as-search.md#183-case-study-the-running-example-and-the-tactical-suite) that the 170 unsafe moves are all of the simplest kinds: 51 lose at once and 119 let the owner score with one reply. A search that looks one reply ahead, with a *threat check* at its leaves, therefore rejects every one of them, while level 1, level 2 and the Monte Carlo bot chose a safe move in only 2 of the 44 cases of the tactical suite each.
- **[Chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)** computes the hand-written features of the position: how far the ball is from each goal, where the mover's next move can end, how crowded the area near each goal is. With weights fitted to game results, those features rank 14 of the 15 safe moves first among the 185, without looking ahead.
- **Chapters [4](04-supervised-learning.md#423-case-study-the-running-example-under-the-first-linear-learned-evaluation) and [5](05-neural-networks.md#533-case-study-the-released-networks-verdict-on-the-running-example)** feed those features to the first linear learned evaluation and to the network, and compute by hand the probability each gives that the side to move wins: about 4% and about 7% for the bot. The linear model had judged the game lost long before the blunder.
- **[Chapter 8](08-diagnosing-a-model.md#823-case-study-the-running-examples-185-moves-under-the-released-network)** asks how the network *orders* the 185 moves, which a value alone does not settle. It puts all 15 safe moves among its top 35 of the 134 moves that do not end the game (an *AUC* of 0.9070, on a scale where 0.5 is a random order and 1 a perfect one), while the first linear learned evaluation orders them worse than at random. It also plays out early positions many times, to ask how much any evaluation can know there.

> [!NOTE]
> **Run it yourself.** Draw the position, the move before it, or any other moment of the game, with the book's drawing tool (Python 3, standard library only, under a second):
>
> ```bash
> python3 docs/book/tools/board.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json \
>     --passes 148 --labels --out /tmp/position.svg
> ```
>
> Open `/tmp/position.svg` in a browser. Change `--passes` to see other moments; add `--then K` to show the next `K` passes dashed. The tool only draws a recorded game; it does not check the rules.

> [!NOTE]
> **How this was produced.** The game was played in the app by the owner on 2026-11-28 and saved by the server. The tactical case was mined from it by `bot-tune mine` (`bot-tune` is the project's offline tool for matches and analysis) and proved by an exhaustive enumeration with a budget of $10^7$ positions; it is the third line of `test/fixtures/tactics.txt`, which lists the 148 passes before the position, the 15 safe moves and the total of 185 moves. The test suite re-proves every case on each run.

### 0.5.5 Reproducing the position

Because the position is defined by a committed record and a pass count, it needs no seed: replaying the first 148 passes of `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json` (or of the direction list in `test/fixtures/owner-trap-1.txt`) from the empty 10 × 8 board gives it exactly, on any computer. The same 148 directions are the third field of the line `owner-trap-1-148` in `test/fixtures/tactics.txt`, which is how the engine's tests load it.

## 0.6 What the rest of the book does with all this

The chapters ahead follow the project's own path, but each is first a chapter of a textbook. [Chapter 1](01-games-as-search.md) teaches search in general and then shows the project's search. [Chapter 2](02-evaluation-by-hand.md) teaches how a program judges a position without looking ahead. [Chapter 3](03-measuring-strength.md) teaches statistics in general and then shows how the project measured its bots. Chapters [4](04-supervised-learning.md) to [6](06-self-play.md) teach supervised learning, neural networks and the reinforcement-learning idea of self-play, with the project's network as the case. Chapters [7](07-representations.md) to [9](09-where-does-the-bot-lose.md) teach how to diagnose a learned model and design an experiment that answers a causal question. Chapters [10](10-speed-is-strength.md) and [11](11-openings-and-limits.md) teach performance work and the limits of measurement. [Chapter 12](12-research-method.md) collects the lessons on research method.

Three habits of the project recur throughout, and are worth naming now:

1. **Measure, do not assume.** A change is better only when it wins more games, by a margin larger than the noise. [Chapter 3](03-measuring-strength.md#31-win-rates-and-their-noise) shows how large the noise is.
2. **Decide before you look.** Each experiment wrote down its decision rule (what result means what) before the first game was played, and kept to it. [Chapter 3](03-measuring-strength.md#37-decision-rules-committed-before-the-results) introduces the idea; chapters [9](09-where-does-the-bot-lose.md), [11](11-openings-and-limits.md#115-the-verdict-not-proven) and 12 show why it matters.
3. **Keep a reference.** Two engines checked against each other, a speed-up checked by a checksum of its search results, a learned model checked against simple baselines. Something trusted to compare against makes a mistake visible.

## Key takeaways

- Paper soccer is played on a grid: a pass moves the ball to a neighbouring point along an unused segment; landing on an occupied point bounces the ball and the same player passes again; a goal wins, an own goal or being stuck loses. There are no draws.
- A **complete move** is all the passes of one turn. Different pass orders that reach the same position are the same complete move.
- The number of complete moves in a position ranges from a handful (8 on the empty board, 7 after the first pass) to tens of thousands or more in crowded positions, which shapes everything a paper-soccer program does.
- A **position** is the drawn segments, the ball's point and the side to move (and, mid-move, that the mover must pass again); a **game record** of passes reproduces every position of a game.
- Experiments are made repeatable by deterministic bots and **seeds**. Runs by node budget are repeatable on any machine; runs on the clock are not.
- The project went from hand-written bots to a learned evaluation trained by self-play, then studied why it loses, made it faster (+60 Elo) and tested better openings ("not proven").
- The running example is the position after 148 passes of the owner's game against the Monte Carlo bot: 185 moves, 15 safe, and the bot chose a losing one.

## Exercises

### Check yourself

**Exercise 0.1.** The ball is on a point that no segment touches and that is not on a side. You pass it to a neighbouring point that one segment already touches. What happens next?

<details><summary>Answer</summary>

The ball bounces: the target point was occupied before the pass, so the move does not end and you must pass again from there (rule R03). Your move ends only when a pass lands on a point that was not occupied before it.

</details>

**Exercise 0.2.** What is the difference between a pass and a complete move, and why does a program that plays the game care?

<details><summary>Answer</summary>

A pass is one step of the ball; a complete move is all the passes of one turn, bounces included. The program chooses complete moves, because the opponent replies only when the move is complete; and many different pass orders can give the same complete move, so treating each pass sequence separately would repeat work, sometimes thousands of times.

</details>

**Exercise 0.3.** A bot is run twice on the same position, once with a budget of 200 000 nodes and once with a limit of one second. Which run gives the same move on a different computer, and why?

<details><summary>Answer</summary>

The node-budget run. A node budget fixes the amount of work in positions examined, which does not depend on the machine. A time limit fixes the wall-clock time; a faster computer examines more positions in that time and can reach a different conclusion.

</details>

**Exercise 0.4.** In the running example, which goal does the bot attack, and which player scored at the end?

<details><summary>Answer</summary>

The bot moved first, so it attacks the top goal ($y = -1$). The owner, the second player, attacks the bottom goal and scored there, at $(4, 11)$, with an eight-pass chain.

</details>

**Exercise 0.5.** Why does the project keep a slow, readable engine when the bots only use the fast one?

<details><summary>Answer</summary>

As a reference. The readable engine follows the rules one function at a time and can be checked by eye; a test suite checks that the fast engine agrees with it after every pass of many random games. A bug in the fast engine then shows up as a disagreement instead of as a silently wrong game.

</details>

### Pen and paper

**Exercise 0.6.** On the empty 10 × 8 board, list the legal passes from the centre and say which of them end the move. Then do the same from the point $(4, 4)$ after the single pass `N` has been played by the first player (so it is now the second player's turn, with the ball on $(4, 4)$).

**Exercise 0.7.** Count the field points, the goal points and the side points (the points that lie on a side of the board and are occupied from the start) of the 10 × 8 and the 8 × 8 boards. Use the rules of [section 0.2.2](#022-the-rules-precisely) and the definition the code uses (`Board.onSide`): a side point is a field point with $x = 0$, $x = 8$, $y = 0$ or $y = $ the length, *except* the middle of each goal line, which is not a side point (rule R12); the posts are side points.

**Exercise 0.8.** A move reaches a point from which a chain of bounces can continue. Suppose that at each bounce point there are exactly 3 free continuations, and that every chain ends after exactly 6 passes.

1. How many pass sequences are there?
2. If these sequences reach only 40 distinct positions, how many times, on average, is each position reached?
3. The running example's position has 185 distinct complete moves, 15 of them safe. A bot picks one complete move uniformly at random. What is the probability that it picks a safe move? And if the same bot faced two such positions, independently, what is the probability that it plays safely in both?

### With the code

**Exercise 0.9.** Use `docs/book/tools/board.py` to draw the position after 145 passes of the running example's game, the moment before the owner's move that led to the running example. Then draw the whole game (`--passes 158`). Describe in two sentences what the owner's move after pass 145 did.

**Exercise 0.10.** Write a short Python script (standard library only) that reads `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json` and prints, for each player, the number of moves, the number of passes and the number of passes that bounced. Each pass has the fields shown in section 0.3.3; the field `by` is `"bot"` or `"human"` (the owner). Check your totals against section 0.5.1.

## Sources

| Claim | Source |
|---|---|
| The first playable version was in place on 2026-11-27 | `AGENTS.md:11` |
| The rules: the ball starts at the centre; a pass; occupied points and bounces; goals and own goals; the board sizes; the game ends at once; stuck | `.ai/specs/product-brief.md:325-331` |
| The goal-line exception: the middle of the goal line is not occupied, passes may run along the goal line, the posts stay occupied | `.ai/specs/product-brief.md:336` |
| The coordinates: $x$ across, $y$ goal to goal, the first player attacks the top goal; the goal points | `src/PaperSoccer/Board.hs:1-11` |
| The goal posts at width/2 ± 1; the centre | `src/PaperSoccer/Board.hs:142-149` |
| Side segments, with the goal-line exception | `src/PaperSoccer/Board.hs:176-184` |
| 10 × 8: 99 field points and 6 goal points; 8 × 8: 81 and 6 | derived: `worked.py` example 0.1 |
| Entering a goal only from the goal line (7 ways on the empty board); being stuck only in the middle of a move; the engines check after every pass; who moves first | `docs/engine.md:322`,  `docs/engine.md:30-36` |
| Two engines, pure, sharing only the empty-board geometry, compared by the agreement suite | `docs/engine.md:9-12`, `docs/engine.md:28` |
| A dense random position with about 16 000 complete moves, its first iteration about 18 s; hundreds of thousands in the densest | `docs/engine.md:90` |
| Determinism: same position and seed, same answer; on the clock the answer depends on the machine | `docs/engine.md:67` |
| The five public levels and their algorithms | `docs/engine.md:47-53` |
| Level 5 is the network since 2026-12-07 (the owner's decision D38), about 110 Elo above the linear model | `docs/engine.md:55` |
| The network: 19 → 64 → 1, about 1 400 parameters; the self-play loop; 110 Elo above the previous top level | `README.md:95`, `README.md:100-104` |
| The tactical suite has 44 cases; the plain alpha-beta and Monte Carlo bots play the safe move in 2 each | `docs/engine.md:74` |
| The Monte Carlo bot was level 3 until it left the public list | `docs/engine.md:59` |
| The hand-written evaluations (retreat, phase-aware, goal access) and the fitted weights | `docs/engine.md:93`, `docs/engine.md:111` |
| A test checks that each level beats the one below it | `docs/engine.md:57`, `docs/engine.md:72-73` |
| Move generators merge pass orders that reach the same position | `docs/engine.md:64`, `docs/engine.md:85` |
| The root trap filter | `docs/engine.md:116` |
| The first opening match looked like a clear gain, and its games were few distinct lines | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:84-96` |
| The project ran from 2026-11-27 to the book pin, 2026-12-17; 45 000 self-play games, a 16 740-game tournament | `AGENTS.md:11`, `README.md:101`, `README.md:104` |
| The tournament of 2026-11-30 | `.ai/specs/research/2026-11-30-bot-tournament/README.md:1-5` |
| More data helped a little; extra targets made the model worse; the search's chosen moves were not a better target (the move-ranking study) | `.ai/specs/research/2026-12-13-a-more/README.md:161`, `.ai/specs/research/2026-12-13-extra-targets/README.md:108`, `.ai/specs/research/2026-12-13-move-ranking/README.md:80` |
| A richer description of the position (the project's "node matrix") was reliably worse | `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md:144` |
| The faster level 5: 2.05 times the speed, +60 Elo, 95% interval +28 to +98; identical moves on 300 positions | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:119-120`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:9` |
| The opening clock: "not proven" | `.ai/specs/research/2026-12-16-opening-clock4/README.md:148` |
| The running example's game: owner (second) against the Monte Carlo bot (first), won by the owner with a goal at $(4, 11)$; 158 passes | `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json` |
| 158 passes in 52 moves (3.04 per move); the bot 92 in 26 (3.54), the owner 66 in 26 (2.54); the longest move 11 passes | derived: `worked.py` example 0.2 from the game file |
| The bot's move N, SW after 148 passes and the owner's 8-pass reply into the goal | `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`; derived: `board.py --passes 148 --then 10` |
| The game as directions | `test/fixtures/owner-trap-1.txt:1-3` |
| The case `owner-trap-1-148`: 148 passes, 15 safe moves of 185; the definition of safe; the proof budget of $10^7$ | `test/fixtures/tactics.txt:1-3` |
| How the suite's cases were made and proved | `docs/engine.md:136-138` |
| 15/185 = 8.1% safe; 170 unsafe, 91.9% | derived: `worked.py` example 0.3 |
| A random move: 51/185 (about one in four) loses at once, 119/185 (about two in three) allows a scoring reply | derived: 51 and 119 from chapter 1, section 1.8.3, over the 185 moves of `worked.py` example 0.3 |
| A free end point leaves 7 legal passes; 7 complete moves after the first pass `N` | derived: the pass rules above (R02, R12); exercise 0.6 and its solution |
| The release match: 376 of 400 games counted, 220 won, 58.5% | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:86-95`; derived: $220/376 = 0.585$ (chapter 3, example 3.5) |
| What later chapters find about the running example: 51 lose at once and 119 allow a scoring reply; the fitted hand weights rank 14 of the 15 safe moves first; about 4% (0.0445) and about 7% (0.0717) for the bot; the linear model judged the game lost long before; the network ranks all 15 safe moves in its top 35 of 134, AUC 0.9070, the linear model worse than at random | derived: chapter 1, section 1.8.3; chapter 2, section 2.2.2; chapter 4, section 4.2.3 (`worked.py` example 4.2); chapter 5, section 5.3.3; chapter 8, section 8.2.3 (`worked.py` example 8.5) |
