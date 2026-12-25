"""Offline diagnostics for the two-preset C07 connected train probe. No game invocation."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import runpy
import sys

HERE = Path(__file__).resolve().parent
# Import validation only. Do not invoke the benchmark or its desktop launcher.
connected = runpy.run_path(str(HERE / "connected-train.py"))
import train_load

PITCH = 10.3
SPEED = 3.7


def require(condition, label):
    if not condition:
        raise ValueError(label)


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest().upper()


def stats(values):
    v = sorted(values)
    if not v:
        return None
    return dict(p95=v[math.ceil(.95 * len(v))-1], p99=v[math.ceil(.99 * len(v))-1], worst=v[-1])


def work(frames, capacity):
    attempts = [f for f in frames if f["input_tick"] >= 0]
    hits = [f for f in attempts if f["taken"] > 0]
    require(hits, "No sweep pickup")
    streak = longest = 0
    thirds = [dict(attempts=0, productive=0, pieces=0) for _ in range(3)]
    for f in attempts:
        part = thirds[f["input_tick"] // 186]
        part["attempts"] += 1
        part["productive"] += int(f["taken"] > 0)
        part["pieces"] += f["taken"]
        streak = 0 if f["taken"] else streak + 1
        longest = max(streak, longest)
    picked = sum(f["taken"] for f in hits)
    require(picked <= capacity, "Bin overflow")
    return dict(thirds_186_ticks=thirds, productive_all_thirds=all(t["productive"] for t in thirds),
                attempts=len(attempts), productive=len(hits), picked=picked,
                longest_miss_streak=longest, last_hit_tick=hits[-1]["input_tick"],
                first_attempt=attempts[0], first_hit=hits[0], last_hit=hits[-1],
                bin_full_tick=hits[-1]["input_tick"] if picked == capacity else None,
                successful_pull_cpu_ms=stats(f["pulse_ms"] for f in hits),
                miss_cpu_ms=stats(f["pulse_ms"] for f in attempts if not f["taken"]))


def analyze(frames, paired, decks):
    spans = [f["ms"] for f in frames]
    wraps = [i for i, f in enumerate(frames) if f["wrap"]]
    distance = sum(f["step"] for f in frames)
    require(len(wraps) >= 3 and distance >= 3*PITCH, "Incomplete train loops")
    for i, f in enumerate(frames):
        require(f["step"] > 0 and abs(f["step"]-f["expected_step"]) <= .0000101
                and 0 <= f["drift"] <= .0000101, f"Motion mismatch {i}")
        if i:
            dx = frames[i-1]["x"] - f["x"]
            require(f["wrap"] == (dx < -PITCH/2) and
                    abs(dx + PITCH*int(f["wrap"]) - f["step"]) < .00001, f"Wrap mismatch {i}")
    def near(i):
        return frames[max(0, i-1):i+2]
    slow = [i for i, s in enumerate(spans) if s > 25]
    pairs = [i for i in slow if i+1 < len(spans) and spans[i+1] < 12]
    near_wrap = {k for i in wraps for k in (i-1, i, i+1)}
    elapsed = sum(spans)
    return dict(frames=len(frames), elapsed_ms=elapsed, intervals_ms=stats(spans),
                worst_window=near(spans.index(max(spans))), over_25=len(slow),
                over_33_333=sum(s > 1000/30 for s in spans),
                over_25_per_10s=10000*len(slow)/elapsed,
                slow_then_under_12=pairs, slow_unpaired_at_end=spans[-1] > 25,
                slow_pull_frames=[i for i in slow if frames[i]["input_tick"] >= 0],
                wrap_count=len(wraps), pitch_lengths=distance/PITCH,
                slow_at_wrap=[i for i in wraps if spans[i] > 25],
                slow_within_one_draw=sorted(near_wrap.intersection(slow)),
                wrap_windows=[near(i) for i in wraps],
                reflection_max_m=max(f["drift"] for f in frames) if decks else None,
                simulation_mps=distance*60/len(frames) if paired else None,
                wall_mps=None if paired else 1000*distance/elapsed,
                # Same-draw spatial residuals include phase lag between engine clock and draw.
                wall_abs_residual_mm=None if paired else stats(
                    abs(f["step"]*1000-SPEED*f["ms"]) for f in frames))


def inspect(folder, digest):
    r = read(folder/"receipt.json")
    t = read(folder/"train.json")
    rows = read(folder/"trace.json")
    c, paired = r["collector"], r["paired_sweep"]
    mode = "paired" if paired else "collector" if c else "foot"
    require(r["sha256"].upper() == digest and r["private_desktop"] and not r["exit"]
            and r["foreground_samples"] > 0 and r["clip_same"] and not any(
                r[k] for k in ("uncapped","inject_drift","shots","pulse_detail","six_workers",
                               "save_window","no_train","empty_viewport")), folder)
    require(all(r[k] == t[k] for k in ("game_pacing","fps_cap","vsync_mode"))
            and (not paired or not c and not r["game_pacing"])
            and (r["game_pacing"] or (r["fps_cap"],r["vsync_mode"]) == (60,0)), "Pacing")
    require(r["scripts_sha256"]["observer"] == sha(folder.parent/"probe.gd.txt")
            and (folder.parent/"connected.sha256").read_text().strip() == sha(HERE/"connected-train.py"),
            "Observer or wrapper mismatch")
    duration = r["process"]["launch_to_exit_us"]
    measured = train_load.measurement(t, rows, duration, folder.name, paired, c)
    require(all(r[k] == v for k,v in measured.items()), "Draw receipt mismatch")
    require(connected["validate"](rows,t) == read(folder/"cadence.json") and
            t["picked"] + t["remaining"] == 100_000_000, "Cadence or conservation")
    groups = {p:[f for f in rows if f["pose"] == p] for p in measured["poses"]}
    if paired:
        for a,b in zip(groups["control"], groups["sweep"], strict=True):
            require(all(a[k] == b[k] for k in ("eye","step","x","wrap")), "Unmatched control")
        require(read(folder/"paired.json")["matched_frames"] == 558, "Missing fixed pair")
    poses = {}
    for pose, frames in groups.items():
        decks = t[pose]["decks"]
        require(decks == (0 if t["low"] else 2), "Reflection decks")
        poses[pose] = analyze(frames, paired, decks)
    suction = work(groups["sweep"], t["connected"]["capacity"])
    require(suction["picked"] == t["picked"], "Pickup mismatch")
    return dict(path=str(folder), mode=mode, protocol=t["connected"], low=t["low"],
                gpu=t["gpu"], window=t["window"], game_pacing=r["game_pacing"],
                fps_cap=t["fps_cap"], vsync_mode=t["vsync_mode"], scripts=r["scripts_sha256"],
                poses=poses, sweep=suction, trace_sha256=sha(folder/"trace.json"))


def self_test():
    rows = []
    x = 1
    for i in range(558):
        ms = 30 if i == 2 else 9 if i == 3 else 1000/60
        step = ms*SPEED/1000
        wrap = x < step
        x += PITCH*int(wrap)-step
        rows.append(dict(ms=ms, step=step, expected_step=step, wrap=wrap, drift=0, x=x,
                         taken=int(i in (0, 552)), input_tick=i if i%6 == 0 else -1, pulse_ms=0))
    a = analyze(rows, False, 0)
    w = work(rows, 2)
    require(a["slow_then_under_12"] == [2] and a["reflection_max_m"] is None and
            abs(a["wall_mps"]-SPEED)<1e-6 and analyze(rows,True,2)["wall_mps"] is None and
            w["bin_full_tick"] == 552 and not w["productive_all_thirds"]
            and w["longest_miss_streak"] == 91, "Synthetic metrics")
    for key,value in (("wrap",True),("drift",.01),("step",1)):
        bad = rows.copy()
        bad[2] = dict(rows[2], **{key:value})
        try:
            analyze(bad,False,2)
        except ValueError:
            continue
        raise ValueError(f"Accepted corrupt {key}")
    print("Synthetic motion, sparse pickup, cadence and fault checks PASS")


def main():
    if sys.argv[1:] == ["--self-test"]:
        connected["self_check"]()
        return self_test()
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--package", type=Path, required=True)
    ap.add_argument("--output", type=Path, required=True)
    ap.add_argument("runs", nargs="+", type=Path)
    args = ap.parse_args()
    digest = sha(args.package)
    require(len(set(p.resolve() for p in args.runs)) == len(args.runs), "Repeated run")
    results = []
    for root in args.runs:
        normal,low = [inspect(root/name, digest) for name in ("1920x1080","1280x720-low")]
        require(all(normal[k] == low[k] for k in ("scripts","mode","game_pacing","gpu","protocol")),
                "Unmatched presets")
        if normal["mode"] != "foot":
            def pickups(row):
                return [(f["input_tick"], f["taken"]) for f in read(Path(row["path"])/"trace.json")
                        if f["input_tick"] >= 0]
            require(pickups(normal) == pickups(low), "Unmatched deterministic pickups")
        results.extend([normal,low])
    require(len({r["gpu"] for r in results}) == 1, "Different adapters")
    for r in results:
        s, p = r["sweep"], r["poses"]["sweep"]
        print(r["path"],r["mode"],"productive",s["productive"],"/",s["attempts"],
              "thirds",[a["pieces"] for a in s["thirds_186_ticks"]],
              "last hit",s["last_hit_tick"],">25ms",p["over_25"],"wrap ±1",p["slow_within_one_draw"])
    with args.output.open("x",encoding="utf8") as f:
        json.dump(dict(sha256=digest, runs=results, limits=[
            "Staged Motor XI. Only collector exercises held input. Foot and paired use direct alternate pulls.",
            "First attempt is first recorded sweep draw, not cold-launch latency. One overdue attempt per draw.",
            "No exact dispatch instant, hardware input latency, monitor presentation or audible timing.",
            "Draw phases include scheduling. GPU counters may lag. Low has no platform reflection.",
            "Paired is fixed-step. Real-time spatial residuals include draw/clock phase differences.",
            "Miss cause, uninterrupted productive duration and 15-second dirty autosave cannot be inferred.",
            "Null bin_full_tick means capacity not reached. Thirds use nominal ticks, not draw wall time."
        ]),f,indent=2,allow_nan=False)


if __name__ == "__main__":
    main()
