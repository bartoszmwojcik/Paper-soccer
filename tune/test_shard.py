#!/usr/bin/env python3
"""Tests of tune/shard-run.py (E50-S04, #280) with a fake offload: no workers needed.

  python3 tune/test_shard.py
"""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import textwrap
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("shard_run", os.path.join(HERE, "shard-run.py"))
sr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sr)

# A stand-in for offload: `hosts` prints FAKE_HOSTS; a run executes the command in --dir.
# Host "flaky" loses power on its first job (exit 75, nothing back); "busy" refuses every
# job like offload does when --where names a host without free cores; "broken" fails always.
FAKE_OFFLOAD = textwrap.dedent("""\
    #!/usr/bin/env python3
    import os, subprocess, sys
    a = sys.argv[1:]
    if a == ["hosts"]:
        print("prodesk1     local  cpu free 3.0/4  psi 1%  mem avail 13.3G")
        print(os.environ["FAKE_HOSTS"].replace(";", "\\n"))
        sys.exit(0)
    i = a.index("--"); opts, cmd = a[:i], a[i + 1:]
    where = opts[opts.index("--where") + 1]; d = opts[opts.index("--dir") + 1]
    assert "--no-fallback" in opts
    state = os.environ["FAKE_STATE"]
    with open(os.path.join(state, "calls"), "a") as f:
        f.write(where + " " + " ".join(cmd) + "\\n")
    if where == "busy":
        sys.exit("offload: busy cannot take the job: busy: free cpu 1.0 < 3")
    if where == "flaky" and not os.path.exists(os.path.join(state, "flaky-hit")):
        open(os.path.join(state, "flaky-hit"), "w").close()
        print("offload: flaky lost mains power after 1s", file=sys.stderr)
        print("offload: finished on flaky in 1s, exit 75", file=sys.stderr)
        sys.exit(75)
    code = 3 if where == "broken" else subprocess.call(cmd, cwd=d)
    print(f"offload: finished on {where} in 1s, exit {code}; results in {d}", file=sys.stderr)
    sys.exit(code)
""")

# A stand-in for `bot-tune tournament OUT --first S --seeds N`: two games per seed, a time
# column that differs on every run.
FAKE_TOUR = textwrap.dedent("""\
    #!/usr/bin/env python3
    import random, sys
    out, first, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    with open(out, "w") as f:
        f.write("a,b,seed,winner,moves,a_ms_total,b_ms_list\\n")
        for s in range(first, first + n):
            for a, b in (("x", "y"), ("y", "x")):
                w = a if (s * 7 + len(a + b) + (a == "x")) % 3 else b
                f.write(f"{a},{b},{s},{w},{s % 13 + 20},{random.randint(1, 9999)},{random.randint(1, 99)} 1\\n")
""")

# A stand-in for a positions-list subcommand: one output line per input line.
FAKE_BOOK = textwrap.dedent("""\
    #!/usr/bin/env python3
    import sys
    out, src = sys.argv[1], sys.argv[2]
    lines = open(src).read().splitlines()
    with open(out, "w") as f:
        f.write("position,move\\n")
        for l in lines[1:]:
            f.write(f"{l},m{len(l)}\\n")
""")


def slurp(path):
    with open(path) as f:
        return f.read()


def write_exe(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, 0o755)


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.job = os.path.join(t, "job")
        self.state = os.path.join(t, "state")
        os.makedirs(self.job)
        os.makedirs(self.state)
        self.offload = os.path.join(t, "fake-offload")
        write_exe(self.offload, FAKE_OFFLOAD)
        write_exe(os.path.join(self.job, "tour"), FAKE_TOUR)
        write_exe(os.path.join(self.job, "book"), FAKE_BOOK)

    def tearDown(self):
        self.tmp.cleanup()

    def run_shard(self, hosts, *args):
        env = dict(os.environ, FAKE_HOSTS=";".join(hosts), FAKE_STATE=self.state)
        argv = [sys.executable, os.path.join(HERE, "shard-run.py"), self.job, "--offload", self.offload,
                "--stagger", "0", "--poll", "0.02", "--cooldown", "0.05"] + list(args)
        r = subprocess.run(argv, capture_output=True, text=True, env=env)
        manifest = os.path.join(self.job, "manifest.json")
        m = json.loads(slurp(manifest)) if os.path.exists(manifest) else None
        return r, m


def host(name, free, total=4):
    return f"{name:12} AC     cpu free {free}/{total} (load 0.0/{total})  mem free 4.0G  disk 1G  glibc 2.39  tools -  jobs 0"


TOUR = ["--", "./tour", "{out}", "{first}", "{count}"]


class Split(unittest.TestCase):
    def test_split_range(self):
        self.assertEqual(sr.split_range(30001, 7, 3), [(30001, 3), (30004, 2), (30006, 2)])
        self.assertEqual(sr.split_range(1, 2, 5), [(1, 1), (2, 1)])
        pieces = sr.split_range(5, 1000, 9)
        self.assertEqual(sum(c for _, c in pieces), 1000)
        self.assertEqual([f for f, _ in pieces][1:], [f + c for f, c in pieces][:-1])

    def test_hosts_and_slots(self):
        text = "\n".join(["prodesk1     local  cpu free 3.0/4  psi 1%  mem avail 13.3G",
                          host("hp-g6", "6.8", 7), host("prodesk2", "4.0"), host("prodesk4", "3.0", 3),
                          "prodesk3     DOWN   timeout", host("small", "2.9")])
        free = sr.parse_hosts(text)
        self.assertEqual(free, {"hp-g6": 6.8, "prodesk2": 4.0, "prodesk4": 3.0, "small": 2.9})
        self.assertEqual(sr.host_slots(free, 3, 0), {"hp-g6": 2, "prodesk2": 1, "prodesk4": 1})
        self.assertEqual(sr.host_slots(free, 3, 1, {"hp-g6", "prodesk2"}), {"hp-g6": 1, "prodesk2": 1})
        # sized by core counts, a host busy at the start keeps its slots
        self.assertEqual(sr.host_slots(sr.parse_hosts(text, total=True), 3, 0), {"hp-g6": 2, "prodesk2": 1, "prodesk4": 1, "small": 1})

    def test_trailer(self):
        self.assertEqual(sr.trailer("x\noffload: finished on hp-g6 in 1h02m, exit 0; results in /a\n"), ("hp-g6", 0))
        self.assertEqual(sr.trailer("offload: finished on local in 3s, exit 75"), ("local", 75))
        self.assertEqual(sr.trailer("nothing"), (None, None))


class Run(Base):
    def test_sharded_equals_unsharded(self):
        r, m = self.run_shard([host("h1", "6.0", 6), host("h2", "3.0")], "--seeds", "30001", "7", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(m["shards"]), 3)  # auto: h1 2 slots of 3, h2 1
        self.assertEqual([s["range"] for s in m["shards"]], [[30001, 30003], [30004, 30005], [30006, 30007]])
        self.assertEqual(sorted(s["host"] for s in m["shards"]), ["h1", "h1", "h2"])
        subprocess.run([os.path.join(self.job, "tour"), os.path.join(self.state, "whole.csv"), "30001", "7"], check=True)
        merged = os.path.join(self.job, "merged.csv")
        same, msg = sr.compare_csv(merged, os.path.join(self.state, "whole.csv"))
        self.assertTrue(same, msg)
        rows = slurp(merged).splitlines()
        self.assertEqual(rows[0], "a,b,seed,winner,moves,a_ms_total,b_ms_list")
        self.assertEqual([int(x.split(",")[2]) for x in rows[1:]], sorted(int(x.split(",")[2]) for x in rows[1:]))
        self.assertEqual(len(rows), 15)
        self.assertEqual(m["merged"]["sha256"], sr.sha256(merged))
        for s in m["shards"]:
            self.assertEqual(s["binary"], "tour")
            self.assertEqual(s["binary_sha256"], sr.sha256(os.path.join(self.job, "tour")))
            self.assertEqual(s["outputs"][0]["sha256"], sr.sha256(os.path.join(self.job, s["outputs"][0]["file"])))
        # with the time columns kept the two runs differ
        self.assertFalse(sr.compare_csv(merged, os.path.join(self.state, "whole.csv"), drop="")[0])

    def test_spreads_over_hosts_while_staggered(self):
        # a host that just got a job is skipped for --stagger s, so the next shard goes to
        # another free host at once instead of queueing behind it
        r, m = self.run_shard([host("h1", "6.0", 6), host("h2", "3.0")], "--seeds", "30001", "3",
                              "--stagger", "1", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([s["host"] for s in m["shards"]], ["h1", "h2", "h1"])

    def test_lost_host_is_rerun_elsewhere(self):
        r, m = self.run_shard([host("flaky", "3.0"), host("good", "3.0")], "--seeds", "30001", "4", "--shards", "2", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        retried = [s for s in m["shards"] if s["retried"]]
        self.assertEqual(len(retried), 1)
        s = retried[0]
        self.assertEqual(s["hosts"], ["flaky", "good"])
        self.assertEqual([a["exit"] for a in s["attempts"]], [75, 0])
        self.assertIn("lost mains power", s["attempts"][0]["note"])
        self.assertTrue(m["complete"])
        self.assertEqual(len(slurp(os.path.join(self.job, "merged.csv")).splitlines()), 9)

    def test_refusal_is_not_a_failure(self):
        r, m = self.run_shard([host("busy", "4.0"), host("good", "3.0")], "--seeds", "30001", "4", "--shards", "2",
                              "--retries", "0", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(all(s["host"] == "good" for s in m["shards"]))
        self.assertTrue(any("refused" in a.get("note", "") for s in m["shards"] for a in s["attempts"]))

    def test_gives_up_after_retries(self):
        r, m = self.run_shard([host("broken", "3.0")], "--seeds", "30001", "2", "--shards", "1", "--retries", "1", *TOUR)
        self.assertEqual(r.returncode, 1)
        self.assertFalse(m["complete"])
        self.assertIsNone(m["merged"])
        self.assertEqual([a["exit"] for a in m["shards"][0]["attempts"]], [3, 3])
        self.assertFalse(os.path.exists(os.path.join(self.job, "merged.csv")))

    def test_lines_split_with_header(self):
        with open(os.path.join(self.job, "pos.csv"), "w") as f:
            f.write("position\n" + "".join(f"p{i}\n" for i in range(1, 11)))
        r, m = self.run_shard([host("h1", "6.0", 6), host("h2", "3.0")], "--lines", "pos.csv", "--header", "1",
                              "--merge", "csv", "--out", "book-{shard}.csv", "--",
                              "./book", "{out}", "{lines}")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([s["range"] for s in m["shards"]], [[1, 4], [5, 7], [8, 10]])
        lines = slurp(os.path.join(self.job, "merged.csv")).splitlines()
        self.assertEqual(lines, ["position,move"] + [f"p{i},m{len('p%d' % i)}" for i in range(1, 11)])
        first = slurp(os.path.join(self.job, "shards", "01", "pos.csv"))
        self.assertEqual(first, "position\np1\np2\np3\np4\n")

    def test_resume_refuses_another_split(self):
        r, _ = self.run_shard([host("h1", "3.0")], "--seeds", "30001", "2", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        r, _ = self.run_shard([host("h1", "3.0")], "--seeds", "30001", "4", *TOUR)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("was split for", r.stderr)
        r, m = self.run_shard([host("h1", "3.0")], "--seeds", "30001", "2", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_resume_keeps_finished_shards(self):
        # a shard that finished is not played again on a rerun (book-entries cannot resume)
        r, m1 = self.run_shard([host("h1", "6.0", 6)], "--seeds", "30001", "4", "--shards", "2", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        calls = slurp(os.path.join(self.state, "calls")).splitlines()
        r, m2 = self.run_shard([host("h1", "6.0", 6)], "--seeds", "30001", "4", "--shards", "2", *TOUR)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(slurp(os.path.join(self.state, "calls")).splitlines(), calls)
        self.assertIn("already done", r.stderr + r.stdout)
        self.assertEqual(m1["merged"]["sha256"], m2["merged"]["sha256"])

    def test_concat_merge(self):
        d = self.state
        for i, t in enumerate(["a\n", "b\nc\n"]):
            with open(os.path.join(d, f"{i}.txt"), "w") as f:
                f.write(t)
        sr.merge_files([os.path.join(d, "0.txt"), os.path.join(d, "1.txt")], "concat", os.path.join(d, "m"))
        self.assertEqual(slurp(os.path.join(d, "m")), "a\nb\nc\n")


if __name__ == "__main__":
    unittest.main()
