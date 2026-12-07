#!/usr/bin/env python3
"""Tests of learn/export.py (E31, I2). Not part of CI (the spec's Q3 keeps CI
to Haskell and web); run it after changing export.py:

    python3 learn/test_export.py

That the generated module compiles and equals the model file is checked on the
Haskell side, by `cabal test` on the committed module (test/LearnedSpec.hs).
"""

import copy
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True  # no __pycache__ in the repository

import export  # noqa: E402

NAMES = [f"f{i}" for i in range(15)]
# doubles that are easy to get wrong: no short decimal, exponents of both
# signs, the smallest and the largest, a negative zero
HARD = [0.1, -0.1, 1 / 3, -2 / 3, 1e-05, -1.5e-07, 1e16, -1e22, 5e-324, 1.7976931348623157e308, -0.0, 0.30000000000000004, 123456789.125, 1.0, -3.0]


def model(**changes):
    m = {
        "format": 1,
        "features": list(NAMES),
        "sets": {s: {"bias": 0, "weights": [0] * 15} for s in ["neither", "own", "attacked", "both"]},
        "training": {"iteration": 0, "seeds": "", "log_loss": None},
    }
    m.update(changes)
    return m


def trained():
    m = model(training={"iteration": 7, "seeds": "100000-100999", "log_loss": 0.6123456789})
    m["sets"]["neither"] = {"bias": -1.5, "weights": list(HARD)}
    return m


def render(m):
    return export.render(export.validate(m))


class Numbers(unittest.TestCase):
    # Haskell 2010 float literals: a decimal point with digits on both sides,
    # an exponent, or both
    LITERAL = re.compile(r"\d+\.\d+([eE][-+]?\d+)?|\d+[eE][-+]?\d+")

    def test_doubles_are_haskell_and_read_back_exactly(self):
        for d in HARD:
            text = export.hs_double(d)
            negative = text.startswith("(-")
            self.assertEqual(negative, repr(d).startswith("-"), text)
            digits = text[2:-1] if negative else text
            self.assertRegex(digits, r"\A(" + self.LITERAL.pattern + r")\Z")
            back = -float(digits) if negative else float(digits)
            self.assertEqual(back.hex(), d.hex())

    def test_integers_in_the_file_become_doubles(self):
        m = model()
        m["sets"]["own"]["bias"] = -3
        self.assertIn("(-3.0)", render(m))

    def test_ints(self):
        self.assertEqual([export.hs_int(n) for n in [0, 7, -7]], ["0", "7", "(-7)"])


class Strings(unittest.TestCase):
    def test_escapes(self):
        self.assertEqual(export.hs_string('a"b\\c'), r'"a\"b\\c"')
        # a digit after a numeric escape must not join it
        self.assertEqual(export.hs_string("\n1"), r'"\10\&1"')
        self.assertEqual(export.hs_string("ż-}"), r'"\380\&-}"')
        self.assertEqual(export.hs_string("100000-100999"), '"100000-100999"')

    def test_seeds_stay_inside_their_literal(self):
        text = render(model(training={"seeds": '"\nmain = undefined'}))
        self.assertNotIn("\nmain", text)
        text.encode("ascii")


class Module(unittest.TestCase):
    def test_the_training_summary(self):
        self.assertIn('mdTraining = Training 7 "100000-100999" (Just 0.6123456789)', render(trained()))
        self.assertIn('mdTraining = Training 0 "" Nothing', render(model()))
        m = model()
        del m["training"]
        self.assertEqual(render(m), render(model()))

    def test_each_set_goes_to_its_own_field(self):
        m = model()
        for i, s in enumerate(["neither", "own", "attacked", "both"]):
            m["sets"][s]["bias"] = i + 1
        got = re.findall(r"(md\w+) =\s+WeightSet\s+(\S+)", render(m))
        self.assertEqual(got, [("mdNeither", "1.0"), ("mdOwn", "2.0"), ("mdAttacked", "3.0"), ("mdBoth", "4.0")])

    def test_weights_and_features_keep_their_order(self):
        text = render(trained())
        block = re.search(r"mdNeither =\s+WeightSet\s+\S+\s+\[(.*?)\]", text, re.S).group(1)
        self.assertEqual([w.strip() for w in block.split(",")], [export.hs_double(d) for d in HARD])
        names = text[text.index("releaseFeatures =") :]
        self.assertEqual(re.findall(r'"(\w+)"', names), NAMES)

    def test_only_the_zero_model_is_called_a_placeholder(self):
        self.assertIn("placeholder", render(model()))
        self.assertNotIn("placeholder", render(trained()))
        for s in ["neither", "own", "attacked", "both"]:
            m = model()
            m["sets"][s]["weights"][14] = 1e-9
            self.assertNotIn("placeholder", render(m))
            m = model()
            m["sets"][s]["bias"] = -1e-9
            self.assertNotIn("placeholder", render(m))

    def test_says_it_is_generated_and_how(self):
        self.assertIn("GENERATED", render(trained()))
        self.assertIn("python3 learn/export.py MODEL.json", render(trained()))

    def test_a_kept_model_has_its_own_module(self):
        text = export.render(export.validate(trained()), "G3")
        self.assertIn("module PaperSoccer.Learned.G3\n", text)
        self.assertIn("MODEL.json src/PaperSoccer/Learned/G3.hs\n", text)
        self.assertEqual(export.module_name("a/b/G3.hs"), "G3")
        for bad in ("g3.hs", "G3.txt", "G 3.hs", "G3"):
            with self.assertRaises(export.BadModel):
                export.module_name(bad)


class BadModels(unittest.TestCase):
    def refused(self, reason, m):
        with self.assertRaises(export.BadModel) as e:
            export.validate(m)
        self.assertIn(reason, str(e.exception))

    def edited(self, edit):
        m = copy.deepcopy(trained())
        edit(m)
        return m

    def test_the_top_level(self):
        self.refused("not an object", [])
        self.refused("model format 3", model(format=3))
        self.refused("no field 'layers'", model(format=2))
        self.refused("not an integer", model(format=True))
        self.refused("not an integer", model(format="1"))
        self.refused("hidden layers", model(layers=[]))
        for key in ["format", "features", "sets"]:
            self.refused(repr(key), self.edited(lambda m: m.pop(key)))

    def test_the_features(self):
        self.refused("14 features", model(features=NAMES[:14]))
        self.refused("16 features", model(features=NAMES + ["extra"]))
        self.refused("14 distinct", model(features=NAMES[:14] + ["f0"]))
        self.refused("not a string", model(features=NAMES[:14] + [3]))
        self.refused("not a list", model(features="progress"))

    def test_the_sets(self):
        self.refused("'both'", self.edited(lambda m: m["sets"].pop("both")))
        self.refused("unknown weight sets ['extra']", self.edited(lambda m: m["sets"].update(extra={})))
        self.refused("'bias'", self.edited(lambda m: m["sets"]["own"].pop("bias")))
        self.refused("'own' has 14 weights", self.edited(lambda m: m["sets"]["own"]["weights"].pop()))
        self.refused("'own' has 16 weights", self.edited(lambda m: m["sets"]["own"]["weights"].append(0)))

    def test_the_numbers(self):
        for bad in [float("nan"), float("inf"), float("-inf"), 10**400]:
            self.refused("own.bias is not a finite number", self.edited(lambda m: m["sets"]["own"].update(bias=bad)))
            self.refused("log_loss is not a finite", model(training={"log_loss": bad}))
        for bad in [None, "0", True, [0]]:
            self.refused("own.weights[2] is not a number", self.edited(lambda m: m["sets"]["own"]["weights"].__setitem__(2, bad)))

    def test_the_training_summary(self):
        self.refused("iteration is not an integer", model(training={"iteration": 1.5}))
        self.refused("iteration is not an integer", model(training={"iteration": 2**63}))
        self.refused("seeds is not a string", model(training={"seeds": [1, 2]}))
        self.refused("training is not an object", model(training=None))


class CommandLine(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = tmp.name
        self.out = os.path.join(self.dir, "Out.hs")

    def run_export(self, text, name="m.json"):
        path = os.path.join(self.dir, name)
        with open(path, "w") as f:
            f.write(text)
        return subprocess.run([sys.executable, os.path.join(HERE, "export.py"), path, self.out], capture_output=True, text=True, timeout=60)

    def read_out(self):
        with open(self.out, "rb") as f:
            return f.read()

    def test_the_same_model_gives_the_same_bytes(self):
        m = trained()
        r = self.run_export(json.dumps(m))
        self.assertEqual(r.returncode, 0, r.stderr)
        first = self.read_out()
        # another file name, key order and layout
        shuffled = {k: m[k] for k in reversed(list(m))}
        shuffled["sets"] = {k: m["sets"][k] for k in reversed(list(m["sets"]))}
        self.run_export(json.dumps(shuffled, indent=2), "other.json")
        self.assertEqual(self.read_out(), first)
        self.assertEqual(first.decode("ascii"), export.render(export.validate(m), "Out"))
        self.assertEqual(sorted(os.listdir(self.dir)), ["Out.hs", "m.json", "other.json"])

    def test_a_bad_model_leaves_the_module_alone(self):
        self.run_export(json.dumps(trained()))
        before = self.read_out()
        overflow = json.dumps(model()).replace('"bias": 0', '"bias": 1e400', 1)
        for text, reason in [("{", "not a model file"), ("", "not a model file"), (json.dumps(model(format=3)), "model format 3"), (overflow, "not a finite number")]:
            r = self.run_export(text)
            self.assertEqual(r.returncode, 1)
            self.assertIn(reason, r.stderr)
            self.assertNotIn("Traceback", r.stderr)
            self.assertEqual(self.read_out(), before)
        self.assertEqual(sorted(os.listdir(self.dir)), ["Out.hs", "m.json"])

    def test_a_missing_file_and_bad_arguments(self):
        script = [sys.executable, os.path.join(HERE, "export.py")]
        r = subprocess.run([*script, os.path.join(self.dir, "none.json"), self.out], capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 1)
        self.assertNotIn("Traceback", r.stderr)
        for args in [[], ["--help"], ["a", "b", "c"]]:
            r = subprocess.run([*script, *args], capture_output=True, text=True, timeout=60)
            self.assertEqual(r.returncode, 2)
            self.assertIn("usage", r.stderr)

    def test_the_default_output_is_the_release_module(self):
        self.assertEqual(os.path.relpath(export.DEFAULT_OUT, os.path.dirname(HERE)), os.path.join("src", "PaperSoccer", "Learned", "Release.hs"))



class Mlp(unittest.TestCase):
    """Format 2 (E34 addendum N4): an MLP compiled into a module of its own."""

    FIXTURE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "test", "fixtures", "mlp-2x32.json")

    def test_an_mlp_renders_its_layers(self):
        m = export.read_model(self.FIXTURE)
        self.assertEqual([len(rows) for rows, _ in m["layers"]], [32, 32, 1])
        text = export.render(m, "MlpTest")
        self.assertIn("import Data.Vector.Unboxed qualified as VU", text)
        self.assertIn("Layer (..), Model (..), Net (..)", text)
        self.assertEqual(text.count("Layer\n"), 3)
        self.assertEqual(export.render(m, "MlpTest"), text)  # the same bytes

    def test_a_linear_model_keeps_its_module(self):
        text = export.render(export.validate(model()), "G3")
        self.assertIn("mdNet = Nothing", text)
        self.assertNotIn("VU", text)

    def test_bad_layers_are_refused(self):
        with open(self.FIXTURE) as f:
            good = json.load(f)
        for edit, reason in [
            (lambda m: m["layers"][0]["weights"][0].pop(), "takes 19 inputs"),
            (lambda m: m["layers"][-1]["bias"].append(0), "one bias per output"),
            (lambda m: m.__setitem__("layers", m["layers"][-1:]), "one or two hidden layers"),
            (lambda m: m["layers"][-1]["weights"].append(m["layers"][-1]["weights"][0]), "one bias per output"),
        ]:
            bad = json.loads(json.dumps(good))
            edit(bad)
            with self.assertRaises(export.BadModel) as e:
                export.validate(bad)
            self.assertIn(reason, str(e.exception))


if __name__ == "__main__":
    unittest.main()
