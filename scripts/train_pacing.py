"""Compare matched 60 FPS and uncapped real-time Express or empty-window traces."""

import argparse
import json
import math
import re
from collections import Counter
from pathlib import Path
from statistics import median

from train_input_check import PHASES, WINDOW_US, validate


POSES = ("standing", "walking", "sweep")


def measure(rows):
    slow = [i for i, row in enumerate(rows) if row["ms"] > 25]
    following = [rows[i+1]["ms"] for i in slow if i+1 < len(rows)]
    waits = [rows[i]["wait_process_ms"] for i in slow]
    dominant = Counter(max(PHASES, key=rows[i].get) for i in slow)
    wraps = [r["ms"] for r in rows if r.get("wrap")]
    return dict(frames=len(rows), over25=len(slow), next_observed=len(following),
                next_under12=sum(ms < 12 for ms in following),
                slow_largest_phase=dict(dominant), slow_wait_median_ms=median(waits) if waits else None,
                wrap_ms=wraps, wraps_over25=sum(ms > 25 for ms in wraps))


def read_run(folder):
    folder = folder.resolve()
    trace_path, = folder.glob("*/trace.json")
    root = trace_path.parent
    receipt, report = [json.loads((root / name).read_text()) for name in ("receipt.json", "train.json")]
    cap = receipt["fps_cap"]
    empty = receipt.get("empty_viewport", False)
    if (receipt["exit"] or not receipt["private_desktop"] or not receipt["clip_same"]
            or receipt["foreground_samples"] <= 0 or cap not in (0, 60) or report["fps_cap"] != cap
            or empty != report.get("empty_viewport", False) or "simulation_hz" in report
            or any(source.get(flag) for source in (report, receipt)
                   for flag in ("no_train", "pulse_detail", "six_workers", "worker_limit", "inject_drift"))):
        raise ValueError(f"{folder}: expected successful uninstrumented real-time run")
    preset = root.name.split("-uncapped")[0].removesuffix("-empty-viewport")
    suffix = ("-uncapped" if not cap else "") + ("-empty-viewport" if empty else "")
    if preset not in ("1920x1080", "1280x720-low") or root.name != preset + suffix:
        raise ValueError(f"{folder}: preset or mode mismatch")
    key = (receipt["sha256"].lower(), (folder / "probe.sha256").read_text().strip().lower(), preset)
    if not all(re.fullmatch("[0-9a-f]{64}", digest) for digest in key[:2]):
        raise ValueError(f"{folder}: missing build or probe hash")
    trace = json.loads(trace_path.read_text())
    if any("detail" in row for row in trace):
        raise ValueError(f"{folder}: instrumented frames")
    validate(trace, report)
    if report["picked"] + report["remaining"] != (0 if empty else 100_000_000):
        raise ValueError(f"{folder}: invalid paper accounting")
    poses = {}
    start = 0
    for pose in POSES:
        info = report[pose]
        rows = trace[start:start+info["frames"]]
        start += len(rows)
        if empty:
            if (info["empty_checks"] != len(rows) or info["pulses"]
                    or any(r["frame"] != i or r["pose"] != pose or r["input_tick"] != -1
                           or r["pulse_ms"] or r["taken"] or r.get("wrap")
                           or any(not math.isfinite(r[k]) or r[k] < 0 for k in PHASES)
                           or not math.isclose(sum(r[k] for k in PHASES), r["ms"], abs_tol=1e-6)
                           for i, r in enumerate(rows))):
                raise ValueError(f"{folder}: malformed empty window {pose}")
        elif (info["decks"] != (0 if preset.endswith("low") else 2)
              or sum(r["wrap"] for r in rows) < 3 or info["drift"] > 1e-5):
            raise ValueError(f"{folder}: missing live train proof in {pose}")
        elapsed = sum(round(r["ms"]*1000) for r in rows)
        if not rows or not elapsed-round(rows[-1]["ms"]*1000) < WINDOW_US <= elapsed:
            raise ValueError(f"{folder}: wrong window duration in {pose}")
        poses[pose] = measure(rows)
    if start != len(trace):
        raise ValueError(f"{folder}: unexpected extra frames")
    return key, dict(folder=str(folder), mode="empty" if empty else "train", cap=cap, poses=poses,
                     cpu_pct=[receipt["cpu_pre_pct"], receipt["cpu_post_pct"]])


def compare(folders):
    runs = [read_run(folder) for folder in folders]
    if len({key for key, _ in runs}) != 1 or len({r["folder"] for _, r in runs}) != len(runs):
        raise ValueError("Use distinct captures of one executable, probe and resolution")
    results = {}
    for mode in sorted({r["mode"] for _, r in runs}):
        group = [r for _, r in runs if r["mode"] == mode]
        if 2*sum(r["cap"] == 60 for r in group) != len(group):
            raise ValueError(f"{mode}: supply equal numbers of capped and uncapped runs")
        totals = results[mode] = {}
        for cap in (60, 0):
            rows = [p for r in group if r["cap"] == cap for p in r["poses"].values()]
            summary = {k: sum(p[k] for p in rows) for k in
                       ("frames", "over25", "next_observed", "next_under12", "wraps_over25")}
            totals[str(cap)] = dict(summary, seconds=len(rows)*WINDOW_US/1e6,
                                    wraps=sum(len(p["wrap_ms"]) for p in rows),
                                    slow_wait_largest=sum(p["slow_largest_phase"].get("wait_process_ms", 0)
                                                          for p in rows))
        totals["capped_minus_uncapped_over25"] = totals["60"]["over25"] - totals["0"]["over25"]
    return dict(build_probe_preset=runs[0][0], totals=results, runs=[r for _, r in runs],
                notes="Count intervals starting in each 9.3 s window. No follow-up across boundaries. "
                      "Empty pose labels denote time windows only. Wait includes pacing, scheduling and physics. "
                      "Private desktop wall intervals do not measure display presentation or GPU stalls.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", nargs="+", type=Path)
    try:
        print(json.dumps(compare(parser.parse_args().folders), indent=2))
    except (KeyError, OSError, RuntimeError, ValueError) as error:
        parser.error(str(error))
