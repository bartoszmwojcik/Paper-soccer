#!/usr/bin/env python3
"""Tests of learn/a_more.py (E44, #233, #234). numpy only, except the fit
tests, which need torch and are skipped without it (Q3: not part of CI):

    python3 learn/test_a_more.py
"""

import gzip
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import numpy as np

import a_more as am
import matrix_compare as mc
import mlp

try:
    import torch
except ImportError:
    torch = None


def game(seed, n, result=1, x0=0, seal=0):
    """Saved rows of one game: alternating sides and results."""
    out = []
    for i in range(n):
        feats = [x0 + i, -1, 7, 9, 33, 0, 0, 0, 1, 3, 3, 9, 3, 255, 1]
        res = result if i % 2 == 0 else 1 - result
        out.append([seed, 4 + i, 1 + i % 2, seal, *feats, res])
    return out


def write(path, rows):
    with gzip.open(path, "wt") as f:
        f.write(",".join(am.SAVED) + "\n")
        for r in rows:
            f.write(",".join(str(v) if not isinstance(v, float) else ("0.5" if v == 0.5 else str(int(v))) for v in r) + "\n")


def base_of(rows, part):
    """A cache of #204 over the given saved rows (seed order), parts per row."""
    a = np.array(rows, dtype=np.float64)
    return {
        "seed": a[:, 0].astype(np.int64),
        "seal": a[:, 3].astype(np.int8),
        "x": a[:, 4 : 4 + am.NF].astype(np.int16),
        "y2": np.rint(a[:, 4 + am.NF] * 2).astype(np.int8),
        "part": np.array(part, dtype=np.int8),
    }


class Cache(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        for it in (3, 6, 7, 8, 9):
            os.makedirs(f"{d}/it{it:02d}")
        s6, s7, s8 = 1_060_000, 1_070_000, 1_080_000
        self.g6 = game(s6, 4, x0=10)
        self.g6b = game(s6 + 1, 3, x0=20)  # in the data, not in BASE: dropped
        self.g7 = game(s7, 5, x0=30)
        self.g8 = game(s8, 2, x0=40)
        write(f"{d}/it06/000.csv.gz", self.g6 + self.g6b)
        write(f"{d}/it07/000.csv.gz", self.g7)
        write(f"{d}/it08/000.csv.gz", self.g8)
        # it03: one new game, one copy of a BASE game; it09: a copy of it03's new game
        self.g3 = game(1_030_005, 3, x0=50)
        copy_of_base = [[1_030_009, *r[1:]] for r in self.g7]
        write(f"{d}/it03/000.csv.gz", self.g3 + copy_of_base)
        write(f"{d}/it09/000.csv.gz", [[1_090_001, *r[1:]] for r in self.g3] + game(1_090_002, 2, x0=60))
        rows = self.g6 + self.g7 + self.g8
        self.part = [0] * 4 + [1] * 5 + [2] * 2
        self.base = base_of(rows, self.part)
        self.dir = d

    def tearDown(self):
        self.tmp.cleanup()

    def test_base_games_and_split_are_kept_and_copies_dropped(self):
        c, info = am.build_cache(self.base, am.iteration_files(self.dir), say=lambda s: None)
        seeds = np.unique(c["seed"]).tolist()
        self.assertEqual(seeds, [1_030_005, 1_060_000, 1_070_000, 1_080_000, 1_090_002])
        self.assertEqual(info["other_duplicates_dropped"], 2)  # the BASE copy and it09's copy
        b = np.isin(c["seed"], self.base["seed"])
        self.assertEqual(c["part"][b].tolist(), self.part)
        self.assertTrue((c["part"][~b] == 0).all())
        self.assertEqual(c["src"][c["seed"] == 1_070_000].tolist(), [7] * 5)
        self.assertEqual(c["src"][c["seed"] == 1_090_002].tolist(), [9] * 2)
        self.assertEqual(c["k"][c["seed"] == 1_070_000].tolist(), [0, 1, 2, 3, 4])
        self.assertEqual(c["y"][c["seed"] == 1_060_000].tolist(), [1, 0, 1, 0])

    def test_a_saved_row_unlike_base_stops_the_cache(self):
        bad = dict(self.base)
        bad["x"] = self.base["x"].copy()
        bad["x"][3, 2] += 1
        with self.assertRaises(ValueError):
            am.build_cache(bad, am.iteration_files(self.dir), say=lambda s: None)

    def test_a_base_game_missing_from_the_data_stops_the_cache(self):
        files = am.iteration_files(self.dir)
        del files[8]
        with self.assertRaises(ValueError):
            am.build_cache(self.base, files, say=lambda s: None)

    def test_train_mask_by_iterations(self):
        c, _ = am.build_cache(self.base, am.iteration_files(self.dir), say=lambda s: None)
        base = am.train_mask(c, [6, 7, 8], False)
        self.assertEqual(sorted(set(c["seed"][base].tolist())), [1_060_000])
        more = am.train_mask(c, am.parse_iterations("3-9"), False)
        self.assertEqual(sorted(set(c["seed"][more].tolist())), [1_030_005, 1_060_000, 1_090_002])
        with self.assertRaises(ValueError):
            am.parse_iterations("9-3")


BOT_HEAD = ["a", "b", "seed", "ply", "side", "mover", "seal", *mlp.FEATURES, "score", "p", "forced", "result"]


def bot_line(a, b, seed, ply, p, result):
    feats = [ply, 0, 5, 1, 2, 0, 0, 0, 0, 3, 3, 6, 6, 200, 0]
    return [a, b, seed, ply, 1 + ply % 2, a, 0, *feats, 0, p, 0, result]


class Bots(unittest.TestCase):
    def test_the_label_is_the_search_score_never_the_result(self):
        with tempfile.TemporaryDirectory() as d:
            path = f"{d}/bots.csv"
            lines = [bot_line("ab-guard:4", "strong", 1003, k, 0.25, 1) for k in range(3)]
            lines += [bot_line("strong", "ab-guard:4", 1010, k, 0.75, 0) for k in range(2)]
            with open(path, "w") as f:
                f.write(",".join(BOT_HEAD) + "\n" + "".join(",".join(map(str, r)) + "\n" for r in lines))
            rows, keys = am.read_bots([path])
        self.assertEqual(keys, ["ab-guard:4,strong,1003", "strong,ab-guard:4,1010"])
        self.assertEqual(rows[:, -1].tolist(), [0.25] * 3 + [0.75] * 2)
        self.assertEqual(rows[:, 0].tolist(), [am.BOT_ID] * 3 + [am.BOT_ID + 1] * 2)

    def test_bot_rows_join_the_cache_with_a_held_out_tenth(self):
        t = Cache("test_train_mask_by_iterations")
        t.setUp()
        try:
            path = f"{t.dir}/bots.csv"
            lines = [bot_line("x", "y", 1003, k, 0.4, 1) for k in range(3)] + [bot_line("x", "y", 1010, k, 0.6, 0) for k in range(2)]
            with open(path, "w") as f:
                f.write(",".join(BOT_HEAD) + "\n" + "".join(",".join(map(str, r)) + "\n" for r in lines))
            c, info = am.build_cache(t.base, am.iteration_files(t.dir), [path], say=lambda s: None)
        finally:
            t.tearDown()
        bots = c["src"] == am.BOTS
        self.assertEqual(int(bots.sum()), 5)
        self.assertEqual(c["part"][bots].tolist(), [0, 0, 0, 3, 3])  # seed 1010 ends in 0
        self.assertEqual(info["bots"]["held_out_rows"], 2)
        np.testing.assert_allclose(c["y"][bots], [0.4] * 3 + [0.6] * 2, atol=1e-7)
        self.assertFalse(am.train_mask(c, [6, 7, 8], False)[bots].any())
        self.assertEqual(am.train_mask(c, [6, 7, 8], True)[bots].tolist(), [True] * 3 + [False] * 2)

    def test_a_file_of_another_format_is_refused(self):
        with tempfile.TemporaryDirectory() as d:
            path = f"{d}/bots.csv"
            with open(path, "w") as f:
                f.write("a,b,seed\n")
            with self.assertRaises(ValueError):
                am.read_bots([path])


class Export(unittest.TestCase):
    def test_folded_model_gives_the_fitted_logits(self):
        rng = np.random.default_rng(3)
        h = 8
        p = {
            "bias": rng.normal(size=4), "v": rng.normal(size=(4, am.NF)),
            "l1.weight": rng.normal(size=(h, am.NF + 4)), "l1.bias": rng.normal(size=h),
            "l2.weight": rng.normal(size=(1, h)), "l2.bias": rng.normal(size=1),
            "mu_s": rng.normal(size=(4, am.NF)), "sd_s": rng.uniform(0.5, 2, (4, am.NF)),
            "mu": rng.normal(size=am.NF), "sd": rng.uniform(0.5, 2, am.NF),
        }  # fmt: skip
        seal, x = mlp.sample_rows(50, 2)
        a = (x - p["mu_s"][seal]) / p["sd_s"][seal]
        lin = p["bias"][seal] + (a * p["v"][seal]).sum(1)
        hid = np.maximum(np.column_stack([(x - p["mu"]) / p["sd"], np.eye(4)[seal]]) @ p["l1.weight"].T + p["l1.bias"], 0)
        want = lin + (hid @ p["l2.weight"].T)[:, 0] + p["l2.bias"][0]
        model = am.export_model(p, "test")
        mlp.check(model)
        np.testing.assert_allclose(mlp.logits(model, seal, x), want, rtol=1e-7, atol=1e-6)


class Extend(unittest.TestCase):
    def test_a_fit_without_bot_rows_is_carried_to_them(self):
        seal, x = mlp.sample_rows(10, 4)
        d = {"seed": np.arange(10), "src": np.array([6] * 7 + [am.BOTS] * 3, np.int16), "seal": seal, "x": x}
        model = mlp.start("zero", 4, 1, 0, 0.5)
        z = np.arange(7, dtype=np.float64)
        got = am.extend(d, z, model)
        np.testing.assert_array_equal(got[:7], z)
        np.testing.assert_allclose(got[7:], mlp.logits(model, seal[7:], x[7:]))
        with self.assertRaises(ValueError):
            am.extend(d, np.zeros(6), model)  # a self-play row would get the model's logit


def preds_for(d, rng, shift=0.0, noise=0.3):
    """Logits near the truth (the labels), worse with more noise."""
    z = np.where(d["y"] > 0.5, 0.4, -0.4) + rng.normal(0, noise, len(d["y"])) + shift
    return z


class Report(unittest.TestCase):
    def setUp(self):
        rng = np.random.default_rng(1)
        n_games, per = 400, 30
        seeds = np.repeat(np.arange(n_games) + 1_060_000, per)
        k = np.tile(np.arange(per), n_games)
        y = (rng.random(len(seeds)) < 0.5).astype(np.float64)
        part = np.repeat(rng.choice([0, 1, 2], n_games, p=[0.6, 0.2, 0.2]), per).astype(np.int8)
        self.d = {"seed": seeds, "k": k.astype(np.int16), "y": y, "part": part, "src": np.full(len(y), 6, np.int16)}
        self.rng = rng

    def test_a_clearly_better_more_is_better_and_chosen_by_validation(self):
        d, rng = self.d, self.rng
        preds = {
            "base/64": {"z": preds_for(d, rng, noise=1.0), "epoch": 30},
            "more3-22/64": {"z": preds_for(d, rng, noise=0.2), "epoch": 30},
            "more6-22/64": {"z": preds_for(d, rng, noise=0.6), "epoch": 30},
        }
        res = am.report(d, preds, boot=200)
        v = res["verdict"]["s01"]
        self.assertEqual(v["chosen"], "more3-22/64")
        self.assertEqual(v["result"], "better, worth control matches")
        self.assertEqual(v["early"], "improves")
        self.assertNotIn("s02", res["verdict"])

    def test_the_same_model_twice_is_no_gain_and_bots_compare_with_their_a_more(self):
        d, rng = self.d, self.rng
        z = preds_for(d, rng)
        preds = {"base/64": {"z": z}, "more6-22/64": {"z": z.copy()}, "more6-22+bots/64": {"z": preds_for(d, rng, noise=2.0)}}
        res = am.report(d, preds, boot=200)
        self.assertEqual(res["verdict"]["s01"]["result"], "no gain")
        self.assertEqual(res["verdict"]["s02"]["base"], "more6-22/64")
        self.assertEqual(res["verdict"]["s02"]["result"], "worse")
        self.assertIn("more6-22+bots/64 - more6-22/64", res["differences"])

    def test_verdict_bounds(self):
        self.assertEqual(am.verdict({"diff": -0.001, "low": -0.002, "high": -0.0001}), "better, small")
        self.assertEqual(am.verdict({"diff": -0.004, "low": -0.006, "high": -0.001}), "better, worth control matches")
        self.assertEqual(am.verdict({"diff": 0.0, "low": -0.001, "high": 0.001}), "no gain")
        self.assertEqual(am.verdict({"diff": 0.002, "low": 0.001, "high": 0.003}), "worse")

    def test_early_report_reads_the_models_probability_at_each_position(self):
        d = self.d
        z = np.zeros(len(d["y"]))
        positions, playouts = [], []
        rng = np.random.default_rng(4)
        for g in range(30):
            sd, k = 1_060_000 + g, int(rng.integers(0, 20))
            w = rng.uniform(0.2, 0.8)
            z[(d["seed"] == sd) & (d["k"] == k)] = np.log(w / (1 - w))
            positions.append((sd, k, "early"))
            for i in range(24):
                for arm in ("BotFirst", "RandomFirst"):
                    playouts.append({"seed": sd, "k": k, "group": "early", "arm": arm, "playout": i, "result": float(rng.random() < w)})
        res = am.early_report(d, {"m/64": {"z": z}}, playouts, positions, boot=50)
        self.assertGreater(res["m/64"]["early"]["correlation"], 0.5)
        with self.assertRaises(ValueError):
            am.early_report(d, {"m/64": {"z": z}}, playouts, positions + [(9, 9, "early")], boot=10)


@unittest.skipIf(torch is None, "torch is not installed")
class Fit(unittest.TestCase):
    def test_fit_a_is_matrix_compares_model_a(self):
        rng = np.random.default_rng(2)
        n = 3000
        seeds = np.repeat(np.arange(n // 30) + 1_060_000, 30)
        x = rng.integers(0, 10, (n, am.NF)).astype(np.int16)
        seal = rng.integers(0, 4, n).astype(np.int8)
        y = (rng.random(n) < 1 / (1 + np.exp(-(x[:, 0] - 4.5) / 3))).astype(np.float64)
        part = mc.split(seeds)
        d = {"seed": seeds, "seal": seal, "x": x, "y": y, "part": part, "src": np.full(n, 6, np.int16),
             "m": np.zeros((n, mc.POINTS), np.uint8), "ball": np.zeros(n, np.int16)}  # fmt: skip
        want = mc.fit_net(d, "A", 8, epochs=3, say=lambda s: None)
        got = am.fit_a(d, part == 0, 8, epochs=3, say=lambda s: None)
        self.assertEqual(got["epoch"], want["epoch"])
        np.testing.assert_allclose(got["curve"], want["curve"], rtol=0, atol=1e-6)
        np.testing.assert_allclose(got["z"], want["z"], rtol=0, atol=1e-5)
        model = am.export_model(got["params"], "test")
        np.testing.assert_allclose(mlp.logits(model, seal, x), got["z"], atol=1e-4)

    def test_rows_outside_the_mask_are_not_fitted(self):
        rng = np.random.default_rng(3)
        n = 1200
        seeds = np.repeat(np.arange(n // 20) + 1_060_000, 20)
        x = rng.integers(0, 10, (n, am.NF)).astype(np.int16)
        d = {"seed": seeds, "seal": np.zeros(n, np.int8), "x": x, "y": (x[:, 0] > 4).astype(np.float64), "part": mc.split(seeds), "src": np.full(n, 6, np.int16)}
        mask = d["part"] == 0
        a = am.fit_a(d, mask, 4, epochs=1, say=lambda s: None)
        d2 = dict(d)
        d2["y"] = d["y"].copy()
        d2["y"][d["part"] == 2] = 1 - d["y"][d["part"] == 2]  # nor on the test rows
        b = am.fit_a(d2, mask, 4, epochs=1, say=lambda s: None)
        np.testing.assert_array_equal(a["z"], b["z"])


if __name__ == "__main__":
    unittest.main()
