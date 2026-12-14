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

Not run yet.
