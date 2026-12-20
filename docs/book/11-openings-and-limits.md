# Chapter 11. Openings and the limits of measurement

**Prerequisites:** [chapter 3](03-measuring-strength.md) (win rates, Elo, the bootstrap, the resolution of a match, decision rules), [chapter 0](00-preface-and-the-game.md) (positions, complete moves, seeds), and [chapter 1, section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second) (node budgets and the clock). From your courses: the normal distribution, variance and covariance of sums, and a little counting. [Chapter 9](09-where-does-the-bot-lose.md#94-replaying-from-positions-jittered-budgets-as-controlled-variation) (replays from positions, jittered budgets) helps but is not needed.
**Reading time:** about 1 h 15 min, plus about 1 h 30 min for the exercises.

## Learning objectives

After this chapter you can:

- explain what the *ceiling* of an idea is, and design an experiment that measures an idea's best case before anyone builds it;
- recognise games that do not vary, count the distinct starts of a match, and compute an effective number of distinct games;
- derive the variance of a mean over clusters of correlated games, the design effect and the effective sample size, and apply them to a real match;
- read the clustered bootstrap in the project's code, and say what a cluster is and why a start and its mirror image share one;
- compute the power of a match for a given true gain, the gain a match can detect, and the games a question needs;
- tell "not proven" from "no effect", and state what an equivalence margin would add;
- follow a programme of four experiments from its first promising result to its final verdict, rule by rule.

## Summary

Some ideas can be measured before they are built. A book of opening moves stores what a deep search would play, so a match in which the deep search plays live measures the best the book could ever do: the idea's **ceiling**. The project ran that match and got +63 Elo, with an interval far from zero. But its 400 games were near-copies of a few lines, because deterministic bots from the same empty board play the same game unless something makes them differ. This chapter teaches how that was mended and measured: random starts, counting distinct starts, **clusters** of games and the bootstrap that resamples them, the **design effect**, and **statistical power**. Three further runs, each with a rule written before its first game, measured +44, then +17 pooled, then +30 at the server's real budget; no interval over clusters (the intervals the rules used) excluded zero, and the programme ended "**not proven**": not "no effect", but a gain too small for the games the project could afford, and capped by the ceiling.

## 11.1 Ceilings: measure the best case first

### 11.1.1 Intuition: test-drive the fastest car before you build the road

Before building a road to cut a commute, an engineer drives the route at night, when it is empty. If even an empty road saves two minutes, no road will save twenty. The night drive measures the **ceiling** of the idea: the best any version of it could do, cheaply and with no construction.

A ceiling experiment has three properties:

1. **It implements the idea perfectly, at a cost you would never pay in production:** an empty road, a book that contains every position.
2. **Everything else is held fixed.**
3. **It can only flatter the idea.** If the ideal version fails, the real one fails too; a ceiling that passes says only that building is *worth trying*.

This chapter's case is of that kind. Level 5, the learned search, does some of the damage in its lost games early ([chapter 9](09-where-does-the-bot-lose.md#953-case-study-measurement-2b-where-level-5s-losses-begin)). One remedy is an **opening book**: a table, computed in advance, of the moves a much deeper search would play in the first moves. A book contains nothing the deep search does not know, so a bot that simply *runs* the deep search for its first moves plays the book's moves, and a match between it and the plain bot measures the book's value without building it.

### 11.1.2 The mathematics: upper bounds on what an idea can give

**The ideal version.** Let an idea have many possible implementations $I$, and let $R(I)$ be the Elo rating, against a fixed opponent, of the bot that uses implementation $I$. Call $I^\star$ the ideal implementation, the one that does everything the idea promises with no compromise. The ceiling argument rests on one assumption:

$$
R(I) \le R(I^\star) \quad \text{for every realistic } I.
$$

For the opening book this is close to a fact. Write $\mathrm{deep}(s)$ for the move the deep search chooses in position $s$, and $\mathrm{plain}(s)$ for the move of the plain search. A book $\mathcal{K}$ is a set of stored positions; the bot with the book plays

```math
\mathrm{book}(s) = \begin{cases} \mathrm{deep}(s) & \text{if } s \in \mathcal{K}, \\ \mathrm{plain}(s) & \text{otherwise.} \end{cases}
```

The ideal book stores every position the bot can meet in its first moves, so $\mathrm{book}(s) = \mathrm{deep}(s)$ wherever it matters, and by **determinism** ([chapter 0, section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)) the bot with the ideal book plays exactly the same games as the bot that runs the deep search live (in the project's matches the budgets are jittered, but by draws fixed by the seed, so the ideal book is the one computed with those same draws). Their Elo is the same. A real book covers fewer positions and falls back on the plain move elsewhere, which is not *guaranteed* to be worse but has no reason to be better: deeper search is the only thing the book adds.

**What a ceiling experiment decides.** Let $\hat D$ be the measured Elo of the ideal version with a 95% interval $[\theta_-, \theta_+]$ (as in [section 3.5.2](03-measuring-strength.md#352-the-mathematics-the-percentile-bootstrap); in the project, always against the plain bot, so the baseline is 0). The decision rule of a ceiling is one-sided:

- if $`\theta_- > 0`$, the best case is a real gain: building is worth trying (it is not yet proven that the build will capture it);
- if $\theta_- \le 0$, the best case is not shown to gain, and the build is not justified *by this evidence*. Whether that means "stop" depends on whether the experiment could have seen a gain of the size that matters, which is the question of power (section 11.4).

**A ceiling from a decomposition.** A second kind of ceiling asks how much of a problem the idea could possibly touch. If a bot's losses build up over a game, a perfect opening can at best remove the part of the deficit that exists by the end of the opening; what goes wrong later remains. If $\mathrm{gap}(k)$ is the gap between the bot's chances in its lost games and its chances in all games, measured after $k$ complete moves, then an opening that is perfect for the first $k_0$ moves can recover at most the fraction

$$
\frac{\mathrm{gap}(k_0)}{\mathrm{gap}(k_{\text{end}})}
$$

of the final gap, where $k_{\text{end}}$ is a point late in the game. This assumes that the opening's improvement leaves the later play as it was, and it measures both gaps against the same baseline: the bot's score over all games. (Taking $k_{\text{end}}$ at the very end of a lost game, where the win rate is 0, would give a slightly smaller share; the study measured up to move 40.)

**Worked example (`worked.py` example 11.1).** The study of where level 5 loses ([chapter 9](09-where-does-the-bot-lose.md#953-case-study-measurement-2b-where-level-5s-losses-begin)) took 30 games that level 5 at 250 000 nodes had lost against level 5 at 500 000 nodes, replayed each 16 times from given points with small random variations of the node budget, and measured the weaker side's win rate from each point. Its baseline, its score over all games of that pairing, was 0.335; from the lost games' positions after 10 complete moves the win rate was 0.242, and after 40 it was 0.034.

1. The gap at move 10: $0.335 - 0.242 =$ 0.093.
2. The gap at move 40: $0.335 - 0.034 =$ 0.301.
3. The share present by move 10: $0.093 / 0.301 =$ 0.309.

A perfect opening of ten moves could recover at most about a third of what level 5 loses in these games; this bound was computed before any opening experiment, from games already played. The rest is lost in the middle game, where no opening book reaches.

> [!TIP]
> **Key idea.** Before building an expensive remedy, measure the best any version of it could do. If the best case fails, the build fails; if it passes, the build is worth trying, and the ceiling tells you how much there is to gain.

> [!WARNING]
> **Pitfall: a ceiling that is not really the best case.** A ceiling flatters the idea only if its "ideal" version dominates every real one, and only on the question it measured. Below, the deep search ran at four times the plain budget, not eight, so a null result would not have settled eight (the rule said so in advance); and a ceiling measured against level 5 itself says nothing about humans, who reach other positions.

### 11.1.3 Case study: the opening's ceiling

**The question.** The project's brief for better openings put the principle in one line: "**measure the book's value before building it.** A book stores the moves a deep search chooses. Playing the deep search live in the first moves gives the same moves, so its Elo is the book's Elo, at no build cost." Its first step was a ceiling experiment: does a much deeper search in level 5's first moves win games, starting from the empty board, as the server's games start?

Two more facts framed it: every earlier measurement had started from four seeded random opening passes ([chapter 3, section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)), never from the empty board; and twice the nodes had been measured at +119 Elo against the same search at 250 000 nodes, four times the nodes at +121, so ("500k" is 500 000 nodes, the notes' shorthand) "more search pays, and the gain looks spent by about 500k".

**The players.** Level 5 is the learned search: the engine's full search ([chapter 1](01-games-as-search.md#143-case-study-the-engines-search)) with the released network as its evaluation ([chapter 5](05-neural-networks.md)). Searching by a node budget ([chapter 1, section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)) makes its games reproducible. The base budget here is 250 000 nodes per move; section 11.5.3 measures that a one-second move on the server is worth about twice that, so this match and the two after it speak for a level 5 with about half a second per move. The two players were:

- **the deep opening** (`search-learned-mlp:250000+open:10:1000000`): 1 000 000 nodes, four times the budget, for its own first 10 moves of a game, then 250 000;
- **plain level 5** (`search-learned-mlp:250000`): 250 000 nodes for every move.

The project's tool `bot-tune` reads a player's name and gives it its budget. The opening budget is the game loop's business, because a search has no memory of how many moves it has played:

Excerpt: `src/PaperSoccer/OpeningMatch.hs@84a9a61:111-118`

```haskell
-- | The nominal level of a player for its own move @j@ (from 0 at the game's
-- start): @N1@ nodes while @j < K@, the base level after.
budgetLevel :: Budget -> Int -> Level
budgetLevel b j = case (buOpening b, levelAlgorithm l) of
  (Just (k, n), Search c) | j < k -> l {levelAlgorithm = Search c {scNodes = n}}
  _ -> l
  where
    l = buLevel b
```

1. Lines 1–2, the comment: the player's level for its own move number `j`, counted from 0: `N1` nodes while `j < K`, the ordinary level after.
2. Line 3: `budgetLevel` takes a `Budget` (a player: its name, its level and an optional opening budget) and the move number, and returns the `Level` to search with ([Appendix B, section B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures)).
3. Line 4: a `case` on a pair: the player's opening budget `buOpening b` (a `Maybe`, `Nothing` for a plain player) and the algorithm of its level ([Appendix B, section B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
4. Line 5: if there is an opening budget `Just (k, n)` and the level is a full search `Search c`, *and* (the guard `| j < k`) the move is one of the first `k`, the result is the same level with its search settings `c` changed to `n` nodes. `l {levelAlgorithm = …}` and `c {scNodes = n}` are record updates: copies with one field changed ([Appendix B, section B.3](appendix-b-reading-haskell.md#b3-data-types)).
5. Line 6: in every other case (no opening budget, or move `k` or later), the ordinary level `l`.
6. Lines 7–8: `l` is the player's base level, `buLevel b`.

**The games.** Every game started from the empty board, with no random opening passes. Each move's node budget was the mover's nominal budget for that move, *jittered* by a random amount within ±15%, drawn from a seed per game and move. The jitter stands in for the clock's variation, reproducibly ([chapter 9](09-where-does-the-bot-lose.md#94-replaying-from-positions-jittered-budgets-as-controlled-variation) uses the same device). Fresh seeds 9001–9200, both seats per seed, made 400 games.

**The cost.** The more flattering ceiling would be eight times the budget. Two calibration games priced it: at 2 000 000 nodes the deep side's first move from the empty board took 198 s, and 400 games would take about 10 hours on three cores; at 1 000 000, 76 s and about 4.5 hours. Four times was chosen, and rule 2 below says what that leaves open.

**The rule**, committed to the repository before any game:

1. **Build the book** if $`\theta_- > 0`$.
2. **No book at 4×** if $\theta_- \le 0$: "A search four times deeper in level 5's first 10 moves does not measurably win games from the empty board at this resolution (400 games resolve about ±35 Elo)." The 8× point would then be run before the book was dropped.
3. If $`\theta_+ < 0`$, the deep opening measurably *loses*, which would point at a bug in the first moves, not at the book.

A **diagnostic** was run alongside, reported only: on positions from the plain side's own games, how often does the 1 000 000-node search choose a different move from the 250 000-node one?

**The result.** 400 games, none degenerate, none cut off; the deep opening won **236 of 400** (59%):

| player | Elo against plain level 5 | 95% interval (bootstrap over seeds) | score |
|---|---|---|---|
| the deep opening | **+63** | **+37 … +92** | 236/400 (59%) |
| plain level 5 | 0 | — | 164/400 (41%) |

"Verdict by the committed rule: rule 1, build the book." $`\theta_- = +37 > 0`$.

**What it means.** By the rule, the ceiling had passed with room to spare. The project did not build the book, because the same note had a second section: "Read before acting on the verdict: the games are few distinct lines". Section 11.2 explains it.

> [!NOTE]
> **How this was produced.** One job on a laptop in the owner's household, three cores, 8.2 hours: the match 6.3 hours and the diagnostic 1.9 hours, on 2026-12-15. A review amended rule 2 and the cost estimate while the match ran, before any result was read; rule 1 was unchanged ([section 12.2.3](12-research-method.md#1223-case-study-auditing-the-last-opening-run) discusses what such an amendment does to the evidence). The match file is committed (`.ai/specs/research/2026-12-15-opening-ceiling/oc.csv`, one row per game), so every analysis that does not search reruns from it in seconds.

## 11.2 Games that do not vary

### 11.2.1 Intuition: four hundred answers from eight people

A pollster phones 400 numbers, but a faulty dialler reaches only eight households, each about fifty times. She has 400 answers, a narrow confidence interval, and eight opinions.

A match between two deterministic bots can fail in the same way. A bot searching by a node budget is a function: the same position gives the same move ([chapter 0, section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)). Two such bots that start from the same position play the same game, unless the match adds randomness. In the ceiling match the only randomness was the ±15% jitter, and a slightly larger or smaller search often finds the same move. The 400 games were not 400 opinions.

Chapter 3 met a milder case: the bootstrap draws whole openings, because the two games of an opening share it ([section 3.5.1](03-measuring-strength.md#351-intuition-replaying-the-tournament-in-your-head)). Here whole *seeds* share their games with other seeds.

### 11.2.2 The mathematics: distinct games and the effective number

**A game is a function of its start and its random draws.** Write a game of a match as

$$
\text{game} = \mathrm{play}(s_0, u),
$$

where $s_0$ is the starting position and $u$ collects every random draw that influences the game (the jitter of each move, the random choices of any bot that makes some). For deterministic bots $\mathrm{play}$ is a fixed function. If $s_0$ is the same in every game and $u$ rarely changes a move, $\mathrm{play}$ takes only a few values, however many seeds we try. A match has as many *distinct* games as $\mathrm{play}$ has distinct values on its seeds, and no more.

**Classes as a proxy.** We cannot easily compare whole games, but a game file records, for each game, who moved first, who won, and how many complete moves it lasted. Two copies of the same game agree on all three. The project's script `classes.py` therefore groups games into **classes** with the same (first mover, winner, length). Distinct games can share a class by coincidence, so the number of classes is at most the number of distinct games: a *lower* bound on it. It is close to the truth when games are copies, and says little when they are not.

Here is the script's core:

Excerpt: `.ai/specs/research/2026-12-16-opening-confirmation/classes.py@84a9a61:22-37`

```python
    ids = sorted({r["a"] for r in rows} | {r["b"] for r in rows})
    deep = sys.argv[2] if len(sys.argv) > 2 else next(i for i in ids if "+open:" in i)
    classes = Counter((r["first"], r["winner"], int(r["moves"])) for r in rows)
    n = len(rows)
    print(f"{n} games, {len(classes)} distinct (seat, winner, length) classes")
    top = classes.most_common(5)
    for (first, winner, moves), c in top:
        seat = "deep first" if first == deep else "plain first"
        who = "deep" if winner == deep else ("none" if winner == "none" else "plain")
        print(f"  {c:4d} games ({100 * c / n:.1f}%): {seat}, {who} wins in {moves}")
    largest = top[0][1] if top else 0
    print(f"largest class: {largest} games, {100 * largest / max(1, n):.1f}% (validity (b): at most 5%: {'yes' if largest <= 0.05 * n else 'no'})")
    won = sum(1.0 if w == deep else (0.5 if w == "none" else 0.0) for (_, w, _) in classes)
    share = won / len(classes)
    elo = 400 * math.log10(share / (1 - share)) if 0 < share < 1 else float("nan")
    print(f"classes counted once: deep side wins {won:g} of {len(classes)} ({share:.3f}), about {elo:+.0f} Elo")
```

1. Lines 1–2: the players' names, and the deep side: the name given on the command line, or else the one containing `+open:`.
2. Line 3: a `Counter` (a dictionary from a key to how often it occurs) of the triples (first mover, winner, complete moves) over all rows of the match file.
3. Lines 4–10: print the number of games and classes, and the five largest classes with their share, written as "deep first, deep wins in 61" and so on.
4. Lines 11–12: the share of the largest class, and whether it is at most 5% of the games (a validity check that section 11.3.3 introduces).
5. Lines 13–16: **classes counted once**: each class is treated as one game, won by its winner (a game cut off would count half), and the share of classes the deep side won is turned into Elo with the formula of [chapter 3, section 3.2.2](03-measuring-strength.md#322-the-mathematics-the-expected-score).

**The effective number of games.** Suppose the $n$ games fall into groups of exact copies, with $m_1, \dots, m_{n_{\text{cl}}}$ games in the groups ($\sum_j m_j = n$). How many independent games is this worth? Section 11.3.2 derives the general answer; the extreme case is easy now. A group of identical copies carries the information of one game, but the overall score weights it by its size. The score is

$$
\hat p = \frac{1}{n}\sum_{j=1}^{n_{\text{cl}}} m_j X_j,
$$

where $`X_j \in \{0, 1\}`$ is the result of group $j$'s game. If the $X_j$ are independent with variance $\sigma^2 = p(1-p)$,

$$
\mathrm{Var}(\hat p) = \frac{\sigma^2}{n^2}\sum_j m_j^2 .
$$

A score over $n_{\text{eff}}$ independent games would have variance $\sigma^2 / n_{\text{eff}}$. Setting the two equal gives **Kish's effective number**

$$
n_{\text{eff}} = \frac{n^2}{\sum_j m_j^2} = \frac{\left(\sum_j m_j\right)^2}{\sum_j m_j^2}.
$$

It equals $n$ when every group has one game, and $n_{\text{cl}}$ when all groups have the same size; a few very large groups pull it down towards the number of large groups.

**Worked example (`worked.py` example 11.2).** Apply the class count to the ceiling match's file, the first mover taken as the seat:

1. The 400 games fall into 38 classes. The largest has 123 games (30.75% of the match): the deep opening moving first and winning in 61 moves.
2. The sum of the squared class sizes is 20 462.
3. If each class were one game repeated, the effective number of games would be $`400^2 / 20\,462 =`$ 7.82.
4. Counting each class once, the deep side won 18 of 38 classes, a share below one half: about -18.3 Elo.

So if the classes were exact copies, the 400 games would be worth about eight independent ones. They are not quite copies, so the truth lies between 8 and 400; but the second number, a *negative* Elo when each class counts once, shows how much of the +63 rested on the largest class.

**Seeded openings repeat too.** Chapter 3 started its tournaments from four seeded random passes ([section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)) and found in [section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) that the 200 seeds of the release match gave only 60 distinct openings. Here is the code that chooses the passes:

Excerpt: `src/PaperSoccer/Tournament.hs@84a9a61:117-123`

```haskell
randomOpening :: Int -> Size -> Int -> B.Position
randomOpening r s seed = snd (randomMoves r seed (opening seed (4 :: Int) (B.newGame s)))
  where
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)
```

1. Line 1: `randomOpening` takes a number of random complete moves `r`, the board size and the seed, and returns a position.
2. Line 2: start from the empty board (`B.newGame s`), play the four opening passes (`(4 :: Int)` is the number 4 with its type stated), then `r` random complete moves (`randomMoves`, used in section 11.3), and keep the position (`snd` takes the second part of a pair).
3. Lines 4–7: `opening sd k p` plays `k` passes from `p`. When `k` is 0, or the ball has no legal pass (`[]`), it returns `p`. Otherwise it lists the legal passes `ds`, plays the one at index `sd mod |ds|` (`!!` indexes a list from 0), and continues with the next "seed" `sd * 31 + 7`.

The choice is not random at all: it is the seed's remainder modulo the number of legal passes, and the next seed is a fixed linear function of the last one. Remainders of linear functions repeat.

**Worked example (`worked.py` example 11.3).** From the empty board the ball has 8 legal passes. After a pass, the drawn segment cannot be used again, so the next point has 7; so does the third. The fourth usually has 7 as well; it has 6 only when the third pass went back to the centre, which then has two drawn segments.

1. The first pass is chosen by $\mathit{sd} \bmod 8$.
2. The second is chosen by $\mathit{sd}' \bmod 7$, with $`\mathit{sd}' = 31\,\mathit{sd} + 7`$. Since $31 = 4 \cdot 7 + 3$, we have $31 \bmod 7 =$ 3 and $`\mathit{sd}' \bmod 7 = 3\,(\mathit{sd} \bmod 7) \bmod 7`$: it depends only on $\mathit{sd} \bmod 7$. For seed 9402: $9402 \bmod 7 =$ 1, $\mathit{sd}' =$ 291469, and $291469 \bmod 7 =$ 3, which is $3 \cdot 1 \bmod 7$.
3. The same argument applies to the third and fourth passes: whenever a pass has 7 choices, it is decided by $\mathit{sd} \bmod 7$ again. So when the moduli are 8, 7, 7, 7, the whole opening is decided by the pair ($\mathit{sd} \bmod 8$, $\mathit{sd} \bmod 7$): at most $8 \cdot 7 =$ 56 openings.
4. In 2 of the 56 residue classes the fourth pass has only 6 choices (an earlier pass returned to a visited point). There the fourth choice depends on $\mathit{sd}''' \bmod 6$. A number's remainder modulo 6 is fixed by its remainders modulo 2 and modulo 3, and every pair of those occurs: this is the *Chinese remainder theorem*, which holds because 2 and 3 have no common factor. Modulo 2 and modulo 3, $31 \equiv 7 \equiv 1$, so each step $`\mathit{sd} \mapsto 31\,\mathit{sd} + 7`$ adds 1, and three steps add 3: $\mathit{sd}''' \equiv \mathit{sd} + 1 \pmod 2$, already fixed by $\mathit{sd} \bmod 8$, and $\mathit{sd}''' \equiv \mathit{sd} \pmod 3$. That is new information: by the same theorem, since 3 and 56 have no common factor, the seeds of one residue class modulo 56 take all three remainders modulo 3. It splits each of the 2 classes into 3. Total: $56 - 2 + 2 \cdot 3 =$ 60 openings.
5. The pattern repeats with period $\mathrm{lcm}(8, 7, 6) =$ 168 seeds.

So the four seeded passes have **only 60 values for all seeds**; the book's author confirmed this with the engine over seeds 1–10 000 (box below). The release match's 200 seeds could hit at most 60. A seed is a label, not a fresh random draw, unless the generator behind it is a good one.

> [!NOTE]
> **How this was produced.** The book's author counted the distinct seeded openings with the engine's own functions, at the pin, in `cabal repl` (a few seconds):
>
> ```text
> import qualified PaperSoccer.Bitboard as B
> import qualified PaperSoccer.Tournament as T
> import PaperSoccer.Board
> import qualified Data.Set as S
> let key sd = show (B.stateKey (T.randomOpening 0 Size10x8 sd))
> S.size (S.fromList (map key [1..10000]))                     -- 60
> length [s | s <- [1..10000], key s == key (s + 168)]          -- 10000
> length [s | s <- [1..10000], key s == key (s + 56)]           -- 9643
> ```
>
> A small variant that lists the number of legal passes at each of the four steps finds the moduli 8, 7, 7, 7 on 162 of every 168 seeds and 8, 7, 7, 6 on the other 6.

> [!WARNING]
> **Pitfall: deterministic games that do not vary.** A match between deterministic bots is only as varied as its starts and its random draws. Before trusting an interval, count the distinct starts, and look at how the games spread over them. Neither a large number of games nor a large number of seeds guarantees a large number of different games.

### 11.2.3 Case study: "the games are few distinct lines"

**The question.** The ceiling match passed its rule at +63, interval +37 … +92. Did it measure what it claimed, that a deeper search in the first moves wins games?

**The method.** After the verdict, and without changing it, the note counted the distinct positions where the plain side moved before complete move 20 in 120 of its games (seeds 9001–9060), grouped the 400 games into classes, and recomputed the score with each class counted once.

**The result.**

- The plain side's 1 200 positions before move 20 were only **40 distinct positions**. "From the empty board, ±15% jitter seldom changes a move, so most games of a seat follow the same few lines."
- Counted by who moved first (`classes.py`), the 400 games fall into 38 classes; the largest, a deep-opening win in 61 moves, holds 123 games, 31% of the match (worked example 11.2).
- Counting each class once, the deep opening wins 18 of 38, about −18 Elo. With a finer notion of seat (the file's column order), which splits some of these classes in two, there are 59 classes, of which "the deep opening wins 27 of 59: share 0.46, about −30 Elo (bootstrap −129 … +66). No evidence either way."
- The diagnostic also showed *where* the two searches differ. On the empty board itself they open differently (250 000 nodes plays `NW`, 1 000 000 plays `N`); from move 1 to move 8 they agree on every position the plain side reached; later they disagree on about a quarter to a half of the few positions there were. "A few deep moves (the first move and a handful around k = 9 and 15) carry the whole difference."

**What it means.** The +63 is true of one narrow thing: "level 5 against itself from the empty board on node counts with this jitter: the deeper first moves steer into lines where it wins." The bootstrap over seeds had treated each seed as independent, but "seeds are draws from a handful of lines, so the interval above is much narrower than the evidence: it measures how often the jitter sends play down each line, not how many different openings were tested." The note had anticipated correlated games among its limits, but "not this degree".

The class count does not override the rule. The verdict stands as the rule gave it; what changes is the next step, which the rule does not govern: "before investing in the book builder (step 2), confirm with games that actually differ". The confirmation run of section 11.3 makes the games differ.

> [!NOTE]
> **Run it yourself.** No build needed. From the repository root:
>
> ```bash
> python3 .ai/specs/research/2026-12-16-opening-confirmation/classes.py \
>     .ai/specs/research/2026-12-15-opening-ceiling/oc.csv
> ```
>
> prints, in well under a second:
>
> ```text
> 400 games, 38 distinct (seat, winner, length) classes
>    123 games (30.8%): deep first, deep wins in 61
>     48 games (12.0%): plain first, plain wins in 33
>     24 games (6.0%): deep first, deep wins in 52
>     23 games (5.8%): plain first, plain wins in 53
>     21 games (5.2%): plain first, plain wins in 43
> largest class: 123 games, 30.8% (validity (b): at most 5%: no)
> classes counted once: deep side wins 18 of 38 (0.474), about -18 Elo
> ```
>
> Exercise 11.7 asks you to compare this with the later runs.


## 11.3 Random starts and clusters of games

### 11.3.1 Intuition: pupils in classrooms

A researcher wants to know how many hours pupils sleep. She visits 29 classrooms and asks every pupil, 400 pupils in all. Pupils in one classroom are alike: if one classroom sleeps badly, all its pupils do. Her 400 answers are worth more than 29 (pupils do differ inside a class) and less than 400 (they are not independent). Statisticians call this **cluster sampling**, and they have a number for the loss: the *design effect*.

The confirmation run of the opening programme did the same thing on purpose. To make games differ, it started each game with two random moves; the 200 seeds then fell on 54 different starts. Two seeds that land on the same start play games that share their first moves and often more, so they are pupils of one classroom. So are two seeds whose starts are mirror images of each other about the middle column: the same opening seen in a mirror, whose games are likely to be alike. The run counted its evidence by classrooms, not by pupils: it resampled whole **clusters** of seeds in the bootstrap.

Two facts follow, and the rest of the section makes them precise:

1. **Clusters cost precision.** The more alike the games of one cluster, the fewer independent games the match is worth.
2. **More games in the same clusters help less and less.** Revisiting the same classrooms teaches nothing about the ones never visited; only new clusters shrink that part of the uncertainty.

### 11.3.2 The mathematics: starts, clusters and the design effect

**Random starts.** The tool `bot-tune tournament --empty --random R` starts every game from the empty board and plays $R$ random complete moves before the bots take over. Each random move is drawn uniformly from $A(s)$, the distinct legal complete moves of the position ([chapter 0](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)), by a pseudo-random generator seeded with the game's seed. Both games of a seed get the same start, with the seats swapped.

**Counting the 2-move starts.** From the empty board the ball stands on the centre point, and all 8 passes from it lead to fresh points, where a pass ends the move: $\lvert A(s_0) \rvert = 8$, each move a single pass. After the first move the ball stands on a point next to the centre with one segment drawn (the one just played). Of its 8 directions, one is that segment, so 7 passes remain; each leads to a point other than the centre and the first point (the centre is reachable only along the drawn segment), so each is again a fresh point and a one-pass move. The second move therefore has 7 choices, and there are

$$
8 \cdot 7 = 56
$$

two-move starts, all equally likely ($1/8 \cdot 1/7 = 1/56$ each).

**Mirror images.** Reflecting the board about its middle column swaps east and west (`NE` ↔ `NW`, `E` ↔ `W`, `SE` ↔ `SW`) and leaves `N` and `S` alone. It maps the 56 starts onto themselves in pairs, except for the starts that are their own mirror image: those whose moves are all `N` or `S`. A second move cannot go back along the first, so only `N N` and `S S` qualify: 2 self-mirror starts. The remaining 54 form 27 mirror pairs, so the number of **clusters** (a start together with its mirror image) is

$$
2 + \frac{56 - 2}{2} = 29.
$$

**How many starts do $n$ seeds reach?** Let there be $N_s$ equally likely starts and $n$ seeds, each drawing a start independently. Let $I_k = 1$ if start $k$ is reached by at least one seed, else 0. A given seed misses start $k$ with probability $1 - 1/N_s$, so all $n$ seeds miss it with probability $(1 - 1/N_s)^n$, and

$$
\mathbb{E}[\text{distinct starts}] = \mathbb{E}\Big[\sum_{k=1}^{N_s} I_k\Big] = \sum_{k=1}^{N_s} P(I_k = 1) = N_s\left(1 - \left(1 - \tfrac{1}{N_s}\right)^n\right),
$$

by linearity of expectation (which needs no independence between the $I_k$). For clusters, a self-mirror cluster holds one start (probability $1/N_s$ per seed), a pair cluster two ($2/N_s$).

**Worked example (`worked.py` example 11.4).** With $`N_s =`$ 56 starts and $n = 200$ seeds:

1. One start is missed by all 200 seeds with probability $(55/56)^{200} =$ 0.0272.
2. Expected distinct starts: $56 \cdot (1 - 0.0272) =$ 54.48.
3. A pair cluster is missed with probability $(54/56)^{200} =$ 0.000694; the 2 self-mirror clusters with probability 0.0272 each. Expected clusters: $2 \cdot 0.9728 + 27 \cdot 0.999306 =$ 28.93.

The confirmation run's 200 seeds reached 54 distinct starts in 29 clusters, as expected. Note what this means: **200 seeds already reach almost every start that two random moves can make.** A thousand seeds would add at most two starts and no cluster.

**The variance of a score over clusters.** Now the central derivation. A match has $n$ games in $n_{\text{cl}}$ clusters; cluster $j$ has $m_j$ games, $\sum_j m_j = n$. Let $`X_i \in \{0, 1\}`$ be the deep side's result in game $i$, with $\mathbb{E}[X_i] = p$ and $\mathrm{Var}(X_i) = \sigma^2 = p(1-p)$ ($\sigma$ here is a standard deviation, not the sigmoid of [chapter 4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss)). The model takes the same $p$ for every game, ignoring for simplicity that the first mover may have an advantage; the colours are swapped within each seed, so that advantage shows up only as a (negative) correlation inside a seed. Model the dependence with one number, the **intra-cluster correlation** $\rho$ (not the row count $\rho(y)$ of [chapter 2](02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)):

```math
\mathrm{Cov}(X_i, X_{i'}) = \begin{cases} \sigma^2 & i = i', \\ \rho\,\sigma^2 & i \ne i' \text{ in the same cluster,} \\ 0 & \text{different clusters.} \end{cases}
```

The score is $\hat p = \frac1n \sum_i X_i$. The variance of a sum is the sum of all the covariances of its terms, $\mathrm{Var}(\sum_i X_i) = \sum_i \sum_{i'} \mathrm{Cov}(X_i, X_{i'})$. Count the terms:

- the $n$ diagonal terms $i = i'$ give $n\sigma^2$;
- in cluster $j$ there are $m_j(m_j - 1)$ ordered pairs $i \ne i'$, each giving $\rho\sigma^2$; over all clusters, $\rho\sigma^2 \sum_j m_j(m_j - 1) = \rho\sigma^2\left(\sum_j m_j^2 - n\right)$;
- pairs from different clusters give 0.

So

```math
\mathrm{Var}(\hat p) = \frac{1}{n^2}\left[n\sigma^2 + \rho\sigma^2\Big(\sum_j m_j^2 - n\Big)\right] = \frac{\sigma^2}{n}\Big[1 + \rho\,(\tilde m - 1)\Big],
\qquad \tilde m = \frac{\sum_j m_j^2}{n}.
```

The number $\tilde m$ is a size-weighted average cluster size: pick a game at random; $\tilde m$ is the expected size of its cluster. For equal clusters of $m$ games, $\tilde m = m$.

The bracket is the **design effect**,

```math
\mathrm{DEFF} = 1 + \rho\,(\tilde m - 1) = \frac{\mathrm{Var}(\hat p)}{\sigma^2 / n},
```

the factor by which clustering multiplies the variance of the independent-games formula of [chapter 3](03-measuring-strength.md#312-the-mathematics-the-binomial-model-and-its-standard-error). The **effective sample size** is the number of independent games with the same variance:

$$
n_{\text{eff}} = \frac{n}{\mathrm{DEFF}}.
$$

Check the extremes. With $\rho = 0$, $\mathrm{DEFF} = 1$ and $n_{\text{eff}} = n$. With $\rho = 1$ (every cluster's games identical), $\mathrm{DEFF} = \tilde m$ and $n_{\text{eff}} = n/\tilde m = n^2 / \sum_j m_j^2$, Kish's number of section 11.2.2. And $\rho$ may be *negative*: the two games of a seed are played with colours swapped, and an opening that favours the first mover makes them go opposite ways ([chapter 3, section 3.4.2](03-measuring-strength.md#342-the-mathematics-pairing-and-its-variance)), so a design effect below 1 is possible when the cluster is a seed.

**More games per cluster.** Keep the $n_{\text{cl}}$ clusters, give each $m$ games, and let $m$ grow. Then $n = n_{\text{cl}} m$ and

```math
\mathrm{Var}(\hat p) = \frac{\sigma^2}{n_{\text{cl}}\, m}\big[1 + \rho(m - 1)\big] = \frac{\sigma^2 (1 - \rho)}{n_{\text{cl}}\, m} + \frac{\rho\,\sigma^2}{n_{\text{cl}}} \;\longrightarrow\; \frac{\rho\,\sigma^2}{n_{\text{cl}}} \quad (m \to \infty).
```

The first part shrinks with more games; the second, the variation *between* clusters, does not. With a fixed set of clusters, the precision of a match has a floor, set by the number of clusters. This is fact 2 of the intuition.

**Estimating the design effect from data.** We do not know $\rho$, but we can estimate $\mathrm{Var}(\hat p)$ directly from the cluster totals. Let $Y_j$ be the deep side's wins in cluster $j$. Clusters are independent, so the variance of the total is the sum of the clusters' variances: $\mathrm{Var}(\hat p) = \frac{1}{n^2}\sum_j \mathrm{Var}(Y_j)$. Each $Y_j$ has mean $`p\, m_j`$, so $`(Y_j - p\, m_j)^2`$ is an unbiased one-cluster estimate of $\mathrm{Var}(Y_j)$, whatever the dependence inside the cluster: no model of $\rho$ is needed. Putting $\hat p$ in place of $p$ makes the squares slightly too small on average, for the same reason a sample variance divides by $n - 1$; the factor $n_{\text{cl}}/(n_{\text{cl}} - 1)$ corrects it. This is the *cluster-robust* variance:

```math
\widehat{\mathrm{Var}}(\hat p) = \frac{n_{\text{cl}}}{n_{\text{cl}} - 1} \cdot \frac{\sum_j \left(Y_j - \hat p\, m_j\right)^2}{n^2}.
```

(With one game per cluster it is $\frac{n}{n-1}\hat p(1 - \hat p)/n$, the binomial formula up to the factor $n/(n-1)$.) Dividing by $\hat p(1-\hat p)/n$ gives an estimated design effect, and $\rho$ follows from $\mathrm{DEFF} = 1 + \rho(\tilde m - 1)$. To turn a standard error of the score into one of the Elo difference, multiply by the slope $`dD/dp = 400/(\ln 10 \; p(1-p))`$ of [chapter 3, section 3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise) (the delta method).

**Worked example (`worked.py` example 11.5).** The confirmation run (section 11.3.3): the deep side won 225/400 = 0.5625 in 29 clusters.

1. Independent games: $\mathrm{SE} = \sqrt{0.5625 \cdot 0.4375 / 400} =$ 0.02480.
2. Clustered, from the 29 cluster totals with the formula above: $\mathrm{SE} =$ 0.03099.
3. Design effect: $(0.03099/0.02480)^2 =$ 1.561. Effective games: $400 / 1.561 =$ 256.2.
4. The cluster sizes give $\tilde m =$ 15.62 games, so $\rho = (1.561 - 1)/(15.62 - 1) =$ 0.0384: games of one cluster are only slightly alike, but the clusters are big.
5. In Elo: the slope at $p = 0.5625$ is $400/(2.302585 \cdot 0.5625 \cdot 0.4375) =$ 705.9, so the 95% half-width is $1.96 \cdot 705.9 \cdot 0.02480 =$ ±34.3 for independent games and $1.96 \cdot 705.9 \cdot 0.03099 =$ ±42.9 clustered. The bootstrap over clusters (section 11.3.3) gave −2 … +86 around +44, a half-width of 44: the formula and the bootstrap agree.
6. The floor: with endlessly many games in the same 29 clusters, $\mathrm{Var} \to \rho\sigma^2/n_{\text{cl}}$, that is a standard error of $\sqrt{0.0384 \cdot 0.5625 \cdot 0.4375 / 29} =$ 0.0181 and a half-width of $1.96 \cdot 705.9 \cdot 0.0181$, about ±25.0. No number of extra games from two-move starts could have made this run's interval narrower than about ±25.

$\rho$ estimated from 29 clusters is itself noisy; read step 6 as an order of magnitude.

> [!TIP]
> **Key idea.** The unit of evidence is the cluster, not the game. Games that share a start are worth $n/\mathrm{DEFF}$ independent games, and with a fixed set of clusters the interval cannot shrink below a floor set by the number of clusters.

### 11.3.3 Case study: the confirmation run

**The question.** The ceiling match showed "that the deep opening wins this one matchup from this one start. It did not show that a deeper search in the first moves wins in general, and a book or extra opening clock is worth building only if it does." Does the gain hold in games that actually differ?

**The method.** The same players, budgets and jitter as the ceiling match, with three changes.

1. **Two random moves.** Every game starts from the empty board with two random complete moves, one per side, drawn from the seed. "Why 2 and not 1. With 1 random move, the first player's random move leaves only 8 starts, and the second player's first move is the bot's from those 8." With two moves, "neither side plays a book-like first move from a fixed position, so both seats vary". The cost is that the empty board's own first move is no longer measured; a book or an **opening clock** (more thinking time for level 5's first moves on the server) would cover that one position anyway.
2. **Fresh seeds 9201–9400**, both seats: 400 games.
3. **The bootstrap over clusters decides.** Each start and its mirror image form one cluster; the rule uses the interval from resampling clusters, and the old interval over seeds is reported beside it.

Here is how a start becomes a cluster label:

Excerpt: `src/PaperSoccer/OpeningMatch.hs@84a9a61:148-169`

```haskell
-- | The cluster of a start for the bootstrap (E50-S01b): its moves, the same
-- for a start and its left-right mirror image (the board and the goals are
-- symmetric about the middle column, so the two are the same opening seen in
-- a mirror). Written as the moves with 'renderMove', the smaller of the two
-- renderings; @-@ for no moves. Exact for R = 2, where every move from the
-- centre is a single pass (no bounce); for longer random starts with bounces
-- 'PaperSoccer.Bot.completeMoves' may pick a path that is not the mirror of
-- the mirrored start's, so a mirror pair can land in two clusters (the
-- interval is then only less conservative).
startCluster :: [Move] -> String
startCluster ms = min (render ms) (render (map (map mirror) ms))
  where
    render [] = "-"
    render xs = intercalate " " (map (renderMove . Just) xs)
    mirror d = case d of
      NE -> NW
      NW -> NE
      E -> W
      W -> E
      SE -> SW
      SW -> SE
      _ -> d
```

1. Lines 1–9, the comment: a start and its mirror image get the same label, exactly for two random moves. With bounces (three moves or more) a mirror pair can occasionally get two labels, which splits a cluster and makes the interval slightly too narrow ("less conservative").
2. Line 10: `startCluster` takes the start's moves (a `Move` is a list of passes, so the start is a list of lists) and returns its label, a string.
3. Line 11: render the moves as text, render their mirror image, and keep whichever string comes first in alphabetical order (`min` on strings). A start and its mirror both give the same smaller string. `map (map mirror) ms` mirrors every pass of every move.
4. Lines 13–14: `render` writes no moves as `-`, and otherwise each move with `renderMove` (passes joined by `-`, as in `NW-E`), the moves separated by spaces. `renderMove . Just` composes two functions: wrap the move in `Just`, then render it ([Appendix B, section B.5](appendix-b-reading-haskell.md#b5-applying-functions-operators-and-precedence)).
5. Lines 15–22: `mirror` swaps east and west in each direction and leaves `N` and `S` (the `_` case) unchanged.

For example, seed 9201's two random moves were `SW W` and seed 9202's were `W W`; their labels are `SE E` and `E E` (the mirror image sorts first). The command `bot-tune starts` writes this table for a range of seeds without playing any game, so the number of clusters was known before the rule was written.

The bootstrap over clusters is chapter 3's bootstrap ([section 3.5.2](03-measuring-strength.md#352-the-mathematics-the-percentile-bootstrap)) with clusters as the units:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:156-180`

```haskell
-- | 'bootstrapElo' over clusters of seeds (E50-S01b): each resample draws as
-- many clusters as there are, with replacement, and counts all games of a
-- drawn cluster's seeds together. For games that are not independent between
-- seeds (seeds sharing a start). With one cluster per seed it is
-- 'bootstrapElo', draw for draw.
bootstrapClustered :: Int -> String -> [[Int]] -> Analysis -> [[Double]]
bootstrapClustered boot anchor clusters an = map sort (transposeN k (go (max 0 boot) (pyRandom 1)))
  where
    bots = anBots an
    k = length bots
    idx = Map.fromList (zip bots [0 ..])
    nUnits = length clusters
    perUnit = listArray (0, nUnits - 1) [let ms = map (\s -> winsOf idx k (Map.findWithDefault [] s (anBySeed an))) c in (addAll (map fst ms), addAll (map snd ms)) | c <- clusters] :: Array Int (Wins, UArray (Int, Int) Int)
    go 0 _ = []
    go b g =
      let (picks, g') = draws nUnits g
          mats = [perUnit ! i | i <- picks]
          w = addAll (map fst mats)
          n = addAll (map snd mats)
       in eloFrom bots anchor (btStrengths k w n) : go (b - 1 :: Int) g'
    draws 0 g = ([], g)
    draws m g = let (i, g') = pyRandBelow nUnits g; (is, g'') = draws (m - 1 :: Int) g' in (i : is, g'')
    addAll :: (Num e, IArray UArray e) => [UArray (Int, Int) e] -> UArray (Int, Int) e
    addAll ms = listArray ((0, 0), (k - 1, k - 1)) (foldr (zipWith (+) . elems) (replicate (k * k) 0) ms)
    transposeN m xss = [map (!! i) xss | i <- [0 .. m - 1]]
```

1. Lines 1–5, the comment: each resample draws as many clusters as there are, with replacement, and counts every game of a drawn cluster. With one cluster per seed it is the seed bootstrap of [chapter 3](03-measuring-strength.md#352-the-mathematics-the-percentile-bootstrap), "draw for draw".
2. Lines 6–7: the inputs are the number of resamples `boot`, the anchor, the clusters as lists of seeds (`[[Int]]`) and the games; the output is, per bot, its sorted resampled ratings. The random generator `pyRandom 1` copies Python's generator with seed 1, so a Python script can reproduce the draws ([chapter 3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5)); `transposeN` (line 25) regroups "per resample, a rating per bot" into "per bot, a list of resamples".
3. Lines 9–13: the bots, their number `k`, a dictionary from name to index, the number of clusters `nUnits`, and the key step: for each cluster `c`, its **win table** and **games table**, summed over its seeds (`winsOf` per seed, `addAll` to add them), stored in an array indexed by the cluster's number (`listArray`, [Appendix B, section B.7](appendix-b-reading-haskell.md#b7-lists-comprehensions-and-the-standard-functions)). From here on a cluster is one unit.
4. Lines 14–22, one resample: `draws nUnits g` picks `nUnits` cluster numbers, each uniform below `nUnits` (`pyRandBelow`), passing the generator's state from draw to draw; their tables are added (a cluster drawn twice counts twice); [chapter 3's Bradley–Terry fit](03-measuring-strength.md#332-the-mathematics-the-likelihood-and-its-maximum) (`btStrengths`) and conversion to Elo (`eloFrom`) give one rating per bot; then the next resample.
5. Lines 23–24: `addAll` adds tables entry by entry: `elems` lists a table's entries, `zipWith (+)` adds two lists, and `foldr` does that for each table in turn, starting from zeros. Its type says it works for tables of any number type `e` (wins are halves, `Double`; game counts are `Int`).

**The rule**, committed before any game, with two new **validity checks** that test whether the games now differ:

- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the games (20 of 400).

If either failed, no verdict. With valid games, $\hat D$ the measured Elo and $(\theta_-, \theta_+)$ the clustered interval:

1. **The opening route goes ahead** if $`\theta_- > 0`$.
2. **No book and no opening clock** if $\theta_- \le 0$ and $`\hat D < +35`$.
3. **Not settled** if $\theta_- \le 0$ and $\hat D \ge +35$: the gain may be real but smaller than the run resolves. Here the rule did something unusual: it named its own follow-up in advance. "More games from the same 2-move starts would not help much: 200 seeds already reach 54 of the 56 starts, and the clustered interval is limited by the 29 clusters, not by games per cluster." The follow-up would be 400 more games with **three** random moves, pooled with these under the same rule.
4. If $`\theta_+ < 0`$, rule 2, and the note says so.

Rule 3 is section 11.3.2's floor turned into a plan: since the clusters, not the games, limit the interval, the follow-up must bring new clusters.

**The result.** Both validity checks held: 29 clusters, and the largest class 15 games (3.8%).

| player | Elo against plain level 5 | 95% interval, clusters (rule) | 95% interval, seeds | score |
|---|---|---|---|---|
| the deep opening | **+44** | **−2 … +86** | +5 … +79 | 225/400 (56%) |
| plain level 5 | 0 | — | — | 175/400 (44%) |

"Verdict by the committed rule: rule 3, not settled." $\theta_- = -2 \le 0$ and $\hat D = +44 \ge +35$.

The games now differed, by every count the note had defined in advance:

| | the ceiling match (empty board) | the confirmation run (2 random moves) |
|---|---|---|
| starts / clusters | 1 / 1 | 54 / 29 |
| the plain side's positions before move 20 (120 games), distinct | 40 of 1 200 | **811 of 1 199** |
| (seat, winner, length) classes in 400 games | 38 (largest 123 games, 31%) | **94** (largest 15, 3.8%) |

And on those 811 distinct positions, the 1 000 000-node search chose a different move from the 250 000-node one on **47.5%** of them, "with no trend in k". Once games differ, the deeper search disagrees on about every second opening move.

**What it means.** Three readings, none of which changed the verdict.

- **The seed interval was too optimistic.** Over seeds the interval was +5 … +79, which excludes zero; over clusters, −2 … +86, which does not. The design effect is 1.56 with clusters as the unit against 1.14 with seeds (worked example 11.6): many seeds share few clusters.
- **The gain had shrunk.** +44 against the ceiling match's +63. Part of the +63 may have come from the few lines of the empty board, or from the empty board's first move, which random starts no longer measure; the follow-up of section 11.4.3 favours the first reading.
- **A clock looked better than a book.** If the deep search disagrees on half of all positions, a book would have to store them position by position, while "a clock searches deeper in whatever position arises".

The note also reported a sensitivity check, not committed in advance: with each of the 54 starts as its own cluster (no mirroring), the interval was −16 … +104. The choice of cluster is a modelling decision, and it moves the interval; that is why the rule fixed it beforehand.

**The later runs side by side (`worked.py` example 11.6).** The design effect with seeds, and with start clusters, as the unit, and the clustered 95% half-width in Elo from section 11.3.2, for this run and the runs of sections 11.4.3 and 11.5.3:

| run | Elo | design effect, seeds | design effect, clusters | half-width, clusters |
|---|---|---|---|---|
| confirmation (2 moves, 29 clusters) | +43.7 | 1.14 | 1.56 | ±42.9 |
| follow-up alone (3 moves, 127 clusters) | -8.7 | 1.01 | 1.05 | ±35.0 |
| pooled (156 clusters) | +17.4 | 1.08 | 1.29 | ±27.4 |
| last run (3 moves, 131 clusters) | +29.6 | 0.97 | 1.06 | ±35.2 |

With three random moves the clusters are small and the design effect almost vanishes (1.05, 1.06). With seeds as the unit, the last run's is *below* 1 (0.97): the two games of a seed, colours swapped, are slightly negatively correlated, as [chapter 3](03-measuring-strength.md#342-the-mathematics-pairing-and-its-variance) predicted for paired openings.

> [!NOTE]
> **Run it yourself.** Build `bot-tune` ([Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) describes the set-up; in short, with GHC 9.10 and `cabal` installed, `cabal build exe:bot-tune` in the repository root). Then, from the repository root:
>
> ```bash
> R=.ai/specs/research/2026-12-16-opening-confirmation
> cabal run -v0 bot-tune -- elo --anchor search-learned-mlp:250000 --boot 1000 \
>     --clusters $`R/starts.csv`$R/oc.csv
> ```
>
> In under a second it prints both intervals; among its lines:
>
> ```text
> | 1 | `search-learned-mlp:250000+open:10:1000000` | +44 | +5 … +79 | 225/400 (56%) |
> ## Elo, 95% bootstrap over clusters of seeds (29 clusters, largest 13 seeds, 1000 resamples)
> | `search-learned-mlp:250000+open:10:1000000` | +44 | -2 … +86 |
> ```
>
> And `cabal run -v0 bot-tune -- starts /tmp/starts.csv --random 2 --first 9201 --seeds 200` counts the starts without playing a game: "54 distinct starts, 29 clusters (a start and its mirror image), largest cluster 13 seeds".

## 11.4 Statistical power

### 11.4.1 Intuition: the metal detector

A weak metal detector finds a car key every time, a ring half the time and a pin almost never. Its silence rules out a key, and says little about rings and nothing about pins.

A match is a detector for strength. Its **power** is the probability that it reports a gain (by its rule, here: the interval's lower end above 0) when a gain of a given size is really there. Power depends on the size of the gain, the number of games and how independent they are. A 400-game match finds a +100 Elo gain almost surely and a +20 gain rarely, so its "no gain shown" says little about small gains.

Power is computed **before** the experiment, for gains that would matter: can this match answer my question? Computed afterwards *at the observed gain*, it adds nothing to the interval. Computed after a run for gains that matter, or that the data call plausible, it is planning, for the next run or for the decision to stop, as in sections 11.4.3 and 11.5.3.

### 11.4.2 The mathematics: power, detectable effects and sample size

**The setting.** Let $\Delta$ be the true Elo gain and $\hat D$ the measured one. By the central limit theorem and the delta method ([chapter 3, section 3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise)), $\hat D$ is approximately normal with mean $\Delta$ and standard deviation $\mathrm{SE}$. Write $\Phi$ for the distribution function of a standard normal variable $Z$, $\Phi(x) = P(Z \le x)$; its values come from a table or from Python's `statistics.NormalDist().cdf(x)`; recall $\Phi(1.96) = 0.975$ and $\Phi(0.8416) = 0.80$, and $\Phi(-x) = 1 - \Phi(x)$ by symmetry.

The rule "the 95% interval's lower end is above 0" means $`\hat D - 1.96\,\mathrm{SE} > 0`$. Its **power** at a true gain $\Delta$ is

```math
\mathrm{pow}(\Delta) = P\big(\hat D > 1.96\,\mathrm{SE}\big) = P\Big(Z > 1.96 - \frac{\Delta}{\mathrm{SE}}\Big) = \Phi\Big(\frac{\Delta}{\mathrm{SE}} - 1.96\Big),
```

where the middle step standardises: $(\hat D - \Delta)/\mathrm{SE} = Z$, so $`\hat D > 1.96\,\mathrm{SE}`$ exactly when $`Z > 1.96 - \Delta/\mathrm{SE}`$. At $\Delta = 0$ the power is $\Phi(-1.96) = 0.025$, the false-positive rate of [chapter 3, section 3.7.2](03-measuring-strength.md#372-the-mathematics-error-rates-and-multiple-comparisons). The power reaches one half when $`\Delta = 1.96\,\mathrm{SE}`$, the half-width of the interval: a gain as large as the match's resolution is found only half the time.

**The standard error of a match.** At an even score the slope of Elo against score is $694.9$ Elo per unit ([chapter 3](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise)), and one game's result has standard deviation $0.5$, so one game carries an Elo standard deviation of $\sigma_1 = 694.9 \cdot 0.5 = 347.4$, and $n$ independent games give $\mathrm{SE} = \sigma_1/\sqrt{n}$. With clusters, multiply by $\sqrt{\mathrm{DEFF}}$ (section 11.3.2). (347.4 is the value at an even score. At a true score $p$ one game's Elo standard deviation is $`400/(\ln 10\,\sqrt{p(1-p)})`$, which grows slowly away from one half: 353 at $p = 0.59$, that is at +63 Elo, where it lowers the power of 400 games from 0.952 to 0.946. The figures below use 347.4; for lopsided matches, use $p$.)

**The minimum detectable effect.** The gain that a match finds with probability 0.80 solves $\Phi(\Delta/\mathrm{SE} - 1.96) = 0.80$, that is $\Delta/\mathrm{SE} - 1.96 = 0.8416$:

```math
\Delta_{80} = (1.96 + 0.8416)\,\mathrm{SE}.
```

**The games a question needs.** Setting $\mathrm{SE} = \sigma_1 / \sqrt{n}$ and solving $`\Delta = (1.96 + 0.8416)\,\sigma_1/\sqrt{n}`$ for $n$:

```math
n_{80}(\Delta) = \left(\frac{(1.96 + 0.8416)\,\sigma_1}{\Delta}\right)^2 .
```

Halving the gain to be found quadruples the games, the $\sqrt n$ law of [chapter 3](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise) once more.

**Worked example (`worked.py` example 11.7): the power of a 400-game match.**

1. $\mathrm{SE} = 347.4 / \sqrt{400} =$ 17.37 Elo.
2. **For a true gain of +20:** $20 / 17.37 = 1.151$; $1.151 - 1.96 = -0.809$; $\Phi(-0.809) =$ 0.209. A 400-game match finds a real +20 gain about one time in five.
3. For +30: $\Phi(30/17.37 - 1.96) =$ 0.408. For +44: 0.717. For +63: 0.952.
4. With the confirmation run's design effect of 1.561, the standard error grows by $\sqrt{1.561}$, and the power for +44 falls from 0.717 to 0.527: a coin toss.
5. The minimum detectable effect at 80% power: $(1.96 + 0.8416) \cdot 17.37 =$ 48.7 Elo for independent games, and 60.8 with the design effect of 1.561.
6. The games needed for 80% power: for +20, $\big(2.8016 \cdot 347.44 / 20\big)^2 =$ 2369 games (with $\sigma_1$ unrounded, 347.44); for +30, 1053 games.

Figure 11.1 draws the power against the true gain for 400, 800 and 1 600 independent games.

![Power of the rule "lower end above 0" against the true Elo gain, for 400, 800 and 1600 games](figures/11-power.svg)

*Figure 11.1.* The power $\Phi(\Delta/\mathrm{SE} - 1.96)$ of a match whose rule asks for the 95% interval's lower end above 0, against the true gain $\Delta$, with $\mathrm{SE} = 347.4/\sqrt{n}$ for $n$ = 400, 800 and 1 600 independent games. The dashed line marks +20 Elo. Made with `python3 docs/book/tools/examples/ch11.py figures`.

> [!WARNING]
> **Pitfall: reading "not significant" as "no effect".** A match with power 0.2 for the gain you care about will usually report "not shown" even when the gain is there. Before the match, compute its power for the smallest gain that would change your decision; if it is low, play more games (or clusters), or state in the rule that a null result reads "not proven".

### 11.4.3 Case study: the follow-up with three random moves

**The question.** The confirmation run stopped at rule 3, "not settled", and its rule named the follow-up: does the gain hold when the evidence comes from many more clusters?

**The method.** As committed in the confirmation run's rule 3, on fresh seeds 9601–9800: 400 new games with three random moves, the same players. Before any game, `bot-tune starts` counted the new starts: **163 distinct starts in 127 clusters**, the largest cluster 4 seeds. The new games and the confirmation run's 400 were analysed together, **800 games in 156 clusters**, the 2-move and 3-move clusters kept apart.

The new rule kept rules 1, 2 and 4 and the validity checks (now on 800 games: the largest class at most 40). It replaced rule 3: if the result were again not settled, "no further run at this point (250k against 1M for 10 moves) is recommended", because "with 156 clusters the interval is limited by the games per cluster, not by the openings, so it would take more than 800 more games of this kind to resolve". No affordable number of games would resolve a small gain. The rule had become a statement about power.

The note also listed what pooling does: it "mixes two populations of openings", and a 3-move start puts the deep side's ten deep moves one move later in the game.

**The result.** Valid: 156 clusters; the largest class 20 games (2.5%).

| games | Elo of the deep opening | 95% interval, clusters | 95% interval, seeds | score |
|---|---|---|---|---|
| **pooled 800 (rule)** | **+17** | **−10 … +44** (156 clusters) | −8 … +43 | 420/800 (52.5%) |
| new 400 (3 moves) | −9 | −42 … +28 (127 clusters) | −44 … +23 | 195/400 (49%) |
| the confirmation run's 400 (2 moves) | +44 | −2 … +86 (29 clusters) | +5 … +79 | 225/400 (56%) |

"Verdict by the committed rule: rule 2, no book and no opening clock." $\theta_- = -10 \le 0$ and $`\hat D = +17 < +35`$.

"The two halves disagree in sign": +44 on the 29 clusters of two-move starts, −9 on the 127 clusters of three-move starts. Their intervals overlap. "With 4× as many clusters, the 3-move half is the more reliable of the two, and it shows no gain."

**What it means.** Read with this section's tools:

- **Power, for planning.** For a true gain of the size the pooled estimate suggests, at the pooled design (800 games, design effect 1.29 from worked example 11.6), the standard error is $347.4 \cdot \sqrt{1.29/800} =$ 13.95 Elo, and a true gain of +17 would be found with power $\Phi(17/13.95 - 1.96) =$ 0.229 (`worked.py` example 11.7). The pooled run could exclude a gain of +44 or more (its upper end), not a small one.
- **What the halves say.** Perhaps the deep opening helps most in the very first moves, which a three-move start pushes one move later; perhaps the +44 was partly luck on 29 clusters. These data cannot tell the two apart, and the note did not try.
- **The ceiling, revisited.** By the follow-up, the best case of the book idea at 4× the budget measured about +17 Elo, with an interval reaching zero. The ceiling had come down from +63 to that once the evidence was counted by clusters.

One condition of all three runs remains: they played at 250 000 nodes per move, about half the server's level 5. Section 11.5.3 measures at the server's budget.

> [!NOTE]
> **How this was produced.** Each run was one job on the household laptop, three cores, on 2026-12-16: the confirmation run 5.9 hours (match 4.0, diagnostic 1.9), the follow-up 1.6 hours. No rented machine. A review amended the confirmation run's rule 3 (the design of its follow-up) while its match ran, before any Elo or class count was computed (exercise 12.5 of [chapter 12](12-research-method.md#122-pre-registration-committing-the-rule-before-the-results) audits it). The follow-up's rule had named seeds 9401–9600, which the release match of [chapter 3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) used first, hence 9601–9800. The game and start files are committed; the pooled start file is not (it is the confirmation run's `starts.csv` followed by the follow-up's `starts3.csv` without its header line).

## 11.5 The verdict "not proven"

### 11.5.1 Intuition: the Scottish verdict

Scottish courts have had three verdicts: guilty, not guilty, and **not proven**. "Not proven" says the prosecution did not make its case; it does not say the accused is innocent. *Absence of evidence is not evidence of absence.* An interval that includes zero says that the data are consistent with no effect; it also says, just as loudly, that they are consistent with every other value inside it.

There is a way to show that an effect is *small*, and it is not "the interval includes zero". It is to fix in advance a margin of indifference, a size below which you would not care (say ±10 Elo for a feature nobody will notice), and to show that the **whole interval lies inside the margin**. That is evidence of absence of an important effect. When the interval is wider than the margin, neither "there is a gain" nor "there is no important gain" has been shown: the verdict is "not proven".

### 11.5.2 The mathematics: four outcomes and an equivalence margin

Let $[\theta_-, \theta_+]$ be a 95% interval for a true gain $\Delta$, and let $`\delta_{\text{eq}} > 0`$ be a margin fixed before the data: gains with $`\lvert \Delta \rvert < \delta_{\text{eq}}`$ do not matter for the decision. There are four outcomes:

| the interval | the verdict |
|---|---|
| $`\theta_- > 0`$ | a gain is shown (of at least about $\theta_-$) |
| $`\theta_+ < 0`$ | a loss is shown |
| $`-\delta_{\text{eq}} < \theta_-`$ and $`\theta_+ < \delta_{\text{eq}}`$ | **equivalence**: no gain or loss as large as the margin |
| otherwise ($\theta_- \le 0 \le \theta_+$, and the interval leaves the margin) | **not proven** |

(The first and third can hold together, for a gain that is real but smaller than the margin.) The formal version of the equivalence row is the *two one-sided tests* procedure, which uses a 90% interval to keep a 5% error rate; for this book the idea is what matters: equivalence must be *shown*, by an interval narrow enough to fit inside the margin.

Equivalence has a price. If the true gain is 0 and the match's half-width is $h$, the interval is roughly $[-h, h]$, and it fits inside the margin only if $`h < \delta_{\text{eq}}`$. A 400-game match at an even score has $h \approx 34$ Elo ([chapter 3, section 3.6.2](03-measuring-strength.md#362-the-mathematics-from-score-noise-to-elo-noise)), so it cannot show equivalence within any margin smaller than about ±34 Elo, however the games come out. Chapter 3 met an interval that could: the networks' final tournament, 16 740 games, found two variants of the network level by node count, with a difference of −2 (−21 to +15) ([section 3.6.3](03-measuring-strength.md#363-case-study-what-the-release-match-could-and-could-not-show)). Had a margin of ±25 been fixed before that tournament, its interval would lie inside it and "no difference of 25 Elo or more" would have been shown; the margin must come first, or it can be fitted to any interval.

**Testing again and again.** "Not proven" invites another run, and another. Each run with its own 95% rule has a one-sided false-positive rate of 2.5% at $\Delta = 0$. If the truth is zero and the runs are independent, the chance that at least one of three passes is

$$
1 - (1 - 0.025)^3 = 1 - 0.975^3,
$$

which is 0.0731 (`worked.py` example 11.8), three times the rate of one run. Without independence a bound still holds, since the probability of a union is at most the sum of the probabilities: the rate is at most $3 \cdot 0.025 = 0.075$, and at least 0.025. The project's tests were not independent (the pooled test reused every game of the confirmation run), and tests that share games tend to pass or fail together, which pulls the rate towards 0.025. Running until a test passes is the multiple-comparisons problem of [chapter 3, section 3.7.2](03-measuring-strength.md#372-the-mathematics-error-rates-and-multiple-comparisons) spread out in time. The defence is the one the project used: say in each rule how many tests the idea has had, and what a pass would and would not license.

> [!TIP]
> **Key idea.** "The interval includes zero" means "not proven", not "no effect". To claim "no important effect", fix a margin first and show the whole interval inside it; that usually needs many more games than showing a gain.

### 11.5.3 Case study: four seconds at the server's budget

**The question.** The form of the idea that needs no book is an **opening clock**: level 5 gets more time for its first moves. On the server level 5 thinks for one second per move. Does a level 5 with four seconds for each of its first 10 moves beat the ordinary one, at the budget the server actually has?

**First, the budget.** What node budget is "one second on the server"? Two natural ways of counting give answers a factor of two apart, and the difference is a lesson in comparing like with like.

- *From the rate.* The faster level 5 of [chapter 10](10-speed-is-strength.md#1063-case-study-the-release-of-the-faster-level-5) searches about 519 000 nodes per second on the server's machine, which suggests about 500 000 nodes per one-second move.
- *From the games.* A timed match recorded a median of 180 139 and a mean of 234 308 nodes per move, which, set beside a budget of 250 000, suggests about 250 000.

The two counts measure different things. The match's counts are the nodes of the **iteration that was played**; on the clock the search also spends nodes on a next iteration that it abandons when time runs out ([chapter 1, section 1.7.2](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate)), and a node budget counts those too. To compare like with like, measure the played iteration under a node budget as well. On the 300 positions of the speed benchmark, a budget of 250 000 plays iterations of only 110 229 nodes (median), and a budget of 500 000 plays a median of 202 921 and a mean of 234 376, at a mean depth of 4.43, against the clock's 180 139, 234 308 and 4.29. "By the like-for-like measure, a 500k budget is close to, and slightly richer than, level 5 on the server's 1 s clock."

So the server's level 5 searches about 500 000 nodes per move. The earlier runs' plain side was therefore about half the server's level 5, and their 1 000 000 nodes about two seconds' worth. Their verdicts stand, because they measured exactly what they said; what changes is how far they speak for the server.

**The method.** The deep opening at 2 000 000 nodes for its first 10 own moves, then 500 000 (`search-learned-mlp:500000+open:10:2000000`), against plain level 5 at 500 000. The ratio of 4 is the clock ratio of four seconds to one, whatever the node rate. Three random moves, fresh seeds 10001–10200, both seats: 400 games; known before any game, 154 starts in 131 clusters.

**The rule**, committed before any game, analysed alone (not pooled with runs "which measured another budget"): validity as before; **rule 1**, the release route goes ahead, if $`\theta_- > 0`$, and even then it "releases nothing by itself: it only starts a timed match with its own committed release rule"; **rule 2**, no opening clock, if $\theta_- \le 0$: "The opening program stops at 'not proven'." The rule also counted its tests: this was the third test of the opening idea in games that differ, each with its own 95% rule.

**The result.** Valid: 131 clusters; the largest class 14 games (3.5%).

| player | Elo against plain level 5 | 95% interval, clusters (rule) | 95% interval, seeds | score |
|---|---|---|---|---|
| the deep opening, 4 s worth | **+30** | **−5 … +66** | −2 … +65 | 217/400 (54%) |
| plain level 5 | 0 | — | — | 183/400 (46%) |

"Verdict by the committed rule: rule 2, no opening clock." $\theta_- = -5 \le 0$; and $`\theta_+ = +66 > 0`$, so the deep opening does not measurably lose either. "The opening program stops at **'not proven'**."

Figure 11.2 puts the whole programme on one axis.

![The five intervals of the opening programme on one Elo axis](figures/11-intervals.svg)

*Figure 11.2.* The deep opening's Elo against plain level 5 in each run, with its 95% interval: the ceiling match (bootstrap over seeds; its games were few distinct lines), the confirmation run, the follow-up's new games alone, the confirmation run and the follow-up pooled (the follow-up's rule), and the last run at the server's budget (all four over clusters). The dashed line is 0; the dotted line is +35, the threshold of the confirmation run's rules 2 and 3. Made with `python3 docs/book/tools/examples/ch11.py figures`.

**What it means.** The note read its result in four steps, which are this chapter in miniature.

1. **What is consistent with the data.** The confirmation run gave +44 and this run +30, the follow-up's three-move games alone −9, and the pooled earlier runs +17: "A real gain of about +20 to +30 Elo is plausible."
2. **Why the match could not see it.** 400 games cannot resolve a gain this small, as the note's known limits said in advance: "it would take about 1 600 games in all at this point to separate +30 from 0." Worked example 11.8 checks the claim. The interval −5 … +66 has half-width 35.5, so $\mathrm{SE} = 71/(2 \cdot 1.96) =$ 18.11; the power of the 400 games for a true +30 (a gain the data call plausible) was $\Phi(30/18.11 - 1.96) =$ 0.381. Four times the games halve the standard error to 9.06, and the power for +30 becomes $\Phi(30/9.06 - 1.96) =$ 0.912.
3. **What it would cost.** About 1 200 more games at this point, about 11 hours on the same laptop, or a timed match on the server itself.
4. **Whether it is worth it.** The note did not recommend it, because a perfect opening would recover at most about a third of the gap level 5's lost games show by move 40 (worked example 11.1). The ceiling of section 11.1, the first thing the programme measured, is the reason to stop.

The recommendation: no book, no change to the server's clock, and the question treated as answered at the resolution the project could afford.

**What "not proven" did and did not say.** It did not say that more opening search is useless: +20 to +30 is plausible. Nor was it equivalence: no interval came near fitting inside a margin of ±20. It said that no gain had been shown at the resolution the project could afford. The decision to stop was economic, made with the statistics in view: the remaining question was small, expensive and capped by the ceiling.

> [!WARNING]
> **Pitfall: moving the goalposts after a near miss.** "Nearly significant" and "trending positive" are new rules written after seeing the data. The project's notes avoided them: they reported the estimates, the plausible range and the cost of resolving it, and left the decision about more games to the owner, without changing the verdict.

> [!NOTE]
> **How this was produced.** The run answered the owner's request to "try the remaining idea with 4s per move", after the owner had accepted an opening clock, rather than a book, as a product choice. One job on the household laptop, three cores, 2026-12-16, 4.1 hours: the match about 3.5 hours, the node calibration 16 minutes and the move-agreement diagnostic 20 minutes. No rented machine. The match file, the start file and the calibration's per-position results are committed in `.ai/specs/research/2026-12-16-opening-clock4/`.

## Key takeaways

- Measure an idea's ceiling first. The opening book's ceiling was a deep search played live, because a book only stores what that search would play.
- Bound what an idea can touch: a perfect ten-move opening could recover at most about a third (0.309) of the gap level 5's lost games show by move 40.
- Deterministic bots from one start play few distinct games. Count the distinct starts, the distinct positions and the (seat, winner, length) classes before trusting an interval; the ceiling match's 400 games were about 8 effective games by Kish's count.
- A seed is only as random as its generator: the four seeded passes have 60 values in all.
- Games that share a start form a cluster. Clustering multiplies the variance by the design effect $1 + \rho(\tilde m - 1)$, and with a fixed set of clusters the precision has a floor: add clusters, not games.
- Resample clusters in the bootstrap, and fix the definition of a cluster before seeing the results.
- Power is $\Phi(\Delta/\mathrm{SE} - 1.96)$. A 400-game match finds a true +20 only about one time in five; it needs about 2 369 games for 80% power.
- "Not proven" is not "no effect". Showing no important effect needs an interval inside a margin fixed in advance, and many games.
- The opening programme measured +63, then +44, +17 pooled and +30 at the server's budget; no interval over clusters excluded zero, and the ceiling made further games not worth their cost.

## Exercises

### Check yourself

**Exercise 11.1.** The confirmation run's interval over its 29 mirror clusters was −2 … +86. With each of the 54 starts as its own cluster, the note's sensitivity check gave −16 … +104, *wider*, although fewer, larger clusters are supposed to be the cautious choice. Using the cluster-robust variance of section 11.3.2, explain how splitting a cluster can widen the interval, what that says about the mirror pairs here, and why the rule was still right to fix the mirror clusters in advance.

<details><summary>Answer</summary>

The estimate sums $`(Y_j - \hat p\, m_j)^2`$ over clusters. If a start and its mirror have residuals $e_a$ and $e_b$, merging them replaces $e_a^2 + e_b^2$ by $(e_a + e_b)^2$, a change of $2e_ae_b$. So splitting a pair *widens* the interval when the residuals have opposite signs: one start went better for the deep side than average, its mirror worse. Here that happened more often than not: 15 of the 25 pairs with both starts played, and the sum of squares falls from 275.0 over 54 starts to 148.4 over 29 clusters (formula half-widths ±57.9 against ±42.9). With 25 pairs that may well be noise. The rule was right because its reason was fixed before the data: mirror games should be alike, which widens the interval *in expectation*. Picking the clustering after seeing both intervals would be a decision made after the data ([section 3.7](03-measuring-strength.md#37-decision-rules-committed-before-the-results)). Merging is cautious on average, not in every sample.

</details>

### Pen and paper

**Exercise 11.2.** The confirmation run (worked example 11.5) had 400 games in 29 clusters, a score of 0.5625, $\tilde m = 15.62$ and an estimated $\rho = 0.0384$. (a) Compute the clustered 95% half-width in Elo (slope 705.9) for the run as played, for 800 games in the same 29 clusters ($\tilde m$ doubles), and for 800 games in 58 clusters of the same average size. Which design does the floor of section 11.3.2 favour, and why could the third not use two random moves? (b) With seeds rather than clusters as the unit, the last run's design effect was 0.97 (worked example 11.6). What $\rho$ does that imply for a seed's two games, what is the effective number of games, and why can it be below 1 here?

**Exercise 11.3.** The owner will add an opening clock only if it gains at least +20 Elo, and asks you to plan a run that settles it. Use $\sigma_1 = 347.4$ Elo per game. (a) With two random moves the clusters are fixed at 29. Using the floor of worked example 11.5 (a standard error of about 0.0181 in score, however many games are played), what is the highest power any two-move design can have for a true +20? (b) With three random moves the design effect is about 1.06 (worked example 11.6). How many games give 80% power for +20, and how long would they take at the last run's 3.5 hours per 400 games? (c) Suppose the true gain is 0 and the owner would rather show "no gain of 20 or more" (equivalence with $\delta_{\text{eq}} = 20$, section 11.5.2). How many three-move games does a 95% interval centred on 0 need to fit inside ±20? Why is that the *least* the run needs? (d) In two sentences, recommend a design, or not running it.

**Exercise 11.4.** The four seeded opening passes of section 11.2.2, with the step $`\mathit{sd} \mapsto 31\,\mathit{sd} + 7`$, take only 60 values. (a) Suppose the step were $`\mathit{sd} \mapsto 28\,\mathit{sd} + 7`$. How many openings could the moduli 8, 7, 7, 7 then produce, and why? State the general lesson about a multiplier and a modulus. (b) If a good generator made all four-pass openings (about $8 \cdot 7 \cdot 7 \cdot 7$) equally likely, how many distinct openings would the release match's 200 seeds be expected to reach (section 11.3.2), against the 60 they had? (c) If all seeds of an opening had played identical games, what would Kish's effective number of seeds be? Why is the truth above that?

**Exercise 11.5.** *A ceiling that is not a ceiling.* Worked example 11.1 bounded an opening book with the gap decomposition: the gap was 0.093 after 10 complete moves and 0.301 after 40, against a baseline of 0.335. (a) An *endgame* table would play perfectly from move 40 on. By the same decomposition, read naively, it could recover at most the part of the final gap that builds up after move 40. Compute that share, taking the final gap as 0.335 (a lost game ends at win rate 0). (b) Check this "ceiling" against the three properties of section 11.1.1. The 0.034 after move 40 was measured with level 5 itself playing on. Does the bound only flatter the endgame idea, or could a perfect endgame player beat it? (c) Design a cheap experiment for the endgame's real ceiling. What plays "the deep search played live", and what is held fixed?

### With the code

**Exercise 11.6.** Before running anything, predict from section 11.3.2 how many distinct starts 200 seeds reach with one random move (8 starts) and with two (56). Then build `bot-tune` ([Appendix E](appendix-e-running-the-code.md#e6-building-the-engine); the build does not count towards the ten minutes) and count the starts of 1, 2, 3 and 4 random moves on 200 seeds, and of 2 and 3 random moves on 10 000 seeds:

```bash
for r in 1 2 3 4; do
  cabal run -v0 bot-tune -- starts /tmp/s$r.csv --random $r --first 9201 --seeds 200 | head -1
done
cabal run -v0 bot-tune -- starts /tmp/s.csv --random 2 --first 1 --seeds 10000 | head -1
cabal run -v0 bot-tune -- starts /tmp/s.csv --random 3 --first 1 --seeds 10000 | head -1
```

(a) Check your one- and two-move predictions. (b) Take the 10 000-seed count of three-move starts as $N_s$, predict the 200-seed count, and compare it with the tool's and with the last run's 154 on seeds 10001–10200 (section 11.5.3). Are the starts not equally likely, or is it noise? (Hint: equally likely starts give the *largest* expected count.) (c) The last command leaves the 10 000 three-move starts in `/tmp/s.csv` (columns `seed,moves,cluster`). In a few lines of Python, count the distinct starts in each block of 200 consecutive seeds; report the mean, standard deviation and range. Does that settle (b)? (d) When do a match's clusters stop growing with three or four moves?

**Exercise 11.7.** Write a short Python script (standard library only) that reads a match file (one row per game; columns include `seed`, `first`, `winner` and `moves`) and its start file and prints the deep side's score, the binomial standard error, the cluster-robust standard error of section 11.3.2 (clusters from the start file's `cluster` column), the design effect, the effective number of games, and the clustered 95% half-width in Elo. Run it on the last run (`.ai/specs/research/2026-12-16-opening-clock4/oc.csv` and `starts.csv`) and compare the half-width with the bootstrap interval −5 … +66. Then run `classes.py` (section 11.2.2) on the four match files and tabulate the number of classes, the largest class, and Kish's effective number $n^2/\sum m^2$ from the class sizes. For which run is Kish's number a fair estimate of the distinct games, and why not for the others?

## Sources

| Claim | Source |
|---|---|
| The brief: measure the book's value first; principle and steps; a third of the gap; measurement 2b numbers; 2× +119; the baseline as the pairing's overall score | `.ai/specs/briefs/2026-12-15-opening-book.md:5`, `.ai/specs/briefs/2026-12-15-opening-book.md:11-22`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:39` |
| Owner's answers: confirm with games that differ; opening clock acceptable | `.ai/specs/briefs/2026-12-15-opening-book.md:45-47` |
| Example values 11.1 | derived: `worked.py` example 11.1 |
| Ceiling match: why, players, the opening spec, empty board, jitter, seeds 9001–9200, 250 000 as 1 s; 4× +121 | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:7-25` |
| Calibration: 198 s, 76 s, 10 h, 4.5 h; 1M expected to capture most of 2M | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:29-38` |
| Ceiling match: rule and limits; rule 2 amended during the run | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:5`, `.ai/specs/research/2026-12-15-opening-ceiling/README.md:42-57` |
| Ceiling match: run, +63 (+37 … +92), 236/400, rule 1 | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:78-89`, `.ai/specs/research/2026-12-15-opening-ceiling/elo.out:1-9` |
| "The games are few distinct lines": 40 of 1 200, 59 classes, 123 games, 27 of 59, −30; recommendation | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:91-99` |
| Diagnostic: k = 0 `NW` and `N`, agreement from 1 to 8 | `.ai/specs/research/2026-12-15-opening-ceiling/README.md:101-122` |
| The opening budget in the game loop | `src/PaperSoccer/OpeningMatch.hs:111-118` |
| `classes.py` and its output on the ceiling match | `.ai/specs/research/2026-12-16-opening-confirmation/classes.py:22-37`, derived: `python3 .ai/specs/research/2026-12-16-opening-confirmation/classes.py .ai/specs/research/2026-12-15-opening-ceiling/oc.csv` |
| 38 classes by first mover, 18 won | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:9-15` |
| Example values 11.2 | derived: `worked.py` example 11.2 from `.ai/specs/research/2026-12-15-opening-ceiling/oc.csv` |
| Seeded opening code | `src/PaperSoccer/Tournament.hs:117-123` |
| Example values 11.3 | derived: `worked.py` example 11.3 |
| 60 seeded openings in all, period 168, 9643 at 56, moduli on 162 and 6 seeds | derived: the `cabal repl` script of section 11.2.2 |
| Release match's 60 openings (seeds 9401–9600) | derived: the `cabal repl` script of section 11.2.2, over those seed ranges |
| Confirmation run: method, 2 random moves, why 2, seeds, clusters, validity, rules 1–4; rule 3 amended during the run | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:5`, `.ai/specs/research/2026-12-16-opening-confirmation/README.md:17-63` |
| Random starts and their generator | `src/PaperSoccer/OpeningMatch.hs:135-146`, `src/PaperSoccer/Tournament.hs:125-143` |
| Start clusters | `src/PaperSoccer/OpeningMatch.hs:148-169` |
| Seeds 9201 and 9202 and their labels | `.ai/specs/research/2026-12-16-opening-confirmation/starts.csv:1-3` |
| 54 starts, 29 clusters, largest 13 seeds | `.ai/specs/research/2026-12-16-opening-confirmation/starts.out:1` |
| Example values 11.4 | derived: `worked.py` example 11.4 |
| Clustered bootstrap | `src/PaperSoccer/TournamentElo.hs:156-180` |
| Confirmation run: results, rule 3, sensitivity −16 … +104, diversity, 47.5% | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:97-130`, `.ai/specs/research/2026-12-16-opening-confirmation/elo.out:1-16`, `.ai/specs/research/2026-12-16-opening-confirmation/classes.out:1-8` |
| Opening clock favoured over a book | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:132-137` |
| The confirmation run's "about 500k" | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:138` |
| Example values 11.5, 11.6 | derived: `worked.py` examples 11.5 and 11.6 from the match and start files of the three later runs |
| Example values 11.7 | derived: `worked.py` example 11.7 |
| One game's Elo SD 353 at +63; power 0.946 | derived: $`400/(\ln 10\,\sqrt{p(1-p)})`$ at $p = 0.59$; the power formula of section 11.4.2 |
| Bound 0.075 | derived: $3 \cdot 0.025$ |
| Slope 694.9 at an even score; ±34 at 400 games | derived: `worked.py` example 3.11 |
| Seeds 9401–9600 taken by the release match | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:110` |
| Follow-up: why, seeds 9601–9800, 163 starts in 127 clusters, pooled 156, rule with new rule 3, pooling limits | `.ai/specs/research/2026-12-16-opening-random3/README.md:7-68` |
| Follow-up: run 1.6 h, results, rule 2 (too few distinct openings), halves disagree | `.ai/specs/research/2026-12-16-opening-random3/README.md:93-107`, `.ai/specs/research/2026-12-16-opening-random3/elo-pooled.out:1-16`, `.ai/specs/research/2026-12-16-opening-random3/elo3.out:1-16`, `.ai/specs/research/2026-12-16-opening-random3/starts3.out:1` |
| Follow-up's reading of the budget: 180 139 and 234 308 | `.ai/specs/research/2026-12-16-opening-random3/README.md:119` |
| Run times of the confirmation run | `.ai/specs/research/2026-12-16-opening-confirmation/README.md:99` |
| Network tournament: 16 740 games; variants level by node count, −2 (−21 to +15) | `.ai/specs/research/2026-12-learned-eval/README.md:582`, `.ai/specs/research/2026-12-learned-eval/README.md:615-621` |
| Example values 11.8 | derived: `worked.py` example 11.8 |
| Last run: owner's question, players, method, seeds 10001–10200, 154 starts in 131 clusters, budget reasoning, node-mode limits | `.ai/specs/research/2026-12-16-opening-clock4/README.md:3-64`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:89-102` |
| Last run: rule, third test | `.ai/specs/research/2026-12-16-opening-clock4/README.md:66-87` |
| Last run: 4.1 h, validity, +30 (−5 … +66), rule 2, "not proven", readings, 1 600 games, 1 200 more, ceiling | `.ai/specs/research/2026-12-16-opening-clock4/README.md:128-160`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:187-191`, `.ai/specs/research/2026-12-16-opening-clock4/elo.out:1-16` |
| Calibration: 110 229, 202 921, 234 376, 4.43, 180 139, 234 308, 4.29; 500k close to 1 s | `.ai/specs/research/2026-12-16-opening-clock4/README.md:162-173` |
| 500k, not 250k (the correction) | `.ai/specs/research/2026-12-16-opening-clock4/README.md:42`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:191` |
| Last run's diversity and diagnostic | `.ai/specs/research/2026-12-16-opening-clock4/README.md:175-185` |
| Exercise 11.1's answer: 15 of 25 pairs, 275.0 and 148.4, ±57.9 and ±42.9 | derived: `worked.py` example 11.1-sol from `.ai/specs/research/2026-12-16-opening-confirmation/oc.csv` and `starts.csv` |
| Figures 11.1, 11.2 | derived: `python3 docs/book/tools/examples/ch11.py figures` |
