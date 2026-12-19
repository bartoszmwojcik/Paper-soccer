# Chapter 1. Games as search

**Prerequisites:** [chapter 0](00-preface-and-the-game.md) (the rules, positions, complete moves, the running example); from your courses, recursion, trees, logarithms, geometric series and a little probability.
**Reading time:** about 1 h 30 min, plus about 1 h for the exercises.

## Learning objectives

After this chapter you can:

- draw the game tree of a position and state its branching factor, depth and leaves;
- compute a minimax value by hand, and show that negamax computes the same value with one rule;
- run alpha-beta pruning by hand, derive its best-case number of leaves, and explain why move ordering decides how close it gets to that case;
- explain iterative deepening, principal-variation search, late-move reductions, killer moves and the transposition table, and what each costs and saves;
- compute a Zobrist hash incrementally and bound the chance that two positions share one;
- tell a node budget from a clock, convert one into the other with a node rate, and say which makes an experiment repeatable;
- explain the horizon effect and how the threat check at the leaves and the root trap filter handle it in the running example;
- run the UCT rule of Monte Carlo tree search by hand, and explain why the project's Monte Carlo bot lost the running example.

## Summary

To choose a move, a program looks ahead: it imagines each of its moves, each reply, each answer to the reply, and picks the move whose consequences are best if the opponent also plays well. This chapter teaches that idea, the game tree and its *minimax* value, and the techniques that make it affordable when a position has hundreds of moves: alpha-beta pruning, move ordering, deepening one level at a time, remembering positions already searched, and storing the board as bits. It then teaches how the project handled what lies beyond the search's horizon, Monte Carlo tree search, and an exact endgame prover. In the running example, 170 of the 185 moves lose at once or to a reply, and a search that looks one reply ahead rejects them all; the older bots kept only the 10 or 12 moves a simple score liked best, and the 15 moves that score liked best were all unsafe.

## 1.1 Game trees

### 1.1.1 Intuition: a map of futures

Imagine drawing the position you must move in as a dot. From it you draw an arrow for each move you could make, each ending in a dot: the position after that move. From each of those you draw an arrow for each reply of your opponent, and so on. The drawing is a *tree*: one dot at the top, branching downwards.

A game played out is one path down this tree, to a dot where the game has ended. The tree contains everything that can happen; the whole problem is that it is far too big to draw.

### 1.1.2 The mathematics: trees, branching factor, depth

A **game tree** has a **root**, the position $s$ we must move in. Each **node** is a position; the children of $s$ are the positions $s \cdot a$ for $a \in A(s)$ ([chapter 0](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics) defined $A(s)$, the distinct legal complete moves, and $s \cdot a$, the position after move $a$). A node with no children is a **leaf**. A leaf is **terminal** if the game is over there; other leaves are leaves only because we stopped drawing.

In this book, as in the project's code, one step down the tree is one **complete move**. Chess programmers call one move of one side a *ply*; here a ply is a complete move, and we count depth in plies. The **depth** of a node is the number of moves from the root to it; a search *to depth $d$* stops at depth $d$. The **branching factor** $b$ of a node is its number of children, $\lvert A(s) \rvert$; "the" branching factor of a game is an average.

If every node had $b$ children, the tree to depth $d$ would have

$$
1 + b + b^2 + \dots + b^d = \frac{b^{d+1} - 1}{b - 1}
$$

nodes, $b^d$ of them leaves at depth $d$. For $b \ge 2$ the leaves are more than half of all nodes: since $b - 1 \ge 1$, the inner nodes number $(b^d - 1)/(b - 1) \le b^d - 1 < b^d$, fewer than the $b^d$ leaves. This exponential growth is the central fact of game search: every technique in this chapter removes nodes, makes nodes cheaper, or chooses more wisely where to stop.

Each position has a **true value** $V(s)$ for the side to move: $+1$ if that side can force a win however the opponent plays, $-1$ if the opponent can. Paper soccer has no draws, and every game ends (each pass draws a new segment, and there are finitely many), so every position has a true value of $+1$ or $-1$. Why one of the two must hold: induct on the number of passes the game can still last, which is finite. At a finished position the winner is known. Otherwise each child $s \cdot a$ lasts fewer passes, so by induction it has a value for the opponent, who moves there. If some child is worth $-1$ to the opponent, the side to move plays that move: $V(s) = +1$. If every child is worth $+1$ to the opponent, $V(s) = -1$ whatever the side to move does. (This is Zermelo's theorem for finite games without draws.) Section 1.2 turns this induction into a rule for computing $V$ from the tree. Since the whole tree is unaffordable, a program computes a *search value* from the part it can afford, with a guess, the *static evaluation*, where it stops.

### 1.1.3 Case study: the running example's tree

**The question.** How big is the tree of the running example (chapter 0, [section 0.5](00-preface-and-the-game.md#05-the-running-example)), the position after 148 passes of the owner's game against the Monte Carlo bot, with the bot to move?

**The method.** The engine's full move generator lists every distinct complete move of a position. We list the root's moves, and every reply to each root move after which the game goes on. Both counts depend only on the position, not on a seed or a clock.

**The result.** The root has **185** distinct complete moves. **51** of them end the game at once against the bot (an own goal, or the bot stuck in the middle of its move), leaving `185 - 51 = 134` moves after which the owner is to move. Every reply to those 134 moves gives **135 225** positions two complete moves deep; the number of replies to one move ranges from 12 to 9 708.

**What it means.** If every node had the root's 185 children, depth 2 would have `185^2 = 34 225` leaves. The real tree has `135 225 / 134 = 1009.1` replies per open move on average, and its 135 225 positions are `3.95 times` the guess (`worked.py` example 1.1). An average branching factor summarises paper soccer badly, and a program must search selectively. Figure 1.1 draws the top of this tree; section 1.8 explains how its groups were found.

```mermaid
flowchart TD
  R["Running example<br/>bot to move, 185 moves"] --> L["51 moves end the game<br/>at once: own goal or stuck"]
  R --> T["119 moves after which<br/>the owner has a reply that scores"]
  R --> S["15 safe moves"]
  T --> NSW["one of them: N SW,<br/>the move the bot played"]
  NSW --> G["the owner's reply:<br/>a chain into the bottom goal"]
```

*Figure 1.1.* The first two levels of the running example's tree, grouped: root moves that end the game at once (left), let the owner score with a reply (middle; the bot's move `N SW` is one), or are safe (right). Counts from the engine at the book pin.

> [!NOTE]
> **How this was produced.** A short script for the Haskell interpreter (`cabal repl`) loads the running example from the first case (third line) of `test/fixtures/tactics.txt`, `owner-trap-1-148`,, lists the moves with the search's generator `Search.moves` and classifies each. The script, its command and its full output are in the [solutions file](solutions/01-games-as-search.md#how-the-running-examples-numbers-were-produced). It needs the project built (`cabal build exe:bot-tune`, with GHC 9.10 and cabal installed; [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine)), takes under a minute, and uses no randomness.

## 1.2 Minimax and negamax

### 1.2.1 Intuition: assume the opponent is good

How should you value a move whose result depends on your opponent's reply? Cautiously: by the reply that is best *for the opponent*, since a good opponent will find it. Then pick the move whose worst case is best for you. Your opponent reasons the same way one level down, and so on to the end of the game: you maximise, the opponent minimises. This is **minimax**.

Paper soccer is a two-player *zero-sum* game (what one wins the other loses) with *perfect information* (both see the whole position; no cards, no dice). For such games minimax is not just cautious but exact: the minimax value is what each side can guarantee against any play by the other.

### 1.2.2 The mathematics: minimax, negamax and the horizon

**Minimax.** Write $v(s)$ for the value of $s$ from the *root player's* view: at a terminal position $+1$ if the root player has won, $-1$ if it has lost; otherwise $\max_{a \in A(s)} v(s \cdot a)$ if the root player moves in $s$, and $\min_{a \in A(s)} v(s \cdot a)$ if the opponent does. The recursion is finite because every path ends. Computing it from the leaves up is called *backing up* the values.

**Negamax.** Define instead $V(s)$ from the view of the *side to move* in $s$, as in section 1.1.2. At a terminal position it is $+1$ if the side that would move next has won and $-1$ otherwise. A position worth $x$ to one side is worth $-x$ to the other, and after move $a$ the opponent moves in $s \cdot a$, so

$$
V(s) = \max_{a \in A(s)} \bigl(-V(s \cdot a)\bigr).
$$

One rule at every node. It agrees with minimax because of the identity $\min_i x_i = -\max_i (-x_i)$, which holds since negation reverses order. By induction from the leaves: at the root player's nodes $V = v$; at the opponent's nodes $V = -v$, because there $-v(s) = -\min_a v(s \cdot a) = \max_a (-v(s \cdot a)) = \max_a (-V(s \cdot a))$, the children being root-player nodes where $V = v$. At a root player's node the children are opponent nodes, where $V = -v$, so $\max_a (-V(s \cdot a)) = \max_a v(s \cdot a) = v(s)$ directly.

**A worked example.** A root has moves $m_1$ and $m_2$. After $m_1$ the opponent's two replies lead to leaves worth $3$ and $-2$ to us; after $m_2$, $1$ and $4$. Minimax: `min(3, -2) = -2, min(1, 4) = 1, root = 1`, so we play $m_2$. Negamax scores each leaf for the side to move there, which is us again: $3, -2$ and $1, 4$. Each opponent node takes the maximum of their negations, `max(-3, 2) = 2, max(-1, -4) = -1`, and the root `max(-2, -(-1)) = 1`: the same value and move (`worked.py` example 1.2).

**Faster wins.** With only $\pm 1$ a program cannot tell a win in two moves from a win in twenty. The project's search scores a game won at ply $t$ (counted from the root) as $\mathrm{winScore} - t$, with $\mathrm{winScore} = 1\,000\,000$, and a loss at ply $t$ as $t - \mathrm{winScore}$. A win at ply 1 scores `999 999` and at ply 3 `999 997` (`worked.py` example 1.3): quicker wins and slower losses score more. A score above $\mathrm{winScore} - 10\,000$ means "won at a known distance".

**The horizon.** Since the search cannot reach the end of the game, it stops at depth $d$ and scores non-terminal leaves with a **static evaluation** $f(s)$: a number computed from the position alone, without looking ahead, larger the better the position is for the side to move. [Chapter 2](02-evaluation-by-hand.md#21-what-an-evaluation-function-does) is about writing good ones; here it is a guess. The **depth-limited negamax value** is

$$
V_d(s) =
\begin{cases}
\text{the terminal score} & \text{if the game is over in } s,\\
f(s) & \text{if } d = 0,\\
\max_{a \in A(s)} \bigl(-V_{d-1}(s \cdot a)\bigr) & \text{otherwise.}
\end{cases}
$$

Depth $d$ is the search's **horizon**: it sees nothing beyond it. (A game can also end in the middle of a move, by a goal or a player stuck; the terminal score is then from the view of the player who would move next, the opponent of the mover.)

### 1.2.3 Case study: minimax in the engine, and the definition of "safe"

**The question.** The tactical suite (chapter 0, [section 0.5.4](00-preface-and-the-game.md#054-was-it-avoidable)) calls a move *safe* if it wins, or if it does not lose at once and the opponent has no reply that scores and no reply after which every one of our moves loses at once. What has that to do with minimax?

**The method.** Read it as a search. A move is safe exactly when, after it, the opponent cannot force a win with its next complete move, where *forcing a win* means that its move scores or leaves us only moves that lose at once. The opponent wins if *some* reply wins; a reply wins if it scores or if *every* answer of ours loses at once. "Some" is the maximum and "every" the minimum of section 1.2.2, applied to exact results only. Safety is a minimax statement with a horizon of one reply.

**The result.** The project's search keeps a plain minimax as the reference for its tests:

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:629-638`

```haskell
-- | Plain minimax over the same moves and leaves: no pruning, no table, no
-- reductions (for tests).
minimaxValue :: Evaluator -> Int -> B.Position -> Int
minimaxValue ev depth p0 = go (B.toMove p0) 0 depth p0
  where
    o = (defaultOptions ev maxBound) {soTable = False, soReductions = False}
    go pl ply d p
      | Just e <- B.ending p = endValue pl ply e
      | d <= 0 = maybe (error "minimaxValue") id (runST (newSt 0 0 maxBound >>= evalM (leafValue o pl ply p)))
      | otherwise = maximum [negate (go (other pl) (ply + 1) (d - 1) q) | (_, q) <- genMoves (moves p)]
```

1. Lines 3–6: from an evaluator, a depth and a position of the fast engine (`B.Position`, section 1.5) to a value; `go` starts at the root's player, ply 0, full depth. The options in `where` ([Appendix B.6](appendix-b-reading-haskell.md#b6-let-where-and-local-definitions)) turn the table and the reductions off; the braces update a record's fields ([Appendix B.3](appendix-b-reading-haskell.md#b3-data-types)).
2. Line 8: the guard `| Just e <- B.ending p` matches when the game is over at `p`, naming the ending `e`: the terminal score.
3. Line 9: at depth 0, the leaf value (the static evaluation with the threat check of section 1.8).
4. Line 10: otherwise search each child `q` for the other player, one ply deeper and one depth shallower, negate, and take the `maximum`: negamax in one line.

The terminal score is `endValue`:

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:378-380`

```haskell
-- | The value of a game that has ended, for the given player.
endValue :: Player -> Int -> Ending -> Int
endValue pl ply e = if winner e == pl then winScore - ply else ply - winScore
```

For the given player, $\mathrm{winScore} - \mathrm{ply}$ if that player won and $\mathrm{ply} - \mathrm{winScore}$ otherwise.

A test checks on positions from real games that the real search, with depth fixed and reductions off, returns exactly this value: the habit of [chapter 0](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules) of checking a fast version against a slow, obviously correct one.

**What it means.** Until section 1.9, this chapter is about computing this function (with the leaf value of section 1.8 in place of $f$) faster. Pruning, ordering and bitboards change the cost, never the value. Three tools change it a little, for speed: the transposition table can return a value from a deeper search (section 1.6), late-move reductions skip depth (section 1.4), and the root trap filter removes moves (section 1.8). That is why the test turns the table and reductions off, at the small depths it checks.

> [!WARNING]
> **Pitfall: odd and even depth.** Who is to move at a leaf depends on the parity of the depth: at even depth the root player, at odd depth the opponent. In paper soccer the ball's point at a leaf is where the side to move *starts* its next move. The project's alpha-beta bots score every leaf from the root player's view, by where the ball is. A score that likes the ball near our own goal therefore rewards, at depth 4, positions where *we* start our next move near our goal (safe: we can move it away), and at depth 3 positions where the *opponent* starts its move near our goal, a much worse idea. The project noted this reading its retreat experiment ([chapter 2](02-evaluation-by-hand.md#233-case-study-the-retreat-experiment-of-2026-11-28)) and rejected an alpha-beta bot at depth 3 ("odd depth: the leaves score the opponent's start"). Changing the depth by one can change what the evaluation means.

## 1.3 Alpha-beta pruning and move ordering

### 1.3.1 Intuition: stop when you know enough

Our first move is worth, say, 1. In our second move, the opponent's first reply already brings us to $-2$. Whatever its other replies are, the opponent will hold us to $-2$ or less, so our second move is worth at most $-2 < 1$, and its other replies need not be searched. They are *pruned*, and the answer is still exactly minimax's.

### 1.3.2 The mathematics: the window, the cut-off and the best case

**The window.** Alpha-beta searches a node with two bounds $\alpha < \beta$, the **window**, from the side to move's view: $\alpha$ is what this side is already guaranteed elsewhere, and $\beta$ is the value above which the opponent, one level up, will avoid this node. Children are searched in order with the window $(-\beta, -\alpha)$, from the child's side; each result raises $\alpha$; when a value reaches $\beta$, the node stops, a **cut-off**. As a sketch (illustration, not the project's code):

(illustration)
```python
def alphabeta(s, depth, alpha, beta):
    if game_over(s) or depth == 0:
        return score(s)                  # terminal score or static evaluation, side to move's view
    best = -INFINITY
    for a in moves(s):                   # the order changes the speed, not the result
        v = -alphabeta(play(s, a), depth - 1, -beta, -alpha)
        best = max(best, v)
        alpha = max(alpha, v)
        if alpha >= beta:                # the opponent will not allow this node: cut off
            break
    return best
```

**What it returns.** Let $x$ be the depth-limited negamax value of a node and $u$ what alpha-beta returns with window $(\alpha, \beta)$. Then: if $x \le \alpha$, $u$ is an *upper bound* with $x \le u \le \alpha$; if $x \ge \beta$, a *lower bound* with $\beta \le u \le x$; if $\alpha < x < \beta$, exactly $u = x$. The proof is by induction on depth. At a leaf $u = x$. At an inner node, child $i$ (in search order) has value $y_i$, so $x = \max_i(-y_i)$, and is searched with window $(-\beta, -\alpha_i)$, $\alpha_i$ being the alpha at that moment. Negating the claim for the child gives three facts about our candidate $-u_i$: (A) if $-y_i \le \alpha_i$, then $-y_i \le -u_i \le \alpha_i$; (B) if $\alpha_i < -y_i < \beta$, then $-u_i = -y_i$; (C) if $-y_i \ge \beta$, then $\beta \le -u_i \le -y_i$. A candidate reaches $\beta$ only in case (C), so the loop cuts off exactly at the first child in case (C). The rest is bookkeeping over the children, as alpha rises from one to the next; [the solutions file](solutions/01-games-as-search.md#proof-what-alpha-beta-returns-section-132) carries it out case by case. Started with the infinite window, alpha-beta returns the exact minimax value.

**The best case.** The saving depends on the order of the children. In the worst order nothing is pruned. In the best order (best move first, everywhere), alpha-beta examines the *minimal tree* that Knuth and Moore described in 1975. To know the root's value is exactly $v$, two facts must be established on a uniform tree of branching $b$ and depth $d$:

1. *The root is worth at least $v$:* one move (our best) at each of our nodes, *all* replies at the opponent's nodes. The opponent moves at $\lfloor d/2 \rfloor$ levels, so this proof has $b^{\lfloor d/2 \rfloor}$ leaves.
2. *The root is worth at most $v$:* all our moves at our $\lceil d/2 \rceil$ levels, one refutation at the opponent's: $b^{\lceil d/2 \rceil}$ leaves.

Why these counts: along any path from the root, our nodes are at levels $0, 2, 4, \dots$ ($\lceil d/2 \rceil$ levels) and the opponent's at levels $1, 3, \dots$ ($\lfloor d/2 \rfloor$ levels). Proof 1 keeps 1 child at each of our levels and $b$ at each of the opponent's, so its leaves number $1^{\lceil d/2 \rceil} \cdot b^{\lfloor d/2 \rfloor}$; proof 2, symmetrically, $b^{\lceil d/2 \rceil}$. A leaf is in proof 1 when every one of *our* moves on its path is our best move, and in proof 2 when every one of the *opponent's* moves on its path is its refutation. It is in both only if every move on its path is best for the side making it: one path, the *principal variation*, the line where both sides play best. So the minimal tree has

$$
b^{\lceil d/2 \rceil} + b^{\lfloor d/2 \rfloor} - 1
$$

leaves: roughly the square root of minimax's $b^d$. In the same time, a perfectly ordered alpha-beta searches about **twice as deep**. With $b = 12$ (the beam of the next case study): at $d = 2$, `minimax 144 leaves; alpha-beta at best 23`; at $d = 4$, `minimax 20 736 leaves; alpha-beta at best 287`, which is 1.38% of the tree (`worked.py` example 1.4).

**Move ordering.** So a search tries the likely best moves first. Standard guesses, all used by the project (section 1.4.3): a **cheap static score** of each child; the **best move remembered** from an earlier search of the same position (sections 1.4, 1.6); and **killer moves**, moves that caused a cut-off at the same ply in a sibling subtree. Siblings often differ only slightly, so a refutation that worked in one often works in the next. The project keeps two killers per ply.

### 1.3.3 Case study: levels 1 and 2, and the 15 moves the simple score liked

**The question.** Level 1 and level 2 of the app (`ab2`, `ab4`) are alpha-beta searches two and four complete moves deep. In the running example both choose a losing move. Do they look too shallow?

**The method.** First, what they search:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:520-544`

```haskell
orderedMoves :: Classic -> Player -> B.Position -> [(Move, B.Position)]
orderedMoves c pl p = sortOn (Down . cEval c pl . snd) (completeMoves p)

-- | How many moves alpha-beta looks at per node: the best by static score.
-- A winning move, when there is one, is all that is needed; a losing move is
-- kept only when nothing else is left.
beamWidth :: Int
beamWidth = 12

searchMoves :: Classic -> Player -> B.Position -> [(Move, B.Position)]
searchMoves = searchMovesAt False

-- | 'searchMoves' at the root ('True') or inside the tree: the stuck-trap
-- filter ('cTrap') runs after the guard and before the beam, lazily.
searchMovesAt :: Bool -> Classic -> Player -> B.Position -> [(Move, B.Position)]
searchMovesAt isRoot c pl p =
  let ms = orderedMoves c pl p
      me = B.toMove p
      wins = [x | x@(_, q) <- ms, fmap winner (B.ending q) == Just me]
      open = [x | x@(_, q) <- ms, B.ending q == Nothing]
   in case (wins, open) of
        (w : _, _) -> [w]
        ([], []) -> take 1 ms
        -- the guard runs before the beam, lazily, one check per move walked
        ([], _) -> take beamWidth (trapFilterAt isRoot c p (if cGuard c then safeFilter open else open))
```

1. Lines 1–2: the complete moves (`completeMoves`, the older generator), sorted best first by the static score `cEval c pl` of the position each reaches (`sortOn (Down . f)` sorts by `f`, largest first).
2. Lines 4–8: alpha-beta looks at the **12 best moves per node**, its *beam*.
3. Lines 15–25: a winning move alone if there is one; if every move ends the game, the first; otherwise the first 12 of the moves after which the game goes on (after a guard and a trap filter that only some later bots have, [chapter 2](02-evaluation-by-hand.md#23-retreat-and-the-no-concede-guard)).

Two more limits matter. `completeMoves` expands at most **1500** intermediate positions per generation and finishes branches still open greedily, so in crowded positions it may miss moves. And levels 1 and 2 sort by the simplest static score, `evaluate`, which [chapter 2](02-evaluation-by-hand.md#213-case-study-the-first-evaluation-progress) calls the *progress evaluation*: the ball's distance in rows from its own goal minus its distance from the goal it attacks, times 100, minus a small pull to the middle. For the first player (attacking the top goal, row $-1$; its own goal is row 11) on 10 × 8,

$$
f(x, y) = 100 \bigl( (11 - y) - (y + 1) \bigr) - 8\,\lvert x - 4 \rvert ,
$$

and $\pm 1\,000\,000$ for a won or lost game. The bot's actual move `N SW` ends on $(1, 5)$: $f = 100 \cdot 0 - 8 \cdot 3 =$ -24. A move ending one row further back (and nearer the middle), on $(3, 6)$, scores -208, and the move the stronger search will choose (section 1.8) ends on $(1, 9)$ and scores -824 (`worked.py` example 1.10).

Then sort the running example's 185 moves by this score and mark the safe ones (the script in the solutions file):

| Static score | Moves | Of which safe |
|---|---|---|
| -24 | 15 | 0 |
| -208 | 37 | 4 |
| -216 | 51 | 3 |
| from -224 down to -1000 | 31 | 8 |
| -1 000 000 (lose at once) | 51 | 0 |

**The result.** The 15 moves with the best static score are all unsafe; every safe move scores -208 or less, because every safe move steps *back* towards the bot's own half. The beam of 12 is filled from the 15, so no safe move is ever searched, at any depth. The engine confirms it: alpha-beta at depths 2, 3, 4 and 6 (`ab2`, `ab:3`, `ab4`, `ab:6`) all choose an unsafe move (box below).

**What it means.** The project's diagnosis, before it built a stronger search: "The way out of a trap is often a move that steps back, and it is cut before it is searched. More depth searches the wrong subtree more carefully." Alpha-beta never changes the answer; a beam does, whenever its score is wrong.

> [!WARNING]
> **Pitfall: pruning with a weak evaluation.** A cut by a static score makes a search exactly as blind as that score. Prefer orderings, which change only the speed; if you must cut, cut by a *proved* test, such as "this move loses at once".

> [!NOTE]
> **Run it yourself.** With the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine), put the running example's case in a file of its own and ask several levels for their move (a few seconds):
>
> ```bash
> grep '^owner-trap-1-148' test/fixtures/tactics.txt > /tmp/one.txt
> cabal run -v0 bot-tune -- tactics /tmp/one.txt ab2 ab:3 ab4 ab:6 mcts strong
> ```
>
> `ab2`, `ab:3`, `ab4`, `ab:6` and `mcts` each print `0 /   1 safe (0%)`; `strong` prints `1 /   1 safe (100%)`.

## 1.4 Iterative deepening, principal-variation search and late-move reductions

### 1.4.1 Intuition: sketch first, then refine

Iterative deepening searches to depth 1, then 2, then 3, keeping the answer of the last search that finished. Repeating shallow work is cheap (section 1.4.2 shows why), and each search tells the next which moves to try first, which is what alpha-beta needs.

Two refinements rest on the same assumption, "the first move is probably best". **Principal-variation search** asks of every later move only "is it better than the best so far?", which is cheaper than "how good is it exactly?". **Late-move reductions** search the moves late in the order a little less deeply, and properly only if one surprises.

### 1.4.2 The mathematics: the cost of deepening, null windows and reductions

**Iterative deepening.** On a uniform tree, searching to depths $1, \dots, d$ costs

$$
\sum_{k=1}^{d} b^k = b \cdot \frac{b^d - 1}{b - 1} < b^d \cdot \frac{b}{b - 1}
$$

leaves (a geometric series), at most $b/(b-1)$ times the last iteration alone. With $b = 12$, $d = 4$: `12 + 144 + 1 728 + 20 736 = 22 620`, which is `1.091 times the last iteration`, against the bound `12/11 = 1.091`; only for tiny branching is the overhead large, `2/1 = 2.000` for $b = 2$ (`worked.py` example 1.5).

**Null windows.** With integer scores the window $(\alpha, \alpha + 1)$ contains no integer, so alpha-beta searched with it either fails low (the value is at most $\alpha$) or fails high (at least $\alpha + 1$): by section 1.3.2 it answers exactly "is the value greater than $\alpha$?", and a narrow window prunes far more than a wide one.

**Principal-variation search** (PVS) searches a node's first move with the full window, and every later move first with the null window $(\alpha, \alpha + 1)$. If the move does not beat $\alpha$ (the usual case when the ordering is good), it is discarded after a cheap search; if it does and may lie inside $(\alpha, \beta)$, it is searched again with the full window. The value is plain alpha-beta's.

**Late-move reductions** (LMR) trade exactness for speed. In the project's search, from the fourth move of a node on (index $i \ge 3$, counting from 0), and only with at least 3 complete moves of depth left, the null-window test is first run one move shallower (below the root only; the root's own loop never reduces) ($d - 2$ instead of $d - 1$); only if it beats $\alpha$ is the move searched again at full depth. A late move whose danger lies exactly at the horizon can be missed.

### 1.4.3 Case study: the engine's search

**The question.** How do these pieces fit together in the search of the stronger levels (the trap-aware search `strong`, later the goal-access search of level 4 and the learned search of level 5), and how deep does it get in the running example?

**The method.** Here is `negamax`, in two parts:

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:382-421`

```haskell
-- | Negamax with alpha-beta, PVS and late-move reductions. @pl@ is the
-- player to move at @p@ (at an ended position, the player whose turn it
-- would be). Returns the value and the hash of the best child.
negamax :: SearchOptions -> Player -> Int -> Int -> Int -> Int -> B.Position -> M s (Int, Int)
negamax o pl depth ply alpha0 beta p
  | Just e <- B.ending p = pure (endValue pl ply e, 0)
  | depth <= 0 = fmap (\v -> (v, 0)) (leafValue o pl ply p)
  | otherwise = do
      let key = hashKey p
      entry <- if soTable o then lookupS key else pure Nothing
      let cut = case entry of
            Just en | eDepth en >= depth ->
              let v = fromTable ply (eScore en)
               in case eBound en of
                    Exact -> Just v
                    Lower | v >= beta -> Just v
                    Upper | v <= alpha0 -> Just v
                    _ -> Nothing
            _ -> Nothing
      case cut of
        Just v -> pure (v, maybe 0 eBest entry)
        Nothing -> do
          g <- genS p
          if genWins g
            then do
              let v = winScore - (ply + 1)
                  best = case genMoves g of ((_, q) : _) -> hashKey q; [] -> 0
              store o key ply depth Exact v best
              pure (v, best)
            else do
              killers <- getsS (IM.findWithDefault [] ply . stKillers)
              let ttBest = maybe 0 eBest entry
                  ordered = orderMoves o pl ttBest killers (genMoves g)
              (v, best) <- loop key killers ordered (0 :: Int) alpha0 (negate winScore - 1) 0
              let bound
                    | v <= alpha0 = Upper
                    | v >= beta = Lower
                    | otherwise = Exact
              store o key ply depth bound v best
              pure (v, best)
```

1. Lines 1–5: the arguments are the player to move `pl`, the remaining `depth`, the `ply`, the window `alpha0`, `beta`, and the position; the result is the value and the hash of the best child (section 1.6), computed in the search's type `M s`, which counts nodes and stops when the budget runs out (section 1.7). Read `do` blocks as step-by-step code and `<-` as "run this and name its result" ([Appendix B.9](appendix-b-reading-haskell.md#b9-effects-io-do-and-st)).
2. Lines 6–7: a finished game gives its terminal score; depth 0 the leaf value (section 1.8).
3. Lines 9–21: the transposition table (section 1.6) settles the node without search if its entry was searched at least as deep and is exact, or a lower bound already at least `beta`, or an upper bound already at most `alpha0`.
4. Lines 23–29: otherwise generate the moves (`genS` also charges them to the node count). If the generator stopped on a move that wins at once, the node is a win one ply later; store and return.
5. Lines 31–34: otherwise fetch this ply's killers and the table's best move, order the moves, and loop over them.
6. Lines 35–40: classify the result against the original window (upper bound, lower bound or exact), store it, return it.

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:422-441`

```haskell
  where
    child d a b q = fmap (negate . fst) (negamax o (other pl) d (ply + 1) (negate b) (negate a) q)
    loop _ _ [] _ _ best bestKey = pure (best, bestKey)
    loop key killers ((_, q) : rest) i alpha best bestKey = do
      v <-
        if i == 0
          then child (depth - 1) alpha beta q
          else do
            let r = if soReductions o && i >= 3 && depth >= 3 then 1 else 0
            v1 <- child (depth - 1 - r) alpha (alpha + 1) q
            v2 <- if v1 > alpha && r > 0 then child (depth - 1) alpha (alpha + 1) q else pure v1
            if v2 > alpha && v2 < beta then child (depth - 1) alpha beta q else pure v2
      let qk = hashKey q
          (best', bestKey') = if v > best then (v, qk) else (best, bestKey)
          alpha' = max alpha v
      if alpha' >= beta
        then do
          modifyS (\s -> s {stKillers = IM.insert ply (take 2 (qk : filter (/= qk) killers)) (stKillers s)})
          pure (best', bestKey')
        else loop key killers rest (i + 1) alpha' best' bestKey'
```

1. Line 2: `child` searches a child for the other player, one ply deeper, with the window negated and swapped, and negates the result.
2. Lines 6–7: the first move gets the full window.
3. Lines 8–12: every later move gets the reduction `r` (1 from the fourth move on, with at least 3 moves of depth left), a null-window test at the reduced depth (`v1`), a repeat at full depth if a reduced test beat alpha (`v2`), and the full-window re-search of PVS if the move may lie inside the window.
4. Lines 13–15: update the best value and child, raise alpha.
5. Lines 16–19: at a cut-off, record this child as a killer for this ply (keeping two, newest first) and stop.

The moves are ordered by the table's move, then the killers, then the cheap static score `evaluate` of section 1.3.3. There is **no beam**: every move is searched, late ones first at reduced depth. Iterative deepening sits on top:

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:478-512`

```haskell
-- | The deepening, one finished iteration per depth, until the budget runs
-- out, the depth limit is reached, or the result is a proven win or loss.
-- The first iteration ignores the budget, so a move always comes back.
-- Empty when the game is over or the player to move has no complete move.
iterations :: SearchOptions -> B.Position -> [Iteration]
iterations o p
  | isJust (B.ending p) = []
  | otherwise = case genMoves rootGen of
      [] -> []
      ms | genWins rootGen -> [Iteration 1 (fst (headOr ms)) (winScore - 1) (genExpanded rootGen) 0]
      [(m, _)] -> [Iteration 1 m 0 (genExpanded rootGen) 0]
      ms ->
        let (safe, cost) = safeRootMoves (min filterCap (soNodes o `div` 4)) (B.toMove p) ms
            searched = if null safe then ms else safe
         in L.runST (L.strictToLazyST (newSt (genExpanded rootGen + cost) 0 maxBound) >>= deepen searched 1 0)
  where
    rootGen = moves p
    headOr (x : _) = x
    headOr [] = error "iterations: no move"
    -- lazy 'ST': each iteration runs when the list is forced that far,
    -- after the one before it, on the table it left
    deepen :: [(Move, B.Position)] -> Int -> Int -> St s -> L.ST s [Iteration]
    deepen ms d prevBest st
      | d > soMaxDepth o = pure []
      | otherwise = do
          r <- L.strictToLazyST (runM (rootSearch o d ms prevBest p) st)
          case r of
            Nothing -> pure []
            Just ((v, m), st') -> do
              let it = Iteration d m v (stNodes st') (stCapped st')
                  best = case [q | (m', q) <- ms, m' == m] of
                    (q : _) -> hashKey q
                    [] -> 0
              next <- if isMate v then pure [] else deepen ms (d + 1) best st' {stLimit = soNodes o, stKillers = IM.empty}
              pure (length m `seq` (it : next))
```

1. Lines 1–4: one finished iteration per depth until the budget runs out, the depth limit is reached, or a proven win or loss; the first iteration ignores the budget.
2. Lines 7–11: a winning move found by the generator, or a single legal move, is returned at once.
3. Lines 12–15: otherwise the root trap filter (section 1.8) keeps the safe root moves, if any, its cost charged to the budget from the start (its own cap is the smaller of 300 000 nodes and a quarter of the budget). The deepening starts with no node limit (`maxBound`).
4. Lines 20–35: the iterations form a *lazy* list ([Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)): each is computed only when the list is read that far. If the budget stops a search (`Nothing`), the list ends; an unfinished iteration never counts. Otherwise the iteration's depth, move, score and nodes so far are yielded, its best move is tried first next time, and, unless the score is a proven result, the next depth follows with the budget as the limit and the killers cleared.

**The result.** In the running example the trap-aware search at its test budget of 200 000 nodes finishes two iterations. Depth 1 ends after 58 743 nodes (the root's move generation and the trap filter included) and prefers `SE S S E NE E NW`; depth 2 ends after 153 089 nodes and prefers `SE S SW SE SW NW`. Depth 3 does not finish within the budget, so the search plays the depth-2 move, which is safe. Levels 4 and 5 also finish depth 2 and play safe moves (`SE S SW SE S NW` and `SE S SW SE SW NW`); all three happen to spend the same 58 743 nodes on depth 1: here the leaf evaluation changed the scores but not the work.

**What it means.** Here 200 000 nodes buy two complete moves of lookahead. Depth is dear, which is why the threat check of section 1.8, looking one move further for goals only, is worth so much.

## 1.5 Bitboards

### 1.5.1 Intuition: a set as a row of switches

A search spends most of its time on small questions: is this segment drawn, is this point occupied, which passes are legal? The readable engine of [chapter 0](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules) answers them with set lookups, which walk a data structure. A **bitboard** stores a set of points as one machine word with bit $i$ set exactly when point $i$ is in the set. Testing a point takes an instruction or two, and so do the union, intersection and difference of two whole sets: bitwise *or*, *and*, *and not*, one per machine word.

### 1.5.2 The mathematics: points as bits

The fast engine numbers the points of a grid that includes the goal rows: columns $x = 0, \dots, 8$ and rows $y = -1, \dots, 11$, so `9 x 13 = 117 points`. Point $(x, y)$ gets the index $i = (y + 1) \cdot 9 + x$; the running example's ball on $(2, 5)$ has `(5 + 1) x 9 + 2 = 56` (`worked.py` example 1.6). 117 bits fit in **two 64-bit words**, a 128-bit board.

A segment can be named from either end (east from $p$ is west from $p$'s east neighbour), so the engine names each by the end from which it goes in one of four *forward* directions, E, SE, S or SW. Four boards, one per forward direction, hold every drawn segment as exactly one bit. A fifth holds the *touched* points; a point is occupied ([chapter 0](00-preface-and-the-game.md#022-the-rules-precisely)) if it is touched or on a side, and the side points are a fixed board per board size.

For each point a precomputed 8-bit **geometry mask** says which directions the board's shape allows (not off the field, not along a side, into a goal only from the goal line), and a *used mask* which of them are drawn. Then

$$
\text{legal} = \text{geometry} \wedge \neg\,\text{used},
$$

in Python `geom & ~used & 0xFF`: one *and* and one *not*.

### 1.5.3 Case study: the bitboard position

**The question.** What does a position look like in the fast engine?

**The method.**

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:180-193`

```haskell
data Position = Position
  { pTables :: !Tables
  , pBall :: !Int
  , pE :: !BB
  , pSE :: !BB
  , pS :: !BB
  , pSW :: !BB
  , pTouched :: !BB
  , pToMove :: !Player
  , pEnding :: !(Maybe Ending)
  , pHash :: !Word64
  -- ^ Zobrist hash of the ball, the drawn segments and the side to move,
  -- kept up to date by 'passUnchecked' (E07)
  }
```

1. `pTables`: the fixed facts of the board size (geometry masks, side and goal points), computed once.
2. `pBall`: the ball's index. `pE`, `pSE`, `pS`, `pSW`: the four segment boards; `BB` is a 128-bit board of two `Word64`s ([Appendix B.10](appendix-b-reading-haskell.md#b10-bits-and-bitboards)). `pTouched`: the touched points.
3. `pToMove`, `pEnding`: whose turn it is, and how the game ended, if it has. `pHash`: the Zobrist hash of section 1.6, kept up to date on every pass. A `!` means the field is evaluated at once ([Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)).

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:348-355`

```haskell
-- | The legal passes as a bit mask over 'directionIndex'.
legalMask :: Position -> Word8
legalMask p
  | pEnding p /= Nothing = 0
  | otherwise = geomAt .&. complement (usedMaskAt p i geomAt)
  where
    i = pBall p
    geomAt = tGeom (pTables p) ! i
```

A finished game has no legal pass; otherwise the geometry mask at the ball (`geomAt`, read from a precomputed array with `!`, which between an array and an index reads an element, unlike the strictness mark of [Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)), *and* the complement of the used directions: the formula of section 1.5.2.

**The result.** The two engines agree on every position of the agreement suite (chapter 0, [section 0.2.3](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules)), and the search runs on the fast one. How much bitboards alone sped up the search is not measured in the repository; [chapter 10](10-speed-is-strength.md#104-optimisation-that-keeps-behaviour) measures how the project later made the bitboard engine itself faster without changing a single move.

**What it means.** Bitboards compute the same answers with fewer instructions, and make cheap the *flood fill* ("which points can a chain reach?") that the threat check of section 1.8 runs at almost every leaf.

## 1.6 Transposition tables and Zobrist hashing

### 1.6.1 Intuition: do not solve the same puzzle twice

Different paths often reach the same position: you play $a$, the opponent $r$, you $c$; or $c$, $r$, $a$. Such a repeat is a **transposition**, and a search that does not notice it searches the same subtree again. A **transposition table** is a memo keyed by position that remembers what the search found there. Paper soccer has transpositions even inside one move: two orders of passes through a chain of bounces can leave the same segments and the same ball point (chapter 0, [section 0.3.1](00-preface-and-the-game.md#031-intuition-a-game-is-a-path)), and the move generator must merge them.

Both uses need a fast test of "the same position". Comparing two 64-bit numbers is one instruction. **Zobrist hashing** gives each position such a number, its *hash*, and updates it in a few instructions per pass.

### 1.6.2 The mathematics: Zobrist hashing and what the table stores

**Zobrist hashing.** Give every elementary fact a fixed random 64-bit key: one per possible segment, one per point the ball can be on, one for "the second player is to move". The hash is the exclusive or (XOR, $\oplus$, bit by bit) of the keys of the facts that hold:

$$
h(s) = Z_{\text{ball}}(\text{ball}) \;\oplus \bigoplus_{e \in \mathcal{E}} Z_{\text{seg}}(e) \;\oplus\; [\text{second to move}]\, Z_{\text{side}},
$$

with $\mathcal{E}$ the drawn segments ([chapter 0](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)) and $[\cdot]$ equal to 1 when the condition holds, 0 otherwise. XOR is commutative and associative, so **pass orders that reach the same position get the same hash**. And $x \oplus x = 0$, $x \oplus 0 = x$, so the hash is **updated incrementally**: a pass from point $i$ to point $j$ drawing segment $e$ does $h \leftarrow h \oplus Z_{\text{ball}}(i) \oplus Z_{\text{ball}}(j) \oplus Z_{\text{seg}}(e)$, plus $\oplus Z_{\text{side}}$ when the move ends and the side to move changes. A few XORs, whatever the size of the position.

**Collisions.** Two different positions differ in at least one fact, so their hashes differ by the XOR of a non-empty set of keys. If the keys are independent and uniform on the $2^{64}$ words, the XOR of any fixed non-empty set of them is uniform too: XOR with a fixed word is a one-to-one map, so XOR-ing any word with an independent uniform word gives a uniform word. So two *fixed* positions have equal hashes with probability exactly $2^{-64}$. Among $n$ positions chosen without looking at the keys there are $n(n-1)/2$ pairs, so by the union bound (the probability that at least one of several events happens is at most the sum of their probabilities) any collision has probability at most $\frac{n(n-1)}{2} \cdot 2^{-64}$: `2.98e-08` for a full table of $2^{20}$ positions, `1.08e-09` for a move generation of 200 000 positions (`worked.py` example 1.7). The project's keys come from a seeded pseudo-random generator, standard practice; the seed makes the hash the same on every run. A real search chooses its positions partly through their hashes (table hits change its order and pruning), and its keys are pseudo-random, so the bound is a model, not a guarantee; in practice it is a good one.

**What the table stores.** After searching a node with window $(\alpha_0, \beta)$ to depth $d$, the search stores the value $v$, the depth, the best child's hash and the value's kind (section 1.3.2): an **upper bound** if $v \le \alpha_0$, a **lower bound** if $v \ge \beta$, **exact** otherwise. Returning to the position with depth $d' \le d$ needed and window $(\alpha, \beta')$, the entry settles the node if it is exact, a lower bound at least $\beta'$, or an upper bound at most $\alpha$; otherwise its best child is tried first.

**Wins at a distance.** A win score counts plies from the root, but a position can be reached at different plies. So a win is stored relative to the node, as $v + \text{ply}$, and read back as $\text{stored} - \text{ply}$ (a loss symmetrically, as $v - \text{ply}$ and $\text{stored} + \text{ply}$). A win at ply 5 found at a node at ply 3 is stored as `999 995 + 3 = 999 998` (two plies below the node); read at a node at ply 1 it becomes `999 998 - 1 = 999 997`, a win at ply 3, which is right (`worked.py` example 1.3).

### 1.6.3 Case study: the keys and the update

**The question.** How does the fast engine make and update its hash?

**The method.**

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:210-232`

```haskell
-- Zobrist keys ----------------------------------------------------------------

-- | Fixed keys from a fixed seed, so the hash is the same on every run: one
-- per segment bit (four planes of 128 points), one per ball point, one for
-- the second player to move.
zobrist :: UArray Int Word64
zobrist = listArray (0, 4 * 128 + 128) (take (4 * 128 + 128 + 1) (keys (mkSMGen 20261128)))
  where
    keys g = let (w, g') = nextWord64 g in w : keys g'

-- | Plane 0 is E, 1 SE, 2 S, 3 SW.
segmentKey :: Int -> Int -> Word64
segmentKey plane i = zobrist ! (plane * 128 + i)
{-# INLINE segmentKey #-}

ballKey :: Int -> Word64
ballKey i = zobrist ! (512 + i)
{-# INLINE ballKey #-}

sideKey :: Player -> Word64
sideKey First = 0
sideKey Second = zobrist ! 640
{-# INLINE sideKey #-}
```

1. Lines 3–9: `zobrist` is an array of `4 x 128 + 128 + 1 = 641` keys (`worked.py` example 1.6): the first 641 outputs of the pseudo-random generator SplitMix started from the seed 20261128. `keys` is the endless list of the generator's outputs; `take` keeps 641 and `listArray` makes an array of them.
2. Lines 11–18: `segmentKey plane i`, the key of the segment from point `i` in forward direction `plane`; `ballKey i`, after the 512 segment keys.
3. Lines 20–23: `sideKey` is 0 for the first player (XOR with 0 changes nothing) and the last key for the second.

The update is in `passUnchecked`, the function that plays one pass: it XORs out the ball's old key and in its new one, sets the segment's bit on its board and XORs in the segment's key, and, when the pass ends the move, XORs in the side key.

The search uses the hash three times: to merge pass sequences into one complete move, as the table's key, and to remember the best move and the killers. The table is a hash table in one array (open addressing) of at most $2^{20}$ entries, rebuilt for every search; a second store keeps the deeper entry, and a full table takes no new positions. A test checks over random games that the incremental hash always equals the hash computed from scratch.

**The result.** In the running example the generator expanded exactly 185 intermediate positions to list the 185 complete moves. After the bot's actual move `N SW`, it expanded only 160 positions before finding a chain into the bot's goal for the owner: it stops at the first such chain, since that move wins.

**What it means.** One small idea with three uses, all deterministic thanks to the fixed seed.

## 1.7 Node budgets, clocks and nodes per second

### 1.7.1 Intuition: counting steps or watching the clock

A search can be limited by the *work* it may do or by the *time* it may take. The app plays on a clock, because a human will not wait. The experiments mostly limit the work, by a **node budget**, because only then is a result the same on every computer (chapter 0, [section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)). A machine's **nodes per second** converts one into the other.

### 1.7.2 The mathematics: what a node is, and the exchange rate

**A node.** The project counts a **node** each time the search expands a position, that is, generates its moves. Generating the complete moves of a paper-soccer position is itself a search over passes, and the search charges that too: a generation inside the search that expands $x$ intermediate positions costs $1 + x$ nodes. The root's generation (charged its $x$ positions) and the root trap filter are charged before the first iteration. In a crowded position listing the moves can cost more than searching them, so a budget that ignored it would not track the work.

**The budget.** A search with a budget deepens until the nodes spent, counted over all iterations, would pass the budget; the iteration in progress is abandoned and the last finished one's move is played. Same position, budget and settings: same work in the same order, same move, on any machine.

**The exchange rate.** At $\nu$ nodes per second, a budget of $\mathcal{B}$ nodes takes about $\mathcal{B} / \nu$ seconds. On the project's 4-core machine, level 5 on a fixed benchmark of 300 positions searched 245 400 nodes per second on one core, so 200 000 nodes would take about `0.815 s` (`worked.py` example 1.8). The rate is not a constant: on the same benchmark the median of the 300 per-position rates was 333 400, higher than the pooled rate (total nodes over total time). If position $i$ searches $\mathcal{B}_i$ nodes in time $\mathcal{T}_i$, at $\nu_i = \mathcal{B}_i/\mathcal{T}_i$, the pooled rate is $\sum_i \mathcal{B}_i / \sum_i \mathcal{T}_i = \sum_i \frac{\mathcal{T}_i}{\sum_k \mathcal{T}_k}\,\nu_i$: an average of the rates weighted by time. The slow positions are also slow per node, so they carry the largest weights and pull the pooled rate below the median, which counts every position once. The rate also depends on the machine, its load and the program's version. After the speed work of [chapter 10](10-speed-is-strength.md#1063-case-study-the-release-of-the-faster-level-5), the same machine in the server's settings ran level 5 at 519 000 nodes per second, so one second there buys `519 000 nodes`, about 500 000.

**Spent and played.** A search on the clock reports the nodes of the iteration it *played*, but it also spent nodes on the next iteration, abandoned when time ran out. On the benchmark (run with budgets of 250 000 nodes), a budget of 250 000 nodes played iterations with a median of 110 229 nodes, `110 229 / 250 000 = 0.44` of the nodes spent (`worked.py` example 1.8). One project note read the clock's "nodes per move" as nodes spent and concluded that level 5 searched about 250 000 nodes per move on the server; a later note compared like with like and corrected this to about 500 000. The book uses the corrected figure.

### 1.7.3 Case study: the clock and its hard cap

**The question.** How does a budget-driven search become a timed one, and what if even the first iteration takes too long?

**The method.** The project's specification of 2026-11-28 set the rule: on the server, run the lazy list of iterations under a timer and keep the last one completed; in tests, use node budgets. The first iteration always completes, so that a move comes back, but the project found a position from a random game with about 16 000 complete moves where the first iteration of the trap-aware search took about 18 seconds, mostly in the threat checks at the leaves. So every timed move of a search level has a **hard cap** of 10 seconds:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:845-864`

```haskell
    timedSearch c t0 = do
      let o = searchOptions c timedNodeCeiling
      r <- within t0 (0.5 :: Double) (firstOf o)
      case r of
        Just Nothing -> pure Nothing
        Just (Just (first, rest)) -> deepen c t0 first rest
        Nothing -> do
          -- a fresh search: the root moves and the root trap filter are
          -- computed again (only in the rare positions that get here)
          r2 <- within t0 0.9 (firstOf o {S.soFirst = 0})
          ms <- elapsedMs t0
          case r2 of
            Just (Just (it, _)) -> do
              note ("first iteration out of time, " <> show ms <> " ms, playing it without the threat check (" <> show (S.itNodes it) <> " nodes)")
              pure (Just (S.itMove it, WithoutThreatCheck))
            _ -> do
              m <- X.evaluate (forceMove (S.quickMove o p))
              ms' <- elapsedMs t0
              note ("first iteration out of time even without the threat check, " <> show ms' <> " ms, playing a quick move")
              pure (fmap (\x -> (x, QuickMove)) m)
```

1. Lines 1–3: the options carry a huge node ceiling; the first iteration runs for at most half the cap (5 s).
2. Lines 4–6: if the game has no move, nothing; if the first iteration finished, `deepen` (not shown) keeps the last finished iteration until the level's own limit, 1 s for the public levels, counted from the request.
3. Lines 7–15: otherwise a fresh first iteration without the threat check at the leaves (`soFirst = 0`, section 1.8), until 90% of the cap; if it finishes, log it and play its move.
4. Lines 16–20: if not, play a **quick move**: a generation stopped after 2000 expanded positions, preferring a move that scores, then one after which the opponent cannot reach our goal, then the best by the cheap static score. Log it.

**The result.** On the dense test position the trap-aware search plays its move without the threat check after about 7 s; in the densest random positions, with hundreds of thousands of moves, the quick move comes at about 9 s. In ordinary play the clock costs little: on the 1 s clock the trap-aware search averaged 921 ms per move (at most 1142 ms) over an 8-game match, four games at a time on the 4-core machine, and at its 200 000-node budget it averaged 0.86 s per move under the same load.

**What it means.** By nodes, a game is a function of its seed and replays exactly; on the clock, the depth, and so the move, depends on the machine and its load.

> [!WARNING]
> **Pitfall: comparing timed games across machines.** A match on the clock measures the bots *and the machine*. Results from two machines, or one machine under different loads (four games at once cost each game about 16% of its node rate in one of the project's measurements, [chapter 10](10-speed-is-strength.md#1053-case-study-the-runtime-sweep)), are not on one scale. The project measures by node count and keeps clock results, with their machine and load, apart.

> [!WARNING]
> **Pitfall: the first iteration is not bounded by the budget.** "The search stops when the budget runs out" holds only from the second iteration. With thousands of moves the first may cost millions of nodes: a small-budget test can take minutes. The project limits the first iteration's threat checks for the learned bots (`soFirst`) and caps every timed move at 10 s.

## 1.8 Threats beyond the horizon: the threat check and the root trap filter

### 1.8.1 Intuition: the horizon effect

A search to depth $d$ is blind at depth $d + 1$. If the disaster comes one move after the horizon, the search does not see it, and it may even *push* a disaster beyond the horizon with delaying moves and believe it avoided. This is the **horizon effect**. Chess programs fight it with a **quiescence search**: at the leaves they keep searching the "noisy" moves (captures) until the position is quiet, where the static evaluation can be trusted.

Paper soccer's noisy event is the goal: one complete move can carry the ball across the board. So at every leaf the project's search asks one more question: *can the side to move score with its next move, or is every move it has a losing one?* If so, the leaf is not a guess but a win or a loss. This **threat check at the leaves** is a one-move quiescence search for goals. At the root, the **root trap filter** removes, before searching, every move after which the opponent can score at once or leave us only losing moves.

### 1.8.2 The mathematics: the leaf value, and cheap proofs

**The leaf value.** At a leaf $s$ at ply $t$ with player $P$ to move:

$$
\text{leaf}(s) =
\begin{cases}
\mathrm{winScore} - (t + 1) & \text{if } P \text{ has a complete move that scores},\\
(t + 1) - \mathrm{winScore} & \text{if every complete move of } P \text{ loses at once},\\
f(s) & \text{otherwise.}
\end{cases}
$$

The first two cases are exact terminal values one ply later, so a depth-$d$ search with the check sees every goal scored at depth $d + 1$. A depth-1 search already sees every reply that scores.

**Cheap proofs first.** Generating every leaf's moves would be ruinous (section 1.7.3), so two cheap tests come first, each able to *prove* there is no threat:

1. **No goal is reachable.** A complete move bounces only on occupied points and ends on the first free point it reaches. A *flood fill* from the ball, along undrawn segments and onward only through occupied points, finds every point a chain could reach. It over-approximates, since a real chain uses segments up as it goes, but an over-approximation is what a proof of "no" needs: if the goal is not in its set, no move scores.
2. **A quiet pass exists.** A single pass to a free field point ends the move without losing, so the side is neither stuck nor forced into an own goal.

If both hold, the leaf gets its static score without generating moves.

**The root trap filter.** A root move $a$ is kept when it wins at once, or when it does not lose at once and in $s \cdot a$ the opponent has (i) no reply that scores and (ii) no reply after which every one of our moves loses at once: the tactical suite's definition of safe (section 1.2.3). Cheap proofs come first again: the flood fill for (i), and for (ii) a test that every free point the opponent's move could end on has at least two free neighbours, so we keep a quiet pass there (one is used up at most by the move's own arrival, as the code's comment argues). The filter gives up past 300 000 nodes, or a quarter of the budget if smaller, and then keeps every move; a capped generation never counts as a trap; and if no move survives, all are kept, so that the search still picks the slowest loss. The threat check alone sees a reply of type (i) at depth 1 but one of type (ii) only at depth 2, which a dense position may not allow; hence both.

### 1.8.3 Case study: the running example and the tactical suite

**The question.** What do the check and the filter do in the running example, and how much did they change the project's bots on its tactical suite?

**The method.** The leaf value:

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:357-376`

```haskell
-- | The value of a leaf for the player to move there, with the threat check:
-- a scoring complete move is a win, and having no complete move that avoids
-- losing at once is a loss (R07). Otherwise the static score.
leafValue :: SearchOptions -> Player -> Int -> B.Position -> M s Int
leafValue o pl ply p
  -- cheap first: no reachable goal and a quiet pass means no threat either way
  | not (B.goalMaybeReachable p) && B.hasQuietPass p = pure (soEval o pl p)
  | otherwise = do
      spent <- getsS stNodes
      if spent > soFirst o then pure (soEval o pl p) else checked
  where
    checked = do
      g <- genS p
      pure $
        if genWins g
          then winScore - (ply + 1)
          else
            if all (\(_, q) -> isJust (B.ending q)) (genMoves g)
              then ply + 1 - winScore
              else soEval o pl p
```

1. Lines 6–7: the cheap tests (`not (B.goalMaybeReachable p)` and `B.hasQuietPass p`) give the static score `soEval o pl p` at once.
2. Lines 8–10: so does a search that has spent more than `soFirst` nodes (the limit of section 1.7.3: infinite except for the learned bots).
3. Lines 11–20: otherwise generate the moves. A scoring move: a win one ply later. Every move ends the game (and none scored, so all lose): a loss one ply later. Otherwise the static score.

The root trap filter:

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:519-554`

```haskell
safeRootMoves :: Int -> Player -> [(Move, B.Position)] -> ([(Move, B.Position)], Int)
safeRootMoves cap me ms = go ms [] 0
  where
    holds r = fmap winner (B.ending r) /= Just (other me)
    -- past the cap the check gives up and the search sees every move
    giveUp n = ([], n)
    go [] acc n = (reverse acc, n)
    go (x@(_, q) : rest) acc n
      | n > cap = giveUp n
      | otherwise = case B.ending q of
          Just e
            | winner e == me -> go rest (x : acc) n
            | otherwise -> go rest acc n
          Nothing
            -- cheap first: no reachable goal and no reply that can leave us stuck
            | not (B.goalMaybeReachable q) && B.noStuckReply q -> go rest (x : acc) (n + 1)
            | otherwise ->
                let g = moves q
                    n1 = n + 1 + genExpanded g
                 in if genWins g
                      then go rest acc n1
                      else case trappedBy (genMoves g) n1 of
                        Nothing -> giveUp cap
                        Just (True, n2) -> go rest acc n2
                        Just (False, n2) -> go rest (x : acc) n2
    -- does some reply leave every move of ours losing at once? 'Nothing'
    -- when the cap runs out on the way
    trappedBy [] n = Just (False, n)
    trappedBy ((_, r) : rs) n
      | n > cap = Nothing
      | isJust (B.ending r) || B.hasQuietPass r = trappedBy rs n
      | otherwise =
          let h = movesUntil holds r
              n' = n + 1 + genExpanded h
           in -- a capped generation proves nothing: not a trap
              if genWins h || genCapped h then trappedBy rs n' else Just (True, n')
```

1. Lines 1–9: the safe moves and the nodes spent; `holds r` says that `r`, reached by one of our moves, is not lost for us; past the cap the filter gives up and returns none, so the search keeps all.
2. Lines 10–16: a move that ends the game is kept only if it won; the cheap proofs (no reachable goal, `B.noStuckReply`) make a move safe.
3. Lines 17–25: otherwise generate the replies; a scoring one drops the move; else `trappedBy` looks for a trap.
4. Lines 26–36: a reply that ends the game or leaves us a quiet pass is no trap; otherwise our moves are generated until one `holds`, and if none does (and nothing was capped), the reply is a trap.

With the engine's generator and these definitions (the solutions file's script), the running example's 185 moves fall into three groups (`worked.py` example 1.9):

| Kind of root move | Moves | Share |
|---|---|---|
| Loses at once (own goal, or stuck mid-move) | 51 | `51/185 = 27.6%` |
| The owner has a reply that scores | 119 | `119/185 = 64.3%` |
| The owner has a reply that leaves the bot only losing moves | 0 | 0% |
| Safe | 15 | `15/185 = 8.1%` |

**The result.** The `51 + 119 = 170` unsafe moves are all of the simplest kinds: terminal positions, which any search sees, and scoring replies, which the threat check sees at depth 1. So **a search that looks one reply ahead with the threat check rejects all 170 unsafe moves**, even with the crudest static score and almost no budget. The engine confirms it: the search with the progress evaluation and a budget of one node (`search-old:1`), which runs only its first iteration and whose filter gives up after its first check, plays a safe move; here the threat check does all the work. The trap-aware search at its normal budget plays `SE S SW SE SW NW`, six passes in the left half to $(1, 9)$, deep in its own half (Figure 1.2).

![The running example with the search's safe move](figures/01-running-example-safe-move.svg)

*Figure 1.2.* The running example ([chapter 0, Figure 0.3](00-preface-and-the-game.md#052-the-position)) with the trap-aware search's move at 200 000 nodes, dashed: six passes from $(2, 5)$ to $(1, 9)$. Compare [chapter 0's Figure 0.4](00-preface-and-the-game.md#053-what-happened), where the Monte Carlo bot's `N SW` lets the owner score. Made with `python3 docs/book/tools/board.py docs/book/figures/01-running-example-safe-move.json --passes 148 --then 6 --labels --out docs/book/figures/01-running-example-safe-move.svg`, from a file that holds the game's first 148 passes and then the search's move (`SE S SW SE SW NW`, from the solutions file's script); only the drawing uses it.

On the 44 positions of the tactical suite, the project recorded these rates of safe moves, at the node budgets of its tests:

| Bot | Safe moves chosen | Share |
|---|---|---|
| Level 1, level 2 and the Monte Carlo bot (`ab2`, `ab4`, `mcts`) | 2 of 44 each | `4.5%` |
| The trap-aware search (`strong`), 200 000 nodes | 43 of 44 | `97.7%` |
| The goal-access search (`search-access`), 200 000 nodes | 42 of 44 | `95.5%` |
| The search with the endgame solver (`master`), 1 000 000 nodes | 44 of 44 | 100% |

The specification asked for 90%, `39.6` of 44 (`worked.py` example 1.12), so 40 cases. The jump from 2 to 43 is this section's story: the old bots' beams cut the safe moves (section 1.3.3); the new search searches every move and checks the threats at its leaves. When the search was first measured, 60 000 nodes gave 41 cases; at the book pin, 60 000 nodes give 43 and even 2000 give 42 (box below).

> [!WARNING]
> **Pitfall: a test that checks its own definition.** The root trap filter uses the suite's own definition of "safe", one reply deep, so a search with the filter passes the suite almost by construction: the suite mainly checks that the filter works, as the project noted, and deeper traps would need deeper cases. A benchmark that shares a definition with what it measures cannot tell you whether the definition was right; for that you need games ([chapter 3](03-measuring-strength.md)).

**What it means: search and knowledge.** Seeing every one-move threat is not playing well. In the tournament of 2026-11-30 ([chapter 3](03-measuring-strength.md#333-case-study-the-tournament-of-2026-11-30)) the trap-aware search won all 111 of its games shorter than 30 complete moves, but only `68/315 = 21.6%` of those of 45 moves or more (`worked.py` example 1.12): short games are decided by tactics, long ones by slow positional questions ([chapter 2](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)) that a two-move search with a weak evaluation misses. Search and evaluation complement each other; most of this book is about the evaluation.

> [!NOTE]
> **Run it yourself.** The tactical suite at three budgets of the trap-aware search (`search:N`), about ten seconds after the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine):
>
> ```bash
> cabal run -v0 bot-tune -- tactics test/fixtures/tactics.txt search:2000 search:60000 strong
> ```
>
> It prints `search:2000  42 /  44 safe (95%)`, `search:60000  43 /  44 safe (98%)` and `strong      43 /  44 safe (98%)`, each with the cases missed.

## 1.9 Monte Carlo tree search

### 1.9.1 Intuition: play it out many times

Minimax needs a static evaluation, and good ones are hard to write ([chapter 2](02-evaluation-by-hand.md)). Monte Carlo methods avoid it: to judge a position, *play the game out* quickly, with some randomness, many times, and count the wins. Done only at the root, this wastes most playouts on bad moves. **Monte Carlo tree search** (MCTS) grows a tree and spends its playouts where they inform most. Each *iteration* has four steps:

1. **Selection.** From the root, walk down the tree, at each node choosing a child by a rule that balances "it did well" against "we know little about it".
2. **Expansion.** At the end of the walk, add the node's children.
3. **Playout.** From the new node, play a quick game to the end or to a cut-off.
4. **Backup.** Add the result to every node on the path.

After the last iteration, play the root move visited most.

### 1.9.2 The mathematics: bandits, UCB1 and UCT

At one node, choosing the next child to try is a *multi-armed bandit* problem: a row of slot machines (*arms*), each paying a win with unknown probability, and you want to win as often as possible over many pulls. Always pulling the best arm so far can lock onto a lucky bad arm; pulling uniformly wastes pulls on arms known to be bad.

**UCB1** (Auer, Cesa-Bianchi and Fischer, 2002) pulls the arm with the largest *upper confidence bound*

$$
\frac{W_i}{n_i} + c \sqrt{\frac{\ln N}{n_i}},
$$

with $n_i$ the pulls of arm $i$, $W_i$ its wins and $N = \sum_i n_i$; an arm never pulled goes first. The first term is the mean so far (*exploitation*); the second (*exploration*) is large when an arm was pulled rarely relative to the total, and grows with $N$ only like $\sqrt{\ln N}$. An arm left alone keeps its $n_i$ while $\ln N$ grows, so its bonus grows without bound and it is pulled again eventually. A bad arm, with true mean $\mu_i$ below the best arm's $\mu^\ast$, has $W_i/n_i \approx \mu_i$ once pulled often, and is chosen only while its bonus makes up the difference, roughly while $c\sqrt{\ln N / n_i} \ge \mu^\ast - \mu_i$, that is while $n_i \le c^2 \ln N / (\mu^\ast - \mu_i)^2$: only about logarithmically often. Its analysis, for rewards between 0 and 1, uses $c = \sqrt 2$; in practice $c$ is tuned.

**UCT** (Kocsis and Szepesvári, 2006, "upper confidence bounds applied to trees") uses UCB1 at every node during selection, with $W_i / n_i$ the child's win rate for the side to move at the parent and $N$ the parent's own visit count. Kocsis and Szepesvári proved that, with every move kept in the tree and a large enough exploration constant, the most visited moves concentrate on the minimax-best ones as iterations grow. A program that cuts moves from the tree, as the project's bot does (section 1.9.3), loses this guarantee.

**A worked example.** The project's bot uses $c = 0.7$. A parent visited $N = 300$ times has `ln 300` equal to `5.704`. Child $A$ won 20 of its 30 visits for the parent's mover, $B$ 2 of 3. Their scores: $A$, `0.667 + 0.305 = 0.972`; $B$, `0.667 + 0.965 = 1.632` (`worked.py` example 1.11). Same mean, but $B$ was tried ten times less, so it is visited next.

### 1.9.3 Case study: the Monte Carlo bot and the running example

**The question.** The running example's bot (`mcts`, then level 3) made 3000 iterations and chose `N SW`, which lets the owner score. Why did it not find a safe move?

**The method.** Its selection, expansion and backup:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:638-669`

```haskell
-- One selection, expansion, playout and backup. Returns the result from the
-- first player's view.
iterateTree :: Classic -> SMGen -> Tree -> (Tree, Double, SMGen)
iterateTree c0 g t
  | Just e <- B.ending (position t) =
      let r = if winner e == First then 1 else 0
       in (record r t, r, g)
  | otherwise = case children t of
      Nothing ->
        let kids = [(m, leaf q) | (m, q) <- expand c0 (position t)]
         in iterateTree c0 g t {children = Just kids}
      Just [] ->
        let (r, g') = playout c0 g (position t) in (record r t, r, g')
      Just kids ->
        let mover = B.toMove (position t)
            parentN = fromIntegral (max 1 (visits t)) :: Double
            score (_, k)
              | visits k == 0 = 1 / 0
              | otherwise =
                  let n = fromIntegral (visits k)
                      w = if mover == First then firstWins k else n - firstWins k
                   in w / n + 0.7 * sqrt (log parentN / n)
            (i, _) = foldl' (\(bi, bs) (j, k) -> let s = score k in if s > bs then (j, s) else (bi, bs)) (0 :: Int, -1 / 0) (zip [0 ..] kids)
            (m, c) = kids !! i
            (c', r, g') =
              if visits c == 0 && B.ending (position c) == Nothing
                then let (r0, g1) = playout c0 g (position c) in (record r0 c, r0, g1)
                else iterateTree c0 g c
            kids' = take i kids ++ [(m, c')] ++ drop (i + 1) kids
         in (record r t {children = Just kids'}, r, g')
  where
    record r node = node {visits = visits node + 1, firstWins = firstWins node + r}
```

1. Lines 1–7: one iteration, returning the new tree, the result for the first player (1 a win, 0 a loss) and the random generator; at a finished game the result is known.
2. Lines 8–13: an unexpanded node gets its children (`expand`) and the iteration continues from it; a node with no moves is played out.
3. Lines 14–22: selection. Each child scores infinity (`1 / 0`) if never visited, so every child is tried once, otherwise its win rate for the parent's mover plus `0.7 * sqrt (log parentN / n)`: UCT with $c = 0.7$.
4. Lines 23–32: the best child is played out if new, otherwise searched recursively; `record` adds a visit and the result.

`expand` keeps a move that wins at once, alone, if there is one; otherwise the **10 best moves by the simple static score**, the bot's *width*. A playout goes pass by pass for up to 300 passes: it takes a goal if it can, avoids an own goal if it can, and otherwise plays the pass the static score likes best with probability 0.7, a random one with probability 0.3; a playout cut off is scored by a logistic function of the static score (an S-shaped map from a score to a number between 0 and 1, [chapter 4](04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient)). The final move is the root child with the most visits.

With 3000 iterations and 10 root children, each child gets about `3000 / 10 = 300` visits if they share evenly (`worked.py` example 1.11). But those 10 are the 10 best by the static score, and section 1.3.3 showed that the 15 best by that score are all unsafe. **The Monte Carlo bot never considered a safe move.**

**The result.** Its tree did see the danger. When it expanded `N SW`, its capped generator listed 1 544 complete moves for the owner, 18 of which score, and a scoring move is kept alone, so every later visit to `N SW` was a loss. The other nine children are of the same kind (the owner has a scoring reply after each), so the bot had only losing moves to choose from and played the one it had visited most. The engine reproduces this: at seeds 1, 2 and 3 the bot plays `N SW`, the move of the real game.

The measured series against alpha-beta, on 10 × 8 with colours alternating (each bot moves first in half the games) and four random opening passes ([chapter 3](03-measuring-strength.md#31-win-rates-and-their-noise) reads such series):

| Match | Result |
|---|---|
| The Monte Carlo bot (3000 iterations) against level 2 (`ab4`) | 11 of 20 for the Monte Carlo bot, a slim margin |
| The Monte Carlo bot at 10 000 iterations against itself at 3000 | 27 of 40 for 10 000, at 1602 ms per move against 523 ms |
| The trap-aware search (200 000 nodes) against the Monte Carlo bot | 15 of 20 in the ordering test, 33 of 40 in a longer run |
| The same on the 1 s clock | 7 of 8 |

More iterations helped but cost too much time (1.6 s per move, 14 s at most, against a bar of under a second), so the bot stayed at 3000 and the new search went above it; later an alpha-beta bot with a better evaluation ([chapter 2](02-evaluation-by-hand.md#23-retreat-and-the-no-concede-guard)) replaced it at level 3.

**What it means.** The bot shared the old alpha-beta bots' fatal cut, and its greedy pass-by-pass playouts were, in the specification's words, a poor stand-in for a position's value "in a game of forced bounce lines". Strong Monte Carlo programs replace both with learned networks ([chapter 6](06-self-play.md#69-alphazero-style-search-with-policy-and-value-networks-theory-not-used-in-this-project), as theory); the project chose alpha-beta with a learned evaluation instead.

## 1.10 The endgame solver

### 1.10.1 Intuition: when the board is full, prove it

Late in a game the board is crowded and one side can often force a win in a few moves. A search that can *prove* a forced win should play it at once, and one that proves a forced loss should resist as long as possible. An **endgame solver** accepts only proofs: it answers "win", "loss" or "I do not know".

### 1.10.2 The mathematics: proof by search

Run the same depth-limited negamax, but score every leaf that is neither terminal nor settled by the threat check as **0**, and turn the reductions off. Scores of the form $\pm(\mathrm{winScore} - t)$, *mate scores*, then come only from real endings and from the threat check, which are exact.

**Claim.** If the root's value is a positive mate score $v$, the side to move can force a win.

**Why.** The root's value is attained by one move at each of our nodes; at each opponent node every reply has a value, from our view, of at least $v$, or the opponent would choose a lower one. (The argument is about the full depth-$d$ tree, not the nodes the search visited: by section 1.3.2, alpha-beta with the infinite window returns that tree's exact value. A mate score taken from the transposition table may come from a deeper search, but that search made the same argument, so the strategy tree simply continues below that node.) Follow our chosen moves and *every* reply down to the leaves: each leaf reached is worth at least $v > 0$ to us, so none is an unknown leaf (0) or a loss. All leaves of this *strategy tree* are exact wins, so the strategy wins against any defence. A negative mate score proves a loss the same way.

The solver deepens one complete move at a time and stops at the first depth with a mate score at the root, or when its node cap runs out ("unknown"). The first win found is therefore the fastest. A win at ply $t$ ($v = \mathrm{winScore} - t$) takes $\lfloor (t + 1)/2 \rfloor$ of our own moves, since we move at plies 1, 3, 5, …: for $t = 3$, `(1 000 000 - 999 997 + 1) div 2 = 2` (`worked.py` example 1.3). For a proven loss the maximum picks the least negative score, the move that holds out longest.

### 1.10.3 Case study: the solver and the search with the solver

**The question.** Does an exact solver make a bot stronger, and when is it worth running?

**The method.**

Excerpt: `src/PaperSoccer/Search.hs@84a9a61:658-695`

```haskell
-- | Tries to prove the result of the position exactly: a search that scores
-- every position it cannot resolve as 0 and has no reductions, deepened one
-- complete move at a time until a depth gives a win or a loss score, or the
-- node cap runs out. A win or loss score can only come from real endings
-- and from the leaf threat check (both exact), so a proof is never wrong;
-- running out of nodes, or any move generation hitting the safety cap
-- (its list may be incomplete), gives 'Unknown'. The first win found is the
-- fastest.
solve :: Int -> B.Position -> Solved
solve cap p
  | isJust (B.ending p) = Solved Unknown 0
  | otherwise = case genMoves rootGen of
      [] -> Solved Unknown (genExpanded rootGen)
      ms
        | genWins rootGen -> Solved (ProvenWin (fst (headOr ms)) 1) (genExpanded rootGen)
        -- an incomplete root list proves nothing
        | genCapped rootGen -> Solved Unknown (genExpanded rootGen)
        | otherwise -> runST (newSt (genExpanded rootGen) 0 cap >>= go ms 1)
  where
    o = (defaultOptions (\_ _ -> 0) cap) {soReductions = False}
    rootGen = moves p
    headOr (x : _) = x
    headOr [] = error "solve: no move"
    go :: [(Move, B.Position)] -> Int -> St s -> ST s Solved
    go ms d st
      | d > 64 = pure (Solved Unknown (stNodes st))
      | otherwise = do
          r <- runM (rootSearch o d ms 0 p) st
          case r of
            Nothing -> pure (Solved Unknown cap)
            Just ((v, m), st')
              -- a generation past the safety cap was finished greedily, so its
              -- move list may be incomplete: no proof from such a search
              | stCapped st' > 0 -> pure (Solved Unknown (stNodes st'))
              -- a win at ply k takes (k + 1) `div` 2 of our own moves
              | v > winScore - 10000 -> pure (Solved (ProvenWin m ((winScore - v + 1) `div` 2)) (stNodes st'))
              | v < 10000 - winScore -> pure (Solved (ProvenLoss m (v + winScore)) (stNodes st'))
              | otherwise -> go ms (d + 1) st' {stKillers = IM.empty}
```

1. Lines 1–8: the comment states the method and the guarantee: a proof is never wrong, and running out of nodes, or any generation hitting the generator's safety cap (whose move list may be incomplete), gives "unknown".
2. Lines 11–18: no proof for a finished game or a position without moves; a winning move found by the generator is a win in one move; a root list cut by the safety cap proves nothing; otherwise deepen from depth 1.
3. Line 20: the options score every unresolved leaf 0 (`\_ _ -> 0`) and turn reductions off.
4. Lines 25–38: each depth is searched by the ordinary root search. Out of nodes, or a capped generation: unknown. A win score: `ProvenWin`, the move and our number of moves, by the formula of section 1.10.2. A loss score: `ProvenLoss`, the move that holds out longest and the number of complete moves until the end. Otherwise the next depth.

The search with the solver (`master`, briefly the app's top level) tries the solver first in dense positions, with 40 or more drawn segments, giving it a fifth of the budget; a proof is played at once, otherwise the normal search uses what is left. The threshold came from a measurement: over 317 positions along the tactical suite's games, the solver with a cap of 300 000 nodes proved 28 (`28/317 = 8.8%`, `worked.py` example 1.12), all from about 40 passes on, at costs from a few hundred to about 280 000 nodes.

**The result.** The search with the solver at 200 000 nodes beat the plain search at 40 000 nodes in 27 of 40 games, but at an equal budget of 200 000 each it won **10 of 20**: its edge was its five times larger budget, not the solver. At its test budget of 1 000 000 nodes it chose a safe move in all 44 tactical cases; at that budget it took 4.4 s per move on average, and up to 21 s in dense positions. In the running example (148 drawn segments, dense enough), the solver with that bot's test share of 200 000 nodes finds no proof for the bot: "unknown". After the bot's `N SW`, it proves the owner's win in one move after 160 nodes.

**What it means.** Proofs are valuable but rare in mid-game, and a search that sees one-move threats finds most of the same wins. The goal-access search later replaced the search with the solver at the top of the app.

## Key takeaways

- A game is a tree of positions, one complete move per step; it grows like $b^d$, and in paper soccer $b$ ranges from a handful to over 100 000.
- Minimax assumes both sides play their best; negamax computes it with one rule, $V(s) = \max_a (-V(s \cdot a))$. Beyond the horizon a static evaluation guesses.
- Alpha-beta returns the minimax value exactly; with perfect ordering it needs $b^{\lceil d/2 \rceil} + b^{\lfloor d/2 \rfloor} - 1$ leaves instead of $b^d$.
- A beam that cuts moves by a static score changes the answer: in the running example the 15 moves the simple score liked best were all unsafe.
- Iterative deepening costs at most $b/(b-1)$ times its last iteration; bitboards and Zobrist hashing make each node cheap and merge transpositions.
- A node budget is repeatable on any machine; a clock is not.
- The threat check at the leaves and the root trap filter remove moves that lose to one reply; in the running example they reject all 170 unsafe moves.
- The project's MCTS cut each node to 10 moves by the simple score and so had only losing moves to choose from.
- An endgame solver proves wins exactly; at equal budget it added nothing measurable.

## Exercises

### Check yourself

**Exercise 1.1.** What is the difference between a leaf and a terminal position?

<details><summary>Answer</summary>

A leaf is any node where the search stops; a terminal position is one where the game is over. Every terminal position in the tree is a leaf, but most leaves of a depth-limited search are not terminal: the search stops there at its horizon and scores them with the static evaluation (or, with the threat check, an exact value one move later).

</details>

**Exercise 1.2.** Alpha-beta and a beam of 12 moves both skip parts of the tree. Which can change the move chosen, and why?

<details><summary>Answer</summary>

Only the beam. Alpha-beta skips a subtree only after proving that it cannot change the root's value (section 1.3.2). A beam skips moves because a static score ranks them low, which is a guess; when the guess is wrong the best move is never searched, as in the running example, where all 12 moves of the beam were unsafe.

</details>

**Exercise 1.3.** Why does the project charge a move generation $1 + x$ nodes, $x$ being the intermediate positions it expanded, rather than one node?

<details><summary>Answer</summary>

Listing the complete moves is itself a search over passes, and in crowded positions it is a large part of the work (up to hundreds of thousands of moves, [chapter 0](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)). Charging one node per generation would let a 200 000-node search do wildly different amounts of work in different positions, and the budget would no longer track the time.

</details>

**Exercise 1.4.** Two pass orders through a chain of bounces end with the same ball point and the same segments drawn. Why do they get the same Zobrist hash?

<details><summary>Answer</summary>

The hash is the XOR of the keys of the final facts: the ball's point, each drawn segment and the side to move. XOR is commutative and associative, so the order of the segments does not matter, and the keys of intermediate ball points cancel in pairs ($x \oplus x = 0$).

</details>

**Exercise 1.5.** In the running example, the search with the progress evaluation and a budget of one node (`search-old:1`) plays a safe move. Which part of the search does the work, and why is the budget irrelevant?

<details><summary>Answer</summary>

The threat check at the leaves of the first iteration, which always completes whatever the budget (section 1.7). At depth 1 every leaf is a position after one of our moves, with the owner to move: a move that loses at once is a terminal leaf, and the check sees whether the owner can score. The 170 unsafe moves are all of these two kinds, so depth 1 with the check rejects them all.

</details>

### Pen and paper

**Exercise 1.6.** A root (our move) has moves $m_1$, $m_2$, $m_3$; after each, the opponent has three replies, with leaf values from *our* view: under $m_1$: $2, 5, 3$; under $m_2$: $1, 8, 6$; under $m_3$: $4, 0, 7$.

1. Compute the minimax value and the best move.
2. Run alpha-beta with the infinite window, moves and replies left to right, and list the leaves it never evaluates.
3. Reorder the replies under $m_2$ and $m_3$ so that alpha-beta evaluates as few leaves as possible. How many does it evaluate, and how does that compare with $b^{\lceil d/2 \rceil} + b^{\lfloor d/2 \rfloor} - 1$ for $b = 3$, $d = 2$?

**Exercise 1.7.** On a uniform tree with branching factor $b$ and depth $d$:

1. Give alpha-beta's best-case number of leaves for $b = 12$, $d = 3$, and compare it with minimax.
2. Show that iterative deepening to depth $d$ costs less than $b/(b-1)$ times its last iteration, and evaluate the bound for $b = 185$, the running example's number of root moves.
3. If alpha-beta with perfect ordering needs about $b^{d/2}$ leaves, how much deeper can it search than minimax with the same number of leaves?

**Exercise 1.8.** Zobrist hashing.

1. A pass from point $i$ to point $j$ draws segment $e$ and bounces. Write the new hash in terms of the old one, and show that undoing the pass restores the old hash.
2. Two positions differ only in whether one segment is drawn. Show that their hashes differ unless that segment's key is 0, and say how likely that is.
3. A table holds $n = 2^{20}$ positions. Treating the bound of section 1.6.2 as exact, about how many full tables would you expect to fill before one contains a collision?

**Exercise 1.9.** A parent visited $N = 100$ times has three children: $A$ with 40 visits and 22 wins for the parent's mover, $B$ with 50 visits and 30 wins, $C$ with 10 visits and 4 wins. With $c = 0.7$, which child does UCT select next? Which with $c = 0$?

**Exercise 1.10.** The solver's root search returns the value $v = 999\,995$ at the root, for the side to move.

1. At which ply does the forced win end, and how many of its own complete moves does the winner need?
2. The position at ply 2 on that winning line was stored in the transposition table. What number is stored, and what is read back at a node at ply 4 that reaches the same position?

### With the code

**Exercise 1.11.** (Needs the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine); a few seconds.) Put the running example's case in a file of its own and run:

```bash
grep '^owner-trap-1-148' test/fixtures/tactics.txt > /tmp/one.txt
cabal run -v0 bot-tune -- tactics /tmp/one.txt ab2 ab:3 ab4 ab:6 mcts search-old:1 search:2000 strong
```

Which levels play a safe move? Explain each result with sections 1.3, 1.8 and 1.9: why does more depth not help the alpha-beta levels, and why does one node suffice for `search-old:1`?

**Exercise 1.12.** (Needs the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine); about 10 seconds.) Run the whole tactical suite for the Monte Carlo bot and three budgets of the trap-aware search:

```bash
cabal run -v0 bot-tune -- tactics test/fixtures/tactics.txt mcts search:2000 search:20000 strong
```

Compare with the table of section 1.8.3. Which case does every budget of the search miss? Read its line in `test/fixtures/tactics.txt` (fields separated by `|`: the name, the board size, the passes before the position, the safe moves separated by `;`, and the number of moves) and, using section 1.8.2, suggest what kind of trap it is and why the search might miss it.

**Exercise 1.13.** (Needs the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine); under a minute.) Run the script of the [solutions file](solutions/01-games-as-search.md#how-the-running-examples-numbers-were-produced) that classifies the running example's 185 moves, and read the part of its output that counts the moves and the safe moves at each static score. The old bots sort the moves by this score, best first, and keep the first $k$. Ties are broken by the generator's order, which the output does not show. What is the smallest $k$ that could include a safe move, and the smallest $k$ that is sure to, whatever the order of ties?

## Sources

| Claim | Source |
|---|---|
| Depth counts complete moves; the public levels; the Monte Carlo bot (3000 iterations, UCT, heuristic playouts) | `docs/engine.md:43`, `docs/engine.md:47-53`, `docs/engine.md:59` |
| The older bots' bounds: 1500 positions per generation, 12 moves per node (alpha-beta), 10 (MCTS) | `docs/engine.md:63-66`, `src/PaperSoccer/Bot.hs:363-369`, `src/PaperSoccer/Bot.hs:523-527`, `src/PaperSoccer/Bot.hs:613-616` |
| The running example: 185 moves, 15 safe; the definition of safe | `test/fixtures/tactics.txt:1-3`, `docs/engine.md:136` |
| 51 lose at once, 119 allow a scoring reply, 0 stuck traps, 15 safe; 135 225 replies to the 134 open moves (12 to 9 708 each); 185 and 160 positions expanded; the moves by static score | derived: the `cabal repl` script in `docs/book/solutions/01-games-as-search.md` |
| 134; 34 225; 1009.1; 3.95 times | derived: `worked.py` example 1.1 |
| The negamax worked example | derived: `worked.py` example 1.2 |
| winScore; mate scores; stored relative to the node | `src/PaperSoccer/Search.hs:215-220`, `src/PaperSoccer/Search.hs:336-346`, `src/PaperSoccer/Search.hs:378-380` |
| 999 999, 999 997; 999 998; 2 own moves | derived: `worked.py` example 1.3 |
| The plain minimax and the test that the search equals it | `src/PaperSoccer/Search.hs:629-638`, `test/SearchSpec.hs:221-230` |
| Leaf parity; `ab:3` rejected | `docs/engine.md:194`, `docs/engine.md:287` |
| 23 and 287 leaves, 1.38% | derived: `worked.py` example 1.4 |
| The simple static score `evaluate` | `src/PaperSoccer/Bot.hs:406-421` |
| -24, -208, -824 | derived: `worked.py` example 1.10 |
| "The way out of a trap is often a move that steps back …"; greedy playouts a poor stand-in | `.ai/specs/2026-11-28-stronger-bot-level.md:14`, `.ai/specs/2026-11-28-stronger-bot-level.md:16` |
| Which levels play safe in the running example | derived: `bot-tune tactics` on the case `owner-trap-1-148` (section 1.3.3, exercise 1.11) |
| 22 620; 1.091; 2.000 | derived: `worked.py` example 1.5 |
| The search: negamax PVS, deepening, table, killers, reductions after three moves (not at the root), no beam, ordering by `evaluate` | `docs/engine.md:83-88`, `docs/engine.md:93`, `src/PaperSoccer/Search.hs:458-476`, `src/PaperSoccer/Search.hs:382-456` |
| Deepening as a lazy list; the first iteration always completes; the filter's cost charged first | `src/PaperSoccer/Search.hs:478-512`, `docs/engine.md:89` |
| The searches in the running example: nodes, depths and moves | derived: the `cabal repl` script in `docs/book/solutions/01-games-as-search.md` |
| The bitboard engine: boards, planes, touched points, position, legal mask | `src/PaperSoccer/Bitboard.hs:1-14`, `src/PaperSoccer/Bitboard.hs:107-193`, `src/PaperSoccer/Bitboard.hs:348-355` |
| 117 points; index 56; 641 keys | derived: `worked.py` example 1.6 |
| Zobrist keys from a fixed seed; the incremental update | `src/PaperSoccer/Bitboard.hs:210-246`, `src/PaperSoccer/Bitboard.hs:496-521` |
| The table: 2^20 entries, deeper entry kept, rebuilt per search; the three bounds | `docs/engine.md:88`, `src/PaperSoccer/Search/Table.hs:1-14`, `src/PaperSoccer/Search/Table.hs:89-111`, `src/PaperSoccer/Search.hs:392-400` |
| The test of the incremental hash | `test/SearchSpec.hs:107-113` |
| 2.98e-08; 1.08e-09 | derived: `worked.py` example 1.7 |
| Nodes: expanded positions, a generation charged 1 + expanded | `docs/engine.md:89`, `src/PaperSoccer/Search.hs:306-312` |
| 245 400 nodes/s on one core, median 333 400 per position, slow positions slow per node | `.ai/specs/research/2026-12-15-search-bench-baseline/README.md:60-64` |
| 519 000 nodes/s; one second buys about 500 000 nodes; 250 000 corrected; played-iteration median 110 229 | `.ai/specs/research/2026-12-16-opening-clock4/README.md:35-38`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:42`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:191` |
| 0.815 s; 519 000 nodes; 0.44 | derived: `worked.py` example 1.8 |
| Time on the server, budgets in tests, the lazy list under a timeout | `.ai/specs/2026-11-28-stronger-bot-level.md:25`, `.ai/specs/2026-11-28-stronger-bot-level.md:32` |
| The hard cap and its fallbacks; the dense position (about 16 000 moves; 18 s, 7 s, 9 s); the threat checks dominate a dense first iteration; a test can take minutes; `soFirst` | `docs/engine.md:90`, `test/SearchSpec.hs:58-62`, `src/PaperSoccer/Search.hs:230-234`, `src/PaperSoccer/Bot.hs:738-752`, `src/PaperSoccer/Bot.hs:766-771`, `src/PaperSoccer/Bot.hs:845-864` |
| 921 ms and 1142 ms per move, 7 of 8; 0.86 s at 200 000 nodes | `docs/engine.md:76` |
| Four games at once: about −16% node rate per game | `.ai/specs/research/2026-12-16-opening-clock4/README.md:44` |
| The threat check and its cheap tests | `docs/engine.md:87`, `src/PaperSoccer/Search.hs:357-376`, `src/PaperSoccer/Bitboard.hs:365-386`, `src/PaperSoccer/Bitboard.hs:472-479` |
| The root trap filter, its caps; "mainly guards the filter" | `docs/engine.md:116`, `src/PaperSoccer/Search.hs:514-554`, `src/PaperSoccer/Search.hs:582-585`, `src/PaperSoccer/Bitboard.hs:454-467` |
| 27.6%, 64.3%, 8.1%; 170 | derived: `worked.py` example 1.9 |
| The tactical suite: 2 each; 43 at 200 000; 41 at 60 000 when first measured; 42; 44 at 1 000 000; 90% | `docs/engine.md:74`, `docs/engine.md:94`, `docs/engine.md:127`, `.ai/specs/2026-11-28-stronger-bot-level.md:66-67` |
| At the pin: 42, 43 and 43 of 44 | derived: `bot-tune tactics test/fixtures/tactics.txt search:2000 search:60000 strong` |
| 4.5%, 97.7%, 95.5%, 39.6; 8.8%; 21.6% | derived: `worked.py` example 1.12 |
| The tournament by game length | `docs/engine.md:456-467` |
| MCTS: UCT with c = 0.7, width 10, playouts, final choice by visits | `src/PaperSoccer/Bot.hs:604-707` |
| UCT worked example; 300 visits | derived: `worked.py` example 1.11 |
| After `N SW`: 1 544 moves, 18 scoring; `N SW` at seeds 1–3 | derived: the `cabal repl` script in `docs/book/solutions/01-games-as-search.md` |
| MCTS series and the 10 000-iteration decision | `docs/engine.md:68-71`, `docs/engine.md:157-168`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:15-43` |
| The Monte Carlo bot replaced at level 3 | `docs/engine.md:59`, `docs/engine.md:208` |
| The solver and the search with the solver | `docs/engine.md:61`, `docs/engine.md:118-128`, `src/PaperSoccer/Search.hs:640-695`, `src/PaperSoccer/Bot.hs:318-327` |
| The solver in the running example | derived: the `cabal repl` script in `docs/book/solutions/01-games-as-search.md` |
| Figure 1.2's data | derived: `docs/book/figures/01-running-example-safe-move.json`, the first 148 passes of `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json` and the search's move |
