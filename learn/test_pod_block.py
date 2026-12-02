#!/usr/bin/env python3
"""Tests of learn/pod-block.sh against a fake RunPod: no network, no money.

curl, ssh and rsync are replaced by stubs on PATH. Not part of CI (the spec's
Q3 keeps CI to Haskell and web); run it after changing pod-block.sh:

    python3 learn/test_pod_block.py
"""

import csv
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
SECRET = "rp-test-secret-key"
HEADER = "block,start,end,pod_type,usd_per_h,hours\n"

CURL = r'''#!/usr/bin/env python3
import fcntl, json, os, sys
root = os.environ["FAKE"]
body = json.load(sys.stdin)
hdr = open(sys.argv[sys.argv.index("-H") + 1][1:]).read()
assert hdr == "Authorization: Bearer %s\n" % "rp-test-secret-key", hdr
lock = open(root + "/lock", "w"); fcntl.flock(lock, fcntl.LOCK_EX)
st = json.load(open(root + "/state.json")); mode = st["mode"]
open(root + "/calls.log", "a").write(json.dumps({"argv": sys.argv[1:], "body": body}) + "\n")
q, v = body["query"], body["variables"]
def out(x): json.dump(st, open(root + "/state.json", "w")); print(json.dumps(x)); sys.exit(0)
if "podTerminate" in q:
    if mode != "immortal": st["pods"] = [p for p in st["pods"] if p["id"] != v["i"]["podId"]]
    out({"data": {"podTerminate": None}})
if "podFindAndDeployOnDemand" in q or "deployCpuPod" in q:
    if mode == "nostock" or (mode == "anyonly" and "dataCenterId" in v["i"]):
        out({"errors": [{"message": "no instances available"}], "data": {"pod": None}})
    st["pods"].append({"id": "pod1", "name": v["i"]["name"]})
    if mode == "lostcreate": json.dump(st, open(root + "/state.json", "w")); sys.exit(28)
    out({"data": {"pod": {"id": "pod1", "costPerHr": 9.0 if mode == "dear" else 0.5, "vcpuCount": 16, "memoryInGb": 32, "machine": {"dataCenterId": "EU-RO-1"}}}})
if "runtime" in q:
    out({"data": {"pod": {"runtime": {"ports": [{"ip": "10.0.0.1", "isIpPublic": True, "privatePort": 22, "publicPort": 2222}]}}}})
if "myself" in q:
    out({"data": {"myself": {"clientBalance": st["balance"], "pods": st["pods"]}}})
out({"errors": [{"message": "unexpected"}]})
'''
SSH = r'''#!/usr/bin/env python3
import os, sys
if "done" in sys.argv[-1] and "cat" in sys.argv[-1]:
    f = os.environ["FAKE"] + "/jobstatus"
    print(open(f).read() if os.path.exists(f) else "", end="")
'''
RSYNC = r'''#!/usr/bin/env python3
import os, sys
open(os.environ["FAKE"] + "/rsync.log", "a").write(" ".join(sys.argv[1:]) + "\n")
if sys.argv[-2].endswith("/out/"): open(sys.argv[-1] + "/result.txt", "w").write("pulled")
'''


class PodBlock(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.d = self.tmp.name
        os.mkdir(d + "/bin")
        for name, text in (("curl", CURL), ("ssh", SSH), ("rsync", RSYNC)):
            with open(f"{d}/bin/{name}", "w") as f:
                f.write(text)
            os.chmod(f"{d}/bin/{name}", 0o755)
        for name, text in (("key", SECRET + "\n"), ("sshkey", "private"), ("sshkey.pub", "ssh-ed25519 AAAA pod"), ("job.sh", "true"), ("ledger.csv", HEADER)):
            with open(f"{d}/{name}", "w") as f:
                f.write(text)
        os.chmod(d + "/key", 0o600)
        self.env = dict(os.environ, PATH=d + "/bin:" + os.environ["PATH"], FAKE=d, RUNPOD_KEY_FILE=d + "/key", RUNPOD_SSH_KEY=d + "/sshkey", RUNPOD_LEDGER=d + "/ledger.csv", POLL="1", RETRY="0.05", SSH_WAIT="20")

    def tearDown(self):
        subprocess.run(["pkill", "-f", "--", f"--watchdog ps-learn-T{os.getpid()}-"], check=False)
        self.tmp.cleanup()

    def start(self, mode="ok", hours="0.5", status="0", balance=15, pods=(), kind="gpu-3090"):
        with open(self.d + "/state.json", "w") as f:
            json.dump({"mode": mode, "balance": balance, "pods": list(pods)}, f)
        if status is not None:
            with open(self.d + "/jobstatus", "w") as f:
                f.write(status)
        cmd = [HERE + "/pod-block.sh", hours, "--block", f"T{os.getpid()}", "--type", kind, "--job", self.d + "/job.sh", "--out", self.d + "/out"]
        return subprocess.Popen(cmd, env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def run_block(self, **kw):
        p = self.start(**kw)
        text, _ = p.communicate(timeout=60)
        self.assertNotIn(SECRET, text)
        return p.returncode, text

    def calls(self):
        try:
            with open(self.d + "/calls.log") as f:
                return [json.loads(x) for x in f]
        except FileNotFoundError:
            return []

    def creates(self):
        return [c["body"]["variables"]["i"] for c in self.calls() if "eploy" in c["body"]["query"]]

    def pods(self):
        with open(self.d + "/state.json") as f:
            return json.load(f)["pods"]

    def ledger(self):
        with open(self.d + "/ledger.csv") as f:
            return list(csv.DictReader(f))

    def test_refuses_over_budget_before_any_call(self):
        with open(self.d + "/ledger.csv", "a") as f:
            f.write("R1,a,b,gpu-3090,0.5,29.6\n")
        code, text = self.run_block(hours="0.5")
        self.assertEqual(code, 3, text)
        self.assertEqual(self.calls(), [])
        self.assertEqual(len(self.ledger()), 1)

    def test_a_crashed_block_counts_in_full(self):
        with open(self.d + "/ledger.csv", "a") as f:
            f.write("R1,a,,gpu-3090,0.5,30\n")
        self.assertEqual(self.run_block(hours="0.1")[0], 3)

    def test_refuses_zero_hours_low_balance_and_leftover_pods(self):
        self.assertEqual(self.run_block(hours="0")[0], 3)
        self.assertEqual(self.run_block(balance=0.1)[0], 1)
        self.assertEqual(self.run_block(pods=[{"id": "x", "name": "ps-learn-old-1"}])[0], 1)
        self.assertEqual(self.creates(), [])
        self.assertEqual([p["id"] for p in self.pods()], ["x"])

    def test_a_block_runs_pulls_and_ends(self):
        t0 = time.time()
        code, text = self.run_block()
        self.assertEqual(code, 0, text)
        self.assertEqual(self.pods(), [])
        (c,) = self.creates()
        end = datetime.strptime(c["terminateAfter"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp()
        self.assertAlmostEqual(end - t0, 0.5 * 3600 + 15 * 60, delta=10)
        # the switch on the pod: HOURS + 15 min after the start
        m = re.fullmatch(r"bash -c '\(sleep (\d+); while :; do runpodctl remove pod \$RUNPOD_POD_ID; sleep 20; done\) >/dev/null 2>&1 & exec /start.sh'", c["dockerArgs"])
        self.assertIsNotNone(m, c["dockerArgs"])
        self.assertAlmostEqual(int(m[1]), 0.5 * 3600 + 15 * 60, delta=10)
        self.assertGreaterEqual(c["minVcpuCount"], 16)
        self.assertEqual([e["key"] for e in c["env"]], ["PUBLIC_KEY"])
        self.assertTrue(os.path.exists(self.d + "/out/result.txt"))
        (row,) = self.ledger()
        self.assertTrue(row["end"])
        self.assertEqual(row["usd_per_h"], "0.5")
        self.assertLess(float(row["hours"]), 0.02)
        for c in self.calls():
            self.assertNotIn(SECRET, json.dumps(c))

    def test_cpu_pod_and_fallback_outside_the_eu(self):
        code, text = self.run_block(mode="anyonly", kind="cpu3c-16-32")
        self.assertEqual(code, 0, text)
        self.assertEqual(self.creates()[-1]["instanceId"], "cpu3c-16-32")
        self.assertNotIn("dataCenterId", self.creates()[-1])

    def test_no_stock_costs_nothing(self):
        code, _ = self.run_block(mode="nostock")
        self.assertEqual(code, 1)
        self.assertEqual(float(self.ledger()[0]["hours"]), 0)

    def test_a_failed_job_still_ends_the_pod(self):
        code, text = self.run_block(status="7")
        self.assertEqual(code, 1)
        self.assertIn("status 7", text)
        self.assertEqual(self.pods(), [])

    def test_a_lost_create_is_found_by_name_and_ended(self):
        self.assertEqual(self.run_block(mode="lostcreate")[0], 1)
        self.assertEqual(self.pods(), [])
        self.assertEqual(len(self.creates()), 1)
        self.assertGreater(float(self.ledger()[0]["hours"]), 0)

    def test_a_dear_pod_is_ended_at_once(self):
        self.assertEqual(self.run_block(mode="dear")[0], 1)
        self.assertEqual(self.pods(), [])

    def test_an_unconfirmed_end_keeps_the_reservation_and_shouts(self):
        code, text = self.run_block(mode="immortal")
        self.assertEqual(code, 1)
        self.assertIn("CHECK THE ACCOUNT", text)
        self.assertEqual((self.ledger()[0]["end"], self.ledger()[0]["hours"]), ("", "0.5"))

    def wait_for_job(self):
        end = time.time() + 20
        while time.time() < end and not os.path.exists(self.d + "/out/result.txt"):
            time.sleep(0.1)
        self.assertEqual(len(self.pods()), 1)

    def test_a_signal_ends_the_pod(self):
        p = self.start(status=None)
        self.wait_for_job()
        p.send_signal(signal.SIGTERM)
        p.communicate(timeout=30)
        self.assertEqual(self.pods(), [])
        self.assertTrue(self.ledger()[0]["end"])

    def test_the_time_limit_ends_the_pod(self):
        code, text = self.run_block(hours="0.01", status=None)
        self.assertEqual(code, 1)
        self.assertIn("did not finish", text)
        self.assertEqual(self.pods(), [])

    def test_the_watchdog_ends_the_pod_after_a_kill(self):
        # SIGKILL: no cleanup runs; 0.01 h = 36 s
        p = self.start(hours="0.01", status=None)
        self.wait_for_job()
        p.kill()
        p.wait()
        self.assertEqual(len(self.pods()), 1)
        end = time.time() + 60
        while time.time() < end and self.pods():
            time.sleep(1)
        self.assertEqual(self.pods(), [])
        self.assertEqual(self.ledger()[0]["hours"], "0.01")


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], "-v"])
