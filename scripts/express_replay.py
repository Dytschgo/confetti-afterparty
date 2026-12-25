"""Explain Express pickup differences from two saved real-time train traces.

Reconstruct full brush budgets independently of the recorded pickup counts.
This models the probe's stage-8 kit on dense paper, not geometry or input latency.
"""

import argparse
import json
from pathlib import Path

from train_input_check import validate


# verify/train_motion_probe.gd: rank 5, motor 4, skills 2/1/2, elite 3/3/2,
# stock workshop. tour.gd: power_for_motor, power and _capacity_for.
MOTOR = 4
BASE = int(13200 * (1 + MOTOR * 0.45 + MOTOR * MOTOR * 0.035) * (1 + 2 * 0.25))
CAPACITY = (200_000 + MOTOR * 50_000) * (1 << 5) * 2


def replay(frames=None):
    """Return scheduled pulls for a legacy trace, or ideal 60 Hz held RMB."""
    fixed = frames is None
    boost = previous_dt = cooldown = 0.0
    chain = held = elapsed_us = 0
    pulls = []
    for i in range(558 if fixed else len(frames)):
        if fixed:
            # grand_tour.gd _physics_process advances both clocks before input.
            boost = max(0.0, boost - 1 / 60)
            cooldown -= 1 / 60
            due = cooldown <= 0.000001
        else:
            # Independent of row.taken. The probe polls the previous frame's
            # post_draw timestamp and catches up at most one pulse per draw.
            due = elapsed_us >= len(pulls) * 100_000
        if due:
            ready = boost <= 0
            power = BASE + int(BASE * min(4, chain // 6) * 0.25)
            budget = power * 2 * (4 if ready else 1)  # rank >= 4 RMB, charged Piston
            take = min(budget, CAPACITY - held)
            pulls.append(dict(pulse=len(pulls), frame=i, ready=ready,
                              cooldown_ms=round(boost * 1000, 6), budget=budget, taken=take))
            held += take
            if held == CAPACITY:
                held = 0  # Auto-transfer, no Easy Empty bonus
            chain = min(24, chain + 2)
            if ready:
                boost = 0.7
            cooldown = 0.1
        if not fixed:
            # Legacy _observe decrements AFTER the decision, using the
            # previous interval. Frame zero uses dt=0, even on a charged hit.
            boost = max(0.0, boost - previous_dt)
            interval_us = round(frames[i]["ms"] * 1000)
            previous_dt = interval_us * 0.000001
            elapsed_us += interval_us
    return pulls


def check_pickups(prediction, actual):
    if len(prediction) != len(actual) or len(prediction) != 93:
        raise ValueError("Expected exactly 93 attempts")
    for row, measured in zip(prediction, actual):
        if (row["frame"], row["taken"]) != (measured["frame"], measured["taken"]):
            raise ValueError(f"First trace mismatch at pulse {row['pulse']}: "
                             f"predicted frame {row['frame']} taking {row['taken']}, "
                             f"observed frame {measured['frame']} taking {measured['taken']}")


def read_run(folder, self_check):
    trace_path, = folder.glob("*/trace.json")
    report, receipt = [json.loads(trace_path.with_name(name).read_text())
                       for name in ("train.json", "receipt.json")]
    if (receipt["exit"] or not receipt["private_desktop"] or not receipt["clip_same"]
            or "simulation_hz" in report or receipt["fps_cap"] != report["fps_cap"]
            or any(source.get(key) for source in (receipt, report)
                   for key in ("empty_viewport", "no_train", "pulse_detail", "inject_drift", "game_pacing"))):
        raise ValueError(f"{folder}: expected an unmodified real-time train run")
    trace = json.loads(trace_path.read_text())
    validate(trace, report)
    frames = [row for row in trace if row["pose"] == "sweep"]
    actual = [row for row in frames if row["input_tick"] >= 0]
    if "drive_hz" in report:
        # Pair the independent held-input physics model with dispatch frames
        # from the validated wall clock. A late draw cannot spend a charge.
        starts = []
        elapsed = 0
        for i, row in enumerate(frames):
            if elapsed >= len(starts) * 100_000:
                starts.append(i)
            elapsed += round(row["ms"] * 1000)
        predicted = [dict(pull, frame=frame) for pull, frame in zip(replay(), starts, strict=True)]
    else:
        predicted = replay(frames)
    check_pickups(predicted, actual)
    if report["picked"] + report["remaining"] != 100_000_000:
        raise ValueError("Inconsistent 100M ledger")
    if self_check:
        # Conserve the total while corrupting two adjacent pickup counts.
        fault = actual.copy()
        for i, delta in ((30, 1), (31, -1)):
            fault[i] = dict(actual[i], taken=actual[i]["taken"] + delta)
        try:
            check_pickups(predicted, fault)
        except ValueError as error:
            if "pulse 30:" not in str(error):
                raise
        else:
            raise RuntimeError("Undetected per-pulse pickup corruption")
    identity = (receipt["sha256"], (folder / "probe.sha256").read_text().strip(), receipt["fps_cap"])
    return identity, report["picked"], predicted


def summary(rows):
    return dict(predicted=sum(r["taken"] for r in rows),
                charged=[r["pulse"] for r in rows if r["ready"]],
                bag_clipped=[r["pulse"] for r in rows if r["taken"] < r["budget"]])


def first_difference(left, right):
    return next((dict(left=a, right=b) for a, b in zip(left, right)
                 if a["ready"] != b["ready"] or a["taken"] != b["taken"]), None)


def compare(left, right, self_check=False, pulses=False):
    key, total_a, a = read_run(left, self_check)
    other, total_b, b = read_run(right, self_check)
    if key != other or left.resolve() == right.resolve():
        raise ValueError("Use distinct runs with matching executable, probe and cap")
    fixed = replay()
    budget_gap = sum(x["budget"] - y["budget"] for x, y in zip(a, b))
    predicted_gap = sum(x["taken"] - y["taken"] for x, y in zip(a, b))
    result = dict(
        executable_probe_cap=key, pulse_indices="zero-based", matched_per_run=len(a),
        left=dict(path=str(left), observed=total_a, **summary(a)),
        right=dict(path=str(right), observed=total_b, **summary(b)),
        fixed_60hz_model=summary(fixed),
        first_difference=first_difference(a, b),
        first_vs_fixed=[first_difference(run, fixed) for run in (a, b)],
        gap_left_minus_right=dict(observed=total_a-total_b, piston_budget=budget_gap,
                                  bag_adjustment=predicted_gap-budget_gap,
                                  unexplained=total_a-total_b-predicted_gap),
        fault_rejected_per_run=self_check,
        limits="Assumes dense hits and continuous Flow. Fixed ticks are a model, not a recorded gameplay run.",
    )
    if pulses:
        result["pulses"] = dict(left=a, right=b, fixed=fixed)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("left", type=Path)
    parser.add_argument("right", type=Path)
    parser.add_argument("--self-check", action="store_true", help="reject a balanced pickup fault in each trace")
    parser.add_argument("--pulses", action="store_true", help="include all three predicted schedules")
    args = parser.parse_args()
    try:
        print(json.dumps(compare(args.left, args.right, args.self_check, args.pulses), indent=2))
    except (ValueError, RuntimeError, KeyError, OSError) as error:
        parser.error(str(error))
