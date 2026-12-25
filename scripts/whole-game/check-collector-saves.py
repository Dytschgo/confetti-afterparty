"""Replay a --save-window observer directory and inject faults in memory. No engine or file writes."""
import argparse
import json
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
v = runpy.run_path(str(here.parent / "train_input_check.py"))
c = runpy.run_path(str(here / "collector-train.py"))


def reject(reason, check, *args):
    try:
        check(*args)
    except RuntimeError as error:
        if reason not in str(error):
            raise
    else:
        raise RuntimeError("Expected refusal for " + reason)


def check(folder, legacy):
    report = json.loads((folder / "train.json").read_text())
    rows = json.loads((folder / "trace.json").read_text())
    if not report.get("save_window"):
        raise RuntimeError(f"Expected --save-window evidence in {folder}")
    cadence = v["validate"](rows, report)
    data = c["check_saves"](folder, report, rows, legacy)
    cadence_faults = v["_negative_checks"](rows,report)
    reject("Unexpected checkpoint schedule", c["check_saves"],folder,report,rows,not legacy)
    reject("Invalid collector", v["validate"],rows,dict(report,game_pacing=True))
    reject("Invalid collector", v["validate"],rows,dict(report,empty_viewport=True))
    reject("frame after sampling", v["validate"],rows,dict(report,save_window=False))
    event = report["checkpoints"][-1]
    for key, expected, bad in (("tick","Unexpected checkpoint schedule",event["tick"]+1),
                               ("new","Checkpoint event mismatch",event["new"]+1),
                               ("bin","Checkpoint event mismatch",event["bin"]-1),
                               ("duration_us","Checkpoint event mismatch",event["duration_us"]+1)):
        altered = dict(report, checkpoints=report["checkpoints"][:-1]+[dict(event,**{key:bad})])
        reject(expected,c["check_saves"],folder,altered,rows,legacy)
    index = next(i for i,r in enumerate(rows) if r["pose"]=="sweep" and r["frame"]==event["frame"])
    a = rows[index]
    for key, msg, bad, check_fn in (
            ("timer_start","Unexpected timer carry",0,c["check_saves"]),
            ("saves","Collector clock, load",0,c["check_saves"]),
            ("dirty","Collector clock, load",not a["dirty"],c["check_saves"]),
            ("tick","collector tick mismatch",a["tick"]+1,v["validate"]),
            ("ms","wall phases",a["ms"]+1,v["validate"]),
            ("input_tick","expected input tick",4321,v["validate"])):
        changed = rows.copy()
        changed[index] = dict(a,**{key:bad})
        if check_fn is v["validate"]:
            reject(msg,check_fn,changed,report)
        else:
            reject(msg,check_fn,folder,report,changed,legacy)
    print(folder, cadence, "legacy",legacy, "prefix",data["prefix_558_picked"],
          "14 save-window faults and", cadence_faults, "cadence faults rejected")


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("path",type=Path)
parser.add_argument("--expect-legacy-timer",action="store_true")
args = parser.parse_args()
files = sorted(args.path.glob("*/train.json"))
if not files:
    parser.error("No evidence")
for f in files:
    check(f.parent, args.expect_legacy_timer)
