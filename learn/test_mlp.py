#!/usr/bin/env python3
"""Tests of learn/mlp.py (E34 addendum N4-N6, V1, V2). numpy only.

    python3 learn/test_mlp.py
"""

from __future__ import annotations

import copy
import csv
import json
import os
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mlp  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIXTURES = [("mlp-1x64.json", "mlp-1x64-logits.csv"), ("mlp-2x32.json", "mlp-2x32-logits.csv")]


def load(name: str) -> dict:
    with open(os.path.join(ROOT, "test", "fixtures", name)) as f:
        return json.load(f)


class Mlp(unittest.TestCase):
    def test_fixture_logits_match_a_plain_loop(self):
        """The committed logits (which cabal test checks Haskell against) are
        the forward pass written out by hand."""
        for mf, cf in FIXTURES:
            m = load(mf)
            with open(os.path.join(ROOT, "test", "fixtures", cf)) as f:
                rows = list(csv.reader(f))[1:]
            self.assertEqual(len(rows), 200)
            for r in rows[:40]:
                s, x, z = int(r[0]), [int(v) for v in r[1:16]], float(r[16])
                ws = m["sets"][mlp.STATES[s]]
                h = x + [1.0 if i == s else 0.0 for i in range(4)]
                for k, layer in enumerate(m["layers"]):
                    h = [b + sum(w * v for w, v in zip(row, h)) for row, b in zip(layer["weights"], layer["bias"])]
                    if k < len(m["layers"]) - 1:
                        h = [max(0.0, v) for v in h]
                want = ws["bias"] + sum(w * v for w, v in zip(ws["weights"], x)) + h[0]
                self.assertAlmostEqual(z, want, delta=1e-9 * max(1, abs(want)))

    def test_start_models_play_as_their_linear_part(self):
        seal, x = mlp.sample_rows(100, 3)
        zero = mlp.start("zero", 64, 1, 0, 0.0)
        self.assertTrue(np.all(mlp.logits(zero, seal, x) == 0))  # V1, S4
        g3 = mlp.start("g3", 64, 1, 0, 0.0)
        with open(mlp.G3_FILE) as f:
            self.assertEqual(g3["sets"], json.load(f)["sets"])  # V2
        self.assertEqual(mlp.start("g3", 64, 1, 0, 0.0), g3)  # reproducible

    def test_bad_shapes_are_refused(self):
        m = load("mlp-1x64.json")
        for edit, needle in [
            (lambda m: m["layers"][0]["weights"].__setitem__(0, [0.0] * 18), "rows differ"),
            (lambda m: m["layers"][-1]["bias"].append(0.0), "biases"),
            (lambda m: m.__setitem__("layers", m["layers"][-1:]), "hidden"),
            (lambda m: m.__setitem__("format", 1), "format"),
            (lambda m: m["features"].reverse(), "features"),
        ]:
            bad = copy.deepcopy(m)
            edit(bad)
            with self.assertRaisesRegex(mlp.BadModel, needle):
                mlp.check(bad)

    def test_leaf_rounds_and_clamps(self):
        self.assertEqual(mlp.leaf(0.0015), 2)
        self.assertEqual(mlp.leaf(-0.0015), -2)
        self.assertEqual(mlp.leaf(1e9), 100000)
        self.assertEqual(mlp.leaf(-1e9), -100000)

    def test_cli_start_writes_a_valid_file(self):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "s.json")
            self.assertEqual(mlp.main(["start", "zero", out, "--hidden", "32", "--layers", "2"]), 0)
            with open(out) as f:
                self.assertEqual(len(mlp.check(json.load(f))), 3)


if __name__ == "__main__":
    unittest.main()
