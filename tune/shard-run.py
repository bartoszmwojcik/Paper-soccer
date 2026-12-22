#!/usr/bin/env python3
"""E50-S04 (#280): one bot-tune job as shards on every free offload worker.

The engine behind tune/shard.sh (read its header for usage). Standard library
only. Three subcommands:

  run      split a seed range or a list file into shards, run one offload job
           per shard on free workers at once, re-run failed shards elsewhere,
           merge the outputs and write a manifest
  merge    merge files the way `run` does (csv:COL, csv, concat)
  compare  compare two CSV files row by row, dropping columns (default: the
           time columns, any whose name contains "_ms"), after a stable sort
           by a key column

It runs as the account that owns offload (claude-admin on prodesk1), from a
job directory that account can write: every shard's offload job then runs in
place and its results come back into JOBDIR/shards/NN, so nothing has to be
fished out of offload's staging area.
"""

import argparse
import csv
import hashlib
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time

EXIT_AC_LOST = 75
DEFAULT_OFFLOAD = os.path.expanduser("~/offload/bin/offload")


def log(msg):
    sys.stderr.write(f"shard: {msg}\n")
    sys.stderr.flush()


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


# ---------- splitting ----------

def split_range(first, n, k):
    """K contiguous (first, count) pieces of FIRST..FIRST+N-1, sizes differ by at most one."""
    if n < 1:
        raise ValueError("an empty range")
    k = max(1, min(k, n))
    base, extra = divmod(n, k)
    out, at = [], first
    for i in range(k):
        size = base + (1 if i < extra else 0)
        out.append((at, size))
        at += size
    return out


# ---------- hosts ----------

HOST_RE = re.compile(r"^(\S+)\s+(\S+)\s+cpu free ([0-9.]+)/([0-9.]+)")


def parse_hosts(text, total=False):
    """{name: free cpu} of the workers `offload hosts` shows up (DOWN and the local line left out);
    with total=True their core counts instead (the slots of a run: a host busy at the start
    still gets its slots, and offload refusing it while busy only cools it down)."""
    out = {}
    for line in text.splitlines():
        m = HOST_RE.match(line)
        if not m or m.group(2) in ("local", "DOWN", "BATT"):
            continue
        out[m.group(1)] = float(m.group(4) if total else m.group(3))
    return out


def host_slots(free, cpu, per_host, only=None, exclude=()):
    """{host: shards it may run at once}: whole core groups of CPU in its free cores."""
    slots = {}
    for name, f in free.items():
        if only and name not in only:
            continue
        if name in exclude:
            continue
        s = int(f + 1e-9) // cpu
        if per_host:
            s = min(s, per_host)
        if s > 0:
            slots[name] = s
    return slots


# ---------- templates ----------

def fill(template, values):
    out = []
    for word in template:
        for key, val in values.items():
            word = word.replace("{" + key + "}", str(val))
        out.append(word)
    return out


TRAILER_RE = re.compile(r"offload: finished on (\S+) in .*?, exit (-?\d+)")


def trailer(log_text):
    """(host, exit) from offload's last `finished on` line, or (None, None)."""
    found = TRAILER_RE.findall(log_text)
    if not found:
        return None, None
    host, code = found[-1]
    return host, int(code)


def refused(log_text):
    """offload would not place the job on the forced host (busy, down): not the shard's fault."""
    return "cannot take the job" in log_text or "unknown host" in log_text


# ---------- merging ----------

def read_csv(path):
    with open(path, newline="") as f:
        rows = list(csv.reader(f))
    if not rows:
        raise ValueError(f"{path}: empty, no header")
    return rows[0], rows[1:]


def merge_files(paths, mode, dest):
    """Merge PATHS (in shard order) into DEST. Returns the number of data rows (None for concat)."""
    if mode == "concat":
        with open(dest, "wb") as out:
            for p in paths:
                with open(p, "rb") as f:
                    shutil.copyfileobj(f, out)
        return None
    if not paths:
        raise ValueError("nothing to merge")
    header, rows = None, []
    for p in paths:
        h, r = read_csv(p)
        if header is None:
            header = h
        elif h != header:
            raise ValueError(f"{p}: header {h} differs from {header}")
        rows.extend(r)
    if mode.startswith("csv:"):
        col = mode[4:]
        if col not in header:
            raise ValueError(f"no column {col!r} in {header}")
        i = header.index(col)

        def key(row):
            v = row[i]
            try:
                return (0, int(v), "")
            except ValueError:
                return (1, 0, v)
        rows.sort(key=key)  # stable: rows of one seed keep their shard order
    elif mode != "csv":
        raise ValueError(f"unknown merge mode {mode!r}")
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(header)
    w.writerows(rows)
    with open(dest, "w", newline="") as out:
        out.write(buf.getvalue())
    return len(rows)


def compare_csv(a, b, key="seed", drop="_ms"):
    """(equal, message): A and B after dropping columns whose name contains DROP and a stable
    sort by KEY then by the remaining row, so two runs that wrote rows in another order agree."""
    ha, ra = read_csv(a)
    hb, rb = read_csv(b)
    if ha != hb:
        return False, f"headers differ: {ha} vs {hb}"
    keep = [i for i, c in enumerate(ha) if not (drop and drop in c)]
    k = ha.index(key) if key in ha else None

    def norm(rows):
        out = [[r[i] for i in keep] for r in rows]
        if k is None:
            return sorted(out)
        kk = keep.index(k)
        return sorted(out, key=lambda r: (int(r[kk]) if r[kk].lstrip("-").isdigit() else r[kk], r))
    na, nb = norm(ra), norm(rb)
    if len(na) != len(nb):
        return False, f"{len(na)} rows vs {len(nb)}"
    for i, (x, y) in enumerate(zip(na, nb)):
        if x != y:
            return False, f"row {i + 1} differs: {x} vs {y}"
    dropped = [c for c in ha if drop and drop in c]
    return True, f"equal: {len(na)} rows, {len(keep)} columns compared, dropped {dropped}"


# ---------- run ----------

class Shard:
    def __init__(self, index, width, kind, first, count, directory):
        self.index = index
        self.name = f"{index:0{width}d}"
        self.kind = kind
        self.first = first
        self.count = count
        self.dir = directory
        self.attempts = []      # dicts: host, exit, wall_s, log, note
        self.failures = 0       # attempts that ran and failed (count against --retries)
        self.refusals = 0
        self.avoid = set()      # hosts it failed on
        self.refused = {}       # host -> times it refused this shard
        self.done = False
        self.outputs = []


def prepare(job, shards_dir, skip, lines_file, header_lines, args):
    """Create shards/NN with a copy of the job directory's inputs; for --lines, the shard's slice."""
    entries = [e for e in sorted(os.listdir(job)) if e not in skip]
    if args.seeds:
        first, n = args.seeds
        pieces = split_range(first, n, args.k)
        kind = "seeds"
        body = None
    else:
        with open(os.path.join(job, lines_file)) as f:
            all_lines = f.read().splitlines(keepends=True)
        head, body = all_lines[:header_lines], all_lines[header_lines:]
        pieces = split_range(1, len(body), args.k)
        kind = "lines"
    width = max(2, len(str(len(pieces))))
    shards = []
    for i, (first, count) in enumerate(pieces, 1):
        d = os.path.join(shards_dir, f"{i:0{width}d}")
        s = Shard(i, width, kind, first, count, d)
        if not os.path.isdir(d):
            tmp = d + ".tmp"
            shutil.rmtree(tmp, ignore_errors=True)
            os.makedirs(tmp)
            for e in entries:
                src = os.path.join(job, e)
                if os.path.isdir(src):
                    shutil.copytree(src, os.path.join(tmp, e), symlinks=True)
                else:
                    shutil.copy2(src, os.path.join(tmp, e))
            if kind == "lines":
                with open(os.path.join(tmp, os.path.basename(lines_file)), "w") as f:
                    f.writelines(head + body[first - 1:first - 1 + count])
            os.rename(tmp, d)
        shards.append(s)
    return shards


def values_of(s, args):
    v = {"shard": s.name, "cpu": args.cpu}
    if s.kind == "seeds":
        v.update(first=s.first, count=s.count, last=s.first + s.count - 1)
    else:
        v.update(lines=os.path.basename(args.lines), lo=s.first, hi=s.first + s.count - 1, count=s.count)
    v["out"] = fill([args.out], v)[0]
    return v


DONE_MARKER = "shard-done.json"


def outputs_of(s, args):
    import glob
    pattern = fill([args.collect or args.out], values_of(s, args))[0]
    return sorted(p for p in glob.glob(os.path.join(s.dir, pattern)) if os.path.isfile(p))


def cmd_run(args):
    job = os.path.abspath(args.job)
    if not os.path.isdir(job):
        sys.exit(f"shard: no job directory {job}")
    if not os.access(job, os.W_OK):
        sys.exit(f"shard: {job} is not writable by {os.environ.get('USER', 'this account')}; "
                 "copy it under the offload account's home and run there (see tune/shard.sh)")
    if bool(args.seeds) == bool(args.lines):
        sys.exit("shard: give exactly one of --seeds FIRST N and --lines FILE")
    if not args.command:
        sys.exit("shard: no command after --")
    shards_dir = os.path.join(job, "shards")
    merged = args.merged or ("merged.csv" if args.merge != "none" else None)
    manifest_path = os.path.join(job, args.manifest)
    skip = {"shards", args.manifest, os.path.basename(args.lines or "")} | ({merged} if merged else set())

    # hosts
    hosts_text = subprocess.run([args.offload, "hosts"], capture_output=True, text=True).stdout
    free = parse_hosts(hosts_text, total=(args.slots == "total"))
    only = set(args.hosts.split(",")) if args.hosts else None
    exclude = set(args.exclude_host or [])
    slots = host_slots(free, args.cpu, args.per_host, only, exclude)
    if not slots:
        sys.exit(f"shard: no worker has {args.cpu} free cores:\n{hosts_text}")
    total_slots = sum(slots.values())
    if os.path.isdir(shards_dir) and any(re.fullmatch(r"\d+", d) for d in os.listdir(shards_dir)):
        existing = sorted(d for d in os.listdir(shards_dir) if re.fullmatch(r"\d+", d))
        k = len(existing)
        if args.shards not in ("auto", str(k)):
            sys.exit(f"shard: {shards_dir} already holds {k} shards; resume with --shards {k} or auto, or remove it")
        log(f"resuming {k} shards in {shards_dir}")
    else:
        k = total_slots if args.shards == "auto" else int(args.shards)
    args.k = k
    log("slots: " + ", ".join(f"{h} {n}x{args.cpu}" for h, n in slots.items()) + f"; {k} shards")
    os.makedirs(shards_dir, exist_ok=True)
    split = {"seeds": args.seeds, "lines": args.lines, "header": args.header, "shards": k,
             "command": args.command, "out": args.out}
    split_path = os.path.join(shards_dir, "split.json")
    if os.path.exists(split_path):
        with open(split_path) as f:
            old = json.load(f)
        if old != json.loads(json.dumps(split)):
            sys.exit(f"shard: {shards_dir} was split for {old}, not {split}; remove it to start over")
    else:
        with open(split_path, "w") as f:
            json.dump(split, f)
    shards = prepare(job, shards_dir, skip, args.lines, args.header, args)

    binary = args.binary
    if binary is None:
        b = args.command[0]
        binary = b[2:] if b.startswith("./") else b
    for s in shards:
        if os.path.isfile(os.path.join(s.dir, binary)):
            s.binary_sha = sha256(os.path.join(s.dir, binary))
        else:
            s.binary_sha = None

    # a shard that finished in an earlier run (its done marker names outputs that are
    # still there, unchanged) is not played again: a command that cannot resume
    # (book-entries, book-frontier) would redo the whole shard
    for s in shards:
        marker = os.path.join(s.dir, DONE_MARKER)
        if not os.path.isfile(marker):
            continue
        with open(marker) as f:
            want = json.load(f)
        outs = outputs_of(s, args)
        if outs and {os.path.basename(o): sha256(o) for o in outs} == want:
            s.done = True
            s.outputs = outs
            log(f"shard {s.name} already done in an earlier run, kept")
    running = {}        # Popen -> (shard, host, t0, logpath)
    busy = {h: 0 for h in slots}
    cooldown = {}       # host -> time it may be tried again after a refusal
    queue = [s for s in shards if not s.done]
    stopping = []
    last_launch = {}

    def stop(*_):
        stopping.append(1)
        for p in list(running):
            p.terminate()
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    def pick(s):
        now = time.time()
        # a host that just got a job waits --stagger s, so that job reserves its cores first
        cands = [h for h in slots if busy[h] < slots[h] and cooldown.get(h, 0) <= now
                 and now - last_launch.get(h, 0) >= args.stagger]
        fresh = [h for h in cands if h not in s.avoid]
        # another host when one is free; the same host only if the shard failed everywhere
        if fresh:
            cands = fresh
        elif any(h not in s.avoid for h in slots):
            return None
        if not cands:
            return None
        # spread first: an idle host before a second job on a busy one
        return max(cands, key=lambda h: (-s.refused.get(h, 0), busy[h] == 0, slots[h] - busy[h]))

    while (queue or running) and not stopping:
        launched = False
        for s in list(queue):
            h = pick(s)
            if h is None:
                continue
            v = values_of(s, args)
            cmd = fill(args.command, v)
            n = len(s.attempts) + 1
            logpath = os.path.join(s.dir, f"attempt-{n}.log")
            argv = [args.offload, "--where", h, "--cpu", str(args.cpu), "--mem", args.mem,
                    "--no-fallback", "--dir", s.dir, "--name", args.name]
            if args.est:
                argv += ["--est", args.est]
            if args.timeout:
                argv += ["--timeout", args.timeout]
            for e in args.offload_exclude or []:
                argv += ["--exclude", e]
            argv += ["--exclude", "attempt-*.log", "--exclude", DONE_MARKER, "--"] + cmd
            lf = open(logpath, "w")
            lf.write("$ " + " ".join(argv) + "\n")
            lf.flush()
            p = subprocess.Popen(argv, stdout=lf, stderr=subprocess.STDOUT, start_new_session=True)
            lf.close()
            running[p] = (s, h, time.time(), logpath)
            busy[h] += 1
            last_launch[h] = time.time()
            queue.remove(s)
            log(f"shard {s.name} ({s.kind} {s.first}+{s.count}) attempt {n} -> {h}")
            launched = True
        for p in list(running):
            if p.poll() is None:
                continue
            s, h, t0, logpath = running.pop(p)
            busy[h] -= 1
            wall = round(time.time() - t0, 1)
            with open(logpath, errors="replace") as f:
                text = f.read()
            ran_on, _ = trailer(text)
            a = {"host": ran_on or h, "asked": h, "exit": p.returncode, "wall_s": wall,
                 "log": os.path.relpath(logpath, job)}
            if p.returncode != 0 and ran_on is None and refused(text):
                a["note"] = "refused by offload (host busy or down), not counted"
                s.refusals += 1
                s.refused[h] = s.refused.get(h, 0) + 1
                cooldown[h] = time.time() + args.cooldown
                log(f"shard {s.name}: {h} refused it, trying elsewhere")
                s.attempts.append(a)
                if s.refusals > args.max_refusals:
                    log(f"shard {s.name}: refused {s.refusals} times, giving up")
                else:
                    queue.append(s)
                continue
            if ran_on == "local" and h != "local":
                a["note"] = "offload fell back to prodesk1 (remote run broke before finishing)"
            s.attempts.append(a)
            outs = outputs_of(s, args)
            if p.returncode == 0 and outs:
                s.done = True
                s.outputs = outs
                with open(os.path.join(s.dir, DONE_MARKER), "w") as f:
                    json.dump({os.path.basename(o): sha256(o) for o in outs}, f)
                log(f"shard {s.name} done on {a['host']} in {wall}s")
                continue
            if p.returncode == 0:
                a["note"] = "exit 0 but no output matched"
            elif p.returncode == EXIT_AC_LOST:
                a["note"] = "host lost mains power (exit 75)"
            s.failures += 1
            s.avoid.add(h)
            if s.failures > args.retries:
                log(f"shard {s.name} failed {s.failures} times (last exit {p.returncode} on {h}), giving up")
            else:
                log(f"shard {s.name} failed on {h} (exit {p.returncode}), re-running elsewhere")
                queue.append(s)
        if not launched:
            if not running and queue:
                # all candidate hosts cooling down: wait for the soonest
                time.sleep(max(1.0, min(cooldown.values(), default=time.time() + 1) - time.time()))
            else:
                time.sleep(args.poll)

    if stopping:
        for p in list(running):
            p.wait()
        log("interrupted; shards resume on the next run with the same arguments")

    ok = all(s.done for s in shards)
    merged_info = None
    if ok and merged:
        paths = [o for s in shards for o in s.outputs]
        dest = os.path.join(job, merged)
        rows = merge_files(paths, args.merge, dest)
        merged_info = {"file": merged, "mode": args.merge, "rows": rows, "sha256": sha256(dest)}
        log(f"merged {len(paths)} files into {merged}" + (f", {rows} rows" if rows is not None else ""))
    manifest = {
        "job": job,
        "command": args.command,
        "split": {"seeds": args.seeds} if args.seeds else {"lines": args.lines, "header": args.header},
        "cpu": args.cpu,
        "slots": slots,
        "finished": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "complete": ok,
        "shards": [{
            "shard": s.name,
            "kind": s.kind,
            "range": ([s.first, s.first + s.count - 1]),
            "count": s.count,
            "done": s.done,
            "host": s.attempts[-1]["host"] if s.attempts else None,
            "hosts": [a["host"] for a in s.attempts],
            "attempts": s.attempts,
            "retried": s.failures > 0 or s.refusals > 0,
            "wall_s": round(sum(a["wall_s"] for a in s.attempts), 1),
            "binary": binary,
            "binary_sha256": s.binary_sha,
            "outputs": [{"file": os.path.relpath(o, job), "sha256": sha256(o)} for o in s.outputs],
        } for s in shards],
        "merged": merged_info,
    }
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=1)
        f.write("\n")
    print(f"{'shard':6} {'range':>13} {'host(s)':24} {'exit':>5} {'wall_s':>8}  output sha256")
    for m in manifest["shards"]:
        r = f"{m['range'][0]}-{m['range'][1]}"
        codes = ",".join(str(a["exit"]) for a in m["attempts"])
        sh = m["outputs"][0]["sha256"][:16] if m["outputs"] else "-"
        print(f"{m['shard']:6} {r:>13} {','.join(m['hosts']):24} {codes:>5} {m['wall_s']:>8}  {sh}")
    if merged_info:
        print(f"merged {merged_info['file']} sha256 {merged_info['sha256']}")
    print(f"manifest {manifest_path}")
    return 0 if ok and not stopping else 1


# ---------- cli ----------

def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if argv[:1] == ["merge"]:
        ap = argparse.ArgumentParser(prog="shard.sh merge")
        ap.add_argument("--mode", default="csv:seed")
        ap.add_argument("dest")
        ap.add_argument("files", nargs="+")
        a = ap.parse_args(argv[1:])
        rows = merge_files(a.files, a.mode, a.dest)
        print(f"{a.dest}: {rows} rows, sha256 {sha256(a.dest)}")
        return 0
    if argv[:1] == ["compare"]:
        ap = argparse.ArgumentParser(prog="shard.sh compare")
        ap.add_argument("--key", default="seed")
        ap.add_argument("--drop", default="_ms", help="drop columns whose name contains this ('' keeps all)")
        ap.add_argument("a")
        ap.add_argument("b")
        a = ap.parse_args(argv[1:])
        same, msg = compare_csv(a.a, a.b, a.key, a.drop)
        print(msg)
        return 0 if same else 1
    if argv[:1] == ["run"]:
        argv = argv[1:]
    cmd = []
    if "--" in argv:
        i = argv.index("--")
        argv, cmd = argv[:i], argv[i + 1:]
    ap = argparse.ArgumentParser(prog="shard.sh")
    ap.add_argument("job")
    ap.add_argument("--seeds", nargs=2, type=int, metavar=("FIRST", "N"))
    ap.add_argument("--lines", metavar="FILE")
    ap.add_argument("--header", type=int, default=0, metavar="H")
    ap.add_argument("--shards", default="auto")
    ap.add_argument("--slots", choices=["total", "free"], default="total")
    ap.add_argument("--cpu", type=int, default=3)
    ap.add_argument("--mem", default="2G")
    ap.add_argument("--est")
    ap.add_argument("--timeout")
    ap.add_argument("--out", default="out-{shard}.csv")
    ap.add_argument("--collect", metavar="GLOB")
    ap.add_argument("--merge", default="csv:seed")
    ap.add_argument("--merged")
    ap.add_argument("--manifest", default="manifest.json")
    ap.add_argument("--hosts")
    ap.add_argument("--exclude-host", action="append")
    ap.add_argument("--per-host", type=int, default=0)
    ap.add_argument("--retries", type=int, default=2)
    ap.add_argument("--max-refusals", type=int, default=30)
    ap.add_argument("--cooldown", type=float, default=60)
    ap.add_argument("--stagger", type=float, default=20)
    ap.add_argument("--poll", type=float, default=2)
    ap.add_argument("--binary")
    ap.add_argument("--name", default="bot-tune-shard")
    ap.add_argument("--offload", default=os.environ.get("SHARD_OFFLOAD", DEFAULT_OFFLOAD))
    ap.add_argument("--offload-exclude", action="append")
    a = ap.parse_args(argv)
    a.command = cmd
    if a.merge not in ("csv", "concat", "none") and not a.merge.startswith("csv:"):
        ap.error(f"--merge {a.merge}: csv:COL, csv, concat or none")
    return cmd_run(a)


if __name__ == "__main__":
    sys.exit(main())
