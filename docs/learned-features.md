# The features of the learned evaluation — cheat sheet and details

As of 2026-12-11. This covers the leaf evaluation of the `search-learned-*` bots: G3, `it24` and the MLP of level 5. The weights quoted come from the model files in the repository; the sources are listed at the end. Module layout and history: [`engine.md`](engine.md), section "E29: the learned evaluation".

---

## 1. Cheat sheet

The model sees a position only through **15 numbers** (features), computed for the **side to move**, plus the **seal state**. It never sees the board itself.

| # | feature | group | what it measures (for the side to move) | range |
|---|---|---|---|---|
| 1 | `progress` | E08 | how far the ball is from the own goal line towards the attacked one; 0 = the middle | −L … +L |
| 2 | `centre` | E08 | minus the ball's distance from the middle column | −W/2 … 0 |
| 3 | `mobility` | E08 | free directions at the ball | 0 … 8 |
| 4 | `reply_best` | E08 | the best "progress" among the points the move can end on (after bounces) | 0 … L |
| 5 | `reply_average` | E08 | the average progress of those points (×4) | 0 … 4L |
| 6 | `few_replies` | E08 | stuck risk: how many end points short of 3 | 0 … 3 |
| 7 | `all_own_half` | E08 | 1 when every end point lies in the own half | 0 / 1 |
| 8 | `own_goal_density` | E08 | occupied points within ±2 rows of the own goal line | 0 … ~45 |
| 9 | `their_goal_density` | E08 | the same at the opponent's goal | 0 … ~45 |
| 10 | `k_own` | goal access | edge-disjoint paths to the **own** goal (0 = sealed) | 0 … 3 |
| 11 | `k_attacked` | goal access | edge-disjoint paths to the **attacked** goal | 0 … 3 |
| 12 | `d_own` | goal access | the shortest path in passes to the own goal; 0 when sealed | 0 … 20 |
| 13 | `d_attacked` | goal access | the same for the attacked goal | 0 … 20 |
| 14 | `space` | endgame | undrawn segments the ball can still reach | 0 … 255 |
| 15 | `space_parity` | endgame | `space` mod 2 | 0 / 1 |
| — | **seal state** | — | which goal is sealed: `neither` / `own` / `attacked` / `both`; not a feature, it picks the weight set | 4 states |

L is the pitch length (8 on 10×8), W its width (10). The seal state follows from `k_own == 0` and `k_attacked == 0`.

**The two facts that matter most when asking which features are redundant:**
- ⚠️ **`mobility` is dead.** It is constant in the training rows, so every model gives it weight **0** (section 7).
- ⚠️ **`space` sits at its cap of 255 through the opening and middle game.** It only says something in the endgame.

---

## 2. How the features reach the model (overview)

```
position ──► featureVector ──► (seal state s, x = 15 numbers)
                                        │
             z = b_s + w_s · x     ◄────┤  linear part: 4 weight sets, one per seal state
               +  net(x, s)        ◄────┘  MLP 19 → 64 → 1 (ReLU), E34 models only
                                        │
             win chance = σ(z),  leaf score = round(1000 · z), clamped to ±100 000
```

- **The seal state** (spec F2) splits positions into four kinds, each with its own weights and bias. The linear model is linear within a state and piecewise across states. The bias of the `neither` set takes the old `tempo` feature (F3).
- **The linear part** gives each feature a fixed, additive effect.
- **The network** (E34) gets the same 15 raw features plus the seal state one-hot (19 inputs). It learns only a correction to the linear part: interactions and thresholds a sum cannot express. A network whose output layer is zero is exactly a linear model.
- **Labels are game results.** Every self-play position is labelled with the result of its game (1 / 0 / 0.5). The signal is noisy: G3's held-out log-loss is 0.639, against 0.693 for a coin toss.
- **Rows are taken at the start of a move,** where the side to move begins its complete move. This matters for `mobility` (section 7).

---

## 3. The E08 group: features 1–9, from the hand-made evaluation of `strong`

They come from `PaperSoccer.Eval.features` (E08). `strong`'s hand-made evaluation was a weighted sum of ten features. Nine became learned features; the tenth, `tempo`, became each set's bias.

**A move is a complete move:** the ball bounces off occupied points and the move goes on. Features 4–7 use the set of **end points**, the free points the move can end on. `Bitboard.reachableEnds` computes it with a flood fill over the points a chain can bounce on, along undrawn segments. It **over-approximates**: it may include points that cannot really be reached. In return it costs one visit per point.

1. **`progress`.** The ball's row counted from the own goal line, minus its row counted from the opponent's. The oldest, simplest score: closer to the opponent's goal is better.
2. **`centre`.** `−|x − W/2|`, a pull to the middle, where there are more options.
3. **`mobility`.** The number of legal passes from the ball (free directions). See section 7: always constant in the data.
4. **`reply_best`.** The highest "progress" (row from the own line) among the end points: the furthest forward the move can end.
5. **`reply_average`.** The average progress of the end points, times 4 (integer arithmetic): the general quality of the options.
6. **`few_replies`.** `max(0, 3 − number of end points)`. Few end points mean a risk of getting stuck or being forced into a bad move.
7. **`all_own_half`.** 1 when every end point lies in the own half: every way to end the move gives ground.
8. **`own_goal_density`.** Occupied (drawn) points, side lines excluded, within ±2 rows of the own goal line. A dense area near the own goal gives the opponent bounces to chain into a goal.
9. **`their_goal_density`.** The same at the opponent's goal.

**The hand-made weights (E08)** were fitted Texel-style on 11 956 positions. That fit pushed `progress` almost to zero and let `reply_best` carry the forward pull, the same redundancy that section 7 shows.

---

## 4. Goal access: features 10–13

`Bitboard.goalAccess 3` computes them, once per goal: breadth-first augmenting-path searches on bitboards.

- **`k` (10, 11)** is the number of **edge-disjoint paths** from the ball to the goal, capped at 3. 0 means the goal is sealed; 3 means three or more independent ways in. It says how hard the goal is to close.
  - With both goals open, every path to the own goal costs (G3: `k_own` −0.40) and every path to the attacked goal helps (G3: `k_attacked` +0.25).
  - The model found on its own the rules written by hand into `accessEval` (`search-access`).
- **`d` (12, 13)** is the **shortest path in passes** to the goal. The first augmenting path found is a shortest one, so `d` comes with `k` at no extra cost. It is capped at 20, and 0 means sealed.
- **The seal state** comes straight from `k == 0`. A sealed goal's `k` and `d` are always 0 within that state and get weight 0. That is not a bug: the information moved into the state.

---

## 5. The endgame: features 14–15

- **`space`** (`Bitboard.freeSpace`, capped at 255): a flood fill from the ball over the graph of undrawn segments (a goal point can be entered but not passed through). Then every undrawn segment touching a reached point is counted. When both goals are sealed nobody can score, and the game ends when a side is stuck. `space` is then what is left to play.
- **`space_parity`** is `space mod 2`. In a closed endgame the parity of the free segments can decide who runs out of moves first.
- **The limit:** a fresh 10×8 board has more than 255 reachable segments, so `space` stays at the cap through the opening and middle game, and `space_parity` is then always 1. Both only work in the endgame.
- **There is very little endgame data:** positions with both goals sealed are 0.28–0.4% of the rows (about 2 000).
  - G3 gave parity +0.67, `it24` −0.68; the two models disagree.
  - `it08` (MLP) gave −0.52.
  - The endgame is the least reliably learned area so far.

---

## 6. The cost

Research record, M2: one core, 29 positions, 200 000 nodes.

| leaf evaluation | µs per call | µs per node |
|---|---|---|
| `TrapAware` (`strong`, hand-made E08) | 6.7 | 9.0 |
| `accessEval` (`search-access`) | 5.5 | 15.6 |
| `LearnedEval` (the 15 features) | **14.1** | 10.0–10.3 |

- **One call of the learned evaluation takes about 14 µs.** That covers two `goalAccess` (features 10–13), the E08 features with the `reachableEnds` flood fill (features 4–7), and a second flood fill, `freeSpace` (feature 14).
- **The cheapest features** are `progress`, `centre` and `mobility`: arithmetic and one look at the directions. The four searches cost the most: two goal-access searches and two flood fills.
- **The MLP adds little:** 1.13–1.43× the linear model's cost per 200 000 nodes (E34).
- **Dropping a feature only speeds play up when it removes a whole search.** `space` and `space_parity` share one flood fill, and `reply_*`, `few_replies` and `all_own_half` share another. Dropping `mobility` or `centre` saves nothing.

---

## 7. What the models did with the features

Weights of the **`neither`** set (both goals open, over 90% of positions), on each feature's raw scale. Read each weight together with the feature's range: +0.07 on a 0–8 feature is not the same as on a 0–255 one.

| feature | G3 (linear) | `it08` MLP, linear part | note |
|---|---|---|---|
| `progress` | −0.09 | −0.03 | negative: `reply_best` takes over progress (as in E08) |
| `centre` | +0.04 | +0.02 | small |
| `mobility` | **0** | **0** | dead: constant in the data |
| `reply_best` | +0.07 | −0.04 | in the MLP the network took it over |
| `reply_average` | +0.005 | −0.008 | almost zero (and on a ×4 scale) |
| `few_replies` | **−0.16** | **−0.23** | consistently important: the stuck risk |
| `all_own_half` | +0.02 | +0.01 | small with both goals open, **large** with both sealed (+3.4 / +3.1) |
| `own_goal_density` | +0.02 | −0.01 | small |
| `their_goal_density` | −0.02 | +0.03 | small, unstable sign |
| `k_own` | **−0.40** | +0.01 | key in G3; in the MLP the network took it over |
| `k_attacked` | **+0.25** | −0.34 | likewise, sign flipped in the MLP's linear part |
| `d_own` | +0.07 | +0.05 | consistent |
| `d_attacked` | −0.10 | −0.06 | consistent: closer to the opponent's goal is better |
| `space` | −0.001 | −0.004 | almost zero; constant in most positions |
| `space_parity` | +0.02 | −0.03 | no meaning with both goals open; matters with both sealed |

**How to read this:**
- **In the linear model (G3) a weight says directly how much a feature matters.**
- **In the MLP the linear part and the network share the work.** Flipped signs (`k_attacked`, `reply_best`) do not mean the feature is harmful; the network took over its role, non-linearly. The MLP's linear weights cannot be used to judge a feature.
- **Consistently important in both models:** `few_replies`, `d_own`, `d_attacked`, `all_own_half` (in the endgame), goal access (directly in G3, through the network in the MLP), and the seal state itself. The state biases are large: `own` +4.9, `attacked` −1.2, `both` −7.0 in G3. Which goal is closed weighs more than all the features together.

---

## 8. Which features may be redundant, and how to check

**Certain:**
- **`mobility`.** Constant in every training row, weight 0 in every model. It adds nothing and costs nothing (it is cheap). It can be dropped, or replaced by something that varies at the start of a move.

**Suspect (to be checked, not dropped blindly):**
- **`progress` against `reply_best` / `reply_average`.** They measure nearly the same thing. The E08 fit and G3 both put `progress` near zero or below. One of them is probably enough.
- **`reply_average`.** Near-zero weight in both models.
- **`own_goal_density` and `their_goal_density`.** Small weights with unstable signs. Goal access (`k`, `d`) may say the same thing better.
- **`centre`.** Small weight.
- **`space` outside the both-sealed state.** Constant at 255 there, so it carries nothing. It only makes sense in the endgame, where data is scarce.

**What not to conclude:** a small linear weight in the MLP does not make a feature redundant. The network may use it non-linearly (section 7).

**A cheap check without a pod (ablation):**
1. On existing window data, for example `mlp-a` up to `it08`, fit a model with every feature and a model without feature (or group) X.
2. Compare the **held-out log-loss** that `train.py` and `train_mlp.py` already log. No loss in accuracy means the model does not need the feature.
3. A control match is worth it only for a real time saving (a whole search removed, section 6) or when a new feature replaces the old one.

**Changing the feature list means new models.** The engine refuses a model whose feature list differs (M3). Every change needs new loop runs from zero, so pod hours.

**Where to look for new features** (from a player's view):
- the local shape of the lines near the goals: bounce "corridors";
- how many end points are safe, with no immediate reply for the opponent;
- the opponent's options after my move, beyond summary counts;
- `mobility` taken where it varies, for example for the opponent after my move.

**Tested since (#206):** the distance to each goal in *moves* (free points to stop on, bounces free), moves over passes, and `k` capped at 5. Alone they come close to the 15 but do not replace them; added to the 15 they gain about half the linear-to-MLP gap offline (with a hint, untested, of a gain in the first moves). See `.ai/specs/research/2026-12-12-move-distance-features/README.md`.

---

## 9. Sources in the repository

- `src/PaperSoccer/Features.hs`: `featureVector` and `featureNames`, the order and assembly of the features, the seal state.
- `src/PaperSoccer/Eval.hs`: `features`, the definitions of features 1–9.
- `src/PaperSoccer/Bitboard.hs`: `reachableEnds`, `goalAccess` / `goalPaths` / `goalDistance`, `freeSpace`.
- [`engine.md`](engine.md): sections "The evaluation (E08)" and "E29: the learned evaluation".
- `.ai/specs/2026-12-01-learned-eval-bot.md`: F1–F4 (features), M1–M4 (model), the E34 addendum N1–N8 (network).
- `.ai/specs/research/2026-12-learned-eval/README.md`: M2 (cost), "The fit" under G3 (`mobility` is 0), "What the model learned" (E33), "What the MLP learned" (E34).
- Weights: `learn/runs/g3-sanity/models/it02.json` (G3), `learn/runs/mlp-a/models/it08.json` (level 5).
