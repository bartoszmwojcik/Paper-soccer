# Appendix G. Bibliography

The standard texts and papers the book cites, and the original sources of the methods it names after their authors. Each entry says where in the book it is cited. The book teaches each topic only as far as the project used it; these are the places to read the rest. Entries are grouped by topic, in the order of the chapters, and listed alphabetically by first author within a group.

The book cites no web page and no unpublished note outside this repository. The project's own research notes are cited in each chapter's sources table, not here.

## G.1 Artificial intelligence and games

- **Russell, S., and Norvig, P.** (2020). *Artificial Intelligence: A Modern Approach*, 4th edition. Pearson. The chapter on adversarial search and games tells the history of game-playing programs. Cited in [section 0.1](00-preface-and-the-game.md#01-who-this-book-is-for-and-how-to-read-it).

## G.2 Search

- **Auer, P., Cesa-Bianchi, N., and Fischer, P.** (2002). Finite-time analysis of the multiarmed bandit problem. *Machine Learning*, 47(2–3), 235–256. The UCB1 rule. Cited in [section 1.9](01-games-as-search.md#19-monte-carlo-tree-search).
- **Knuth, D. E., and Moore, R. W.** (1975). An analysis of alpha-beta pruning. *Artificial Intelligence*, 6(4), 293–326. The minimal tree. Cited in [section 1.3](01-games-as-search.md#13-alpha-beta-pruning-and-move-ordering).
- **Kocsis, L., and Szepesvári, C.** (2006). Bandit based Monte-Carlo planning. In *Machine Learning: ECML 2006*, Lecture Notes in Computer Science 4212, 282–293. Springer. UCT, "upper confidence bounds applied to trees". Cited in [section 1.9](01-games-as-search.md#19-monte-carlo-tree-search).
- **Steele, G. L., Lea, D., and Flood, C. H.** (2014). Fast splittable pseudorandom number generators. In *Proceedings of the 2014 ACM International Conference on Object Oriented Programming Systems Languages and Applications (OOPSLA)*, 453–472. ACM. The SplitMix generator. Named in [section 1.6](01-games-as-search.md#16-transposition-tables-and-zobrist-hashing) and [section 9.4](09-where-does-the-bot-lose.md#94-replaying-from-positions-jittered-budgets-as-controlled-variation).
- **Zobrist, A. L.** (1970). *A New Hashing Method with Application for Game Playing*. Technical Report 88, Computer Sciences Department, University of Wisconsin. Zobrist hashing. Named in [section 1.6](01-games-as-search.md#16-transposition-tables-and-zobrist-hashing) and [section 10.4](10-speed-is-strength.md#104-optimisation-that-keeps-behaviour).

## G.3 Graphs and flows

- **Cormen, T. H., Leiserson, C. E., Rivest, R. L., and Stein, C.** (2022). *Introduction to Algorithms*, 4th edition. MIT Press. The chapter on maximum flow proves the max-flow min-cut theorem. Cited in [section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow).
- **Edmonds, J., and Karp, R. M.** (1972). Theoretical improvements in algorithmic efficiency for network flow problems. *Journal of the ACM*, 19(2), 248–264. Augmenting paths found by breadth-first search. Named in [section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow).
- **Ford, L. R., and Fulkerson, D. R.** (1956). Maximal flow through a network. *Canadian Journal of Mathematics*, 8, 399–404. The augmenting-path method. Named in [section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow).
- **Menger, K.** (1927). Zur allgemeinen Kurventheorie. *Fundamenta Mathematicae*, 10, 96–115. Menger's theorem. Cited in [section 2.5](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow).

## G.4 Measurement and statistics

- **Agresti, A.** (2013). *Categorical Data Analysis*, 3rd edition. Wiley. Paired-comparison models and the χ² test of a model's fit. For [section 3.3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model) and [section 3.8](03-measuring-strength.md#38-does-one-number-fit-the-χ²-check).
- **Bradley, R. A., and Terry, M. E.** (1952). Rank analysis of incomplete block designs: I. The method of paired comparisons. *Biometrika*, 39(3/4), 324–345. The Bradley–Terry model. Named in [section 3.3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model).
- **Efron, B., and Tibshirani, R. J.** (1993). *An Introduction to the Bootstrap*. Chapman & Hall. The percentile bootstrap. For [section 3.5](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap).
- **Elo, A. E.** (1978). *The Rating of Chessplayers, Past and Present*. Arco. The Elo scale. Named in [section 3.2](03-measuring-strength.md#32-elo-and-the-expected-score).
- **Hunter, D. R.** (2004). MM algorithms for generalized Bradley–Terry models. *The Annals of Statistics*, 32(1), 384–406. The minorization–maximization fit. For [section 3.3](03-measuring-strength.md#33-many-players-at-once-the-bradleyterry-model).
- **Kendall, M. G.** (1938). A new measure of rank correlation. *Biometrika*, 30(1/2), 81–93. Kendall's tau. Named in [section 8.2](08-diagnosing-a-model.md#82-rank-correlation-kendalls-tau).
- **Kish, L.** (1965). *Survey Sampling*. Wiley. The design effect and the effective sample size of clustered samples. Named in [section 11.2](11-openings-and-limits.md#112-games-that-do-not-vary) and [section 11.3](11-openings-and-limits.md#113-random-starts-and-clusters-of-games).
- **Kullback, S., and Leibler, R. A.** (1951). On information and sufficiency. *The Annals of Mathematical Statistics*, 22(1), 79–86. The Kullback–Leibler divergence. Named in [section 8.1](08-diagnosing-a-model.md#81-label-noise-and-the-noise-ceiling).

## G.5 Machine learning and neural networks

- **Bishop, C. M.** (2006). *Pattern Recognition and Machine Learning*. Springer. Chapters 9 and 12 for unsupervised learning, which this book does not cover. Cited in the [README](README.md#what-this-book-does-not-cover).
- **Bishop, C. M., and Bishop, H.** (2024). *Deep Learning: Foundations and Concepts*. Springer. Convolutional networks, transformers and the rest of modern deep learning. Cited in the [README](README.md#what-this-book-does-not-cover).
- **Goodfellow, I., Bengio, Y., and Courville, A.** (2016). *Deep Learning*. MIT Press. Chapters 9–10 for convolutional and recurrent networks, chapter 12 for large-scale training. Cited in the [README](README.md#what-this-book-does-not-cover).
- **Kingma, D. P., and Ba, J.** (2015). Adam: A method for stochastic optimization. In *Proceedings of the 3rd International Conference on Learning Representations (ICLR)*. arXiv:1412.6980. The Adam optimiser. For [section 5.5](05-neural-networks.md#55-stochastic-and-mini-batch-gradient-descent-and-adam).

## G.6 Reinforcement learning and self-play

- **Bellman, R.** (1957). *Dynamic Programming*. Princeton University Press. The Bellman equation. Named in [section 6.8](06-self-play.md#68-temporal-difference-learning-theory-not-used-in-this-project).
- **Silver, D., Schrittwieser, J., Simonyan, K., et al.** (2017). Mastering the game of Go without human knowledge. *Nature*, 550, 354–359. AlphaGo Zero. Cited in [section 6.9](06-self-play.md#69-alphazero-style-search-with-policy-and-value-networks-theory-not-used-in-this-project) and the [README](README.md#what-this-book-does-not-cover).
- **Silver, D., Hubert, T., Schrittwieser, J., et al.** (2018). A general reinforcement learning algorithm that masters chess, shogi, and Go through self-play. *Science*, 362(6419), 1140–1144. AlphaZero. Cited in [section 6.9](06-self-play.md#69-alphazero-style-search-with-policy-and-value-networks-theory-not-used-in-this-project) and the [README](README.md#what-this-book-does-not-cover).
- **Sutton, R. S., and Barto, A. G.** (2018). *Reinforcement Learning: An Introduction*, 2nd edition. MIT Press. Chapter 4 (policy iteration), chapters 6, 7 and 12 (temporal-difference learning), chapter 13 (policy gradients). Cited in sections [6.3](06-self-play.md#63-self-play-and-the-generation-loop), [6.8](06-self-play.md#68-temporal-difference-learning-theory-not-used-in-this-project) and [6.9](06-self-play.md#69-alphazero-style-search-with-policy-and-value-networks-theory-not-used-in-this-project), and the [README](README.md#what-this-book-does-not-cover).
- **Tesauro, G.** (1995). Temporal difference learning and TD-Gammon. *Communications of the ACM*, 38(3), 58–68. TD-Gammon. Cited in [section 6.8](06-self-play.md#68-temporal-difference-learning-theory-not-used-in-this-project) and the [README](README.md#what-this-book-does-not-cover).

## G.7 Performance

- **Amdahl, G. M.** (1967). Validity of the single processor approach to achieving large scale computing capabilities. In *Proceedings of the AFIPS Spring Joint Computer Conference*, 483–485. Amdahl's law. Named in [section 10.3](10-speed-is-strength.md#103-profiling-where-does-the-time-go).

## G.8 Methods named without a publication

- **Texel-style fitting.** [Section 2.6](02-evaluation-by-hand.md#26-fitting-the-weights-to-game-results) names the method after the chess program Texel, whose author described it in public; it was published as a description for chess programmers, not as a paper or a book, and the chapter gives no reference. The section teaches the method in full.
- **FNV-1a.** The hash of [section 10.4](10-speed-is-strength.md#104-optimisation-that-keeps-behaviour) is named after its designers, Fowler, Noll and Vo; it is defined by its two constants, which the section gives.
