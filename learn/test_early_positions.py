#!/usr/bin/env python3
"""Tests of learn/early_positions.py (#204). numpy only:

    python3 learn/test_early_positions.py
"""

import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np

import early_positions as ep
import matrix_compare as mc


def playouts(rng, p_bot, p_rand, group, n, first_seed=1070000):
    rows = []
    for i, (pb, pr) in enumerate(zip(p_bot, p_rand)):
        for arm, p in (("BotFirst", pb), ("RandomFirst", pr)):
            for j in range(n):
                rows.append({"seed": str(first_seed + i), "k": "3", "group": group, "arm": arm, "playout": str(j), "result": str(float(rng.random() < p))})
    return rows


class Tau(unittest.TestCase):
    def test_coin_positions_give_a_tau_near_zero(self):
        rng = np.random.default_rng(0)
        w = rng.binomial(24, 0.5, 2000) / 24
        self.assertLess(ep.tau(w, 24), 0.03)

    def test_recovers_a_known_spread(self):
        rng = np.random.default_rng(1)
        p = np.clip(rng.normal(0.5, 0.2, 4000), 0, 1)
        w = rng.binomial(24, p) / 24
        self.assertAlmostEqual(ep.tau(w, 24), float(np.std(p)), delta=0.02)


class Index(unittest.TestCase):
    def test_game_index(self):
        seeds = np.array([5, 5, 5, 7, 7])
        gid, k, left = ep.game_index(seeds)
        self.assertEqual(gid.tolist(), [0, 0, 0, 1, 1])
        self.assertEqual(k.tolist(), [0, 1, 2, 0, 1])
        self.assertEqual(left.tolist(), [2, 1, 0, 1, 0])

    def test_sample_one_position_per_test_game_in_range(self):
        seeds = np.repeat(np.arange(1070000, 1074000), 50)
        d = {"seed": seeds, "part": mc.split(seeds)}
        got = ep.sample(d, np.zeros(len(seeds)), 30, 20)
        self.assertEqual(len(got), 50)
        self.assertEqual(len({g[0] for g in got}), 50)
        for sd, k, group, p in got:
            a, b = ep.GROUPS[group]
            self.assertTrue(a <= k < b)
            self.assertTrue(mc.split(np.array([sd]))[0] == 2)
            self.assertEqual(p, 0.5)
        self.assertEqual(got, ep.sample(d, np.zeros(len(seeds)), 30, 20))


class Report(unittest.TestCase):
    def meta(self, rows, p):
        keys = sorted({(int(r["seed"]), int(r["k"])) for r in rows})
        return {"seed": np.array([s for s, _ in keys]), "k": np.array([k for _, k in keys]), "p": np.array(p)}

    def test_balanced_early_and_spread_late(self):
        rng = np.random.default_rng(2)
        early = playouts(rng, [0.5] * 100, [0.5] * 100, "early", 24)
        late_p = np.clip(rng.normal(0.5, 0.35, 50), 0.02, 0.98)
        late = playouts(rng, late_p, late_p, "late", 24, first_seed=1080000)
        rows = early + late
        meta = self.meta(rows, list(np.linspace(0.4, 0.6, 100)) + list(late_p))
        r = ep.report(rows, meta, boot=300)
        self.assertTrue(r["verdict"]["control_detects_spread"])
        self.assertEqual(r["verdict"]["early_positions"], "balanced")
        self.assertEqual(r["verdict"]["early_first_move"], "changes nothing")
        self.assertGreater(r["late"]["a128_correlation"], 0.5)

    def test_decided_and_a_first_move_that_matters(self):
        rng = np.random.default_rng(3)
        pb = np.clip(rng.normal(0.6, 0.3, 100), 0.02, 0.98)
        early = playouts(rng, pb, np.clip(pb - 0.25, 0, 1), "early", 24)
        late = playouts(rng, pb[:50], pb[:50], "late", 24, first_seed=1080000)
        rows = early + late
        r = ep.report(rows, self.meta(rows, [0.5] * 150), boot=300)
        self.assertEqual(r["verdict"]["early_positions"], "decided")
        self.assertEqual(r["verdict"]["early_first_move"], "matters")
        self.assertIsNone(r["early"]["a128_correlation"])

    def test_no_spread_in_the_control_makes_it_inconclusive(self):
        rng = np.random.default_rng(4)
        rows = playouts(rng, [0.5] * 60, [0.5] * 60, "early", 24) + playouts(rng, [0.5] * 40, [0.5] * 40, "late", 24, first_seed=1080000)
        r = ep.report(rows, self.meta(rows, [0.5] * 100), boot=200)
        self.assertFalse(r["verdict"]["control_detects_spread"])
        self.assertTrue(r["verdict"]["early_positions"].startswith("inconclusive"))


class Teacher(unittest.TestCase):
    BASE = {"early": {"a128_correlation": 0.46, "a128_mean_abs_prediction": 0.02}, "late": {"a128_correlation": 0.58, "a128_mean_abs_prediction": 0.19}}

    def scores(self, rows, p, forced=()):
        keys = sorted({(int(r["seed"]), int(r["k"]), r["group"]) for r in rows})
        return [{"seed": str(s), "k": str(k), "group": g, "p": str(x), "forced": "1" if i in forced else "0", "nodes": "1000"} for i, ((s, k, g), x) in enumerate(zip(keys, p))]

    def setUp(self):
        rng = np.random.default_rng(5)
        self.truth = np.clip(rng.normal(0.55, 0.16, 100), 0.02, 0.98)
        self.rows = playouts(rng, self.truth, self.truth, "early", 24) + playouts(rng, [0.5] * 20, [0.5] * 20, "late", 24, first_seed=1080000)

    def test_a_sharp_teacher_passes_and_the_cheapest_is_chosen(self):
        sharp = list(self.truth) + [0.5] * 20
        r = ep.teacher(self.rows, self.BASE, [(1000000, self.scores(self.rows, sharp)), (200000, self.scores(self.rows, sharp))], boot=200)
        self.assertEqual([d["nodes"] for d in r["depths"]], [200000, 1000000])
        self.assertTrue(all(d["passes"] for d in r["depths"]))
        self.assertEqual(r["verdict"], {"chosen_nodes": 200000, "stage1": "pass"})
        self.assertGreater(r["depths"][0]["early"]["correlation"], 0.46)

    def test_a_coin_teacher_stops_and_only_the_deeper_one_can_pass(self):
        coin = list(0.5 + 0.01 * (self.truth - 0.5)) + [0.5] * 20
        r = ep.teacher(self.rows, self.BASE, [(200000, self.scores(self.rows, coin))], boot=200)
        self.assertFalse(r["depths"][0]["passes"])
        self.assertEqual(r["verdict"], {"chosen_nodes": None, "stage1": "stop"})
        sharp = list(self.truth) + [0.5] * 20
        r = ep.teacher(self.rows, self.BASE, [(200000, self.scores(self.rows, coin)), (1000000, self.scores(self.rows, sharp))], boot=200)
        self.assertEqual(r["verdict"], {"chosen_nodes": 1000000, "stage1": "pass"})

    def test_sharp_but_uncorrelated_does_not_pass(self):
        rng = np.random.default_rng(6)
        noise = list(rng.uniform(0.05, 0.95, 100)) + [0.5] * 20
        r = ep.teacher(self.rows, self.BASE, [(200000, self.scores(self.rows, noise))], boot=200)
        self.assertGreater(r["depths"][0]["early"]["mean_abs_prediction"], 0.02)
        self.assertFalse(r["depths"][0]["passes"])

    def test_forced_rows_are_counted_and_reported_apart(self):
        sharp = list(self.truth) + [0.5] * 20
        sharp[0], sharp[1] = 1.0, 0.0
        r = ep.teacher(self.rows, self.BASE, [(200000, self.scores(self.rows, sharp, forced={0, 1}))], boot=100)
        e = r["depths"][0]["early"]
        self.assertEqual(e["forced"], 2)
        self.assertNotEqual(e["correlation"], e["correlation_without_forced"])
        self.assertNotIn("a128_correlation_without_forced", e)
        a128 = {(int(r["seed"]), int(r["k"])): 0.5 + 0.1 * (i % 3) for i, r in enumerate(self.scores(self.rows, sharp))}
        e = ep.teacher(self.rows, self.BASE, [(200000, self.scores(self.rows, sharp, forced={0, 1}))], boot=50, a128=a128)["depths"][0]["early"]
        self.assertIsNotNone(e["a128_mean_abs_without_forced"])

    def test_a_missing_position_is_refused(self):
        s = self.scores(self.rows, [0.5] * 120)[1:]
        with self.assertRaises(ValueError):
            ep.teacher(self.rows, self.BASE, [(200000, s)], boot=10)



def arm_rows(rng, truths, n, first_seed=1080000, group="early"):
    """Playout rows of `bot-tune playouts --arms N`: truths[i] are the true
    win rates of position i's children, BotFirst first."""
    names = ["BotFirst", "RandomFirst"] + [f"Random{j}" for j in range(2, 64)]
    rows = []
    for i, ps in enumerate(truths):
        for a, p in zip(names, ps):
            for j in range(n):
                rows.append({"seed": str(first_seed + i), "k": "2", "group": group, "arm": a, "playout": str(j), "result": str(float(rng.random() < p))})
    return rows


def score_rows(values, first_seed=1080000):
    names = ["BotFirst", "RandomFirst"] + [f"Random{j}" for j in range(2, 64)]
    return [
        {"seed": str(first_seed + i), "k": "2", "group": "early", "arm": a, "side": "1", "score": str(int(v)), "forced": "0"}
        for i, vs in enumerate(values)
        for a, v in zip(names, vs)
    ]


class Ranking(unittest.TestCase):
    def test_kendall_tau_b(self):
        self.assertEqual(ep.kendall_tau_b([1, 2, 3], [10, 20, 30]), 1.0)
        self.assertEqual(ep.kendall_tau_b([1, 2, 3], [30, 20, 10]), -1.0)
        self.assertEqual(ep.kendall_tau_b([1, 1, 1], [1, 2, 3]), 0.0)
        # one tie on each side: tau-b = (C - D) / sqrt((n0 - n1)(n0 - n2))
        self.assertAlmostEqual(ep.kendall_tau_b([1, 2, 2, 3], [1, 2, 3, 3]), 4 / 5)

    def setUp(self):
        rng = np.random.default_rng(5)
        self.truths = [list(rng.uniform(0.1, 0.9, 6)) for _ in range(40)]
        self.rows = arm_rows(rng, self.truths, 48)

    def test_a_perfect_scorer_beats_the_ceiling_and_a_random_one_sits_at_zero(self):
        rng = np.random.default_rng(6)
        perfect = [[1000 * p for p in t] for t in self.truths]
        noise = [list(rng.integers(-500, 500, 6)) for _ in self.truths]
        res = ep.ranking(self.rows, [("static", score_rows(noise)), ("200k", score_rows(perfect))], splits=20, boot=100)
        self.assertEqual(res["positions"], 40)
        c = res["ceiling"]
        self.assertGreater(c, 0.3)
        self.assertGreater(res["scorers"]["200k"]["tau"], c)
        self.assertLess(abs(res["scorers"]["static"]["tau"]), 0.15)
        self.assertEqual(res["verdict"]["result"], "ranking gap, the search closes it")
        self.assertEqual(res["verdict"]["e46"], "may start")

    def test_best_child_gain_is_unbiased_when_children_are_equal(self):
        rng = np.random.default_rng(8)
        rows = arm_rows(rng, [[0.5] * 6 for _ in range(60)], 48)
        flat = [[0, 1, 2, 3, 4, 5] for _ in range(60)]
        res = ep.ranking(rows, [("static", score_rows(flat)), ("200k", score_rows(flat))], splits=20, boot=100)
        self.assertLess(abs(res["bot_move"]["best_child_gain"]), 0.03)

    def test_best_child_gain_finds_a_better_child(self):
        rng = np.random.default_rng(9)
        rows = arm_rows(rng, [[0.4, 0.4, 0.4, 0.4, 0.4, 0.8] for _ in range(40)], 48)
        flat = [[0, 1, 2, 3, 4, 5] for _ in range(40)]
        res = ep.ranking(rows, [("static", score_rows(flat)), ("200k", score_rows(flat))], splits=20, boot=100)
        self.assertGreater(res["bot_move"]["best_child_gain"], 0.3)

    def test_no_gap_when_the_static_scorer_is_already_perfect(self):
        perfect = [[1000 * p for p in t] for t in self.truths]
        res = ep.ranking(self.rows, [("static", score_rows(perfect)), ("200k", score_rows(perfect))], splits=20, boot=100)
        self.assertEqual(res["verdict"]["result"], "no ranking gap")
        self.assertEqual(res["verdict"]["e46"], "not started")

    def test_children_that_play_alike_are_inconclusive(self):
        rng = np.random.default_rng(7)
        rows = arm_rows(rng, [[0.5] * 6 for _ in range(40)], 48)
        flat = [[0, 1, 2, 3, 4, 5] for _ in range(40)]
        res = ep.ranking(rows, [("static", score_rows(flat)), ("200k", score_rows(flat))], splits=20, boot=100)
        self.assertEqual(res["verdict"]["result"], "inconclusive")

    def test_same_inputs_same_report(self):
        perfect = [[1000 * p for p in t] for t in self.truths]
        a = ep.ranking(self.rows, [("static", score_rows(perfect)), ("200k", score_rows(perfect))], splits=10, boot=50)
        b = ep.ranking(list(reversed(self.rows)), [("static", score_rows(perfect)), ("200k", score_rows(perfect))], splits=10, boot=50)
        self.assertEqual(a, b)

    def test_a_missing_child_score_is_an_error(self):
        perfect = [[1000 * p for p in t] for t in self.truths]
        with self.assertRaises(ValueError):
            ep.ranking(self.rows, [("static", score_rows(perfect)[1:]), ("200k", score_rows(perfect))], splits=5, boot=10)

    def test_other_scorers_get_their_measures_and_no_verdict(self):
        # E44 (#233) ranks its models' children without the 200k search
        perfect = [[1000 * p for p in t] for t in self.truths]
        res = ep.ranking(self.rows, [("base/64", score_rows(perfect)), ("more3-22/64", score_rows(perfect))], splits=10, boot=50)
        self.assertGreater(res["scorers"]["base/64"]["tau"], res["ceiling"])
        self.assertTrue(res["verdict"]["result"].startswith("not applicable"))

if __name__ == "__main__":
    unittest.main()
