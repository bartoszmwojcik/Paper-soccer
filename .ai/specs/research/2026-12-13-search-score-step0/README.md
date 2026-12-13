# Step 0: is the teacher sharper early?

Research note for #218 (epic #213, E39), stage 1 step 0 of the brief `.ai/specs/briefs/2026-12-13-search-score-labels.md`. Nothing in the engine's play, the model format or `PaperSoccer.Features` changes; level 5 stays `it08`.

The sections up to **Decision rule** were committed before any run. **Results** was added after the runs.

## Question

#205 (`.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md`, "Follow-up: are early positions decided?") showed that early positions are decided (playout spread tau 0.158), yet A128, the 15-feature MLP of #204, predicts about a coin there: a mean distance from 50% of 0.020 and a correlation of 0.46 with the playout win rate.

Stage 1 would replace game-result labels with the scores of a deeper search. That only helps if the deeper search is itself sharper on early positions than the models trained on game results. Step 0 asks: is `it08`, searching each position at 200 000 or 1 000 000 nodes, sharper there than A128?

## Method

- **Positions.** #205's 150 playout positions, unchanged: `early/positions.txt` of the #205 note (100 `early`, k 0–19, and 50 `late`, k 30–44). Each line `seed,k,group` names the position before the k-th searched move of a self-play game of data iterations 7 and 8, replayed with `it06` at 10 000 nodes and 4 random complete moves (`learn/runs/mlp-a/models/it06.json`, the same bytes as #205's `models/it06.json`).
- **Win rates.** #205's `early/playouts.csv`: per position the win rate of the side to move over its 24 `BotFirst` playouts (it06 at 10 000 nodes against itself, 0.1 noise). They are not played again.
- **Teacher.** `bot-tune score` (#217): the search of `it08` (`learn/runs/mlp-a/models/it08.json`, the released level-5 model) at **200 000** and at **1 000 000** nodes, the options of level 5's search. Per position: the root score for the side to move and `p = sigmoid(score / 1000)`; a forced win or loss gives exactly 1 or 0. Each position is searched with an empty transposition table.
- **Measures** (`learn/early_positions.py teacher`), per depth and per group:
  - the Pearson correlation of `p` with the win rate;
  - the mean distance of `p` from 50%, `mean |p − 0.5|`;
  - 95% intervals by a bootstrap over positions (2 000 resamples), reported only;
  - the number of forced positions, and both measures without them, reported only.
- **Comparison.** A128's numbers on the same positions, from #205's `early/report.json`: early correlation 0.4622, early mean distance 0.0200 (late: 0.5816 and 0.1858).
- **Compute.** Through `offload` (prodesk1 or a home machine), 3 cores; about 7 + 35 core-minutes at about 75 000 nodes/s per core. No pod, so `learn/runpod-hours.csv` gains no rows.

## Decision rule

Committed before the runs.

- A depth **passes** when, on the **early** group, both hold:
  - its correlation with the playout win rate is **above A128's** (0.4622), and
  - its mean distance from 50% is **above A128's** (0.0200).
- The comparison uses the point estimates, as the brief states the rule. The intervals are reported so the reader can judge the margin.
- Forced positions count as scored (1 or 0): the labels of stage 1 would use them that way too.
- **Pass:** bulk labelling (phase 2, E40) uses the **cheapest passing depth**.
- **Stop:** if neither depth passes, stage 1 stops here. E40–E42 are not started; playout-result labels are the alternative, and they need their own decision.

## Known limits

- **Off-policy.** The positions come from games of the 15-feature bot (it06); the win rates are those of it06 at 10 000 nodes under 0.1 noise. A teacher that agrees with them agrees with that player's outcomes, not with perfect play.
- **The teacher's blind spots.** A deeper search fixes tactics, not `it08`'s strategic view; step 0 cannot see what both the teacher and the playouts miss.
- **Small sample.** 100 early positions: the correlation's interval is wide (A128's ran from 0.18 to 0.63).
- **Teacher and win rates are related.** `it08` was trained on games of it06's era, and the playouts are played by it06: some agreement comes from the shared lineage, not from sharpness alone.

## Results

Run on 2026-12-13 through `offload` on hp-g6 (a home machine; prodesk1 was busy), 3 cores, 12 minutes wall in all (200k: 61 s of scoring, 1M: 231 s, the rest replaying the 150 games). No pod: `learn/runpod-hours.csv` gains no rows. Raw outputs in this folder: `score-200k.csv`, `score-1m.csv`, `step0.log` (with the sha256 of the binary, the models and the inputs), `report.json` (`early_positions.py teacher`), and `a128-sample.npz` (#205's A128 predictions per position, copied from that run's `early/sample.npz`, for the reported-only comparison).

### The rule's measures

| | early: correlation | early: mean distance from 50% | late: correlation | late: mean distance | passes |
|---|---|---|---|---|---|
| A128 (#205) | 0.462 (0.18 to 0.63) | 0.020 | 0.582 | 0.186 | — |
| it08 at 200 000 nodes | **0.649** (0.44 to 0.77) | **0.047** (0.023 to 0.072) | 0.857 | 0.275 | **yes** |
| it08 at 1 000 000 nodes | **0.652** (0.44 to 0.77) | **0.046** (0.024 to 0.072) | 0.858 | 0.278 | **yes** |

Mean nodes to the last finished iteration: about 78 000 at a 200k budget and 450 000 at a 1M budget, early (the iteration cut off by the budget is not counted).

**Verdict by the rule: pass. Bulk labelling uses 200 000 nodes, the cheapest passing depth.** 1M nodes adds nothing over 200k here.

### Reported only: where the margin comes from

The search proves a forced result in **7 of the 100 early positions** (16 of the 50 late), the same ones at both depths. Six of the seven are at k = 0: the four random complete moves of the opening handed the side to move a forced win. All seven are forced wins; the playouts agree (win rate 1.00 for six, 0.83 for the seventh). A128 gives them 0.49 to 0.68.

Without those positions, on the same subset:

| | early (93 positions): correlation | early: mean distance | late (34): correlation | late: mean distance |
|---|---|---|---|---|
| A128 | 0.026 | 0.014 | 0.535 | 0.168 |
| it08 at 200 000 nodes | 0.084 | 0.012 | 0.665 | 0.170 |
| it08 at 1 000 000 nodes | 0.118 | 0.012 | 0.668 | 0.173 |

What this means:

- **A128's own 0.46 early came almost entirely from these seven positions.** On the other 93, neither A128 nor the teacher tracks the playout win rate: both are about a coin.
- **The teacher's early margin is tactical.** It sees the forced wins that the models trained on game results miss; on open early positions it is not sharper than A128 (mean distance 0.012 against 0.014).
- **Late, the teacher is sharper on open positions too**: correlation 0.67 against 0.54, at about the same mean distance.
- So the early signal #205 found (tau 0.158) is, apart from forced wins, still not visible to the 15-feature evaluation even at 1M nodes of search. Search-score labels can teach the network what search finds (forced results, and late positions); they are unlikely to fix the coin-like early predictions on open positions.

These numbers are reported only; the rule above decides. They bear on what stage 1 can be expected to gain, and the owner may weigh them before E40.

## Reproduce

```sh
# job directory: bot-tune, it06.json, it08.json, positions.txt and step0.sh (this folder)
ssh prodesk1-claude 'cd <job dir> && ~/offload/bin/offload --cpu 3 --mem 2G --est 20m -- ./step0.sh'
python3 learn/early_positions.py teacher \
  .ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/playouts.csv \
  .ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/report.json \
  200000=.ai/specs/research/2026-12-13-search-score-step0/score-200k.csv \
  1000000=.ai/specs/research/2026-12-13-search-score-step0/score-1m.csv \
  --sample .ai/specs/research/2026-12-13-search-score-step0/a128-sample.npz \
  --json .ai/specs/research/2026-12-13-search-score-step0/report.json
```

## Follow-up: four cheap next steps

Added on 2026-12-13, after the owner read the results. They asked how Stockfish and AlphaZero learn the early game, and then for the four cheapest ideas to be worked out, with their questions answered. Nothing below has been run. Each step needs its own decision rule, committed before its results.

Facts these steps rely on:

- **A did not overfit in #204; B and C did.** The 15-feature MLP's validation log-loss went 0.6290 (epoch 10) → 0.6278 (epoch 20) → 0.6267 (epoch 30), still improving slowly (`validation-curves.csv` of #204). The overfitting (0.631 → 0.683) was the node-matrix models B and C, with about 300 inputs. For today's model the limit is the signal in the labels, not memorising.
- **Far more games exist than `it08` saw.** `it08` trained on one window: 13 816 games, 557 749 rows. The `mlp-a` run has 23 data iterations of about 4 600 kept games each: about 106 000 games and 4.3 million rows (`~/learn-e34/learn/runs/mlp-a/data/`, 65 MB). `mlp-b` adds 10 more iterations, about 46 000 games. Every row already holds the 15 features, the seal state and the result.
- **A replay costs about 70 minutes per 5 000 games on 3 cores** (#204's `replay.log`). It is needed only for something the rows do not hold: other inputs, or the sibling moves.
- **Playouts cost about 100 games per core-minute** (#205: 7 200 games in about 70 minutes on 3 cores).
- **The search uses only the order of leaf scores.** Alpha-beta picks the same move under any strictly increasing transform of the leaf evaluation. The exception is the few places where the search uses a score's size, such as mate scores. So a coin-like *absolute* value early does not by itself make the bot play badly; a wrong *order* does.

### 1. Measure move ranking, not calibration

**Do we need an exact evaluation of a position?** No. Ranking asks only which of two moves from the same position is better: the sign of a difference, not a value. An evaluation that is shifted or rescaled, or that gives every early position about 50%, can still rank the moves from a position perfectly. This is also what the search needs, by the fact above. What we need is a *truth* for the order, and the playouts give it: a child position's win rate over its playouts.

**How:**

- **Data available now:** each of #205's 150 positions has two children with playouts: the bot's move (`BotFirst`) and one random safe move (`RandomFirst`), 24 playouts each. For each pair, compare the order of `it08`'s scores of the two children (the static evaluation, and the search at 10 000 and 200 000 nodes, from the mover's view) with the order of their win rates.
- **Why that is not enough early:** the early first-move value is only +0.062, while the noise of one pair's difference is about ±0.14 (24 + 24 playouts). Most early pairs cannot be told apart, so this would measure noise.
- **A proper ranking set:**
  - 50 early positions from #205's sample, each with 6 children: the bot's move plus 5 random safe moves, each drawn with its own fixed seed (a small generalisation of `playout`'s `RandomFirst` arm);
  - 48 playouts per child: 14 400 games, about 2.5 hours on 3 cores through `offload`.
  - **Measure:** per position, Kendall's tau between the children's scores and their win rates, averaged over positions, for the static `it08`, `it08` at 10k, and `it08` at 200k.
  - **Noise ceiling:** the same tau between two random halves of the playouts. It is the best any evaluator can reach with this many playouts.
- **Reading:**
  - If `it08` ranks early children close to the ceiling, the coin-like value is not the bottleneck. Early strength must then come from search depth or from the late game, and steps 2–4 matter less for the opening.
  - If it ranks well below the ceiling while the deep search ranks near it, the evaluation is the bottleneck early. Steps 2–4 are then worth their cost.
- **Cost:** a small code change (`--arms N` for `bot-tune playouts`, and child scores in `bot-tune score`) and about 2.5 hours of CPU. No training.

### 2. More data, not fewer positions per game

**Do we simply need more data? Can we take it from the existing games?** Yes to both, for today's model. "One position per game" is AlphaGo's remedy for a high-capacity network that memorises correlated positions. Here that is the node-matrix models (stage 2). For A, which did not overfit, it would cut the data about 40-fold and could only hurt.

- **Why more games should help the early game:**
  - An early row's label is a 0/1 result with a variance of about 0.25. The early positions' true spread is only tau² ≈ 0.16² ≈ 0.025, so each early row carries about a tenth of a "clean" label.
  - The estimation noise falls with the square root of the number of games: 8× the games is about 2.8× less noise.
  - This is the brief's A-long question asked about data instead of epochs: "A-more".
- **What is on disk:** about 106 000 `mlp-a` games and 46 000 `mlp-b` games, with features. No replay is needed and no new games are played.
- **Caveats:**
  - The games come from different champions: it00/it01 were weaker; it06, it08, it10 and it16 played later iterations. Older games may teach weaker play, so fit two variants: iterations 3–22 (champions it01 onwards), and 6–22.
  - Duplicate games are removed, as in #204.
  - The test set stays the held-out tenth of iterations 6–8, so the result is comparable with `it08` and A128.
- **Measure:** test log-loss overall and by phase (`early_positions.py phases`), the #205 early correlation and mean distance, and step 1's ranking tau, against A trained on the `it08` window.
- **Cost:** fits only, hours of CPU on prodesk1 or through `offload`. Then control matches only if the offline numbers move.

#### Games of other bots, and `ab-retreat` as a control bot

The owner asked whether games of other bots should be added, and proposed `ab-retreat` as a control bot.

**Other bots' games as training data: their positions yes, their results with care.**

- **Gain:** positions the self-play never reaches, from other styles. `ab-retreat` "wins by filling its own half early" (`docs/engine.md`); the learned bots never play that way, so `it08` has never been trained on such positions. Mixed data sources are standard: AlphaGo started from human games, and Stockfish trains on Leela's games.
- **Risk:** a game result between unequal players says more about *who* played than about the position.
  - `it08` is about +400 Elo in the E34 tournament and `ab-guard:4` is 0, so `it08` wins almost every such game from any position.
  - A model trained on those results would learn "the learned bot's side wins", not what the position is worth.
- **Safe use:** take the **positions** from other bots' games, but give them labels that do not depend on the opponent. Two options:
  - play them out learned bot against learned bot (the playout-result labels this note names as the alternative);
  - score them with the teacher (`bot-tune score`).
- Results of games between bots of about equal strength are usable as they are.
- **Where the games are:**
  - The tournament files (`.ai/specs/research/2026-11-30-bot-tournament/`, E33, E34) store each game's seed and result, not its moves. But every game replays exactly from its levels and seed: `check.csv`'s replay test checks this.
  - So positions cost a replay at the game's original speed. The depth-4 alpha-beta bots are slow late in a game: `ab-retreat:4` took up to 20 s per move.
  - New `ab-retreat` games against the learned bot can be played the same way, at about the cost of a control match.
- **Human games:** the server has saved 239 games (`~/ps/data/entries`). That is far too few for training, but a useful test set: positions people actually reach.
- **Order:** this is a variant of step 2, after the free 150 000 self-play games. Run first "A-more" on self-play only, then "A-more plus other bots' positions" with relabelled targets, so each change is measured on its own.

**`ab-retreat` as a control bot: worth adding, as a style probe, reported apart.**

- **For:** a style the rest of the panel does not have. Today's panel is `ab-guard:4`, `ab-trap:4`, `search:200000`, `search-access:200000` and `search-learned-g3:200000`: no bot fills its own half early. A new model with a blind spot for that plan would lose unexpectedly to `ab-retreat` while the 5-bot Elo looks fine. Detecting that is what a control bot is for (spec L3: "the control matches on a fixed panel catch this").
- **Against, as an Elo anchor:**
  - It was not in the tournament. Placed from its matches, it sits roughly with `search:200000` (+107) and below `ab-phase:4` (+181): `strong` won 23 of 40 against it, and `ab-phase:4` won 85 of 100.
  - That is about 300 Elo below `it08`, so a 60-game control match would show only a handful of its wins. It would add little precision to the Elo estimate.
  - It is also slow late in a game (up to 20 s per move at depth 4).
- **Recommendation:**
  - Add `ab-retreat:4` as a sixth opponent in control matches, on the same seeds (3001–3030), but **report it apart**: its score, and the games it won with their length and where the ball was. Keep the 5-bot Elo as before, so it stays comparable with `it08`'s +403 and every earlier control curve.
  - Promote it to the Elo panel only by a separate decision, after it has been placed in a tournament fit.
  - Either way, its own games give the style positions for the data variant above.

### 3. Extra targets: can a feature also be a target?

**Yes, but not the same feature at the same moment.** A feature is already an input, so predicting its current value is trivial: the network would copy it. Its **future** value is a real target. The owner's rule of thumb, "minimise the access to my own goal, always keep an access to the opponent's goal", becomes a pair of targets:

- `k_own` and `k_attacked` (the goal-access counts of `docs/learned-features.md`) for the same side **h complete moves later** (h = 2 and 6, say). Rows alternate sides, so the same side's row 2h later holds them.
- The network must then learn which configurations *lead to* losing access to one's own goal or keeping it to the opponent's. That is the owner's strategy, learned rather than hand-weighted. Today's inputs only describe the access *now*.

Other free targets from the same rows:

- **moves left** to the end of the game (the row's place in its game, as `early_positions.py` already computes);
- **the seal state h moves later** (a goal sealed or not).

How the game ended (a goal, an own goal, or a stuck player) is not in the rows and would need a replay, so it comes later if at all.

**How it stays within the brief:** one shared hidden layer (64 units) feeds the value output and the extra outputs. The loss is the value loss plus λ times the extra losses, so the extra targets shape what the hidden layer learns. At play time only the value output is used: the extra outputs are dropped at export. The model file, the leaf cost and the engine stay unchanged.

**Cost:** a training-side change in `train_mlp.py` (extra outputs and λ), with tests in `learn/test_train_mlp.py`, and fits on the existing rows. It combines naturally with step 2's data.

### 4. A ranking target from the search: how it differs from step 1

**Step 1 is a thermometer; step 4 is a medicine.**

- Step 1 *measures* whether the current evaluation orders sibling moves correctly, against playout truth, on 50 positions. Nothing is trained.
- Step 4 *trains* the evaluation to order them correctly, on hundreds of thousands of positions, with a new loss.

They share the idea (the order of the children) and the metric: step 1's tau is how step 4 would be judged.

**How step 4 works:**

- For a training position with complete moves c₁…cₙ, the network scores each child from the mover's view: sᵢ = −v(cᵢ), since in the child the opponent is to move.
- A softmax over the sᵢ turns them into a distribution over moves. The loss is −log of the probability of the move m* the search actually played. It pushes the chosen move's score above its siblings'.
- This is AlphaZero's policy target, expressed through the value network itself.

**Why it carries more signal than results or scores:**

- Every position has its own target: the move chosen *there*. One game result is shared by about 40 positions.
- A choice among n moves carries up to log₂ n bits, against less than one bit per game for the result.
- Above all, it does not need the teacher's *score* to be sharp. Step 0 showed that the 200k search's score on open early positions is about 50%, yet that search still prefers one move over the others. Its preference is information that a score label throws away.

**Where the target comes from:**

- In every stored game, each move after the 4 random ones is the search's own choice (the champion at 10 000 nodes). The chosen child is the next row's position. So the target exists for free in all 150 000 games.
- The siblings need a replay: `completeMoves`, a sample of about 16 siblings per position, and their features. That is about 70 minutes per 5 000 games on 3 cores, plus the sibling features.
- **Teacher:**
  - Learning from the 10k choices imitates a 10k search. That is weaker than level 5's play, so the gain may be in sharpening the evaluation, not in exceeding the teacher.
  - To aim higher, label a subsample with the **200k teacher's choice**: `bot-tune score` already runs that search, and its best move is one field away.
- **Combined loss:** game-result loss plus μ times the ranking loss, so the value stays calibrated for the leaves.

**Cost:** a replay mode for siblings (like `matrixrows`), a ranking loss in `train_mlp.py`, and fits. This is the most work of the four, so it is worth doing only if step 1 shows a ranking gap.

### Suggested order

1. **Step 1:** about 2.5 hours of CPU and a small code change. It tells whether the evaluation is the early bottleneck at all.
2. **Step 2:** fits only, on data already on disk.
3. **Step 3:** a training change, on the same data.
4. **Step 4:** a replay and a new loss, only if step 1 shows a ranking gap.

Steps 2 and 3 can run alongside step 1, since they need no new games.
