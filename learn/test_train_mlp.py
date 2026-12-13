#!/usr/bin/env python3
"""Tests of learn/train_mlp.py (E34-S02, #163). Needs torch, which CI does not
install, so it is skipped there and wherever torch is missing; run it with a
python that has torch:

    python3 learn/test_train_mlp.py
"""

import contextlib
import csv
import gzip
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import numpy as np

import mlp

try:
    import torch

    import train_mlp
except ImportError:  # no torch: every test here is skipped
    torch = train_mlp = None

NAMES = mlp.FEATURES


def rows_file(path, rows):
    with gzip.open(path, "wt") as f:
        f.write("seed,ply,side,seal," + ",".join(NAMES) + ",result\n")
        for r in rows:
            f.write(",".join(map(str, r)) + "\n")


def make_rows(seeds, seed=1, per_game=20, states=(0, 1, 2, 3)):
    """Results from a linear part and an interaction no linear model has."""
    rng = np.random.default_rng(seed)
    out = []
    for sd in seeds:
        for ply in range(per_game):
            s = states[rng.integers(len(states))]
            x = rng.integers(0, 10, len(NAMES))
            z = [0.5, 1.5, -1.0, 0.0][s] + 0.2 * x[3] - 0.3 * x[10] + (2.0 if (x[0] > 4) == (x[1] > 4) else -2.0)
            out.append([int(sd), ply, 1, s, *map(int, x), int(rng.random() < 1 / (1 + np.exp(-z)))])
    return out


@unittest.skipIf(torch is None, "torch is not installed (learn/requirements.txt, MLP stage only)")
class TrainMlp(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = Path(self.tmp.name)
        self.start("zero")

    def tearDown(self):
        self.tmp.cleanup()

    def start(self, variant, hidden=64, layers=1, name="start"):
        self.start_model = mlp.start(variant, hidden, layers, 0, 0.0)
        (self.d / f"{name}.json").write_text(json.dumps(self.start_model))
        return self.d / f"{name}.json"

    def data(self, first=1000000, n=300, **kw):
        rows = make_rows(range(first, first + n), **kw)
        rows_file(self.d / "a.csv.gz", rows)
        return rows

    def run_train(self, *files, variant="a", start="start", name="m", iteration=4):
        out, err = io.StringIO(), io.StringIO()
        args = ["--iteration", str(iteration), "--out", str(self.d / f"{name}.json"), "--log", str(self.d / f"{name}.csv")]
        args += ["--variant", variant, "--start", str(self.d / f"{start}.json"), *map(str, files)]
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            status = train_mlp.main(args)
        return status, err.getvalue()

    def model(self, name="m"):
        return json.loads((self.d / f"{name}.json").read_text())

    def arrays(self, rows):
        a = np.array(rows, dtype=np.float64)
        return a[:, 3].astype(np.int64), a[:, 4:-1], a[:, -1]

    def test_the_file_is_a_format_2_model(self):
        self.data()
        self.assertEqual(self.run_train(self.d / "a.csv.gz"), (0, ""))
        m = self.model()
        layers = mlp.check(m)
        self.assertEqual((m["format"], m["features"]), (2, NAMES))
        self.assertEqual([w.shape for w, _ in layers], [(64, 19), (1, 64)])
        self.assertEqual(m["training"]["iteration"], 4)
        self.assertEqual(m["training"]["seeds"], "1000000-1000299")

    def test_the_fold_gives_the_torch_logits(self):
        rows = self.data()
        start = self.start_model
        seal, x, y = self.arrays(sorted(rows, key=lambda r: r[0]))
        held = train_mlp.train.held_out(np.array(sorted(r[0] for r in rows)))
        model, epoch = train_mlp.fit(start, seal, x, y, held, 4, 10.0)
        self.assertGreater(epoch, 0)
        with torch.no_grad():
            want = model(torch.tensor(seal), torch.tensor(x, dtype=torch.float64)).numpy()
        self.assertGreater(np.abs(want).max(), 0.5)  # it learnt something
        sets, layers = model.export(round_to=False)
        exact = {"format": 2, "features": NAMES, "sets": sets, "layers": layers}
        self.assertLess(np.abs(mlp.logits(exact, seal, x) - want).max(), 1e-9)
        # rounded to ten digits, as written
        sets, layers = model.export()
        self.assertLess(np.abs(mlp.logits(dict(exact, sets=sets, layers=layers), seal, x) - want).max(), 1e-6)
        # also on positions the data never had (every feature, wider ranges)
        s2, x2 = mlp.sample_rows(200, 7)
        with torch.no_grad():
            want2 = model(torch.tensor(s2), torch.tensor(x2, dtype=torch.float64)).numpy()
        self.assertLess(np.abs(mlp.logits(exact, s2, x2) - want2).max(), 1e-9)

    def test_the_network_learns_what_the_linear_part_cannot(self):
        self.data(n=600)
        self.run_train(self.d / "a.csv.gz")
        with open(self.d / "m.csv") as f:
            (line,) = csv.DictReader(f)
        self.assertLess(float(line["held_log_loss"]), 0.6)
        self.assertGreater(float(line["norm_hidden"]), 0)
        out = np.array(self.model()["layers"][-1]["weights"])
        self.assertGreater(np.abs(out).max(), 0)

    def test_two_runs_give_the_same_bytes(self):
        rows = self.data()
        self.run_train(self.d / "a.csv.gz")
        # the rows split over files in another order
        rows_file(self.d / "z.csv.gz", rows[:3000])
        rows_file(self.d / "y.csv.gz", rows[3000:])
        self.run_train(self.d / "z.csv.gz", self.d / "y.csv.gz", name="n")
        self.assertEqual((self.d / "m.json").read_bytes(), (self.d / "n.json").read_bytes())
        self.assertEqual((self.d / "m.csv").read_bytes(), (self.d / "n.csv").read_bytes())
        # another iteration is another seed
        self.run_train(self.d / "a.csv.gz", name="o", iteration=5)
        self.assertNotEqual(self.model()["layers"], self.model("o")["layers"])

    def test_the_log_line(self):
        rows = self.data()
        for _ in range(2):  # a second fit of the same iteration replaces its line
            self.run_train(self.d / "a.csv.gz")
        with open(self.d / "m.csv") as f:
            (line,) = csv.DictReader(f)
        self.assertEqual(list(line), train_mlp.train.LOG_HEADER + ["epoch", "norm_hidden"])
        self.assertEqual((line["iteration"], line["games"], line["rows"], line["l2"]), ("4", "300", "6000", "10"))
        self.assertEqual([int(line[f"rows_{s}"]) for s in mlp.STATES], [sum(r[3] == k for r in rows) for k in range(4)])
        self.assertTrue(1 <= int(line["epoch"]) <= 30)
        self.assertAlmostEqual(float(line["held_log_loss"]), self.model()["training"]["log_loss"], 5)
        # a linear log is not an MLP log
        (self.d / "lin.csv").write_text(",".join(train_mlp.train.LOG_HEADER) + "\n")
        status, err = self.run_train(self.d / "a.csv.gz", name="lin")
        self.assertEqual((status, "not an MLP training log" in err), (1, True), err)

    def test_seeds_outside_the_variant_are_refused(self):
        for variant, seeds in (("a", [100000, 349999, 999999, 1400000, 1500000, 2000000, 3001]), ("b", [1000000, 2400000, 2500000])):
            for sd in seeds:
                with self.subTest(variant=variant, seed=sd):
                    first = train_mlp.seed_range(variant)[0]
                    rows_file(self.d / "a.csv.gz", make_rows([first, sd]))
                    status, err = self.run_train(self.d / "a.csv.gz", variant=variant)
                    self.assertEqual(status, 1)
                    self.assertIn("outside the training range", err)
                    self.assertFalse((self.d / "m.json").exists())
        self.assertEqual(train_mlp.seed_range("a"), (1000000, 1399999))
        self.assertEqual(train_mlp.seed_range("b"), (2000000, 2399999))
        rows_file(self.d / "a.csv.gz", make_rows([2000000, 2399999]))
        self.assertEqual(self.run_train(self.d / "a.csv.gz", variant="b")[0], 0)

    def test_a_start_with_output_0_scores_its_linear_part(self):
        start = self.start("g3")
        seal, x = mlp.sample_rows(200, 1)
        sets = self.start_model["sets"]
        bias = np.array([sets[s]["bias"] for s in mlp.STATES])
        weights = np.array([sets[s]["weights"] for s in mlp.STATES])
        linear = bias[seal] + np.einsum("ij,ij->i", weights[seal], x.astype(np.float64))  # as mlp.logits sums it
        self.assertTrue((mlp.logits(self.start_model, seal, x) == linear).all())  # the network adds exactly 0
        self.assertGreater(np.abs(linear).max(), 1)  # G3 is not zero
        # and the fit's own start (epoch 0) is that model on the rows it fits
        rows = self.data(n=100)
        s, xs, _ = self.arrays(rows)
        model = train_mlp.Model(self.start_model, [64], s, xs, 4)
        with torch.no_grad():
            z = model(torch.tensor(s), torch.tensor(xs, dtype=torch.float64)).numpy()
        self.assertLess(np.abs(z - mlp.logits(self.start_model, s, xs)).max(), 1e-9)
        self.assertEqual(start.name, "start.json")

    def test_a_state_without_rows_keeps_the_start_set(self):
        self.start("g3")
        self.data(states=(0, 1, 2))
        self.assertEqual(self.run_train(self.d / "a.csv.gz")[0], 0)
        self.assertEqual(self.model()["sets"]["both"], self.start_model["sets"]["both"])
        self.assertNotEqual(self.model()["sets"]["own"], self.start_model["sets"]["own"])
        with open(self.d / "m.csv") as f:
            (line,) = csv.DictReader(f)
        self.assertEqual(line["norm_both"], "")

    def test_two_hidden_layers_from_the_start(self):
        self.start("zero", hidden=32, layers=2)
        self.data()
        self.assertEqual(self.run_train(self.d / "a.csv.gz")[0], 0)
        self.assertEqual([w.shape for w, _ in mlp.check(self.model())], [(32, 19), (32, 32), (1, 32)])

    def test_bad_starts_are_refused(self):
        self.data()
        (self.d / "lin.json").write_text(json.dumps(dict(self.start_model, format=1)))
        status, err = self.run_train(self.d / "a.csv.gz", start="lin")
        self.assertEqual((status, "format" in err), (1, True), err)


if __name__ == "__main__":
    unittest.main()
