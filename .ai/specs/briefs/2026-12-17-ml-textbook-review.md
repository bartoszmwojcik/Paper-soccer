# Sceptical review of E51, the student textbook (issue #291)

- Date: 2026-12-17
- Subject: the brief `.ai/specs/briefs/2026-12-17-ml-textbook.md` (#290), the epic #283 and its stories #284–#289.
- Question: will the book this plan produces be **useful**, **nice to work with** and **complete** for its reader, a CS undergraduate with no prior machine learning?
- Outcome: the plan is sound in direction (intuition → mathematics → project case, negative results as results, every number traced). It has gaps in **ordering** (tools and the Haskell primer arrive last), **enforceability** (most acceptance criteria cannot be checked), **rendering** (inline SVG does not show on GitHub), **reproducibility** (the data and compute behind many results are not in the repository), **honesty of scope** (an "NN and ML" title over a project that has no CNN, no policy network, no TD learning) and **one phantom source** (E50-S05 does not exist). Each finding below has a resolution. All resolutions are applied to the brief in the same PR; the story issues should be updated to match after the owner accepts (the text to paste is in the last section).

## How the review was run

The issue asks for the `grill-me` skill. It is not installed in this repository (no `grill-me` in `skills-lock.json` or `.claude/skills/`), and the run is unattended, so its method was applied by hand: every branch of the plan was questioned in turn ("what does this mean for the student?", "how will we know it is done?", "what in the repository supports it?"), and each question was answered from the repository where possible. Questions only the owner can answer are listed under "Decisions taken as defaults", each with the default applied and what changes if the owner overrides it.

Evidence checked in the repository (commit `2d43c16`):

- 20 research directories under `.ai/specs/research/` (3 704 lines of `README.md`), 11 dated specs, `docs/engine.md`, `docs/learned-features.md`.
- `learn/requirements.txt`: numpy, and **torch** for the MLP stage.
- `learn/runs/` (18 MB): models (`models/*.json`), logs and control matches are committed; the **self-play training rows are not** (only `a-more/s02/bots.csv.gz` and one seed list are committed as `.gz`).
- `tune/Main.hs` (`bot-tune`): the measurement tool behind most results (`tournament`, `elo --boot --clusters`, `selfplay`, `bench`, `fit`).
- `.github/workflows/ci.yml`: a `docs/` change takes the light `docs` route, which runs `node .github/scripts/check-docs.mjs` (relative links, conflict markers) and `git diff --check`, nothing about content.
- One committed human-vs-bot game: `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json`.
- `.ai/specs/backlog.md`: E50 has S01, S01b, S01d, S02, S03. **There is no E50-S05.**
- `LICENSE`: MIT, for the whole repository.

## Findings

Severity: **major** = the book would fail its reader or its own rules without the fix; **minor** = quality or friction.

### M1. The Haskell primer and the book's checker arrive last (S06), but chapter 1 needs both

- *Question:* chapter 1's case is `Search.hs` and `Bitboard.hs`. How does a student with no Haskell read the excerpts, when "Reading Haskell for this book" is an appendix written in S06, after all twelve chapters?
- *Question:* the rules "excerpt ≤ ~40 lines", "pinned as `path@sha:lines`", "every link resolves" are checked by a script that S06 commits. Who checks chapters 0–12 while they are written?
- *Resolution:* S01 writes appendix B "Reading Haskell for this book" (the subset the excerpts use; it grows as chapters need more) and commits the book checker. Every chapter PR runs it. S06 only finalises.

### M2. Nothing enforces the rules; several acceptance criteria cannot be checked

- "20–35 pages of Markdown" has no definition of a page. "~40 lines" has no limit. "Every number links to its file" cannot be verified by a reader of the PR. The stories' validation gate is `cabal build all && cabal test all && node web/check.mjs`, which a docs-only change does not touch and CI does not run for it.
- *Resolution:* a book checker, `.github/scripts/check-book.mjs` (plain Node, no dependencies, like `check-docs.mjs`), run by the `docs` CI job (S01's PR therefore takes the full CI route once). It checks, per chapter: the template's sections are present in order; word count within 8 000–14 000 (one page ≈ 400 words, so 20–35 pages; chapters 0 and 12 may be shorter, floor 4 000); every code excerpt ≤ 40 lines and carries a `path@sha:lines` pin whose sha is the book's pin and whose file and lines exist at that sha; every `docs/book` link and anchor resolves; every exercise has a solution; every figure has a caption. "Every number traced" becomes a **sources table** at the end of each chapter (claim → file and line, or "derived: how"), which the accuracy review (M8) checks by sampling and the checker checks for presence. The book's gate is `node .github/scripts/check-docs.mjs && node .github/scripts/check-book.mjs`.

### M3. Pins drift: each chapter would pin a different commit, and squash merges drop branch commits

- *Question:* "Code is pinned to the commit at the time of writing." Chapter 1 written on Monday and chapter 5 on Friday pin different shas, so the same function can appear in two versions. A sha from a PR branch disappears after the squash-merge.
- *Resolution:* one **book pin**, a commit on `main` named in `docs/book/README.md` and chosen in S01. All excerpts and data references use it. The checker rejects any other sha. S06 may move the pin once, re-tracing every excerpt.

### M4. Inline SVG does not render on GitHub

- The brief allows "Mermaid or inline SVG in the Markdown". GitHub strips `<svg>` from rendered Markdown, so an inline figure shows as nothing.
- *Resolution:* figures are Mermaid, ASCII, or SVG/PNG **files** in `docs/book/figures/` referenced as images. Mathematics uses GitHub's `$…$` and `$$…$$`; `STYLE.md` lists the known rendering traps (underscores and `*` inside inline maths, `$` in code). Boxes (pitfall, reproducibility, key takeaway) use GitHub alerts (`> [!WARNING]`, `> [!NOTE]`, `> [!TIP]`), which also degrade to plain block quotes elsewhere.

### M5. A phantom source and placeholders in a textbook

- The outline says chapter 11 adds "the book and the tournament of E50-S02/S05 when they finish"; story S05 says "else a marked placeholder". **E50-S05 does not exist**, and E50-S02 is open. A textbook with placeholders rots, and a story that waits on research never closes.
- *Resolution:* the book describes the project **as of the book pin**. Chapter 11 is written from the finished work (E50-S01, S01b, S01c, S01d). Research finished later may be added by a later, separate change; no story waits on it, and the text never contains a placeholder.

### M6. Reproducibility boxes promise more than the repository can deliver

- The self-play training rows are not committed; producing them took hours of CPU and, for some runs, a paid RunPod pod; the MLP needs torch. A box that says "rerun this" is false for most of chapters 5–9, and an exercise that sends a student to rent a GPU is unacceptable.
- *Resolution:* two kinds of box. **"Run it yourself"**: needs only the repository at the book pin, a laptop CPU and ≤ 10 minutes, and uses committed data (the many committed CSVs, models in `learn/runs/`, `bot-tune` with small `--seeds`). **"How this was produced"**: the exact command, data and machine, the hours it took, and what is *not* in the repository. "With the code" exercises must be of the first kind. No exercise or box suggests a paid resource.

### M7. The title promises "neural networks and machine learning"; the project covers a slice

- The project has no convolutional or recurrent network, no unsupervised learning, no policy network, no tree search trained with the network (MCTS), no temporal-difference learning. Its "self-play" trains a value function on final game results (Monte Carlo targets), with a gate. A student who reads the title and the contents will not know what is missing.
- *Resolution:* `docs/book/README.md` has a section **"What this book does not cover"** with a pointer to a standard text for each gap. Chapter 6 states precisely which slice of reinforcement learning the project used, and teaches TD learning and AlphaZero-style search as theory marked "not used in this project" (they feed chapter 12's paths not taken). Topics a first ML course expects and the outline left implicit get explicit homes: **gradient descent** (before SGD and Adam) and **the bias–variance trade-off** and **cross-validation** in chapter 4; **fitting a hand evaluation's weights** (`bot-tune fit`) in chapter 2 as the bridge to chapter 4.

### M8. The cold read cannot catch what it must catch

- The reviewer is a language model that already knows machine learning. "Questions it cannot answer" will be few: it fills gaps from its own knowledge. It also has the repository open unless told otherwise. No one checks that the mathematics and the numbers are right.
- *Resolution:* two reviews per chapter, both by fresh agents, both summarised in the PR:
  1. **Cold read.** Given only `docs/book/` at the PR's head (no repository, no web), told to role-play the stated reader, and required to list mechanically: each term or symbol used before it is defined (in this chapter or an earlier one); each derivation step it had to supply itself; each exercise it could not solve from the text. Every item is fixed or answered in the text before merge.
  2. **Accuracy review.** Given the repository: re-traces every row of the sources table, recomputes every worked example, checks every derivation. Worked-example arithmetic is computed by a small committed script (`docs/book/tools/worked.py`, standard library only), so the text and the computation cannot disagree.

### M9. Stories written in parallel will teach the same theory twice, differently

- S02–S05 all depend only on S01. If they are written in parallel or out of order, the bootstrap is taught in chapter 3 and again in chapter 8, and notation diverges.
- *Resolution:* S01 writes a **concept map** in `STYLE.md`: every concept (minimax, Elo, bootstrap, log-loss, backpropagation, …) has exactly one home chapter; other chapters link to it and do not re-teach it. Stories are written in order (S02 → S03 → S04 → S05); each depends on the previous one, so a chapter uses only what earlier chapters taught. A chapter may still be split into its own PR, as the stories say.

### m1. Shorthand in the text

- `it08`, `A128`, level 5, E43, "path B" are the project's names, opaque to a student.
- *Resolution:* the text uses descriptive names ("the network after eight generations", "the faster level-5 bot"); shorthand appears only in source references and in the glossary's index of project terms, which maps each to its descriptive name.

### m2. The running example cannot carry every chapter

- Forcing one position through chapters 10–12 (profiling, opening clocks, method) would be artificial.
- *Resolution:* the running example is required in chapters 0, 1, 2, 4, 5 and 8, and used elsewhere only where natural. S01 chooses it from a committed file; the human-vs-bot game `.ai/specs/research/games/2026-11-28-owner-vs-mcts-trap.json` is a candidate, as it gives the student a real game and a real mistake.

### m3. Two homes for solutions

- The brief says "solutions in an appendix"; the stories say `docs/book/solutions/`.
- *Resolution:* `docs/book/solutions/NN-<slug>.md`, one per chapter, listed in appendix "Solutions". "Check yourself" answers sit right after the question in a collapsed `<details>` block, so the student does not leave the page.

### m4. Nice to work with

- The plan says what the book contains, not how a student moves through it.
- *Resolution:* `docs/book/README.md` gives **reading paths** (machine learning: 0 → 3 → 4 → 5 → 6 → 8; games and search: 0 → 1 → 2 → 3 → 10; research method: 0 → 3 → 9 → 11 → 12) and estimated reading time per chapter. Each chapter has numbered sections with stable anchors (for cross-references), a one-paragraph summary under its objectives, and a minimum of exercises: ≥ 4 check-yourself, ≥ 3 pen-and-paper, ≥ 2 with-the-code.

### m5. One case, two chapters

- E50's opening matches are named as a case in chapter 3 and in chapter 11.
- *Resolution:* chapter 3 uses the 2026-11-30 tournament and E48's release rule; chapter 11 owns E50. Chapter 3 may forward-reference it.

### m6. Story boilerplate

- Every story repeats the epic's problem statement word for word; only the scope and "Expected outcome" differ, which hides what each story is for.
- *Resolution:* the story text below gives each story its own one-line problem.

## Decisions taken as defaults (owner may override)

| Question | Default applied | If overridden |
|---|---|---|
| Licence of the book's text | The repository's MIT licence covers it; no new licence file. | CC BY 4.0 for `docs/book/` (common for textbooks; requires attribution, allows reuse): S01 adds `docs/book/LICENSE` and a line in the README. |
| A human pilot reader (a real student reads chapters 0–3) | Not planned; the two agent reviews (M8) stand in. | S02 waits for the pilot's notes before chapters 4 onwards start; their questions are fixed like cold-read findings. |
| Freeze date for sources | The book pin (M3), chosen in S01. | A later pin means re-tracing excerpts already written; S06 does this once. |

## Story amendments (text for #283–#289 once accepted)

- **#283 (epic):** add to Scope: "the book describes the project as of one book pin; a book checker in CI; two reviews per chapter (cold read, accuracy)". Change the gate in "Implementation notes" of every story to `node .github/scripts/check-docs.mjs && node .github/scripts/check-book.mjs`.
- **#284 E51-S01** — problem: "A chapter author has no template, no rules that are checked, and no shared notation." Add to scope: the book pin; `.github/scripts/check-book.mjs` run in the `docs` CI job; appendix B "Reading Haskell for this book" (first version); the concept map in `STYLE.md`; reading paths and "What this book does not cover" in the README; `docs/book/figures/`; `docs/book/tools/worked.py`. Add AC: "Given the checker, Then it fails on a chapter with a missing section, an excerpt over 40 lines, a pin other than the book pin, a broken link, or an exercise without a solution (each case has a test fixture)."
- **#285 E51-S02** — problem: "A student cannot yet learn search, hand evaluation and measurement from the project." Ch 2 adds fitting hand weights (`bot-tune fit`); ch 3's cases are the tournament and E48's rule (not E50). Depends on S01.
- **#286 E51-S03** — problem: "A student cannot yet learn supervised learning and neural networks from the project's MLP." Ch 4 adds gradient descent, bias–variance, cross-validation. Ch 6 states the RL slice used and teaches TD and AlphaZero-style search as theory not used. "Run it yourself" boxes use committed models and CSVs only. Depends on S02.
- **#287 E51-S04** — problem: "A student cannot yet learn how features and diagnosis decided the project's learned-evaluation work." Depends on S03.
- **#288 E51-S05** — problem: "A student cannot yet learn how speed, measurement limits and method shaped the project's last results." Ch 11 uses E50-S01 … S01d only; no placeholder; remove the reference to E50-S05. Depends on S04.
- **`.ai/specs/backlog.md`:** the E51 rows' "Depends on" become the previous story (S03 on S02, S04 on S03, S05 on S04), with the issues.
- **#289 E51-S06** — problem: "The chapters are not yet one book." Appendix B is finalised, not created. The checker exists already; S06 runs it over the whole book and may move the book pin once.
- **All chapter stories** — replace "20–35 pages" with "8 000–14 000 words, chapters 0 and 12 from 4 000 (checked)"; replace the cold-read AC with the two reviews of M8; replace "links to the committed file" with "the chapter's sources table lists it"; add the minimum exercise counts of m4.
