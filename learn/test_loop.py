#!/usr/bin/env python3
"""Tests of learn/train.py, signs.py, loop.py and pod-loop.sh, with a fake
bot-tune and a fake pod. Not part of CI (the spec's Q3 keeps CI to Haskell and
web); run it after changing one of them:

    python3 learn/test_loop.py
"""

import contextlib
import csv
import gzip
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import train  # first: it sets the BLAS threads

import numpy as np

import loop
import mlp
import signs

NAMES = "progress centre mobility reply_best reply_average few_replies all_own_half own_goal_density their_goal_density k_own k_attacked d_own d_attacked space space_parity".split()

# A bot-tune that answers at once. Self-play rows follow a known rule; the
# points of a match come from $FAKE/points (a candidate's points by iteration)
# and the Elo from $FAKE/elo.
FAKE = r'''#!/usr/bin/env python3
import csv, fcntl, gzip, json, os, random, re, sys, time
sys.path.insert(0, os.environ["LEARN"])
from pathlib import Path
fake = Path(os.environ["FAKE"])
a = [x for x in sys.argv[1:]]
if "+RTS" in a: a = a[:a.index("+RTS")]
with open(fake / "calls", "a") as f: f.write(" ".join(a) + "\n")
opt = lambda k: a[a.index(k) + 1]
names = os.environ["NAMES"].split()
if a[0] == "model":
    w = 0.001 if opt("--weights") == "e08" else 0
    s = {"bias": w, "weights": [w] * 15}
    Path(a[1]).write_text(json.dumps({"format": 1, "features": names, "sets": {k: s for k in ("neither", "own", "attacked", "both")}}))
elif a[0] == "selfplay":
    if (fake / "slow").exists(): time.sleep(60)
    bad = fake / "fail"
    if bad.exists() and int(bad.read_text()) > 0:
        bad.write_text(str(int(bad.read_text()) - 1)); sys.exit("broken")
    first, n = int(opt("--first")), int(opt("--seeds"))
    with gzip.open(a[1], "wt") as f:
        f.write("seed,ply,side,seal," + ",".join(names) + ",result\n")
        for sd in range(first, first + n):
            r = random.Random(sd)
            for ply in range(2, 12):
                seal = r.choice([0, 0, 0, 1, 2])
                x = [r.randint(0, 9) for _ in names]
                p = [0.5, 0.9, 0.1][seal]
                f.write(",".join(map(str, [sd, ply, 1, seal, *x, int(r.random() < p)])) + "\n")
    Path(a[1] + ".index.csv").write_text("index")
elif a[0] == "tournament":
    if (fake / "slowmatch").exists(): time.sleep(60)
    first, n, me, others = int(opt("--first")), int(opt("--seeds")), opt("--with"), a[a.index("--with") + 3:]
    i = int(re.search(r"it(\d\d)\.json", me)[1])
    out = Path(a[1])
    lines = out.read_text().splitlines() if out.exists() else ["a,b,seed,first,winner,moves,a_ms_list,b_ms_list"]
    done = {tuple(l.split(",")[:3]) for l in lines[1:]}
    points = (json.loads((fake / "points").read_text()) + [50] * 99)[i] if first >= 500000 else 10
    k = 0
    for j, o in enumerate(others):
        kk = 0  # a list of points: those against each opponent
        for sd in range(first, first + n):
            for x, y in ((me, o), (o, me)):
                w = me if (kk < points[j] if isinstance(points, list) else k < points) else o
                k += 1
                kk += 1
                if (x, y, str(sd)) not in done: lines.append(f"{x},{y},{sd},{x},{w},40,1 2,1 2")
    out.write_text("\n".join(lines) + "\n")
elif a[0] == "endings":
    # the games --loser lost, each "stuck" at a point given by its seed
    loser = opt("--loser")
    with open(a[1], "w") as f:
        f.write("a,b,seed,winner,moves,end,ball_x,ball_y,loser_rows\n")
        for r in csv.DictReader(open(a[2])):
            if loser in (r["a"], r["b"]) and r["winner"] not in (loser, "none"):
                f.write(f"{r['a']},{r['b']},{r['seed']},{r['winner']},{r['moves']},stuck,{int(r['seed']) % 9},5,5\n")
elif a[0] == "elo":
    elos = json.loads((fake / "elo").read_text())
    ids = {r[c] for f in a[1:] if f.endswith(".csv") for r in csv.DictReader(open(f)) for c in "ab"}
    assert "strong" in ids and "search:200000" not in ids, ids
    assert not any("retreat" in x for x in ids), ids  # E47: a probe never enters the Elo fit
    print("| # | bot | Elo | 95% CI | score |")
    for j, x in enumerate(sorted(ids)):
        m = re.search(r"it(\d\d)\.json", x)
        if m: e = elos[int(m[1])]; print(f"| {j} | `{x}` | {e:+d} | {e - 40:+d} … {e + 40:+d} | 1/2 (50%) |")
'''


def rows_file(path, rows, names=NAMES):
    with gzip.open(path, "wt") as f:
        f.write("seed,ply,side,seal," + ",".join(names) + ",result\n")
        for r in rows:
            f.write(",".join(map(str, r)) + "\n")


def make_rows(seeds, rng, weights, biases, per_game=20, states=(0, 1, 2, 3)):
    out = []
    for sd in seeds:
        for ply in range(per_game):
            s = states[rng.integers(len(states))]
            x = rng.integers(0, 10, len(NAMES))
            p = 1 / (1 + np.exp(-(biases[s] + float(np.dot(weights, x)))))
            out.append([int(sd), ply, 1, s, *map(int, x), int(rng.random() < p)])
    return out


def old_gate(run):
    """Make a run's config one from before #199: L2's gate, without the gate keys."""
    conf = json.loads((run / "config.json").read_text())
    conf.update(gate_seeds=50, gate_percent=55)
    for k in loop.GATE_KEYS:
        conf.pop(k, None)
    (run / "config.json").write_text(json.dumps(conf, indent=2) + "\n")


class Tmp(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()


class Train(Tmp):
    def data(self, n=600, states=(0, 1, 2, 3)):
        rng = np.random.default_rng(1)
        self.w = np.zeros(len(NAMES))
        self.w[[3, 10]] = [0.2, -0.3]
        rows = make_rows(range(100000, 100000 + n), rng, self.w, [0.5, 1.5, -1.0, 0.0], states=states)
        rows_file(self.d / "a.csv.gz", rows)
        return rows

    def run_train(self, *files, extra=(), name="m"):
        out, err = io.StringIO(), io.StringIO()
        args = ["--iteration", "4", "--out", str(self.d / f"{name}.json"), "--log", str(self.d / f"{name}.csv"), *extra, *map(str, files)]
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            status = train.main(args)
        return status, err.getvalue()

    def model(self, name="m"):
        return json.loads((self.d / f"{name}.json").read_text())

    def test_recovers_known_weights_per_state(self):
        self.data(1500)
        self.assertEqual(self.run_train(self.d / "a.csv.gz")[0], 0)
        m = self.model()
        self.assertEqual((m["format"], m["features"]), (1, NAMES))
        for s, b in zip(train.STATES, [0.5, 1.5, -1.0, 0.0]):
            got = m["sets"][s]
            self.assertLess(np.abs(np.array(got["weights"]) - self.w).max(), 0.06)
            self.assertLess(abs(got["bias"] - b), 0.6)

    def test_the_fit_is_the_minimum(self):
        rng = np.random.default_rng(2)
        x = rng.normal(3, 2, (400, 4)) * [1, 10, 0.1, 1]
        y = (rng.random(400) < 1 / (1 + np.exp(-(x[:, 0] - 3)))).astype(float)
        b, w, norm = train.fit(x, y, 5.0)
        # the gradient of the summed loss in the standardised weights is -l2 w
        p = 1 / (1 + np.exp(-(b + x @ w)))
        a = (x - x.mean(0)) / x.std(0)
        self.assertLess(np.abs(a.T @ (p - y) + 5.0 * w * x.std(0)).max(), 1e-4)
        self.assertAlmostEqual(norm, float(np.linalg.norm(w * x.std(0))))

    def test_same_data_same_model_however_it_is_split(self):
        rows = self.data()
        self.run_train(self.d / "a.csv.gz")
        rows_file(self.d / "z.csv.gz", rows[:5000])
        rows_file(self.d / "y.csv.gz", rows[5000:])
        self.run_train(self.d / "z.csv.gz", self.d / "y.csv.gz", name="n")
        self.assertEqual((self.d / "m.json").read_bytes(), (self.d / "n.json").read_bytes())
        self.assertEqual((self.d / "m.csv").read_bytes(), (self.d / "n.csv").read_bytes())

    def test_a_tenth_of_the_games_is_held_out_whole(self):
        seeds = np.repeat(np.arange(100000, 105000), 3)
        h = train.held_out(seeds)
        self.assertTrue((h.reshape(-1, 3).min(1) == h.reshape(-1, 3).max(1)).all())
        self.assertTrue(0.08 < h.mean() < 0.12)
        self.assertTrue(0.3 < (seeds[h] % 2).mean() < 0.7)  # not all even

    def test_held_out_rows_do_not_change_the_fit(self):
        rows = self.data()
        self.run_train(self.d / "a.csv.gz")
        held = train.held_out(np.array([r[0] for r in rows]))
        rows_file(self.d / "b.csv.gz", [[*r[:-1], 1 - r[-1]] if h else r for r, h in zip(rows, held)])
        self.run_train(self.d / "b.csv.gz", name="n")
        self.assertEqual(self.model()["sets"], self.model("n")["sets"])
        self.assertNotEqual(self.model()["training"]["log_loss"], self.model("n")["training"]["log_loss"])

    def test_the_log_line(self):
        rows = self.data()
        for _ in range(2):  # a second fit of the same iteration replaces its line
            self.run_train(self.d / "a.csv.gz")
        with open(self.d / "m.csv") as f:
            (line,) = csv.DictReader(f)
        self.assertEqual((line["iteration"], line["games"], line["rows"], line["seeds"]), ("4", "600", "12000", "100000-100599"))
        self.assertEqual([int(line[f"rows_{s}"]) for s in train.STATES], [sum(r[3] == k for r in rows) for k in range(4)])
        self.assertTrue(0.3 < float(line["train_log_loss"]) < 0.69)
        self.assertAlmostEqual(float(line["held_log_loss"]), self.model()["training"]["log_loss"], 5)

    def test_a_state_without_rows_keeps_the_previous_set(self):
        self.data(states=(0, 1, 2))
        self.run_train(self.d / "a.csv.gz")
        self.assertEqual(self.model()["sets"]["both"], {"bias": 0.0, "weights": [0.0] * 15})
        prev = self.model()
        prev["sets"]["both"] = {"bias": 0.25, "weights": [0.5] * 15}
        (self.d / "prev.json").write_text(json.dumps(prev))
        self.run_train(self.d / "a.csv.gz", extra=["--prev", str(self.d / "prev.json")], name="n")
        self.assertEqual(self.model("n")["sets"]["both"], prev["sets"]["both"])

    def test_one_sided_results_stay_finite(self):
        rows = [[100000 + i, 0, 1, 3, *([i % 7] * 15), 1] for i in range(50)]
        rows_file(self.d / "a.csv.gz", rows)
        self.assertEqual(self.run_train(self.d / "a.csv.gz")[0], 0)
        self.assertTrue(np.isfinite(self.model()["sets"]["both"]["bias"]))

    def test_other_seeds_are_refused(self):
        rng = np.random.default_rng(1)
        for sd in (3001, 3030, 99999, 500000, 900001):
            rows_file(self.d / "a.csv.gz", make_rows([100000, sd], rng, np.zeros(15), [0] * 4))
            status, err = self.run_train(self.d / "a.csv.gz")
            self.assertEqual(status, 1)
            self.assertIn("outside the training range", err)
            self.assertFalse((self.d / "m.json").exists())


class Signs(Tmp):
    def check(self, biases):
        rng = np.random.default_rng(3)
        rows = make_rows(range(100000, 100400), rng, np.zeros(15), biases)
        rows_file(self.d / "a.csv.gz", rows)
        model, _ = train.train([str(self.d / "a.csv.gz")], 0, 10, None)
        (self.d / "m.json").write_text(json.dumps(model))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            status = signs.main([str(self.d / "m.json"), str(self.d / "a.csv.gz")])
        return status, out.getvalue()

    def test_known_signs_pass_and_wrong_ones_fail(self):
        self.assertEqual(self.check([0, 1.5, -1.5, 0])[0], 0)
        for biases in ([0, -1.5, -1.5, 0], [0, 1.5, 1.5, 0], [0, -1.5, 1.5, 0]):
            status, out = self.check(biases)
            self.assertEqual(status, 1)
            self.assertIn("G3 FAILS", out)


    def test_the_open_goal_is_scored_as_it_is_in_the_data(self):
        """Own goal sealed wins 73%, all of it through k_attacked (1-3 there)."""
        rng = np.random.default_rng(4)
        rows = []
        for sd in range(100000, 100600):
            for ply in range(20):
                s = int(rng.integers(1, 3))
                x = [5] * 15
                for goal, name in ((1, "own"), (2, "attacked")):
                    x[NAMES.index("k_" + name)] = 0 if goal == s else int(rng.integers(1, 4))
                z = 0.8 * x[NAMES.index("k_attacked")] - 0.6 if s == 1 else 0.6 - 0.8 * x[NAMES.index("k_own")]
                rows.append([sd, ply, 1, s, *x, int(rng.random() < 1 / (1 + np.exp(-z)))])
        rows_file(self.d / "a.csv.gz", rows)
        model, _ = train.train([str(self.d / "a.csv.gz")], 0, 10, None)
        (self.d / "m.json").write_text(json.dumps(model))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(signs.main([str(self.d / "m.json"), str(self.d / "a.csv.gz")]), 0, out.getvalue())


class Rules(unittest.TestCase):
    def test_a_models_probe_rows_are_written_once(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "probes.csv"
            loop.put_rows(f, loop.PROBES_HEADER, "it01", [[1, "it01", "ab-retreat:4", 3, 60, 2]])
            loop.put_rows(f, loop.PROBES_HEADER, "it03", [[3, "it03", "ab-retreat:4", 1, 60, 0]])
            loop.put_rows(f, loop.PROBES_HEADER, "it01", [[1, "it01", "ab-retreat:4", 3, 60, 2]])  # played again after a kill
            self.assertEqual([r["model"] for r in loop.read_csv(f, loop.PROBES_HEADER)], ["it03", "it01"])

    def test_the_gate_passes_at_55_and_not_at_54(self):
        self.assertTrue(loop.promoted(55, 100, 55))
        self.assertFalse(loop.promoted(54.5, 100, 55))
        self.assertFalse(loop.promoted(54, 100, 55))
        self.assertTrue(loop.promoted(11, 20, 55))

    def test_the_seeds_never_meet(self):
        control = set(range(loop.CONTROL_FIRST, loop.CONTROL_FIRST + loop.CONTROL_SEEDS))
        self.assertEqual(control, set(range(3001, 3031)))
        training = {s for i in range(loop.ITERATIONS) for s in loop.training_seeds(i, 10000)}
        gates = {s for i in range(loop.ITERATIONS) for s in loop.gate_seeds(i, 1000)}
        self.assertEqual((min(training), max(training), min(gates)), (100000, 499999, 500000))
        self.assertFalse(control & training or control & gates or training & gates)
        self.assertEqual((train.TRAIN_FIRST, train.TRAIN_LAST), (min(training), max(training)))
        for i, games in ((-10, 1), (40, 1), (0, 10001), (0, 0)):
            with self.assertRaises(loop.LoopError):
                loop.training_seeds(i, games)

    def test_the_mlp_variants_have_seeds_of_their_own(self):
        """V3: a 1000000 + 10000 i + j, gates 1500000 + 1000 i + j; b 2000000 and 2500000."""
        every = {"linear": (loop.TRAIN_FIRST, loop.GATE_FIRST), **loop.MLP_SEEDS}
        sets = {}
        for name, (t, g) in every.items():
            sets[name + " training"] = {s for i in range(loop.ITERATIONS) for s in loop.training_seeds(i, 10000, t)}
            sets[name + " gates"] = {s for i in range(loop.ITERATIONS) for s in loop.gate_seeds(i, 1000, g)}
        sets["control"] = set(range(loop.CONTROL_FIRST, loop.CONTROL_FIRST + loop.CONTROL_SEEDS))
        self.assertEqual(sum(map(len, sets.values())), len(set().union(*sets.values())))  # none meet
        self.assertEqual((min(sets["a training"]), max(sets["a training"]), min(sets["a gates"]), max(sets["a gates"])), (1000000, 1399999, 1500000, 1539999))
        self.assertEqual((min(sets["b training"]), max(sets["b training"]), min(sets["b gates"])), (2000000, 2399999, 2500000))
        self.assertEqual(loop.seed_bases({"model": "mlp", "variant": "b"}), (2000000, 2500000))
        self.assertEqual(loop.seed_bases(dict(loop.DEFAULTS)), (100000, 500000))

    def controls(self, elos):
        out = []
        for i, e in enumerate(elos):
            out.append({"iteration": str(i), "elo": str(e), "elo_high": str(e + 40), "gain": str(int(loop.is_gain(e, out)))})
        return out

    def test_the_stop_rule(self):
        gains = lambda elos: "".join(c["gain"] for c in self.controls(elos))
        self.assertEqual(gains([0, 30, 35, 40]), "1000")  # 40 is not above the interval
        self.assertTrue(loop.stalled(self.controls([0, 30, 35, 40])))
        self.assertFalse(loop.stalled(self.controls([0, 30, 35])))
        # slow progress adds up against the last gain
        self.assertEqual(gains([0, 20, 41, 60, 82]), "10101")
        self.assertFalse(loop.stalled(self.controls([0, 20, 41, 60, 82])))
        self.assertFalse(loop.stalled([]))

    def test_a_cycle_is_a_champion_below_an_older_one(self):
        seen = lambda elos, before=99: loop.cycle_seen(self.controls(elos), before)
        self.assertTrue(loop.cycle_seen(list(reversed(self.controls([0, 30, 20]))), 99))  # in iteration order
        self.assertFalse(loop.cycle_seen(list(reversed(self.controls([0, 10, 20]))), 99))
        self.assertFalse(seen([]) or seen([50]) or seen([0, 10, 20]))
        self.assertTrue(seen([0, 30, 20]))
        self.assertTrue(seen([0, 30, 20, 90]))  # it stays on
        self.assertFalse(seen([0, 30, 20], 2))  # known only after that control
        self.assertTrue(seen([0, 30, 20], 3))

    def test_a_config_without_the_gate_keys_keeps_todays_gate(self):
        """#199: linear, mlp-a and mlp-b replay and resume unchanged."""
        today = {"gate_older": None, "gate_older_percent": 50, "gate_random": 0}
        self.assertEqual(loop.gate_rule(dict(loop.DEFAULTS)), today)
        for run in ("linear", "mlp-a", "mlp-b"):
            conf = json.loads((HERE / "runs" / run / "config.json").read_text())
            self.assertEqual(loop.gate_rule(conf), today, run)
            self.assertEqual((conf["gate_seeds"], conf["gate_percent"]), (50, 55), run)

    def test_the_new_gate_passes_at_54_and_50(self):
        self.assertTrue(loop.promoted(216, 400, 54))
        self.assertFalse(loop.promoted(215.5, 400, 54))
        self.assertTrue(loop.promoted(200, 400, 50))
        self.assertFalse(loop.promoted(199.5, 400, 50))

    def test_control_after_every_second_champion(self):
        gates = lambda s: [{"iteration": str(i), "promoted": c} for i, c in enumerate(s)]
        self.assertFalse(loop.control_due(gates("1000"), []))
        self.assertTrue(loop.control_due(gates("1001"), []))
        self.assertFalse(loop.control_due(gates("10011"), [{"iteration": "3"}]))
        self.assertFalse(loop.control_due(gates("100101"), [{"iteration": "3"}]))
        self.assertTrue(loop.control_due(gates("1001011"), [{"iteration": "3"}]))


class WithLoop(Tmp):
    def setUp(self):
        super().setUp()
        (self.d / "bot-tune").write_text(FAKE)
        (self.d / "bot-tune").chmod(0o755)
        self.run_dir = self.d / "run"
        self.env = dict(os.environ, BOT_TUNE=str(self.d / "bot-tune"), FAKE=str(self.d), LEARN=str(HERE), NAMES=" ".join(NAMES), LOOP_RETRY="0.05", PYTHONDONTWRITEBYTECODE="1")
        self.script([60] * 40, [100 * i for i in range(40)])
        self.assertEqual(self.sh("init", self.run_dir, "--games", "50", "--chunk", "10")[0], 0)
        old_gate(self.run_dir)


    def script(self, points, elo):
        (self.d / "points").write_text(json.dumps(points))
        (self.d / "elo").write_text(json.dumps(elo))

    def sh(self, *args, learn=HERE):
        p = subprocess.run([str(learn / "loop.sh"), *map(str, args)], env=self.env, capture_output=True, text=True, timeout=100)
        return p.returncode, p.stdout + p.stderr

    def table(self, name):
        with open(self.run_dir / name) as f:
            return list(csv.DictReader(f))

    def calls(self, what):
        return [c.split() for c in (self.d / "calls").read_text().splitlines() if c.startswith(what)]


class LoopRun(WithLoop):
    def test_iterations_gates_controls_and_resume(self):
        self.script([54, 55, 60, 50, 70], [0, 10, 20, 30, 200])
        status, out = self.sh("run", self.run_dir, "--iterations", 1)
        self.assertEqual(status, 0, out)
        self.assertIn("start stays", out)
        self.assertFalse((self.run_dir / "control.csv").exists())  # nothing to measure
        status, out = self.sh("run", self.run_dir, "--iterations", 4)
        self.assertEqual(status, 0, out)
        g = self.table("gates.csv")
        self.assertEqual([(r["candidate"], r["champion"], r["points"], r["promoted"]) for r in g],
                         [("it00", "start", "54", "0"), ("it01", "start", "55", "1"), ("it02", "it01", "60", "1"), ("it03", "it02", "50", "0"), ("it04", "it02", "70", "1")])
        # after the second champion, and at the end
        self.assertEqual([(r["model"], r["elo"], r["gain"]) for r in self.table("control.csv")], [("it02", "20", "1"), ("it04", "200", "1")])
        self.assertEqual([r["iteration"] for r in self.table("log.csv")], list("01234"))
        # the window is three iterations, and the last line names its seeds
        self.assertEqual(self.table("log.csv")[4]["seeds"], "120000-120049 130000-130049 140000-140049")
        # self-play is the champion's of that time
        models = {c[c.index("--first") + 1]: Path(c[c.index("--model") + 1]).stem for c in self.calls("selfplay")}
        self.assertEqual([models[s] for s in ("100000", "110040", "120000", "130000", "140000")], ["start", "start", "it01", "it02", "it02"])
        gate = self.calls("tournament gates/it04.csv")[0]
        self.assertEqual(gate[3:7], ["504000", "--seeds", "50", "--with"])
        control = self.calls("tournament control/it04.csv")[0]
        self.assertEqual(control[2:], "--first 3001 --seeds 30 --with search-learned:200000@models/it04.json search-learned:200000@models/it04.json search-access:200000 search:200000 ab-guard:4".split())
        self.assertEqual(sorted(p.name for p in (self.run_dir / "work").iterdir() if p.suffix not in (".log", ".lock") and not p.name.startswith("elo")), [])

    def test_the_probe_plays_on_the_control_seeds_reported_apart(self):
        # E47 (#240): ab-retreat:4 plays the champion on 3001-3030, both seats,
        # in a file of its own; its score and its wins are reported apart
        self.script([60] * 40, [0, 10, 20, 30, 200])
        status, out = self.sh("run", self.run_dir, "--iterations", 2)
        self.assertEqual(status, 0, out)
        me = "search-learned:200000@models/it01.json"
        probe = self.calls("tournament control/it01-probes.csv")[0]
        self.assertEqual(probe[2:], f"--first 3001 --seeds 30 --with {me} {me} ab-retreat:4".split())
        self.assertEqual(self.calls("endings"), [["endings", "control/it01-probes-won.csv", "control/it01-probes.csv", "--loser", me]])
        games = self.table("control/it01-probes.csv")
        self.assertEqual(sorted((int(g["seed"]), me == g["a"]) for g in games), sorted((sd, x) for sd in range(3001, 3031) for x in (True, False)))
        # the fake gives the model the first 10 games: the probe has 50 of 60
        self.assertEqual(self.table("probes.csv"), [{"iteration": "1", "model": "it01", "probe": "ab-retreat:4", "probe_points": "50", "games": "60", "probe_won": "50"}])
        won = self.table("control/it01-probes-won.csv")
        self.assertEqual(len(won), 50)
        self.assertIn("it01: probe ab-retreat:4 50/60, won 50; 40 moves, stuck at (", out)
        self.assertIn("rows from it01's goal line", out)
        self.assertIn("probe ab-retreat:4: 50/60, won 50 (apart from the Elo)", self.sh("status", self.run_dir)[1])
        # the control match itself is the panel's alone
        self.assertEqual(self.table("control.csv")[0]["games"], str(2 * 30 * 3))
        self.assertNotIn("retreat", (self.run_dir / "control/it01.csv").read_text())
        self.assertNotIn("retreat", (self.run_dir / "control/it01-elo.md").read_text())

    def test_the_elo_and_control_files_are_unchanged_by_the_probe(self):
        # E47 (#240, negative): a run without probes (as every run before E47)
        # writes the same control.csv, control games and Elo reports, and the
        # Elo fit reads the same files
        self.script([60] * 40, [0, 10, 20, 30, 200, 210])
        self.sh("run", self.run_dir, "--iterations", 4)
        before = self.d / "before"
        self.sh("init", before, "--games", "50", "--chunk", "10")
        old_gate(before)
        conf = json.loads((before / "config.json").read_text())
        del conf["probes"]
        (before / "config.json").write_text(json.dumps(conf, indent=2) + "\n")
        status, out = self.sh("run", before, "--iterations", 4)
        self.assertEqual(status, 0, out)
        self.assertNotIn("probe", out)
        self.assertFalse((before / "probes.csv").exists())
        self.assertEqual(len(self.calls("endings")), 2)  # the first run's two control matches only
        self.assertEqual(sorted(p.name for p in (self.run_dir / "control").iterdir() if "probes" not in p.name), sorted(p.name for p in (before / "control").iterdir()))
        for f in ["control.csv", *(f"control/{p.name}" for p in (before / "control").iterdir())]:
            self.assertEqual((self.run_dir / f).read_bytes(), (before / f).read_bytes(), f)
        elo = lambda run: [c.replace(str(run), "RUN") for c in (self.d / "calls").read_text().splitlines() if c.startswith("elo") and str(run) + "/" in c]
        self.assertEqual(len(elo(before)), 2)
        self.assertEqual(elo(self.run_dir), elo(before))
        self.assertEqual(len(self.table("probes.csv")), 2)

    def test_a_run_from_before_the_probe_reads_and_repairs_as_before(self):
        # earlier runs' files: no probes key, no probes.csv; status, repair and
        # the next control match read them, and no probe is played
        self.script([60] * 40, [0, 10, 20, 30, 200, 210])
        conf = json.loads((self.run_dir / "config.json").read_text())
        del conf["probes"]
        (self.run_dir / "config.json").write_text(json.dumps(conf, indent=2) + "\n")
        self.assertEqual(self.sh("run", self.run_dir, "--iterations", 2)[0], 0)
        (self.run_dir / "control/it01.csv").write_text((self.run_dir / "control/it01.csv").read_text()[:999])
        status, out = self.sh("run", self.run_dir, "--iterations", 2)
        self.assertEqual(status, 0, out)
        self.assertEqual([r["model"] for r in self.table("control.csv")], ["it01", "it03"])
        self.assertFalse((self.run_dir / "probes.csv").exists())
        self.assertEqual(self.sh("status", self.run_dir)[0], 0)

    def test_a_probe_match_cut_off_is_made_again(self):
        self.sh("run", self.run_dir, "--iterations", 2)
        files = [self.run_dir / f for f in ("control/it01-probes.csv", "control/it01-probes-won.csv", "probes.csv")]
        before = [sorted(f.read_text().splitlines()) for f in files]
        files[0].write_text(files[0].read_text()[:999])
        files[1].unlink()
        status, out = self.sh("run", self.run_dir, "--iterations", 0)
        self.assertEqual(status, 0, out)
        self.assertEqual([sorted(f.read_text().splitlines()) for f in files], before)
        # a probe match that does not give its recorded score is an error
        files[2].write_text(files[2].read_text().replace(",50,60,50", ",49,60,50"))
        status, out = self.sh("run", self.run_dir, "--iterations", 0)
        self.assertEqual((status, "its table says 11/60" in out), (1, True), out)

    def test_the_same_run_again_is_the_same(self):
        self.sh("run", self.run_dir, "--iterations", 2)
        again = self.d / "again"
        self.sh("init", again, "--games", "50", "--chunk", "10")
        old_gate(again)
        (self.d / "machines").write_text('[{"host": "local", "cores": 1}]')
        self.sh("run", again, "--iterations", 2, "--machines", self.d / "machines")
        for f in ("models/it00.json", "models/it01.json", "log.csv", "gates.csv", "control.csv", "probes.csv", "control/it01-probes-won.csv"):
            self.assertEqual((self.run_dir / f).read_bytes(), (again / f).read_bytes(), f)

    def test_three_controls_without_a_gain_stop_the_loop(self):
        self.script([60] * 40, [0, 100, 0, 110, 0, 120, 0, 130] + [999] * 40)
        status, out = self.sh("run", self.run_dir)
        self.assertEqual(status, 0, out)
        self.assertIn("without a gain (L4)", out)
        self.assertEqual("".join(r["gain"] for r in self.table("control.csv")), "1000")
        self.assertEqual(len(self.table("gates.csv")), 8)
        self.assertIn("without a gain (L4)", self.sh("run", self.run_dir)[1])
        self.assertEqual(len(self.table("gates.csv")), 8)

    def test_the_gate_after_a_cycle_also_plays_the_older_champion(self):
        # points: the first 100 games are against the champion, the next 100
        # against the one before it
        self.script([60, 60, 60, 60, 100, 160, 149], [0, 100, 0, 90, 0, 0, 0])
        self.assertEqual(self.sh("run", self.run_dir, "--iterations", 7)[0], 0)
        g = self.table("gates.csv")
        self.assertEqual([(r["champion"], r["points"], r["older"], r["older_points"], r["promoted"]) for r in g[3:]],
                         [("it02", "60", "", "", "1"), ("it03", "100", "it02", "0", "0"), ("it03", "100", "it02", "60", "1"), ("it05", "100", "it03", "49", "0")])
        (self.run_dir / "gates/it05.csv").unlink()
        status, out = self.sh("run", self.run_dir, "--iterations", 0)
        self.assertEqual(status, 0, out)
        self.assertEqual(len((self.run_dir / "gates/it05.csv").read_text().splitlines()), 201)

    def test_settings_change_from_the_next_iteration_on(self):
        self.sh("run", self.run_dir, "--iterations", 1)
        status, out = self.sh("set", self.run_dir, "--nodes", 50000)
        self.assertEqual(status, 0, out)
        self.assertEqual(self.sh("set", self.run_dir, "--random", 4, "--games", 20)[0], 0)
        self.assertEqual(json.loads((self.run_dir / "config.json").read_text())["changes"], [{"from": 1, "nodes": 50000, "games": 20, "random": 4}])
        (self.run_dir / "gates/it00.csv").unlink()  # made again with its own settings
        shutil.rmtree(self.run_dir / "data")
        status, out = self.sh("run", self.run_dir, "--iterations", 1)
        self.assertEqual(status, 0, out)
        used = {(c[c.index("--first") + 1][:2], c[c.index("--nodes") + 1], c[c.index("--random") + 1]) for c in self.calls("selfplay")}
        self.assertEqual(used, {("10", "10000", "2"), ("11", "50000", "4")})
        self.assertIn("search-learned:10000@", self.calls("tournament gates/it00.csv")[-1][-1])
        self.assertIn("search-learned:50000@", self.calls("tournament gates/it01.csv")[-1][-1])
        self.assertEqual(self.table("log.csv")[1]["seeds"], "100000-100049 110000-110019")

    def test_settings_that_cannot_change(self):
        self.sh("selfplay", self.run_dir, "0")
        for args, why in ((["--nodes", 5], "has begun"), (["--nodes", 10000], "nothing to change"), ([], "nothing"), (["--games", 10001], "S3"), (["--nodes", 0], "positive")):
            status, out = self.sh("set", self.run_dir, *args)
            self.assertEqual((status, why in out), (1, True), out)
            self.assertEqual(self.sh("set", self.run_dir, *args, "--check")[0], 1)
        # games of a candidate that is gone must not decide the next one's gate
        shutil.rmtree(self.run_dir / "data/it00")
        (self.run_dir / "gates/it00.csv").write_text("left over")
        status, out = self.sh("set", self.run_dir, "--random", 4)
        self.assertEqual((status, "gates/it00.csv" in out), (1, True), out)
        (self.run_dir / "gates/it00.csv").unlink()
        self.assertEqual(self.sh("set", self.run_dir, "--random", 4, "--check")[0], 0)
        self.assertNotIn("changes", json.loads((self.run_dir / "config.json").read_text()))

    def test_the_hours_stop_the_loop(self):
        status, out = self.sh("run", self.run_dir, "--hours", "0.1", "--control-minutes", "60")
        self.assertIn("do not fit in 0.1 h", out)
        self.assertFalse((self.run_dir / "gates.csv").exists())

    def test_a_loop_from_other_weights_is_refused(self):
        e08 = self.d / "e08"
        self.sh("init", e08, "--start", "e08", "--games", "20")
        status, out = self.sh("run", e08)
        self.assertEqual(status, 1)
        self.assertIn("zero weights only (D2)", out)
        self.assertEqual(self.sh("selfplay", e08, "0-1")[0], 0)  # the sanity check's way
        self.assertEqual(self.sh("train", e08, 1)[0], 0)
        self.assertEqual(self.sh("control", e08, "it01")[0], 0)

    def test_training_seeds_stay_in_their_range(self):
        status, out = self.sh("selfplay", self.run_dir, "40")
        self.assertEqual((status, "S3" in out), (1, True))
        self.assertEqual(self.sh("init", self.d / "x", "--games", "10001")[0], 1)

    def test_a_failed_chunk_is_tried_again(self):
        (self.d / "fail").write_text("2")
        status, out = self.sh("selfplay", self.run_dir, "0")
        self.assertEqual(status, 0, out)
        self.assertIn("broken", out)

    def test_a_broken_machine_ends_with_an_error_and_resumes(self):
        (self.d / "fail").write_text("1000")
        status, out = self.sh("run", self.run_dir, "--iterations", 1)
        self.assertEqual(status, 1)
        self.assertIn("chunks were not played", out)
        (self.d / "fail").write_text("0")
        self.assertEqual(self.sh("run", self.run_dir, "--iterations", 1)[0], 0)

    def test_killed_and_run_again(self):
        (self.d / "slow").write_text("")
        p = subprocess.Popen([str(HERE / "loop.sh"), "run", str(self.run_dir), "--iterations", "1"], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        while not (self.d / "calls").exists() or len(self.calls("selfplay")) < 3:
            time.sleep(0.05)
        status, out = self.sh("run", self.run_dir)
        self.assertEqual((status, "another loop is working" in out), (1, True))
        p.send_signal(signal.SIGTERM)
        p.communicate(timeout=20)
        self.assertEqual(p.returncode, 143)
        left = subprocess.run(["pgrep", "-f", str(self.run_dir)], capture_output=True, text=True).stdout
        self.assertEqual(left, "")  # no bot-tune stays behind
        (self.d / "slow").unlink()
        status, out = self.sh("run", self.run_dir, "--iterations", 1)
        self.assertEqual(status, 0, out)

    def test_killed_in_a_match(self):
        for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGKILL):
            with self.subTest(sig):
                (self.d / "slowmatch").write_text("")
                (self.d / "calls").write_text("")
                p = subprocess.Popen(["python3", str(HERE / "loop.py"), "run", str(self.run_dir), "--iterations", "1"], env=self.env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                while not self.calls("tournament"):
                    time.sleep(0.05)
                p.send_signal(sig)
                p.wait(20)
                (self.d / "slowmatch").unlink()
                left = subprocess.run(["pgrep", "-f", str(self.d / "bot-tune")], capture_output=True, text=True).stdout.split()
                if sig != signal.SIGKILL:
                    self.assertEqual(left, [])
                    continue
                # nobody could end the match: the next loop waits for it
                self.assertEqual(len(left), 1)
                q = subprocess.Popen([str(HERE / "loop.sh"), "run", str(self.run_dir), "--iterations", "1"], env=self.env, stdout=subprocess.PIPE, text=True)
                time.sleep(2)
                self.assertEqual(len(self.calls("tournament")), 1)
                os.kill(int(left[0]), signal.SIGTERM)
                out, _ = q.communicate(timeout=30)
                self.assertEqual(q.returncode, 0, out)
                self.assertIn("still playing it", out)

    def test_nohup_is_respected(self):
        (self.d / "slow").write_text("")
        p = subprocess.Popen(["nohup", str(HERE / "loop.sh"), "run", str(self.run_dir), "--iterations", "1"], env=self.env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        while not (self.d / "calls").exists() or not self.calls("selfplay"):
            time.sleep(0.05)
        p.send_signal(signal.SIGHUP)
        time.sleep(1)
        self.assertIsNone(p.poll())
        p.terminate()
        p.wait(20)

    def test_no_control_before_the_gate(self):
        self.sh("selfplay", self.run_dir, "0")
        self.sh("train", self.run_dir, 0)
        status, out = self.sh("control", self.run_dir, "it00")
        self.assertEqual((status, "did not become" in out), (1, True), out)

    def test_what_a_cut_off_copy_did_not_bring_is_made_again(self):
        self.sh("run", self.run_dir, "--iterations", 2)
        files = [self.run_dir / f for f in ("models/it01.json", "gates/it00.csv", "control/it01.csv")]
        before = [sorted(f.read_text().splitlines()) for f in files]
        files[0].unlink()
        files[1].unlink()
        files[2].write_text(files[2].read_text()[:999])
        status, out = self.sh("run", self.run_dir, "--iterations", 0)
        self.assertEqual(status, 0, out)
        self.assertEqual([sorted(f.read_text().splitlines()) for f in files], before)
        # a match that does not give its recorded result is an error
        files[1].write_text(files[1].read_text().replace(",40,", ",41,").replace("models/start.json,40", "x"))
        g = self.run_dir / "gates.csv"
        g.write_text(g.read_text().replace(",60,100,,,1", ",61,100,,,1", 1))
        status, out = self.sh("run", self.run_dir, "--iterations", 0)
        self.assertEqual((status, "its table says 61/100" in out), (1, True), out)

    def test_data_ahead_of_the_gates_is_refused(self):
        status, out = self.sh("selfplay", self.run_dir, "0-1")
        self.assertEqual((status, "champion is not known" in out), (1, True))
        self.assertEqual(self.sh("train", self.run_dir, 1)[0], 1)
        self.assertEqual(self.sh("selfplay", self.run_dir, "0")[0], 0)

    def test_control_matches_go_forward_and_only_for_champions(self):
        self.script([60, 60, 50, 50], [0] * 9)
        self.sh("run", self.run_dir, "--iterations", 3)
        for name, why in (("it00", "not newer"), ("it01", "not newer"), ("it02", "did not become"), ("it07", "no model")):
            status, out = self.sh("control", self.run_dir, name)
            self.assertEqual((status, why in out), (1, True), out)

    def test_a_match_cut_in_the_middle_of_a_line(self):
        self.sh("run", self.run_dir, "--iterations", 1)
        gate = self.run_dir / "gates/it00.csv"
        whole = gate.read_text()
        (self.run_dir / "gates.csv").unlink()
        shutil.rmtree(self.run_dir / "control")
        (self.run_dir / "control.csv").unlink()
        gate.write_text(whole[: len(whole) // 2])
        status, out = self.sh("run", self.run_dir, "--iterations", 0)
        self.assertEqual(status, 0, out)
        status, out = self.sh("run", self.run_dir, "--iterations", 1)
        self.assertEqual(status, 0, out)
        self.assertEqual(sorted(gate.read_text().splitlines()), sorted(whole.splitlines()))

    def test_missing_data_is_played_again(self):
        self.sh("run", self.run_dir, "--iterations", 2)
        data = self.run_dir / "data/it01/000.csv.gz"
        rows = gzip.open(data).read()
        shutil.rmtree(self.run_dir / "data")
        self.assertEqual(self.sh("run", self.run_dir, "--iterations", 1)[0], 0)
        self.assertEqual(gzip.open(data).read(), rows)

    def test_self_play_on_two_machines(self):
        """ssh runs the command in a directory that plays the other host."""
        (self.d / "bin").mkdir()
        (self.d / "far").mkdir()
        for name, text in (
            ("ssh", 'while [ "$1" = -o ]; do shift 2; done\n[ "$1" = far ] || exit 255\n[ -e "$FAKE/down" ] && exit 255\ncd "$FAKE/far" && exec sh -c "$2"\n'),
            ("rsync", '[ -e "$FAKE/down" ] && exit 12\ns=$2; d=$3\ncase $s in far:*) s=$FAKE/far/${s#far:};; esac\ncase $d in far:*) d=$FAKE/far/${d#far:};; esac\ncp "$s" "$d"\n'),
        ):
            (self.d / "bin" / name).write_text("#!/bin/sh\n" + text)
            (self.d / "bin" / name).chmod(0o755)
        self.env["PATH"] = f"{self.d}/bin:" + self.env["PATH"]
        (self.d / "machines").write_text('[{"host": "local", "cores": 1}, {"host": "far", "cores": 2, "dir": "w"}]')
        status, out = self.sh("selfplay", self.run_dir, "0", "--machines", self.d / "machines")
        self.assertEqual(status, 0, out)
        far = [c for c in self.calls("selfplay") if c[1].startswith("w/run-it00-")]
        self.assertGreater(len(far), 0)
        self.assertEqual(len(list((self.run_dir / "data/it00").iterdir())), 5)
        self.assertEqual([p.name for p in (self.d / "far/w").iterdir() if p.name.startswith("run-")], [])
        # the other machine away: this one plays everything
        (self.d / "down").write_text("")
        shutil.rmtree(self.run_dir / "data")
        status, out = self.sh("selfplay", self.run_dir, "0", "--machines", self.d / "machines")
        self.assertEqual(status, 0, out)
        self.assertIn("far: ssh failed", out)

    def test_bad_machine_files(self):
        for text in ("{", "[]", '[{"host": "x", "cores": 1}]', '[{"host": "local"}]', '[{"host": "local", "cores": 1}, {"host": "-oProxyCommand=x", "cores": 1}]'):
            (self.d / "machines").write_text(text)
            self.assertEqual(self.sh("selfplay", self.run_dir, "0", "--machines", self.d / "machines")[0], 1, text)


# train_mlp.py without torch: the start model again, as the candidate
FAKE_TRAIN_MLP = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
a = sys.argv[2:]  # sys.argv[1] is train_mlp.py
with open(Path(os.environ["FAKE"]) / "calls", "a") as f: f.write("train_mlp " + " ".join(a) + "\n")
opt = lambda k: a[a.index(k) + 1]
m = json.loads(Path(opt("--start")).read_text())
m["training"] = {"iteration": int(opt("--iteration")), "seeds": "fake", "log_loss": None}
Path(opt("--out")).write_text(json.dumps(m))
print("fake fit")
'''


class MlpRun(WithLoop):
    """An E34 run (V1-V5): train_mlp.py is a fake unless $TORCH_PYTHON names a
    python with torch."""

    def setUp(self):
        super().setUp()
        (self.d / "python").write_text(FAKE_TRAIN_MLP)
        (self.d / "python").chmod(0o755)
        self.env["MLP_PYTHON"] = str(self.d / "python")

    def init(self, variant, *args):
        run = self.d / variant
        status, out = self.sh("init", run, "--model", "mlp", "--variant", variant, "--games", "50", "--chunk", "10", *args)
        self.assertEqual(status, 0, out)
        return run

    def test_init(self):
        a, b = self.init("a"), self.init("b")
        conf = json.loads((a / "config.json").read_text())
        self.assertEqual((conf["model"], conf["variant"], conf["random"], conf["nodes"]), ("mlp", "a", 4, 10000))
        self.assertEqual(conf["panel"], ["search-access:200000", "search:200000", "ab-guard:4", "search-learned-g3:200000", "ab-trap:4"])
        self.assertEqual(json.loads((b / "config.json").read_text())["variant"], "b")
        start = {v: json.loads((r / "models/start.json").read_text()) for v, r in (("a", a), ("b", b))}
        for m in start.values():
            self.assertEqual([w.shape for w, _ in mlp.check(m)], [(64, 19), (1, 64)])
        seal, x = mlp.sample_rows(200, 1)
        self.assertFalse(mlp.logits(start["a"], seal, x).any())
        g3 = json.loads(Path(mlp.G3_FILE).read_text())
        self.assertEqual(start["b"]["sets"], g3["sets"])
        self.assertEqual(start["a"]["layers"][0], start["b"]["layers"][0])  # the same random hidden layer
        # a linear run is as before: no new keys
        self.assertEqual(set(json.loads((self.run_dir / "config.json").read_text())), set(loop.DEFAULTS))
        self.assertEqual(self.calls("model"), [["model", str(self.run_dir / "models/start.json"), "--weights", "zero"]])
        for args in (["--model", "mlp"], ["--model", "mlp", "--variant", "a", "--start", "zero"], ["--variant", "a"], ["--model", "mlp", "--variant", "a", "--games", "10001"]):
            status, out = self.sh("init", self.d / "bad", *args)
            self.assertEqual(status, 1, args)
            self.assertFalse((self.d / "bad/config.json").exists())

    def test_a_run_of_each_variant_with_its_seeds(self):
        self.script([1200] * 40, [100 * i for i in range(40)])  # every game won: the new gate's 400 a match
        for variant, train, gate in (("a", 1000000, 1500000), ("b", 2000000, 2500000)):
            with self.subTest(variant):
                (self.d / "calls").write_text("")
                run = self.init(variant)
                status, out = self.sh("run", run, "--iterations", 2)
                self.assertEqual(status, 0, out)
                self.assertIn("fake fit", out)
                firsts = sorted(int(c[c.index("--first") + 1]) for c in self.calls("selfplay"))
                self.assertEqual((firsts[0], firsts[-1]), (train, train + 10000 + 40))
                self.assertEqual({c[c.index("--random") + 1] for c in self.calls("selfplay")}, {"4"})
                fits = self.calls("train_mlp")
                self.assertEqual(len(fits), 2)
                self.assertEqual(fits[1][fits[1].index("--variant") + 1], variant)
                self.assertEqual(fits[1][fits[1].index("--start") + 1], str(run / "models/start.json"))
                self.assertNotIn("--prev", fits[1])
                self.assertEqual(sum(f.endswith(".csv.gz") for f in fits[1]), 10)  # it00 and it01
                self.assertEqual(self.calls("tournament gates/it01.csv")[0][3], str(gate + 1000))
                control = self.calls("tournament control/it01.csv")[0]
                self.assertEqual(control[-5:], ["search-access:200000", "search:200000", "ab-guard:4", "search-learned-g3:200000", "ab-trap:4"])
                self.assertEqual(self.table_of(run, "control.csv")[0]["games"], str(2 * 30 * 5))
                # data ahead of the gates is refused, as in a linear loop
                status, out = self.sh("selfplay", run, "4")
                self.assertEqual((status, "champion is not known" in out), (1, True), out)

    def table_of(self, run, name):
        with open(run / name) as f:
            return list(csv.DictReader(f))

    def test_variant_a_must_start_at_score_0(self):
        a = self.init("a")
        m = json.loads((a / "models/start.json").read_text())
        m["layers"][-1]["bias"] = [0.25]
        (a / "models/start.json").write_text(json.dumps(m))
        status, out = self.sh("run", a, "--check")
        self.assertEqual((status, "V1" in out), (1, True), out)
        (a / "models/start.json").write_text(json.dumps(dict(m, format=1)))
        status, out = self.sh("run", a, "--check")
        self.assertEqual((status, "format" in out), (1, True), out)
        # variant b starts from G3, which is not zero (D25)
        self.assertEqual(self.sh("run", self.init("b"), "--check")[0], 0)

    @unittest.skipUnless(os.environ.get("TORCH_PYTHON"), "set TORCH_PYTHON to a python with torch to fit for real")
    def test_with_the_real_trainer(self):
        self.env["MLP_PYTHON"] = os.environ["TORCH_PYTHON"]
        run = self.init("b")
        status, out = self.sh("run", run, "--iterations", 2)
        self.assertEqual(status, 0, out)
        for name in ("it00", "it01"):
            m = json.loads((run / f"models/{name}.json").read_text())
            mlp.check(m)
            self.assertNotEqual(m["sets"], json.loads((run / "models/start.json").read_text())["sets"])
        self.assertEqual([r["iteration"] for r in self.table_of(run, "log.csv")], ["0", "1"])
        self.assertEqual(self.table_of(run, "log.csv")[1]["seeds"], "2000000-2000049 2010000-2010049")


POD = r'''#!/usr/bin/env bash
# a pod-block.sh that runs the job here, in a directory of its own
set -e
echo "$@" >"$FAKE/pod-args"
hours=$1; shift
while (($#)); do case $1 in --job) job=$2;; --file) file=$2;; --out) out=$2;; esac; shift 2; done
pod=$FAKE/pod; mkdir "$pod"; cp "$job" "$file" "$pod"
status=0
(cd "$pod" && env -u BOT_TUNE bash ./job-loop.sh 2 >job.log 2>&1) || status=$?
mkdir -p "$out"; cp -r "$pod/out/." "$out"
exit $status
'''


STRICT = ["--gate-seeds", "200", "--gate-percent", "54", "--gate-older", "2", "--gate-older-percent", "50", "--gate-random", "2"]


class StrictGate(WithLoop):
    """#199: 400 games against the champion (54%) and against each of up to
    two older champions (50%), with random moves. The fake gives a candidate
    its points in order: the first 400 games are against the champion, the
    next 400 against the latest older one, and so on."""

    def gate_rows(self, run):
        with open(run / "gates.csv") as f:
            return [(r["champion"], r["points"], r["older"], r["older_points"], r["promoted"]) for r in csv.DictReader(f)]

    def test_init_and_the_gates(self):
        run = self.d / "strict"
        self.assertEqual(self.sh("init", run, "--games", "50", "--chunk", "10", *STRICT)[0], 0)
        conf = json.loads((run / "config.json").read_text())
        self.assertEqual({k: conf[k] for k in ("gate_seeds", "gate_percent", "gate_older", "gate_older_percent", "gate_random")},
                         {"gate_seeds": 200, "gate_percent": 54, "gate_older": 2, "gate_older_percent": 50, "gate_random": 2})
        self.script([216, [216, 200], [216, 200, 199], [216, 200, 200], [400, 400, 400], [215, 400, 400]], [0] * 40)
        status, out = self.sh("run", run, "--iterations", 6)
        self.assertEqual(status, 0, out)
        self.assertEqual(self.gate_rows(run), [
            ("start", "216", "", "", "1"),                    # 54% is enough, no older one yet
            ("it00", "216", "start", "200", "1"),             # from the start of the run, no cycle needed
            ("it01", "216", "it00;start", "200;199", "0"),    # below 50% against one older champion
            ("it01", "216", "it00;start", "200;200", "1"),
            ("it03", "400", "it01;it00", "400;400", "1"),     # at most two, the latest first
            ("it04", "215", "it03;it01", "400;400", "0"),     # below 54% against the champion
        ])
        self.assertIn("gate 216/400 against it01 and 200/400 against the older it00, 199/400 against the older start: it01 stays", out)
        gate = self.calls("tournament gates/it04.csv")[0]
        self.assertEqual(gate[2:10], ["--first", "504000", "--seeds", "200", "--random", "2", "--with", "search-learned:10000@models/it04.json"])
        self.assertEqual([Path(x).name for x in gate[11:]], ["it03.json", "it01.json", "it00.json"])
        for c in self.calls("tournament control/"):
            self.assertNotIn("--random", c)
        # a gate file that a cut-off copy lost is played again, all of it
        (run / "gates/it04.csv").unlink()
        status, out = self.sh("run", run, "--iterations", 0)
        self.assertEqual(status, 0, out)
        self.assertEqual(len((run / "gates/it04.csv").read_text().splitlines()), 1 + 3 * 400)
        self.assertIn("--random 2", " ".join(self.calls("tournament gates/it04.csv")[-1]))
        # the points against each older champion are checked, not only their sum
        g = run / "gates.csv"
        g.write_text(g.read_text().replace(",it03;it01,400;400,", ",it03;it01,399;401,"))
        status, out = self.sh("run", run, "--iterations", 0)
        self.assertEqual((status, "400 points against it03, but its table says 399" in out), (1, True), out)

    def test_an_old_run_has_no_random_moves_and_one_older_champion(self):
        self.assertEqual(self.sh("run", self.run_dir, "--iterations", 2)[0], 0)
        conf = json.loads((self.run_dir / "config.json").read_text())
        self.assertFalse(set(loop.GATE_KEYS) & set(conf))
        self.assertTrue(all("--random" not in c for c in self.calls("tournament")))
        self.assertEqual([r[2] for r in self.gate_rows(self.run_dir)], ["", ""])

    def test_a_new_run_gets_the_stricter_gate(self):
        """G6: the decision of #199 (X3) made it the default of init."""
        for run, args in ((self.d / "lin", []), (self.d / "mlp", ["--model", "mlp", "--variant", "a"])):
            self.assertEqual(self.sh("init", run, *args)[0], 0)
            conf = json.loads((run / "config.json").read_text())
            self.assertEqual({k: conf[k] for k in ("gate_seeds", "gate_percent", "gate_older", "gate_older_percent", "gate_random")},
                             {"gate_seeds": 200, "gate_percent": 54, "gate_older": 2, "gate_older_percent": 50, "gate_random": 2})

    def test_bad_gate_settings(self):
        for bad in (["--gate-percent", "0"], ["--gate-percent", "101"], ["--gate-older", "-1"], ["--gate-older-percent", "0"], ["--gate-random", "-1"]):
            status, out = self.sh("init", self.d / "bad", *bad)
            self.assertEqual(status, 1, (bad, out))
            self.assertFalse((self.d / "bad" / "config.json").exists())

    def test_a_replay_gates_the_models_of_another_run(self):
        self.assertEqual(self.sh("run", self.run_dir, "--iterations", 5)[0], 0)
        before = {f: f.read_bytes() for f in self.run_dir.rglob("*") if f.is_file() and "work" not in f.parts}
        selfplay = len(self.calls("selfplay"))
        dst = self.d / "replay"
        self.script([216, [216, 200], [216, 200, 199], [216, 200, 200], [400, 400, 400]], [0] * 40)
        status, out = self.sh("replay", dst, "--from", self.run_dir, "--last", 2, *STRICT)
        self.assertEqual(status, 0, out)
        conf = json.loads((dst / "config.json").read_text())
        self.assertEqual((conf["replay_of"], conf["gate_older"], conf["games"]), (str(self.run_dir), 2, 50))
        self.assertEqual(len(self.gate_rows(dst)), 3)
        status, out = self.sh("replay", dst)  # on to the source's last candidate
        self.assertEqual(status, 0, out)
        self.assertIn("replayed to it04: the champion is it04", out)
        self.assertEqual([r[:3] + r[4:] for r in self.gate_rows(dst)],
                         [("start", "216", "", "1"), ("it00", "216", "start", "1"), ("it01", "216", "it00;start", "0"), ("it01", "216", "it00;start", "1"), ("it03", "400", "it01;it00", "1")])
        for i in range(5):
            name = f"models/it{i:02d}.json"
            self.assertEqual((dst / name).read_bytes(), (self.run_dir / name).read_bytes())
        self.assertEqual(len(self.calls("selfplay")), selfplay)  # nothing is played or trained again
        after = {f: f.read_bytes() for f in self.run_dir.rglob("*") if f.is_file() and "work" not in f.parts}
        self.assertEqual(after, before)  # the source is not touched
        # control matches: any model the replay gated, once each
        self.assertEqual(self.sh("control", dst, "it02")[0], 0)  # never a champion here
        self.assertEqual(self.sh("control", dst, "it01")[0], 0)  # older than the last control
        status, out = self.sh("control", dst, "it02")
        self.assertEqual((status, "has its control match" in out), (1, True), out)
        (dst / "models/it03.json").unlink()
        self.assertEqual(self.sh("control", dst, "it03", "--check")[0], 0)
        self.assertFalse((dst / "models/it03.json").exists())  # a check writes nothing
        for cmd in (["run"], ["selfplay", "0"], ["train", "0"], ["set", "--nodes", "5"]):
            status, out = self.sh(cmd[0], dst, *cmd[1:])
            self.assertEqual((status, "is a replay" in out), (1, True), (cmd, out))
        status, out = self.sh("replay", dst, "--gate-percent", "60")
        self.assertEqual((status, "set the first time" in out), (1, True), out)
        status, out = self.sh("replay", self.run_dir)
        self.assertEqual((status, "is not a replay" in out), (1, True), out)
        status, out = self.sh("replay", self.d / "again", "--from", dst)
        self.assertEqual((status, "is a replay itself" in out), (1, True), out)


class Pod(WithLoop):
    """pod-loop.sh and job-loop.sh, with the wheel of numpy that the pod gets
    (the first run fetches it from PyPI)."""

    def setUp(self):
        super().setUp()
        # a copy, in which pod-block.sh is the fake and bot-tune counts as static
        self.root = self.d / "root"
        shutil.copytree(HERE, self.root / "learn", ignore=shutil.ignore_patterns("runs", "__pycache__"))
        ref = Path(loop.REFERENCE)
        (self.root / ref).mkdir(parents=True)
        for f in loop.DEFAULTS["reference"]:
            shutil.copy(loop.ROOT / f, self.root / f)
        (self.root / "learn/pod-block.sh").write_text(POD)

    def pod(self, *args):
        p = subprocess.run([str(self.root / "learn/pod-loop.sh"), *map(str, args)], env=self.env, capture_output=True, text=True, timeout=300)
        return p.returncode, p.stdout + p.stderr

    def test_a_block_runs_the_loop_and_brings_the_run_back(self):
        self.sh("run", self.run_dir, "--iterations", 1)
        status, out = self.pod("0.5", "R9", self.run_dir, "run", "--iterations", "2")
        log = (self.d / "pod/job.log").read_text() if (self.d / "pod/job.log").exists() else ""
        self.assertEqual(status, 0, out + log)
        self.assertEqual(len(self.table("gates.csv")), 3)
        self.assertIn("numpy 2.1.3", log)
        self.assertIn("--hours 0.35", (self.d / "pod/bundle/args").read_text().replace("\n", " "))
        self.assertTrue((self.d / "pod-args").read_text().startswith("0.5 --block R9 --type cpu3c-16-32 --job "))
        self.assertFalse((self.d / "pod/bundle/learn/runpod-hours.csv").exists())
        # a second block needs another name
        self.assertEqual(self.pod("0.5", "R9", self.run_dir)[0], 2)

    def test_what_a_failed_block_did_is_kept(self):
        (self.d / "fail").write_text("1000")
        self.sh("init", self.d / "other", "--start", "e08", "--games", "20", "--chunk", "10")
        status, _ = self.pod("0.5", "R9", self.d / "other", "selfplay", "0-2")
        self.assertEqual(status, 1)
        self.assertIn("chunks were not played", (self.d / "other/loop.log").read_text())

    def test_a_signal_still_ends_the_block_and_merges(self):
        (self.d / "slow").write_text("")
        pod = self.root / "learn/pod-block.sh"
        # as the real one: on TERM it stops the job and brings what there is
        pod.write_text(POD.replace("status=0\n", "status=0\ntrap 'pkill -TERM -f \"$pod/bundle\"' TERM\n").replace(">job.log 2>&1) || status=$?", ">job.log 2>&1) & while ! wait; do :; done; status=143"))
        p = subprocess.Popen([str(self.root / "learn/pod-loop.sh"), "0.5", "R9", str(self.run_dir)], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        while not (self.d / "calls").exists() or not self.calls("selfplay"):
            time.sleep(0.05)
        p.send_signal(signal.SIGTERM)
        out, _ = p.communicate(timeout=30)
        self.assertEqual(p.returncode, 143, out)
        self.assertIn("the results are in", out)
        self.assertIn("self-play of start", (self.run_dir / "loop.log").read_text())

    def test_bad_use(self):
        for d, args in ((self.d / "e08", ["run"]), (self.run_dir, ["control", "it07"]), (self.run_dir, ["selfplay", "0-2"])):
            if not d.exists():
                self.sh("init", d, "--start", "e08")
            self.assertEqual(self.pod("0.5", "R9", d, *args)[0], 1, args)
        self.assertEqual(self.pod("0.4", "R9", self.run_dir)[0], 2)
        self.assertEqual(self.pod("1", "R9", self.d)[0], 2)
        self.assertFalse((self.d / "pod-args").exists())


if __name__ == "__main__":
    unittest.main()
