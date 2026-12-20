# Late-move reductions and the old move order: do they give level 5 blind spots?

E49-S02, issue #298 (epic #261). The owner ordered this story directly on 2026-12-20, under E49 even though the epic is labelled `blocked`.

The sections up to **Decision rule** were committed and pushed before any game of the two matches was played. **Results** are added after the run. The rule is not amended during the run.

## Why

The owner asked whether the old alpha-beta bots' 12-move beam also applies to the trained bots, and whether it could cause their blind spots.

**It does not apply.**
- `Bot.beamWidth = 12` is used only by the classic alpha-beta family: `ab-retreat`, `ab-trap`, `ab-guard`, `ab-phase`, `ab-retreat-safe` and `ab-access` (`searchMovesAt`, `accessMoves`). That family also uses the 1500-position generator.
- The trained bots (`search-learned*`, including level 5's `search-learned-mlp`), `strong` and `search-access` use `PaperSoccer.Search`. That search has no beam and a full generator.
- The self-play training targets came from that search, so no beam ever touched them.

**That search has softer shortcuts.**
1. **Late-move reductions (LMR).** At an inner node with at least 3 moves of depth left, every move after the first three is searched one move shallower first. It is searched again at full depth only if the reduced search beats alpha (`Search.negamax`, `reducedFrom = 3`).
   - Moves are ordered by the transposition-table move, then the killers, then the static score `soOrder`.
   - For every level, `soOrder` is the old hand-written `evaluate`, not the level's leaf evaluation (`Bot.searchOptions`).
   - So a move the old score dislikes can be under-searched. Level 5 may inherit the old score's blind spots through the move order plus LMR. This is the main hypothesis.
   - The root has no reductions. Its order is the generator's, with the previous iteration's best move first. A blind spot therefore sits one ply or more down, for example the opponent's refutation of our move.
2. **`soFirst`.** For learned bots only: once the first iteration has spent 20× the budget (`firstIterationFactor`), the leaves lose the threat check. This is documented as missing immediate losses late in a game.
3. **Emergency caps.** The 200k generator safety cap, and `quickMove` at the server's 10 s cap. Both are rare and logged. Neither is measured here.

E49-S01 (#282, `.ai/specs/research/2026-12-19-1m-vs-500k/README.md`) found that 1M nodes beats 500k by **+74 (+37 … +113)**, so search quality still matters at level 5's budget. If a shortcut hides good moves, removing it is a kind of search quality that costs no extra nodes.

## Method

### Tooling (this PR)

Two `bot-tune` search modifiers apply to any search level and change only the thing measured (`SelfPlay.searchModifiers`, `docs/engine.md`):
- `+lmr:off`: no late-move reductions (`SearchConfig.scReductions`);
- `+order:leaf`: inner nodes ordered by the level's own leaf evaluation, here the MLP, instead of `evaluate` (`scLeafOrder`). The table move and the killers still come first.

The budget, the leaves, the table, the threat check and the root trap filter do not change. Every level keeps both shortcuts, and the server never reads the modifiers. `test/MoveOrderSpec.hs` checks parsing, determinism, that the modifiers reach the search, and that level 5's configuration is unchanged. The pinned moves and the bench reference checksums (`bench/ref-search-learned-mlp-250000.csv`) stay green.

### The matches

**Players.**
- (a) `search-learned-mlp:500000+lmr:off` against `search-learned-mlp:500000`;
- (b) `search-learned-mlp:500000+order:leaf` against `search-learned-mlp:500000`.

`search-learned-mlp:500000` is the release model at 500k nodes per move, about today's level 5 on the server (E50-S01d). Every player has its node budget jittered within ±15% per move, drawn from a seed per game and move, as in E49-S01.

**Equal nodes.** Both sides of a match get the same node budget. A node is one expanded position of move generation; ordering calls and their evaluations are not counted.
- So equal nodes answers the question "is there a blind spot?".
- It does not answer "is the variant better on the clock?". Ordering by the MLP costs time. With LMR off, the search reaches less depth for the same nodes.
- Time per move is reported for that reason, but it does not enter the rule.

**Starts: 3 random moves.** Every game starts from the empty board. The first 3 complete moves are uniform among the distinct legal complete moves, drawn from the game's seed (`--empty --random 3`). Both games of a seed share the start, with the seats swapped. A rerun gives the same games.

**Seeds and games.** **20201–20400**, both seats per seed, **400 games per match**. Both matches use the same seeds, so they start from the same 200 positions.
- No note, script or run plan on any branch of the repository uses 20201–20400 as game seeds. This was checked with `git grep` over all 112 remote branches, for whole numbers 20200–20399 and `--first 202…`: only hits inside profiler output and bench timings.
- Earlier blocks: 7001–7200, 9001–9902, 10001–10200 (E50-S01 … S01d and the notes before them) and 20001–20200 (E49-S01).

**Starts file.** `bot-tune starts starts.csv --random 3 --first 20201 --seeds 200` involves no search, so it was computed before the rule:
- **165 distinct starts in 130 clusters**; the largest cluster has 5 seeds (10 games);
- sha256 `a6680f7e75587c23d0c7053ec3bd088da4ae72163b0baab7e93c56e7a1d2f8ae`;
- `starts.csv` and `starts.out` are in this directory.

**Elo.** For each match, `bot-tune elo X-*.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv`. It gives the variant's Bradley-Terry Elo against plain 500k with two 95% intervals, 1 000 resamples each:
- over seeds (reported, not used by the rule);
- **over clusters of seeds, used by the rule**. A cluster is a start up to its left-right mirror image; games from one cluster are resampled together.

**Diversity (D3).** The distinct (seat, winner, length) classes among a match's 400 games and the largest class's share (`classes.py` from E49-S01, run with the variant's id as the "deep" side).

### The diagnostic (no new games)

`bot-tune blindspots` (`PaperSoccer.BlindSpots`) answers the question: where level 5 went wrong, was the better move subject to LMR, and had `soFirst` cut the threat check?
- **Source.** E49-S01's four CSVs (`../2026-12-19-1m-vs-500k/m-*.csv`). It takes the games `search-learned-mlp:500000` lost: 242 games, 158 won, no draws.
  - Each game is replayed from its row (with the same `--empty --random 3 --jitter 0.15`) and checked against the row's winner and length.
  - The 500k side's **last 3 moves** of each lost game are probed, ≤ 726 positions. That is where the loss happened or was sealed.
- **Probe.** Each position is searched by
  - the 500k side again, at the jittered budget it had (`replayed` checks that it gives the move played). This gives its depth, its nodes and whether its first iteration passed `soFirst`;
  - a much deeper reference, `search-learned-mlp:4000000+lmr:off` (8× the nodes, no reductions, so the reference does not share the LMR blind spot).
- **Where the two moves differ** (compared by the position they end on), it also records:
  - the reference's value of the move played (its search after the move, negated) next to the reference's own value;
  - the reference's best reply to the move played (its **refutation**) and that reply's rank among the opponent's moves in the `evaluate` order of an inner node (`Search.staticOrder`, 1 = first), plus its rank by the MLP;
  - the rank of the reference's move among the root moves by `evaluate` and by the MLP (the root has no LMR; reported because the question asks);
  - the 500k side's move with `+lmr:off` and with `+order:leaf` at the same budget: does it change the move played, and does it find the reference's move?
- **Reading.** Rank ≥ 4 means the move is subject to LMR at an inner node with depth ≥ 3 left. In the 500k search, the refutation sits at ply 1 with depth − 1 left, so it is reduced only when the 500k search reached depth ≥ 4.
  - The table move and the killers can lift a move ahead of its static rank. So static rank ≥ 4 is an upper bound on being reduced, not a proof.
- The diagnostic is descriptive and does not enter the rule. The summary (`probe.py`) counts the positions that:
  - differ;
  - differ and where the reference proves the move played loses while its own move does not (a "proven blunder");
  - have the refutation at rank ≥ 4, and that also at depth ≥ 4;
  - have the reference's move at rank ≥ 4;
  - had `soFirst` fire;
  - each variant fixes.

### Compute

Everything runs on `offload`, launched from prodesk1 as `claude-admin`. Nothing heavy runs on prodesk1 itself and no pod is used: `learn/runpod-hours.csv` gains no rows.
- **Binary.** `bot-tune` is built from this branch on prodesk1 (glibc 2.39), the tree of the pre-registration commit, sha256 `035f3cbf…d9e4e680fc` (`035f3cbf309c78e86ff36c679be0e4bc13c36d2dc6558d455a8bf6d9e4e680fc`). E49-S01's binary built there also ran on hp-g6 (glibc 2.35). Before the commit it passed the gate on prodesk1 (499 tests) and a smoke run of `tournament` with both modifiers and of `blindspots` at budgets of 5k–40k.
- **Planned placement:**

| job | seeds | host |
|---|---|---|
| a1, a2 | 20201–20300 (`lmr:off`) | prodesk2, prodesk3 |
| b1 | 20201–20250 (`order:leaf`) | prodesk4 |
| a3, a4 | 20301–20400 (`lmr:off`) | hp-g6 (two at once) |
| b2, b3, b4 and the four probe jobs | the rest | whichever host frees first |
- **Matches.** Each match is split by seed into four shards of 50 seeds (100 games): `shard.sh FIRST 50 VARIANT`, 3 cores each (`+RTS -N3 -A64m`, `--cpu 3`). That makes 8 jobs on prodesk2, prodesk3, prodesk4 (at most `--cpu 3`, it also serves Immich) and hp-g6 (`--no-fallback`, two jobs at once).
- **Diagnostic.** `probe.sh FIRST` makes one job per E49-S01 shard, 4 jobs.
- **Placement.** The host list in Results records where each job finished.
- **Estimate.** E49-S01 needed 40 min per 100-game shard at 1M against 500k on a prodesk with 3 cores. 500k against 500k costs about two thirds of that, and `+order:leaf` somewhat more. So the estimate is about 30–45 min per match shard on a prodesk and about twice that on hp-g6 with two jobs.
  - A diagnostic shard replays about 60 lost games, as costly as playing them. On top come about 180 probes, each 2–4 searches at 4M without reductions: about 1 h per shard.
  - In all, about 2–3 h of wall clock over the four machines.

The CSVs of a match are analysed together; they are not concatenated or edited.

## Decision rule

Committed before any game. It is applied to each match on its own. E = the Elo of the variant against `search-learned-mlp:500000`. (L, U) = its 95% interval from the **bootstrap over clusters**, as printed by `bot-tune elo` (whole Elo).

**Validity first**, as in E49-S01. A match's games count as differing if both hold:
- (a) at least 25 clusters among the counted seeds;
- (b) the largest (seat, winner, length) class holds at most 5% of the games (20 of 400).

If either fails, that match gives **no verdict**. The note says which check failed, and the owner decides.

With valid games, the first rule that holds decides:

1. **Candidate: a blind spot worth chasing** if **L > 0 and U ≥ +35**. The shortcut costs level 5 measurable strength at equal nodes, by an amount that may reach the program's bar (+35).
   - Nothing is released and the server does not change.
   - The follow-up is an **equal-time check**, with its own story and written rule: the variant against plain level 5 on the clock (`--timed`), or at node budgets scaled to equal time per move. The variant's extra time per move (ordering by the MLP), or its lost depth (no LMR), must not eat the gain.
2. **Real but small** if **L > 0 and U < +35**. The shortcut costs level 5 a little at equal nodes, below the bar. At equal time the variant can only do worse. No follow-up; the shortcut stays.
3. **No blind spot shown** if **U < +35** (and L ≤ 0). The shortcut does not cost level 5 the program's bar at equal nodes; it stays. If also U < 0, the shortcut measurably helps.
4. **Inconclusive** otherwise (L ≤ 0 and U ≥ +35). The note reports and asks the owner: another 400 games on fresh seeds, or stop.

A printed L of +0, 0 or −0 counts as L ≤ 0. The following are reported but do not change the verdict:
- the seed-level interval;
- the split by seat and by game length;
- D3;
- the time per move;
- the diagnostic.

## Known limits

- **Equal nodes, not equal time.** See Method. A candidate here is not yet a better level 5.
- **Measured against level 5 itself.** Humans and other bots reach other positions.
- **`+order:leaf` changes only the static part of the order.** The table move and the killers still come first, and the root's order is unchanged.
- **`+lmr:off` removes reductions everywhere.** A finer change (for example reducing only from a later index, or not reducing moves the MLP likes) is not measured.
- **400 games resolve about ±35 Elo**, so an effect near the bar may land under rule 4.
- **The diagnostic's reference is a deeper search, not the truth.** Its "better" is a judgement at 4M nodes without reductions. The last 3 moves of a lost game are often already lost, and then a difference means little; the "proven blunder" count separates those.
- **The flags are not recorded.** A tournament file does not record `--empty`, `--random` or `--jitter`, and a shard file is resumed only by `shard.sh`.

## Reproduce

Each job directory holds `bot-tune` (this branch, built on prodesk1) and the script. Match shard K of match X (`a`: `lmr:off`, `b`: `order:leaf`):

```
offload --where HOST --cpu 3 --mem 3G --est 1h --name e49s02-X-FIRST --dir . -- ./shard.sh FIRST 50 VARIANT
```

`shard.sh FIRST 50 lmr:off` runs

```
./bot-tune tournament a-FIRST.csv --empty --random 3 --jitter 0.15 --first FIRST --seeds 50 search-learned-mlp:500000+lmr:off search-learned-mlp:500000 +RTS -N3 -A64m -RTS
```

The diagnostic, with E49-S01's `m-FIRST.csv` in the job directory:

```
offload --where HOST --cpu 3 --mem 3G --est 1h --name e49s02-probe-FIRST --dir . -- ./probe.sh FIRST
```

Then, on prodesk1:

```
./bot-tune elo a-20201.csv a-20251.csv a-20301.csv a-20351.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv
./bot-tune elo b-20201.csv b-20251.csv b-20301.csv b-20351.csv --anchor search-learned-mlp:500000 --boot 1000 --clusters starts.csv
python3 classes.py a-all.csv search-learned-mlp:500000+lmr:off     # a-all.csv: the four files' rows under one header
python3 classes.py b-all.csv search-learned-mlp:500000+order:leaf
python3 probe.py p-*.csv
```

## Corrections after pre-registration (2026-12-20, after the first games had started)

An independent review of PR #299 came in after the rule was committed and the first shards had started. The thresholds, the validity checks and the order of the rules **stay as committed**; nothing below changes a verdict. It corrects the reasoning and the record:

- **The `+lmr:off` follow-up reasoning in rules 1 and 2 is wrong.** Equal nodes already include the depth that `+lmr:off` loses: a search without reductions spends the same budget on fewer plies, and the match measures exactly that. Its node rate (nodes per second) is about the same as with reductions, so for `+lmr:off` equal nodes is close to equal time.
  - Under rule 1 its follow-up check is mainly whether time per move rose. The equal-time concern belongs to `+order:leaf`, whose MLP ordering calls cost time.
  - Rule 2's "at equal time the variant can only do worse" holds for `+order:leaf` only. Both outcomes keep their committed meaning, and the time per move in Results is read with this in mind.
  - The same applies to "With LMR off, the search reaches less depth for the same nodes" under Equal nodes: that is part of what the match measures, not a cost it leaves out.
- **Seeds.** The pre-registered check covered whole numbers 20200–20399. A second `git grep` over all remote branches for 20400 finds only this note.
- **`replayed`** is 1 by construction: the move played comes from the same binary's replay of the game, not from the CSV. The real check is `checkTrace`: each replay must give its row's winner and length.
- **Diagnostic cost.** A probe runs one or two searches at 4M (at the position, and after the move played when the moves differ) and up to three at the 500k budget, not "2–4 at 4M".
- **hp-g6** jobs run with `--no-fallback`, as in E49-S01 (`chain.sh`).
- **An incomplete match** (a lost shard) is not covered by the rule. It would be reported as incomplete, with no verdict until its missing games are played.
- **The four CSVs are analysed together.** For `classes.py` only, their rows are joined under one header (`a-all.csv`, as in E49-S01). The files themselves are not edited.
- **`+order:leaf` under `--timed`** would also change the hard-cap fallback `quickMove`, which ranks by `soOrder`. This does not matter here: the matches play by node counts.
- **`probe.py` was sharpened before any probe ran:**
  - refutations that score at once are left out of the rank share;
  - the deeper move's root rank is labelled as having no LMR;
  - the reference's depth is reported, and the proven blunders are split by whether the reference reached deeper than 500k.
- **Code.** A modified level now has rank 0 (`search-learned-mlp+lmr:off` kept rank 5), and two tests were added. Neither changes play by node count, so the running binary (sha256 above) stays the binary of record.

## Results

_Added after the run._
