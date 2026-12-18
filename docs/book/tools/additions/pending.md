# Pending cross-references

Editor passes 1 and 2 linked every cross-reference between chapters 0–7, 10 and 11 and to Appendices B, C and D. The references below point to chapters 8, 9 and 12 or to Appendices A, E, F and G, which are not written yet or are not final on this branch; they stay plain text. The editor pass that adds a target links each reference to it, using the target concept named here. Line numbers are those of the editor-pass-2 commit; find a reference by its text if lines have moved.

| File:line | Section | Reference | Target concept |
|---|---|---|---|
| `00-preface-and-the-game.md:65` | 0.1.6 Reading paths | chapters 0, 3, 4, 5, 6, 8 (the reading paths) | the README's reading paths; chapter 8 as a whole |
| `00-preface-and-the-game.md:186` | 0.4 The project in one page | Chapters 7, 8 and 9 | chapter 8, diagnosis; chapter 9, where level 5 loses |
| `00-preface-and-the-game.md:188` | 0.4 The project in one page | chapter 12 | chapter 12, lessons on method |
| `00-preface-and-the-game.md:243` | 0.5.4 Was it avoidable? | Chapter 8 | chapter 8, playouts as ground truth (8.3) |
| `00-preface-and-the-game.md:264` | 0.6 What the rest of the book does | Chapters 7 to 9; Chapter 12 | chapters 8 and 9 as wholes; chapter 12, research method |
| `00-preface-and-the-game.md:269` | 0.6 What the rest of the book does | chapters 9, 11 and 12 | chapter 9 and chapter 12, decision rules and pre-registration |
| `01-games-as-search.md:69, 265, 785, 1050, 1059, 1067` | 1.1.3, 1.3.3, 1.8.3, With the code | Appendix E | Appendix E, building `bot-tune` |
| `02-evaluation-by-hand.md:28` | 2.1.1 Intuition | Chapter 9 | chapter 9, knowledge versus search |
| `02-evaluation-by-hand.md:189` | 2.2.2 The mathematics | Appendix E ("not yet written") | Appendix E, the build and `cabal repl` |
| `02-evaluation-by-hand.md:365` | 2.3.3 Case study: the retreat experiment | chapter 9 | chapter 9, ablation |
| `02-evaluation-by-hand.md:630` | 2.5.3 Case study: candidate C | chapter 9 | chapter 9, knowledge versus search |
| `02-evaluation-by-hand.md:760` | 2.6.3 Case study: the fitted weights | Appendix E | Appendix E, the build |
| `03-measuring-strength.md:518, 815` | 3.5.3; With the code | Appendix E | Appendix E, building `bot-tune` |
| `04-supervised-learning.md:263, 855` | 4.2.3 box; exercise 4.11 | Appendix E ("the planned Appendix E") | Appendix E, building the engine |
| `04-supervised-learning.md:775` | 4.8.3 Case study | Chapter 8 ("which data teach a model most") | chapter 8, learning curves (8.5) |
| `05-neural-networks.md:281, 874` | 5.3.3 box; exercise 5.13 | Appendix E | Appendix E, building the engine |
| `05-neural-networks.md:305` | 5.3.3 Case study | chapter 8 (positions played out) | chapter 8, playouts as ground truth (8.3) |
| `05-neural-networks.md:513` | 5.5.3 Case study | the extra targets of chapter 8 | chapter 8, auxiliary training targets (8.6) |
| `05-neural-networks.md:613` | 5.7.2 The mathematics | Chapter 8 (irreducible noise) | chapter 8, label noise and the noise ceiling (8.1) |
| `06-self-play.md:96, 572, 620, 625, 668` | 6.1.3, 6.8, 6.8.3, 6.9, 6.9.3 | chapter 12 (paths not taken) | chapter 12, paths not taken |
| `06-self-play.md:128, 446, 620` | 6.2.2, 6.5.3, 6.8.3 | chapter 8 (label noise) | chapter 8, label noise (8.1) |
| `06-self-play.md:620` | 6.8.3 | "was not a gain (chapter 8)" | chapter 8, auxiliary targets (8.6) |
| `06-self-play.md:446` | 6.5.3 | chapter 9 (where the released network loses) | chapter 9, cause profiles |
| `07-representations.md:445` | 7.5.3 | Chapter 8 (every model near a coin early) | chapter 8, label noise and playouts (8.1, 8.3) |
| `07-representations.md:671` | 7.8.2 | chapter 8 (Kendall's rank correlation) | chapter 8, Kendall's tau and move ranking (8.2, 8.4) |
| `07-representations.md:692` | 7.8.3 | chapter 8 (its labels) | chapter 8, playouts and search-score labels |
| `10-speed-is-strength.md:20` | Summary | "chapters 2 and 4 to 8" (the 8) | chapter 8 as a whole |
| `10-speed-is-strength.md:74` | 10.1.3 | "(chapters 7 and 8)"; "(chapter 9)" | chapter 8, data and targets; chapter 9, cause profiles |
| `10-speed-is-strength.md:100` | 10.1.3 | Chapter 9 | chapter 9, knowledge versus search |
| `10-speed-is-strength.md:216, 707` | 10.2.3 box; exercise 10.11 | Appendix E | Appendix E, building the engine |
| `11-openings-and-limits.md:3` | Prerequisites | Chapter 9 | chapter 9, replaying from positions; jittered budgets |
| `11-openings-and-limits.md:65` | 11.1.2 | chapter 9 tells it | chapter 9, cause profiles (win rate after k moves) |
| `11-openings-and-limits.md:112` | 11.1.3 | chapter 9 (the same device) | chapter 9, jittered budgets as controlled variation |
| `11-openings-and-limits.md:558, 825` | 11.3.3 box; exercise 11.12 | Appendix E | Appendix E, building `bot-tune` |
| `solutions/01-games-as-search.md:204` | How the running example's numbers were produced | Appendix E | Appendix E, the build and `cabal repl` |
| `solutions/04-supervised-learning.md:60` | Exercise 4.10 | chapter 8 | chapter 8, label noise in the early game (8.1.3) |
| `solutions/07-representations.md:56` | Exercise 7.12 | Appendix E | Appendix E, building the library |
| `README.md` | Contents, the "not covered" table | chapter 12 (AlphaZero as a path not taken) | chapter 12, paths not taken |

## Notes for the next editor pass

- **Appendix E** (running the code): every "with the code" exercise and several boxes assume it explains `cabal build exe:bot-tune` and `cabal repl lib:paper-soccer`; until it exists, chapter 2's box in section 2.2.2 gives the build command. When it lands, also drop "not yet written", "planned" and "when written" from the references above.
- **Appendix G** (bibliography), for chapter 3: Bradley and Terry, "Rank analysis of incomplete block designs: I. The method of paired comparisons" (*Biometrika*, 1952); Elo, *The Rating of Chessplayers, Past and Present* (1978); Hunter, "MM algorithms for generalized Bradley–Terry models" (*Annals of Statistics*, 2004); Efron and Tibshirani, *An Introduction to the Bootstrap* (1993); Agresti, *Categorical Data Analysis* (for the χ² test).
- **Appendix A** (a normal table) is needed by exercise 6.7.
- **Heading 4.2.3** still says "the first linear model" (the descriptive name is "the first linear learned evaluation"). Its anchor `#423-case-study-the-running-example-under-the-first-linear-model` is linked from chapters 7 and 8, Appendix B and solutions/07; rename it together with chapter 8 and those links.
- **Chapter 8's additions** (`08.md`) are not folded by pass 2; chapter 8 was being revised in parallel.
- Chapter 4 cites `docs/learned-features.md`, which says "W its width (10)"; the board is 8 wide. A fix in that file (outside the book) is due.
