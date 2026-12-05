# Paper Soccer vs Bot — product brief

- Date: 2026-11-27; refreshed 2026-12-01 (move replay); refreshed 2026-12-05 (series of games, epic E05)
- Mode: own (2026-11-27); existing for the 2026-12-01 and 2026-12-05 refreshes, with the own-mode assumption checks kept; Owner: product owner (session user); Pass: full
- Evidence basis:
  - There is no user research, usage data or benchmark from anyone other than the owner.
  - Every claim is either the owner's decision (records D01–D22) or an untested belief.
  - Two direct accounts, both from the owner and covering the owner's own wishes:
    - 2026-12-01: as the bots' creator, the owner misses move replay whenever they analyse bot matches.
    - 2026-12-05: the owner wants to play a few games in a row, and reports that one person, not named, asked them for this. That request is second-hand and has no detail.
  - The owner believes paper soccer is fairly popular in Poland and that people would welcome a way to play it (A04). This is a belief about other people, not an observation.
  - The rules are the owner's own house rules, stated directly. The Wikipedia page the owner referenced could not be read in this session, so nothing here is checked against it.
  - The most consequential untested belief is that people other than the owner want to play paper soccer against a bot on the web (A01).
  - The 2026-12-01 refresh covered move replay only; the 2026-12-05 refresh covers series of games only. Creator mode, the bot catalogue and the bot-strength work (E13–E33) shipped after 2026-11-27 and are documented in `README.md`, `docs/engine.md` and `docs/api.md`, not here.
- Coverage: 78 claims — 68 sourced (interview 5, data 0, document 59, product 4, benchmark 0), 0 synthetic, 10 assumed; 1 entry on the collection plan. The 2026-12-01 header said 53. The 2026-11-27 header said 39; recounting that version by the same rule gives 41. These are tagged lines, not independent sources: every interview line is the owner's.
- Synthetic hypotheses outside Coverage: 0
- Definition of Ready signed by: product owner (session user), 2026-11-27.
  - Ready for: implementation planning of the first version (Scope › Now).
  - This rests on the owner's decision to proceed with outside demand untested (D12). Problems and Target group have no support beyond the owner's decisions.
  - Not ready for: public-launch work (A01).
  - Move replay (D14–D16): ready for a feature spec. Signed by the owner (session user), 2026-12-01. See the Definition of Ready addendum (existing).
  - Series of games (D17–D22): ready for a feature spec. Signed by the owner (session user), 2026-12-05. See the Definition of Ready addendum (existing) — series of games.
- Sources: `.ai/specs/research/decisions/D01-target-audience.md` … `D22-bot-series-random-opening.md`; `.ai/specs/research/interviews/2026-12-01-owner-bot-match-analysis.md`, `2026-12-05-owner-tournament-request.md`; the session requests (2026-11-27, 2026-12-01, 2026-12-05); epic E05 (#8); `docs/api.md`, `web/app.js` as read on 2026-12-01; `docs/api.md`, `docs/engine.md`, `src/PaperSoccer/Bot.hs` (`chooseMove`), `BACKWARD_COMPATIBILITY.md` as read on 2026-12-05.

## Decision summary

**Current decision (2026-12-05): series of games move from Later into scope (epic E05).**

The owner wants to play a few games in a row, and reports that one person asked them for "tournaments" (interview note 2026-12-05). The owner clarified that a tournament means a series of games between the same two opponents. They decided:
- **Two kinds of series (D17):**
  - a **series against a bot**, for every player and in `--creator`;
  - a **series between two bots**, in `--creator` only, with any catalogue bot on either side.

  A round robin of many bots, and two humans against each other, are not in scope (N06, N07, proposals). User login stays in Later (N02): the agent's default, which the owner did not challenge.
- **Scoring (D18, D20, R13):** every game is +1 for the winner and −1 for the loser, however it ends, resignation included. Being stuck now costs the same as conceding a goal; the half point of D06 and D08 is gone. A series result is therefore simply games won.
- **A series (D19, R14, R15):** best of 3 (first to 2 wins) or best of 5 (first to 3). The first game's starting side is random, then the start alternates. The board and the opponents stay the same for the whole series.
- **Variety in a bot series (D22, R16):** two search bots play the same game every time from the same start. So each game of a bot series opens with a few seeded random passes. They never go too close to the mover's own goal, and they score when the opponent's goal is reachable.
- **Storage (D21):** a series lives in server memory and is lost on a restart; accepted for now.

**What could change this:**
- The only evidence of need is the owner's own wish and one second-hand request. Interest from other players is the owner's belief (A04), accepted untested (D17).
- How many random passes, and how close to the own goal is "too close", are for the spec (Q11).

**Next action:** a feature spec for series of games (`om-spec-writing`). It settles Q11, and whether a series needs a server change or can be chained from today's games and matches in `web/`.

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

**Next action:** a feature spec for move replay (`om-spec-writing` or `om-auto-write-spec`). Done: move replay shipped in #125 (issue #119).

**Earlier decision (2026-11-27):** what the first playable version contains and which rules it follows. The owner agreed on the content below and signed off on 2026-11-27, including the default rules R01, R04 and R06 (D11).

There is no observed problem or user yet. The owner wants a public web app where anyone can play paper soccer against a bot (D01). No evidence shows whether outside players want it; the owner chose to proceed without testing that (A01, D12).

**Now:** a single game against the bot (D03), in one responsive web app for desktop and phone (D02).
- **Rules:** the owner's house rules (R01–R07).
- **Bot:** several levels, from alpha-beta at depth 2 up to deeper alpha-beta and MCTS (R11).
- **Backend:** Haskell, in two implementations, both in the first version (D04, D10). A readable reference engine, and a bitboard engine that must match it move for move (R10).

**Later:** tournaments using the scoring in R08–R09, and user login (D01, D03). On 2026-12-05 series of games moved into scope with new scoring (D17, D18); login stays later.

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
- The owner wants to play a few games in a row themselves. `[INTERVIEW]` owner, 2026-12-05 (`research/interviews/2026-12-05-owner-tournament-request.md`)
- One person, not named, asked the owner for tournaments. Reported by the owner; who they are and what exactly they asked for is unknown. `[INTERVIEW]` owner, 2026-12-05 (second-hand)
- Paper soccer is fairly popular in Poland, and people would welcome a way to play it. `[ASSUMPTION]` owner's belief, no material (A04)
- Decider for scope decisions: the product owner (session user)

## Problems, with evidence

- No observed problem has been recorded. There are no accounts from players who wanted to play paper soccer online, and none about what they use today. See the collection plan.
- The owner wants an engine they can read and understand, and a separate fast one. This is the owner's goal, a decision rather than a user problem. `[DOCUMENT]` D04
- When analysing bot matches, the owner misses a way to step through the moves "every time". This is one account of the owner's own work. How often they analyse matches, and what the missing replay costs them, were not described. `[INTERVIEW]` owner, 2026-12-01
- Today the move list is shown as arrows only and is not interactive. The board always shows every pass drawn so far. `[PRODUCT]` `web/app.js` `renderMoves`, `renderBoard`, read 2026-12-01
- Whether players other than the owner want replay after a human-vs-bot game is unknown. The owner chose to include it anyway (D14). Deferred: it does not change this decision.
- The owner wants to play a few games in a row ("play myself few games in raw"); that the opponent is a bot follows from their choice of a series against a bot (D17). How they do it today, and what is missing, was not described. `[INTERVIEW]` owner, 2026-12-05
- Today every game stands alone: a result screen offers a new game, and nothing keeps a running score across games. `[PRODUCT]` `docs/api.md` (NewGame, Game), read 2026-12-05
- In creator mode, two bots meet only in a single match. A match plays no random opening, and the search bots (`strong`, `search-access`, the learned bots) ignore the seed, so two of them play the same game whenever the same side starts. Alpha-beta bots already break exact ties by seed, and MCTS uses it for its playouts. `[PRODUCT]` `docs/api.md` (NewMatch), `src/PaperSoccer/Bot.hs` `chooseMove`, read 2026-12-05

## Product and how it stands out

- What it is: a browser game of paper soccer against a bot with several strength levels and a Haskell backend (see Scope). `[DOCUMENT]` D02, D04, D09
- What makes it different: the owner chose house rules (board sizes, half-point stuck scoring) and several bot levels. No comparison with existing apps has been made. `[ASSUMPTION]` no material (A03)

| reference | what it does well | where it falls short for our users | checked on | link |
|---|---|---|---|---|

Deferred: no existing paper-soccer apps were checked. This becomes relevant if public reach is the goal (A01, Q05).

## Goals and success criteria

- Business goal: not stated. Whether this is a learning project, a portfolio piece or a product with an audience is open (Q05).
- User outcome: a player can finish a full game against the bot at a chosen level, on desktop or phone, under rules R01–R07. `[DOCUMENT]` D02, D03, D09
- User outcome (2026-12-05): a player can play a best-of-3 or best-of-5 series against one bot and see the series score after each game and the series winner at the end (R13–R15). In `--creator`, the owner can run such a series between any two catalogue bots, with games that differ (R16). `[DOCUMENT]` D17–D22
- Primary metric, baseline, threshold, date: not set; nothing has been measured and no target was chosen.
- What must not get worse: the bitboard engine's agreement with the readable engine (R10). `[DOCUMENT]` D04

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
  - Added 2026-12-05 (epic E05), series of games (D17):
    - a series against a bot, for every player at the public levels and in `--creator` against any catalogue bot;
    - a series between two catalogue bots, in `--creator` only, opening each game per R16 (D22).

    Both are best of 3 or best of 5, scored per R13 and run per R14–R15 (D18–D21). See Key flows › Series of games.
- **Later:**
  - ~~Tournaments of many games, scored per R08–R09 (D03).~~ Moved to Now on 2026-12-05 as series of games (D17).
  - Variety inside the bots themselves (a random choice among equal or nearly equal moves, or evaluation noise), if ever wanted: a measured study, not part of this scope (D22).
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
| Series | a best-of-3 or best-of-5 run of games between the same two opponents (a player and a bot, or two bots) on one board size; it ends when one side reaches 2 or 3 wins (R14). The owner's word was "tournament"; it is not `bot-tune tournament`, the offline round robin in `docs/engine.md` | owner | players |
| Score | +1 for the winner and −1 for the loser of every game (R13); a series is decided by games won | owner | players |
| Random opening | the few seeded random passes that start each game of a bot series (R16) | owner | the owner |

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

### Series of games (D17–D22)

- Decided steps:
  - A series is best of 3 or best of 5, between the same two opponents on one board size. `[DOCUMENT]` D19, R14
  - The first game's starting side is drawn at random; after that the start alternates. `[DOCUMENT]` D19, R15
  - Each game is played under R01–R07 and R12. Its winner gets +1 and its loser −1, a resignation included (R13).
  - The series ends as soon as one side has 2 wins (best of 3) or 3 wins (best of 5) (R14).
  - In a series between two bots, each game opens with seeded random passes under R16; then the bots play. `[DOCUMENT]` D22
  - A series lives in server memory and may be lost on a restart (D21).
- Proposed steps, for the spec to confirm:
  - The player chooses best of 3 or best of 5 when starting a series, together with the board size and the bot (or, in `--creator`, the two bots). This is the agent's reading of "I imagine 2 options". `[ASSUMPTION]` agent reading of D19
  - After each game the result screen shows the series score and offers the next game; after the last game it shows the series winner. `[ASSUMPTION]` agent proposal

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
| R08 | Scores: a goal gives the scorer +1. An own goal gives the scorer −1. A stuck player gets −0.5 and their opponent +0.5. | tournaments (later) | `[DOCUMENT]` D06, D08 | superseded by R13 (2026-12-05) | tournament epic start | owner approves a superseding row | owner | none |
| R09 | Two scores are undefined: the loser's points after a normal goal, and the opponent's points after an own goal. | tournaments (later) | `[DOCUMENT]` D06, D08 (gap, Q02) | superseded by R13 (2026-12-05) | tournament epic start | owner decides | owner | none |
| R10 | For any position, the bitboard engine returns the same legal moves and game result as the readable engine. | both engines | `[DOCUMENT]` D04 | active | any rule change | owner approves a superseding row | owner | none |
| R11 | Bot levels: the weakest is alpha-beta search at depth 2. Stronger levels use deeper alpha-beta and Monte Carlo tree search. | bot | `[DOCUMENT]` D09 | active | Q03 answered | owner approves a superseding row | owner | none |
| R12 | Goal line exception to R02 and R03: the middle point of the goal line is not occupied, and a pass may run along the goal line (between the goal posts, inside the goal mouth). The two goal posts stay on the board side and remain occupied. | both engines, UI | `[DOCUMENT]` D13 | active | any rule change | owner approves a superseding row | owner | R02, R03 (goal-line part only) |
| R13 | Every game gives its winner +1 and its loser −1. A goal is won by the scorer, an own goal by the opponent of its scorer, a stuck game by the opponent of the stuck player, and a resigned game by the opponent of the side that resigned. | series | `[DOCUMENT]` D18, D20 | active | any scoring change | owner approves a superseding row | owner | R08, R09 |
| R14 | A series is best of 3 or best of 5. It ends as soon as one side has 2 wins (best of 3) or 3 wins (best of 5). | series | `[DOCUMENT]` D19 | active | unknown | owner approves a superseding row | owner | none |
| R15 | In a series, the first game's starting side is drawn at random, and the start alternates from game to game. The board size and the two opponents stay the same for the whole series. | series | `[DOCUMENT]` D19 | active | unknown | owner approves a superseding row | owner | none |
| R16 | Each game of a series between two bots opens with a few random passes, chosen by the series' seed. A random pass never brings the ball too close to the mover's own goal, and when the mover can reach the opponent's goal, it scores. The number of passes and the distance are set by the spec (Q11). | series between two bots | `[DOCUMENT]` D22 | active | unknown | owner approves a superseding row | owner | none |

## Non-goals

| Id | We are not building | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|
| N01 | Tournaments or multi-game series in the first version | deferred to a later epic | owner | superseded by D17 (2026-12-05) | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` D03 | none |
| N02 | User accounts or login in the first version | deferred to a later stage | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D01 | none |
| N03 | Native mobile apps | one responsive web app covers desktop and phone | owner | active | if store presence or offline play becomes needed | owner approves a superseding row | `[DOCUMENT]` D02 | none |
| N04 | Replay or take-back during an unfinished game or match | the owner asked for replay after the end (D14); take-back would change a live game | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01) | none |
| N05 | Server or wire-format changes, saved or exported replays, move notation | the finished Game and Match already carry every pass; persistence and notation would become protected surfaces once they exist (`BACKWARD_COMPATIBILITY.md`) | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01); data presence per `docs/api.md` | none |
| N06 | Two humans playing each other, in a single game or a series | the owner chose series against a bot and between bots, not human against human | owner | proposal | when two-player play is raised | owner approves | `[DOCUMENT]` D17 (option (c) not chosen; recording it as a non-goal is the agent's proposal) | none |
| N07 | A round robin of many bots in the browser | the owner clarified that a tournament means a series between the same two opponents; the round robin stays offline in `bot-tune tournament` | owner | proposal | unknown | owner approves | `[DOCUMENT]` D17 clarification (recording it as a non-goal is the agent's proposal) | none |

## Decisions

| Id | Date | Decision | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|---|
| D01 | 2026-11-27 | Open to anyone who can reach the web app; login later | reason not stated | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D01-target-audience.md | none |
| D02 | 2026-11-27 | One responsive web app for desktop and phone | one codebase; native apps were considered (they give store presence and offline play). Accepted agent recommendation. | owner | active | if store presence or offline play is needed | owner approves a superseding row | `[DOCUMENT]` research/decisions/D02-responsive-web.md | none |
| D03 | 2026-11-27 | A single game against the bot now; tournaments in a later epic | reason not stated; a running-score series was considered | owner | superseded by D17 for tournaments (2026-12-05); the first version it shaped has shipped | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D03-single-game-first.md | none |
| D04 | 2026-11-27 | Haskell backend in two versions: the readable engine is the reference, and the bitboard engine (if applicable) must agree with it | the owner wants to read and improve the logic, and wants performance. Also considered: a throwaway prototype, or both engines selectable at runtime. Accepted agent recommendation; the cost is keeping both in sync. | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D04-two-engines.md | none |
| D05 | 2026-11-27 | Adopt the board sizes and goal width in R05 | the owner's house rules | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D05-board-and-goal.md | none |
| D06 | 2026-11-27 | Adopt goal and own-goal scoring (R08) | a half-point stuck penalty "makes sense during tournament of many games" (owner) | owner | superseded by D18 (2026-12-05) | tournament epic start | owner approves a superseding row | `[DOCUMENT]` research/decisions/D06-scoring.md | none |
| D07 | 2026-11-27 | Adopt the pass and move rules (R02, R03) and measure sizes in squares | the owner corrected the agent's proposed base rules | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D07-move-and-pass-rules.md | none |
| D08 | 2026-11-27 | Being stuck ends the game at once, scored −0.5 / +0.5 (R07, R08) | reason not stated; fills the gap D06 left | owner | active for the game end (R07); its scoring superseded by D18 (2026-12-05) | tournament epic start | owner approves a superseding row | `[DOCUMENT]` research/decisions/D08-stuck-outcome.md | none |
| D09 | 2026-11-27 | Bot levels per R11 | reason not stated | owner | active | Q03 answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D09-bot-levels.md | none |
| D10 | 2026-11-27 | The bitboard engine is part of the first playable version | reason not stated; the alternative was to ship it after the first version | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D10-bitboard-in-first-version.md | none |
| D11 | 2026-11-27 | Confirm R01, R04 and R06 | accepted agent proposals at sign-off; keeping them as proposals was the alternative | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D11-confirmed-default-rules.md | none |
| D12 | 2026-11-27 | Proceed to implementation planning with A01 untested | the owner's choice to take the risk; interviewing players first was the alternative. Not evidence of demand. | owner | active | before public-launch work, or if Q05 is answered "product" | owner approves a superseding row | `[DOCUMENT]` research/decisions/D12-accept-demand-risk-untested.md | none |
| D13 | 2026-11-27 | At the goal mouth the middle point of the goal line is not occupied, and a pass may run along the goal line (R12) | the owner's answer to Q07 | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D13-goal-line-rules.md | R02, R03 (goal-line part only) |
| D14 | 2026-12-01 | Move replay once a game or match is over: the result screen of every human-vs-bot game, and a finished bot match (`--creator` only) | the owner misses it whenever they analyse bot matches | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D14-move-replay-after-the-end.md | none |
| D15 | 2026-12-01 | Replay steps by a whole move or by a single pass; the user switches | the owner's choice; the agent had recommended whole moves only | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D15-replay-step-move-or-pass.md | none |
| D16 | 2026-12-01 | Replay controls as in Key flows › Move replay (a clickable move list, a replay bar with a step switch and speeds, keys, auto-play), plus exclusions N04 and N05 | the owner asked the agent to propose something convenient and accepted the proposal in full | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D16-replay-controls.md | none |
| D17 | 2026-12-05 | Series of games move into scope: a series against a bot for every player and in `--creator`, and a series between any two catalogue bots in `--creator` only. Login stays later (the agent's stated default, not challenged). | one person asked the owner for "tournaments", and the owner wants to play a few games in a row. The options offered were a series against a bot, bots against each other, or human against human; the owner then clarified that a tournament means a series between the same two opponents. Outside interest is untested (A04); the agent said it would record proceeding anyway and the owner did not object. | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D17-tournaments-in-scope.md | N01; D03 (tournaments) |
| D18 | 2026-12-05 | Scoring per R13: every game +1 for the winner, −1 for the loser, whatever the ending | the owner chose the symmetric option and made being stuck count like conceding a goal. The other option offered was "loser gets 0". The owner confirmed that the ending then no longer changes points. | owner | active | any scoring change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D18-scoring-win-loss.md | D06; D08 (scoring) |
| D19 | 2026-12-05 | A series is best of 3 or best of 5 (R14); the first side is random, then alternating, with board and opponents fixed (R15) | the owner's own format; their "3:0 or 4:1" for best of 5 was corrected to first-to-3 and the owner agreed. Alternating the start was the agent's proposal, accepted; the alternative was the human always starting. | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D19-series-format.md | none |
| D20 | 2026-12-05 | A resignation counts as a lost game in a series (R13) | the owner's answer to Q09 | owner | active | any scoring change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D20-resign-loses-series-game.md | none |
| D21 | 2026-12-05 | A series lives in server memory and may be lost on a restart; no storage for now | the owner's answer to Q10; storage and login (N02) were the alternative | owner | active | when login (N02) is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D21-series-in-memory.md | none |
| D22 | 2026-12-05 | Games of a bot series open with seeded random passes, constrained per R16 | the agent offered four ways to vary the games (random opening; random choice among equal or nearly equal moves; evaluation noise) and recommended the random opening as cheap, proven in `bot-tune` and needing no bot change. The owner accepted it and added the constraint. | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D22-bot-series-random-opening.md | none |

## Riskiest assumptions

| Id | Assumption | Importance | Evidence today | If false | Smallest test | Owner | By when | Result |
|---|---|---|---|---|---|---|---|---|
| A01 | People other than the owner want to play paper soccer against a bot online `[ASSUMPTION]` owner's belief, no material | high if public reach is the goal (Q05); low for a personal or learning project | none | public hosting, polish and later login lose their purpose | interview a few recent paper-soccer players about the last time they played and how. Then share a playable build and see whether they finish games without prompting. | owner | before public-launch work | accepted untested (D12) |
| A02 | The stronger alpha-beta and MCTS levels can answer within an acceptable time on the server `[ASSUMPTION]` no material; the time limit is unset (Q03) | medium | none | the strongest levels need tuning or are cut | after both engines exist, time each level per move on 10×8 against the Q03 limit | owner | after the engines | untested |
| A03 | The house rules and bot levels set this apart from existing paper-soccer apps `[ASSUMPTION]` no comparison made | low for the first version | none | it only matters if public reach is the goal | check two or three existing apps against R01–R11 | owner | unknown | untested |
| A04 | Paper soccer is fairly popular in Poland, and people would welcome a way to play it `[ASSUMPTION]` owner's belief, 2026-12-05 | low for the owner's own play and the bot series; high if the series is meant to draw public players (Q05) | one second-hand request (interview note 2026-12-05) | the series is still useful to the owner, but polish aimed at outside players loses its purpose | ask the person who requested tournaments what they wanted and how they play today; once the series ships, see whether anyone other than the owner finishes one | owner | before public-launch work | accepted untested (D17) |

## Kill criteria

Not decided. The owner has not said what result would lead them to stop or change direction. This matters only if public reach is the goal (A01, Q05).

## Hypotheses to test

None. No synthetic walkthrough was run.

## Open questions

| Id | Question | Blocking | Who can answer | Status |
|---|---|---|---|---|
| Q01 | Base rules | — | owner | closed: settled by D07 and D11 |
| Q02 | In a tournament, how many points does the loser get after a normal goal, and the opponent after an own goal? | no; blocks only the tournament epic | owner | closed: settled by D18 and R13 (2026-12-05) |
| Q03 | How long may the bot think per move at each level? Does search depth count moves or passes? | no for the engines; yes for tuning the bot levels | owner | open (levels set by D09) |
| Q04 | Does the player choose the board size and bot level before each game? Who moves first? | no; the spec can set a default | owner | open (for a series, the first side is set by R15) |
| Q05 | What is the project for: learning, a portfolio piece, or a product with players? | no, but it decides how much A01 matters | owner | open |
| Q06 | When does the bitboard engine ship? | — | owner | closed: first version (D10) |
| Q07 | At the goal mouth: is the middle point of the goal line occupied like other side points, and can a pass run along the goal line? | yes for the engine spec; the spec should resolve it | owner | closed: settled by D13 and R12 |
| Q08 | How do the games of a series between two bots differ, and in what format is a bot "tournament" played? | yes for the bot series | owner | closed: a series between the same two bots (D17 clarification), with a random opening (D22, R16) |
| Q09 | Does a resignation count as a lost game in a series (+1 / −1)? | no | owner | closed: yes, D20 and R13 |
| Q10 | Games live in server memory only, so a series is lost on a restart, and there is no login to resume it elsewhere. Is that acceptable for now? | no | owner | closed: acceptable, D21 |
| Q11 | How many random opening passes does a bot series play, and how close to the mover's own goal is "too close" (R16)? | no; the spec proposes values and the owner approves them | owner | open |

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

## Definition of Ready addendum (existing) — series of games, 2026-12-05

- **Support for the problem:** the owner's own wish to play a few games in a row, and one second-hand request (interview note 2026-12-05). Interest from other players is a belief, accepted untested (A04, D17).
- **Affected screens:** the start screen (start a series), the game screen (series score) and the result screen (next game, series winner), on desktop and phone; in `--creator` also the "Bot kontra bot" section and the match screen.
- **Affected users:** every player who starts a series; single games stay as they are. The owner in creator mode.
- **What stays unchanged:** the rules and both engines (R01–R07, R10, R12), the bots' own move choice, single games and single matches, and move replay.
- **Impact on existing data:** none. Games, matches and series live in server memory only (D21).
- **Compatibility surfaces touched:**
  - possibly the wire format. A series against a bot might be chained in `web/` from today's NewGame, which already takes `first`, or need a new server resource;
  - the random opening (R16) needs a server change for matches, which play none today;
  - `docs/api.md` (Result) still says "No score is reported. Tournament scoring (R08) is out of scope (N01)", which the spec must update.

  The project is pre-release, so the change is allowed, additive, with `docs/api.md`, `test/ApiSpec.hs` and `web/` changed together (`BACKWARD_COMPATIBILITY.md`). The spec decides.
- **Migration and rollback:** nothing to migrate; rollback is reverting the change.
- **Decisions still open:** Q11 (values for R16), which the spec proposes.
- **Ready for:** a feature spec of both kinds of series. Signed by the owner (session user), 2026-12-05.
- **Tracker:** epic E05 (#8) still describes tournaments and login as parked. Its scope should be split when the backlog is filed: series of games become stories, login stays parked.

## Collection plan

### Do players outside the team want to play paper soccer online against a bot?

- What decision or work needs it: whether public hosting and polish are worth doing (A01), and whether a series is worth polishing for outside players (A04); relevant if Q05 is answered "product"
- Who can answer it: people who have played paper soccer recently, starting with the person who asked the owner for tournaments
- How: short interviews about the last time they played and how, including whether they played several games in a row
- Owner and by when: owner; unknown
- Template: `.ai/specs/research/templates/interview-note.md`
