#!/usr/bin/env python3
"""Tests of learn/grading_stability.py (training mode, step 1). Standard
library only:

    python3 learn/test_grading_stability.py
"""

import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import grading_stability as gs

HEADER = "game,k,side,who,before,after,fact_before,fact_after,top,verdict,exact,alt,only,rungs,brilliant,nodes,depth"


def row(game, k, verdict, who="human", only="0", brilliant="0", exact="0"):
    return {"game": game, "k": str(k), "side": "1", "who": who, "before": "0.5", "after": "0.5", "fact_before": "-", "fact_after": "-", "top": "0", "verdict": verdict, "exact": exact, "alt": "", "only": only, "rungs": "", "brilliant": brilliant, "nodes": "100", "depth": "3"}


def table(rows):
    return {(r["game"], int(r["k"])): r for r in rows}


class Phases(unittest.TestCase):
    def test_the_split_is_fixed_by_move_number(self):
        self.assertEqual([gs.phase_of(k) for k in (0, 9, 10, 29, 30, 80)], ["early", "early", "middle", "middle", "late", "late"])


class Flips(unittest.TestCase):
    def test_a_flip_counts_over_moves_graded_at_either_budget(self):
        low = table([row("g", 0, "best"), row("g", 1, "good"), row("g", 2, "lost"), row("g", 3, "lost"), row("g", 4, "mistake")])
        high = table([row("g", 0, "best"), row("g", 1, "inaccuracy"), row("g", 2, "lost"), row("g", 3, "blunder"), row("g", 4, "mistake")])
        m = gs.report(low, high)["overall"]
        self.assertEqual(m["moves"], 5)
        # move 2 is lost at both budgets: not graded at either, not counted
        self.assertEqual(m["graded_either"], 4)
        # good -> inaccuracy, and lost -> blunder (ungraded to graded)
        self.assertEqual(m["flips"], 2)
        self.assertAlmostEqual(m["flip_share"], 0.5)
        self.assertAlmostEqual(m["graded_share_low"], 3 / 5)
        self.assertAlmostEqual(m["graded_share_high"], 4 / 5)
        # coarse classes: good and inaccuracy differ, among moves graded at both
        self.assertEqual(m["graded_both"], 3)
        self.assertEqual(m["coarse_flips"], 1)

    def test_only_and_brilliant_agreement(self):
        low = table([row("g", 0, "best", only="1", brilliant="1"), row("g", 1, "best", only="1"), row("g", 2, "best")])
        high = table([row("g", 0, "best", only="1"), row("g", 1, "best", only="1"), row("g", 2, "best", only="1", brilliant="1")])
        m = gs.report(low, high)["overall"]
        self.assertEqual((m["only_low"], m["only_high"], m["only_both"]), (2, 3, 2))
        self.assertAlmostEqual(m["only_agree"], 2 / 3)
        self.assertEqual((m["brilliant_low"], m["brilliant_high"], m["brilliant_both"]), (1, 1, 0))
        self.assertEqual(m["brilliant_agree"], 0)
        self.assertEqual(m["flips"], 0)

    def test_different_moves_are_refused(self):
        with self.assertRaises(ValueError):
            gs.report(table([row("g", 0, "best")]), table([row("g", 1, "best")]))


class Rule(unittest.TestCase):
    def moves(self, k0, n, flips, game="g"):
        low = [row(game, k0 + i, "best") for i in range(n)]
        high = [row(game, k0 + i, "good" if i < flips else "best") for i in range(n)]
        return low, high

    def test_every_decided_phase_must_hold(self):
        # early 40 moves, 8 flips (20%: holds); middle 40, 9 flips (22.5%: fails)
        l1, h1 = self.moves(0, 10, 2, "a")
        l2, h2 = self.moves(0, 10, 2, "b")
        l3, h3 = self.moves(0, 10, 2, "c")
        l4, h4 = self.moves(0, 10, 2, "d")
        l5, h5 = self.moves(10, 20, 5, "a")
        l6, h6 = self.moves(10, 20, 4, "b")
        r = gs.report(table(l1 + l2 + l3 + l4 + l5 + l6), table(h1 + h2 + h3 + h4 + h5 + h6))
        self.assertAlmostEqual(r["phases"]["early"]["flip_share"], 0.20)
        self.assertAlmostEqual(r["phases"]["middle"]["flip_share"], 9 / 40)
        self.assertEqual(r["rule"]["decided"], ["early", "middle"])
        self.assertEqual(r["rule"]["failing"], ["middle"])
        self.assertFalse(r["rule"]["pass"])

    def test_a_small_phase_is_reported_not_decided(self):
        low, high = self.moves(0, 40, 4)
        ll, hl = self.moves(30, 10, 10, "late")
        r = gs.report(table(low[:10] + ll), table(high[:10] + hl))
        self.assertEqual(r["phases"]["late"]["flip_share"], 1.0)
        self.assertEqual(r["rule"]["decided"], [])
        self.assertIsNone(r["rule"]["pass"])
        r = gs.report(table(low[:10] + [row(f"y{i}", 0, "best") for i in range(30)] + ll), table(high[:10] + [row(f"y{i}", 0, "best") for i in range(30)] + hl))
        self.assertEqual(r["rule"]["decided"], ["early"])
        self.assertTrue(r["rule"]["pass"])


class Files(unittest.TestCase):
    def test_csv_round_trip_and_cpu(self):
        with tempfile.TemporaryDirectory() as d:
            lo = Path(d) / "low.csv"
            hi = Path(d) / "high.csv"
            lt = Path(d) / "low-times.csv"
            ht = Path(d) / "high-times.csv"
            body = [",".join(row("g", k, "best").values()) for k in range(3)]
            lo.write_text("\n".join([HEADER] + body) + "\n")
            hi.write_text("\n".join([HEADER] + body) + "\n")
            lt.write_text("game,source,moves,rows,nodes,seconds\ng,human-bot,3,3,300,1.5\nh,bot-bot,5,4,400,2.5\n")
            ht.write_text("game,source,moves,rows,nodes,seconds\ng,human-bot,3,3,900,4.0\nh,bot-bot,5,4,1100,6.0\n")
            r = gs.report(gs.read_grades(lo), gs.read_grades(hi), gs.read_times(lt), gs.read_times(ht))
            self.assertEqual(r["overall"]["moves"], 3)
            self.assertAlmostEqual(r["cpu"]["low"]["seconds_mean"], 2.0)
            self.assertAlmostEqual(r["cpu"]["high"]["seconds_per_move"], 10 / 7)
            self.assertAlmostEqual(r["cpu"]["high"]["nodes_per_second"], 200.0)
            out = io.StringIO()
            gs.print_report(r, out)
            self.assertIn("UNDECIDED", out.getvalue())

    def test_an_unknown_verdict_is_refused(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "bad.csv"
            p.write_text(HEADER + "\n" + ",".join(row("g", 0, "great").values()) + "\n")
            with self.assertRaises(ValueError):
                gs.read_grades(p)


def row1b(game, k, verdict, exact="0", only="0", rungs=""):
    r = row(game, k, verdict, exact=exact, only=only)
    r["rungs"] = rungs
    return r


class Scheme1b(unittest.TestCase):
    def test_a_flip_is_a_change_of_class_and_early_needs_an_exact_verdict(self):
        low = table([row1b("g", 12, "best"), row1b("g", 13, "good"), row1b("g", 14, "inaccuracy"), row1b("g", 3, "good"), row1b("g", 4, "blunder", exact="1"), row1b("g", 15, "lost")])
        high = table([row1b("g", 12, "good"), row1b("g", 13, "mistake"), row1b("g", 14, "inaccuracy"), row1b("g", 3, "blunder"), row1b("g", 4, "blunder", exact="1"), row1b("g", 15, "blunder")])
        r = gs.report(low, high, scheme="1b")
        m = r["overall"]
        # early move 3: not exact at either budget, so not graded; move 4 is exact
        self.assertEqual(m["graded_either"], 5)
        # best->good is no flip; good->mistake and lost->blunder are
        self.assertEqual(m["flips"], 2)
        self.assertEqual(m["fine_flips"], 3)
        self.assertEqual(m["serious_flips"], 1)
        self.assertEqual(r["phases"]["early"]["graded_either"], 1)

    def test_brilliant_is_an_only_move_level_4_misses(self):
        low = table([row1b("g", 12, "best", only="1", rungs="11100"), row1b("g", 13, "best", only="1", rungs="11110")])
        high = table([row1b("g", 12, "best", only="1", rungs="11101"), row1b("g", 13, "best")])
        m = gs.report(low, high, scheme="1b")["overall"]
        self.assertEqual((m["brilliant_low"], m["brilliant_high"], m["brilliant_both"]), (1, 1, 1))

    def test_the_rule_decides_on_middle_and_late_only(self):
        low = [row1b(f"e{i}", 0, "blunder", exact="1") for i in range(40)] + [row1b(f"m{i}", 15, "best") for i in range(40)] + [row1b(f"l{i}", 40, "best") for i in range(40)]
        high = [row1b(f"e{i}", 0, "lost") for i in range(40)] + [row1b(f"m{i}", 15, "mistake" if i < 8 else "good") for i in range(40)] + [row1b(f"l{i}", 40, "inaccuracy" if i < 9 else "best") for i in range(40)]
        r = gs.report(table(low), table(high), scheme="1b")
        self.assertAlmostEqual(r["phases"]["early"]["flip_share"], 1.0)
        self.assertEqual(r["rule"]["decided"], ["middle", "late"])
        self.assertEqual(r["rule"]["failing"], ["late"])
        self.assertFalse(r["rule"]["pass"])

    def test_groups_are_reported_apart(self):
        low = table([row1b("a", 15, "best"), row1b("b", 15, "best")])
        high = table([row1b("a", 15, "mistake"), row1b("b", 15, "best")])
        r = gs.report(low, high, scheme="1b", groups={"held": {"b"}})
        self.assertEqual(r["groups"]["held"]["overall"]["flips"], 0)
        self.assertEqual(r["overall"]["flips"], 1)
        out = io.StringIO()
        gs.print_report(r, out)
        self.assertIn("rule 1b", out.getvalue())


class Interval(unittest.TestCase):
    def test_wilson_contains_the_share(self):
        lo, hi = gs.wilson(20, 100)
        self.assertLess(lo, 0.2)
        self.assertGreater(hi, 0.2)
        self.assertEqual(gs.wilson(0, 0), (0.0, 0.0))


if __name__ == "__main__":
    unittest.main()
