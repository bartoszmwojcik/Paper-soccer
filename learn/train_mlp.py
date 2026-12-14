#!/usr/bin/env python3
"""Fit the MLP model to self-play rows (E34-S02, #163; spec
.ai/specs/2026-12-01-learned-eval-bot.md, E34 addendum N1, N2, N4, T4-T8, V3).

    python3 learn/train_mlp.py --iteration I --out MODEL.json --log LOG.csv \\
        --variant a|b --start START.json [--l2 10] DATA.csv.gz [DATA.csv.gz ...]

The model is the linear model of train.py plus a network (N2): the logit of
the side to move is

    z = (b_s + w_s . x) + net(x, onehot(s))

with x the 15 raw features and s the seal state. One fit of both parts by
cross-entropy, PyTorch on CPU, float64:

- the same rows, window and held-out games (the seed hash of train.py) as T1;
- inputs standardised inside: the linear part per seal state over its fitted
  rows, as train.py, the network over all fitted rows. The export folds the
  scaling back, so the file takes raw features (N1, N4 format 2);
- every fit starts from the start model (T6): the linear part from its sets,
  the hidden layers random from torch.manual_seed(iteration) in the
  standardised space, the output layer 0. The hidden shape is the start's;
- L2 of --l2 (10) on the standardised linear weights against the summed
  cross-entropy, as train.py; weight decay 1e-4 on the network's weights;
- Adam, learning rate 1e-3, batches of 1024 shuffled by the iteration's seed,
  30 epochs; the epoch with the lowest held-out log-loss is written (epoch 0
  is the start itself).

A seal state without fitted rows keeps the start's set. One torch thread and
the rows in seed order, numbers rounded to ten digits: the same files give
the same bytes (T7). Rows outside the variant's training seeds (V3: a
1000000-1399999, b 2000000-2399999) are refused.

Writes the format 2 model and one line in the log: train.py's columns plus the
epoch chosen and the norm of the network's weights (T8). torch is needed only
here (Q3); tests: learn/test_train_mlp.py.

Extra targets (E45, #235; research note
.ai/specs/research/2026-12-13-extra-targets/README.md), with
--extra-lambda L > 0 (default 0: none, the fit above exactly). A second
output layer on the last hidden layer predicts, for each row and each horizon
h of --extra-horizons (2,6):

- the same side's `k_own`, `k_attacked` and seal state h complete moves
  later: the row 2h rows on in the same game (rows alternate sides), each a
  class of 4 (k is 0-3) by cross-entropy. A row whose game ends before then
  has no such target: it is left out of that loss (masked), never filled in;
- the moves left in the game (the rows after this one), standardised over
  the fitted rows, by squared error.

The loss is the value loss plus L times the mean of these 3 x horizons + 1
losses (each a mean over the batch's rows that have the target). The extra
outputs only shape the shared hidden layer: the epoch is chosen by the
value's held-out log-loss alone, and the export writes the value output
only, so the model file is the same format 2 file and the engine loads it
unchanged.
"""

from __future__ import annotations

import os

for _v in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = "1"

import argparse
import json
import sys

import numpy as np
import torch

import load
import mlp
import train

STATES = train.STATES
VARIANTS = {"a": 1000000, "b": 2000000}  # V3: first training seed
SPAN = 10000 * 40  # i < 40, j < 10000
LR, BATCH, EPOCHS, DECAY = 1e-3, 1024, 30, 1e-4
LOG_HEADER = train.LOG_HEADER + ["epoch", "norm_hidden"]
DTYPE = torch.float64


HORIZONS = (2, 6)  # E45: complete moves of the same side
CLASSES = 4  # k is 0-3 (capped), the seal state one of 4
K_OWN, K_ATTACKED = mlp.FEATURES.index("k_own"), mlp.FEATURES.index("k_attacked")


def seed_range(variant: str) -> tuple[int, int]:
    first = VARIANTS[variant]
    return first, first + SPAN - 1


def game_position(seeds: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Per row (the rows of a game together and in order): its game's number
    and the rows left in its game after it."""
    starts = np.r_[True, seeds[1:] != seeds[:-1]] if len(seeds) else np.zeros(0, dtype=bool)
    gid = np.cumsum(starts) - 1
    first = np.flatnonzero(starts)
    k = np.arange(len(seeds)) - first[gid]
    return gid, np.bincount(gid)[gid] - 1 - k


def extra_targets(seeds: np.ndarray, seal: np.ndarray, x: np.ndarray, horizons=HORIZONS,
                  side: np.ndarray | None = None) -> tuple[np.ndarray, np.ndarray]:
    """The extra targets (E45) of rows grouped by game, each game's rows in
    order: (classes, moves left).

    classes[:, 3j:3j+3] are the same side's k_own, k_attacked and seal state
    horizons[j] complete moves later, the row 2h rows on, or -1 when the game
    ends before it (missing, masked out of the loss). With `side`, a row 2h on
    whose side differs from the row's is refused: the rows must alternate.
    The moves left are the rows after the row in its game."""
    n = len(seeds)
    gid, left = game_position(seeds)
    k = np.stack([x[:, K_OWN], x[:, K_ATTACKED], seal], axis=1).astype(np.int64)
    if n and (k.min() < 0 or k.max() >= CLASSES):
        raise ValueError(f"k_own, k_attacked and the seal state must be 0-{CLASSES - 1}")
    out = np.full((n, 3 * len(horizons)), -1, dtype=np.int64)
    for j, h in enumerate(horizons):
        if h < 1:
            raise ValueError(f"horizon {h}: must be at least 1")
        on = 2 * h
        there = np.flatnonzero(left >= on)  # the game has the row 2h on
        if side is not None and (bad := there[side[there] != side[there + on]]).size:
            raise ValueError(f"rows do not alternate sides: row {int(bad[0])} and the row {on} on (seed {int(seeds[bad[0]])})")
        out[there, 3 * j : 3 * j + 3] = k[there + on]
    return out, left.astype(np.float64)


class Model(torch.nn.Module):
    """The linear part and the network, both in the standardised space; with
    `extra` > 0 also the extra outputs (E45) on the last hidden layer, never
    exported."""

    def __init__(self, start: dict, hidden: list[int], seal: np.ndarray, x: np.ndarray, iteration: int, extra: int = 0) -> None:
        super().__init__()
        n = mlp.FEATURE_COUNT
        mu_s, sd_s, live = np.zeros((4, n)), np.ones((4, n)), np.zeros((4, n), dtype=bool)
        fixed = np.zeros((4, n))  # raw weights of a state kept from the start
        bias, v = np.zeros(4), np.zeros((4, n))
        self.kept = []
        for s, state in enumerate(STATES):
            w0 = np.array(start["sets"][state]["weights"], dtype=np.float64)
            b0 = float(start["sets"][state]["bias"])
            here = x[seal == s]
            if len(here) == 0:
                fixed[s], bias[s] = w0, b0
                self.kept.append(state)
                continue
            m, d = here.mean(axis=0), here.std(axis=0)
            on = d > 1e-9
            mu_s[s], sd_s[s, on], live[s] = m, d[on], on
            # the start's score on these rows, exactly: a constant feature's
            # part goes into the bias
            v[s] = np.where(on, w0 * sd_s[s], 0.0)
            bias[s] = b0 + float(w0 @ m)
        t = lambda a: torch.tensor(a, dtype=DTYPE)
        self.register_buffer("mu_s", t(mu_s))
        self.register_buffer("sd_s", t(sd_s))
        self.register_buffer("live", t(live.astype(np.float64)))
        self.register_buffer("fixed", t(fixed))
        self.bias = torch.nn.Parameter(t(bias))
        self.v = torch.nn.Parameter(t(v))
        m, d = x.mean(axis=0), x.std(axis=0)
        d = np.where(d > 1e-9, d, 1.0)
        self.register_buffer("mu", t(m))
        self.register_buffer("sd", t(d))
        torch.manual_seed(iteration)
        sizes = [mlp.INPUTS, *hidden]
        self.layers = torch.nn.ModuleList(torch.nn.Linear(a, b, dtype=DTYPE) for a, b in zip(sizes, sizes[1:]))
        out = torch.nn.Linear(sizes[-1], 1, dtype=DTYPE)
        torch.nn.init.zeros_(out.weight)
        torch.nn.init.zeros_(out.bias)
        self.layers.append(out)
        # made after the value's layers, so they start as without it
        self.extra = torch.nn.Linear(sizes[-1], extra, dtype=DTYPE) if extra else None

    def linear(self, seal: torch.Tensor, x: torch.Tensor) -> torch.Tensor:
        a = (x - self.mu_s[seal]) / self.sd_s[seal]
        return self.bias[seal] + (a * self.v[seal] * self.live[seal]).sum(1) + (x * self.fixed[seal]).sum(1)

    def hidden(self, seal: torch.Tensor, x: torch.Tensor) -> torch.Tensor:
        """The last hidden layer, shared by the value and the extra outputs."""
        h = torch.cat([(x - self.mu) / self.sd, torch.nn.functional.one_hot(seal, 4).to(DTYPE)], 1)
        for layer in self.layers[:-1]:
            h = torch.relu(layer(h))
        return h

    def net(self, seal: torch.Tensor, x: torch.Tensor) -> torch.Tensor:
        return self.layers[-1](self.hidden(seal, x))[:, 0]

    def forward(self, seal: torch.Tensor, x: torch.Tensor) -> torch.Tensor:
        return self.linear(seal, x) + self.net(seal, x)

    def both(self, seal: torch.Tensor, x: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor]:
        """The value logit and the extra outputs, from one pass."""
        h = self.hidden(seal, x)
        return self.linear(seal, x) + self.layers[-1](h)[:, 0], self.extra(h)

    def penalty(self) -> torch.Tensor:
        """The L2 sum of train.py: squared standardised linear weights."""
        return ((self.v * self.live) ** 2).sum()

    def norms(self) -> list[float]:
        """Per seal state, the length of the standardised linear weights (nan
        for a kept state, as train.py), and the length of the network's weights."""
        with torch.no_grad():
            per = [float("nan") if s in self.kept else float(torch.linalg.norm(self.v[k] * self.live[k])) for k, s in enumerate(STATES)]
            per.append(float(torch.sqrt(sum((layer.weight**2).sum() for layer in self.layers))))
        return per

    def export(self, round_to: bool = True) -> tuple[dict, list]:
        """(sets, layers) over raw features: the scaling folded back (N1, N4)."""
        r = train.tidy if round_to else float
        with torch.no_grad():
            w = (self.v * self.live / self.sd_s + self.fixed).numpy()
            b = (self.bias - (self.v * self.live / self.sd_s * self.mu_s).sum(1)).numpy()
            sets = {s: {"bias": r(b[k]), "weights": [r(v) for v in w[k]]} for k, s in enumerate(STATES)}
            layers = []
            for k, layer in enumerate(self.layers):
                lw, lb = layer.weight.numpy().copy(), layer.bias.numpy().copy()
                if k == 0:
                    n = mlp.FEATURE_COUNT
                    sd, mu = self.sd.numpy(), self.mu.numpy()
                    lb = lb - lw[:, :n] @ (mu / sd)
                    lw[:, :n] = lw[:, :n] / sd
                layers.append({"weights": [[r(v) for v in row] for row in lw], "bias": [r(v) for v in lb]})
        return sets, layers


def mean_loss(z: torch.Tensor, y: torch.Tensor) -> torch.Tensor:
    return torch.nn.functional.binary_cross_entropy_with_logits(z, y)


def extra_losses(out: torch.Tensor, cls: torch.Tensor, left: torch.Tensor) -> torch.Tensor:
    """The extra losses (E45), one per target: the cross-entropy of each class
    target over the rows that have it (0 when none has), then the squared
    error of the standardised moves left."""
    losses = []
    for j in range(cls.shape[1]):
        c = cls[:, j]
        sum_ = torch.nn.functional.cross_entropy(out[:, CLASSES * j : CLASSES * (j + 1)], c, ignore_index=-1, reduction="sum")
        losses.append(sum_ / max(int((c >= 0).sum()), 1))
    losses.append(((out[:, -1] - left) ** 2).mean())
    return torch.stack(losses)


def fit(start: dict, seal: np.ndarray, x: np.ndarray, y: np.ndarray, held: np.ndarray, iteration: int, l2: float,
        epochs: int = EPOCHS, extra: tuple[np.ndarray, np.ndarray] | None = None, lam: float = 0.0) -> tuple[Model, int]:
    """The fitted model at its best epoch, and that epoch.

    With `extra` (extra_targets of the rows) and lam > 0 the extra outputs are
    fitted too (E45); lam = 0 is the fit without them, exactly. The model
    keeps `curve`, the held-out value log-loss by epoch, and with extra
    targets `extra_held`, the held-out extra losses at the chosen epoch."""
    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
    if lam < 0:
        raise ValueError("the extra targets' weight must not be negative")
    use_extra = extra is not None and lam > 0
    hidden = [len(layer["bias"]) for layer in start["layers"][:-1]]
    fitted = ~held
    width = (CLASSES * extra[0].shape[1] + 1) if use_extra else 0
    model = Model(start, hidden, seal[fitted], x[fitted], iteration, width)
    t = lambda a: torch.tensor(a, dtype=DTYPE)
    ts, tx, ty = torch.tensor(seal[fitted], dtype=torch.long), t(x[fitted]), t(y[fitted])
    hs, hx, hy = torch.tensor(seal[held], dtype=torch.long), t(x[held]), t(y[held])
    n = len(ty)
    decay = [layer.weight for layer in model.layers]
    rest = [model.bias, model.v] + [layer.bias for layer in model.layers]
    if use_extra:
        cls, left = extra
        lm, ls = left[fitted].mean(), left[fitted].std()
        left = (left - lm) / (ls if ls > 1e-9 else 1.0)
        tc, tl = torch.tensor(cls[fitted], dtype=torch.long), t(left[fitted])
        hc, hl = torch.tensor(cls[held], dtype=torch.long), t(left[held])
        decay.append(model.extra.weight)
        rest.append(model.extra.bias)
    opt = torch.optim.Adam([{"params": decay, "weight_decay": DECAY}, {"params": rest, "weight_decay": 0.0}], lr=LR)
    gen = torch.Generator().manual_seed(iteration)

    def held_loss() -> float:
        if len(hy) == 0:
            return 0.0
        with torch.no_grad():
            return float(mean_loss(model(hs, hx), hy))

    def held_extra() -> list[float]:
        with torch.no_grad():
            return [float(v) for v in extra_losses(model.both(hs, hx)[1], hc, hl)] if len(hy) else []

    def snapshot() -> dict:
        return {k: v.clone() for k, v in model.state_dict().items()}

    best, best_epoch, best_state = held_loss(), 0, snapshot()
    curve = [best]
    best_extra = held_extra() if use_extra else None
    for epoch in range(1, epochs + 1):
        order = torch.randperm(n, generator=gen)
        for k in range(0, n, BATCH):
            at = order[k : k + BATCH]
            opt.zero_grad()
            if use_extra:
                z, out = model.both(ts[at], tx[at])
                loss = mean_loss(z, ty[at]) + lam * extra_losses(out, tc[at], tl[at]).mean() + l2 / (2 * n) * model.penalty()
            else:
                loss = mean_loss(model(ts[at], tx[at]), ty[at]) + l2 / (2 * n) * model.penalty()
            loss.backward()
            opt.step()
        now = held_loss()
        curve.append(now)
        if now < best or len(hy) == 0:
            best, best_epoch, best_state = now, epoch, snapshot()
            best_extra = held_extra() if use_extra else None
    model.load_state_dict(best_state)
    model.curve, model.extra_held = curve, best_extra
    return model, best_epoch


def train_mlp(paths: list[str], iteration: int, variant: str, l2: float, start: dict, epochs: int = EPOCHS,
              lam: float = 0.0, horizons=HORIZONS) -> tuple[dict, list, Model]:
    """(the model as JSON, the log line, the fitted torch model); lam > 0 adds
    the extra targets (E45) at those horizons."""
    mlp.check(start)
    names, games, seeds, seal, x, y = load.load(sorted(paths))
    if len(y) == 0:
        raise ValueError("no rows to train on")
    first, last = seed_range(variant)
    if seeds.min() < first or seeds.max() > last:
        bad = sorted(set(seeds[(seeds < first) | (seeds > last)].tolist()))
        raise ValueError(f"seeds outside the training range {first}-{last} of variant {variant}: {bad[:5]} (V3)")
    if names != start["features"]:
        raise ValueError("the start model has other features than the data")
    order = np.argsort(seeds, kind="stable")
    seeds, seal, x, y = seeds[order], seal[order].astype(np.int64), x[order].astype(np.float64), y[order].astype(np.float64)
    held = train.held_out(seeds)
    extra = extra_targets(seeds, seal, x, horizons) if lam > 0 else None
    model, epoch = fit(start, seal, x, y, held, iteration, l2, epochs, extra, lam)
    sets, layers = model.export()
    ranges = train.describe(seeds)
    out = {
        "format": mlp.FORMAT,
        "features": names,
        "sets": sets,
        "layers": layers,
        "training": {"iteration": iteration, "seeds": ranges, "log_loss": None},
    }
    # the losses of the model as written
    z = mlp.logits(out, seal, x)
    loss = {part: train.log_loss(z[held == part], y[held == part]) for part in (True, False)}
    mean = {part: loss[part] / k if (k := int((held == part).sum())) else None for part in (True, False)}
    out["training"]["log_loss"] = None if mean[True] is None else train.tidy(mean[True])
    rows = [int((seal == s).sum()) for s in range(len(STATES))]
    *norms, hidden_norm = model.norms()
    num = lambda v: "" if v is None or v != v else f"{v:.5f}"
    line = [iteration, games, len(y), *rows, num(mean[False]), num(mean[True]), *map(num, norms), f"{l2:g}", ranges, epoch, num(hidden_norm)]
    return out, line, model


def write_log(path: str, line: list) -> None:
    rows = []
    if os.path.exists(path):
        with open(path, newline="") as f:
            rows = [r.rstrip("\n").split(",") for r in f]
        if not rows or rows[0] != LOG_HEADER:
            raise ValueError(f"{path}: not an MLP training log")
        rows = [r for r in rows[1:] if r[0] != str(line[0])]
    rows.append([str(v) for v in line])
    rows.sort(key=lambda r: int(r[0]))
    train.replace_file(path, "".join(",".join(r) + "\n" for r in [LOG_HEADER, *rows]))


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="Fit the MLP model to self-play rows.")
    ap.add_argument("data", nargs="+")
    ap.add_argument("--iteration", type=int, required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--variant", choices=sorted(VARIANTS), required=True)
    ap.add_argument("--start", required=True, help="the variant's start model (mlp.py start)")
    ap.add_argument("--l2", type=float, default=10.0)
    ap.add_argument("--extra-lambda", type=float, default=0.0, help="weight of the extra targets (E45); 0: none")
    ap.add_argument("--extra-horizons", default=",".join(map(str, HORIZONS)), help="complete moves later, e.g. 2,6")
    o = ap.parse_args(argv)
    if not o.l2 > 0:
        ap.error("--l2 must be positive")
    if not o.extra_lambda >= 0:
        ap.error("--extra-lambda must not be negative")
    try:
        horizons = tuple(int(h) for h in o.extra_horizons.split(","))
    except ValueError:
        ap.error("--extra-horizons: whole numbers separated by commas")
    try:
        with open(o.start) as f:
            start = json.load(f)
        model, line, _ = train_mlp(o.data, o.iteration, o.variant, o.l2, start, lam=o.extra_lambda, horizons=horizons)
        write_log(o.log, line)
        train.replace_file(o.out, json.dumps(model, allow_nan=False) + "\n")
    except (ValueError, KeyError, TypeError) as e:
        print(f"train_mlp.py: {e}", file=sys.stderr)
        return 1
    print(", ".join(f"{k} {v}" for k, v in zip(LOG_HEADER, line)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
