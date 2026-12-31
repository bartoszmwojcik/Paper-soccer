# ⚽ Paper Soccer

**The classic pencil-and-paper game you once played in the back of a school notebook — now in your browser, against a bot that really fights back.** ✏️📓

🌐 **Play online now: [papersoccer.byst.re](https://papersoccer.byst.re)** — nothing to install.

<p align="center">
  <img src="docs/screenshots/game.png" alt="A game in progress: blue and red lines criss-cross the squared-paper pitch, rings show where the ball can go next" width="720">
</p>

## 🎲 The game

Two players, one ball, one sheet of squared paper.

- 🟦 The ball starts on the centre spot. On your turn you **pass it to a neighbouring point**: up, down, sideways or diagonally, drawing a line as you go.
- ✋ **No line can be drawn twice.** You can't pass along the edge of the pitch either.
- 🔁 **Land on a point that already has a line, and you bounce: pass again!** Clever bounce chains can carry the ball across the whole pitch in a single turn.
- 🥅 **Put the ball into your opponent's goal and you win.** Put it into your own goal and you lose. 😬
- 🧱 **Trap your opponent** so they have no free pass left, and you win too.

The rules fit in five lines, but every game turns into a duel of traps, bounce chains and last-second escapes. 🧠

## 📱 The app

<p align="center">
  <img src="docs/screenshots/start.png" alt="The start screen: the pitch with a demo rally ending in a goal, the cards to play the bot, train or play a friend, and the row to join with a code" width="720">
</p>

- 🤖 **Five bot levels.** Level 1 is friendly, level 4 guards the way into its own goal, and level 5 is the strongest bot of all, trained by playing itself. Can you beat them all?
- 🎓 **A trainer that grades your moves.** Play a training game and see what every move was worth, what would have been better, and take moves back. See [Training mode](#-training-mode).
- 🏆 **A single game or a series.** Play first to 2 wins (best of 3) or first to 3 wins (best of 5); you take turns to start.
- 👥 **Play a friend.** Pick "Play a friend", then send the short link, show the QR code or read out the 6-character game code (they type it under "Got a code from a friend?"), and play on your own devices: no login, just a nickname each. An invite waits an hour, and a player who makes no pass for 10 minutes loses by timeout. Lost? Press "Rematch": when your friend agrees, a new game starts for both of you, with no new link or code.
- 📚 **Keep your games (optional).** On a server with accounts turned on, create an account with just a username and an authenticator app: no password, no email. "Store my games" is on from the start (turn it off any time on the account screen), and every game you play is kept in "My games", ready to replay and to go over with the trainer. You can delete the account yourself, with a fresh code; the "Privacy" page says what the site stores and why. Playing never needs an account.
- 📐 **Two pitches:** the classic 10 × 8, or a square 8 × 8 for a shorter game.
- 💍 **Rings show every legal pass**, so you never have to wonder whether a move is allowed.
- ⏪ **Replay** any finished game move by move (or pass by pass) and find the moment it slipped away.
- 🌙 **Light and night themes**, 🇬🇧 English and 🇵🇱 Polish (both in the corner toolbar), and a hand-drawn notebook look that works on a phone, a tablet and a desktop.

<p align="center">
  <img src="docs/screenshots/series-night.png" alt="The night theme: the bot is stuck and you win game 1 of a best-of-3 series" width="720">
</p>

### 🎓 Training mode

<p align="center">
  <img src="docs/screenshots/training.png" alt="A training game: grades beside every move, the win-chance bar at 68%, a card that calls your last move a blunder (best 68%, this 32%), and the trainer's better move drawn in green on the pitch" width="720">
</p>

Pick "Training" on the start screen and play any bot level with a trainer looking over your shoulder. The picture shows a move that went wrong: a blunder that cut the chance of winning from 68% to 32%, with the better move drawn in green.

- 🏅 **Every move gets a grade**, yours and the bot's: ★ best, ! the only good move, ✓ good, ?! inaccuracy, ? mistake, ?? blunder, ✗ a missed win. So you also see when the bot slips and how to punish it. The first 10 moves are graded only when a win or a loss is proven.
- 🌡️ **A win-chance bar** stands beside the pitch and shows how the game is going for you.
- 💚 **"Better was"** draws a clearly better move on the pitch in green, and the bar shows where it would have led.
- 💡 **"Trainer's move"** suggests your next move when you are out of ideas. It never plays for you.
- ↩️ **"Take back"** undoes your last move and the bot's reply, as often as you like. A training game is practice: it isn't saved or counted anywhere.
- 🏁 **"Win in 3 moves":** when the trainer can prove how the game ends, it says so.
- 🧐 **Analyse the game you have just played.** When a game ends, "Game analysis" on the result screen rewinds it and grades every move, for guests too and without storing anything.
- 🔎 **Review your own games.** With an account, open a finished game from "My games", turn "Game analysis" on (it rewinds the game to the start) and step through it: each move's grade appears beside the ball.

The trainer uses the same engine and learned evaluation as level 5, and it runs **in your browser**: your device does the thinking. Grades arrive quickly and firm up as the analysis goes deeper (20 thousand, then 200 thousand, then 1 million positions; a slow device stops at 200 thousand), so an early grade can still change. The trainer is strong but not perfect: only a result it has proven is certain.

Training appears where the server carries the browser engine, as the release archive does, and in browsers with WebAssembly.

### 🧪 Creator mode

The game's creator gets a little extra: a **creator mode** with the full catalogue of experimental bots and a **bot-vs-bot arena** where you can watch two bots fight it out, move by move. 🍿

### 💪 Level 5: the trained bot

The top level didn't stop at hand-written rules. **It was trained further**: it played thousands of games against itself and learned from them what a good position looks like. It beat every other bot in the final tournament. Think you can outsmart it? 😏

Curious how it works? See [How the top bot works](#-how-the-top-bot-works).

## 🚀 Play it yourself

The quickest way is the online version at **[papersoccer.byst.re](https://papersoccer.byst.re)**. To run your own copy:

### Download a release (Linux)

Grab `paper-soccer-<version>-linux-x86_64.tar.gz` from the [Releases page](https://github.com/bartoszmwojcik/Paper-soccer/releases), then:

```bash
tar xzf paper-soccer-0.4.0-linux-x86_64.tar.gz
cd paper-soccer-0.4.0-linux-x86_64
./paper-soccer-server --port 8080 +RTS -A64m -RTS
# then open http://127.0.0.1:8080/
```

The binary runs on x86_64 Linux with glibc 2.35 or newer and needs `libgmp` (package `libgmp10` on Debian/Ubuntu). Run it from the unpacked folder, or point it at the frontend with `--web DIR`. `+RTS -A64m -RTS` (a larger allocation area for the runtime) lets level 5 search about twice as many positions in its second per move; the server works without it too. What changed in each version is in [`CHANGELOG.md`](CHANGELOG.md).

### Build from source

You need GHC 9.10 and `cabal` (for example via [ghcup](https://www.haskell.org/ghcup/)).

```bash
cabal run paper-soccer-server -- --port 8080 +RTS -A64m -RTS
# then open http://127.0.0.1:8080/ and kick off 🎉
```

Add `--creator` to turn on creator mode (keep it off on a public server).

Training mode's browser engine (move grades, the engine's line) is a WebAssembly build of the same engine, served from `web/engine/`. Its two build outputs, `engine-wasm.wasm` and `ghc_wasm_jsffi.js`, are not in git: build them with `wasm/build.sh` (needs [ghc-wasm-meta](https://gitlab.haskell.org/haskell-wasm/ghc-wasm-meta) with `FLAVOUR=9.10` at the pinned commit: `wasm/install-toolchain.sh`, see `wasm/README.md`) before starting the server. The server looks for `web/engine/engine-wasm.wasm` once, at start, and reports it as `engine` in `GET /api/v1/config`; without it everything works and training mode is hidden. A release archive already carries the engine. When deploying from a checkout, run the same build step (`deploy/prodesk1.sh` does, or stops; `--no-engine` deploys without it).

Two more flags turn on the admin view (games list, review and statistics):

- `--data-dir DIR` saves every game, series, bot match and game between two people as a JSON file under `DIR/entries/` and loads them back as history at start (they are never playable again). Entries are deleted three years after their last move. The server creates `DIR` when missing and stops if it cannot write there. **Keep `DIR` outside the deployed source tree** (for example not under `~/ps/src`, which a deploy replaces with `rsync --delete`). Without the flag nothing is written to disk.
- `--admin-token-file FILE` reads the admin token (at least 16 characters) from `FILE`; keep the file readable only by the server's account. Open the app once as `/#admin=<token>`: the browser keeps the token and the admin page uses it. Without the flag the admin endpoints do not exist. Replace the file and restart to revoke a token.
- `--accounts-key-file FILE` (needs `--data-dir`) turns on accounts and login (E53, `docs/api.md`, Accounts and login): a username and a 6-digit code from an authenticator app, with no password and no email. `FILE` holds the 64-hex-character key that encrypts each account's code secret in `DIR/accounts/`. Make it once with `openssl rand -hex 32 > FILE; chmod 600 FILE`, keep it outside `DIR` and out of backups of `DIR`, and never replace it: a different key makes every account unreadable (they are skipped, and their names stay taken). The session cookie is always `Secure`, so login works only over HTTPS or on `localhost`; for a phone on the home network, see `docs/lan-https.md`. A player deletes their own account on the account screen with a fresh code, and the admin view's Accounts tab deletes any account; the games stay for the statistics without the account, the nickname and the browser id (`docs/api.md`, Deleting an account). On a public server, also give `--operator-file`, so that the privacy page names who runs the site; what is kept about an account and what deleting one removes is settled (D61). With accounts on, a logged-in player can also set up a **tournament** (E64–E66, `docs/api.md`, Tournaments): everyone against everyone within a period, people and bots, kept in `DIR/tournaments/`; the server plays the bot-against-bot matches itself.
- The installed version (#411): the start screen and the admin view show it on their last line, `v0.4.0` for a release, the short commit for any other build, `dev` when unknown. It comes from `build.json` in the web directory, read once at start: a release archive carries it, `deploy/prodesk1.sh` writes it after each successful build (`deploy/build-info.sh REF`: the release number only when REF is exactly a tag `vX.Y.Z`), and a server started by hand from a working copy has none.
- `--trusted-proxy ADDR` (repeatable) names a reverse proxy on another host whose `X-Forwarded-For` (its last hop) is believed for the per-address limit of deletion requests from the privacy page (#417). Loopback is always trusted, so a proxy on the same machine (Caddy on prodesk1) needs nothing; it must send `X-Forwarded-For`, or every visitor counts as one address. Connections from anywhere else count by their own address.
- `--operator-file FILE` names who runs the server, for the privacy page (`/privacy.html`, linked from the start screen): a JSON file such as `{"name": "Jan Kowalski", "contact": "privacy@example.org", "backupDays": 14}` (`backupDays`, how long backups of `DIR` are kept, is optional). A file that is missing or malformed stops the server before it listens. With accounts on and no file the server warns at start, and the page says the operator has given no contact.

```bash
cabal run paper-soccer-server -- --port 8080 --data-dir ~/ps-data --admin-token-file ~/ps-admin-token
```

`--book FILE` gives level 5 its opening book (built offline with `bot-tune`, see `docs/engine.md`, "The opening book of level 5"): in a position of the book level 5 plays the book's move at once. A missing or corrupt file is logged as a warning and level 5 plays without it; a loaded one is logged with its entry count and sha256. No book ships with the release, and none is recommended yet: the book built so far made level 5 about 24 Elo weaker in the measured tournament.

## 📜 Licence

Paper Soccer is free and open source under the [MIT licence](LICENSE).

## 🛠️ For developers

### 🧠 How the top bot works

Level 5 is a classic game-tree search whose position evaluation was learned from self-play instead of written by hand. The search borrows from chess engines: negamax with principal variation search, iterative deepening, a transposition table, late-move reductions and killer moves. A move is a whole turn (every pass, bounces included), and before searching, a root filter drops moves that let the opponent score at once or trap the bot with no way out. Each leaf is described by 15 features (progress towards the goal, mobility, line density around both goals, free space and its parity, …) plus one of four "seal states" that tell whether either goal is cut off. Its score is the sum of a linear model chosen by the seal state and a small 19 → 64 → 1 ReLU network: about 1,400 parameters in all, giving the logit of the side to move winning. The forward pass is hand-written in Haskell and makes a search node only about 13% dearer than a linear evaluation. In play the bot thinks for up to 1 s per move; since 0.3.0 the search, the move generator and the evaluation avoid lists and copies, so it gets through about twice as many positions in that second as before (about +60 Elo).

**Training**

- **From scratch:** zero linear weights and a zero output layer at the start; no human games, no games of other bots.
- **Self-play loop:** each iteration plays 5,000 games of the current champion against itself (10,000 search nodes per move, 4 random opening moves for variety), fits a new model, and keeps it only if it wins at least 55% of a 100-game match against the champion.
- **Scale:** the released model comes from the 9th iteration, after about 45,000 self-play games; each fit used the last three iterations, about 550,000 positions.
- **Fitting:** cross-entropy against the game result; PyTorch on CPU in float64, Adam (learning rate 10⁻³, batch 1,024), 30 epochs, keeping the one with the lowest held-out loss; L2 regularisation. Deterministic: the same data gives the same model, byte for byte.
- **Hardware and cost:** a rented 16-vCPU cloud machine, no GPU (a network this small doesn't need one). About 2 hours and $1 for the released model; about $5 for the whole experiment, including a second variant and the final tournament.
- **Result:** in a final tournament of 10 bots (16,740 games) it finished about 110 Elo above the previous top level, the same search with a linear learned evaluation.
- **More isn't always better:** training on to the 23rd iteration made the bot weaker (beating the latest champion doesn't mean beating older ones), so the 9th iteration was released. A second variant, started from the previous top level's weights instead of from scratch, ended up just as strong.

### 📚 More

Building, testing, the engines, the bots and the API are covered in [`AGENTS.md`](AGENTS.md), [`docs/engine.md`](docs/engine.md) and [`docs/api.md`](docs/api.md).

---

Have fun, and may your bounces be long! ✏️⚽
