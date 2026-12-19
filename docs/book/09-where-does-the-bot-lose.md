# Chapter 9. Experimental design: where does the bot lose?

**Prerequisites:** chapters [0](00-preface-and-the-game.md) and [3](03-measuring-strength.md); chapters [1](01-games-as-search.md), [2](02-evaluation-by-hand.md), [5](05-neural-networks.md) and [6](06-self-play.md) help but are not needed (each idea from them is recalled in a sentence where it is used). From your courses: conditional probability and expectation, variance.
**Reading time:** about 1 hour 15 minutes, plus 1 hour for the exercises.

## Learning objectives

After this chapter you can:

- tell a causal question from one about association, write a causal effect with potential outcomes, and show why conditioning is not intervening and why controlled assignment removes the bias;
- read an ablation as a factorial design, and compute its main effects, its interaction and the interaction's standard error;
- check that an experiment is run at the right *operating point*, and say what a result measured elsewhere does and does not tell;
- explain how replaying a game from its positions with a jittered node budget turns a deterministic program into a source of controlled variation, and read the code that does it;
- build a cause profile of a bot's lost games, derive why it starts below the baseline, and apply a committed rule to find its cause point;
- price a piece of knowledge (a better evaluation) in doublings of search, and use a control opponent to look for what a stronger copy of the same bot cannot show.

## Summary

"Where does the bot lose?" is a question about causes: at which point of a lost game could a different decision still have changed the result? Watching games cannot answer it, because what we see (a game lost late, a goal sealed in the last moves) tells us when the loss became *visible*, not when it was *caused*, and because what we compare is often confounded by something else, such as who was playing. This chapter teaches the tools that answer such questions: potential outcomes and confounding; interventions and ablations; measuring at the operating point the program really runs at; and replaying lost games from their positions with a slightly randomised node budget, which gives each position a win rate and the lost games a *cause profile*. The case is the project's study of where level 5 loses (14 December 2026). It found that twice the search was worth about +119 Elo, more than any training idea had given, and that level 5's lost games are measurably behind by move 10 but lose most of their chances later. So the project made the search faster first and looked at the opening second. We end with the trade-off this exposes, knowledge against search.

## 9.1 Causal questions and confounding

### 9.1.1 Intuition: when was the match lost?

A football team concedes in the 89th minute and loses 1–0. When did it lose the match? The scoreboard says the 89th minute. A coach who watched the whole game may say the 30th, when the captain was sent off and the team had to defend with ten players for an hour. The 89th minute is when the loss became **visible**; the 30th is a candidate for when it was **caused**, and only that is useful to the coach.

How would the coach *know*? Not by watching more matches: teams with ten men lose more often, but they also tend to be the teams already under pressure, which is why someone fouled. To know, the coach would have to replay the match from the 30th minute, with eleven players and with ten, many times over, and count. That is impossible in football; for programs on a computer it is possible.

Two words recur. A question is **causal** if it asks what *would* happen if we changed something: "would level 5 win more often if it searched twice as long?", "would this lost game have been won if the bot had played differently by move 10?". A question about **association** asks only what goes with what in the data we have: "are long games more often lost?". An association can come from a cause, or from a third thing that drives both, a **confounder**. The rest of this section makes the distinction precise.

### 9.1.2 The mathematics: potential outcomes, conditioning and intervening

**Potential outcomes.** Take a unit (one game, one opening), a **treatment** $T$ that can be 0 or 1 (search 250 000 nodes or 500 000; play with or without a rule that forbids moves letting the opponent score at once, section 9.2.2), and an **outcome** $Y$ (1 if our bot wins, 0 if it loses). For each unit there are two **potential outcomes**: $Y(1)$, the outcome if the unit gets the treatment, and $Y(0)$, the outcome if it does not. The causal effect on that unit is $Y(1) - Y(0)$, and the **average causal effect** over a population of units is

$$
\mathrm{ACE} = E[\,Y(1)\,] - E[\,Y(0)\,].
$$

The difficulty (the *fundamental problem of causal inference*) is that we usually see only one of a unit's two potential outcomes.

**Conditioning is not intervening.** Suppose we do not choose the treatment, but observe it: some units happen to get $T = 1$. The obvious estimate compares the average outcomes of the two groups. Add and subtract $E[Y(0) \mid T = 1]$:

$$
E[Y \mid T=1] - E[Y \mid T=0]
= \underbrace{E[Y(1) \mid T=1] - E[Y(0) \mid T=1]}_{\text{effect on the treated}}
+ \underbrace{E[Y(0) \mid T=1] - E[Y(0) \mid T=0]}_{\text{selection bias}}.
$$

Every step is an identity. The first uses *consistency*: the outcome we observe is the potential outcome of the treatment the unit got, so among units with $T = 1$ we see $Y = Y(1)$ and $E[Y \mid T = 1] = E[Y(1) \mid T = 1]$, and likewise $E[Y \mid T = 0] = E[Y(0) \mid T = 0]$. Then the middle term $E[Y(0) \mid T = 1]$ is added once and subtracted once. The first bracket is a causal effect (on the units that were treated). The second is a **selection bias**: how the treated units would have fared *without* the treatment, compared with the untreated ones. It is not zero when something that affects the outcome also affects who gets treated. That something is a **confounder**.

**Randomisation removes the bias.** If the treatment is assigned by a coin, independently of everything about the unit, then $T$ is independent of the pair $(Y(0), Y(1))$. Then $E[Y(0) \mid T = 1] = E[Y(0) \mid T = 0] = E[Y(0)]$, the selection bias is zero, and the difference of the two group averages is the ACE. This is why controlled experiments are the standard of evidence.

**In a simulator we can do better than randomise.** A program's game can be *replayed*. If the bots are deterministic, the same opening with the same settings gives the same game ([section 0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)), so we can play the same unit twice, once with $T = 1$ and once with $T = 0$, and see both potential outcomes. A match between two settings of the same bot is a variant of this: the unit is an opening, played twice with colours swapped, and the outcome is the score of the treated setting against the untreated one on that opening. Because the opponent is the bot itself, a bot with no advantage would score exactly one half, so any departure from $\tfrac12$ is the effect of the treatment. The notation for such a deliberate setting of a variable is an **intervention**, written $\mathrm{do}(T = t)$: we set $T$ from outside, instead of observing what it happens to be. "The win rate when level 5 *is given* 500 000 nodes" is $E[Y \mid \mathrm{do}(T=1)]$; "the win rate in the games where level 5 *happened to search* deeply" is $E[Y \mid T = 1]$, and the two can differ a lot, because a search reaches great depth mainly in simple positions.

> [!TIP]
> **Key idea.** An association in observed data is a causal effect plus a selection bias. Assigning the treatment yourself, by a coin or, in a simulator, by playing both versions of the same unit, removes the bias.

**Worked example: observed games and a selection effect (`worked.py` example 9.1).** On the project's server, level 5 had played 185 games against the phase-aware alpha-beta bot ([chapter 2](02-evaluation-by-hand.md#24-phase-aware-evaluation)) on the clock: 144 wins and 41 losses. Its win rate there is $144/185 = 0.778$, with a binomial standard error ([section 3.1](03-measuring-strength.md#31-win-rates-and-their-noise)) of $\sqrt{0.778 \cdot 0.222 / 185} = 0.031$. The note planned to use this 0.78 as the *baseline*, the win rate an average position of the matchup is worth, for a second cause profile against that bot, which was never reported. The wins took a median of 28 complete moves, the losses 60: an association between length and result. It does not say that long games *cause* losses (how balanced the position is can make a game both long and risky), nor when the lost games went wrong.

Selection can create a difference where no treatment acts at all. Grouping games *by their result* is conditioning on the outcome. In section 9.5, replayed from the positions of its lost games after only the four random opening passes, before either bot had moved, level 5 won 0.298, against 0.335 over all its games: a difference of $0.335 - 0.298 = 0.037$ that no move caused. Lost games had, on average, slightly worse starts. Section 9.5.2 derives its size.

### 9.1.3 Case study: the chain of assumptions behind the early-game programme

**The question.** By 13 December 2026, the project had spent several studies on one hypothesis: level 5, the released network inside the engine's search ([section 0.4.1](00-preface-and-the-game.md#041-the-five-levels-of-the-app); the project's name for the network is `it08`, the eighth generation of its training run), is weak in the early game, because its evaluation cannot tell good early positions from bad ones; better training labels, more data or extra training targets would fix it. (The network, a small neural network trained by self-play to estimate the chance of winning, is the subject of [chapters 5](05-neural-networks.md) and [6](06-self-play.md); chapters [7](07-representations.md) and [8](08-diagnosing-a-model.md) tell the studies of its inputs, data and targets.) None of those studies found a gain above +35 Elo, the project's bar for a change worth having. Before trying again, the project asked a reviewer to read the notes cold and recheck every number. The research note "Where does `it08` lose?" (`.ai/specs/research/2026-12-14-where-it08-loses/README.md`, the *where-it-loses note* below) opens with what that review found. (A *research note* records one experiment: question, method and decision rule, committed before the run, then results. A *brief* is a shorter note that proposes the next piece of work.)

**The method.** The review took the programme's reasoning apart into a chain, "level 5 is weak → the weakness is in the early moves → the evaluation is the early bottleneck → better labels, data or targets fix it", and asked what evidence supported each link.

**The result.** Each link was weaker than assumed:

- **The losses are long games:** medians of 28 moves for wins and 60 for losses on the server (above).
- **Goals are sealed at the end.** A goal is *sealed* when no path for the ball into it remains ([chapter 2](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)). In the 13 816 self-play games from which the network's training data was drawn, a goal got sealed in 49% of games, and when only one goal was sealed, the player *defending* that goal won every time (nobody can score into it). The first seal came late: the note gives "a median of move 43 of 44 (92% through the game)"; only 0.4% of games had a seal in the first 20 moves.
- **"Early positions are decided" rested on the random opening.** An earlier study had judged early positions to be already decided, from how much their win rates in replayed games spread. Seven of its 100 early positions were forced wins for the side to move, proven by a deep search ([chapter 1](01-games-as-search.md#18-threats-beyond-the-horizon-the-threat-check-and-the-root-trap-filter) explains such proofs), six of them made by the four random passes that open the project's test games. Without them, the measured spread was 0.107 with an interval from 0.075 to 0.131; the study's bar for "decided" asked for the lower end of the interval to be above 0.10, so the note calls the result "inconclusive, not decided".
- **The judge is weaker than the judged.** The "true" win rates came from an *older* network at 10 000 nodes with random noise added; level 5 plays a newer one at many more nodes, without noise.
- **Training positions are not level 5's positions:** self-play starts with four random passes at 10 000 nodes; the server's games start from the empty board.

**What it means.** The note drew the conclusion carefully: "The early evaluation being near a coin may therefore be largely right." And it named the strongest argument the other way, which is the distinction of section 9.1.1 exactly: "a seal at move 43 is when a loss becomes *visible*; the wall that seals the goal is built over moves 15–40, so a mid-game mistake could *cause* the long lost games." Long losses and late seals fit both stories, a loss caused early and seen late or one caused late. Observation cannot separate them; an intervention can.

The review also points at confounders. A win rate measured by an older, noisier player is a property of that player as much as of the position. And the project had met a cleaner case when thinking about training on other bots' games: "a game result between unequal players says more about *who* played than about the position" (`.ai/specs/research/2026-12-13-search-score-step0/README.md`). A model trained on the results of games between the released network (about +400 Elo on the project's scale) and a bot rated 0 would learn "the network's side wins" from any position. The identity of the players is the confounder: it decides both which positions occur and who wins them.

The note therefore planned two measurements, each with its decision rule committed before any game: **measurement 1** asks what more search is worth (sections 9.2 and 9.3), and **measurement 2** asks when a lost game is lost (sections 9.4 and 9.5).

> [!WARNING]
> **Pitfall: reading the cause off the moment a result became visible.** "The bot lost when its goal was sealed" describes the moment the evidence appeared. The cause can lie anywhere before it. To find the cause you must change something before that moment and see whether the result changes.

## 9.2 Interventions and ablations

### 9.2.1 Intuition: change one thing at a time

A cook who wants to know why a cake rose better this time, and changed both the flour and the oven temperature, cannot tell which helped. The rule every lab learns is to change **one thing at a time** and hold the rest fixed. When the "thing" is a part of a system, and the change is to remove it, the experiment is called an **ablation**: take the part out and see what breaks.

One thing at a time has a limit. If the flour helps only at the higher temperature, testing each change alone says "no effect" twice, and you miss the combination that works. The parts of a system can **interact**: the effect of one depends on the setting of the other. The cure is to bake all four cakes.

### 9.2.2 The mathematics: factorial designs, main effects and interaction

**A 2 × 2 design.** Two factors, $A$ and $B$, each off (0) or on (1). Let $\mu_{ab}$ be the expected outcome (here, a score) with $A = a$ and $B = b$. The four cells give:

- the **effect of $B$ with $A$ off**, $\mu_{01} - \mu_{00}$, and **with $A$ on**, $\mu_{11} - \mu_{10}$;
- the **effect of $A$ with $B$ off**, $\mu_{10} - \mu_{00}$, and **with $B$ on**, $\mu_{11} - \mu_{01}$;
- the **interaction**, the amount by which the effect of $B$ changes when $A$ is switched on:

$$
I = (\mu_{11} - \mu_{10}) - (\mu_{01} - \mu_{00}) = \mu_{11} - \mu_{10} - \mu_{01} + \mu_{00}.
$$

Regrouping the same four terms shows that $I$ is also the change in the effect of $A$ when $B$ is switched on: the definition is symmetric. If $I = 0$ the effects **add up**: the effect of each factor is the same whatever the other does, and one-at-a-time experiments tell the whole story. If $I \neq 0$, the "effect of $B$" has no single value; it must be stated for each setting of $A$. (The *main effect* of a factor is often defined as its average effect over the settings of the other; with an interaction, that average describes no real setting.)

**An ablation** starts from the full system ($A = 1$, $B = 1$) and removes parts one at a time; it measures each effect with the other part *on*, and says nothing about the cell with both off unless that cell is also played.

**The noise of an interaction.** Each cell's score $\hat\mu_{ab}$, measured on $n$ independent games, has variance $\mu_{ab}(1-\mu_{ab})/n$ ([section 3.1](03-measuring-strength.md#31-win-rates-and-their-noise)). If the four cells are measured on separate games, they are independent, and the variance of a sum or difference of independent variables is the sum of their variances, whatever the signs:

$$
\mathrm{Var}(\hat I) = \sum_{a, b} \frac{\mu_{ab}(1 - \mu_{ab})}{n_{ab}}.
$$

An interaction therefore has about twice the *variance* of a single effect (four variances instead of two), so about $\sqrt 2 \approx 1.4$ times its standard error, and needs about twice the games for the same precision. Interactions need more games than main effects.

**Worked example: the retreat ablation (`worked.py` example 9.2).** [Section 2.3.3](02-evaluation-by-hand.md#233-case-study-the-retreat-experiment-of-2026-11-28) told how the retreat bot (level 3 of the app) changed two things at once compared with level 2 (alpha-beta search four complete moves deep with the *progress* evaluation, which scores a position by how far the ball has advanced towards the opponent's goal; [section 2.1.3](02-evaluation-by-hand.md#213-case-study-the-first-evaluation-progress)): it used the **retreat** evaluation, which flips the sign of progress so that the bot keeps the ball near its own goal early, and it added the **no-concede guard**, which removes moves that let the opponent score at once. The project ran an ablation with temporary bots, 20 games each against level 2. Take factor $A$ = the retreat evaluation (0: progress), factor $B$ = the guard (in this section only; later $B$ is a count of points). The scores against level 2:

| | without the guard | with the guard |
|---|---|---|
| progress evaluation | 0.50 (level 2 against itself) | 12 of 20 = 0.60 |
| retreat evaluation | 5 of 20 = 0.25 | 15 of 20 = 0.75 |

The cell "progress without the guard" *is* level 2, so it was not played: a bot against itself scores one half in expectation, by symmetry, and we treat that cell as exact (variance 0). Figure 9.1 draws the four cells.

![The four cells of the retreat ablation, as two lines](figures/09-ablation.svg)

*Figure 9.1.* The retreat ablation as a 2 × 2 design: the score against level 2 with and without the guard, for the progress evaluation (grey) and the retreat evaluation (blue). Lines that are not parallel mean an interaction. Made with `python3 docs/book/tools/examples/ch09.py figures`.

1. The guard's effect with progress: $0.60 - 0.50 = +0.10$. With retreat: $0.75 - 0.25 = +0.50$.
2. The sign flip's effect without the guard: $0.25 - 0.50 = -0.25$. With the guard: $0.75 - 0.60 = +0.15$.
3. The interaction: $I = 0.75 - 0.25 - 0.60 + 0.50 =$ **+0.40**. Check: it is the difference of the guard's two effects, $0.50 - 0.10$, and also of the flip's two effects, $0.15 - (-0.25)$.
4. Its variance, from the three played cells: $\frac{0.60 \cdot 0.40}{20} + \frac{0.25 \cdot 0.75}{20} + \frac{0.75 \cdot 0.25}{20} = 0.012 + 0.009375 + 0.009375 = 0.03075$, so the standard error is $\sqrt{0.03075} = 0.175$, and the interaction is $0.40 / 0.175 = 2.28$ standard errors from zero.

So the effect of retreating has *no single value*: it hurts without the guard and helps with it, as section 2.3.3 said in words ("retreat is a good plan only for a player who cannot be shot at"). On the tactical suite (44 positions with proven safe moves; level 2 solves 2, progress with the guard 40, retreat without it 14, the retreat bot 42) the guard effects are +38 with progress and +28 with retreat, an interaction of **−10**: on tactics the guard does nearly all the work. Three cautions. The two ablation cells (40 games) were never committed and their seeds not recorded. Twenty games per cell is coarse, so 2.28 standard errors is a hint, not a proof. And the 0.75 cell comes from another series (seeds 1–20 of the retreat experiment, seeds that also chose the bot, "read as optimistic"), which may share openings with the others. (The ablation also played the two guarded bots head to head, 14 of 20 for retreat; that is not a cell of this design.)

### 9.2.3 Case study: measurement 1, more nodes and nothing else

**The question.** If level 5 searched 2× or 4× more nodes per move, how much stronger would it be? A *node budget* is the number of positions a search may examine before it must answer ([section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)); level 5 on the server instead thinks for up to one second, so a faster engine means more nodes in the same second. If doubling the nodes was worth at least the project's bar of +35 Elo, speed would be a cheaper lever than any training work.

**The method.** An intervention on one variable, the node budget, with everything else held fixed:

- **Players.** Level 5 at 75 000 nodes per move (the project's estimate of its one-second budget; section 9.3 shows it was wrong), against the *same* search and network at 150 000 and at 300 000.
- **Games.** Seeds 7001–7200, both seats per seed ([section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)): 400 games per pair, each opened by the tool's four seeded random passes, played by node count so that a rerun gives the same games.
- **Elo** by the Bradley–Terry fit of [chapter 3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model), anchored at 75 000 nodes, with 95% intervals from 1 000 bootstrap resamples over seeds ([section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)). Seeds whose every game ended after one move were dropped, as the tool always does.
- **Decision rules, committed before any game**, with $\delta = 35$ Elo, for the gains $\Delta_2$ (150 000 over 75 000) and $\Delta_4$ (300 000 over 75 000):
  1. **Search pays at 2×** if $\Delta_2 \ge \delta$ and the lower end of its interval is above 0;
  2. **search pays only at 4×** if rule 1 fails but $\Delta_4 \ge \delta$ with its lower end above 0;
  3. **search saturates** otherwise: more nodes are not a lever, and the evaluation is the limit.

The note's script for one pair (it ran on two home computers through the project's job runner, 3 cores each) is short enough to read whole; its first line takes the larger budget from the command line (`${1:?…}` stops with the usage message if it is missing):

```bash
n="${1:?usage: m1.sh NODES (150000 or 300000)}"
base=search-learned-mlp:75000
./bot-tune tournament "m1-$n.csv" --first 7001 --seeds 200 --with "$base" "$base" "search-learned-mlp:$n" +RTS -N3 -A64m -RTS
```

`search-learned-mlp:N` is level 5's search with its network at a budget of N nodes; `--with "$base"` plays only the pairs that include the base, so the two larger budgets never meet; `--first 7001 --seeds 200` fixes the seeds. The `+RTS … -RTS` part sets the Haskell runtime (3 cores; chapter 10 explains the rest).

**The result.** Ten seeds gave one-move games and were dropped, leaving 380 games per pair, none cut off:

| level 5 at | Elo against 75 000 nodes | 95% interval | score |
|---|---|---|---|
| 300 000 nodes | **+167** | +132 … +208 | 275 of 380 (72%) |
| 150 000 nodes | **+22** | −16 … +61 | 202 of 380 (53%) |
| 75 000 nodes | 0 | — | 283 of 760 (37%) |

**Worked example: Elo from the scores (`worked.py` example 9.3).** For one pair, the Bradley–Terry difference is the Elo difference of the pair's score, $D = 400 \log_{10} \frac{s}{1-s}$ ([section 3.2](03-measuring-strength.md#32-elo-and-the-expected-score)). Dropping 10 seeds of 2 games from the 400 leaves 380 games. For 300 000 nodes the score is $275/380 = 0.7237$, and $D = 400 \log_{10}(275/105) = 400 \log_{10} 2.619$, which is +167.3; for 150 000 nodes, $202/380 = 0.5316$ and $D = 400 \log_{10}(202/178)$, which is +22.0. The tool adds half a win to each side before it takes the ratio ([section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5)), which gives +166.7 and +21.9; both round to the table's +167 and +22. In the language of section 9.1.2, the average causal effect of doubling the budget on the score is $0.5316 - 0.5 = +0.0316$ (one half being the score of a bot against an identical copy), and of quadrupling it $0.7237 - 0.5 = +0.2237$.

**The verdict by the committed rules: rule 2, "search pays only at 4×".** $\Delta_2 = +22$ fails rule 1 (below 35, and its interval includes 0); $\Delta_4 = +167$ clears the bar with its lower end far above 0.

**What it means, and what it does not.** The intervention was clean, yet the note's own "observations beyond the rules" found the result hard to use. The gain was not smooth (+22, then a further +145): a search improves in steps, when one more iteration of its *iterative deepening* ([section 1.4](01-games-as-search.md#14-iterative-deepening-principal-variation-search-and-late-move-reductions)) finishes in time. Worse, the times per move did not fit the premise: a median of 0.255 s at 75 000 nodes, 0.918 s at 300 000. If one second buys about 300 000 nodes, the +167 is mostly strength level 5 *already has* on the server. The intervention answered its question correctly, at the wrong place.

## 9.3 The operating point

### 9.3.1 Intuition: testing tyres at the right speed

A tyre maker who tests a tyre at 30 km/h learns a true fact about the tyre at 30 km/h. If the car drives at 120, the test says little about the grip that matters. Every system has an **operating point**, the conditions it actually works under, and the effect of a change can be very different at another point. An experiment must therefore be run at the operating point, or close to it, and the experimenter must first find out where that is.

For a game program on a clock, the operating point is the amount of search it gets in its time, and it depends on the machine, the load and the code.

### 9.3.2 The mathematics: a clock as a distribution of budgets

**What a clock buys.** A search on a clock of $t_c$ seconds, running at $\nu$ nodes per second, examines about $\nu t_c$ nodes per move ([section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)). But $\nu$ varies from position to position (some positions are cheaper per node), and the engine's timed search does not stop mid-iteration with a partial answer: it plays the move of the **last iteration completed** in time. A node budget follows the same rule with nodes instead of seconds: it plays the last iteration completed within the budget. So the two agree when they finish the same iteration, the same *depth*, and they can differ on a move where one of them finishes an iteration that the other abandons.

**Matching a budget to a clock.** Let a search on the clock reach depth $d_c$ on a given move, and let a search with budget $\mathcal{B}$ reach depth $d_{\mathcal{B}}$ on the same move. Over many moves, count the shares

$$
\text{shallower}(\mathcal{B}) = P(d_{\mathcal{B}} < d_c), \qquad \text{deeper}(\mathcal{B}) = P(d_{\mathcal{B}} > d_c).
$$

As $\mathcal{B}$ grows, "shallower" falls and "deeper" rises. A natural **equivalent budget** is the $\mathcal{B}$ at which the two balance: the node budget that is, on average, neither weaker nor stronger in depth than the clock. Both shares can be computed for every $\mathcal{B}$ from one log of the clock's iterations, without playing again: for each move, the depth a budget $\mathcal{B}$ would have reached is the deepest logged iteration whose cumulative node count is at most $\mathcal{B}$.

**How far the premise was off (`worked.py` example 9.4).** The probe below found the balance near 250 000 nodes. The premise had been 75 000: $250\,000 / 75\,000 = 3.33$ times too low, or $\log_2 3.33 = 1.74$ doublings. At the probe's median node rate of 258 000 per second, one second is about 258 000 nodes, consistent with the balance.

### 9.3.3 Case study: the clock probe and measurement 1b

**The question.** What node budget does level 5 really search on its one-second clock, on the project's development machine?

**The method.** A small probe program (`probe/ClockNodes.hs` in the note's folder) played level 5 against itself with the server's timed search, one game per core, on 30 seeds (8002–8031) from the four-pass opening, and logged every completed iteration of every move (depth, cumulative nodes, milliseconds). It played the move the one-second clock would play, but let the search run on up to 3 seconds, so that the log also shows the deeper iterations that larger budgets would reach. A Python script (`probe/analyse.py`) then computed, for a list of budgets, the shares of moves where the node search would be shallower, the same or deeper than the clock. The logs and the script's output are committed, so you can rerun the analysis in a second (Exercise 9.11).

**The result.** Of 1 334 moves in 30 games, 1 269 needed a real search (more than one iteration; a move with a single iteration has one legal move or an immediate win). The played iteration had a median depth of 4 (10th percentile 2, 90th 6) and a median of 100 808 cumulative nodes; the node rate had a median of 258 000 per second. The shares (shallower / same / deeper):

| budget | shallower | same | deeper |
|---|---|---|---|
| 75 000 | 60% | 40% | 0% |
| 150 000 | 31% | 66% | 3% |
| 200 000 | 21% | 72% | 8% |
| 300 000 | 6% | 77% | 17% |
| 600 000 | 0% | 56% | 44% |

"Level 5 on its clock is about `search-learned-mlp:250000` (shallower and deeper balance between 200k and 300k), not 75 000."

(The notes write "200k" for 200 000 nodes, "1M" for 1 000 000; the text spells the numbers out.) Note the two different node counts. The *played* iteration's median, 100 808, is the work of the last *completed* iteration only; the clock also spends nodes on an iteration it starts and abandons. That is why a budget well above 100 808 is needed to reach the same depth.

**What it means.** On this machine and this engine, level 5's operating point is about 250 000 nodes, 3.3 times the premise of measurement 1. Most of measurement 1's +167 for 300 000 nodes is therefore strength the clock already gives level 5; measurement 1 did not price the next doubling above the real budget.

**Measurement 1b: the intervention at the operating point.** The note designed the same experiment again at the right place, rules first. Level 5 at 250 000 nodes against itself at 500 000 ($\Delta_2$) and at 1 000 000 ($\Delta_4$), new seeds 7201–7400, both seats, 400 games per pair, the same three rules, which "replace measurement 1's verdict". Twelve seeds of one-move games were dropped, leaving 376 games per pair, none cut off:

| level 5 at | Elo against 250 000 nodes | 95% interval | score |
|---|---|---|---|
| 1 000 000 nodes | **+121** | +81 … +162 | 251 of 376 (67%) |
| 500 000 nodes | **+119** | +83 … +162 | 250 of 376 (66%) |
| 250 000 nodes | 0 | — | 251 of 752 (33%) |

From the scores (`worked.py` example 9.3): 500 000 nodes scored $250/376 = 0.6649$, so $D = 400 \log_{10}(250/126)$, which is +119.0 (+118.7 with the tool's half wins), and 1 000 000 nodes scored $251/376 = 0.6676$, which is +121.1 (+120.8). The 250 000 side took a median of 0.800 s per move, matching the one-second clock as the probe predicted.

**The verdict: rule 1, "search pays at 2×".** $\Delta_2 = +119$ (+83 … +162) is above 35 with its lower end above 0. This is the home of the figure the rest of the book uses: **twice the nodes was worth about +119 Elo to level 5 at its operating point**. [Chapter 10](10-speed-is-strength.md#101-what-speed-is-worth) turns it into the rule of thumb "119 Elo per doubling" and follows the speed programme it started. What the experiment did *not* show:

- **The gain looks spent by 500 000 nodes.** Four times scored the same as twice (+121 against +119). But the 1 000 000- and 500 000-node bots never played each other. Their difference, +2, needs its own interval from the same resamples ([section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5)), which the note did not compute. "The gain … looks spent by about 500k" is a hypothesis for later.
- **Node count, not the clock.** A faster engine helps the server's level 5 only by letting its clock buy more nodes, which depends on the machine and its load: the +119 arrives only "as far as the clock allows".
- **Sixty openings, not 190.** The four opening passes of a seed are chosen by the seed modulo the number of legal passes, so seeds 56 apart share an opening ([section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5)). We counted the distinct openings: seeds 7001–7200 give 60, seeds 7201–7400 give 60, and they are *the same* 60 (see the box). So measurement 1b's "new" seeds replay measurement 1's openings, and each measurement's counted seeds fall into about 60 groups. The intervals, bootstrapped over seeds as if independent, are probably too narrow; the note did not check. With +83 … +162 so far above 35 the verdict is unlikely to change, but the precision is overstated.
- **A stronger copy of the same bot** shares every blind spot of the network (section 9.6).

**Correction.** The operating point moves. The 250 000 was right for the engine of 14 December on the development machine. After the speed programme of [chapter 10](10-speed-is-strength.md#1063-case-study-the-release-of-the-faster-level-5) made the engine about twice as fast, a later note estimated, from benchmark rates, that level 5 "spends about 500k nodes on a 1 s move" on the server, that is about 500 000 nodes (`.ai/specs/research/2026-12-16-opening-clock4/README.md`). An operating point is a fact about one version of the code on one machine, and has to be measured again when either changes.

> [!NOTE]
> **How this was produced.** The opening count is ours, made at the pin in `cabal repl` (a few seconds) with the engine's own functions, as in section 3.5.3: with `key sd = show (B.stateKey (T.randomOpening 0 Size10x8 sd))`, the sets of keys over seeds 7001–7200 and 7201–7400 have 60 elements each, and their intersection and union also have 60.

> [!WARNING]
> **Pitfall: an unchecked premise about the operating point.** Measurement 1 was well designed and correctly analysed, and it priced the wrong thing, because "level 5 plays at 75 000 nodes" was copied from an earlier brief instead of measured. Before you measure the effect of a change, measure where the system actually runs. The cheapest check (here, the times per move printed by the match tool) is often already in your output.

## 9.4 Replaying from positions: jittered budgets as controlled variation

### 9.4.1 Intuition: a film that always ends the same way

Measurement 2 asks, for each lost game, "from this position, ten or twenty moves into the game, how often would level 5 still win?". For a human the question makes sense: a person plays a little differently each time. For level 5 at a fixed node budget it does not: the bot is deterministic, so a lost game replayed from any of its positions is the same lost game, every time. Asked naively, the cause of every loss would be "move 0".

On the server there is natural variation: on a one-second clock the nodes level 5 searches change from move to move (section 9.3). The project's idea was to **imitate it in a controlled way**: give each move a node budget drawn at random, from a seed, within a small band around the nominal one, so that every replay differs, yet every replay can be repeated exactly. This turns the deterministic program into a source of **controlled variation**, and gives each position a win rate.

### 9.4.2 The mathematics: the win chance of a position under jittered play

**The jittered budget.** Let $\mathcal{B}$ be a level's nominal node budget and $J \in [0, 1)$ the **jitter**. For each move, draw $u$ uniformly in $[-J, J)$ and give the move the budget

$$
\mathcal{B}' = \max\bigl(1, \operatorname{round}(\mathcal{B}(1 + u))\bigr).
$$

With $J = 0.15$ the budget is within ±15% of the nominal. The random number comes from a generator seeded by four numbers: the game's seed, the *replay point* $k$ (the number of complete moves after which the replays start), the replay's index $i$ and the move's number $n$ (counted from 0 at the first bot move after the opening), so the same four numbers always give the same budget: a rerun reproduces every game.

**The win chance of a position.** Fix the two players (here, level 5 and its opponent, both jittered). From a position $s$, let

$$
\mu(s) = P(\text{level 5 wins the game played on from } s),
$$

the probability over the jitter draws. This is the *value* of $s$ for this pair of players, in the sense of reinforcement learning ([section 6.1](06-self-play.md#61-reinforcement-learning-learning-from-consequences)): not the true value under perfect play, but the win chance given how these two bots play. Without jitter ($J = 0$) it is 0 or 1; with jitter it can be anything between.

**Estimating it.** Play $G$ replays from $s$ with independent jitter draws; each is a Bernoulli trial with success probability $\mu(s)$. The estimate is the share won, $\hat\mu(s) = (\text{wins})/G$, with standard error $\sqrt{\mu(s)(1-\mu(s))/G}$ (section 3.1).

**Worked example: the jitter and the noise (`worked.py` examples 9.5 and 9.6).**

1. Level 5 at 250 000 nodes with $J = 0.15$ gets budgets from 212 500 to 287 500; its opponent at 500 000 gets 425 000 to 575 000. Each band is narrower than the gap between them, so the stronger side stays stronger.
2. The seed of one move is a single number built from the four: the code (below) computes $((\text{seed} \cdot 1000 + k) \cdot 1000 + i) \cdot 1000 + n$. For the game of seed 7203, replay point $k = 10$, replay $i = 3$ and move $n = 12$, that is 7 203 010 003 012, which fits in a 64-bit word (below $2^{64} \approx 1.8 \cdot 10^{19}$). Different quadruples give different numbers as long as $k$, $i$ and $n$ stay below 1000.
3. Measurement 2b (section 9.5.3) played $G = 16$ replays per replay point on 30 lost games. With a win chance near 0.242 (its profile's value at $k = 10$), one point's estimate has a standard error of $\sqrt{0.242 \cdot 0.758 / 16} = 0.107$: one position's win chance is measured only roughly. The average over 30 lost games is much better. If the 30 estimates were independent and all had the same $\mu$, its standard error from the replays alone would be $\sqrt{0.242 \cdot 0.758 / 480} = 0.0195$ ($480 = 30 \times 16$ replays). But the 30 positions have *different* win chances, and that spread between games adds variance; this is why the project's interval is a bootstrap over the lost games, which captures both.

**What jitter is, and is not.** Jitter is a *model* of the clock's variation, chosen by the experimenter. It is not the clock: the clock's variation is not uniform, and depends on the position. So $\mu(s)$ is a property of "the two bots under ±15% jitter", a stand-in for "the two bots on the clock". The project said so each time it used it: "Jitter stands in for the clock's natural variation." The choice matters most for borderline positions, where a little more or less search changes the move.

### 9.4.3 Case study: the tool `bot-tune from-positions`

**The question.** Measurement 2 needed a tool that does not exist in most game engines: take the games a bot lost in a match file, recover their positions, and play many jittered games from each. The note required that its specification and tests be committed in the same change as the run, "before any result". It became the mode `from-positions` of the project's offline tool `bot-tune` (module `PaperSoccer.FromPositions`).

**The method, as the tool's usage line states it:**

```text
bot-tune from-positions OUT.csv FILE.csv --loser ID --losses N --ks K,K,... --games G --jitter J [--random R] [--size 10x8]
```

"The first N games ID lost in a tournament file, replayed; from each one's position after k complete moves, G games of the same levels and seats with each move's node budget within ±J of the nominal". (`--random R` replays files whose games opened with R random complete moves; `--size` is the board size. Neither is used here.) The steps:

1. **Find the losses**: the games `ID` lost, in either seat, by seed, without one-move seeds (as the Elo fit) or games cut off.
2. **Replay and check.** A match file records players, seed, winner and length, not moves; a game by node count replays exactly from its players and seed, so the tool replays each loss and **checks that the replay gives the file's winner and length**: "a replay that differs stops the run before anything is written".
3. **Take the positions** after each $k$ of the list, while the game still runs.
4. **Play $G$ jittered games** from each, same players, same seats.
5. **Write one row per game**, `a,b,seed,k,game,result,moves` (the result for the original loser), a point's rows together, so that an interrupted run resumes.

The two functions at the heart of the method are short. First, the seed of a move and its budget:

Excerpt: `src/PaperSoccer/FromPositions.hs@84a9a61:63-73`

```haskell
jitterSeed :: Int -> Int -> Int -> Int -> Word64
jitterSeed seed k i n = fromIntegral (((seed * 1000 + k) * 1000 + i) * 1000 + n)

-- | The node budget of one move: @round (nominal * (1 + u))@ with @u@
-- uniform in @[-jitter, jitter)@, drawn from the seed; at least 1. With
-- jitter 0 it is the nominal budget.
jitterNodes :: Double -> Word64 -> Int -> Int
jitterNodes j s nominal = max 1 (round (fromIntegral nominal * (1 + u) :: Double))
  where
    (d, _) = nextDouble (mkSMGen s)
    u = j * (2 * d - 1)
```

1. `jitterSeed` takes four integers, the game's seed, the replay point $k$, the replay's index $i$ and the move's number $n$, and returns a 64-bit unsigned word ([Appendix B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures)).
2. It packs them into one number, three decimal digits each for $k$, $i$ and the move: the formula of worked example 9.5. `fromIntegral` converts the `Int` to a `Word64` (in the next function it converts the `Int` budget to a `Double`).
3. The comment (lines starting `--`) states the contract of `jitterNodes`.
4. `jitterNodes j s nominal` returns `round (nominal * (1 + u))`, at least 1: the formula of section 9.4.2.
5. In the `where` clause ([Appendix B.6](appendix-b-reading-haskell.md#b6-let-where-and-local-definitions)), `mkSMGen s` starts a pseudo-random generator (the SplitMix generator) from the seed, and `nextDouble` draws one number `d` uniform in $[0, 1)$; the new generator it also returns is ignored (`_`). A fresh generator per move means that a move's budget depends only on its four numbers, not on what was drawn before.
6. `u = j * (2 * d - 1)` maps $[0, 1)$ to $[-J, J)$. With `j = 0`, `u` is 0 and the budget is the nominal one: "with jitter 0 a game is the replay's own continuation".

Second, playing a game on from a position:

Excerpt: `src/PaperSoccer/FromPositions.hs@84a9a61:121-133`

```haskell
playOnJittered :: Double -> Level -> Level -> Int -> Int -> Int -> B.Position -> (Maybe Bool, Int)
playOnJittered j a b seed k i = go k
  where
    aSeat = if even seed then First else Second
    go !n p
      | isJust (B.ending p) || n > 300 = done n p
      | otherwise =
          let isA = (B.toMove p == First) == even seed
              lvl = jitterLevel j (jitterSeed seed k i n) (if isA then a else b)
           in case chooseMove lvl (seed * 1000 + n) p of
                Nothing -> done n p
                Just m -> go (n + 1) (foldl (flip B.passUnchecked) p m)
    done n p = (fmap ((== aSeat) . winner) (B.ending p), n - k)
```

1. The type: given the jitter, the two levels `a` and `b`, the seed, the replay point `k`, the replay index `i` and a position, it returns the winner (`Just True` if `a` won, `Nothing` if the game was cut off) and the number of complete moves played.
2. The definition names only six of the seven arguments: `playOnJittered j a b seed k i` *is* the function `go k`, which still waits for the position (partial application, [Appendix B.2](appendix-b-reading-haskell.md#b2-types-and-type-signatures)). `go k` starts the game loop with the move counter at `k`: the moves are numbered from 0 at the first bot move after the opening passes, as in the original game, so the cut-off after 300 moves and the bots' own seeds mean the same as there.
3. `aSeat`: player `a` moves first on even seeds and second on odd ones, the seat rule of every match of the tool (`even` is true for an even number).
4. `go !n p` is the loop, a local recursive function ([Appendix B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)); the `!` makes `n` evaluated at once ([B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)).
5. The first guard: if the game has ended (`isJust` is true when `B.ending p` is a `Just`) or the move counter passed 300, stop.
6. Otherwise, `isA` says whether it is `a`'s turn, from the side to move and the seat rule.
7. `lvl` is the mover's level with its budget jittered for this move by `jitterLevel` (defined just above in the module: it replaces a search level's node budget with `jitterNodes` of it, and leaves other levels unchanged), from the move's own seed: `jitterSeed seed k i n`. The opponent's moves are jittered too.
8. `chooseMove` is the bot's ordinary move choice, with the original game's bot seed `seed * 1000 + n` (the search ignores it).
9. If there is no move, stop; otherwise play the move's passes one by one on the position (here `m` is the move, a list of passes; `foldl (flip B.passUnchecked) p m` applies each pass of `m` in order with the engine's pass function; `flip f x y` is `f y x`) and loop with the counter one higher.
10. `done` reports the winner as "did the winning side sit in `a`'s seat": `winner` gives the side that won an ending, and `(== aSeat) . winner` compares it with `a`'s seat (an operator section composed with a function, [Appendix B.5](appendix-b-reading-haskell.md#b5-applying-functions-operators-and-precedence)); `fmap` reaches inside the `Maybe`, so a game with no ending gives `Nothing`. It also returns the moves played since `k`.

**The result.** The tool was merged with its tests before measurement 2b ran, and it is what produced the profile of section 9.5.3; run on a small match, it gives the behaviour the design asks for (the box below, and Exercise 9.12).

**What it means.** Two parts of the method carry the experimental design. Item 7 of the second reading (the line `lvl = …`) is the controlled variation: only the budgets vary, each within a known band, from a known seed. Step 2 of the method (the replay check) is a strong check that the positions are the real positions of the real lost games: if the engine had changed since the match, the replays would almost surely give another winner or length, and the tool would stop (it compares only those two, so a change that kept both would pass). And because everything is seeded, the measurement is determined by the match file, the flags and the binary: anyone with them can repeat it game for game (the rows may come out in another order, since points are appended as they finish). Exercise 9.12 runs the tool on a match you play yourself in a few seconds.

> [!NOTE]
> **Run it yourself.** Build `bot-tune` as in [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) (`cabal build exe:bot-tune` in the repository root). Then a match of the trap-aware search at 5 000 and at 20 000 nodes per move (`search:N` is that search at N nodes) on 10 seeds takes about 15 seconds on 2 cores, and the lost games of the 20 000-node side can then be replayed from their positions after 10 complete moves:
>
> ```bash
> BT=$(cabal list-bin exe:bot-tune)     # in the repository root
> mkdir -p /tmp/ch9 && cd /tmp/ch9
> $BT tournament t.csv --first 9 --seeds 10 search:5000 search:20000 +RTS -N2 -RTS
> $BT from-positions fp0.csv t.csv --loser search:20000 --losses 2 --ks 10 --games 4 --jitter 0 +RTS -N2 -RTS
> ```
>
> With `--jitter 0` the four games of each replay point are identical: `fp0.csv` holds `search:20000,search:5000,9,10,0,0,45` and the same row for games 1, 2 and 3, then four rows of seed 10 with 49 moves. Each is the original game's own continuation.

## 9.5 Cause profiles: where a bot loses

### 9.5.1 Intuition: rewinding the tape

Rewind a lost game to move 10 and replay it many times with the jitter of section 9.4. If level 5 still wins about as often as from an ordinary position, nothing decisive had happened yet. Do the same at moves 20, 30 and 40, for many lost games, and average: the curve is the **cause profile** of the losses. Where it drops below the ordinary win rate, the losses start; where it drops fastest, most of the damage is done.

Two features of this curve surprise people at first. When the games open with random moves, it does not start at the ordinary win rate, because the lost games were chosen *after* the fact, and games that are lost tend to have started a little worse. And it does not end at zero at the last point measured, because even late in a lost game a few replays go the other way. The next section makes both precise.

### 9.5.2 The mathematics: profile, baseline, gap and cause point

**Definitions.** Let $\mathcal{G}_L$ be a set of $n_L$ lost games of level 5 in a match, and $s_k^g$ the position after $k$ complete moves of game $g$. (Here $k$ counts complete moves, as in the project's notes; it is not the count of games won of chapter 3.) The **cause profile** is the average win chance at each $k$,

$$
\bar\mu(k) = \frac{1}{n_L} \sum_{g \in \mathcal{G}_L} \mu(s_k^g),
$$

estimated by replacing each $\mu$ with its estimate $\hat\mu$ from $G$ jittered replays. A replay point exists only while the game is still running: a lost game that ended before move $k$ has no position after $k$ moves, and the tool skips it, so in practice $\bar\mu(k)$ averages over the lost games that lasted beyond $k$. The **baseline** $p_0$ is level 5's overall win rate in the matchup, over all its games, won and lost. The **gap** at $k$ is $p_0 - \bar\mu(k)$.

**The cause point.** The project's rule, committed before the run, defines the **cause point** $C$ as "the first k at which [level 5]'s win rate is below the baseline by more than 5 points with a 95% interval (bootstrap over losses) wholly below the baseline". "5 points" means 5 percentage points, 0.05 in win rate. The bootstrap draws the lost games with replacement ([section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)), each with all its replay points and replays, because the points of one game are dependent; the game is the cluster.

**Why the profile starts below the baseline.** Let $Y = 1$ if level 5 wins a game and 0 if it loses, with $E[Y] = p_0$, and write $\mu_k = \mu(s_k)$ for the win chance of the game's position after $k$ moves, a random variable over the games of the matchup. Assume two things. First, the game after move $k$ is played by a random process whose law depends only on the position $s_k$ (which includes the side to move and the move count), not on how the game reached it: a *Markov* property. Second, the replays follow that same process. Then the chance of a win given $s_k$ is a function of $s_k$ alone, and it is what the replays measure: $P(Y = 1 \mid s_k) = \mu_k$. (Both facts below use this.) We want the average of $\mu_k$ over the *lost* games, $E[\mu_k \mid Y = 0]$. Write $\mathbb{1}\{\mathcal{A}\}$ for the *indicator* of an event $\mathcal{A}$: 1 if it happens, 0 if not, so $E[\mathbb{1}\{\mathcal{A}\}] = P(\mathcal{A})$; since $Y$ is 0 or 1, $\mathbb{1}\{Y = 0\} = 1 - Y$. By the definition of conditional expectation given an event,

$$
E[\mu_k \mid Y = 0] = \frac{E[\mu_k \,\mathbb{1}\{Y = 0\}]}{P(Y = 0)} = \frac{E[\mu_k (1 - Y)]}{1 - p_0} = \frac{E[\mu_k] - E[\mu_k Y]}{1 - p_0}.
$$

Two facts finish it. First, $E[\mu_k] = E[\,E[Y \mid s_k]\,] = E[Y] = p_0$, by the law of total expectation (the *tower rule*: averaging a conditional average over the condition gives the plain average). Second, condition on the position first: $E[\mu_k Y] = E[\,E[\mu_k Y \mid s_k]\,]$ by the same rule, and given $s_k$ the factor $\mu_k$ is a fixed number, so it comes out of the inner expectation: $E[\mu_k Y \mid s_k] = \mu_k E[Y \mid s_k] = \mu_k^2$. Hence $E[\mu_k Y] = E[\mu_k^2]$. So

$$
E[\mu_k \mid Y = 0] = \frac{p_0 - E[\mu_k^2]}{1 - p_0} = \frac{p_0 - p_0^2 - \mathrm{Var}(\mu_k)}{1 - p_0} = p_0 - \frac{\mathrm{Var}(\mu_k)}{1 - p_0},
$$

using $E[\mu_k^2] = \mathrm{Var}(\mu_k) + p_0^2$. The expected gap at $k$ is therefore

$$
\text{gap}(k) = \frac{\mathrm{Var}(\mu_k)}{1 - p_0}.
$$

Read it carefully. The gap is not a measure of "mistakes": it measures **how much the position after $k$ moves already tells about the result**, the spread of the win chances across games. At the start of a game played from the empty board, every game has the same position, $\mathrm{Var}(\mu_0) = 0$, and the gap is zero. If the game opens with random passes, positions differ from the start, and the lost games, selected by their result, start below the baseline. At the end of the game $\mu$ is 0 or 1, so $\mathrm{Var} = p_0(1 - p_0)$, the variance of $Y$ itself, and the gap is $p_0$: the profile reaches 0. (The derivation averages over *all* lost games. A game that has already ended by move $k$ counts with $\mu_k = 0$; the measured profile leaves such games out, so at large $k$ it lies above the derivation's, and its gap below.) Dividing,

$$
\frac{\text{gap}(k)}{p_0} = \frac{\mathrm{Var}(\mu_k)}{\mathrm{Var}(Y)},
$$

the share of the result's variance that is already settled by move $k$. The profile is a picture of how the uncertainty of the result is resolved along the game. "Settled" includes both kinds of cause: one side's poor moves, and the luck of the opening and of the jitter. (This reading is the book's, derived under the stated assumption; the project's note did not make it.)

**The assumption, and where it fails.** The derivation needs $\mu_k$ to be the win chance of the *real* games given their position. In measurement 2b below, the real games were played by node count *without* jitter, so given its position each real game's result was already fixed: 0 or 1. The replays' win chance $\mu$ is the win chance of a slightly different process, the two bots under jitter. The identity then holds only to the extent that jittered play is a fair model of the variation the games would have had (the clock's, section 9.4.2), and the numbers we derive from it below are model-based readings, not measurements.

> [!TIP]
> **Key idea.** The gap between the baseline and the profile of lost games at move $k$ is the variance of the win chance at move $k$, divided by $1 - p_0$. A cause profile measures when the result gets decided, not who made a mistake.

### 9.5.3 Case study: measurement 2b, where level 5's losses begin

**The question.** In the games level 5 loses, is the loss caused early ($k \le 20$), in the middle game ($20 < k \le 30$) or late ($k > 30$)? The note committed one rule for each answer before any run:

1. **Early** if $C \le 20$: continue the early-game programme, with better training positions (from the empty board) and a stronger judge; an *opening book* (a stored table of good first moves, computed in advance by a deep search) is the first candidate.
2. **Mid-game** if $20 < C \le 30$: train with *labels* (the target values a model is trained to predict, chapter 4) that carry late knowledge back to middle-game positions.
3. **Late** if $C > 30$, or no point meets the bar: stop the early-game programme; the levers are the late game (search speed, and the *endgame solver*, which proves wins once the board is nearly full; [section 1.10](01-games-as-search.md#110-the-endgame-solver)).

**The method.** Measurement 1b moved the operating point, so the run, called **measurement 2b**, used level 5 at 250 000 nodes and took its losses from the 1b match against 500 000 nodes. The briefs that report it give the settings: "From 30 lost games of 250k against 500k, 16 jittered replays per point", with the node budgets of both sides jittered within ±15%, at $k = 0, 10, 20, 30, 40$. The tool of section 9.4.3 was written for it and merged first, with its tests. The run departs from the note's plan in four ways: the note planned 24 replays per point against the 1 000 000-node bot (its update after measurement 1b), and the run used 16 against 500 000; the note's replays were "at the same settings" as the games, which with deterministic bots would repeat each game, and the jitter was added in the tool's design; and the plan's *visibility point* (the first move after which a deep search scores the game as lost for level 5) and its second profile, of about 20 server losses to the phase-aware bot, are not reported. The committed record does not say why, and we report the run as it was made.

**The baseline.** The 250 000 side scored $376 - 250 = 126$ of the 376 counted games against 500 000 (section 9.3.3), so its baseline is $126/376 = 0.3351$ (`worked.py` example 9.7); the briefs write 0.335.

**The result.** Level 5's win rate from the positions of its lost games:

| $k$ (complete moves) | 0 | 10 | 20 | 30 | 40 |
|---|---|---|---|---|---|
| win rate $\hat{\bar\mu}(k)$ | 0.298 | 0.242 | 0.202 | 0.121 | 0.034 |
| gap $0.335 - \hat{\bar\mu}(k)$ | 0.037 | 0.093 | 0.133 | 0.214 | 0.301 |

Figure 9.2 draws the profile.

![The cause profile of measurement 2b against the baseline](figures/09-cause-profile.svg)

*Figure 9.2.* The cause profile of level 5's losses in measurement 2b: its win rate from the positions of 30 lost games after $k$ complete moves (16 jittered replays per point; at each $k$, the games still running), against its overall score of 0.335 in the match. The grey bars are the gaps. Made with `python3 docs/book/tools/examples/ch09.py figures`.

**The verdict.** "The committed rule gives cause point C = 10, 'early'." The gap first exceeds 0.05 at $k = 10$ (0.093, against 0.037 at $k = 0$), and, as the verdict implies, its interval there lies wholly below the baseline. The same 1b match file supplied the losses, so the caution of section 9.3.3 applies here too: its games come from only 60 distinct openings. The per-point intervals and the run's raw file are not on the main line at the book pin; the reports there give only the five win rates, the baseline and the verdict, so from the pinned repository we cannot recompute the interval. They exist on the study's own branch, which was never merged ([chapter 12, section 12.5.3](12-research-method.md#1253-case-study-the-record-of-one-run) tells this as a lesson about records).

**Worked example: reading the profile (`worked.py` example 9.7).**

1. The gaps, from the table: 0.037, 0.093, 0.133, 0.214, 0.301.
2. How much of the gap arises in each stretch, the differences of successive gaps: 0.037, 0.056, 0.040, 0.081, 0.087. That is 0.037 before $k = 0$ (the random opening), then 0.056 from 0 to 10, 0.040 from 10 to 20, 0.081 from 20 to 30 and 0.087 from 30 to 40. The two late stretches together, 0.168, are more than half of 0.301.
3. The share present by $k = 10$: $0.093/0.301 = 0.31$, "about a third", as the project wrote: "Of the 0.30 by which the losses fall below the baseline by k = 40, about 0.09 is gone by k = 10. A perfect opening would recover at most that part, about a third of the gap."
4. The first $k$ with a gap above 0.05 is $k = 10$, the cause point.
5. Under the model-based reading of section 9.5.2: at $k = 0$, $\mathrm{Var}(\mu_0) = 0.037 \times 0.665 = 0.0246$, a standard deviation of 0.157 in the starting win chance created by the four random passes. And the share of the result's variance settled, $\text{gap}(k)/p_0$, is 0.110, 0.278, 0.397, 0.639, 0.899 at $k = 0, 10, 20, 30, 40$. The last two count only the lost games still running at 30 and 40 moves (the record does not say how many there were), so they understate the share settled.

**What it means.** By the committed rule the answer was "early", and the project acted on it as the rule said: the early game was worth work, and an opening study came next ([chapter 0](00-preface-and-the-game.md#04-the-project-in-one-page) sketches it; [chapter 11](11-openings-and-limits.md#111-ceilings-measure-the-best-case-first) tells it). But the profile says more than its rule. The lost games are measurably behind by move 10, yet two thirds of the eventual gap builds up after it, most of it after move 20. "Early" means "the trouble has started", not "the game is decided". The project read it the same way: it ranked the opening work **after** the speed work, because "speed's gain is measured and certain", and it used the profile to bound what the opening could give: at most about 0.09 of a gap of 0.30.

What it does not mean:

- **Not exact.** The original games had no jitter; the profile is the win chance under a model of the clock's variation (section 9.5.2), and the numbers of step 5 hold only under that model.
- **Not where the mistakes are.** It includes the luck of the opening (the 0.037 at $k = 0$ is selection by result) and of the jitter.
- **Not the server's games**, which start from the empty board: "k = 0 in every measurement so far is after 4 random opening passes."
- **Not against other opponents**: the opponent was level 5 with twice the search (section 9.6).
- **Not resolved point by point**: one replay point rests on 16 replays (standard error about 0.11, example 9.6); the precision comes from the 30 games.

> [!NOTE]
> **How this was produced.** Measurements 1 and 1b ran on 14 December 2026 with `bot-tune tournament`, through the project's job runner (`offload`) on the development machine and a home machine, 3 cores each: 48 and 74 minutes for measurement 1, 2.6 and 5.4 hours for measurement 1b. The match files are not in the repository (the note gives their checksums). Measurement 2b ran `bot-tune from-positions` on the 1b file; its output is not on the main line at the pin (it sits on the study's unmerged branch), and on the main line its results are recorded only in the briefs of the next day. The clock probe's logs are committed in `probe/`. No rented machine was used.

## 9.6 Knowledge versus search

### 9.6.1 Intuition: a better map or a longer look

A lost hiker can study a better map or climb higher to see further. A game program has the same two routes to strength: **know more** (a better evaluation of the positions at the end of its search) or **search more** (look further ahead in the same time, by being faster).

To choose, price both in one currency, Elo, with an exchange rate: the Elo of one doubling of the search (section 9.3.3). Knowledge then has a price in doublings, and a cost too: a better evaluation usually takes more time per position, so on a clock it *loses* some search. And the two fail differently: more search finds tactics further ahead, but does not fix a misjudgement the evaluation makes at every leaf. To find such a blind spot you need an opponent that does not share it.

### 9.6.2 The mathematics: pricing knowledge in doublings

**The exchange rate.** [Chapter 10](10-speed-is-strength.md#1012-the-mathematics-elo-per-doubling) models the Elo of a search with budget $\mathcal{B}$ as $R(\mathcal{B}) = R_0 + \Delta_2 \log_2 \mathcal{B}$ over a limited range, so that each doubling adds $\Delta_2$ Elo; measurement 1b gives $\Delta_2 \approx 119$ for level 5 near 250 000 nodes. We use it here only as an exchange rate, with all the cautions chapter 10 gives (it is a local straight line; the gain comes in steps and looked spent above 500 000 nodes).

**Knowledge in doublings.** Let a new evaluation gain $D_K$ Elo over an old one *at the same node budget*. The same gain from search alone needs $D_K/\Delta_2$ doublings, a search $2^{D_K/\Delta_2}$ times larger: by the model, $R(2^{D_K/\Delta_2}\mathcal{B}) - R(\mathcal{B}) = \Delta_2 \log_2 2^{D_K/\Delta_2} = D_K$.

**The cost of knowledge.** If the new evaluation makes each node $\rho > 1$ times as expensive, a search on a clock examines $1/\rho$ times the nodes, which costs $R(\mathcal{B}) - R(\mathcal{B}/\rho) = \Delta_2 \log_2 \rho$ Elo. On a clock, the expected net gain is

$$
D_K - \Delta_2 \log_2 \rho.
$$

Knowledge pays on a clock when $D_K > \Delta_2 \log_2 \rho$, that is, when its gain is larger than the search it costs. The formula assumes that the exchange rate $\Delta_2$ is the same for both evaluations, that is, no interaction between knowledge and search in the sense of section 9.2.2; a better evaluation can change what one more doubling is worth, so this is an approximation.

**Worked example: what the network was worth (`worked.py` example 9.8).** In the project's final tournament of the learned evaluations ([section 5.10](05-neural-networks.md#510-what-the-network-bought)), the released network finished **+106** Elo (+88 to +123) above the first linear learned evaluation by node count, and **+116** (+84 to +151) on the one-second clock. Before training, the project had measured the network's cost per node at 13.26 µs against 11.72 µs for its linear twin, the first linear learned evaluation's weights without the network ([section 5.8](05-neural-networks.md#58-exporting-the-model-and-the-cost-of-a-forward-pass)).

1. The network in doublings: $106/119 = 0.89$, a search $2^{0.89} = 1.85$ times larger.
2. The cost ratio: $\rho = 13.26/11.72 = 1.131$, which costs $119 \log_2 1.131 = 21.2$ Elo on a clock.
3. The expected net gain on a clock: $106 - 21.2 = 84.8$ Elo.

The measured gain on the clock, +116 (+84 to +151), is above this estimate, which lies at the lower end of its interval; the record says the dearer node "cost it nothing measurable". The arithmetic is rough (the exchange rate was measured later, at another budget, and assumes no interaction), but it shows the *order* of the terms: almost one doubling of knowledge for a sixth of a doubling of cost.

### 9.6.3 Case study: the retreat bot as a control, and the choice of the next step

**The question.** Measurement 1b's opponent was level 5 with more search, which "shares `it08`'s blind spots; its wins show what more search finds, not what a different evaluation would." What would show a blind spot? The project's standing check of every new model was a *control match* against a fixed panel of five bots (the guard-only bot, the trap-aware alpha-beta bot, the trap-aware search, the goal-access search and the first linear learned evaluation); none of them "fills its own half early", that is, keeps the ball and its lines in its own half in the opening, which is the plan of the retreat bot (level 3). "A new model with a blind spot for that plan would lose to [the retreat bot] while the 5-bot Elo looks fine." So the project added the retreat bot as a **control opponent** (the project calls it a *probe*): an opponent of a different style, played in every control match and reported apart from the Elo. First it needed a reference: how does the released network do against it?

**The method.** The network at 200 000 nodes against the retreat bot, on the control seeds 3001–3030, both seats: 60 games. The decision rule, committed before the run, for the retreat bot's points $B$ (a game cut off would count a half):

1. **In line with the placement** if $3 \le B \le 18$ ("roughly 150 to 470 Elo below" the network): keep the control opponent, and $B$ becomes the reference.
2. **A blind spot already** if $B > 18$: report it to the owner as a finding against the released level.
3. **Too few wins to read** if $B < 3$.

The expectation, from matches that placed the retreat bot about 300 Elo below the network: an expected score of $1/(1 + 10^{300/400}) \approx 0.15$, "about 9 points of 60". Then each won game was replayed (`bot-tune endings`, a mode that replays games of a match file and records how each ended) to see how it ended. A later *champion* (a model accepted by the training loop, [chapter 6](06-self-play.md#64-the-acceptance-gate-and-the-champion)) is **flagged** for a human to look at if the retreat bot scores at least $B + 6$ against it, a little over two standard deviations at a 15% rate.

**The result.** $B = 8$ of 60, four in each seat, no game cut off. The whole run took about 4 minutes on 3 cores, and the slowest move of the retreat bot 4.8 s. Of the 8 wins, two are **opening gifts**: on two seeds the four random passes left a goal in one move for whoever moved next, and each side won its one-move game there. They stay in $B$, because they are the same for any model. The six real wins all took 50 to 58 moves, against a mean game length of 25; five ended with a goal into the network's net and one with the network stuck on the side line, 6 rows from its own goal line. "That fits the plan the probe was chosen for: [the retreat bot] survives the opening by staying back and wins late, when the field is full." **Verdict: rule 1**, and the reference is $B = 8$: a later champion is flagged at 14 or more.

**Worked example: the control opponent's numbers (`worked.py` example 9.9).**

1. The expected score 300 Elo below is $1/(1 + 10^{0.75}) = 0.151$, so $60 \times 0.151 = 9.06$ expected points, the note's "about 9".
2. The observed $8/60$ corresponds to $400 \log_{10}(52/8)$, which is 325.2 Elo below, the note's "about 325".
3. The flag margin: at a 15% rate, 60 games have a standard deviation of $\sqrt{60 \cdot 0.15 \cdot 0.85} = 2.77$ points, and $6/2.77 = 2.17$ standard deviations.

**What it means.** A control opponent varies the *style* of the opposition, a factor the panel held fixed, so that a weakness invisible to the panel can show. Its first result was reassuring, and suggestive: its real wins are long games won late, like level 5's losses on the server and the late half of measurement 2b's profile. Sixty games with 6 real wins prove nothing.

**Putting the chapter together.** Training ideas: no gain above +35 Elo. More search: about +119 for a doubling. The early game: a cause point at move 10, with at most a third of the gap recoverable there. The brief of the next day concludes: "Measured: twice the nodes is worth +119 Elo … to level 5, more than any training lever tried so far". The project made the search about twice as fast (2.051 times) without changing a single move it plays at a given node count, and a timed match then measured +60 Elo for the release ([chapter 10](10-speed-is-strength.md#1063-case-study-the-release-of-the-faster-level-5)), less than the rule of thumb predicted. The opening work came second, and ended "not proven" ([chapter 11](11-openings-and-limits.md#115-the-verdict-not-proven)). Knowledge was not abandoned; it was priced, and for this bot at this point, search was cheaper.

> [!WARNING]
> **Pitfall: testing only against yourself.** A stronger copy of the same program, or an opponent panel that never plays a certain plan, cannot reveal the blind spots they share. Include at least one opponent of a different style, report it apart if its games would distort the main rating, and fix in advance what result would make you look.

## Key takeaways

- An association in observed data is a causal effect plus a selection bias; a confounder (such as who was playing) can make the bias large. Interventions remove it, and in a simulator the same unit can be played both ways.
- An ablation is a factorial design. When parts interact (retreat helps only with the guard: an interaction of +0.40 in score), "the effect" of a part has no single value, and interactions need more games.
- Measure at the operating point. Measurement 1 priced the wrong budget (75 000 nodes); a cheap probe found the clock's budget near 250 000, where twice the nodes was worth about +119 Elo. Operating points move with the code and the machine. Count the distinct openings, too: here only 60.
- Jittering the node budget within ±15%, from a seed, turns a deterministic bot into a source of controlled, repeatable variation and gives each position a win chance.
- A cause profile's gap at move $k$ is, under a model, the variance of the win chance at $k$ over $1 - p_0$: it shows when the result gets decided, not who erred.
- Level 5's losses were measurably behind by move 10 (cause point 10, "early"; the interval is not in the record), but only about a third of the eventual gap was there.
- Knowledge and search share a currency: the network was worth about 0.89 doublings of search and cost about a sixth of one. A control opponent of another style looks for blind spots that more search cannot show.

## Exercises

### Check yourself

**Exercise 9.1.** In the server's records, level 5's lost games against the phase-aware bot took a median of 60 complete moves and its wins 28. Does this show that long games cause level 5 to lose?

<details><summary>Answer</summary>

No. It is an association. A third variable, such as how balanced or blocked the position is, can make a game both long and more likely to be lost, and the records were not produced by assigning game lengths. The data also do not say *when* the lost games went wrong: a long game may have been decided early and finished late.

</details>

**Exercise 9.2.** Why could measurement 1 compare 75 000, 150 000 and 300 000 nodes without any selection bias, while comparing level 5's deep and shallow searches on the server would have one?

<details><summary>Answer</summary>

In measurement 1 the experimenter set the budget ($\mathrm{do}(T = t)$) on the same openings, both seats, so the budget is independent of everything about the games. On the server, the depth a search reaches on the clock depends on the position: simple positions are searched deeper. Comparing results by observed depth would mix the effect of depth with the effect of the kind of position.

</details>

**Exercise 9.3.** A replay of a lost game by node count, with jitter 0, is played 16 times from the position after 10 moves. What win rate does it show, and why is that useless for a cause profile?

<details><summary>Answer</summary>

0 of 16: the bots are deterministic, so each replay is the original game's own continuation, which was lost. Every point of every lost game would show 0, and the "cause" would always be move 0. Jitter supplies the variation that gives a position a win chance between 0 and 1.

</details>

**Exercise 9.4.** Measurement 2b's profile at $k = 0$ is 0.298, below the baseline 0.335, even though no move has been played by the bots. Is this a sign of a mistake by level 5?

<details><summary>Answer</summary>

No. The $k = 0$ position comes after four random opening passes, so positions differ from game to game, and the lost games were selected by their result: on average they started from slightly worse positions. Section 9.5.2 shows the gap at $k$ equals $\mathrm{Var}(\mu_k)/(1 - p_0)$; at $k = 0$ it measures the spread the random opening creates. From the empty board it would be 0.

</details>

**Exercise 9.5.** The 1 000 000- and 500 000-node budgets scored +121 and +119 against 250 000. Why can the project not conclude from these two numbers alone, with their intervals, that 1 000 000 nodes are no stronger than 500 000?

<details><summary>Answer</summary>

The two bots never played each other: each rating is a difference against the same anchor. Their difference, +2, needs its own interval, computed from the same bootstrap resamples so that the noise they share through the anchor cancels (section 3.5.3); the note did not compute it, and the two separate intervals (+81 … +162 and +83 … +162) do not show it. A head-to-head match would measure it directly. "The gain looks spent" is an observation beyond the rules, a hypothesis for a later match.

</details>

**Exercise 9.6.** Why did the project add the retreat bot as a control opponent rather than simply play the released network against a stronger version of itself?

<details><summary>Answer</summary>

A stronger version of the same network shares its evaluation and so its blind spots; its wins show what more search finds. The retreat bot plays a plan (fill your own half early, win late) that no bot of the control panel plays, so it can reveal a weakness of the evaluation that the panel's Elo would hide.

</details>

### Pen and paper

**Exercise 9.7.** (a) Derive, step by step, the identity $E[\mu_k \mid Y = 0] = p_0 - \mathrm{Var}(\mu_k)/(1 - p_0)$ of section 9.5.2, stating where you use the law of total probability and where you condition on the position. (b) Derive the analogous formula for the *won* games, $E[\mu_k \mid Y = 1]$. (c) Using measurement 2b's gap at $k = 20$, compute $\mathrm{Var}(\mu_{20})$ and the expected profile of the *won* games at $k = 20$ under the same assumption. (d) Which assumption of the derivation is most doubtful for measurement 2b, and in which direction would its failure move the profile?

**Exercise 9.8.** The control opponent's rule called $3 \le B \le 18$ of 60 games "roughly 150 to 470 Elo below" the network. (a) Compute the Elo differences that 18 of 60 and 3 of 60 correspond to. Which end of the note's range is accurate, and which is not? (b) With the reference $B = 8$, a later champion is flagged at 14 or more. If a new champion is exactly as strong against the retreat bot as the released network ($p = 8/60$), what is the probability of a flag, by the normal approximation? (c) Two of the 8 wins were one-move games after the random opening. Recompute the Elo difference without the two seeds that gave them (4 games). Does the verdict change?

**Exercise 9.9.** For the retreat ablation of section 9.2.2: (a) Compute the guard's effect averaged over the two evaluations (its "main effect"), and explain why this number describes no real bot. (b) Suppose the cell "progress without the guard" had been played on 20 games instead of assumed, and gave 10 of 20. Recompute the interaction's standard error. (c) How many games per cell (the same for all four) would make the standard error of an interaction of this size 0.10?

**Exercise 9.10.** Measurement 1's note expected "an Elo interval of roughly ±45 near an even score" for 400 games per pair. (a) Using the delta method of [section 3.6](03-measuring-strength.md#36-sample-size-and-the-resolution-of-a-match), compute the half-width for 380 independent games at a score of 0.5316. (b) Compare it with the measured interval of the 150 000-node bot, −16 … +61. (c) Give two reasons why a bootstrap over seeds can be wider or narrower than the formula for independent games.

### With the code

**Exercise 9.11.** The clock probe's logs and script are committed. (a) Run

```bash
python3 .ai/specs/research/2026-12-14-where-it08-loses/probe/analyse.py .ai/specs/research/2026-12-14-where-it08-loses/probe/clock/*.csv
```

and check that it prints the note's table (`probe/analyse.out`). (b) Copy the script, change its list of budgets (the tuple in the line `for N in (75_000, …):` near its end) to `(200_000, 225_000, 250_000, 275_000, 300_000, 450_000, 600_000, 1_200_000)`, and run it again. At which budget do "shallower" and "deeper" balance? (c) Explain in two sentences why the median of the played iteration's nodes (100 808) is not the equivalent budget. (Runs in under a second; no build needed.)

**Exercise 9.12.** Build `bot-tune` as in [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine) (`cabal build exe:bot-tune` in the repository root). Set `BT` in the repository root, then, in an empty directory, play a small match of the trap-aware search at 5 000 and 20 000 nodes and replay its lost games, as in the "Run it yourself" box of section 9.4.3:

```bash
BT=$(cabal list-bin exe:bot-tune)     # in the repository root
mkdir -p /tmp/ch9 && cd /tmp/ch9
$BT tournament t.csv --first 9 --seeds 10 search:5000 search:20000 +RTS -N2 -RTS
$BT elo t.csv --anchor search:5000 --boot 200
$BT from-positions fp0.csv t.csv --loser search:20000 --losses 2 --ks 10 --games 4 --jitter 0 +RTS -N2 -RTS
$BT from-positions fp.csv t.csv --loser search:20000 --losses 4 --ks 0,10,20,30 --games 8 --jitter 0.15 +RTS -N2 -RTS
```

(a) What does `fp0.csv` show, and why? (b) From `fp.csv`, compute the profile (the mean result by $k$) and the baseline of `search:20000` in `t.csv`. (c) Why is this profile, unlike measurement 2b's, nearly useless for finding a cause point? (About 1 minute on 2 cores.)

**Exercise 9.13.** The retreat-bot probe's match file is committed: `.ai/specs/research/2026-12-13-ab-retreat-probe/it08-probes.csv` (columns `a,b,seed,first,winner,moves,…`; `winner` holds the winning bot's id, and the retreat bot's id in the file is `ab-retreat:4`). Write a short Python script (standard library only) that prints (a) the number of games and the mean game length, (b) the lengths of the games the retreat bot won, sorted, and (c) the network's score and the Elo difference it implies. Compare with the note's "mean game length of 25" and "six real wins … 50 to 58 moves".

## Sources

| Claim | Source |
|---|---|
| The note's origin; rules committed first | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:1-5` |
| The review's five findings (185 games, 144 and 41, medians 28 and 60; seals; 0.107, 0.075–0.131; the judge; training positions) | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:9-15` |
| "Near a coin … largely right"; visible versus caused | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:17` |
| No training lever above +35; the bar | `.ai/specs/briefs/2026-12-15-faster-search.md:5`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:21` |
| Unequal players; +400 and 0 | `.ai/specs/research/2026-12-13-search-score-step0/README.md:149-151` |
| Baseline 0.78 planned | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:39` |
| The ablation cells, head to head 14 of 20, seeds not recorded | `docs/engine.md:193`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:61-63` |
| Retreat bot 15 of 20, seeds 1–20 (†); tactics 42 and 2 | `docs/engine.md:184`, `docs/engine.md:192`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:8`, `.ai/specs/research/2026-11-30-bot-tournament/history.md:54` |
| Measurement 1: design, rules, script | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:21-29`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:43-51`, `.ai/specs/research/2026-12-14-where-it08-loses/m1.sh:8-10` |
| Measurement 1: results, times, verdict, observations | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:80-97` |
| The clock probe | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:99-107`, `.ai/specs/research/2026-12-14-where-it08-loses/probe/analyse.out:1-15` |
| Measurement 1b: design, results, verdict, "spent by about 500k" | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:109-133`, `.ai/specs/research/2026-12-14-where-it08-loses/m1b.sh:8-10` |
| Known limits | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:59-64` |
| About 500k after the speed programme, estimated | `.ai/specs/research/2026-12-16-opening-clock4/README.md:14`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:36-45` |
| The same 60 openings | derived: cabal repl at the pin (box in section 9.3.3) |
| Measurement 2's plan and rules | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:31-41`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:53-57` |
| The tool `from-positions` | `tune/Main.hs:26`, `tune/Main.hs:102-115`, `tune/Main.hs:375`, `src/PaperSoccer/FromPositions.hs:3-16`, `src/PaperSoccer/FromPositions.hs:91-107`, `src/PaperSoccer/FromPositions.hs:187-196`, `src/PaperSoccer/FromPositions.hs:211-213`, `docs/engine.md:21` |
| The replay check; move numbering | `src/PaperSoccer/SelfPlay.hs:680-689`, `src/PaperSoccer/SelfPlay.hs:712-720` |
| The excerpts | `src/PaperSoccer/FromPositions.hs:63-73`, `src/PaperSoccer/FromPositions.hs:121-133` |
| Measurement 2b: settings, profile, baseline, verdict, "about a third", jitter | `.ai/specs/briefs/2026-12-15-opening-book.md:5`, `.ai/specs/briefs/2026-12-15-opening-book.md:13-15`, `.ai/specs/briefs/2026-12-15-opening-book.md:26`, `.ai/specs/briefs/2026-12-15-opening-book.md:65`, `.ai/specs/research/2026-12-15-opening-ceiling/README.md:9` |
| 2b ranks after speed; "+119 … more than any training lever" | `.ai/specs/briefs/2026-12-15-faster-search.md:5`, `.ai/specs/briefs/2026-12-15-faster-search.md:15` |
| Network: +106, +116; 13.26 and 11.72 µs; "nothing measurable" | `.ai/specs/research/2026-12-learned-eval/README.md:472-476`, `.ai/specs/research/2026-12-learned-eval/README.md:619`, `.ai/specs/research/2026-12-learned-eval/README.md:635` |
| The control opponent: panel, rule, expectation, result, games | `.ai/specs/research/2026-12-13-ab-retreat-probe/README.md:5-9`, `.ai/specs/research/2026-12-13-ab-retreat-probe/README.md:19-37`, `.ai/specs/research/2026-12-13-ab-retreat-probe/README.md:47-74`, `.ai/specs/research/2026-12-13-ab-retreat-probe/it08-probes-won.csv:1-9` |
| The release: 2.051×, same moves by node count, +60 | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:12`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:69`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:76`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:90` |
| Every computed number (examples 9.1–9.9) | derived: worked.py |
