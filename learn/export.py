#!/usr/bin/env python3
"""Write a learned model into the Haskell module compiled into the app (E31,
spec .ai/specs/2026-12-01-learned-eval-bot.md, I2).

    python3 learn/export.py MODEL.json [OUT.hs]

MODEL.json is a model file in the format of `PaperSoccer.Learned` (M3). OUT
defaults to src/PaperSoccer/Learned/Release.hs of this repository: the release
model, which `search-learned:N` plays. Another file next to it keeps a model as
a bot of its own: the file's name is the module's, as in Learned/G3.hs, and
`PaperSoccer.Ladder.parseLevel` gives it an id. Only a linear model of format 1 with 15
features and four finite weight sets is accepted; anything else stops with a
reason and leaves OUT as it was. The same model always gives the same bytes.

That the feature names are the ones this build computes is checked by
`cabal test` (test/LearnedSpec.hs), not here: the names have one home,
`PaperSoccer.Features`.

Standard library only. Tests: python3 learn/test_export.py
"""

from __future__ import annotations

import json
import math
import os
import re
import sys

FORMAT = 1
MLP_FORMAT = 2  # E34 (addendum N4): format 1 plus `layers`
FEATURE_COUNT = 15
NET_INPUTS = FEATURE_COUNT + 4  # the features, then the seal state one hot (N1)
# the seal states, with the field of `Model` each one fills
SETS = [("neither", "mdNeither"), ("own", "mdOwn"), ("attacked", "mdAttacked"), ("both", "mdBoth")]
INT_MIN, INT_MAX = -(2**63), 2**63 - 1
DEFAULT_OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src", "PaperSoccer", "Learned", "Release.hs"
)


class BadModel(ValueError):
    """The model file cannot be released; the message says why."""


# Validation --------------------------------------------------------------------------


def _object(v: object, what: str) -> dict:
    if not isinstance(v, dict):
        raise BadModel(f"{what} is not an object")
    return v


def _field(o: dict, key: str, what: str) -> object:
    if key not in o:
        raise BadModel(f"{what} has no field {key!r}")
    return o[key]


def _int(v: object, what: str) -> int:
    # bool is an int in Python, but not in JSON
    if isinstance(v, bool) or not isinstance(v, int) or not INT_MIN <= v <= INT_MAX:
        raise BadModel(f"{what} is not an integer")
    return v


def _double(v: object, what: str) -> float:
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        raise BadModel(f"{what} is not a number")
    try:
        d = float(v)
    except OverflowError:
        d = math.inf
    if not math.isfinite(d):
        raise BadModel(f"{what} is not a finite number")
    return d


def _string(v: object, what: str) -> str:
    if not isinstance(v, str):
        raise BadModel(f"{what} is not a string")
    return v


def validate(data: object) -> dict:
    """The parsed JSON as {features, sets: {name: (bias, weights)}, iteration,
    seeds, log_loss}; `BadModel` when it is not a model to release."""
    top = _object(data, "the model")
    fmt = _int(_field(top, "format", "the model"), "format")
    if fmt not in (FORMAT, MLP_FORMAT):
        raise BadModel(f"model format {fmt}, this script reads formats {FORMAT} and {MLP_FORMAT}")
    if fmt == FORMAT and "layers" in top:
        raise BadModel("the model has hidden layers (MLP) but is format 1; an MLP is format 2")
    layers = _layers(_field(top, "layers", "the model")) if fmt == MLP_FORMAT else None
    names = _field(top, "features", "the model")
    if not isinstance(names, list):
        raise BadModel("features is not a list")
    names = [_string(n, "a feature name") for n in names]
    if len(names) != FEATURE_COUNT or len(set(names)) != FEATURE_COUNT:
        raise BadModel(f"{len(names)} features ({len(set(names))} distinct), expected {FEATURE_COUNT}")
    sets = _object(_field(top, "sets", "the model"), "sets")
    unknown = sorted(set(sets) - {name for name, _ in SETS})
    if unknown:
        raise BadModel(f"unknown weight sets {unknown}")
    out = {}
    for name, _ in SETS:
        s = _object(_field(sets, name, "sets"), f"sets.{name}")
        bias = _double(_field(s, "bias", f"sets.{name}"), f"{name}.bias")
        weights = _field(s, "weights", f"sets.{name}")
        if not isinstance(weights, list):
            raise BadModel(f"{name}.weights is not a list")
        if len(weights) != FEATURE_COUNT:
            raise BadModel(f"the weight set {name!r} has {len(weights)} weights, expected {FEATURE_COUNT}")
        out[name] = (bias, [_double(w, f"{name}.weights[{i}]") for i, w in enumerate(weights)])
    # optional, with the defaults of the Haskell loader
    tr = _object(top.get("training", {}), "training")
    loss = tr.get("log_loss")
    return {
        "features": names,
        "sets": out,
        "layers": layers,
        "iteration": _int(tr.get("iteration", 0), "training.iteration"),
        "seeds": _string(tr.get("seeds", ""), "training.seeds"),
        "log_loss": None if loss is None else _double(loss, "training.log_loss"),
    }


def _layers(raw: object) -> list:
    """The layers of a format 2 model as [(rows, bias)], with the shapes the
    engine requires (N4, N5): one or two hidden layers of 1-256 units, the
    first taking 19 inputs, the last one output."""
    if not isinstance(raw, list) or not 2 <= len(raw) <= 3:
        raise BadModel("layers must hold one or two hidden layers and the output layer")
    out, inputs = [], NET_INPUTS
    for k, layer in enumerate(raw):
        lo = _object(layer, f"layer {k}")
        rows = _field(lo, "weights", f"layer {k}")
        bias = _field(lo, "bias", f"layer {k}")
        if not isinstance(rows, list) or not rows or not all(isinstance(r, list) for r in rows):
            raise BadModel(f"layer {k}: weights is not a list of rows")
        if not isinstance(bias, list) or len(bias) != len(rows):
            raise BadModel(f"layer {k}: one bias per output expected")
        if any(len(r) != inputs for r in rows):
            raise BadModel(f"layer {k} takes {inputs} inputs, a row differs")
        last = k == len(raw) - 1
        if last and len(rows) != 1:
            raise BadModel(f"the last layer has {len(rows)} outputs, expected 1")
        if not last and len(rows) > 256:
            raise BadModel(f"layer {k} has {len(rows)} units, at most 256")
        out.append(([[_double(v, f"layer {k}.weights") for v in r] for r in rows], [_double(v, f"layer {k}.bias") for v in bias]))
        inputs = len(rows)
    return out


def read_model(path: str) -> dict:
    with open(path, encoding="utf-8") as f:
        try:
            data = json.load(f)
        except ValueError as e:  # bad JSON or bad UTF-8
            raise BadModel(f"not a model file: {e}") from e
    return validate(data)


# Haskell -----------------------------------------------------------------------------


def hs_double(d: float) -> str:
    """A Haskell expression for exactly this double, safe as an argument.

    `repr` is the shortest text that reads back as the same double, and each
    of its forms (0.5, 1e-05, 1e+16) is a Haskell literal. A negative number
    is a negation in Haskell, so it needs parentheses."""
    return f"({d!r})" if math.copysign(1.0, d) < 0 else repr(d)


def hs_int(n: int) -> str:
    return f"({n})" if n < 0 else str(n)


def hs_string(s: str) -> str:
    """A Haskell string literal in plain ASCII. `\\&` ends a numeric escape,
    so a digit that follows is not read as part of it."""
    out = []
    for c in s:
        if c in '"\\':
            out.append("\\" + c)
        elif " " <= c <= "~":
            out.append(c)
        else:
            out.append(f"\\{ord(c)}\\&")
    return '"' + "".join(out) + '"'


def hs_list(items: list[str], indent: int, per_line: int) -> str:
    pad = "\n" + " " * indent
    rows = [", ".join(items[i : i + per_line]) for i in range(0, len(items), per_line)]
    return "[ " + (pad + ", ").join(rows) + pad + "]"


RELEASE = """\
-- | The release model: the learned model compiled into the app, which
-- @search-learned:N@ plays (spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, I2).
"""

KEPT = """\
-- | A learned model kept as a bot of its own, next to the release model
-- ("PaperSoccer.Learned.Release"); @PaperSoccer.Ladder.parseLevel@ names it.
"""

PLACEHOLDER = """\
--
-- A placeholder: every weight is zero, so every position scores 0. It stands
-- here until the loop from zero weights (epic E32) has a champion.
"""


def module_name(path: str) -> str:
    stem, ext = os.path.splitext(os.path.basename(path))
    if ext != ".hs" or not re.fullmatch(r"[A-Z][A-Za-z0-9]*", stem):
        raise BadModel(f"{path} is not a Haskell module file such as G3.hs")
    return stem


def render(model: dict, module: str = "Release") -> str:
    """The module's text for a validated model."""
    zero = all(x == 0 for bias, weights in model["sets"].values() for x in [bias, *weights])
    loss = model["log_loss"]
    fields = []
    for name, field in SETS:
        bias, weights = model["sets"][name]
        values = hs_list([hs_double(w) for w in weights], 10, 5)
        fields.append(f"{field} =\n        WeightSet\n          {hs_double(bias)}\n          {values}")
    training = " ".join(
        [
            "mdTraining = Training",
            hs_int(model["iteration"]),
            hs_string(model["seeds"]),
            "Nothing" if loss is None else f"(Just {hs_double(loss)})",
        ]
    )
    if model.get("layers"):
        layers = []
        for rows, bias in model["layers"]:
            w = hs_list([hs_double(v) for row in rows for v in row], 14, 5)
            b = hs_list([hs_double(v) for v in bias], 14, 5)
            layers.append(f"Layer\n            {len(rows[0])}\n            (VU.fromList\n              {w})\n            (VU.fromList\n              {b})")
        net = "mdNet =\n        Just . Net $\n          [ " + "\n          , ".join(layers) + "\n          ]"
    else:
        net = "mdNet = Nothing"
    body = "\n    , ".join([*fields, net, training])
    release = module == "Release"
    return f"""\
{RELEASE if release else KEPT}\
--
-- GENERATED, do not edit. Written from a model file by
--
-- > python3 learn/export.py MODEL.json{"" if release else f" src/PaperSoccer/Learned/{module}.hs"}
{PLACEHOLDER if zero and release else ""}\
module PaperSoccer.Learned.{module}
  ( releaseModel
  , releaseFeatures
  ) where

{"import Data.Vector.Unboxed qualified as VU" + chr(10) if model.get("layers") else ""}\
import PaperSoccer.Learned ({"Layer (..), " if model.get("layers") else ""}Model (..), {"Net (..), " if model.get("layers") else ""}Training (..), WeightSet (..))

-- | The weights, with the training summary of the model file.
releaseModel :: Model
releaseModel =
  Model
    {{ {body}
    }}

-- | The feature names of the model file. The tests require them to be
-- 'PaperSoccer.Features.featureNames': otherwise the weights belong to
-- another feature vector, and the model must be trained and exported again.
releaseFeatures :: [String]
releaseFeatures =
  {hs_list([hs_string(n) for n in model["features"]], 2, 1)}
"""


def write_atomic(path: str, text: str) -> None:
    """Through a temporary file and a rename: OUT is the old or the new module,
    never half of one."""
    tmp = f"{path}.{os.getpid()}.tmp"
    try:
        with open(tmp, "w", encoding="ascii", newline="\n") as f:
            f.write(text)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def main(argv: list[str]) -> int:
    if len(argv) not in (1, 2) or any(a.startswith("-") for a in argv):
        print("usage: python3 learn/export.py MODEL.json [OUT.hs]", file=sys.stderr)
        return 2
    out = argv[1] if len(argv) == 2 else DEFAULT_OUT
    try:
        write_atomic(out, render(read_model(argv[0]), module_name(out)))
    except BadModel as e:
        print(f"{argv[0]}: {e}", file=sys.stderr)
        return 1
    except OSError as e:
        print(e, file=sys.stderr)
        return 1
    print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
