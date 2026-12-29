#!/usr/bin/env python3
"""The book's worked examples: every hand computation in the text, computed.

    python3 docs/book/tools/worked.py            # print every worked example
    python3 docs/book/tools/worked.py 3.2        # print one (by its id)
    python3 docs/book/tools/worked.py --check    # each result appears in its chapter

Standard library only. The examples live in docs/book/tools/examples/chNN.py,
one module per chapter, so chapters written in parallel never edit the same
file. Each module registers its examples with @example:

    from worked import example, elo_from_score

    @example("3.1", "03-measuring-strength.md", "Elo difference from a 54% score")
    def _():
        d = elo_from_score(0.54)
        return [("Elo difference", f"{d:.1f}")]

An example returns (label, text) pairs. `--check` fails when a text does not
occur verbatim in the chapter file, so the chapter and the computation cannot
drift apart: write the number in the chapter exactly as the example prints it.
"""

import importlib.util
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BOOK = os.path.dirname(HERE)

EXAMPLES = []  # (id, chapter file, title, function)


def example(ident, chapter, title):
    def register(fn):
        EXAMPLES.append((ident, chapter, title, fn))
        return fn
    return register


# ------------------------------------------------------------------ helpers
# Shared formulas. A chapter that needs another adds it to its own module;
# move it here only when a second chapter needs it.

def sigmoid(z):
    return 1.0 / (1.0 + math.exp(-z))


def log_loss(p, y):
    """Cross-entropy of one prediction p (probability of y = 1) and label y in [0, 1]."""
    return -(y * math.log(p) + (1 - y) * math.log(1 - p))


def score_from_elo(d):
    """Expected score of a player d Elo points above the opponent."""
    return 1.0 / (1.0 + 10 ** (-d / 400.0))


def elo_from_score(s):
    """Elo difference that gives the expected score s (0 < s < 1)."""
    return 400.0 * math.log10(s / (1.0 - s))


def binomial_se(p, n):
    """Standard error of a win rate p measured on n independent games."""
    return math.sqrt(p * (1 - p) / n)


def bootstrap(values, stat, resamples=1000, seed=1, level=0.95):
    """Percentile bootstrap interval of stat(sample) over resamples of values."""
    rng = random.Random(seed)
    n = len(values)
    stats = sorted(stat([values[rng.randrange(n)] for _ in range(n)]) for _ in range(resamples))
    lo = stats[int(math.floor((1 - level) / 2 * resamples))]
    hi = stats[int(math.ceil((1 + level) / 2 * resamples)) - 1]
    return lo, hi


# ------------------------------------------------------------------ driver
def load_examples():
    folder = os.path.join(HERE, "examples")
    sys.path.insert(0, HERE)
    sys.modules.setdefault("worked", sys.modules[__name__])
    for name in sorted(os.listdir(folder)):
        if name.startswith("ch") and name.endswith(".py"):
            spec = importlib.util.spec_from_file_location(name[:-3], os.path.join(folder, name))
            spec.loader.exec_module(importlib.util.module_from_spec(spec))


def key(ident):
    return tuple(int(p) if p.isdigit() else p for p in ident.replace("-", ".").split("."))


def main(argv):
    load_examples()
    examples = sorted(EXAMPLES, key=lambda e: key(e[0]))
    ids = [e[0] for e in examples]
    if len(set(ids)) != len(ids):
        sys.exit("worked.py: duplicate example ids")
    check = "--check" in argv
    wanted = [a for a in argv if not a.startswith("--")]
    bad = 0
    for ident, chapter, title, fn in examples:
        if wanted and ident not in wanted:
            continue
        results = fn()
        if check:
            path = os.path.join(BOOK, chapter)
            text = open(path, encoding="utf-8").read() if os.path.exists(path) else None
            for label, value in results:
                if text is None or value not in text:
                    bad += 1
                    print(f"worked.py: example {ident} ({chapter}): {label} = {value} not in the chapter")
        else:
            print(f"Example {ident} ({chapter}): {title}")
            for label, value in results:
                print(f"  {label}: {value}")
    if check:
        if bad:
            sys.exit(1)
        print(f"worked.py: {len(examples)} example(s) agree with their chapters")


if __name__ == "__main__":
    main(sys.argv[1:])
