"""Audit a train probe's input schedule and wall phases offline, without Godot."""

import argparse
import json
import math
from pathlib import Path


PHASES = ("probe_ms", "sim_ms", "wait_process_ms", "update_ms", "submit_ms")
WINDOW_US = 9_300_000
PERIOD_US = 100_000


def _us(row, key, label):
    # These clocks are differences of integer microsecond timestamps. Reject
    # sub-microsecond values rather than letting rounding alter the schedule.
    value = row.get(key)
    if type(value) not in (float, int) or not math.isfinite(value) or value < 0:
        raise RuntimeError(f"{label}: invalid {key}")
    micros = value * 1000
    if abs(micros - round(micros)) > 1e-5:
        raise RuntimeError(f"{label}: invalid timestamp precision for {key}")
    return round(micros)


def validate(trace, report):
    """Raise RuntimeError on inconsistent gameplay traces and return cadence diagnostics."""
    extended = report.get("save_window", False)
    if extended and (extended is not True or report.get("collector_hz") != 60
                     or report.get("active_ticks") != 1218 or report.get("fps_cap") != 60
                     or "simulation_hz" in report or "drive_hz" in report
                     or any(report.get(k) for k in ("game_pacing", "empty_viewport", "no_train", "inject_drift"))):
        raise RuntimeError("Invalid collector save window mode")
    if report.get("empty_viewport") or report.get("inject_drift"):
        return {"skipped": True}
    paired = "simulation_hz" in report
    if paired and report["simulation_hz"] != 60:
        raise RuntimeError("Expected 60 Hz paired simulation")
    drive_clock = "drive_hz" in report
    if drive_clock and report["drive_hz"] != 60:
        raise RuntimeError("Expected a 60 Hz drive")
    poses = ("control", "sweep") if paired else ("standing", "walking", "sweep")
    offset = picked = 0
    starts = []
    for pose in poses:
        window = 20_300_000 if extended and pose == "sweep" else WINDOW_US
        ticks = window * 60 // 1_000_000
        completed = 0
        summary = report.get(pose, {})
        size = summary.get("frames")
        if type(size) is not int or size <= 0 or offset + size > len(trace) or (paired and size != 558):
            raise RuntimeError(f"{pose}: invalid frame count")
        elapsed = pulses = 0
        wraps = []
        for i in range(size):
            row = trace[offset+i]
            label = f"{pose}[{i}]"
            if row.get("pose") != pose or row.get("frame") != i:
                raise RuntimeError(f"{label}: trace order mismatch")
            if not paired and elapsed >= window and (not extended or completed >= ticks):
                raise RuntimeError(f"{label}: frame after sampling window")
            interval = _us(row, "ms", label)
            phases = [_us(row, key, label) for key in PHASES]
            if not interval or sum(phases) != interval:
                raise RuntimeError(f"{label}: wall phases do not partition frame")
            cost = _us(row, "pulse_ms", label)
            if cost > phases[1]:
                raise RuntimeError(f"{label}: pulse exceeds simulation phase")

            # Dispatch is decided at the previous post_draw, *before* adding
            # this interval. One overdue attempt per draw, including misses.
            due = pose == "sweep" and (i % 6 == 0 if paired else elapsed >= PERIOD_US * pulses)
            if extended:
                due = due and pulses * 6 < ticks
            expected = 6*pulses if due else -1
            if row.get("input_tick") != expected:
                raise RuntimeError(f"{label}: expected input tick {expected} at {elapsed} us")
            if extended:
                target = min(ticks, 1 + elapsed * 60 // 1_000_000)
                if pose == "sweep":
                    target = min(target, (pulses+1)*6)
                if (row["tick_start"], row["tick"]) != (completed, target):
                    raise RuntimeError(f"{label}: collector tick mismatch")
                completed = target
            taken = row.get("taken")
            if type(taken) is not int or taken < 0:
                raise RuntimeError(f"{label}: invalid pickup count")
            if due:
                if drive_clock:
                    # This fixed kit holds RMB on a dense, reachable 100M floor.
                    # The 700 ms piston fires every seventh 100 ms pull.
                    ready = pulses % 7 == 0
                    if row.get("piston_ready") is not ready:
                        raise RuntimeError(f"{label}: wrong piston phase")
                    power = 66528 * (4 + min(4, pulses // 3)) // 4
                    # A partially exhausted patch can yield less than the limit.
                    if not 0 < taken <= power * (8 if ready else 2):
                        raise RuntimeError(f"{label}: wrong drive yield")
                starts.append(elapsed)
                pulses += 1
                picked += taken
            elif cost or taken or "detail" in row:
                raise RuntimeError(f"{label}: pulse data outside scheduled input")
            if paired and row.get("wrap"):
                wraps.append(i)
            elapsed += interval
        if paired:
            # Start 114.5 ticks from the first wrap; 10.3 m pitch at 3.7 m/s.
            expected_wraps = [math.floor(114.5 + turn * 60 * 103 / 37) for turn in range(3)]
            if wraps != expected_wraps:
                raise RuntimeError(f"{pose}: unexpected paired wraps {wraps}")
        elif elapsed < window or (extended and completed != ticks):
            raise RuntimeError(f"{pose}: truncated sampling window")
        if pulses != summary.get("pulses") or pulses != (window // PERIOD_US if pose == "sweep" else 0):
            raise RuntimeError(f"{pose}: incomplete pulse schedule")
        offset += size
    if offset != len(trace) or picked != report.get("picked"):
        raise RuntimeError("Trace length or pickup total mismatch")
    gaps = [b-a for a, b in zip(starts, starts[1:])]
    return {"mode": "paired" if paired else "real-time", "attempts": len(starts),
            "picked": picked, "dispatch_frame_gap_us": [min(gaps), max(gaps)]}


def _negative_checks(trace, report):
    """Mutate copies in memory. Each fault must fail for its intended reason."""
    first = next(i for i, row in enumerate(trace) if row["pose"] == "sweep")
    a, b = trace[first:first+2]
    # Shift a real attempt by one frame, retaining totals and phase budgets.
    shifted = [dict(b, frame=0), dict(a, frame=1)]
    cases = [
        ("expected input tick", shifted),
        ("invalid probe_ms", [dict(a, probe_ms=-1)]),
        ("invalid pulse_ms", [dict(a, pulse_ms=math.nan)]),
        ("wall phases", [dict(a, ms=a["ms"]+0.01)]),
        ("pulse exceeds", [dict(a, pulse_ms=a["sim_ms"]+0.01)]),
        ("pulse data outside", [a, dict(b, taken=1)]),
    ]
    if "drive_hz" in report:
        cases.extend([("wrong piston phase", [dict(a, piston_ready=False)]),
                      ("wrong drive yield", [dict(a, taken=532225)])])
    if report.get("save_window"):
        cases.append(("collector tick mismatch", [dict(a, tick=a["tick"]+1)]))
    if "simulation_hz" in report:
        cases.append(("unexpected paired wraps", [dict(a, wrap=True)]))
    else:
        # Move the second deadline to the exact end of the preceding row.
        # That row still cannot fire: its decision uses its own start time.
        second = next(i for i in range(first+1, len(trace)) if trace[i]["input_tick"] == 6)
        early = trace[first:second-1]
        gap = PERIOD_US - sum(round(row["ms"] * 1000) for row in early)
        if early and gap > 0:
            row = early[-1]
            cases.append(("expected input tick", [
                *early[:-1], dict(row, ms=row["ms"]+gap/1000, wait_process_ms=row["wait_process_ms"]+gap/1000),
                trace[second-1],
            ]))
    for reason, rows in cases:
        altered = trace.copy()
        altered[first:first+len(rows)] = rows
        try:
            validate(altered, report)
        except RuntimeError as error:
            if reason not in str(error):
                raise
        else:
            raise RuntimeError(f"Missed negative control: {reason}")
    return len(cases)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="+", type=Path, help="train evidence directories")
    parser.add_argument("--self-check", action="store_true", help="also test corrupted copies in memory")
    args = parser.parse_args()
    for path in args.paths:
        files = sorted(path.rglob("train.json"))
        if not files:
            parser.error(f"No train.json under {path}")
        for file in files:
            report = json.loads(file.read_text())
            trace = json.loads(file.with_name("trace.json").read_text())
            result = validate(trace, report)
            if args.self_check and not result.get("skipped"):
                result["faults_rejected"] = _negative_checks(trace, report)
            print(file.parent, json.dumps(result))


if __name__ == "__main__":
    main()
