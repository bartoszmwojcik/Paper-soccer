#!/usr/bin/env python3
"""Tests of learn/move_features.py (#206). numpy only, except the fit test,
which needs torch and is skipped without it:

    python3 learn/test_move_features.py
"""

import gzip
import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import numpy as np

import matrix_compare as mc
import move_features as mf

try:
    import torch
except ImportError:
    torch = None


def row(seed, ply, seal=0, result=1, mv=(5, 5, 4, 4, 6, 6, 65, 65), x0=0):
    feats = [x0, -1, 7, 9, 33, 0, 0, 0, 1, 3, 3, 6, 6, 255, 1]
    res = {1: "1", 0: "0", 0.5: "0.5"}[result]
    return [seed, ply, 1 + ply % 2, seal, *feats, res, *mv]


def write(path, rows, head=None):
    with gzip.open(path, "wt") as f:
        f.write(",".join(head or mf.header()) + "\n")
        for r in rows:
            f.write(",".join(map(str, r)) + "\n")


class Rows(unittest.TestCase):
    def test_header_is_bot_tunes(self):
        src = (HERE.parent / "src/PaperSoccer/MoveFeatures.hs").read_text()
        names = re.search(r'moveRowNames = \[(.*?)\]', src).group(1)
        self.assertEqual(mf.MOVE_COLS, re.findall(r'"([a-z0-9_]+)"', names))
        names = re.search(r'moveFeatureNames = \[(.*?)\]', src).group(1)
        self.assertEqual(mf.N_NAMES, re.findall(r'"([a-z0-9_]+)"', names))
        names = re.search(r'moveQFeatureNames = \[(.*?)\]', src).group(1)
        self.assertEqual(mf.NQ_NAMES, re.findall(r'"([a-z0-9_]+)"', names))

    def test_hand_weights_are_the_engines(self):
        src = (HERE.parent / "src/PaperSoccer/MoveFeatures.hs").read_text()
        body = src[src.index("handMovesWeights =") :]
        biases = [float(b) for b in re.findall(r"\(\s*(-?[0-9.]+)\s*,\s*open\)", body)[:4]]
        weights = [float(v) for v in re.search(r"open = \[(.*?)\]", body).group(1).split(",")]
        self.assertEqual([(b, weights) for b in biases], [(b, list(w)) for b, w in mf.HAND])
        body = src[src.index("handMoveQWeights =") :]
        biases = [float(b) for b in re.findall(r"\(\s*(-?[0-9.]+)\s*,\s*open\)", body)[:4]]
        weights = [float(v) for v in re.search(r"open = \[(.*?)\]", body).group(1).split(",")]
        self.assertEqual([(b, weights) for b in biases], [(b, list(w)) for b, w in mf.HAND_Q])

    def test_q_features(self):
        # k5 own, k5 att, m own, m att, dp own, dp att, free_points, free_field
        mv = np.array([[5, 4, 4, 30, 6, 40, 50, 60], [0, 3, 0, 2, 0, 4, 10, 20], [2, 1, 3, 1, 4, 2, 0, 0]])
        np.testing.assert_allclose(mf.q_features(mv)[0], [5, 4, 4, 20, 4 / 60, 30 / 60])  # q from the uncapped m
        np.testing.assert_allclose(mf.q_features(mv)[1], [0, 3, 0, 2, 0, 2 / 20])  # own goal sealed: q 0
        np.testing.assert_allclose(mf.q_features(mv)[2], [2, 1, 3, 1, 0, 0])  # n = 0: q 0
        np.testing.assert_allclose(mf.q_features(mv, mf.COL_FREE_POINTS)[0], [5, 4, 4, 20, 4 / 50, 30 / 50])

    def test_n_features(self):
        mv = np.array([[5, 4, 4, 30, 6, 40, 65], [0, 3, 0, 2, 0, 4, 10], [2, 1, 0, 0, 3, 1, 9]])
        x = mf.n_features(mv)
        np.testing.assert_allclose(x[0], [5, 4, 4, 20, 4 / 6, 30 / 40])
        np.testing.assert_allclose(x[1], [0, 3, 0, 2, 0, 0.5])  # own goal sealed: zeros
        np.testing.assert_allclose(x[2], [2, 1, 0, 0, 0, 0])

    def test_cache_and_sets(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "a.csv.gz"
            write(p, [row(1, 0), row(1, 1, result=0), row(2, 0, mv=(1, 2, 3, 4, 5, 8, 7, 9)), row(3, 0)])
            info = mf.save_cache(str(Path(tmp) / "c.npz"), [str(p)])
            d = mf.load_cache(str(Path(tmp) / "c.npz"))
        self.assertEqual(info["rows"], 4)
        self.assertEqual(mf.features(d, "A").shape, (4, 15))
        self.assertEqual(mf.features(d, "N").shape, (4, 6))
        self.assertEqual(mf.features(d, "AN").shape, (4, 21))
        np.testing.assert_allclose(mf.features(d, "NB")[0], [5, 5, 4, 4, 4 / 6, 4 / 6, 0, -1])
        np.testing.assert_allclose(mf.features(d, "NQ")[0], [5, 5, 4, 4, 4 / 65, 4 / 65, 0, -1])
        self.assertEqual(mf.features(d, "NQR").shape, (4, 8))
        self.assertEqual(mf.features(d, "AQ").shape, (4, 21))
        np.testing.assert_allclose(mf.features(d, "AQ")[0, 15:], [5, 5, 4, 4, 4 / 65, 4 / 65])
        np.testing.assert_allclose(mf.features(d, "N")[2], [1, 2, 3, 4, 3 / 5, 4 / 8])
        np.testing.assert_allclose(d["y"], [1, 0, 1, 1])

    def test_cache_keeps_exactly_the_given_seeds(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "a.csv.gz"
            # seeds 1 and 2 are identical on these columns; keep both anyway
            write(p, [row(2, 0), row(1, 0), row(3, 0)])
            info = mf.save_cache(str(Path(tmp) / "c.npz"), [str(p)], np.array([1, 2]))
            d = mf.load_cache(str(Path(tmp) / "c.npz"))
            self.assertEqual(d["seed"].tolist(), [1, 2])
            self.assertEqual(info["duplicates_dropped"], 1)
            with self.assertRaises(ValueError):
                mf.save_cache(str(Path(tmp) / "c.npz"), [str(p)], np.array([1, 9]))

    def test_read_rows_refuses_a_matrix_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "a.csv.gz"
            write(p, [], head=mc.header())
            with self.assertRaises(ValueError):
                mf.read_rows([str(p)])

    def test_fidelity(self):
        with tempfile.TemporaryDirectory() as tmp:
            rep, saved = Path(tmp) / "r.csv.gz", Path(tmp) / "s.csv.gz"
            rows = [row(1, 0), row(1, 1, result=0)]
            write(rep, rows)
            write(saved, [r[: mf.LEADING] for r in rows], head=["seed", "ply", "side", "seal", *mf.FEATURES, "result"])
            self.assertEqual(mf.fidelity(str(rep), [str(saved)])["mismatches"], 0)
            write(saved, [r[: mf.LEADING] for r in rows[:1]], head=["seed", "ply", "side", "seal", *mf.FEATURES, "result"])
            self.assertEqual(mf.fidelity(str(rep), [str(saved)])["mismatches"], 1)

    def test_weights_file_round_trip_shape(self):
        ws = [(0.5, np.arange(6.0)), (1.0, np.zeros(6)), (-1.0, np.ones(6)), (0.0, np.zeros(6))]
        text = mf.render_weights(ws)
        lines = [l.split() for l in text.splitlines() if not l.startswith("#")]
        self.assertEqual([l[0] for l in lines], mf.SEALS)
        self.assertTrue(all(len(l) == 8 for l in lines))
        self.assertEqual(float(lines[0][4]), 2.0)  # STATE bias w1 w2 w3: w3 = 2
        text = mf.render_weights([(b, np.arange(8.0)) for b, _ in ws], "NQ")
        self.assertIn("search-moveq", text.splitlines()[0])
        self.assertTrue(all(len(l.split()) == 10 for l in text.splitlines()[1:]))
        with self.assertRaises(ValueError):
            mf.render_weights(ws, "NQ")


class Report(unittest.TestCase):
    def data(self, n_games=400, rows_per=6):
        rng = np.random.default_rng(3)
        seeds = np.repeat(np.arange(n_games) + 1000, rows_per)
        y = rng.integers(0, 2, len(seeds)).astype(np.float64)
        return {"seed": seeds, "y": y, "part": mc.split(seeds)}, y

    def test_decision_rule(self):
        d, y = self.data()
        good = np.where(y == 1, 1.0, -1.0)
        preds = {
            "linear-A": {"z": 0.2 * good, "epoch": -1},
            "A64": {"z": 1.0 * good, "epoch": 3},
            "A128": {"z": 0.9 * good, "epoch": 3},
            "N64": {"z": 1.0 * good, "epoch": 3},
            "linear-N": {"z": 0.2 * good, "epoch": -1},
            "AN64": {"z": 1.5 * good, "epoch": 3},
        }
        out = mf.report(d, preds, 200)
        self.assertTrue(out["calibration"]["passes"])
        self.assertEqual(out["chosen"]["A"], "A64")
        self.assertTrue(out["primary"]["N64-A64"]["holds"])
        self.assertTrue(out["primary"]["linear-N-linear-A"]["holds"])
        self.assertTrue(out["primary"]["AN64-A64"]["adds"])
        self.assertTrue(out["promising"])
        self.assertNotIn("followup", out)
        preds["NB64"] = {"z": 1.0 * good, "epoch": 3}
        preds["linear-NB"] = {"z": 0.2 * good, "epoch": -1}
        out = mf.report(d, preds, 200)
        self.assertEqual(out["chosen"]["N"], "N64")
        self.assertTrue(out["followup"]["NB64-A64"]["holds"])
        self.assertIn("NB64-N64", out["followup"])
        self.assertTrue(out["followup"]["linear-NB-linear-A"]["holds"])

    def test_q_decision_rule(self):
        d, y = self.data()
        good = np.where(y == 1, 1.0, -1.0)
        preds = {
            "linear-A": {"z": 0.2 * good, "epoch": -1},
            "A64": {"z": 1.0 * good, "epoch": 3},
            "N64": {"z": 0.9 * good, "epoch": 3},
            "NB64": {"z": 0.9 * good, "epoch": 3},
            "linear-NB": {"z": 0.2 * good, "epoch": -1},
            "NQ64": {"z": 1.0 * good, "epoch": 3},
            "NQ128": {"z": 0.5 * good, "epoch": 3},
            "linear-NQ": {"z": 0.2 * good, "epoch": -1},
            "NQR64": {"z": 0.0 * good, "epoch": 3},
            "AQ64": {"z": 1.0 * good, "epoch": 3},
        }
        out = mf.report(d, preds, 200)
        q = out["q"]
        self.assertEqual(q["chosen"]["NQ"], "NQ64")
        self.assertEqual(q["chosen"]["N"], "N64")  # an exact prefix: not NQ64 nor NB64
        self.assertTrue(q["verdicts"]["NQ64-A64"]["holds"])
        self.assertTrue(q["verdicts"]["linear-NQ-linear-A"]["holds"])
        self.assertFalse(q["verdicts"]["NQR64-A64"]["holds"])
        self.assertFalse(q["verdicts"]["AQ64-A64"]["adds"])  # level with A: adds nothing
        self.assertIn("NQ64-NB64", q["reported"])
        self.assertIn("linear-NQ-linear-NB", q["reported"])
        self.assertTrue(q["nq_holds"])
        self.assertFalse(q["aq_adds"])
        self.assertTrue(q["matches"])
        # a worse NQ and an AQ that adds
        preds["NQ64"] = preds["NQ128"] = {"z": 0.0 * good, "epoch": 3}
        preds["linear-NQ"] = {"z": 0.0 * good, "epoch": -1}
        preds["AQ64"] = {"z": 2.0 * good, "epoch": 3}
        q = mf.report(d, preds, 200)["q"]
        self.assertFalse(q["nq_holds"])
        self.assertTrue(q["aq_adds"])
        self.assertTrue(q["matches"])

    def test_worse_n_does_not_hold(self):
        d, y = self.data()
        good = np.where(y == 1, 1.0, -1.0)
        preds = {
            "linear-A": {"z": 0.5 * good, "epoch": -1},
            "A64": {"z": 1.0 * good, "epoch": 3},
            "N64": {"z": 0.0 * good, "epoch": 3},
            "AN64": {"z": 1.0 * good, "epoch": 3},
        }
        out = mf.report(d, preds, 200)
        self.assertFalse(out["primary"]["N64-A64"]["holds"])
        self.assertFalse(out["primary"]["AN64-A64"]["adds"])
        self.assertFalse(out["promising"])


@unittest.skipIf(torch is None, "needs torch")
class Fit(unittest.TestCase):
    def test_fit_set_learns_and_keeps_mc_intact(self):
        rng = np.random.default_rng(5)
        n = 3000
        seeds = np.repeat(np.arange(n // 6) + 7, 6)
        mv = np.column_stack([rng.integers(0, 6, n), rng.integers(0, 6, n), rng.integers(0, 9, n), rng.integers(0, 9, n), rng.integers(1, 12, n), rng.integers(1, 12, n), rng.integers(0, 60, n), rng.integers(0, 66, n)])
        y = (mv[:, 1] - mv[:, 0] + rng.normal(0, 1, n) > 0).astype(np.float64)
        d = {"seed": seeds, "seal": np.zeros(n, np.int8), "x": rng.integers(0, 5, (n, 15)).astype(np.int16), "y": y, "mv": mv, "part": mc.split(seeds)}
        res = mf.fit_set(d, "N", 8, epochs=3, say=lambda s: None)
        self.assertLess(res["curve"].min(), res["curve"][0])
        self.assertEqual(mc.NF, 15)
        self.assertEqual(len(mc.MIRROR), mc.POINTS)


if __name__ == "__main__":
    unittest.main()
