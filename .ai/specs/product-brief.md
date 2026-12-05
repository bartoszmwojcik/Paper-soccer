# Paper Soccer vs Bot — product brief

- Date: 2026-11-27; refreshed 2026-12-01 (move replay); refreshed 2026-12-05 (E34, the MLP bot)
- Mode: own (2026-11-27); existing for the 2026-12-01 and 2026-12-05 refreshes, with the own-mode assumption checks kept; Owner: product owner (session user); Pass: full
- Evidence basis:
  - There is no user research, usage data or benchmark from anyone other than the owner.
  - Every claim is either the owner's decision (records D01–D16) or an untested belief.
  - One direct account (2026-12-01): the owner, as the bots' creator, misses move replay whenever they analyse bot matches. It is the only observation of need in this brief, and it covers the owner's own work only.
  - The rules are the owner's own house rules, stated directly. The Wikipedia page the owner referenced could not be read in this session, so nothing here is checked against it.
  - The most consequential untested belief is that people other than the owner want to play paper soccer against a bot on the web (A01).
  - The 2026-12-01 refresh covered move replay only. Creator mode, the bot catalogue and the bot-strength work (E13–E24) shipped after 2026-11-27 and are documented in `README.md`, `docs/engine.md` and `docs/api.md`, not here.
  - The 2026-12-05 refresh covers E34 only: the owner's decisions D17–D23 about an MLP bot, and the measured results of the learned-evaluation study (E29–E33) they rest on. Those results are measurements of bots against bots, not of players. Whether players want a stronger level 6 is untested (A07).
- Coverage: 75 claims — 64 sourced (interview 2, data 4, document 56, product 2, benchmark 0), 0 synthetic, 11 assumed; 1 entry on the collection plan. The 2026-12-01 count was 53.
- Synthetic hypotheses outside Coverage: 0
- Definition of Ready signed by: product owner (session user), 2026-11-27.
  - Ready for: implementation planning of the first version (Scope › Now).
  - This rests on the owner's decision to proceed with outside demand untested (D12). Problems and Target group have no support beyond the owner's decisions.
  - Not ready for: public-launch work (A01).
  - Move replay (D14–D16): ready for a feature spec. Signed by the owner (session user), 2026-12-01. See the Definition of Ready addendum (existing).
  - E34, the MLP bot (D17–D23): ready for a spec addendum to `.ai/specs/2026-12-01-learned-eval-bot.md` and the backlog of E34. Promotion to level 6 waits for #154 and a passing result. Signed by the owner (session user), 2026-12-05. See the Definition of Ready addendum (existing) — E34.
- Sources: `.ai/specs/research/decisions/D01-target-audience.md` … `D23-failing-variant-experiment-group.md`; `.ai/specs/research/interviews/2026-12-01-owner-bot-match-analysis.md`; the session requests (2026-11-27, 2026-12-01, 2026-12-05); `docs/api.md`, `web/app.js` as read on 2026-12-01; for E34, `.ai/specs/2026-12-01-learned-eval-bot.md`, `.ai/specs/research/2026-12-learned-eval/README.md`, `learn/runpod-hours.csv`, issues #132 and #154, `docs/api.md` and `test/BotSpec.hs` as read on 2026-12-05.

## Decision summary

**Current decision (2026-12-05): E34 — train an MLP evaluation for the bot, and what result makes it a public level.**

The learned-evaluation study (E29–E33) ended with the self-play loop's champion `it24` level with `search-access`; three settings of the loop stopped in the same region. The G3 model, trained once on games of the E08 weights, is 57 Elo above `search-access` by node count (+15 to +99) and +34 (−11 to +81) on the clock, and 44 above `it24` by node count; on the clock G3 and `it24` were even. An MLP on the same features was parked as E34 (#132). The owner decided on 2026-12-05:
- **Train two MLP variants and compare them (D19).** One learns from zero by self-play, as the study's spec decision D2 requires. The other starts from G3/E08 games or weights, then continues by self-play.
- **Success bar (D17, R13).** A variant passes only if it meets both conditions, by node count and on the 1 s clock:
  - it has the best Elo of all bots, with no bot significantly above it;
  - it beats G3, with the 95% interval of the difference excluding zero.
- **Placement (D18).** A passing MLP becomes public level 6, above `search-access`. The five existing levels stay as they are. A failing one does not go public.
- **Budget (D20).** E34 may use all 19.35 remaining December pod-hours. Each pod block is still approved before it starts.

The scope is in Scope › Now. Path B (policy/value networks with MCTS) stays out (N06).

**Cost and risk:**
- Two variants roughly double the self-play of the planned single MLP block (4 h, spec R6).
- Level 6 adds a public level: an additive change to Config and the level list (`docs/api.md`), and a new ordering pair in `test/BotSpec.hs`.
- It also needs the hard limit per move on the clock (#154) first, as the owner's G5 decision of 2026-12-05 requires.
- The CI ordering gate asks a search level to win 70% (14 of 20) against the level below at 20 000 nodes (`test/BotSpec.hs`). R13 does not imply that: in E33, G3 won 53 of 94 against `search-access` on the clock. The owner kept the 70% bar (D21), so a variant can pass R13 and still not ship.
- Money: the RunPod balance was $9.98 on 2026-12-05. 19.35 h at $0.48/h is about $9.30, so the balance, not the hours, is the tighter limit.

**What could change this:**
- The MLP may not beat the linear models at all (A04).
- Its slower leaf may cost its lead on the clock (A05).
- The bar may need more games than E33's 47 openings to show a lead over G3, and the seeded openings give only about 60 different starts (A06).

If both pass, the one with the higher Elo on the clock becomes level 6 and the other joins the classic group (D22). A failing variant joins the experiment group (D23). Level 6 must also win 70% against `search-access` in the CI ordering gate (D21).

**Next action:** an E34 addendum to the learned-eval spec (`om-spec-writing`), then its backlog.

**Earlier decision (2026-12-01): what move replay after the end of a game contains.**

The owner analyses bot-vs-bot matches and misses a way to step back through their moves every time (interview note 2026-12-01). They decided:
- **Where:** replay opens once a game or match is over (D14). It covers every kind of game the app runs:
  - the result screen of a game against a public level, with or without `--creator`;
  - the result screen of a game against a catalogue bot, `--creator` only;
  - the match screen after a bot-vs-bot match ends, `--creator` only, because matches do not exist without the flag.

  This counts a resigned game as finished. The owner confirmed that "every launch mode" means every kind of game.
- **Step size:** a whole move or a single pass. The user switches between the two (D15).
- **Controls:** clicking the move list, step buttons, keys and an optional auto-play. These were proposed by the agent and the owner accepted them in full (D16, see Key flows).

The scope is in Scope › Now. Replay of an unfinished game and any server change are excluded (N04, N05).

**Cost and risk:** every finished Game and Match already carries all its passes with their move index (`docs/api.md`), including a resigned game. The agent's reading is that replay can live in `web/` alone and the wire format can stay as it is; the spec should confirm this.

**What could change this:** nothing known blocks it. The only evidence of need is the owner's own analysis work. Whether other players use replay after a human-vs-bot game is unknown and does not block, because the owner chose to include it (D14).

**Next action:** a feature spec for move replay (`om-spec-writing` or `om-auto-write-spec`).

**Earlier decision (2026-11-27):** what the first playable version contains and which rules it follows. The owner agreed on the content below and signed off on 2026-11-27, including the default rules R01, R04 and R06 (D11).

There is no observed problem or user yet. The owner wants a public web app where anyone can play paper soccer against a bot (D01). No evidence shows whether outside players want it; the owner chose to proceed without testing that (A01, D12).

**Now:** a single game against the bot (D03), in one responsive web app for desktop and phone (D02).
- **Rules:** the owner's house rules (R01–R07).
- **Bot:** several levels, from alpha-beta at depth 2 up to deeper alpha-beta and MCTS (R11).
- **Backend:** Haskell, in two implementations, both in the first version (D04, D10). A readable reference engine, and a bitboard engine that must match it move for move (R10).

**Later:** tournaments using the scoring in R08–R09, and user login (D01, D03).

**What could change this:**
- No outside demand is known (A01).
- The think-time limit per move is unset (Q03), which affects whether the stronger levels are practical (A02).
- Edge cases at the goal mouth are still open (Q07).

The 2026-11-27 next action (specify the rules engines, then time the bot levels) is superseded. Both engines and the bot levels have since been built (`README.md`), and Q07 was closed by D13. Q03 is still open in this brief.

## Vision

Anyone with a browser, on desktop or phone, can play paper soccer against a computer opponent. The owner gets a readable Haskell engine they can study and improve, with a faster bitboard engine behind it. This is the owner's intended direction, not a demonstrated benefit. `[DOCUMENT]` D01, D02, D04

## Target group and stakeholders

- Customer (pays): none; no payment model has been discussed. Deferred until it matters.
- User (uses): anyone who can reach the web app, playing anonymously at first. `[DOCUMENT]` D01
- Outside players want to play paper soccer against a bot online. `[ASSUMPTION]` owner's belief, no material (A01)
- Stakeholders: the owner, who builds the engines, reads the readable one and proposes improvements. `[DOCUMENT]` D04
- The owner, as the bots' creator, analyses bot-vs-bot matches in creator mode. `[INTERVIEW]` owner, 2026-12-01 (`research/interviews/2026-12-01-owner-bot-match-analysis.md`)
- The owner studies and tunes the bots; E34 is the owner's study of a learned MLP evaluation. `[DOCUMENT]` #132, D19
- If the MLP passes, its users are players of the public levels, who would get a sixth, strongest level. `[DOCUMENT]` D18
- Players want a level stronger than `search-access`. `[ASSUMPTION]` owner's belief, no material (A07)
- Decider for scope decisions: the product owner (session user)

## Problems, with evidence

- No observed problem has been recorded. There are no accounts from players who wanted to play paper soccer online, and none about what they use today. See the collection plan.
- The owner wants an engine they can read and understand, and a separate fast one. This is the owner's goal, a decision rather than a user problem. `[DOCUMENT]` D04
- When analysing bot matches, the owner misses a way to step through the moves "every time". This is one account of the owner's own work. How often they analyse matches, and what the missing replay costs them, were not described. `[INTERVIEW]` owner, 2026-12-01
- Today the move list is shown as arrows only and is not interactive. The board always shows every pass drawn so far. `[PRODUCT]` `web/app.js` `renderMoves`, `renderBoard`, read 2026-12-01
- Whether players other than the owner want replay after a human-vs-bot game is unknown. The owner chose to include it anyway (D14). Deferred: it does not change this decision.
- E34 starts from a research question rather than a player's problem: how far a learned evaluation can go beyond the linear models. The observations below are bot-against-bot measurements from the study (`.ai/specs/research/2026-12-learned-eval/README.md`).
- The linear self-play loop reached the level of `search-access` within six iterations and then stayed there. More iterations, five times the nodes and more varied games added nothing measurable (control matches +236 to +282 Elo against `search-access` at +237, seeds 3001–3030, 2026-12-03). `[DATA]` research README, "The control Elo curve"
- G3, the same features and linear form trained once on games of the E08 weights, is 57 Elo above `search-access` by node count (+15 to +99) and +34 on the clock (−11 to +81). It is 44 Elo above the loop's champion `it24` by node count (+3 to +89); on the 1 s clock the difference is +4 for `it24` (−52 to +61). `[DATA]` research README, "The differences, with their intervals" (47 seeds, 2026-12-04)
- Both learned bots lose long games much more often than `search-access`: in games of 45 complete moves or more, G3 scored 52% and `it24` 48%, against 76% for `search-access`. In the endgame with both goals sealed the two models disagree on the parity weight, and such positions are about 0.4% of the training rows. `[DATA]` research README, "Games by length", "What the model learned"
- On the 1 s clock a search move can take far longer than 1 s late in a game (up to 77 s for G3, 38 s for the public `search-access`). `[DATA]` research README, "On the 1 s clock"; #154

## Product and how it stands out

- What it is: a browser game of paper soccer against a bot with several strength levels and a Haskell backend (see Scope). `[DOCUMENT]` D02, D04, D09
- What makes it different: the owner chose house rules (board sizes, half-point stuck scoring) and several bot levels. No comparison with existing apps has been made. `[ASSUMPTION]` no material (A03)

| reference | what it does well | where it falls short for our users | checked on | link |
|---|---|---|---|---|

Deferred: no existing paper-soccer apps were checked. This becomes relevant if public reach is the goal (A01, Q05).

## Goals and success criteria

- Business goal: not stated. Whether this is a learning project, a portfolio piece or a product with an audience is open (Q05).
- User outcome: a player can finish a full game against the bot at a chosen level, on desktop or phone, under rules R01–R07. `[DOCUMENT]` D02, D03, D09
- Primary metric, baseline, threshold, date: not set; nothing has been measured and no target was chosen.
- What must not get worse: the bitboard engine's agreement with the readable engine (R10). `[DOCUMENT]` D04
- E34 outcome: an MLP bot that meets the bar in R13 becomes public level 6; otherwise the study records what the MLP learned and no public level changes. `[DOCUMENT]` D17, D18
- E34 must not make the existing public levels worse: they stay as they are, and their ordering test stays green. `[DOCUMENT]` D18

## Scope

- **Now (first playable version):**
  - A single game: one human against the bot (D03).
  - The rules: R01–R07.
  - Bot levels per R11.
  - Readable Haskell engine and bitboard Haskell engine, with tests that check they agree (D04, D10, R10).
  - A responsive web UI for desktop and phone (D02).
  - Anonymous play (D01).
  - Added 2026-12-01: move replay once a game or match is over (D14). It covers the result screen of every game, plus a finished bot match in `--creator`. The step is a whole move or a single pass (D15), with the controls in D16. Frontend only, in `web/`. See Key flows › Move replay.
  - This list predates creator mode, the bot catalogue and bot-vs-bot matches (E13–E24). Those are described in `README.md` and `docs/api.md`.
  - Added 2026-12-05, E34 (#132):
    - an MLP evaluation on the study's features (spec M4), in two variants, from zero and bootstrapped (D19);
    - their training within the pod budget (D20);
    - a final tournament against every bot by node count and on the 1 s clock, judged by R13 (D17);
    - if a variant passes, public level 6 (D18), after the hard limit per move on the clock (#154).
    - The research record gets the result either way.
- **Later:**
  - Tournaments of many games, scored per R08–R09 (D03).
  - User login (D01).
- **Not doing:** see Non-goals

## Domain glossary

| Term | Meaning | Owned by | Visible to |
|---|---|---|---|
| Pass | one step of the ball along one segment to a neighbouring grid point (R02) | owner | players |
| Move | a player's sequence of passes. It ends when a pass lands on a point that was not occupied (R03). | owner | players |
| Occupied point | a point that a used segment touches, or any point on the board sides (R03) | owner | players |
| Stuck | the player whose turn it is has no legal pass (R07). The owner's phrase is "finished in the corner". | owner | players |
| Board 8×8 / 10×8 | length × width in squares: 10×8 is 10 long (goal to goal) and 8 wide; 8×8 is square (R05) | owner | players |
| Readable engine | the reference Haskell implementation, written for understanding (D04) | owner | developers |
| Bitboard engine | the performance Haskell implementation, which must agree with the readable engine (D04, R10) | owner | developers |
| G3 | `search-learned-g3:200000`: the linear learned model trained once on self-play games of the E08 weights (E31); the strongest bot by node count in E33 | owner | creator mode (classic group) |
| MLP | a small neural network (one or two hidden layers) evaluating positions from the study's features (spec M4) | owner | developers |
| By node count / on the clock | two ways bots are measured: each move searches a fixed number of positions (200 000), or thinks up to 1 s as the public levels do on the server | owner | developers |

## Key flows

- Current state: deferred; there is no current product and no observed player workflow.
- Future state (agent proposal):
  - The player opens the app on desktop or phone.
  - They choose the board size and bot level (Q04), then start a game.
  - The player and the bot take turns making moves, each move made of passes.
  - The game ends on a goal, an own goal or a stuck player (R06, R07).
  - The result is shown.
  - Who moves first is open (Q04). `[ASSUMPTION]` agent proposal

### Move replay (D14–D16)

- When it opens: a human-vs-bot game has a result (goal, own goal, stuck or resign), against a public level or, in `--creator`, a catalogue bot. A bot match opens replay once it has a result and its last pass is drawn; matches exist only in `--creator`. `[DOCUMENT]` D14
- What it uses: the Game's or Match's `passes`, each carrying its `move` index. A resigned game keeps its passes. `[PRODUCT]` `docs/api.md` (Game, Match); `src/PaperSoccer/Api.hs` resign
- The board is redrawn from a prefix of that list, without any server request. This was the agent's proposal and the owner confirmed it (D16, N05). `[DOCUMENT]` D16
- Step size: a whole move or a single pass, switched by the user. `[DOCUMENT]` D15
- The flow below was proposed by the agent and confirmed by the owner (D16):
  - The board first shows the final position, as today. A replay bar under the board shows ⏮ ◀ ▶ ⏭, ⏯, a step switch "ruch | podanie" and a position indicator, e.g. "ruch 12 / 31 · podanie 2 / 3".
  - Clicking an entry in the move list shows the board right after that move. Passes after it disappear from the board. Later entries stay in the list, faded, so the user can jump forward again. The current entry is highlighted and scrolled into view.
  - ◀ ▶ and the ← → keys step by the chosen unit. Shift+← → steps by the other unit. Home and End (and ⏮ ⏭) go to the empty board and to the final position.
  - ⏯ plays forward from the current position and stops at the end. Its speed uses the slow/normal/fast choice the match screen already has (`SPEEDS` in `web/app.js`). The replay bar shows the same speed choice, so it is also there on the result screen, which has none today.
  - The goal or stuck mark and the result card show only at the final position. Stepping back hides the mark, and the card shows "przeglądasz pozycję po ruchu N".
  - A single forward step draws with the pen animation; a jump redraws at once.
  - "New game" and "new match" work as today and leave replay.

## Business rules

| Id | Rule | Applies to | Source | Status | Review by | Required path to change | Owner | Supersedes |
|---|---|---|---|---|---|---|---|---|
| R01 | The ball starts at the centre point of the board. | both engines, UI | `[DOCUMENT]` D11 (accepted agent proposal) | active | any rule change | owner approves a superseding row | owner | none |
| R02 | A pass moves the ball from its current point to one of the 8 neighbouring grid points, along a segment that has not been used. Segments on the board sides count as used, so the ball never passes along a side. | both engines | `[DOCUMENT]` D07 | active | any rule change | owner approves a superseding row | owner | none |
| R03 | A move is one player's sequence of passes. It ends when a pass lands on a point that was not occupied before. A point is occupied if a used segment touches it, or if it lies on a board side. Landing on an occupied point means the same player must pass again. | both engines | `[DOCUMENT]` D07 | active | any rule change | owner approves a superseding row | owner | none |
| R04 | Passing the ball into the opponent's goal wins the game. Passing it into your own goal loses it. | both engines | `[DOCUMENT]` D11 (accepted agent proposal) | active | any rule change | owner approves a superseding row | owner | none |
| R05 | The board is 8×8 or 10×8 squares. The longer side is the length, goal to goal. Each goal is 2 segments wide on a short side. | both engines, UI | `[DOCUMENT]` D05, D07 | active | any rule change | owner approves a superseding row | owner | none |
| R06 | The game ends at once on a goal or an own goal. | both engines | `[DOCUMENT]` D11 (accepted agent proposal) | active | any rule change | owner approves a superseding row | owner | none |
| R07 | If the player whose turn it is has no legal pass, they are stuck and the game ends at once. | both engines | `[DOCUMENT]` D08 | active | any rule change | owner approves a superseding row | owner | none |
| R08 | Scores: a goal gives the scorer +1. An own goal gives the scorer −1. A stuck player gets −0.5 and their opponent +0.5. | tournaments (later) | `[DOCUMENT]` D06, D08 | active | tournament epic start | owner approves a superseding row | owner | none |
| R09 | Two scores are undefined: the loser's points after a normal goal, and the opponent's points after an own goal. | tournaments (later) | `[DOCUMENT]` D06, D08 (gap, Q02) | proposal | tournament epic start | owner decides | owner | none |
| R10 | For any position, the bitboard engine returns the same legal moves and game result as the readable engine. | both engines | `[DOCUMENT]` D04 | active | any rule change | owner approves a superseding row | owner | none |
| R11 | Bot levels: the weakest is alpha-beta search at depth 2. Stronger levels use deeper alpha-beta and Monte Carlo tree search. | bot | `[DOCUMENT]` D09 | active | Q03 answered | owner approves a superseding row | owner | none |
| R12 | Goal line exception to R02 and R03: the middle point of the goal line is not occupied, and a pass may run along the goal line (between the goal posts, inside the goal mouth). The two goal posts stay on the board side and remain occupied. | both engines, UI | `[DOCUMENT]` D13 | active | any rule change | owner approves a superseding row | owner | R02, R03 (goal-line part only) |
| R13 | An E34 MLP variant becomes a public level only if it meets both conditions, both by node count (tournament of the full panel) and on the 1 s clock (series of the top bots): (1) it is first by Elo point estimate, with no other bot significantly above it; (2) its difference to G3 (`search-learned-g3:200000`) has a 95% interval, from resampling over seeds, that excludes zero. It also needs the hard limit per move on the clock (#154) first. | public levels, E34 | `[DOCUMENT]` D17, D18; G5 decision of 2026-12-05 (research README) | active | when E34's final tournament is planned | owner approves a superseding row | owner | none |

## Non-goals

| Id | We are not building | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|
| N01 | Tournaments or multi-game series in the first version | deferred to a later epic | owner | active | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` D03 | none |
| N02 | User accounts or login in the first version | deferred to a later stage | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D01 | none |
| N03 | Native mobile apps | one responsive web app covers desktop and phone | owner | active | if store presence or offline play becomes needed | owner approves a superseding row | `[DOCUMENT]` D02 | none |
| N04 | Replay or take-back during an unfinished game or match | the owner asked for replay after the end (D14); take-back would change a live game | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01) | none |
| N05 | Server or wire-format changes, saved or exported replays, move notation | the finished Game and Match already carry every pass; persistence and notation would become protected surfaces once they exist (`BACKWARD_COMPATIBILITY.md`) | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01); data presence per `docs/api.md` | none |
| N06 | Path B in E34: policy/value networks with MCTS, or a network on the raw board alone | E34 keeps the learned evaluation inside the existing search (path A) on the study's hand-designed features; spec Q2 still allows a small raw part next to them | owner | active | if the MLP stage fails R13 | owner approves a superseding row | `[DOCUMENT]` spec `.ai/specs/2026-12-01-learned-eval-bot.md` D1 and Q2 (owner, 2026-12-01) | none |

## Decisions

| Id | Date | Decision | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|---|
| D01 | 2026-11-27 | Open to anyone who can reach the web app; login later | reason not stated | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D01-target-audience.md | none |
| D02 | 2026-11-27 | One responsive web app for desktop and phone | one codebase; native apps were considered (they give store presence and offline play). Accepted agent recommendation. | owner | active | if store presence or offline play is needed | owner approves a superseding row | `[DOCUMENT]` research/decisions/D02-responsive-web.md | none |
| D03 | 2026-11-27 | A single game against the bot now; tournaments in a later epic | reason not stated; a running-score series was considered | owner | active | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D03-single-game-first.md | none |
| D04 | 2026-11-27 | Haskell backend in two versions: the readable engine is the reference, and the bitboard engine (if applicable) must agree with it | the owner wants to read and improve the logic, and wants performance. Also considered: a throwaway prototype, or both engines selectable at runtime. Accepted agent recommendation; the cost is keeping both in sync. | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D04-two-engines.md | none |
| D05 | 2026-11-27 | Adopt the board sizes and goal width in R05 | the owner's house rules | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D05-board-and-goal.md | none |
| D06 | 2026-11-27 | Adopt goal and own-goal scoring (R08) | a half-point stuck penalty "makes sense during tournament of many games" (owner) | owner | active | tournament epic start | owner approves a superseding row | `[DOCUMENT]` research/decisions/D06-scoring.md | none |
| D07 | 2026-11-27 | Adopt the pass and move rules (R02, R03) and measure sizes in squares | the owner corrected the agent's proposed base rules | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D07-move-and-pass-rules.md | none |
| D08 | 2026-11-27 | Being stuck ends the game at once, scored −0.5 / +0.5 (R07, R08) | reason not stated; fills the gap D06 left | owner | active | tournament epic start | owner approves a superseding row | `[DOCUMENT]` research/decisions/D08-stuck-outcome.md | none |
| D09 | 2026-11-27 | Bot levels per R11 | reason not stated | owner | active | Q03 answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D09-bot-levels.md | none |
| D10 | 2026-11-27 | The bitboard engine is part of the first playable version | reason not stated; the alternative was to ship it after the first version | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D10-bitboard-in-first-version.md | none |
| D11 | 2026-11-27 | Confirm R01, R04 and R06 | accepted agent proposals at sign-off; keeping them as proposals was the alternative | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D11-confirmed-default-rules.md | none |
| D12 | 2026-11-27 | Proceed to implementation planning with A01 untested | the owner's choice to take the risk; interviewing players first was the alternative. Not evidence of demand. | owner | active | before public-launch work, or if Q05 is answered "product" | owner approves a superseding row | `[DOCUMENT]` research/decisions/D12-accept-demand-risk-untested.md | none |
| D13 | 2026-11-27 | At the goal mouth the middle point of the goal line is not occupied, and a pass may run along the goal line (R12) | the owner's answer to Q07 | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D13-goal-line-rules.md | R02, R03 (goal-line part only) |
| D14 | 2026-12-01 | Move replay once a game or match is over: the result screen of every human-vs-bot game, and a finished bot match (`--creator` only) | the owner misses it whenever they analyse bot matches | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D14-move-replay-after-the-end.md | none |
| D15 | 2026-12-01 | Replay steps by a whole move or by a single pass; the user switches | the owner's choice; the agent had recommended whole moves only | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D15-replay-step-move-or-pass.md | none |
| D16 | 2026-12-01 | Replay controls as in Key flows › Move replay (a clickable move list, a replay bar with a step switch and speeds, keys, auto-play), plus exclusions N04 and N05 | the owner asked the agent to propose something convenient and accepted the proposal in full | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D16-replay-controls.md | none |
| D17 | 2026-12-05 | The MLP bot's success bar, by node count and on the 1 s clock: the best Elo of all bots and a lead over G3 whose interval excludes zero (R13) | the owner's own bar; measurement and strictness were the agent's recommendations, accepted. The agent's first proposal, beating `search-access` on the clock, was not taken | owner | active | when E34's final tournament is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D17-mlp-success-bar.md | none |
| D18 | 2026-12-05 | A passing MLP bot becomes public level 6, above `search-access`; the five existing levels stay | the owner's choice over replacing level 5 or the catalogue only | owner | active | if level 6 is too slow on the server, or if a sixth level confuses players | owner approves a superseding row | `[DOCUMENT]` research/decisions/D18-mlp-public-level-6.md | none |
| D19 | 2026-12-05 | Train two MLP variants, from zero by self-play and bootstrapped from G3/E08 games or weights, and compare them | G3 suggests the training games matter; the owner chose to test both rather than pick one | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D19-mlp-two-training-variants.md | spec D2 (2026-12-01), for the bootstrapped variant only |
| D20 | 2026-12-05 | E34 may use all remaining December pod-hours (19.35 h); each block is still approved before it starts | the owner's choice over 8 h or 12 h | owner | active | if other December work needs pod time | owner approves a superseding row | `[DOCUMENT]` research/decisions/D20-e34-pod-budget.md | none |
| D21 | 2026-12-05 | Level 6 must also win at least 70% (14 of 20 at 20 000 nodes) against `search-access` in the CI ordering gate | the owner kept the bar of every search pair rather than lower it as issue #60 did | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D21-level-6-ci-gate-70.md | none |
| D22 | 2026-12-05 | If both MLP variants pass, the one with the higher Elo on the 1 s clock becomes level 6; the other joins the classic group | accepted agent proposal; preferring the from-zero variant was the alternative | owner | active | if the two cannot be told apart on the clock | owner approves a superseding row | `[DOCUMENT]` research/decisions/D22-both-pass-higher-clock-elo.md | none |
| D23 | 2026-12-05 | An MLP variant that fails R13 joins the catalogue's experiment group with its measured Elo | accepted agent proposal, as spec I3 did for `search-learned:N`; classic-if-strong and not catalogued were the alternatives | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D23-failing-variant-experiment-group.md | none |

## Riskiest assumptions

| Id | Assumption | Importance | Evidence today | If false | Smallest test | Owner | By when | Result |
|---|---|---|---|---|---|---|---|---|
| A01 | People other than the owner want to play paper soccer against a bot online `[ASSUMPTION]` owner's belief, no material | high if public reach is the goal (Q05); low for a personal or learning project | none | public hosting, polish and later login lose their purpose | interview a few recent paper-soccer players about the last time they played and how. Then share a playable build and see whether they finish games without prompting. | owner | before public-launch work | accepted untested (D12) |
| A02 | The stronger alpha-beta and MCTS levels can answer within an acceptable time on the server `[ASSUMPTION]` no material; the time limit is unset (Q03) | medium | none | the strongest levels need tuning or are cut | after both engines exist, time each level per move on 10×8 against the Q03 limit | owner | after the engines | untested |
| A03 | The house rules and bot levels set this apart from existing paper-soccer apps `[ASSUMPTION]` no comparison made | low for the first version | none | it only matters if public reach is the goal | check two or three existing apps against R01–R11 | owner | unknown | untested |
| A04 | An MLP on the study's features plays measurably stronger than the linear models `[ASSUMPTION]` the owner's and the study's bet; the linear plateau is measured, its cause is not | high: it is the reason for E34 | none for the MLP; the linear plateau and G3's lead are measured (Problems) | E34 ends with no public level, and the record says what the MLP learned | E34's own tournament, judged by R13 | owner | E34's final tournament | untested |
| A05 | The MLP's leaf is cheap enough that its lead survives the 1 s clock `[ASSUMPTION]` no material; the linear leaf was measured (spec M2), an MLP leaf was not | high for level 6, which plays on the clock | none | a variant may pass by node count and fail on the clock, and R13 fails | measure the MLP leaf cost per 200 000 nodes against the linear `LearnedEval`, as spec M2, before training at scale | owner | before the first E34 pod block | untested |
| A06 | A lead over G3 large enough for R13 can be shown with the games the budget allows `[ASSUMPTION]` no material; E33's 47 openings gave intervals of about ±40 Elo by node count and ±50–60 on the clock, and four seeded passes give only about 60 different openings, all already seen by the learned bots | medium | E33 interval widths; research README, "The final tournament", setup | a real but small lead shows as "not significant", and the bar fails | before E34's final tournament, size it from E33's interval widths and decide where the extra openings come from if about 60 are not enough | owner | when the final tournament is planned | untested |
| A07 | Players want a level stronger than `search-access` `[ASSUMPTION]` owner's belief, no material | low for the study; matters for level 6 if public reach is the goal (Q05) | none | level 6 adds a public level nobody plays | see A01; watch whether anyone picks level 6 once it exists | owner | unknown | untested |

## Kill criteria

Not decided. The owner has not said what result would lead them to stop or change direction. This matters only if public reach is the goal (A01, Q05).

E34: if no MLP variant meets R13 and the CI gate (D21), no public level changes; a failing variant joins the experiment group (D23). The result is recorded in the research record (D17, D18). Whether a slow MLP leaf (A05) stops E34 before the pod blocks is not decided.

## Hypotheses to test

None. No synthetic walkthrough was run.

## Open questions

| Id | Question | Blocking | Who can answer | Status |
|---|---|---|---|---|
| Q01 | Base rules | — | owner | closed: settled by D07 and D11 |
| Q02 | In a tournament, how many points does the loser get after a normal goal, and the opponent after an own goal? | no; blocks only the tournament epic | owner | open (stuck case closed by D08) |
| Q03 | How long may the bot think per move at each level? Does search depth count moves or passes? | no for the engines; yes for tuning the bot levels | owner | open (levels set by D09) |
| Q04 | Does the player choose the board size and bot level before each game? Who moves first? | no; the spec can set a default | owner | open |
| Q05 | What is the project for: learning, a portfolio piece, or a product with players? | no, but it decides how much A01 matters | owner | open |
| Q06 | When does the bitboard engine ship? | — | owner | closed: first version (D10) |
| Q07 | At the goal mouth: is the middle point of the goal line occupied like other side points, and can a pass run along the goal line? | yes for the engine spec; the spec should resolve it | owner | closed: settled by D13 and R12 |
| Q08 | If both MLP variants pass R13, which one becomes level 6? | — | owner | closed: settled by D22 |
| Q09 | Where does an MLP variant that fails R13 go? | — | owner | closed: settled by D23 |
| Q10 | Must level 6 also clear the CI ordering gate's 70% against `search-access`? | — | owner | closed: yes, settled by D21 |

## Definition of Ready addendum (own)

- **Support for Problems and Target group:** none beyond the owner's decisions. The owner accepted A01 untested (D12); that is permission to take the risk, not evidence.
- **Decisions still open in Now:** Q07 (goal-mouth edge case, which the spec must resolve) and Q03 (think time, needed to tune the bot levels).
- **Ready for:** implementation planning of Scope › Now. Signed by the owner on 2026-11-27.
- **Not ready for:** public-launch work (A01).

## Definition of Ready addendum (existing) — move replay, 2026-12-01

- **Support for the problem:** one account from the owner about their own bot-match analysis (interview note 2026-12-01). It supports the owner's need. It does not support a need among other players, and the owner chose to include the human-vs-bot result screen anyway (D14).
- **Affected screens:** the result screen (`#result/<id>`) and the match screen after the end (`#match/<id>`), on desktop and phone. The start screen and the screen of a game still in progress are unchanged.
- **Affected users:** every player after a finished game, and the owner in creator mode after a bot match.
- **What stays unchanged:** rules and both engines, the bot, the API, and play during a game.
- **Impact on existing data:** none; games stay in server memory only.
- **Compatibility surfaces touched:** none, provided N05 holds. The frontend checks (`node web/check.mjs`) and the creator-mode browser test (`.ai/specs/2026-11-30-creator-mode-browser-test.md`) must stay green.
- **Migration and rollback:** a frontend-only change; rollback is reverting `web/`.
- **Decisions still open:** none. D16, N04, N05 and the reading of "every launch mode" were confirmed on 2026-12-01.
- **For the spec, not the owner:**
  - A game resigned mid-move, after a bounce, ends with a partial move.
  - A game can be resigned before any pass.
  - Today the goal and stuck marks are computed from the final ball, not from the position on screen.
- **Ready for:** a feature spec. Signed by the owner (session user), 2026-12-01.

## Definition of Ready addendum (existing) — E34, the MLP bot, 2026-12-05

- **Support for the problem:** the study's measurements of bots against bots (Problems). They support a research question, how far a learned evaluation can go. They do not support a player need for a stronger level (A07).
- **Affected users:** the owner, who runs the study. If a variant passes, players of the public levels, who get a sixth level.
- **What stays unchanged:** the rules and both engines. The five public levels and their ids, ranks and clocks also stay, and so do the catalogue bots and their recorded results.
- **Compatibility surfaces touched, only on promotion:**
  - Config's public level list gains rank 6, an additive change. The rank-6 entry needs an `evaluation` value for the learned evaluation, which the public list does not carry today (`docs/api.md`). `docs/api.md`, `test/ApiSpec.hs` and `web/` change together (`BACKWARD_COMPATIBILITY.md`).
  - The ordering test in `test/BotSpec.hs` gains the pair `search-access` < level 6, and its exact list of level ids changes. That pair keeps the 70% bar (D21).
  - The training itself touches only `learn/`, `bot-tune` and the learned evaluation.
- **Prerequisite for promotion:** #154, a hard limit per move on the clock (owner's G5 decision, 2026-12-05).
- **Migration and rollback:** none for data; rollback of a promotion is removing rank 6, before the first release a pre-release change.
- **Decisions still open:** whether to stop if the MLP leaf is too slow (A05, Kill criteria); it does not block the spec. Q08–Q10 were settled by D21–D23.
- **For the spec, not the owner:**
  - the network's size within M4;
  - how variant (b) bootstraps, from G3/E08 games or from G3's weights;
  - the iteration plan within D20;
  - the number of games and the source of openings for R13 (A06);
  - whether to add spec Q2's small raw part next to the features;
  - the clock series for R13 runs after #154, so it measures the bots as the server will play them;
  - the clock panel ("the top bots");
  - the `layers` format of the model file.
- **Ready for:** an E34 addendum to `.ai/specs/2026-12-01-learned-eval-bot.md`, then its backlog. Signed by the owner (session user), 2026-12-05.
- **Not ready for:** promoting a bot to level 6 until a variant passes R13 and the 70% gate (D21), and #154 is done.

## Collection plan

### Do players outside the team want to play paper soccer online against a bot?

- What decision or work needs it: whether public hosting and polish are worth doing (A01); relevant if Q05 is answered "product"
- Who can answer it: people who have played paper soccer recently
- How: short interviews about the last time they played and how
- Owner and by when: owner; unknown
- Template: `.ai/specs/research/templates/interview-note.md`
