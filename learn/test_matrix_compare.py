#!/usr/bin/env python3
"""Tests of learn/matrix_compare.py (#204). numpy only, except the fit tests,
which need torch and are skipped without it (Q3: not part of CI):

    python3 learn/test_matrix_compare.py
"""

import gzip
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import numpy as np

import matrix_compare as mc
import train

try:
    import torch
except ImportError:
    torch = None

EMPTY = [1, 3, 3, 6, 8, 6, 3, 3, 1] + [3, 8, 8, 8, 8, 8, 8, 8, 3] * 9 + [1, 3, 3, 6, 8, 6, 3, 3, 1]


def row(seed, ply, side=1, seal=0, k=(3, 3), result=1, ball=49, matrix=None, x0=0):
    feats = [x0, -1, 7, 9, 33, 0, 0, 0, 1, k[0], k[1], 9, 3, 255, 1]
    res = {1: "1", 0: "0", 0.5: "0.5"}[result]
    return [seed, ply, side, seal, *feats, res, ball, *(matrix or EMPTY)]


def write(path, rows, head=None):
    with gzip.open(path, "wt") as f:
        f.write(",".join(head or mc.header()) + "\n")
        for r in rows:
            f.write(",".join(map(str, r)) + "\n")


def game(seed, n, result=1, x0=0):
    return [row(seed, 4 + i, side=1 + i % 2, result=result if i % 2 == 0 else 1 - result, ball=10 + i, x0=x0 + i) for i in range(n)]


class Rows(unittest.TestCase):
    def test_header_is_bot_tunes(self):
        h = mc.header()
        self.assertEqual(len(h), 120)
        self.assertEqual(h[:4], ["seed", "ply", "side", "seal"])
        self.assertEqual(h[19:22], ["result", "ball", "m0"])

    def test_read_rows_doubles_the_result(self):
        with tempfile.TemporaryDirectory() as d:
            p = f"{d}/a.csv.gz"
            write(p, [row(1, 4, result=0.5), row(1, 5, result=1)])
            a = mc.read_rows([p])
        self.assertEqual(a.shape, (2, 120))
        self.assertEqual(list(a[:, 19]), [1, 2])

    def test_read_rows_refuses_a_selfplay_file(self):
        with tempfile.TemporaryDirectory() as d:
            p = f"{d}/a.csv.gz"
            write(p, [row(1, 4)[:20]], head=mc.header()[:20])
            with self.assertRaises(ValueError):
                mc.read_rows([p])

    def test_dedupe_keeps_the_lowest_seed_of_identical_games(self):
        with tempfile.TemporaryDirectory() as d:
            p = f"{d}/a.csv.gz"
            write(p, game(7, 3) + game(5, 3) + game(6, 3, x0=1))
            rows, dropped = mc.dedupe(mc.read_rows([p]))
        self.assertEqual(dropped, 1)
        self.assertEqual(sorted(set(rows[:, 0].tolist())), [5, 6])

    def test_split_test_is_the_loops_held_out_tenth(self):
        seeds = np.arange(1060000, 1085000)
        part = mc.split(seeds)
        self.assertTrue(np.array_equal(part == 2, train.held_out(seeds)))
        self.assertGreater((part == 1).mean(), 0.08)
        self.assertLess((part == 1).mean(), 0.12)
        self.assertFalse(((part == 1) & (part == 2)).any())

    def test_cache_round_trip(self):
        with tempfile.TemporaryDirectory() as d:
            p = f"{d}/a.csv.gz"
            write(p, game(1, 4) + game(2, 4, result=0.5, x0=3))
            info = mc.save_cache(f"{d}/c.npz", [p])
            c = mc.load_cache(f"{d}/c.npz")
        self.assertEqual(info, {"games": 2, "duplicates_dropped": 0, "rows": 8})
        self.assertEqual(c["m"].shape, (8, 99))
        self.assertEqual(list(c["y"][:2]), [1.0, 0.0])
        self.assertEqual(list(c["y"][4:6]), [0.5, 0.5])
        self.assertEqual(c["ball"][1], 11)


class Mirror(unittest.TestCase):
    def test_mirror_twice_is_the_identity_and_keeps_the_empty_board(self):
        m = np.array([EMPTY, list(range(99))], dtype=np.uint8) % 9
        ball = np.array([0, 50])
        m1, b1 = mc.mirror(m, ball)
        m2, b2 = mc.mirror(m1, b1)
        self.assertTrue(np.array_equal(m2, m))
        self.assertTrue(np.array_equal(b2, ball))
        self.assertEqual(m1[0].tolist(), EMPTY)
        self.assertEqual(b1.tolist(), [8, 48])  # (0,0) -> (8,0); (5,5) -> (3,5)

    def test_matrix_inputs(self):
        m = np.array([EMPTY], dtype=np.uint8)
        x = mc.net_inputs("C", m, np.array([49]), np.array([[3, 3, 9, 3]]))
        self.assertEqual(x.shape, (1, 3 * 99 + 4))
        self.assertEqual(x[0, :99].tolist(), EMPTY)
        self.assertEqual(int(x[0, 99:198].sum()), 34)  # the 36 border points but the two goal-line middles bounce
        self.assertEqual(x[0, 198 + 49], 1)
        self.assertEqual(x[0, 198:297].sum(), 1)
        self.assertEqual(mc.lin_cols("B"), [9, 10])
        self.assertEqual(mc.lin_cols("C"), [9, 10, 11, 12])


class Bootstrap(unittest.TestCase):
    def test_equal_losses_give_a_zero_interval(self):
        seeds = np.repeat(np.arange(50), 4)
        a = np.random.default_rng(0).random(200)
        r = mc.paired(seeds, a, a, boot=200)
        self.assertEqual((r["diff"], r["low"], r["high"], r["games"]), (0.0, 0.0, 0.0, 50))

    def test_resamples_games_not_rows(self):
        # one game carries the whole difference: resampling games gives an
        # interval that reaches 0, resampling rows would not
        seeds = np.repeat(np.arange(20), 10)
        a = np.zeros(200)
        b = np.where(seeds == 3, 1.0, 0.0)
        r = mc.paired(seeds, a, b, boot=500)
        self.assertAlmostEqual(r["diff"], 0.05)
        self.assertEqual(r["low"], 0.0)
        self.assertGreater(r["high"], 0.09)

    def test_report_decision_rule(self):
        rng = np.random.default_rng(1)
        seeds = np.repeat(np.arange(1060000, 1062000), 5)
        y = (rng.random(len(seeds)) < 0.5).astype(np.float64)
        d = {"seed": seeds, "y": y, "part": mc.split(seeds)}
        good = np.where(y == 1, 0.4, -0.4)
        preds = {
            "linear": {"z": np.zeros(len(y)), "epoch": -1},
            "A64": {"z": good, "epoch": 3},
            "A128": {"z": good * 0.9, "epoch": 3},
            "B64": {"z": good, "epoch": 3},  # as good as A: holds
            "B128": {"z": good * 0.5, "epoch": 3},
            "C64": {"z": np.zeros(len(y)), "epoch": 3},  # no better than linear: fails
            "C128": {"z": np.zeros(len(y)), "epoch": 3},
        }
        r = mc.report(d, preds, boot=200)
        self.assertTrue(r["calibration"]["passes"])
        self.assertGreater(r["calibration"]["margin"], 0)
        self.assertEqual(r["chosen"]["A"], "A64")
        self.assertTrue(r["primary"]["B64-A64"]["holds"])
        self.assertFalse(r["primary"][f"{r['chosen']['C']}-A64"]["holds"])
        self.assertEqual(set(r["per_size"]), {"B64-A64", "B128-A128", "C64-A64", "C128-A128"})

    def test_failed_calibration_leaves_the_verdict_open(self):
        seeds = np.repeat(np.arange(1060000, 1061000), 5)
        y = np.full(len(seeds), 0.5)
        d = {"seed": seeds, "y": y, "part": mc.split(seeds)}
        z = np.zeros(len(y))
        preds = {k: {"z": z, "epoch": 1} for k in ["linear", "A64", "B64"]}
        r = mc.report(d, preds, boot=100)
        self.assertFalse(r["calibration"]["passes"])
        self.assertIsNone(r["primary"]["B64-A64"]["holds"])


class Fidelity(unittest.TestCase):
    def test_identical_and_mismatching_rows(self):
        with tempfile.TemporaryDirectory() as d:
            rows = game(1, 3) + game(2, 2)
            write(f"{d}/rep.csv.gz", rows)
            Path(f"{d}/saved").mkdir()
            sp = mc.header()[:20]
            write(f"{d}/saved/000.csv.gz", [r[:20] for r in rows[:3]], head=sp)
            write(f"{d}/saved/001.csv.gz", [r[:20] for r in rows[3:]], head=sp)
            saved = sorted(str(p) for p in Path(f"{d}/saved").glob("*.csv.gz"))
            r = mc.fidelity(f"{d}/rep.csv.gz", saved)
            self.assertEqual((r["rows"], r["identical"], r["mismatches"]), (5, 5, 0))
            bad = [list(x) for x in rows]
            bad[4][5] = 99
            write(f"{d}/saved/001.csv.gz", [r[:20] for r in bad[3:]], head=sp)
            r = mc.fidelity(f"{d}/rep.csv.gz", saved)
            self.assertEqual(r["mismatches"], 1)
            # a missing row is a mismatch too
            write(f"{d}/saved/001.csv.gz", [r[:20] for r in rows[3:4]], head=sp)
            self.assertEqual(mc.fidelity(f"{d}/rep.csv.gz", saved)["mismatches"], 1)


@unittest.skipIf(torch is None, "needs torch")
class Fit(unittest.TestCase):
    def data(self):
        rng = np.random.default_rng(2)
        n_games, per = 300, 6
        seeds = np.repeat(np.arange(1060000, 1060000 + n_games), per)
        n = len(seeds)
        m = rng.integers(0, 9, (n, 99)).astype(np.uint8)
        ball = rng.integers(0, 99, n)
        x = rng.integers(0, 4, (n, 15)).astype(np.int16)
        # the result follows the matrix value at the ball's mirror-symmetric
        # neighbourhood and k_attacked
        z = 0.6 * (x[:, 10] - 1.5) + 0.3 * (m[np.arange(n), ball].astype(float) - 4)
        y = (rng.random(n) < 1 / (1 + np.exp(-z))).astype(np.float64)
        return {"seed": seeds, "seal": rng.integers(0, 4, n).astype(np.int8), "x": x, "y": y, "ball": ball.astype(np.int16), "m": m, "part": mc.split(seeds)}

    def test_fits_are_deterministic_and_learn(self):
        d = self.data()
        for model in "ABC":
            a = mc.fit_net(d, model, 8, epochs=3, say=lambda s: None)
            b = mc.fit_net(d, model, 8, epochs=3, say=lambda s: None)
            self.assertTrue(np.array_equal(a["z"], b["z"]), model)
            self.assertLess(min(a["curve"][1:]), a["curve"][0], model)
            self.assertEqual(len(a["curve"]), 4)

    def test_mirroring_makes_a_prediction_mirror_symmetric(self):
        d = self.data()
        r = mc.fit_net(d, "B", 8, epochs=2, say=lambda s: None)
        mm, mb = mc.mirror(d["m"], d["ball"])
        d2 = dict(d, m=mm, ball=mb.astype(np.int16))
        r2 = mc.fit_net(d2, "B", 8, epochs=2, say=lambda s: None)
        # the mirrored data set trains on the same examples, in another
        # order: the symmetric predictions agree closely, not exactly
        self.assertLess(np.abs(r["z"] - r2["z"]).mean(), 0.05)

    def test_linear_fit(self):
        d = self.data()
        z = mc.fit_linear(d)
        self.assertEqual(z.shape, d["y"].shape)
        test = d["part"] == 2
        self.assertLess(mc.row_loss(z[test], d["y"][test]).mean(), np.log(2))


if __name__ == "__main__":
    unittest.main()
