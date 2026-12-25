"""Summarize matched private-desktop train runs. No engine or audio launches."""
import argparse
import json
import math
from pathlib import Path
from statistics import median


def read_run(folder):
    files = list(folder.glob("*/paired.json"))
    if len(files) != 1:
        raise ValueError(f"{folder}: expected one paired sweep")
    root = files[0].parent
    receipt = json.loads((root / "receipt.json").read_text())
    report = json.loads((root / "train.json").read_text())
    data = json.loads((root / "trace.json").read_text())
    if (receipt["exit"] or not receipt["private_desktop"] or not receipt["clip_same"]
            or receipt["fps_cap"] != report["fps_cap"] or report["simulation_hz"] != 60):
        raise ValueError(f"{folder}: incomplete run or invalid timing mode")
    controls, sweeps = data[:558], data[558:]
    if len(sweeps) != 558 or sum(x["wrap"] for x in sweeps) != 3:
        raise ValueError(f"{folder}: incomplete trace")
    for i, (a, b) in enumerate(zip(controls, sweeps)):
        if (a["pose"] != "control" or b["pose"] != "sweep" or a["frame"] != i
                or a["taken"] or a["drift"] or b["drift"] or b["input_tick"] != (i if i % 6 == 0 else -1)
                or any(a[k] != b[k] for k in ("frame", "eye", "wrap", "step", "x"))):
            raise ValueError(f"{folder}: route mismatch at frame {i}")
    if sum(x["taken"] for x in sweeps) != report["picked"] or report["picked"] + report["remaining"] != 100_000_000:
        raise ValueError(f"{folder}: paper accounting failed")
    detail = report.get("pulse_detail", False)
    workers = report.get("worker_limit")
    if (receipt.get("pulse_detail", detail) != detail or receipt.get("worker_limit", workers) != workers
            or sum("detail" in r for r in data) != (93 if detail else 0)):
        raise ValueError(f"{folder}: inconsistent instrumentation")
    key = (receipt["sha256"], (folder / "probe.sha256").read_text().strip(), root.name,
           report["fps_cap"], detail, workers, receipt.get("six_workers", False))
    quiet = max(receipt["cpu_pre_pct"], receipt["cpu_post_pct"]) <= 15
    return key, quiet, controls, sweeps


def describe(traces):
    durations, pulls = [], []
    slow = fast_after = near_wrap = 0
    for frames in traces:
        for i, row in enumerate(frames):
            durations.append(row["ms"])
            if row["taken"]:
                pulls.append(row["pulse_ms"])
            if row["ms"] > 25:
                slow += 1
                fast_after += int(i + 1 < len(frames) and frames[i+1]["ms"] < 12)
                near_wrap += int(any(x["wrap"] for x in frames[max(i-1, 0):i+2]))
    def stats(values):
        if not values:
            return None
        return dict(median_ms=median(values), p95_ms=sorted(values)[math.ceil(.95*len(values))-1])
    return dict(frames=len(durations), interval=stats(durations), over_25ms=slow,
                followed_by_under_12ms=fast_after, slow_within_one_of_wrap=near_wrap,
                productive_pulses=len(pulls), productive_cpu=stats(pulls))


def summarize(folders):
    runs = [read_run(path) for path in folders]
    if len({path.resolve() for path in folders}) != len(folders) or len({r[0] for r in runs}) != 1:
        raise ValueError("Use distinct runs of the same executable, probe, preset, frame cap, instrumentation and worker limit")
    if any([x["taken"] for x in r[3]] != [x["taken"] for x in runs[0][3]] for r in runs):
        raise ValueError("Runs disagree on per-frame pickup counts")
    quiet = [run for run in runs if run[1]]
    def group(rows):
        return {label: describe([r[i] for r in rows]) for i, label in [(2, "control"), (3, "sweep")]}
    return dict(identity=runs[0][0], folders=[str(p) for p in folders], all_runs=group(runs),
                cpu_screened_count=len(quiet), cpu_screened=group(quiet) if len(quiet) >= 3 else None)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", type=Path, nargs="+", help="train-* evidence directories for one configuration")
    print(json.dumps(summarize(parser.parse_args().folders), indent=2))
