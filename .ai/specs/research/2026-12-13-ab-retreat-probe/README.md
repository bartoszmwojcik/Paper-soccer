# `ab-retreat:4` as a control style probe: `it08`'s baseline

Follow-up of step 0 (`.ai/specs/research/2026-12-13-search-score-step0/README.md`, section "Follow-up: four cheap next steps", "Games of other bots, and `ab-retreat` as a control bot"). Epic E47 (#230), story E47-S01 (#240).

## Question

The control panel (`ab-guard:4`, `ab-trap:4`, `search:200000`, `search-access:200000`, `search-learned-g3:200000`) has no bot that fills its own half early. A new model with a blind spot for that plan would lose to `ab-retreat:4` while the 5-bot Elo looks fine. So every control match now also plays `ab-retreat:4` and reports it apart (the tooling below).

A probe result means little without a reference. This note measures it on `it08`, the released level-5 model, the bar every new model must beat: how much does `ab-retreat:4` score against it, and how do the games it wins end?

## The probe in the loop (#240)

- **Config.** `learn/runs/<run>/config.json` key `probes`, default `["ab-retreat:4"]` for runs made from now on. A run whose config lacks the key (every run made before E47) plays no probe, so its files read and repair as before.
- **Games.** Each control match also plays every probe against the model on the control seeds 3001–3030, both seats, at the panel's settings (the model at `control_nodes`, no random moves), into `control/<model>-probes.csv`. `bot-tune elo` never reads that file: `control.csv`, `control/<model>.csv` and the Elo reports are byte for byte what they were (`learn/test_loop.py`, `test_the_elo_and_control_files_are_unchanged_by_the_probe`).
- **Report.** `probes.csv`: `iteration,model,probe,probe_points,games,probe_won` (the probe's own points; a game cut off at 300 moves is half each). `control/<model>-probes-won.csv`: one row per game a probe won, from `bot-tune endings` (#240): `a,b,seed,winner,moves,end,ball_x,ball_y,loser_rows`. `end` is `goal`, `own-goal` or `stuck`; `loser_rows` is the number of rows between the ball and the model's own goal line (0 on that line, −1 in that goal). The loop log and `loop.sh status` print the same, marked "apart from the Elo".
- **How the ball's place is found.** A tournament file records the winner and the length, not the end. Every game replays exactly from its levels and seed (the replay test of `check.csv`), so `bot-tune endings` plays each won game again (by node counts, as the tournament did) and checks it gives the row's winner and length before writing it. The replay costs one more play of the probe's wins only.
- **Promotion.** `ab-retreat:4` joins the Elo panel only by a separate decision, after a tournament fit has placed it.

## Method of this baseline

- `it08` = `learn/runs/mlp-a/models/it08.json` as `search-learned:200000@models/it08.json`, the id the loop gives it, against `ab-retreat:4`; seeds 3001–3030, both seats: 60 games. Exactly the probe a control match of `it08` would play.
- Then `bot-tune endings --loser` on the result. Script: `probe.sh` in this folder.
- **Compute.** Through `offload`, 3 cores; `ab-retreat:4` takes up to 20 s per move late in a game. No pod: `learn/runpod-hours.csv` gains no rows.

## Expectation

Step 0's follow-up places `ab-retreat:4` near `search:200000` (+107) and below `ab-phase:4` (+181), about 300 Elo below `it08` (+403). At 300 Elo the weaker side's expected score is 1 / (1 + 10^(300/400)) ≈ 0.15, about 9 points of 60.

## Decision rule

Committed before the run. Let **B** be `ab-retreat:4`'s points against `it08` in these 60 games (a cut-off game counts a half).

1. **In line with the placement** if 3 ≤ B ≤ 18 (roughly 150 to 470 Elo below `it08`). The probe is kept as built, reported apart, and B is the reference for later models.
2. **`it08` has a blind spot already** if B > 18 (the probe takes more than 30% of the points, closer than about 150 Elo). Reported to the owner as a finding against the released level, with the won games' endings: a case to place `ab-retreat:4` in a tournament fit soon, and for E45's data variant (positions from `ab-retreat` games with relabelled targets).
3. **Too few wins to read** if B < 3. The probe's score alone then rarely moves for a new model at 60 games; the list of won games stays its useful part. More seeds would be a separate decision.

**Reading later probes** (reported only, never a gate or a stop rule): a new champion's probe is **flagged** when `ab-retreat:4` scores at least B + 6 points against it (at a 15% rate, 60 games have a standard deviation of about 2.8 points, so 6 is a little over two). A flag asks the owner to look at the won games; it does not change the champion, the Elo or the loop's stop rule (L4).

## Known limits

- **One sample.** 60 games on 30 openings; the paired colours reduce but do not remove the noise.
- **Placement from matches, not a fit.** The ~300 Elo gap comes from `ab-retreat:4`'s matches against `strong` and `ab-phase:4`, not from a tournament fit; the expectation is rough.
- **Ball place, not a plan.** The end tells where a game was lost, not when the probe's plan took hold. The won games' seeds let anyone replay them in full.

## Results

Run on 2026-12-13 through `offload` on hp-g6 (a home machine; prodesk1 was busy), 3 cores, 21:47–21:52: 60 games in about 4 minutes, then the 8 won games replayed in 58 s. Far cheaper than feared: `ab-retreat:4`'s slowest move took 4.8 s. No pod: `learn/runpod-hours.csv` gains no rows. Raw outputs in this folder: `it08-probes.csv` (the tournament file), `it08-probes-won.csv` (`bot-tune endings`), `probe.log` (the console, offload's lines included).

```
cf2e53bbf42b1cd704de6da5e04af923483792c947e866fface39dfc59f36edb  bot-tune (built from 3f970c3)
ea444d71d3941fce25bd5b332422ef1d58520a403c8d546c6dfe2347d6ad284a  models/it08.json
6386c2b15de1a477640580d9e97a3524bf24bf9df4683e51d85fdd7ffd598839  it08-probes.csv
28312bf40382d744097498fdf0a1b1f5302c895921227b1fb31640b028e39439  it08-probes-won.csv
```

**B = 8 of 60** (8 wins, no game cut off): 4 in each seat. About 325 Elo below `it08` by the logistic formula; the placement expected about 300 (9 points).

The games `ab-retreat:4` won:

| seed | `ab-retreat:4` moved | moves | end | ball | rows from `it08`'s goal line |
|---|---|---|---|---|---|
| 3001 | second | 53 | `it08` stuck | (0, 6) | 6 |
| 3005 | first | 53 | goal | (3, 11) | −1 |
| 3007 | first | 50 | goal | (3, 11) | −1 |
| 3017 | first | 1 | goal | (4, −1) | −1 |
| 3019 | first | 56 | goal | (4, 11) | −1 |
| 3021 | second | 53 | goal | (3, −1) | −1 |
| 3024 | first | 1 | goal | (3, −1) | −1 |
| 3026 | second | 58 | goal | (3, 11) | −1 |

- **Two are opening gifts.** On seeds 3017 and 3024 the four seeded opening passes leave a goal in one move for whoever moves next; each side won its one-move game there (`it08` too, `probe.log`). They say nothing about style, and they are the same for any model, so they stay in B.
- **The six real wins are all long:** 50 to 58 moves, against a mean game length of 25. Five end with a goal into `it08`'s net; in one `it08` is stuck on the side line, 6 rows from its own goal line (in the probe's half). That fits the plan the probe was chosen for: `ab-retreat:4` survives the opening by staying back and wins late, when the field is full.

**Verdict by the rule: in line with the placement (rule 1).** The probe stays as built, reported apart, and **B = 8** is the reference: a later champion's probe is flagged when `ab-retreat:4` scores **14 or more** of 60 against it.
