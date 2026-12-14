#!/usr/bin/env python3
"""The learning loop: self-play, train, gate, control match (E31-S01, #137;
spec .ai/specs/2026-12-01-learned-eval-bot.md, S3, T3, L1-L5). Called through
learn/loop.sh.

    loop.sh init RUN [--start zero|e08] [--games G] [--nodes N] ...
    loop.sh init RUN --model mlp --variant a|b [--games G] ...   an MLP run (E34)
    loop.sh run RUN [--iterations K] [--hours H]
    loop.sh selfplay RUN FIRST-LAST     only the data of these iterations
    loop.sh train RUN I                 only the fit on the window ending at I
    loop.sh control RUN MODEL           only the control match, MODEL as it03
    loop.sh set RUN [--nodes N] [--games G] [--random R]   from the next iteration on
    loop.sh replay RUN --from SOURCE [--last I] [gate options]   gates only (#199)
    loop.sh status RUN

RUN is a directory, learn/runs/<name>. In git (T3): config.json (settings,
fixed at init, and the changes made with `set`), models/ (start.json, it00.json, ...), log.csv (train.py),
gates.csv and gates/, control.csv and control/ (games and the Elo reports), probes.csv,
loop.log. Not in git: data/ (the self-play rows) and work/. Missing data is
played again from the models and the seeds, which gives the same rows.

One iteration i (L1, L2): the champion plays `games` self-play games, train.py
fits the last `window` iterations, and the candidate plays the champion on
`gate_seeds` fresh seeds, both colours, at the self-play budget. With
`gate_percent` of the points or more it becomes the champion. In a run made
before #199 (50 seeds, 55%, no gate_older key): once a control match has put a champion below an
older one, the gates from then on also play the predecessor of the champion,
and the candidate must not lose that match: beating B, which beats A, says
nothing when A beats the candidate (the spec's self-play cycles).

The gate is set at init (#199, the spec's L2 addendum): --gate-seeds and
--gate-percent, --gate-older K (from the start of the run, the gate also plays
the K champions before the current one, the latest first, "start" included,
and the candidate needs --gate-older-percent, default 50, against each), and
--gate-random R (R random moves in gate games). A run whose config lacks
gate_older keeps the older champion after a cycle as above; one without
gate_random plays its gates without random moves. Since the decision of #199
(X3) init writes the stricter gate: 200 seeds at 54%, two older champions at
50%, 2 random moves. Runs made before keep 50 seeds at 55% in their config. gates.csv lists every older
champion of a gate and its points, joined by ";".

`replay` makes RUN a copy of SOURCE's settings with a gate of its own (given
the first time, with --from) and gates SOURCE's candidates in their order,
copying their models: no self-play, no training, SOURCE untouched. Its
champions follow SOURCE's only up to the first gate that decides otherwise;
after that it ranks SOURCE's models. `control` on a replay takes any of its
models, once each.

After every second new champion, and at the end
of `run` when the champion has no control match yet, the champion meets the
panel at 200 000 nodes on the control seeds 3001-3030 (L3), and `bot-tune elo`
puts it on the reference scale.

Style probes (E47, #240): the config key `probes` (default ["ab-retreat:4"]
since E47; a run whose config lacks it plays none) names bots that also play
the champion in each control match, on the same seeds, both colours, at the
same settings, but into control/NAME-probes.csv, which the Elo fit never
reads: the 5-bot Elo and control.csv stay as they were. probes.csv has each
probe's points, games and wins; control/NAME-probes-won.csv has, for each game
a probe won, its length, how it ended and where the ball was (`bot-tune
endings`: the game replayed from its levels and seed). A probe joins the panel
only by a separate decision, after a tournament fit has placed it.

`run` stops (L4) after three control matches in a row without a gain, after
iteration 39 (the seeds end there, S3), after --iterations K, or when another
iteration and a control match no longer fit in --hours H. A gain is an Elo
above the upper end of the 95% interval of the last champion that gained; the
first control match always counts as one. So slow progress adds up instead of
being missed.

Everything is resumable: run the same command again. What is done is read from
the files, an interrupted self-play chunk or match goes on where it was.

Machines (L5, D5): a JSON list, learn/machines.json or --machines FILE:

    [{"host": "local", "cores": 3},
     {"host": "user@prodesk2", "cores": 4, "dir": "ps-learn"}]

Self-play is cut into chunks of `chunk` seeds, one single-threaded process
each, and every core of every machine takes the next chunk. The chunks do not
depend on the machines, so neither does the data. A remote machine needs ssh
without a password, rsync and flock ("dir" is relative to the home there), and gets the binary and the model by
rsync; use a static binary (learn/build-static.sh) when its libraries differ.
Training and matches run here, on the cores of the "local" entry.

An MLP run (E34-S02, #163; the spec's E34 addendum T4-T8, V1-V5): init
--model mlp --variant a|b. Its start.json is `mlp.py start zero` (a) or
`mlp.py start g3` (b); train_mlp.py fits it, under $MLP_PYTHON (a python with
torch) when that is set. Its training and gate seeds carry the variant's
offset (V3: a 1000000 + 10000 i + j and 1500000 + 1000 i + j, b 2000000 and
2500000), its self-play 4 random moves (V4), and its control panel adds
search-learned-g3:200000 and ab-trap:4 (V5). Variant (a) must score 0 on the
fixture positions before it runs (V1); variant (b) starts from G3's weights
(D25), so the zero-weights rule of a linear run does not hold for it.

bot-tune is --bot-tune FILE, else $BOT_TUNE, else the one cabal built.
"""

from __future__ import annotations

import argparse
import csv
import fcntl
import hashlib
import json
import math
import os
import queue
import re
import shlex
import signal
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent

# S3: the seeds of training, gates and control matches never meet.
TRAIN_FIRST, TRAIN_STEP, ITERATIONS = 100000, 10000, 40
GATE_FIRST, GATE_STEP = 500000, 1000
CONTROL_FIRST, CONTROL_SEEDS = 3001, 30
CONTROLS_WITHOUT_GAIN = 3  # L4
CONTROL_EVERY = 2  # L3: every second new champion

REFERENCE = ".ai/specs/research/2026-11-30-bot-tournament/"
DEFAULTS = {
    "nodes": 10000,
    "games": 5000,
    "random": 2,
    "window": 3,
    "l2": 10.0,
    "chunk": 25,  # small, so that 32 cores end an iteration together
    "gate_seeds": 200,  # #199 (G6): 50 and 55 before, still those of a run made then
    "gate_percent": 54,
    "control_nodes": 200000,
    "panel": ["search-access:200000", "search:200000", "ab-guard:4"],
    "anchor": "ab-guard:4",
    "reference": [REFERENCE + "round1.csv", REFERENCE + "round2.csv"],
    # the same bot under its name in the tournament files, so its games there count
    "same_as": {"search:200000": "strong"},
    # E47 (#240): style probes, played in each control match but kept out of
    # the Elo fit; a run whose config lacks the key plays none
    "probes": ["ab-retreat:4"],
}
# E34 (V3-V5): an MLP run, config "model": "mlp" (a linear run has no "model")
MLP_SEEDS = {"a": (1000000, 1500000), "b": (2000000, 2500000)}  # first training, first gate seed
MLP_START = {"a": "zero", "b": "g3"}  # mlp.py start
MLP_DEFAULTS = {"random": 4, "panel": DEFAULTS["panel"] + ["search-learned-g3:200000", "ab-trap:4"]}
CHANGES = ["nodes", "games", "random"]  # what `set` may change between iterations
# #199, the gate's own keys, fixed at init. A run whose config lacks one keeps
# today's gate: no older key, the older champion only after a cycle (cycle_seen)
# and 50% against it; no random key, no random moves in gate games.
GATE_KEYS = {"gate_older": None, "gate_older_percent": 50, "gate_random": 0}
# what init writes since the #199 decision (G6, X3): the stricter gate
NEW_GATE = {"gate_older": 2, "gate_older_percent": 50, "gate_random": 2}
# older and older_points list every older champion of a gate and its points,
# joined by ";": one or none in an old run, so its files read the same
GATES_HEADER = ["iteration", "candidate", "champion", "points", "games", "older", "older_points", "promoted"]
CONTROL_HEADER = ["iteration", "model", "points", "games", "elo", "elo_low", "elo_high", "gain"]
# E47 (#240): one row per probe of a control match; the points and the wins are
# the probe's own (a game cut off is half to each)
PROBES_HEADER = ["iteration", "model", "probe", "probe_points", "games", "probe_won"]


class LoopError(Exception):
    pass


# Seeds (S3) ---------------------------------------------------------------------------


def training_seeds(i: int, games: int, base: int = TRAIN_FIRST) -> range:
    """The training seeds of iteration i. Nothing else chooses training seeds,
    and these cannot reach the gate, measurement or control seeds. `base` is
    an MLP variant's (V3)."""
    if not (0 <= i < ITERATIONS and 1 <= games <= TRAIN_STEP):
        raise LoopError(f"iteration {i} with {games} games: the seeds allow iterations 0-{ITERATIONS - 1} of at most {TRAIN_STEP} games (S3)")
    first = base + TRAIN_STEP * i
    return range(first, first + games)


def gate_seeds(i: int, seeds: int, base: int = GATE_FIRST) -> range:
    if not (0 <= i < ITERATIONS and 1 <= seeds <= GATE_STEP):
        raise LoopError(f"gate {i} with {seeds} seeds is outside the gate seeds (S3)")
    first = base + GATE_STEP * i
    return range(first, first + seeds)


def seed_bases(conf: dict) -> tuple[int, int]:
    """(first training seed, first gate seed) of a run: S3, or V3 for an MLP run."""
    return MLP_SEEDS[conf["variant"]] if conf.get("model") == "mlp" else (TRAIN_FIRST, GATE_FIRST)


# Decisions ----------------------------------------------------------------------------


def gate_rule(conf: dict) -> dict:
    """The gate keys of a run's config, today's gate for those it lacks."""
    return {k: conf.get(k, v) for k, v in GATE_KEYS.items()}


def promoted(points: float, games: int, percent: float) -> bool:
    """L2: the candidate needs `percent` of the points, exactly that is enough."""
    return 100 * points >= percent * games


def is_gain(elo: float, controls: list[dict]) -> bool:
    """L4: above the interval of the last champion that gained."""
    ref = [c for c in controls if c["gain"] == "1"]
    return not ref or elo > float(ref[-1]["elo_high"])


def stalled(controls: list[dict]) -> bool:
    last = controls[-CONTROLS_WITHOUT_GAIN:]
    return len(last) == CONTROLS_WITHOUT_GAIN and all(c["gain"] == "0" for c in last)


def control_due(gates: list[dict], controls: list[dict]) -> bool:
    """L3: CONTROL_EVERY new champions since the last control match."""
    since = int(controls[-1]["iteration"]) if controls else -1
    return sum(g["promoted"] == "1" and int(g["iteration"]) > since for g in gates) >= CONTROL_EVERY


def cycle_seen(controls: list[dict], before: int) -> bool:
    """Whether a control match of an iteration before this one put a champion
    below an older one."""
    # in iteration order: a replay may play its control matches in any order
    ordered = sorted(controls, key=lambda c: int(c["iteration"]))
    elos = [float(c["elo"]) for c in ordered if int(c["iteration"]) < before]
    return any(b < max(elos[:k]) for k, b in enumerate(elos) if k)


# Files --------------------------------------------------------------------------------


def read_csv(path: Path, header: list[str]) -> list[dict]:
    if not path.exists():
        return []
    with open(path, newline="") as f:
        rows = csv.DictReader(f)
        out = list(rows)
        if rows.fieldnames != header:
            raise LoopError(f"{path}: unexpected header")
    return out


def add_row(path: Path, header: list[str], row: list) -> None:
    """Through a rename, so the file is always whole."""
    rows = [[r[h] for h in header] for r in read_csv(path, header)]
    write_atomic(path, "".join(",".join(map(str, r)) + "\n" for r in [header, *rows, row]))


def put_rows(path: Path, header: list[str], model: str, rows: list[list]) -> None:
    """A model's rows in place of those it had (a control match played again
    after a kill writes them once), through a rename."""
    kept = [[r[h] for h in header] for r in read_csv(path, header) if r["model"] != model]
    write_atomic(path, "".join(",".join(map(str, r)) + "\n" for r in [header, *kept, *rows]))


def write_atomic(path: Path, text: str) -> None:
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(text)
    os.replace(tmp, path)


def mend(path: Path) -> None:
    """Cut a last line that was not finished (a kill, or a copy made while
    the match ran): bot-tune refuses to extend such a file."""
    if path.exists():
        data = path.read_bytes()
        if data and not data.endswith(b"\n"):
            path.write_bytes(data[: data.rfind(b"\n") + 1])


def points_of(path: Path, ident: str, opponent: str | None = None) -> tuple[float, int]:
    """(points, games) of a level in a tournament file; a game cut off is half."""
    points, games = 0.0, 0
    if not path.exists():
        return points, games
    with open(path, newline="") as f:
        for r in csv.DictReader(f):
            if ident in (r["a"], r["b"]) and opponent in (None, r["a"], r["b"]):
                games += 1
                points += 1.0 if r["winner"] == ident else 0.5 if r["winner"] == "none" else 0.0
    return points, games


def elo_of(report: str, ident: str) -> tuple[float, float, float]:
    """(Elo, low, high) of a level in the report of `bot-tune elo`."""
    num = r"([+-]?\d+(?:\.\d+)?)"
    m = re.search(rf"^\| \d+ \| `{re.escape(ident)}` \| {num} \| {num} … {num} \|", report, re.M)
    if not m:
        raise LoopError(f"no Elo of {ident} in the report of bot-tune elo")
    return float(m[1]), float(m[2]), float(m[3])


# Processes ----------------------------------------------------------------------------


class Processes:
    """Every child process, so that the end of the loop ends them too."""

    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.live: set[subprocess.Popen] = set()
        self.closed = False

    def run(self, cmd: list[str], log: Path | None = None, **kw) -> tuple[int, str]:
        """(exit status, output); with a log the output goes there instead."""
        out = open(log, "ab") if log else subprocess.PIPE
        try:
            with self.lock:
                if self.closed:
                    raise LoopError("the loop is ending")
                p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT, **kw)
                self.live.add(p)
            try:
                text = p.communicate()[0]
            except BaseException:  # a signal: the child must not outlive the loop
                p.terminate()
                p.wait()
                raise
            finally:
                with self.lock:
                    self.live.discard(p)
        finally:
            if log:
                out.close()
        return p.returncode, (text or b"").decode(errors="replace")

    def close(self) -> None:
        with self.lock:
            self.closed = True
            for p in self.live:
                p.terminate()


ENV = dict(os.environ, LC_ALL="C.UTF-8")  # the Elo report is UTF-8, a pod may have no locale
LEFTOVER_S = 3600  # how long a match waits for a bot-tune left over from a killed loop
LOCKED = 75  # flock's status when another process holds the chunk


class Machine:
    def __init__(self, entry: dict) -> None:
        self.host = entry["host"]
        self.cores = int(entry["cores"])
        self.dir = entry.get("dir", "ps-learn")
        self.local = self.host == "local"
        if self.cores < 1 or not re.fullmatch(r"[A-Za-z0-9_./-]+", self.dir) or self.host.startswith("-"):
            raise LoopError(f"bad machine {entry}")


def read_machines(path: Path) -> list[Machine]:
    try:
        machines = [Machine(e) for e in json.loads(path.read_text())]
    except (OSError, KeyError, TypeError, ValueError) as e:
        raise LoopError(f"{path}: not a list of machines ({e!r})") from e
    if sum(m.local for m in machines) != 1:
        raise LoopError(f'{path}: exactly one machine must be "local", it trains and plays the matches')
    return machines


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()[:12]


# The loop -----------------------------------------------------------------------------


class Loop:
    def __init__(self, run: Path, bot_tune: str | None, machines: Path, work: Path | None) -> None:
        self.run = run.resolve()
        self.conf = json.loads((self.run / "config.json").read_text())
        missing = set(DEFAULTS) - set(self.conf) - {"probes"}  # E47: a run made before has none
        if missing:
            raise LoopError(f"{run}/config.json lacks {sorted(missing)}")
        self.mlp = self.conf.get("model", "linear") == "mlp"
        if self.conf.get("model", "linear") not in ("linear", "mlp") or (self.mlp and self.conf.get("variant") not in MLP_SEEDS):
            raise LoopError(f"{run}/config.json: model {self.conf.get('model')!r}, variant {self.conf.get('variant')!r}")
        self.train_first, self.gate_first = seed_bases(self.conf)
        self.source = replay_source(self.conf)
        self.bot_tune = find_bot_tune(bot_tune)
        self.machines = read_machines(machines)
        self.cores = next(m.cores for m in self.machines if m.local)
        self.work = (work or self.run / "work").resolve()
        self.procs = Processes()
        for d in ("models", "gates", "control", "data"):
            (self.run / d).mkdir(exist_ok=True)
        self.work.mkdir(parents=True, exist_ok=True)

    def say(self, text: str) -> None:
        line = f"{datetime.now(timezone.utc):%Y-%m-%dT%H:%M:%SZ} {text}"
        print(line, flush=True)
        with open(self.run / "loop.log", "a") as f:
            f.write(line + "\n")

    # state, all of it from the files
    def gates(self) -> list[dict]:
        rows = read_csv(self.run / "gates.csv", GATES_HEADER)
        if [int(r["iteration"]) for r in rows] != list(range(len(rows))):
            raise LoopError("gates.csv does not hold the iterations 0, 1, 2, ...")
        return rows

    def at(self, i: int) -> dict:
        """The settings of an iteration: those of init, with the changes since."""
        conf = dict(self.conf)
        for c in self.conf.get("changes", []):
            if c["from"] <= i:
                conf.update({k: v for k, v in c.items() if k != "from"})
        return conf

    def controls(self) -> list[dict]:
        return read_csv(self.run / "control.csv", CONTROL_HEADER)

    def probes(self, model: str | None = None) -> list[dict]:
        return [r for r in read_csv(self.run / "probes.csv", PROBES_HEADER) if model in (None, r["model"])]

    def champion(self, before: int | None = None) -> str:
        """The champion before an iteration's gate (default: now)."""
        won = [g["candidate"] for g in self.gates()[:before] if g["promoted"] == "1"]
        return won[-1] if won else "start"

    def older_champions(self, i: int) -> list[str]:
        """The champions before the current one of iteration i's gate, the
        latest first, that the gate also plays: at most `gate_older` of them
        from the start of a run that has the key, else (today's gate) the one
        before the current champion once a control match saw a cycle."""
        won = ["start"] + [g["candidate"] for g in self.gates()[:i] if g["promoted"] == "1"]
        before = won[-2::-1]
        n = gate_rule(self.conf)["gate_older"]
        if n is None:
            return before[:1] if cycle_seen(self.controls(), i) else []
        return before[:n]

    def model(self, name: str) -> Path:
        return self.run / "models" / f"{name}.json"

    def level(self, name: str, nodes: int) -> str:
        """The level id, with a path inside the run directory, where the
        matches run: the same id wherever the directory is."""
        return f"search-learned:{nodes}@models/{name}.json"

    # L1: self-play
    def selfplay(self, i: int) -> list[Path]:
        seeds = training_seeds(i, self.at(i)["games"], self.train_first)
        out = self.run / "data" / name_of(i)
        out.mkdir(exist_ok=True)
        size = self.conf["chunk"]
        chunks = [(seeds[k], len(seeds[k : k + size]), out / f"{k // size:03d}.csv.gz") for k in range(0, len(seeds), size)]
        if all(c[2].exists() for c in chunks):
            return [c[2] for c in chunks]
        champion = self.champion(before=i)
        self.say(f"{name_of(i)}: self-play of {champion}, {sum(not c[2].exists() for c in chunks)} of {len(chunks)} chunks to play, seeds {seeds[0]}-{seeds[-1]}")
        t0 = time.monotonic()
        errors: list[str] = []
        # again when a machine failed after the others had run out of chunks
        for _ in range(3):
            left = [c for c in chunks if not c[2].exists()]
            if not left:
                break
            self.play_chunks(i, self.model(champion), left, errors)
        left = [c[2].name for c in chunks if not c[2].exists()]
        if left:
            raise LoopError(f"{name_of(i)}: {len(left)} chunks were not played: {'; '.join(errors[-3:])}")
        self.say(f"{name_of(i)}: self-play done in {time.monotonic() - t0:.0f} s")
        return [c[2] for c in chunks]

    def play_chunks(self, i: int, model: Path, chunks: list, errors: list[str]) -> None:
        todo: queue.Queue = queue.Queue()
        for c in chunks:
            todo.put(c)
        threads = []
        for m in self.machines:
            try:
                tools = self.prepare(m, model)
            except LoopError as e:
                self.say(f"{m.host}: {e}")
                errors.append(f"{m.host}: {e}")
                continue
            for _ in range(min(m.cores, len(chunks))):
                threads.append(threading.Thread(target=self.slot, args=(m, tools, i, todo, errors), daemon=True))
        for t in threads:
            t.start()
        for t in threads:
            while t.is_alive():
                t.join(1)

    def prepare(self, m: Machine, model: Path) -> tuple[str, str]:
        """The binary and the model as paths on the machine."""
        if m.local:
            return self.bot_tune, str(model)
        tools = []
        for path in (Path(self.bot_tune), model):
            there = f"{m.dir}/{path.stem}-{digest(path)}{path.suffix}"
            for cmd in (["ssh", "-o", "BatchMode=yes", m.host, f"mkdir -p {m.dir}"], ["rsync", "-a", str(path), f"{m.host}:{there}"]):
                status, text = self.procs.run(cmd)
                if status:
                    raise LoopError(f"{cmd[0]} failed: {text.strip()[-300:]}")
            tools.append(there)
        return tools[0], tools[1]

    def slot(self, m: Machine, tools: tuple[str, str], i: int, todo: queue.Queue, errors: list[str]) -> None:
        """One core: play chunks until none is left. Three failures in a row
        end the slot and give its chunk back to the others."""
        while True:
            try:
                chunk = todo.get_nowait()
            except queue.Empty:
                return
            for attempt in range(3):
                try:
                    error = self.play_chunk(m, tools, i, chunk)
                except Exception as e:  # any error ends this slot, never the chunk
                    error = repr(e)
                if error is None:
                    break
                if self.procs.closed:
                    return
                errors.append(f"{m.host}: {error}")
                self.say(f"{m.host}: chunk {chunk[2].name} failed: {error}")
                time.sleep(float(os.environ.get("LOOP_RETRY", 10)))
            else:
                todo.put(chunk)
                return

    def play_chunk(self, m: Machine, tools: tuple[str, str], i: int, chunk: tuple[int, int, Path]) -> str | None:
        first, games, final = chunk
        name = f"{name_of(i)}-{final.name}"
        here = self.work / name
        base = str(here) if m.local else f"{m.dir}/{self.run.name}-{name}"
        c = self.at(i)
        # flock: a process left over from an earlier loop may still be on this chunk
        cmd = ["flock", "-F", "-w", "900", "-E", str(LOCKED), base + ".lock", tools[0], "selfplay", base, "--model", tools[1]]
        cmd += ["--nodes", str(c["nodes"]), "--random", str(c["random"]), "--first", str(first), "--seeds", str(games), "+RTS", "-N1", "-A64m"]
        rest = [base, base + ".index.csv"]
        if m.local:
            status, text = self.procs.run(cmd, env=ENV)
        else:
            status, text = self.procs.run(["ssh", "-o", "BatchMode=yes", "-o", "ServerAliveInterval=15", m.host, shlex.join(cmd)])
        if status:
            # a chunk that cannot be continued is played again from its start
            if not self.procs.closed and status > 0 and status != LOCKED:
                if m.local:
                    for f in rest:
                        Path(f).unlink(missing_ok=True)
                elif status != 255:  # 255: ssh itself failed
                    self.procs.run(["ssh", "-o", "BatchMode=yes", m.host, shlex.join(["rm", "-f", *rest])])
            return f"status {status}: {text.strip()[-300:]}"
        if not m.local:
            status, text = self.procs.run(["rsync", "-a", f"{m.host}:{base}", str(here)])
            if status:
                return f"rsync: {text.strip()[-300:]}"
            self.procs.run(["ssh", "-o", "BatchMode=yes", m.host, shlex.join(["rm", "-f", *rest, base + ".lock"])])
        os.replace(here, final)
        for f in (str(here) + ".index.csv", str(here) + ".lock"):
            Path(f).unlink(missing_ok=True)
        return None

    # T1
    def train(self, i: int) -> str:
        name = name_of(i)
        if self.model(name).exists():
            return name
        if self.source:  # a replay: the candidate is the source run's model
            made = self.source / "models" / f"{name}.json"
            if not made.exists():
                raise LoopError(f"{self.source} has no model {name}")
            tmp = self.model(name).with_suffix(".tmp")
            tmp.write_bytes(made.read_bytes())
            os.replace(tmp, self.model(name))
            return name
        data = [str(f) for j in range(max(0, i - self.conf["window"] + 1), i + 1) for f in self.selfplay(j)]
        if self.mlp:  # T6: every fit starts from the start model
            cmd = [os.environ.get("MLP_PYTHON") or sys.executable, str(HERE / "train_mlp.py"), "--iteration", str(i), "--out", str(self.model(name)), "--log", str(self.run / "log.csv")]
            cmd += ["--variant", self.conf["variant"], "--l2", str(self.conf["l2"]), "--start", str(self.model("start")), *data]
        else:
            cmd = [sys.executable, str(HERE / "train.py"), "--iteration", str(i), "--out", str(self.model(name)), "--log", str(self.run / "log.csv")]
            cmd += ["--l2", str(self.conf["l2"]), "--prev", str(self.model(self.champion(before=i))), *data]
        status, text = self.procs.run(cmd)
        if status:
            raise LoopError(f"{name}: training failed: {text.strip()[-500:]}")
        self.say(f"{name}: trained: {text.strip()}")
        return name

    def tournament(self, out: str, first: int, seeds: int, levels: list[str], random: int = 0) -> None:
        """levels[0] against each of the others, both colours, resumable;
        `random` complete random moves after the seeded opening."""
        stem = Path(out).parent.name + "-" + Path(out).stem
        # bot-tune inherits the lock, so one left over from a killed loop keeps it
        # until it ends, and two never write the same file
        with open(self.work / (stem + ".lock"), "w") as lock:
            self.wait_for(lock, out)
            self.play_match(out, stem, first, seeds, levels, lock.fileno(), random)

    def wait_for(self, lock, out: str) -> None:
        for k in range(LEFTOVER_S):
            try:
                return fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except OSError:
                if k == 0:
                    self.say(f"{out}: waiting for a bot-tune that is still playing it")
                time.sleep(1)
        raise LoopError(f"{out}: another bot-tune is still playing it after {LEFTOVER_S} s")

    def play_match(self, out: str, stem: str, first: int, seeds: int, levels: list[str], lock: int, random: int = 0) -> None:
        mend(self.run / out)
        cmd = [self.bot_tune, "tournament", out, "--first", str(first), "--seeds", str(seeds)]
        cmd += ["--random", str(random)] if random else []  # none: the command of an old run
        cmd += ["--with", levels[0], *levels]
        log = self.work / (stem + ".log")
        status, _ = self.procs.run([*cmd, "+RTS", f"-N{self.cores}", "-A64m"], log=log, cwd=self.run, env=ENV, pass_fds=(lock,))
        if status:
            raise LoopError(f"{out}: bot-tune tournament failed, see {log}")

    # L2
    def gate(self, i: int, candidate: str) -> None:
        """L2, and #199: the candidate needs gate_percent against the champion
        and gate_older_percent against each older champion it plays."""
        champion = self.champion()
        rule = gate_rule(self.conf)
        seeds = gate_seeds(i, self.conf["gate_seeds"], self.gate_first)
        older = self.older_champions(i)
        a, b, *c = (self.level(n, self.at(i)["nodes"]) for n in (candidate, champion, *older))
        out = f"gates/{name_of(i)}.csv"
        self.tournament(out, seeds[0], len(seeds), [a, b, *c], rule["gate_random"])
        points, games = points_of(self.run / out, a, b)
        back = [points_of(self.run / out, a, o) for o in c]
        if any(n != 2 * len(seeds) for n in [games, *(n for _, n in back)]):
            raise LoopError(f"{out}: {games} and {[n for _, n in back]} games instead of {2 * len(seeds)}")
        won = promoted(points, games, self.conf["gate_percent"]) and all(promoted(p, n, rule["gate_older_percent"]) for p, n in back)
        add_row(self.run / "gates.csv", GATES_HEADER, [i, candidate, champion, f"{points:g}", games, ";".join(older), ";".join(f"{p:g}" for p, _ in back), int(won)])
        also = "".join(f"{' and' if k == 0 else ','} {p:g}/{n} against the older {o}" for k, (o, (p, n)) in enumerate(zip(older, back)))
        self.say(f"{name_of(i)}: gate {points:g}/{games} against {champion}{also}: {'the new champion' if won else champion + ' stays'}")

    # L3
    def control(self, name: str) -> dict:
        i = iteration_of(name)
        self.check_control(name)
        if self.source:
            self.train(i)  # the model from the source, when the replay lacks it
        controls = self.controls()
        c = self.conf
        me = self.level(name, c["control_nodes"])
        out = f"control/{name}.csv"
        self.say(f"{name}: control match against {', '.join(c['panel'])}")
        t0 = time.monotonic()
        self.tournament(out, CONTROL_FIRST, CONTROL_SEEDS, [me, *c["panel"]])
        points, games = points_of(self.run / out, me)
        if games != 2 * CONTROL_SEEDS * len(c["panel"]):
            raise LoopError(f"{out}: {games} games instead of {2 * CONTROL_SEEDS * len(c['panel'])}")
        self.probe(i, name, me, c.get("probes", []))
        files = [str(ROOT / f) for f in c["reference"]]
        for r in [*(r["model"] for r in controls), name]:
            rows = (self.run / f"control/{r}.csv").read_text()
            for ident, same in c["same_as"].items():
                rows = re.sub(rf"(?<=[,\n]){re.escape(ident)}(?=,)", same, rows)
            copy = self.work / f"elo-{r}.csv"
            copy.write_text(rows)
            files.append(str(copy))
        status, report = self.procs.run([self.bot_tune, "elo", *files, "--anchor", c["anchor"]], env=ENV)
        if status:
            raise LoopError(f"bot-tune elo failed: {report.strip()[-500:]}")
        elo, low, high = elo_of(report, me)
        write_atomic(self.run / f"control/{name}-elo.md", report.replace(str(ROOT) + "/", "").replace(str(self.work) + "/", ""))
        gain = is_gain(elo, controls)
        add_row(self.run / "control.csv", CONTROL_HEADER, [i, name, f"{points:g}", games, f"{elo:g}", f"{low:g}", f"{high:g}", int(gain)])
        each = ", ".join("{:g}/{} against {}".format(*points_of(self.run / out, me, p), p) for p in c["panel"])
        self.say(f"{name}: control {each}; Elo {elo:+g} ({low:+g} to {high:+g}), {'a gain' if gain else 'no gain'}; {time.monotonic() - t0:.0f} s")
        return self.controls()[-1]

    def probe(self, i: int, name: str, me: str, probes: list[str]) -> None:
        """E47 (#240): the probes play the model on the control seeds, both
        colours, as the panel does, into a file of their own
        (control/NAME-probes.csv), so the Elo fit never reads them. Each game
        a probe won is replayed for how it ended and where the ball was
        (bot-tune endings, control/NAME-probes-won.csv); probes.csv has the
        score."""
        if not probes:
            return
        out = f"control/{name}-probes.csv"
        self.say(f"{name}: probe match against {', '.join(probes)}, reported apart from the Elo")
        self.tournament(out, CONTROL_FIRST, CONTROL_SEEDS, [me, *probes])
        scores = [points_of(self.run / out, me, p) for p in probes]
        if any(n != 2 * CONTROL_SEEDS for _, n in scores):
            raise LoopError(f"{out}: {[n for _, n in scores]} games instead of {2 * CONTROL_SEEDS} a probe")
        wins = self.probe_wins(name, me)
        rows = [[i, name, p, f"{n - points:g}", n, len(wins.get(p, []))] for p, (points, n) in zip(probes, scores)]
        put_rows(self.run / "probes.csv", PROBES_HEADER, name, rows)
        for p, (_, _, _, probe_points, n, won) in zip(probes, rows):
            each = "".join(f"; {w['moves']} moves, {w['end']} at ({w['ball_x']},{w['ball_y']}), {w['loser_rows']} rows from {name}'s goal line" for w in wins.get(p, []))
            self.say(f"{name}: probe {p} {probe_points}/{n}, won {won}{each}")

    def probe_wins(self, name: str, me: str) -> dict[str, list[dict]]:
        """The games of NAME's probe match it lost, replayed: per probe, the
        rows of bot-tune endings (moves, end, ball_x, ball_y, loser_rows)."""
        won = f"control/{name}-probes-won.csv"
        status, text = self.procs.run([self.bot_tune, "endings", won, f"control/{name}-probes.csv", "--loser", me, "+RTS", f"-N{self.cores}"], cwd=self.run, env=ENV)
        if status:
            raise LoopError(f"bot-tune endings failed: {text.strip()[-500:]}")
        out: dict[str, list[dict]] = {}
        with open(self.run / won, newline="") as f:
            for r in csv.DictReader(f):
                out.setdefault(r["winner"], []).append(r)
        return out

    # L1-L4
    def loop(self, iterations: int, hours: float, control_minutes: float) -> str:
        """Runs until something stops it, and says what."""
        self.check_run()
        t0 = time.monotonic()
        self.repair()
        longest, control_s, played = 0.0, control_minutes * 60, 0
        while True:
            if control_due(self.gates(), self.controls()):
                t = time.monotonic()
                self.control(self.champion())
                control_s = time.monotonic() - t
            if stalled(self.controls()):
                why = f"{CONTROLS_WITHOUT_GAIN} control matches in a row without a gain (L4)"
                break
            i = len(self.gates())
            if i >= ITERATIONS:
                why = f"iteration {ITERATIONS - 1} was the last one the seeds allow (S3)"
                break
            if played >= iterations:
                why = f"{iterations} iterations were asked for"
                break
            if time.monotonic() - t0 + longest + control_s > hours * 3600:
                why = f"another iteration and a control match do not fit in {hours:g} h"
                break
            t = time.monotonic()
            self.gate(i, self.train(i))
            longest = max(longest, time.monotonic() - t)
            played += 1
        name = self.champion()
        if name != "start" and all(c["model"] != name for c in self.controls()):
            self.control(name)
        self.say(f"stopped: {why}")
        return why

    # what a command may do, checked before it starts (and before a pod is paid for)
    def from_zero(self) -> bool:
        sets = json.loads(self.model("start").read_text())["sets"].values()
        return not any(s["bias"] or any(s["weights"]) for s in sets)

    def start_scores_zero(self) -> bool:
        """V1: the MLP start model scores 0 on the fixture positions (those of
        `mlp.py fixture`)."""
        import mlp  # numpy: only an MLP run needs it here

        try:
            seal, x = mlp.sample_rows(200, 1)
            return not mlp.logits(json.loads(self.model("start").read_text()), seal, x).any()
        except (mlp.BadModel, KeyError, TypeError) as e:
            raise LoopError(f"models/start.json: {e}") from e

    def gated(self) -> bool:
        """Whether the run plays gates: a loop. Not the sanity check G3."""
        return self.mlp or self.from_zero()

    def check_run(self) -> None:
        if not self.mlp:
            if not self.from_zero():
                raise LoopError("the loop starts from zero weights only (D2)")
            return
        zero = self.start_scores_zero()  # also checks the file is a format 2 model
        if self.conf["variant"] == "a" and not zero:  # (b) starts from G3 (D25)
            raise LoopError("variant a starts from a model that scores 0 everywhere (V1, D2)")

    def check_ahead(self, i: int) -> None:
        """Data is the champion's of its iteration, which is known only after
        the gates before it. A run without gates (G3) has one champion."""
        training_seeds(i, self.at(i)["games"], self.train_first)
        if self.gated() and i > len(self.gates()):
            raise LoopError(f"iteration {i} comes after a gate that was not played yet, so its champion is not known")

    def check_control(self, name: str) -> None:
        i, controls = iteration_of(name), self.controls()
        if self.source and i < len(self.gates()):
            return self.check_replay_control(name, controls)
        if not self.model(name).exists():
            raise LoopError(f"there is no model {name}")
        if controls and i <= int(controls[-1]["iteration"]):
            raise LoopError(f"{name} is not newer than {controls[-1]['model']}, the last control match")
        if self.gated() and not any(int(g["iteration"]) == i and g["promoted"] == "1" for g in self.gates()):
            raise LoopError(f"{name} did not become the champion")

    def check_replay_control(self, name: str, controls: list[dict]) -> None:
        """A replay compares the source's models it gated, champions or not,
        in any order, once each."""
        if any(c["model"] == name for c in controls):
            raise LoopError(f"{name} has its control match")
        if not (self.model(name).exists() or (self.source / "models" / f"{name}.json").exists()):
            raise LoopError(f"there is no model {name}")

    def repair(self) -> None:
        """The tables may name a model or a match that a cut-off copy from a pod
        did not bring. Both can be made again, and must come out the same."""
        for g in self.gates():
            i = int(g["iteration"])
            if not self.model(g["candidate"]).exists():
                self.say(f"{g['candidate']}: the model is missing, training it again")
                self.train(i)
            names = [g["candidate"], g["champion"], *(g["older"].split(";") if g["older"] else [])]
            levels = [self.level(n, self.at(i)["nodes"]) for n in names]
            first = gate_seeds(i, self.conf["gate_seeds"], self.gate_first)[0]
            total = float(g["points"]) + sum(float(p) for p in g["older_points"].split(";") if p)
            row = {"points": f"{total:g}", "games": str(int(g["games"]) * (len(levels) - 1))}
            out = f"gates/{name_of(i)}.csv"
            self.repair_match(out, first, self.conf["gate_seeds"], levels, row, gate_rule(self.conf)["gate_random"])
            back = g["older_points"].split(";") if g["older_points"] else []
            for name, level, said in zip(names[1:], levels[1:], [g["points"], *back]):
                points = points_of(self.run / out, levels[0], level)[0]
                if f"{points:g}" != said:
                    raise LoopError(f"{out}: {points:g} points against {name}, but its table says {said}")
        for c in self.controls():
            me = self.level(c["model"], self.conf["control_nodes"])
            self.repair_match(f"control/{c['model']}.csv", CONTROL_FIRST, CONTROL_SEEDS, [me, *self.conf["panel"]], c)
            probes = self.probes(c["model"])  # none in a control match made before E47
            if probes:
                games = sum(int(r["games"]) for r in probes)
                row = {"points": f"{games - sum(float(r['probe_points']) for r in probes):g}", "games": str(games)}
                self.repair_match(f"control/{c['model']}-probes.csv", CONTROL_FIRST, CONTROL_SEEDS, [me, *(r["probe"] for r in probes)], row)
                if not (self.run / f"control/{c['model']}-probes-won.csv").exists():
                    self.say(f"control/{c['model']}-probes-won.csv is missing, replaying the games again")
                    self.probe_wins(c["model"], me)

    def repair_match(self, out: str, first: int, seeds: int, levels: list[str], row: dict, random: int = 0) -> None:
        mend(self.run / out)
        if points_of(self.run / out, levels[0])[1] != int(row["games"]):
            self.say(f"{out}: games are missing, playing them again")
            self.tournament(out, first, seeds, levels, random)
        points, games = points_of(self.run / out, levels[0])
        if (f"{points:g}", str(games)) != (row["points"], row["games"]):
            raise LoopError(f"{out}: {points:g}/{games}, but its table says {row['points']}/{row['games']}")

    def change(self, changes: dict, check: bool = False) -> None:
        """New settings from the next iteration on. The rows of an iteration
        all come from one setting, so one that has begun keeps its own."""
        i = len(self.gates())
        new = {k: v for k, v in changes.items() if v is not None and v != self.at(i)[k]}
        if not new:
            raise LoopError("nothing to change")
        if any(v < (0 if k == "random" else 1) for k, v in new.items()):
            raise LoopError("every setting must be positive")
        training_seeds(i, new.get("games", 1), self.train_first)
        name = name_of(i)
        begun = [self.model(name), self.run / f"gates/{name}.csv", *(self.run / "data" / name).glob("*"), *self.work.glob(name + "-*")]
        if any(f.exists() for f in begun):
            raise LoopError(f"{name} has begun: finish it with run --iterations 1, or remove its model, gates/{name}.csv, data/{name} and work/{name}-* first")
        if check:
            return
        made = self.conf.setdefault("changes", [])
        if made and made[-1]["from"] == i:
            made[-1].update(new)
        else:
            made.append({"from": i, **new})
        write_atomic(self.run / "config.json", json.dumps(self.conf, indent=2) + "\n")
        self.say(f"{name}: from here on {', '.join(f'{k} {v}' for k, v in new.items())}")

    def replay(self, last: int | None) -> None:
        """Stage 1 of #199: this run's gate on the source run's candidates, in
        their order, up to iteration `last` (default: the source's last). The
        champions differ from the source's once one gate decides otherwise, and
        from then on the replay only ranks the source's models."""
        if not self.source:
            raise LoopError(f"{self.run} is not a replay (loop.sh replay RUN --from SOURCE)")
        made = len(read_csv(self.source / "gates.csv", GATES_HEADER))
        end = made if last is None else last + 1
        if not 0 < end <= made:
            raise LoopError(f"{self.source} has the candidates it00-{name_of(made - 1)}")
        self.repair()
        for i in range(len(self.gates()), end):
            self.gate(i, self.train(i))
        self.say(f"replayed to {name_of(len(self.gates()) - 1)}: the champion is {self.champion()}")

    def status(self) -> None:
        gates, controls = self.gates(), self.controls()
        print(f"{len(gates)} iterations, {sum(g['promoted'] == '1' for g in gates)} promoted, the champion is {self.champion()}")
        for c in controls:
            print(f"{c['model']}: Elo {float(c['elo']):+g} ({float(c['elo_low']):+g} to {float(c['elo_high']):+g}){', a gain' if c['gain'] == '1' else ''}")
            for p in self.probes(c["model"]):
                print(f"  probe {p['probe']}: {p['probe_points']}/{p['games']}, won {p['probe_won']} (apart from the Elo)")
        if stalled(controls):
            print("the stop rule L4 holds")


def name_of(i: int) -> str:
    return f"it{i:02d}"


def iteration_of(name: str) -> int:
    if name == "start":
        return -1
    if not re.fullmatch(r"it\d\d", name):
        raise LoopError(f"{name} is not a model of a run (start, it00, it01, ...)")
    return int(name[2:])


def find_bot_tune(given: str | None) -> str:
    path = given or os.environ.get("BOT_TUNE")
    if not path:
        try:
            path = subprocess.run(["cabal", "list-bin", "exe:bot-tune"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
        except (OSError, subprocess.CalledProcessError) as e:
            raise LoopError("no bot-tune: give --bot-tune FILE or build it with cabal") from e
    if not (os.path.isfile(path) and os.access(path, os.X_OK)):
        raise LoopError(f"{path} is not a program")
    return os.path.abspath(path)


def replay_source(conf: dict) -> Path | None:
    """The run a replay takes its candidates from: a path from the root of the
    repository, or an absolute one."""
    return ROOT / conf["replay_of"] if conf.get("replay_of") else None


def init_replay(run: Path, source: Path, changes: dict) -> None:
    """A replay run: the source's settings and start model, this run's gate."""
    if (run / "config.json").exists():
        raise LoopError(f"{run} already exists")
    source = source.resolve()
    conf = json.loads((source / "config.json").read_text())
    if conf.get("replay_of"):
        raise LoopError(f"{source} is a replay itself")
    if run.resolve() == source:
        raise LoopError("a replay goes into a run directory of its own")
    conf.update({k: v for k, v in changes.items() if v is not None})
    conf["replay_of"] = os.path.relpath(source, ROOT) if source.is_relative_to(ROOT) else str(source)
    check_settings(conf)
    (run / "models").mkdir(parents=True, exist_ok=True)
    write_atomic(run / "models" / "start.json", (source / "models" / "start.json").read_text())
    write_atomic(run / "config.json", json.dumps(conf, indent=2) + "\n")
    print(f"{run}: ready, a replay of the gates of {conf['replay_of']}")


def check_settings(conf: dict) -> None:
    whole = ["nodes", "games", "window", "chunk", "gate_seeds", "control_nodes"]
    if min(conf[k] for k in whole) < 1 or conf["random"] < 0 or not (0 < conf["l2"] < math.inf):
        raise LoopError("every setting must be positive")
    rule = gate_rule(conf)
    if not all(0 < p <= 100 for p in (conf["gate_percent"], rule["gate_older_percent"])):
        raise LoopError("a gate's percent is more than 0 and at most 100")
    if rule["gate_random"] < 0 or (rule["gate_older"] is not None and rule["gate_older"] < 0):
        raise LoopError("--gate-older and --gate-random are 0 or more")
    train_first, gate_first = seed_bases(conf)
    training_seeds(0, conf["games"], train_first)
    gate_seeds(0, conf["gate_seeds"], gate_first)


def init(run: Path, start: str | None, changes: dict, bot_tune: str | None, model: str = "linear", variant: str | None = None) -> None:
    if (run / "config.json").exists():
        raise LoopError(f"{run} already exists")
    if model == "mlp":
        if variant not in MLP_SEEDS or start is not None:
            raise LoopError("an MLP run takes --variant a|b, which decides its start (V1, V2), and no --start")
        return init_mlp(run, variant, changes)
    if variant is not None:
        raise LoopError("--variant is for an MLP run (--model mlp)")
    start = start or "zero"
    conf = dict(DEFAULTS, **NEW_GATE, **{k: v for k, v in changes.items() if v is not None and k in DEFAULTS})
    conf.update({k: v for k, v in changes.items() if v is not None and k in GATE_KEYS})
    check_settings(conf)
    (run / "models").mkdir(parents=True, exist_ok=True)
    subprocess.run([find_bot_tune(bot_tune), "model", str(run / "models" / "start.json"), "--weights", start], check=True, stdout=subprocess.DEVNULL)
    write_atomic(run / "config.json", json.dumps(conf, indent=2) + "\n")
    print(f"{run}: ready, starting from {start} weights")


def init_mlp(run: Path, variant: str, changes: dict) -> None:
    conf = dict(DEFAULTS, **NEW_GATE, **MLP_DEFAULTS, model="mlp", variant=variant)
    conf.update({k: v for k, v in changes.items() if v is not None})
    check_settings(conf)
    (run / "models").mkdir(parents=True, exist_ok=True)
    subprocess.run([sys.executable, str(HERE / "mlp.py"), "start", MLP_START[variant], str(run / "models" / "start.json")], check=True)
    write_atomic(run / "config.json", json.dumps(conf, indent=2) + "\n")
    print(f"{run}: ready, an MLP run of variant {variant}, starting from {MLP_START[variant]}")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(prog="loop.sh", description="The learning loop; loop.py's header explains it.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("run", type=Path)
    common.add_argument("--bot-tune")
    common.add_argument("--machines", type=Path, default=HERE / "machines.json")
    common.add_argument("--work", type=Path, help="unfinished self-play chunks and match logs (default RUN/work; same file system as RUN)")
    common.add_argument("--check", action="store_true", help="only say whether the command can start")
    p = sub.add_parser("init", parents=[common])
    p.add_argument("--start", choices=["zero", "e08"], help="default zero; e08 only for the sanity check G3")
    p.add_argument("--model", choices=["linear", "mlp"], default="linear", help="mlp: an E34 run, with --variant")
    p.add_argument("--variant", choices=sorted(MLP_SEEDS), help="a: from zero, b: from G3's weights (E34 V1-V3)")
    for k in ("nodes", "games", "random", "window", "chunk", "gate_seeds", "gate_percent", "control_nodes"):
        p.add_argument("--" + k.replace("_", "-"), type=int, help=f"default {DEFAULTS[k]}")
    p.add_argument("--l2", type=float, help=f"default {DEFAULTS['l2']:g}")
    p.add_argument("--gate-older", type=int, help=f"the gate also plays up to this many older champions (#199), default {NEW_GATE['gate_older']}")
    p.add_argument("--gate-older-percent", type=int, help=f"what the candidate needs against each older champion, default {GATE_KEYS['gate_older_percent']}")
    p.add_argument("--gate-random", type=int, help=f"random moves in gate games (tournament --random), default {NEW_GATE['gate_random']}")
    p = sub.add_parser("run", parents=[common])
    p.add_argument("--iterations", type=int, default=ITERATIONS, help="at most this many now")
    p.add_argument("--hours", type=float, default=math.inf, help="the time budget, control matches included")
    p.add_argument("--control-minutes", type=float, default=60, help="time kept for a control match until one was timed")
    p = sub.add_parser("selfplay", parents=[common])
    p.add_argument("iterations", help="I or FIRST-LAST")
    p = sub.add_parser("train", parents=[common])
    p.add_argument("iteration", type=int)
    p = sub.add_parser("control", parents=[common])
    p.add_argument("model")
    p = sub.add_parser("replay", parents=[common], help="gates only, on another run's models (#199 stage 1)")
    p.add_argument("--from", dest="source", type=Path, help="the run whose candidates are gated (the first time only)")
    p.add_argument("--last", type=int, help="the last iteration to gate, default the source's last")
    for k in ("gate_seeds", "gate_percent", "gate_older", "gate_older_percent", "gate_random"):
        p.add_argument("--" + k.replace("_", "-"), type=int)
    p = sub.add_parser("set", parents=[common])
    for k in CHANGES:
        p.add_argument("--" + k, type=int)
    sub.add_parser("status", parents=[common])
    o = ap.parse_args(argv)
    loop = None

    def stop(signum, _frame):
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, stop)
    if signal.getsignal(signal.SIGHUP) != signal.SIG_IGN:  # ignored under nohup
        signal.signal(signal.SIGHUP, stop)
    try:
        if o.cmd == "init":
            init(o.run, o.start, {k: getattr(o, k) for k in [*DEFAULTS, *GATE_KEYS] if hasattr(o, k)}, o.bot_tune, o.model, o.variant)
            return 0
        if o.cmd == "replay" and o.source is not None and not o.check:
            init_replay(o.run, o.source, {k: getattr(o, k) for k in ("gate_seeds", "gate_percent", *GATE_KEYS)})
        elif o.cmd == "replay" and any(getattr(o, k) is not None for k in ("gate_seeds", "gate_percent", *GATE_KEYS)):
            raise LoopError("the gate of a replay is set the first time, with --from")
        if not (o.run / "config.json").exists():
            raise LoopError(f"{o.run} is not a run; make one with: loop.sh {'replay RUN --from SOURCE' if o.cmd == 'replay' else 'init'} {o.run}")
        loop = Loop(o.run, o.bot_tune, o.machines, o.work)
        if loop.source and o.cmd in ("run", "selfplay", "train", "set"):
            raise LoopError(f"{o.run} is a replay of {loop.conf['replay_of']}: it plays gates (replay) and control matches only")
        if o.cmd == "status":
            loop.status()
            return 0
        if o.cmd == "selfplay":
            m = re.fullmatch(r"(\d+)(?:-(\d+))?", o.iterations)
            if not m or int(m[2] or m[1]) < int(m[1]):
                raise LoopError("selfplay needs I or FIRST-LAST")
            iterations = range(int(m[1]), int(m[2] or m[1]) + 1)
        if o.check:
            if o.cmd == "run":
                loop.check_run()
                if stalled(loop.controls()) or len(loop.gates()) >= ITERATIONS:
                    raise LoopError("the run is over, see loop.sh status")
            elif o.cmd == "selfplay":
                loop.check_ahead(iterations[-1])
            elif o.cmd == "control":
                loop.check_control(o.model)
            elif o.cmd == "set":
                loop.change({k: getattr(o, k) for k in CHANGES}, check=True)
            elif o.cmd == "replay" and not loop.source:
                raise LoopError(f"{o.run} is not a replay")
            return 0
        lock = open(loop.run / ".lock", "w")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as e:
            raise LoopError(f"another loop is working on {o.run}") from e
        if o.cmd == "run":
            loop.loop(o.iterations, o.hours, o.control_minutes)
        elif o.cmd == "selfplay":
            loop.check_ahead(iterations[-1])
            for i in iterations:
                loop.selfplay(i)
        elif o.cmd == "train":
            loop.check_ahead(o.iteration)
            loop.train(o.iteration)
        elif o.cmd == "control":
            loop.repair()
            loop.control(o.model)
        elif o.cmd == "set":
            loop.change({k: getattr(o, k) for k in CHANGES})
        elif o.cmd == "replay":
            loop.replay(o.last)
        return 0
    except LoopError as e:
        if loop and o.cmd != "status" and not o.check:
            loop.say(f"ERROR: {e}")
        print(f"loop.sh: {e}", file=sys.stderr)
        return 1
    finally:
        if loop:
            loop.procs.close()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
