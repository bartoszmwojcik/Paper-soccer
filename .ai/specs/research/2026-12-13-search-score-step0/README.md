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
