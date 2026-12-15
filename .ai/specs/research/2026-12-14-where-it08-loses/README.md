# Where does `it08` lose? Search depth first, then the cause point of its losses

Follows the step-0 follow-up (E43–E45, `.ai/specs/research/2026-12-13-search-score-step0/README.md`), whose three cheap levers for the early game did not help. Before any further label, data or target work, this note asks where level 5 (`search-learned-mlp`, the released `it08`) actually loses, and how much more search is worth.

The sections up to **Decision rules** were committed before any run. **Results** is added after each run.

## Why: the chain behind E43–E45 was not established

The program assumed: level 5 is weak → the weakness is in the early moves → the evaluation is the early bottleneck → better labels, data or targets fix it. A review on 2026-12-14 (owner's request; a separate reviewer read the notes cold, and every number below was rechecked from the committed files or the server's records) found each link weaker than assumed:

- **The losses are long games.** On the server, `search-learned-mlp` against `ab-phase:4` (185 admin matches on the clock, `claude-admin:~/ps/data/entries`): 144 wins in a median of **28** complete moves, 41 losses in a median of **60**. E47's six real `ab-retreat:4` wins took 50–58 moves. The server holds no human games, only 243 bot-vs-bot records.
- **Goals are sealed at the end.** In the 13 816 games of `it08`'s window (data iterations 6–8) a goal gets sealed in 49% of games; when only one goal is sealed, the player whose goal is sealed wins 100%. The first seal comes at a median of move 43 of 44 (92% through the game); only 0.4% of games have a seal in the first 20 moves. A linear model on the 15 features explains 0.1% of the result's uncertainty at moves 0–19, 2% at 20–29, 15% at 30–44 and 56% at 45+ (`claude-admin:~/sealstats/`).
- **"Early positions are decided" rested on the random opening.** #205's spread, tau 0.158 (0.122–0.190) on 100 early positions, includes 7 positions the 200k search proves forced (step 0's `score-200k.csv`): six of them at k = 0, made by the 4 seeded random opening passes. Without them: **0.107 (0.075–0.131)** on 93 positions; by phase 0.057 (0–0.105) at k 0–4, 0.083 (0–0.137) at k 5–9, 0.136 (0.092–0.168) at k 10–19. By #205's own bar (lower end above 0.10) that is inconclusive, not decided.
- **The judge is weaker than the judged.** The playout truth of #205 and E43 is `it06` at 10 000 nodes with 0.1 noise; level 5 plays `it08` at about 75 000 nodes without noise. E43 already found 4 positions the 200k search proves that the playouts score 0.38–0.62.
- **Training positions are not level 5's positions.** Self-play starts with 4 random passes and plays at 10 000 nodes; the server's games start from the empty board at about 75 000 nodes.

The early evaluation being near a coin may therefore be largely right. The strongest argument the other way: a seal at move 43 is when a loss becomes *visible*; the wall that seals the goal is built over moves 15–40, so a mid-game mistake could *cause* the long lost games. Measurement 2 tells the two apart. Measurement 1 prices the cheapest lever regardless of phase.

## Measurement 1: how much Elo does more search buy?

**Question.** If level 5 searched 2× or 4× more nodes, how much stronger would it be? If doubling the nodes gives at least the program's bar (+35 Elo, `.ai/specs/briefs/2026-12-13-search-score-labels.md`), engine speed is a cheaper lever than any training work.

**Method.**
- Players: `search-learned-mlp:75000` (level 5's search and model by node count; 75 000 is about its 1 s budget, the brief's Resolved unknowns), against `search-learned-mlp:150000` and against `search-learned-mlp:300000`. Same model, same search; only the node budget differs.
- Games: `bot-tune tournament` with `--with search-learned-mlp:75000`, seeds **7001–7200** (200 seeds, unused by earlier studies), both seats per seed: 400 games per pair, 800 in all. Each game opens with `bot-tune`'s 4 seeded passes (`Ladder.playGameRecord`), as every earlier Elo measurement; no extra random moves (`--random` 0). Played by node count, so a rerun gives the same games.
- Elo: `bot-tune elo` on both files together, anchor `search-learned-mlp:75000`, 95% intervals from 1 000 bootstrap resamples over seeds. Seeds whose every game ended after one move are dropped, as `elo` does.
- Compute: two `offload` jobs (one per pair, 3 cores each), on prodesk1 and a home machine. About 4 core-hours for the 150k pair and 7 for the 300k pair (mean game about 25 complete moves, about 75 000 nodes per second per core). No pod: `learn/runpod-hours.csv` gains no rows.

**Measures.** Δ2 = Elo(150k) − Elo(75k) and Δ4 = Elo(300k) − Elo(75k), each with its 95% interval. Reported only: the score by game length (`elo`'s under 30 / 30–44 / 45+ columns), time per move, and the games cut off.

## Measurement 2: when is a lost game lost? (designed now, run after measurement 1)

**Question.** In the games `it08` loses, is the loss caused early (k ≤ 20), mid-game (20 < k ≤ 30) or late (k > 30)? Visibility is not cause: the move at which a deep search first sees the loss only bounds the cause from above.

**Losses.** About 30 losses of `search-learned-mlp:75000` against `search-learned-mlp:300000` (from measurement 1's file, a stronger opponent than the panel), and about 20 of the 41 server losses to `ab-phase:4` (a retreat-style probe, reported apart). The server games were played on the clock and will not replay exactly; their passes give the positions.

**Method.**
- **Visibility point** V: the first position of the lost game after which `it08` at 200 000 nodes (`bot-tune score`) scores the position below 0 for `it08` and stays below.
- **Cause profile**: from each lost game's positions at k = 0, 10, 20, 30, 40 (where they exist) and at V, play 24 games of the same matchup at the same settings (both sides as in the original game, the 4-pass opening replaced by the position). The win rate of `it08` at each point, averaged over the losses, against the matchup's baseline (its overall score in measurement 1's file, or 0.78 against `ab-phase:4`).
- **Cause point** C of the average profile: the first k at which `it08`'s win rate is below the baseline by more than 5 points with a 95% interval (bootstrap over losses) wholly below the baseline.
- **Tooling.** Playing a matchup from a given position needs a `bot-tune` mode that takes a positions file and two levels (today's `playouts` plays one model against itself). Its spec and tests come in the PR that runs measurement 2, before any result.

## Decision rules

Committed before any run. **δ = 35 Elo**, the brief's success bar.

**Measurement 1** (Δ2, Δ4 with their 95% intervals):

1. **Search pays at 2×** if Δ2 ≥ δ and the lower end of Δ2's interval is above 0. Next step: engine speed (node rate, the `soFirst` threat check, the endgame solver once the field fills) ranks above any training work; a 2× faster search is itself a level-5 candidate.
2. **Search pays only at 4×** if rule 1 fails but Δ4 ≥ δ and the lower end of Δ4's interval is above 0. Speed work is worth it only if 4× is reachable; measurement 2 decides the next training step.
3. **Search saturates** otherwise. More nodes are not a lever at level 5's budget; the evaluation is the limit, and measurement 2 says in which phase.

**Measurement 2** (the cause point C of the profile against `search-learned-mlp:300000`; the `ab-phase:4` profile is reported apart):

1. **Early** if C ≤ 20: the early-game program continues, with a playout judge at level 5's strength (not `it06` at 10k with noise) and training positions from the empty board; an opening book from the empty board is the first candidate.
2. **Mid-game** if 20 < C ≤ 30: labels that carry late knowledge back (TD(λ) targets, or playout labels from a strong noise-free policy) on positions of the middle game.
3. **Late** if C > 30, or if no point meets the bar: **the early-game program stops**. The levers are the late game: search speed, the endgame solver, the threat check.

## Known limits

- **Node count, not the clock.** Measurement 1 plays by counts; on the server, level 5 plays on a 1 s clock (about 75 000 nodes). Speed work turns into nodes only as far as the clock allows.
- **Self-play opponent.** A stronger version of the same model shares `it08`'s blind spots; its wins show what more search finds, not what a different evaluation would.
- **The 4-pass opening.** Measurement 1 keeps it, so its games vary and its results compare with earlier Elo figures. A few seeds give one-move games and are dropped.
- **Power.** 400 games per pair give an Elo interval of roughly ±45 near an even score; Δ2 near δ may stay unresolved, which the rules count as not paying.

## Reproducing

Measurement 1, on prodesk1 as `claude-admin`, in a job directory holding `bot-tune` built from this commit and this folder's `m1.sh`:

```
offload --cpu 3 -- ./m1.sh 150000
offload --cpu 3 -- ./m1.sh 300000
./bot-tune elo m1-150000.csv m1-300000.csv --anchor search-learned-mlp:75000 --boot 1000
```

## Results

### Measurement 1 (run 2026-12-14)

`bot-tune` built from main 30139ce (sha256 `f22f06a8…a677990`). The 150k pair played on prodesk1 (48 min), the 300k pair on hp-g6 through `offload` (74 min), 3 cores each. `m1-150000.csv` sha256 `553dbba1…894a03`, `m1-300000.csv` sha256 `542d6964…dade`. Each file has 400 games; 10 seeds of one-move games were dropped (40 games), leaving 760 games on 190 seeds, none cut off.

| bot | Elo vs 75k | 95% CI | score |
|---|---|---|---|
| `search-learned-mlp:300000` | **+167** | +132 … +208 | 275/380 (72%) |
| `search-learned-mlp:150000` | **+22** | −16 … +61 | 202/380 (53%) |
| `search-learned-mlp:75000` | 0 | — | 283/760 (37%) |

Score of the larger budget by game length (complete moves < 30 / 30–44 / 45+): 300k 88% / 81% / 68%; 150k 48% / 61% / 51%. Median game 50 moves (16–61).

Time per move (ms; avg / median / p95): 75k 315 / 255 / 725 (both machines), 150k 624 / 500 / 1489 (prodesk1), 300k 1179 / 918 / 2928 (hp-g6).

**Verdict by the committed rules: rule 2, search pays only at 4×.** Δ2 = +22 (−16 … +61) fails rule 1; Δ4 = +167 (+132 … +208) clears δ = 35 with its lower end well above 0.

**Two observations beyond the rules** (not part of the verdict):

1. **The premise "level 5 plays at about 75 000 nodes" does not hold on this hardware.** One game per core, 75k nodes take a median 0.26 s and 300k a median 0.9 s (avg 1.2 s). Level 5 on the server plays on a 1 s clock (`Bot.hs`, `chooseMoveTimed`) with the node budget only a ceiling, so on prodesk1 it likely searches nearer 250 000–300 000 nodes than 75 000. Then most of the measured +167 is already in production, and the question for speed work is the next 2–4× above about 300k, which this run did not measure. The 75k figure came from the step-0 brief's Resolved unknowns and should be rechecked there too.
2. **The gain is not smooth in nodes:** +22 for 2× but +167 for 4×. A threshold (one more completed depth of the iterative deepening, or the threat check reaching further) would explain it; this run cannot tell.

### Level 5's node budget on the 1 s clock (probe, 2026-12-14)

`probe/ClockNodes.hs` plays level 5 against itself on prodesk1 with the server's timed search (the last iteration completed within 1 s is played, with the server's first-iteration fallbacks), one game per core (3 processes, `+RTS -N1`), seeds 8002–8031 from the 4-pass opening, and logs every completed iteration (depth, cumulative nodes, ms) up to 3 s. Binary sha256 `30f930ed…ab10b32`, built against main 30139ce. Output in `probe/clock/`, summary `probe/analyse.out` (`probe/analyse.py`).

- 1 334 moves in 30 games; 1 269 searched (more than one iteration).
- Played iteration: depth median 4 (p10 2, p90 6), its cumulative nodes median 100 808 (p10 21 057, p90 269 857). Node rate median 258 000 per second.
- The node-count search at N reaches the clock's depth in this share of moves (shallower / same / deeper): 75k 60% / 40% / 0%; 150k 31% / 66% / 3%; 200k 21% / 72% / 8%; **300k 6% / 77% / 17%**; 600k 0% / 56% / 44%.

**Level 5 on its clock is about `search-learned-mlp:250000`** (shallower and deeper balance between 200k and 300k), not 75 000. The 75k figure of the step-0 brief is about 3.3× too low on this hardware. So measurement 1's +167 for 300k over 75k is mostly the strength the clock already gives; it does not price speed work.

## Measurement 1b: more search above the real budget (designed 2026-12-14, before its run)

Same as measurement 1 with the base moved to the clock's budget: `search-learned-mlp:250000` against `search-learned-mlp:500000` (Δ2) and `search-learned-mlp:1000000` (Δ4). Fresh seeds **7201–7400**, both seats, 400 games per pair, `bot-tune` from main 30139ce, `m1b.sh`, two `offload` jobs of 3 cores. Elo by `bot-tune elo m1b-500000.csv m1b-1000000.csv --anchor search-learned-mlp:250000 --boot 1000`.

**Decision rules:** measurement 1's three rules, unchanged (δ = 35 Elo), applied to measurement 1b's Δ2 and Δ4; they replace measurement 1's verdict. Measurement 2 then uses `search-learned-mlp:250000` as level 5 (in place of 75 000) and `search-learned-mlp:1000000` as the stronger opponent (in place of 300 000).

### Measurement 1b (run 2026-12-14)

`bot-tune` as measurement 1 (sha256 `f22f06a8…a677990`). The 500k pair played on hp-g6 through `offload` (2.6 h), the 1M pair on prodesk1 (5.4 h), 3 cores each. `m1b-500000.csv` sha256 `1df78663…8e9989`, `m1b-1000000.csv` sha256 `72d20e42…908b7a`. 800 games; 12 seeds of one-move games dropped (48 games), leaving 752 games on 188 seeds, none cut off.

| bot | Elo vs 250k | 95% CI | score |
|---|---|---|---|
| `search-learned-mlp:1000000` | **+121** | +81 … +162 | 251/376 (67%) |
| `search-learned-mlp:500000` | **+119** | +83 … +162 | 250/376 (66%) |
| `search-learned-mlp:250000` | 0 | — | 251/752 (33%) |

Score of the larger budget by game length (complete moves < 30 / 30–44 / 45+): 1M 100% (8 games) / 69% / 66%; 500k 100% (7 games) / 69% / 65%. Median game 52 moves (19–60).

Time per move (ms; avg / median / p95): 250k 1008 / 800 / 2470 (matching the 1 s clock, as the probe found), 500k 2032 / 1521 / 5454 (hp-g6), 1M 5115 / 3323 / 15717 (prodesk1).

**Verdict by the committed rules (replacing measurement 1's): rule 1, search pays at 2×.** Δ2 = +119 (+83 … +162): at least δ = 35, lower end above 0.

Next step by rule 1: engine speed (node rate, the `soFirst` threat check, the endgame solver once the field fills) ranks above any training work, and a search twice as fast on the same 1 s clock is itself a level-5 candidate worth about +120 Elo against today's level 5.

**Observation beyond the rules:** 4× scores the same as 2× against the base (+121 against +119; the pairs were not played against each other). The gain of more nodes looks spent by about 500k; a speedup beyond 2× should not be counted on for more Elo at this evaluation. Measurement 2 still applies as designed (250k as level 5, 1M as the stronger opponent); with rule 1 met it ranks after the speed work.

## Measurement 2b: the cause point at the real budgets (amended 2026-12-14, before any measurement 2 run)

Measurement 2 as designed above assumed level 5 at 75 000 nodes. At the real budgets it would cost about 180 core-hours (1M plays about 5 s a move), and the search is deterministic at a node count (`chooseMove` ignores the seed), so 24 games from one position would be one game played 24 times. This section replaces measurement 2's method; its question, the cause point C and its decision rules stay.

- **Matchup.** Level 5 = `search-learned-mlp:250000` (the clock's budget); the opponent `search-learned-mlp:500000` (as strong as 1M against 250k in measurement 1b, +119 against +121, at 2.5× less time).
- **Losses.** The first 30 seeds (in seed order) of `m1b-500000.csv` on which 250k lost, either seat, after dropping seeds whose games ended after one move. A loss is replayed exactly from its seed and seats (node counts are deterministic).
- **Points.** The positions of the lost game after k = 0, 10, 20, 30, 40 complete moves (k = 0: after the 4 opening passes), where the game is still running. The visibility point V and the `ab-phase:4` server probe are dropped (report-only, and costly or not replayable).
- **Games per point.** 16, each side in its original seat, both sides with the **node budget jittered per move**: uniform in ±15% around the nominal budget, from a seed per game and move. The jitter stands in for the clock, whose node count varies from move to move anyway; it makes the 16 games differ.
- **Profile and baseline.** 250k's win rate at each k, averaged over the losses (each loss weighs equally), against the baseline **0.335** (250k's score against 500k in `m1b-500000.csv`, 126/376). Cause point C and the bar (more than 5 points below the baseline, 95% bootstrap interval over losses wholly below) as in measurement 2.
- **Tooling.** A `bot-tune` mode that replays games from a tournament file, takes their positions at given k, and plays N jittered games of the original matchup from each; with its own tests, in its own PR before any result.
- **Compute.** About 2 400 games, mean about 32 moves left at 1.5 s per move: about 32 core-hours through `offload` (prodesk1 and hp-g6). No pod.
- **Decision rules:** measurement 2's three rules, unchanged.

### Measurement 2b (run 2026-12-14/15)

`bot-tune from-positions` from PR #249 (commit 24669e3, binary sha256 `6838a583…4584631`), `m2b.sh`, split by k over two `offload` jobs of 3 cores: k = 0, 30 on hp-g6 (4.3 h), k = 10, 20, 40 on prodesk1 (4.0 h). Output `m2b/m2b-0-30.csv` (sha256 `9458a9ea…bf582bd57`) and `m2b/m2b-10-20-40.csv` (sha256 `05fd8d0e…4f2e1be`); profile `m2b/profile.py`, `m2b/profile.out`.

"The first 30 losses" counts lost games, not seeds (the tool's reading, matching the cost estimate; 250k lost both seats of many seeds): 7201a 7204a 7204b 7205b 7206b 7208a 7209a 7209b 7210b 7211b 7212a 7212b 7213b 7214a 7214b 7215a 7215b 7218b 7219a 7219b 7220a 7220b 7221b 7222a 7222b 7225a 7225b 7226b 7227b 7228a. Every replay reproduced its recorded game. 2 336 games: 16 per point; k = 40 exists in 26 of the 30 losses.

| k | losses | 250k's win rate | 95% CI (bootstrap over losses) | vs baseline 0.335 | moves left (mean) |
|---|---|---|---|---|---|
| 0 | 30 | 0.298 | 0.227 … 0.371 | −0.037 | 49.1 |
| 10 | 30 | **0.242** | 0.179 … 0.306 | **−0.093** | 39.9 |
| 20 | 30 | 0.202 | 0.135 … 0.275 | −0.133 | 30.8 |
| 30 | 30 | 0.121 | 0.058 … 0.192 | −0.214 | 20.7 |
| 40 | 26 | 0.034 | 0.000 … 0.075 | −0.301 | 12.4 |

**Cause point C = 10. Verdict by the committed rules: rule 1, early.** At k = 10 the win rate is more than 5 points below the baseline and its interval lies wholly below it; at k = 0 it does not.

**Observations beyond the rule** (not part of the verdict):

1. **The loss builds up over the whole game, not at one point.** Of the 0.30 the losses fall below the baseline by k = 40, about 0.09 has gone by k = 10, 0.13 by k = 20, 0.21 by k = 30. The rule picks the first point that meets the bar; half the damage comes after k = 20. "Early" here means "already measurably behind by move 10", not "decided by move 10".
2. **k = 0 is after 4 random opening passes,** as in every `bot-tune` game. The −0.037 there (not significant) includes positions the random passes made bad. Real games start from the empty board.
3. **Self-play.** The opponent is the same model with twice the nodes. "Behind by move 10" means behind against a deeper search of the same evaluation; a different evaluation might find other weaknesses.

**Next step by rule 1:** the early-game program continues, with a playout judge at level 5's strength (not `it06` at 10k with noise) and training positions from the empty board; an opening book from the empty board is the first candidate. Ranked against measurement 1b: search speed first (+119 Elo measured for 2×), the early-game program second.
