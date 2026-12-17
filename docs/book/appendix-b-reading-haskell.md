# Appendix B. Reading Haskell for this book

The engine, the search and the bots of this project are written in Haskell. You do not need to write Haskell to read this book, but you will read short excerpts of it. This appendix teaches the part of the language the excerpts use, with real lines from the repository at the [book pin](README.md). Read it once before chapter 1, and come back when an excerpt has a construct you do not recognise. Each section ends with the Python you would write for the same thing.

If you already know a functional language (OCaml, F#, Scala, Elm), skim the headings: the syntax is the only new part.

## B.1 Files, modules and comments

A Haskell file is a **module**. Its first lines name it and list what it exports; then come `import` lines. A module `PaperSoccer.Board` lives in `src/PaperSoccer/Board.hs`.

- `-- text` is a comment to the end of the line. `-- | text` is a documentation comment for the definition below it; `-- ^ text` documents the field or argument just before it. `{- … -}` is a block comment.
- Indentation matters, as in Python: the lines of one definition are indented further than its first line.
- `import PaperSoccer.Bitboard qualified as B` makes the module's names available as `B.name` (older code writes the same thing as `import qualified PaperSoccer.Bitboard as B`). When you see `B.reachableEndRows`, it is the function `reachableEndRows` from the module imported as `B`.

## B.2 Types and type signatures

Most definitions are preceded by a **type signature**, a line with `::` ("has type"):

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:91-93`

```haskell
other :: Player -> Player
other First = Second
other Second = First
```

1. `other :: Player -> Player`: `other` is a function from a `Player` to a `Player`. The arrow `->` separates the argument type from the result type.
2. `other First = Second`: when the argument is `First`, the result is `Second`.
3. `other Second = First`: and the other way round.

Lines 2 and 3 are **equations**, tried from top to bottom; the first that matches the argument is used. This is called **pattern matching** (B.4).

A function of two arguments has two arrows: `onField :: Size -> Point -> Bool` takes a `Size` and a `Point` and returns a `Bool`, while `centre :: Size -> Point` has one arrow and takes one argument. Read `A -> B -> C` as "takes an `A` and a `B`, returns a `C`". (Strictly, `A -> B -> C` is a function that takes an `A` and returns a function from `B` to `C`; so `onField s` alone is a valid expression, the function "is this point on the field of size `s`?". This is called *currying* or *partial application*, and you will see it when a function is passed fewer arguments than its signature has.)

The excerpts also use names defined elsewhere in their module or in another module (`Size`, `sizeWidth`, `goalLow`, …). Their names say what they are; where a chapter needs one, it explains it. Comments in the code may use the project's shorthand (rule ids such as R04, epic ids such as E09); [Appendix D](appendix-d-glossary.md#index-of-project-terms) maps them.

Common types in the excerpts:

| Type | Meaning | Python |
|---|---|---|
| `Int` | a machine integer (64 bits here) | `int` |
| `Double` | a 64-bit floating-point number | `float` |
| `Bool` | `True` or `False` | `bool` |
| `[a]` | a list of values of type `a`, for example `[Int]` | `list` |
| `(a, b)` | a pair (a tuple), for example `(Int, Int)` | `tuple` |
| `Maybe a` | either `Nothing` or `Just x` with `x` of type `a` | `None` or a value |
| `Either e a` | either `Left err` (a failure) or `Right x` (a success) | an exception, or a result |
| `Word64` | an unsigned 64-bit machine word, used for bitboards | `int` masked to 64 bits |

A **type synonym** gives a new name to an existing type:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:85-85`

```haskell
type Point = (Int, Int)
```

1. A `Point` is a pair of integers, `(x, y)`.

## B.3 Data types

`data` defines a new type by listing its possible values, called **constructors**:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:105-106`

```haskell
data Direction = N | NE | E | SE | S | SW | W | NW
  deriving (Eq, Ord, Show, Enum, Bounded)
```

1. A `Direction` is one of eight values. `|` reads "or".
2. `deriving (…)` asks the compiler to write standard functions for the type: equality (`Eq`), ordering (`Ord`), printing (`Show`), counting through the values (`Enum`) and a first and last value (`Bounded`).

Types and constructors live in separate name spaces, so the same word can be both: `Goal` is a type (`TopGoal` or `BottomGoal`, a goal of the board) and, below, a constructor of `Ending` (`Goal p`, "player `p` scored"). Which one is meant is clear from the position: types appear in signatures after `::`, constructors in expressions and patterns.

Constructors may carry values. An `Ending` (how a game ended) names the player who caused it:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:202-209`

```haskell
data Ending
  = -- | the player passed into the opponent's goal and wins (R04)
    Goal Player
  | -- | the player passed into their own goal and loses (R04)
    OwnGoal Player
  | -- | the player to move had no legal pass and loses (R07)
    Stuck Player
  deriving (Eq, Ord, Show)
```

1. An `Ending` is a `Goal`, an `OwnGoal` or a `Stuck`, each carrying a `Player`. `Goal First` is the value "the first player scored".
2. The `-- |` lines are documentation for each constructor; a comment may sit between `=` or `|` and the constructor it describes.

In Python this would be a small class hierarchy, or a tagged tuple such as `("goal", "first")`.

**Records** are data types whose fields have names:

Excerpt: `src/PaperSoccer/Bot.hs@84a9a61:133-141`

```haskell
data SearchConfig = SearchConfig
  { scTimeMs :: Int
  , scNodes :: Int
  -- ^ node budget for the pure 'chooseMove' (tests, the ladder)
  , scSolver :: Bool
  -- ^ try the exact endgame proof first (E09)
  , scEval :: SearchEval
  }
  deriving (Eq, Show)
```

1. The type `SearchConfig` has one constructor, also called `SearchConfig`, with four named fields.
2. `scTimeMs :: Int` is a field of type `Int` (the time limit in milliseconds). Each field name is also a function: `scTimeMs c` reads the field of a config `c`, like `c.sc_time_ms` in Python.
3. `-- ^` documents the field above it.

You will also see a record built (`SearchConfig {scTimeMs = 1000, …}`) and updated (`c {scNodes = 500000}`, a copy of `c` with one field changed; Haskell values never change in place).

## B.4 Pattern matching, `case` and guards

An equation can take its argument apart. `winner` says who won from how the game ended:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:211-214`

```haskell
winner :: Ending -> Player
winner (Goal p) = p
winner (OwnGoal p) = other p
winner (Stuck p) = other p
```

1. The signature: from an `Ending` to a `Player`.
2. If the ending is `Goal p`, the variable `p` is bound to the scorer, and the scorer won.
3. After an own goal by `p`, the other player won.
4. After `p` got stuck, the other player won.

`case … of` does the same inside an expression:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:117-126`

```haskell
delta :: Direction -> (Int, Int)
delta d = case d of
  N -> (0, -1)
  NE -> (1, -1)
  E -> (1, 0)
  SE -> (1, 1)
  S -> (0, 1)
  SW -> (-1, 1)
  W -> (-1, 0)
  NW -> (-1, -1)
```

1. `delta` turns a direction into a step `(dx, dy)`.
2. `case d of` looks at `d`; each following line is `pattern -> result`. North is `(0, -1)` because `y` grows towards the bottom goal ([chapter 0](00-preface-and-the-game.md#02-the-rules-of-paper-soccer)).

**Guards** are conditions on an equation, each starting with `|`, tried in order:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:155-160`

```haskell
goalOf :: Size -> Point -> Maybe Goal
goalOf s (x, y)
  | x < goalLow s || x > goalHigh s = Nothing
  | y == -1 = Just TopGoal
  | y == sizeLength s + 1 = Just BottomGoal
  | otherwise = Nothing
```

1. `goalOf` says which goal, if any, a point lies in. The result is a `Maybe Goal`: `Nothing` (no goal) or `Just g`.
2. The argument `(x, y)` is a pattern: the point is taken apart into its coordinates.
3. If `x` is left of the left post or right of the right post, the point is in no goal. `||` is "or", `&&` is "and".
4. At `y == -1` (one row above the field) it is the top goal.
5. One row below the field it is the bottom goal.
6. `otherwise` is simply `True`: the last case.

In Python: an `if … elif … else` chain returning `None` or a value.

An `@` in a pattern names the whole value as well as its parts: in `onSide s p@(x, y)`, `p` is the point and `x`, `y` its coordinates.

## B.5 Applying functions, operators and precedence

Function application is a space, not parentheses: `sizeWidth s` is `size_width(s)` in Python, and `onField s p` is `on_field(s, p)`. Application binds tighter than any operator, so ``sizeWidth s `div` 2`` means ``(sizeWidth s) `div` 2``.

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:142-143`

```haskell
centre :: Size -> Point
centre s = (sizeWidth s `div` 2, sizeLength s `div` 2)
```

1. The centre of a board of size `s`: half its width, half its length.
2. A function name in backquotes is used as an operator: ``a `div` b`` is `div a b`, integer division rounding down (Python's `a // b`). ``a `mod` b`` is the remainder.

Other operators you will meet:

| Haskell | Meaning | Python |
|---|---|---|
| `==`, `/=` | equal, not equal | `==`, `!=` |
| `&&`, `\|\|`, `not` | and, or, not | `and`, `or`, `not` |
| `x : xs` | the list with `x` in front of `xs` | `[x] + xs` |
| `xs ++ ys` | two lists joined | `xs + ys` |
| `f $ x` | `f x`; used to avoid parentheses: `f $ g $ h x` is `f (g (h x))` | |
| `f . g` | function composition: `(f . g) x` is `f (g x)` | `lambda x: f(g(x))` |
| `\x -> e`, `\x y -> e` | an anonymous function (a lambda) of one or two arguments | `lambda x: e`, `lambda x, y: e` |
| `<>` | joins two strings (or two lists) | `+` |
| `fromIntegral n` | converts an integer to another number type, for example to `Double` | `float(n)` |

## B.6 `let`, `where` and local definitions

`let … in …` defines local names before an expression:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:128-129`

```haskell
step :: Direction -> Point -> Point
step d (x, y) = let (dx, dy) = delta d in (x + dx, y + dy)
```

1. `step` moves a point one step in a direction.
2. `let (dx, dy) = delta d` takes the step apart (a pattern again); `in (x + dx, y + dy)` is the result.

`where` does the same after the expression, which reads "the result is …, where …". A `where` belongs to the whole equation, so its names can be used in every branch of a `case` or every guard above it. This excerpt computes the learned evaluation's *logit* (chapter 4 defines it: the score that becomes a win probability): the linear part plus, if the model has one, the network's output:

Excerpt: `src/PaperSoccer/Learned.hs@84a9a61:185-191`

```haskell
modelLogit :: Model -> SealState -> [Int] -> Double
modelLogit m s xs = case mdNet m of
  Nothing -> v
  Just net -> v + netOutput net s xs
  where
    WeightSet b ws = weightSet m s
    v = b + sum (zipWith (\w x -> w * fromIntegral x) ws xs)
```

1. `modelLogit` takes a model `m`, a *seal state* `s` (one of four categories of position, by whether either goal can still be reached; chapter 2 explains sealed goals) and a list of integer features `xs`, and returns a `Double`.
2. `mdNet m` is a `Maybe`: the model may or may not have a neural network. Without one, the result is `v`.
3. With a network `net`, the result is `v` plus the network's output.
4. `where` introduces the names used above.
5. `WeightSet b ws = weightSet m s`: pick the weight set for the seal state, and take it apart into a bias `b` and a list of weights `ws`.
6. `v` is `b` plus the sum of the products of each weight with its feature. `zipWith f ws xs` walks the two lists in step and applies `f` to each pair; `\w x -> w * fromIntegral x` is the function that multiplies a weight by a feature converted to `Double`.

In Python, line 6 is `v = b + sum(w * float(x) for w, x in zip(ws, xs))`.

## B.7 Lists, comprehensions and the standard functions

Lists are the most common data structure in the excerpts. `[1, 2, 3]` is a list; `[]` is the empty list; `[minBound .. maxBound]` is every value of a `Bounded`, `Enum` type in order (for `Direction`, the eight directions).

A **list comprehension** builds a list, like Python's:

Excerpt: `src/PaperSoccer/Board.hs@84a9a61:136-139`

```haskell
directionTo :: Point -> Point -> Maybe Direction
directionTo from to = case [d | d <- allDirections, step d from == to] of
  (d : _) -> Just d
  [] -> Nothing
```

1. `directionTo` finds the direction from one point to a neighbouring one, if they are neighbours.
2. `[d | d <- allDirections, step d from == to]` is "every direction `d` such that stepping from `from` in direction `d` lands on `to`"; in Python, `[d for d in all_directions if step(d, frm) == to]`.
3. `(d : _)` matches a list with a first element `d` and any rest (`_` matches anything and names nothing). Then the answer is `Just d`.
4. `[]` matches the empty list: they are not neighbours.

Standard functions on lists:

| Haskell | Meaning | Python |
|---|---|---|
| `map f xs` | apply `f` to every element | `[f(x) for x in xs]` |
| `filter p xs` | keep the elements where `p` is true | `[x for x in xs if p(x)]` |
| `sum xs`, `maximum xs`, `length xs` | as named | `sum`, `max`, `len` |
| `zip xs ys`, `zipWith f xs ys` | pairs; `f` applied to pairs | `zip`, `map(f, xs, ys)` |
| `take n xs`, `drop n xs` | the first `n`; all but the first `n` | `xs[:n]`, `xs[n:]` |
| `foldl' f z xs` | a strict left fold: `f (f (f z x1) x2) x3 …` | `functools.reduce(f, xs, z)` |
| `concatMap f xs` | `map` then join the lists | `[y for x in xs for y in f(x)]` |

## B.8 Laziness, strictness and the bang

Haskell evaluates an expression only when its value is needed (**lazy evaluation**). The search uses this on purpose: the list of the search's iterations at depth 1, 2, 3, … (up to depth 64) is written as if all were computed, and only as many are computed as the budget allows (chapter 1).

Laziness can also keep unevaluated work in memory. Code that must be fast forces evaluation:

- `foldl'` (with a prime) is the strict version of a fold: it computes the running value at each step.
- A `!` before a field type (`!Int`) or a variable (`!acc`) means "evaluate this now".
- `seq a b` evaluates `a`, then returns `b`.

You can read all three as "no hidden work is left for later"; they do not change the result.

## B.9 Effects: `IO`, `do` and `ST`

A function whose type has no `IO` cannot read files, use the clock or print. The rules engines and the search are pure in this sense (the same input always gives the same output, which is what makes the project's runs reproducible). Code that does effects has a type ending in `IO a`, and is written in a `do` block, one action per line. A minimal example, not from the repository (illustration):

```haskell
main = do
  text <- readFile "games.csv"
  print (length (lines text))
```

`x <- action` runs the action and names its result. In Python this is ordinary sequential code.

`ST` is a cousin of `IO` that allows mutable arrays inside a function that is pure from outside; chapter 10 explains why the search's transposition table (a cache of positions already searched, chapter 1) uses it.

## B.10 Bits and bitboards

The fast engine stores sets of board points as bits of machine words (chapter 1). The operations you will see come from `Data.Bits`:

| Haskell | Meaning | Python |
|---|---|---|
| `a .&. b`, `a .\|. b`, `xor a b` | bitwise and, or, exclusive or | `a & b`, `a \| b`, `a ^ b` |
| `complement a` | every bit flipped | `~a` (masked) |
| `shiftL a n`, `shiftR a n` | shift left, right by `n` bits | `a << n`, `a >> n` |
| `popCount a` | the number of 1 bits | `bin(a).count("1")` |
| `testBit a i`, `setBit a i` | read bit `i`, set bit `i` | `a >> i & 1`, `a \| 1 << i` |

## B.11 Type classes, briefly

A signature such as `sum :: Num a => [a] -> a` has a **constraint** before `=>`: `sum` works for any type `a` that is a number (`Num`). `Eq a`, `Ord a` and `Show a` say that values of `a` can be compared for equality, ordered and printed. You can ignore constraints when reading: they say which types a function accepts, not what it does.

## B.12 Where to learn more

- *Learn You a Haskell for Great Good!* by Miran Lipovača (free online) is a friendly first book.
- *Haskell Programming from First Principles* by Christopher Allen and Julie Moronuki is a thorough one.
- The language's standard functions are documented at hackage.haskell.org (package `base`).
