# Appendix E. Running the code

This appendix is what you need to run every "Run it yourself" box and every "With the code" exercise of the book on your own computer: the repository at the book pin, Python 3 with NumPy, the book's two tools, and, for about half of the exercises, the Haskell toolchain and one build of the engine. [Section E.9](#e9-what-each-chapter-needs) lists, chapter by chapter, which exercise needs what; [section E.10](#e10-troubleshooting) collects the problems you may meet.

Every command below was run for this appendix in a fresh copy of the repository at the pin, on the project's development machine (4 cores, Intel Core i5-6500T at 2.5 GHz, 16 GB of memory, Linux), with the outputs and times quoted. A laptop of the last few years should be at least as fast. The commands assume Linux or macOS with a POSIX shell (`bash` or `zsh`); on Windows, use WSL (the Windows Subsystem for Linux), where the Linux instructions apply. Only Linux was tried.

## E.1 What you need

| For | You need | Size and time |
|---|---|---|
| Reading the code and the data | `git` and the repository at the book pin ([E.2](#e2-the-repository-at-the-book-pin)) | about 70 MB (23 MB of history, 48 MB of files); the clone took 4 s |
| The Python exercises and boxes | Python 3 and NumPy ([E.3](#e3-python-and-numpy)) | one `pip install` |
| The figures and worked examples | the book's tools, standard library only ([E.4](#e4-the-books-tools-boardpy-and-workedpy)) | nothing to install |
| The Haskell exercises and boxes | GHC 9.10 and `cabal` ([E.5](#e5-installing-ghc-910-and-cabal)), one build ([E.6](#e6-building-the-engine)) | about 200 MB of compiled code; the first build took 5 min here |

You do **not** need a GPU, a rented machine, PyTorch, Node.js or the web app. Every exercise uses committed data only and runs in at most ten minutes on a laptop CPU; the one-time build does not count towards those ten minutes.

## E.2 The repository at the book pin

The book describes the repository at one commit, the *book pin* `84a9a61` (the [README](README.md) gives the full hash). Clone the repository and check out the pin:

```bash
git clone https://github.com/bartoszmwojcik/Paper-soccer.git
cd Paper-soccer
git checkout 84a9a61
```

Git says you are in a "detached HEAD" state: you are looking at a fixed commit, not at a branch. That is what you want; nothing you do there changes the project. To go back to the latest version later, `git checkout main`. Every command in this appendix and in the book is run **from the repository's root**, the folder `Paper-soccer` that `git clone` made.

You can follow the book on a later version of `main` too, but excerpts, line numbers and printed outputs are guaranteed only at the pin.

## E.3 Python and NumPy

The training side of the project and most "With the code" exercises are Python 3. Check your version with `python3 --version` (3.12.3 was used here). The book's tools and about half the exercises use only the standard library; the others need **NumPy**:

```bash
python3 -m pip install numpy
```

(On a Linux distribution that refuses system-wide `pip` installs, either install the distribution's package, for example `sudo apt install python3-numpy` on Debian or Ubuntu, or make a virtual environment first: `python3 -m venv ~/ps-venv && . ~/ps-venv/bin/activate`, then the `pip` line.) NumPy 1.26.4 was used here.

The file [`learn/requirements.txt`](../../learn/requirements.txt) also lists **PyTorch**, but only for training the network (`learn/train_mlp.py` and its test). No exercise of the book trains a network, so you do not need it: the network's forward pass, `learn/mlp.py`, is NumPy only, and the tests that need PyTorch skip themselves when it is missing. To check NumPy, run from the repository's root:

```bash
python3 learn/mlp.py logit learn/runs/mlp-a/models/it08.json 2 0 -2 7 5 9 0 0 7 15 3 0 6 0 156 0
```

It prints `-2.560375921577421 -2560` (chapter 5's [section 5.3.3](05-neural-networks.md#533-case-study-the-released-networks-verdict-on-the-running-example)) in a fraction of a second.

## E.4 The book's tools: board.py and worked.py

Two small programs in [`docs/book/tools/`](tools/) need nothing but Python 3.

**[`board.py`](tools/board.py)** draws a position of a recorded game as an SVG picture, which any browser opens:

```bash
python3 docs/book/tools/board.py .ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json \
    --passes 148 --labels --out /tmp/position.svg
```

`--passes N` draws the board after the first `N` passes of the game, `--then K` adds the next `K` passes dashed, `--labels` writes the coordinates, `--title` sets a title. It draws what the file records; it does not check the rules. This command takes well under a second.

**[`worked.py`](tools/worked.py)** computes every worked example of the book, so you can check the arithmetic of the text:

```bash
python3 docs/book/tools/worked.py          # every example
python3 docs/book/tools/worked.py 3.10     # one example, by its number
python3 docs/book/tools/worked.py --check  # each result appears in its chapter
```

`python3 docs/book/tools/worked.py 3.10`, for example, recomputes the release match's bootstrap interval of chapter 3 and prints, among its lines, `point estimate: +59.6` and `26th and 976th of 1000 sorted: +27.7 and +98.4`. The examples live in `docs/book/tools/examples/chNN.py`, one file per chapter; reading them is a good way to see a formula as code.

## E.5 Installing GHC 9.10 and cabal

The engine, the bots and the command-line tool `bot-tune` are written in Haskell. You need the compiler **GHC 9.10** and the build tool **cabal**. The simplest way to get both is **ghcup**, the Haskell toolchain installer ([www.haskell.org/ghcup](https://www.haskell.org/ghcup/)). Its site gives the one-line installer for Linux, macOS and WSL; at the time of writing:

```bash
curl --proto '=https' --tlsv1.2 -sSf https://get-ghcup.haskell.org | sh
```

The installer asks a few questions (the defaults are fine), tells you which system packages it needs on your distribution (on Debian or Ubuntu, among others `build-essential`, `libffi-dev`, `libgmp-dev` and `libncurses-dev`), and adds `~/.ghcup/bin` to your `PATH` (open a new terminal, or run `. ~/.ghcup/env`). Then install the versions the project uses and refresh cabal's list of packages:

```bash
ghcup install ghc 9.10.1
ghcup set ghc 9.10.1
ghcup install cabal
cabal update
```

Check with `ghc --version` (it should print `The Glorious Glasgow Haskell Compilation System, version 9.10.1`) and `cabal --version`. The project's continuous integration uses GHC 9.10.1 and cabal 3.12.1.0; this appendix used GHC 9.10.1 and cabal 3.16.1.0. Any cabal from 3.12 on should do. (The installer itself was not re-run for this appendix: the machine already had ghcup.)

## E.6 Building the engine

From the repository's root:

```bash
cabal build exe:bot-tune
```

The first time, cabal downloads and compiles the libraries the project depends on (46 packages: 45 libraries and one build tool, among them `aeson`, `vector` and `wai`), then the project's library (`lib:paper-soccer`, 28 modules) and the tool. **Measured here** in a fresh copy of the pin with an empty cabal store: **5 min 6 s** (wall clock; 472 s of processor time on the 4 cores) in total, 130 MB of compiled libraries in `~/.cabal/store` and 64 MB in the repository's `dist-newstyle` folder, with at most about 750 MB of memory in use. If the libraries are already compiled (a second checkout, or after `cabal build` of another target), the project alone took 52 s. After that, a build with no changes takes under a second (0.19 s here), and cabal rebuilds only what changed. The download of the libraries' sources (1.7 MB of archives) is not in these times: this machine had them already.

That one build serves every exercise: the library it compiles is the one the GHCi sessions load ([E.8](#e8-ghci-sessions)). Some chapters name the two targets together, `cabal build lib:paper-soccer exe:bot-tune`; that is the same build (the tool depends on the library). The web server (`paper-soccer-server`) and the test suite are other targets, not needed except where an exercise says so ([E.8](#e8-ghci-sessions) on `cabal test`).

## E.7 Running bot-tune

`bot-tune` is the project's offline tool for matches, tournaments, Elo ratings, fitting, tactical suites and benchmarks. The book runs it in two ways.

**Through cabal.** `cabal run -v0 bot-tune -- ARGS` builds the tool if needed (silently, `-v0`) and runs it with `ARGS`; the `--` separates cabal's options from the tool's. For example, chapter 3's box ([section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5)):

```bash
cabal run -v0 bot-tune -- elo --anchor l5-old --boot 1000 \
    .ai/specs/research/2026-12-16-faster-l5-release/match/match.csv
```

prints, in under a second, among its tables:

```text
| 1 | `l5-new` | +60 | +28 … +98 | 220/376 (59%) |
```

**As a binary.** `cabal list-bin bot-tune` prints the path of the built program; chapter 10 stores it in a shell variable and runs it directly, which keeps cabal out of the timings:

```bash
B=$(cabal list-bin bot-tune)
$B tactics test/fixtures/tactics.txt search:2000
```

**Runtime options.** Options between `+RTS` and `-RTS` go to the Haskell runtime, not to the tool. `bot-tune` is built with `-threaded -rtsopts -with-rtsopts=-N`, so by default it uses every core. The ones the book uses: `-N` (all cores; `-N1` one core, `-N2` two), `-A64m` (a larger allocation area, fewer garbage collections; chapter 10, [section 10.5](10-speed-is-strength.md#105-runtime-and-garbage-collector-settings)) and `-s/tmp/gc.txt` (write the collector's statistics to a file). For example `$B bench /tmp/corpus20.csv --with search-learned-mlp:250000 +RTS -N -A64m -RTS`.

## E.8 GHCi sessions

Chapters 2, 4 and 5 compute their numbers in **GHCi**, the interactive Haskell interpreter, over the project's library. Start it from the repository's root:

```bash
cabal repl -v0 lib:paper-soccer
```

After a few seconds it prints some warnings (two about optimisation flags, which GHCi ignores; they are harmless) and the prompt `ghci>`. Type the lines of the box one at a time, or paste them all. `:q` quits. The sessions start with lines such as `import PaperSoccer.Board` and `import qualified PaperSoccer.Bitboard as B`, which make the library's modules available under short names ([Appendix B](appendix-b-reading-haskell.md) explains `import`).

GHCi **interprets** the library: it starts fast but runs it more slowly than the compiled tool. For a script that searches a lot, chapter 1's solutions compile the library first and feed the script on standard input:

```bash
cabal repl lib:paper-soccer -v0 --repl-options=-fobject-code --repl-options=-O1 < /tmp/running-example.ghci
```

`-fobject-code` makes GHCi compile the modules to machine code, and `-O1` optimises them; the first run compiles the library (about 30 s here), later runs reuse it and take a few seconds. Feeding a file with `<` runs its lines as if typed, then quits.

**The test suite.** The optional part of exercise 5.7 runs some of the project's tests:

```bash
cabal test --test-options='-p "/forward pass/"'
```

The first time, this compiles the test suite (82 s here, with the test libraries already compiled; from an empty store it also compiles `tasty`, `wai-extra`, `warp` and about fifty more libraries they depend on, which was not timed); `-p` selects the tests whose name, or whose group's name, contains the pattern, and these run in seconds. The full suite, `cabal test all`, takes about a minute more, most of it a series of bot games.

## E.9 What each chapter needs

Every "Run it yourself" box and "With the code" exercise of chapters 0–12, and what it needs. *Python* means the standard library only; *NumPy* adds NumPy; *bot-tune* means the build of [E.6](#e6-building-the-engine), run with `cabal run` or `$B`; *GHCi* means the session of [E.8](#e8-ghci-sessions) (after the same build). The times are those the chapters state, or measured here.

| Chapter | Box or exercise | Needs | Time |
|---|---|---|---|
| 0 | box in [0.5.4](00-preface-and-the-game.md#054-was-it-avoidable) (draw the position) | Python (`board.py`) | under a second |
| 1 | boxes in 1.3.3 and 1.8.3; exercise 1.7 (`tactics`) | bot-tune | seconds |
| 1 | box in 1.1.3 (the script of the solutions) | GHCi with `-fobject-code` | under a minute |
| 2 | box in 2.2.2; exercise 2.6 | GHCi | seconds |
| 2 | box in 2.6.3 (`fit --seeds 4/20/40`) | bot-tune | 5 s to 50 s |
| 2 | exercise 2.5 (`tactics`) | bot-tune | seconds |
| 3 | box in 3.5.3; exercise 3.7 (`elo`, with `--boot 200` and `5000`) | bot-tune | seconds |
| 3 | `worked.py 3.10` (the same interval without Haskell) | Python | under a second |
| 3 | exercise 3.8 (a bootstrap script) | Python | seconds |
| 3 | exercise 3.9 (`diff.py`) | Python | about 7 s |
| 4 | box in 4.2.3; exercise 4.6 | GHCi | seconds |
| 4 | box in 4.7.3 (`worked.py 4.13`) | Python | about a second |
| 4 | exercises 4.7, 4.8 (log-loss, AUC, a fit) | NumPy | under a minute |
| 4 | exercise 4.9 (`learn/test_loop.py Train`) | NumPy | about 7 s |
| 5 | box in 5.3.3 (the features); exercise 5.7 (`netOutput` against the reference) | GHCi | seconds |
| 5 | box in 5.3.3 (`mlp.py logit`); exercises 5.5, 5.6 | NumPy | under a second |
| 5 | exercise 5.7, optional part (`cabal test`, the forward pass) | the test suite | 82 s the first time, then 8 s |
| 6 | box in 6.6.3 (the promoted candidates) | Python | under a second |
| 6 | exercise 6.5 (the replay's gates) | Python | under a second |
| 7 | exercise 7.6 (the node matrix, move distances) | GHCi | seconds |
| 8 | box in 8.2.3; exercise 8.7 (ranking the running example's moves) | GHCi | under a minute |
| 8 | box in 8.4.3; exercise 8.6 (step 0; Pearson and Kendall's tau-b) | NumPy | 2 s to 6 s a run |
| 9 | box in 9.4.3; exercise 9.8 (`tournament`, `from-positions`, then a short Python bootstrap) | bot-tune, Python | about 15 s for the match, 40 s for the replays |
| 9 | exercise 9.7 (a copy of `analyse.py` that simulates other clocks) | Python | about a second |
| 10 | box in 10.2.3; exercises 10.5, 10.6 (`bench`, three runtime settings in 10.6) | bot-tune (as `$B`) | about 10 s a run |
| 10 | exercise 10.7 (the profile) | Python | under a second |
| 11 | box in 11.2.3 (`classes.py`); exercise 11.7 (a cluster-robust standard error) | Python | under a second |
| 11 | box in 11.3.3 (`elo --clusters`, `starts`); exercise 11.6 (`starts`, then a few lines of Python) | bot-tune | seconds |
| 12 | box in [12.5.3](12-research-method.md#1253-case-study-the-record-of-one-run) (`starts`, `elo`) | bot-tune | under a second each |
| 12 | exercise 12.5 (audit of a pre-registration) | git, with the branch `feat/issue-274-opening-confirmation` fetched | seconds |
| 12 | exercise 12.6 (`elo --clusters` on the confirmation run, a rule script) | bot-tune, Python | under a second each |

## E.10 Troubleshooting

**`cannot find -lgmp` (or `libgmp.so.10: cannot open shared object file`).** GHC's programs use the GMP library for big integers. Install it: `sudo apt install libgmp-dev` on Debian or Ubuntu, `sudo dnf install gmp-devel` on Fedora; on macOS ghcup's installer handles it. Then build again.

**cabal cannot find a package, or picks other versions.** Run `cabal update` (cabal needs the list of packages from Hackage once, and warns when it is old), then build again. The project fixes ranges, not exact versions, in [`paper-soccer.cabal`](../../paper-soccer.cabal); a newer library within a range should not change any number in the book.

**The wrong GHC.** `cabal build` uses the `ghc` on your `PATH`. If `ghc --version` is not 9.10, run `ghcup set ghc 9.10.1`, or build with `cabal build -w ghc-9.10.1 exe:bot-tune`.

**Memory.** The build of the dependencies used at most about 750 MB here. With less memory, build on one core, `cabal build -j1 exe:bot-tune`, and close other programs. The tool's runs in the exercises use little memory; `bench` with `-A64m` gives each core a 64 MB allocation area, so `-N` on many cores adds that much per core: use `-N4` (or fewer) on a machine with little memory.

**`+RTS -N` and timings.** By default `bot-tune` uses every core (`-N`), which helps the commands that play or search many games or positions side by side (matches, the self-play of `fit`, the tactical suite). `bench` searches one position at a time unless you pass `--jobs P`, so there `-N` gains nothing: chapter 10 measured `-N` 8% slower than one core (`-N1`) for that search ([section 10.2.3](10-speed-is-strength.md#1023-case-study-the-bench-corpus-and-the-baseline)). A node-budget search gives the same moves and node counts on any number of cores and any machine (chapter 1, [section 1.7](01-games-as-search.md#17-node-budgets-clocks-and-nodes-per-second)); only the time changes. So your node counts and checksums should match the book exactly, while your times and nodes per second will not, and `-N1` makes timings steadier.

**GHCi prints warnings.** The warnings about optimisation flags (`-O` is ignored by the interpreter) and, in chapter 2's session, about an incomplete pattern in `let Just …` are expected. An error such as `Could not find module` means GHCi was started outside the repository's root, or with plain `ghci` instead of `cabal repl -v0 lib:paper-soccer`.

**Python cannot import `numpy`.** Install it as in [E.3](#e3-python-and-numpy), for the same `python3` you run (`python3 -m pip …` makes sure of that). A test that says it skipped because `torch` is missing is fine.

## E.11 Sources

| Claim | Source |
|---|---|
| The pin and its full hash | `docs/book/README.md` (the line "Book pin") |
| GHC 9.10.1 and cabal 3.12.1.0 in continuous integration | `.github/workflows/ci.yml:29-30` |
| The tool is built with `-threaded -rtsopts -with-rtsopts=-N` | `paper-soccer.cabal:88` |
| The library has 28 modules; the dependencies | measured here: the build log (`[28 of 28]`); `paper-soccer.cabal:55-70` |
| The full test suite takes about a minute | `AGENTS.md:33` |
| PyTorch only for the network's training | `learn/requirements.txt:1-7` |
| `libgmp` needed by the built programs | `README.md:65` |
| Build times, sizes and memory; the times of the Python commands | measured here, 2026-12-18, on a 4-core Intel Core i5-6500T at 2.5 GHz, 16 GB, Linux, GHC 9.10.1, cabal 3.16.1.0, Python 3.12.3, NumPy 1.26.4 |
| The outputs quoted | measured here, as the chapters state them |
