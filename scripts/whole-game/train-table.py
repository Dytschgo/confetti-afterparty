"""Rebuild comparable train timing rows from matched on-foot and seated observers.

No scene launch. Do not infer display presentation or GPU residency from these samples.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import train_input_check
import train_load


def require(ok, what):
    if not ok:
        raise ValueError(str(what))


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def percentile(values, p):
    return sorted(values)[math.ceil(len(values)*p)-1]


def phase_stats(frames):
    slow = [f for f in frames if f["ms"]>25]
    wraps = [f for f in frames if f.get("wrap")]
    pulses = [f for f in frames if f["input_tick"]>=0]
    times = [f["ms"] for f in frames]
    return dict(frames=len(times), p95_ms=percentile(times, .95), p99_ms=percentile(times, .99),
                max_ms=max(times), over_25=len(slow), over_33=sum(t > 1000/30 for t in times),
                slow_at_first=int(times[0]>25), slow_submit_over_6=sum(f["submit_ms"]>6 for f in slow),
                slow_wait_over_20=sum(f["wait_process_ms"]>20 for f in slow),
                slow_sim_over_6=sum(f["sim_ms"]>6 for f in slow),
                slow_gpu_over_6=sum(f["gpu_ms"]>6 for f in slow),
                pulses=len(pulses), slow_pulses=sum(f["ms"]>25 for f in pulses),
                pulse_p95_ms=percentile([f["pulse_ms"] for f in pulses], .95) if pulses else None,
                max_pulse_ms=max((f["pulse_ms"] for f in pulses), default=None),
                wraps=len(wraps), wrap_max_ms=max((f["ms"] for f in wraps), default=None),
                wrap_over_25=sum(f["ms"]>25 for f in wraps))


def row(folder, digest):
    receipt = read(folder/"receipt.json")
    train = read(folder/"train.json")
    trace = read(folder/"trace.json")
    require(receipt["sha256"].upper()==digest and receipt["exit"]==0 and receipt["private_desktop"]
            and receipt["foreground_samples"]>0 and receipt["clip_same"], folder)
    require(not any(receipt[k] for k in ("uncapped","inject_drift","shots","pulse_detail",
                                          "six_workers","save_window","paired_sweep")),folder)
    require(all(receipt[k]==train[k] for k in ("empty_viewport","no_train","game_pacing","fps_cap","vsync_mode")),folder)
    kind = [k for k in ("empty_viewport","no_train","game_pacing","collector") if receipt[k]]
    require(len(kind)<=1 and (train["game_pacing"] or (train["fps_cap"]==60 and train["vsync_mode"]==0)),folder)
    name = kind[0] if kind else "foot"
    preset = "low" if "-low" in folder.name else "normal"
    process = receipt["process"]
    duration = process["launch_to_exit_us"]
    require(process==train_load.process_receipt(duration,process["samples"]),folder)
    report = train_load.measurement(train,trace,duration,folder.name,False,receipt["collector"])
    require(all(receipt[k]==value for k,value in report.items()),folder)
    # The process receipt precedes input validation. A complete run must
    # also have a cadence report matching the exact recorded input ticks.
    require(read(folder/"cadence.json")==train_input_check.validate(trace,train),
            (folder,"cadence report mismatch"))
    require(sum(f["taken"] for f in trace)==train["picked"] and
            train["picked"]+train["remaining"]==(0 if train["empty_viewport"] else 100000000),folder)
    require(max((abs(f.get("drift",0)) for f in trace), default=1)<=.00001,folder)
    for pose, phase in report["poses"].items():
        block = [f for f in trace if f["pose"]==pose]
        phase.update(phase_stats(block))
        if name in ("foot","game_pacing","collector"):
            require(phase["wraps"]>=3 and train[pose]["drift"]<=.00001,(folder,pose))
    require(report["poses"]["sweep"]["pulses"]==(0 if train["empty_viewport"] else 93),folder)
    report["process"]={k:v for k,v in process.items() if k!="samples"}
    report.update(path=str(folder),picked=train["picked"],preset=preset,mode=name,
                  fps_cap=train["fps_cap"],summary=phase_stats(trace),
                  cpu_pct=[receipt["cpu_pre_pct"],receipt["cpu_post_pct"]],
                  scripts_sha256=receipt["scripts_sha256"])
    return report


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("runs",nargs="+",type=Path)
    args=parser.parse_args()
    with args.package.open("rb") as f:
        digest=hashlib.file_digest(f,"sha256").hexdigest().upper()
    paths=[p.parent for base in args.runs for p in sorted(base.glob("*/receipt.json"))]
    require(len(set(p.resolve() for p in paths))==len(paths),"Repeated receipt")
    rows=[row(p,digest) for p in paths]
    modes=set(r["mode"] for r in rows)
    require({"foot","collector"}<=modes and len({r["gpu"] for r in rows})==1,"Need foot and collector on one adapter")
    for mode in modes:
        counts=[sum(r["mode"]==mode and r["preset"]==p for r in rows) for p in ("normal","low")]
        require(counts[0]==counts[1] and counts[0],mode+" lacks matched presets")
    for key in ("runner","helper","observer"):
        for collector in (True,False):
            require(len({r["scripts_sha256"][key] for r in rows if r["collector"]==collector})==1,key)
    for r in rows:
        a=r["summary"]
        print(r["mode"],r["preset"],a["frames"],"p95 p99 max",a["p95_ms"],a["p99_ms"],a["max_ms"],
              ">25ms",a["over_25"],"slow wraps",a["wrap_over_25"],"of",a["wraps"])
    with args.output.open("x",encoding="utf8") as f:
        json.dump(dict(sha256=digest,rows=rows,units="Microseconds for engine clocks, milliseconds for intervals, bytes for memory",
             limitations="Private desktop. Wait and submission include scheduling. Same-frame GPU counters can lag. Slow indicators overlap. No presentation, cold disk or lower-end proof."),f,indent=2)


if __name__=="__main__":
    main()
