"""Attribute paired train frame intervals without adding nested CPU or delayed GPU counters."""
import math
import statistics

from train_input_check import PHASES


def describe(rows):
    def stats(key):
        values = sorted(row[key] for row in rows)
        return dict(median=statistics.median(values),
                    p95=values[math.ceil(len(values)*.95)-1], worst=values[-1])
    slow = [row for row in rows if row["ms"] > 25]
    return dict(frames=len(rows), over25=len(slow),
                largest_phase={k: sum(max(PHASES, key=row.get) == k for row in slow) for k in PHASES},
                timing={k: stats(k) for k in ("ms", *PHASES)})


def summarize(trace, detailed):
    result = {}
    for pose in ("control", "sweep"):
        rows = [r for r in trace if r["pose"] == pose]
        result[pose] = {
            name: describe([r for r in rows if r["frame"] % 6 in offsets])
            for name, offsets in (("scheduled", (0,)), ("following", (1,)), ("other", (2, 3, 4, 5)))
        }
    result["notes"] = ("Scheduled means the frame containing _sweep or the same index in the "
                       "untouched control. Following is separate. Wait includes pacing and scheduling. "
                       "Submission is CPU time issuing buffer calls. No GPU attribution.")
    if not detailed and any("detail" in r for r in trace):
        raise ValueError("Unexpected counters in plain run")
    if detailed:
        pulls = [r for r in trace if "detail" in r]
        if len(pulls) != 93:
            raise ValueError("Expected 93 instrumented pulls")
        for row in pulls:
            d = row["detail"]
            if row["pose"] != "sweep" or row["input_tick"] != row["frame"]:
                raise ValueError("Details recorded outside a scheduled pull")
            if set(d) != {"select_us", "build_us", "upload_us", "calls", "bytes"}:
                raise ValueError("Invalid counter schema")
            if any(type(n) is not int or n < 0 for n in d.values()):
                raise ValueError("Invalid timing counter")
            if d["bytes"] % 64 or d["bytes"] < d["calls"] * 64 or bool(d["bytes"]) != bool(d["calls"]):
                raise ValueError("Invalid paper buffer counts")
            measured = sum(d[k] for k in ("select_us", "build_us", "upload_us"))
            if measured > 1000 * row["pulse_ms"] + 2:
                raise ValueError("Overlapping pulse attribution")
        result["totals"] = {k: sum(r["detail"][k] for r in pulls) for k in pulls[0]["detail"]}
        if any(r["taken"] for r in pulls) and not all(result["totals"].values()):
            raise ValueError("Incomplete counters for productive sweep")
        result["pulses_over25"] = [r for r in pulls if r["ms"] > 25]
    return result


def check_faults(rows):
    """Require the diagnostic to reject corrupted copies of a measured pair."""
    summarize(rows, True)
    for case in ("schema", "type", "size", "sum", "zero", "plain", "shift", "missing"):
        trace = [dict(r, detail=r["detail"].copy()) if "detail" in r else r for r in rows]
        first = next(i for i, r in enumerate(trace) if "detail" in r)
        detail = trace[first]["detail"]
        if case == "schema":
            del detail["bytes"]
        elif case == "type":
            detail["select_us"] = True
        elif case == "size":
            detail["bytes"] += 1
        elif case == "sum":
            detail["build_us"] = math.ceil(trace[first]["pulse_ms"] * 1000) + 10
        elif case == "zero":
            for row in trace:
                if "detail" in row:
                    row["detail"] = dict.fromkeys(detail, 0)
        elif case == "shift":
            trace[first+1] = dict(trace[first+1], detail=trace[first].pop("detail"))
        elif case == "missing":
            del trace[first]["detail"]
        try:
            summarize(trace, case != "plain")
        except ValueError as error:
            print(f"Rejected {case}: {error}")
        else:
            raise AssertionError(f"Accepted corrupted counters: {case}")


if __name__ == "__main__":
    import argparse
    import json
    from pathlib import Path

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path, help="trace.json from a --pulse-detail run")
    check_faults(json.loads(parser.parse_args().trace.read_text()))
