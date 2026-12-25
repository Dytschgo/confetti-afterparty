"""Check the observed 593 ms submission cadence against two other periods.
Use only full real-time train runs. This measures event timing, not GPU cost.
"""
import argparse
from bisect import bisect_left
import json
from pathlib import Path


def measure(frames):
    clock = 0.0
    events = []
    for i, frame in enumerate(frames):
        clock += frame["ms"]
        if i and frame["submit_ms"] > 6:
            events.append(clock)
    if not events:
        return {"events": 0, "over_25": sum(f["ms"] > 25 for f in frames), "hits_and_complete_windows": {}, "repeat_hits_and_trials": {}}
    # Exclude the anchor and the partial final window. Each window counts once.
    times = [t - events[0] for t in events[1:]]
    windows = {}
    repeats = {}
    for period in (550, 593.333, 650):
        n = int((clock - events[0] - 25) / period)
        hits = sum(any(abs(t - k * period) <= 25 for t in times) for k in range(1, n+1))
        windows[str(period)] = [hits, max(0, n)]
        # A stray first submit can throw off a full pose. Also check every
        # eligible event once for a repeat one period later. These windows
        # may overlap and must not be counted as independent samples.
        trials = repeat = 0
        for event in events:
            target = event + period
            if target + 25 > clock:
                break
            trials += 1
            idx = bisect_left(events, target - 25)
            repeat += int(idx < len(events) and events[idx] <= target + 25)
        repeats[str(period)] = [repeat, trials]
    return {"events": len(events), "over_25": sum(f["ms"] > 25 for f in frames),
            "hits_and_complete_windows": windows, "repeat_hits_and_trials": repeats}


def analyze(folder):
    trace, = folder.glob("*/trace.json")
    report = json.loads(trace.with_name("train.json").read_text())
    receipt = json.loads(trace.with_name("receipt.json").read_text())
    no_train = receipt.get("no_train", False)
    empty = receipt.get("empty_viewport", False)
    if (empty != report.get("empty_viewport", False)
            or empty and (no_train or receipt["fps_cap"] not in (0,60) or report["picked"] or report["remaining"])):
        raise ValueError("Invalid empty viewport receipt")
    if (receipt["exit"] or not receipt["private_desktop"] or not receipt["clip_same"]
            or receipt["fps_cap"] != report["fps_cap"] or no_train != report.get("no_train", False)
            or (no_train and report.get("hidden_train_meshes", 0) <= 0)):
        raise ValueError("Invalid run")
    data = json.loads(trace.read_text())
    rows = {}
    for pose in ("standing", "walking", "sweep"):
        frames = [r for r in data if r["pose"] == pose]
        if not frames or len(frames) != report[pose]["frames"] or sum(r["ms"] for r in frames) < 9299.999:
            raise ValueError("Expected all real-time train poses")
        if empty:
            if (report[pose]["empty_checks"] != len(frames) or report[pose]["pulses"]
                    or any(r["input_tick"] != -1 or r["taken"] or r["pulse_ms"] for r in frames)):
                raise ValueError("Unexpected gameplay in empty viewport")
        elif no_train:
            if (report[pose]["pulses"] != (93 if pose == "sweep" else 0)
                    or any(r[k] for r in frames for k in ("x", "step", "expected_step", "wrap", "drift"))):
                raise ValueError("Invalid stationary train control")
        elif sum(r["wrap"] for r in frames) < 3:
            raise ValueError("Expected three or more live train wraps")
        rows[pose] = measure(frames)
    return {"run": str(folder), "receipt": receipt, "poses": rows}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", type=Path, nargs="+")
    print(json.dumps([analyze(path) for path in parser.parse_args().folders], indent=2))
