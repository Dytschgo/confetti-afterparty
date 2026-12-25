"""Measure the packaged ride-on collector against the live Express. Windows, private desktop, Dummy."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import uuid

HERE = Path(__file__).resolve().parent


def check_saves(path, report, trace, legacy):
    """Replay the expected dirty clock at physics tick granularity, including catch-up draws."""
    events = report["checkpoints"]
    expected = [0, 900] if legacy else [899]  # zero-based sweep ticks
    if report["initial_bin"] or [e["tick"] for e in events] != expected:
        raise RuntimeError("Unexpected checkpoint schedule or initial load")
    timer = generation = total = prefix = 0
    dirty = False
    last = None
    for r in trace:
        if (r["start_us"] != last and r["frame"]) or r["end_us"]-r["start_us"] != round(r["ms"]*1000):
            raise RuntimeError("Collector clock discontinuity")
        last = r["end_us"]
        if (r["generation_start"], r["dirty_start"]) != (generation, dirty) or not math.isclose(
                r["timer_start"], timer/60, abs_tol=1e-6):
            raise RuntimeError("Unexpected timer carry")
        cost = count = 0
        for tick in range(r["tick_start"], r["tick"]):
            if tick == r["input_tick"] and r["taken"]:
                total += r["taken"]
                dirty = True
                if tick < 558:
                    prefix = total
            timer += int(legacy or dirty)
            if dirty and timer >= 900:
                event = events[generation]
                if (r["pose"] != "sweep" or event["frame"] != r["frame"] or event["tick"] != tick
                        or not event["ok"] or not event["dirty_before"] or event["dirty_after"]
                        or (event["old"], event["new"], event["bin"], event["removed"]) !=
                           (generation, generation+1, total, total)
                        or not r["start_us"] <= event["start_us"] < event["finish_us"] <= r["end_us"]
                        or event["duration_us"] != event["finish_us"]-event["start_us"]):
                    raise RuntimeError("Checkpoint event mismatch")
                timer, dirty = 0, False
                generation += 1
                count += 1
                cost += event["duration_us"]
        if ((r["generation"], r["saves"], r["dirty"], r["bin"]) != (generation, count, dirty, total)
                or not math.isclose(r["timer_end"], timer/60, abs_tol=1e-6)
                or round(r["checkpoint_ms"]*1000) != cost or cost > round(r["sim_ms"]*1000)):
            raise RuntimeError("Collector clock, load or write mismatch")
    rows = [r for r in trace if r["pose"] == "sweep"]
    if (rows[0]["taken"] <= 0 or total <= prefix or total != report["picked"]
            or (generation, total, dirty) != (len(expected), report["end_bin"], report["end_dirty"])
            or generation != report["end_generation"]):
        raise RuntimeError("Incomplete collector save window")
    for e in events:
        raw = (path / "isolated" / f"tour-{e['new']%2}.save").read_bytes()
        checksum, body = raw.splitlines()
        if hashlib.sha256(body).hexdigest().encode() != checksum:
            raise RuntimeError("Checkpoint checksum failed")
        data = json.loads(body)
        if (data["seq"], data["bin"], data["removed"]) != (e["new"], e["bin"], e["removed"]):
            raise RuntimeError("On-disk checkpoint mismatch")
    return dict(legacy_timer=legacy, prefix_558_picked=prefix, first_ms=rows[0]["ms"],
                checkpoints=[dict(e, frame_ms=rows[e["frame"]]["ms"]) for e in events])


def summarize(path, save_window=False, legacy=False):
    report = json.loads((path / "train.json").read_text())
    trace = json.loads((path / "trace.json").read_text())
    if not (report["stage"] == 8 and report["start_live"] == 100_000_000 and
            report["boarded"] and report["carriage_meshes"] and
            report["remaining"] + report["picked"] == 100_000_000 and report["picked"] > 0):
        raise RuntimeError("Missing real seated Express or pickup evidence")
    result = {}
    if bool(report.get("save_window")) != save_window:
        raise RuntimeError("Collector save-window flag mismatch")
    if save_window:
        receipt = json.loads((path / "receipt.json").read_text())
        saved = result["save_window"] = check_saves(path, report, trace, legacy)
        saved["cpu_screen_failed"] = max(receipt["cpu_pre_pct"], receipt["cpu_post_pct"]) > 15
        print("save window", saved)
    for pose, name in (("standing", "parked"), ("walking", "driving"), ("sweep", "driving_with_suction")):
        frames = [row for row in trace if row["pose"] == pose]
        wraps = []
        now = 0
        for row in frames:
            now += round(row["ms"] * 1000)
            if row["wrap"]:
                wraps.append(dict(frame=row["frame"], elapsed_ms=now/1000, frame_ms=row["ms"]))
        if len(wraps) < 3 or report[pose]["decks"] != (0 if report["low"] else 2):
            raise RuntimeError("Incomplete train or platform coverage")
        item = result[name] = dict(report[pose], elapsed_ms=now/1000, crossings=wraps,
            loop_intervals_ms=[round(b["elapsed_ms"]-a["elapsed_ms"], 3) for a, b in zip(wraps, wraps[1:])],
            over_20ms=sum(row["ms"] > 20 for row in frames),
            over_33ms=sum(row["ms"] > 1000/30 for row in frames),
            over_50ms=sum(row["ms"] > 50 for row in frames),
            top_five=sorted(frames, key=lambda row: -row["ms"])[:5],
            productive=sum(row["taken"] > 0 for row in frames),
            taken=sum(row["taken"] for row in frames))
        for key in ("gpu_ms", "render_cpu_ms", "sim_ms", "pulse_ms"):
            values = sorted(row[key] for row in frames if key != "pulse_ms" or row["input_tick"] >= 0)
            if values:
                item[key + "_p95"] = values[math.ceil(len(values)*.95)-1]
        print(name, "p95 ms", item["p95"], "over 33.33 ms", item["over_33ms"],
              "wrap intervals", item["loop_intervals_ms"], "taken", item["taken"])
    (path / "collector.json").write_text(json.dumps(result, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--preset", choices=("normal", "low", "both"), default="both")
    parser.add_argument("--game-pacing", action="store_true", help="Respect packaged FPS cap and VSync instead of fixed 60 FPS")
    parser.add_argument("--save-window", action="store_true", help="Extend suction to 1,218 ticks and verify the 900-tick checkpoint")
    parser.add_argument("--expect-legacy-timer", action="store_true", help="Check the pre-fix idle timer instead (requires --save-window)")
    args = parser.parse_args()
    if args.expect_legacy_timer and not args.save_window:
        parser.error("--expect-legacy-timer requires --save-window")
    if args.save_window and args.game_pacing:
        parser.error("--save-window requires the fixed 60 fps cap")
    sys.path.insert(0, str(HERE.parent))
    bench = runpy.run_path(str(HERE.parent / "benchmark-tour.py"))
    digest = bench["sha"](args.package)
    if digest != args.sha256.upper():
        parser.error("Candidate SHA-256 mismatch")
    out = HERE.parents[1] / "evidence" / ("collector-train-" + uuid.uuid4().hex[:12])
    out.mkdir(parents=True)
    print(out, flush=True)
    with tempfile.TemporaryDirectory(prefix="ExpressRide-") as folder:
        home = Path(folder)
        shutil.copyfile(args.package, home / "Test.exe")
        probe = home / "collector_train.gd"
        shutil.copyfile(HERE / "collector-train.gd.txt", probe)
        (out / "probe.sha256").write_text(bench["sha"](probe))
        (home / "override.cfg").write_text(
            '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
            f'[autoload]\nProbe="{probe.as_posix()}"\n'
            '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n'
            + ('[collector_probe]\nsave_window=true\n' if args.save_window else ''), encoding="utf-8")
        previous = None
        for preset, label in (("normal", "1920x1080"), ("low", "1280x720-low")):
            if args.preset in ("both", preset):
                if args.save_window:
                    players = subprocess.check_output(["tasklist", "/fi", "imagename eq ConfettiAfterparty.exe", "/fo", "csv", "/nh"],
                                                      creationflags=subprocess.CREATE_NO_WINDOW, timeout=10)
                    if b'"confettiafterparty.exe"' in players.lower():
                        raise RuntimeError("Active playtest")
                bench["run"](home, out, digest, label, train=True, game_pacing=args.game_pacing)
                summarize(out / label, args.save_window, args.expect_legacy_timer)
                if args.save_window:
                    rows = json.loads((out / label / "trace.json").read_text())
                    pickups = [r["taken"] for r in rows if r["input_tick"] >= 0]
                    if previous is not None and previous != pickups:
                        raise RuntimeError("Preset pickup divergence")
                    previous = pickups


if __name__ == "__main__":
    main()
