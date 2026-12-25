"""Compare one touch per shockwave with held Q at 25M. Two serial, silent headless runs.
Adaptive assisted policy, not a fixed input replay, speed benchmark, or human playtime.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import uuid

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = ROOT / "evidence/aurora-relay"
SOURCES = ("game/scale/grand_tour.gd", "game/scale/field.gd", "game/scale/tour.gd",
           "game/scale/aurora_show.gd", "verify/focused/first_routes.gd",
           "verify/focused/first_prestige.gd", "scripts/whole-game/aurora-relay.gd.txt")
SCOPE = ("Adaptive assisted policy at 60 Hz. Aim at nearest live paper, walk when far, "
         "tap charged Q when close. In hold mode from 25M, hold from the next such tap "
         "through each load or interruption. Repeats may fire while moving. "
         "No human timing or hardware inference.")


def digest(path):
    return hashlib.sha256(path.read_text(encoding="utf8").encode()).hexdigest()


def sources():
    return {name: digest(ROOT / name) for name in SOURCES}


def run(args, mode, driver, frozen):
    if sources() != frozen or digest(driver) != frozen[SOURCES[-1]]:
        raise RuntimeError("Source changed before replay")
    tag = f"trial-{mode}-{args.tier}-{uuid.uuid4().hex[:10]}"
    output = OUT / tag
    log = OUT / (tag + ".log")
    if output.exists() or log.exists():
        raise FileExistsError(tag)
    print(f"{mode}: {log}", flush=True)
    command = [str(args.godot.resolve()), "--headless", "--audio-driver", "Dummy",
               "--log-file", str(log), "--path", str(ROOT), "--script", str(driver),
               "--", "--save-dir="+output.as_posix(), f"--mode={mode}", f"--tier={args.tier}", f"--loads={args.loads}"]
    subprocess.run(command, check=True, cwd=ROOT, timeout=args.timeout, stdin=subprocess.DEVNULL,
                   creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    if sources() != frozen or digest(driver) != frozen[SOURCES[-1]]:
        raise RuntimeError("Source changed during replay")
    row = json.loads((output / "summary.json").read_text(encoding="utf8"))
    text = log.read_text(encoding="utf8", errors="replace")
    if not row["passed"] or "FOCUSED aurora-depot PASS" not in text or "ERROR:" in text:
        raise RuntimeError(f"Unexpected driver or engine error. See {log}")
    validate(row, mode, args, frozen)
    print("Finished",output/"summary.json",flush=True)
    return row


def totals(row):
    result = {k: sum(x[k] for x in row["loads"]) for k in
              ("q_presses","q_attempts","q_misses","q_taken","primary_taken","paid","other_cash","return_s")}
    result.update({k:row[k] for k in ("simulation_s","interruptions","manual","repeats","post_unlock_downs","earned","spent","charge")})
    return result


def validate(row, mode, args, frozen):
    if (row["hold"] is not (mode=="hold") or row["shock"]!=args.tier or row["target_loads"]!=args.loads
            or row["game_sha256"]!=frozen["game/scale/grand_tour.gd"] or row["rank"]!=0):
        raise RuntimeError("Wrong effective mode, loadout or patched game digest")
    m = totals(row)
    casts = m["q_attempts"]-m["q_misses"]
    if not (m["q_presses"]==row["q_presses"]==row["observed_downs"] and row["post_unlock_downs"]>0
            and row["charge_errors"]==0 and row["earned"]-row["spent"]==row["charge"]
            and row["spent"]==casts*(32-2*args.tier) and row["manual"]+row["repeats"]==casts):
        raise RuntimeError("Key press, productive burst or charge accounting mismatch")
    if mode=="tap" and (row["repeats"] or m["q_presses"]!=m["q_attempts"]):
        raise RuntimeError("Unexpected repeat or missing tap in control")
    if mode=="hold" and not (row["repeats"]>row["post_unlock_downs"] and casts>m["q_presses"]):
        raise RuntimeError("Holding did not produce additional successful casts")
    unlock = row["unlock"]
    if not (unlock["load"]==4 and unlock["tier"]==2 and unlock["source"] in ("tap","tick")
            and 25000000<=unlock["removed"]<=25600000 and unlock["records"]>0):
        raise RuntimeError("No valid fourth-load threshold event")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    default = Path(os.environ.get("LOCALAPPDATA", "."))/"ConfettiBuildTools/Godot_v4.6.3-stable_win64.exe"
    p.add_argument("--godot", type=Path, default=default)
    p.add_argument("--loads", type=int, choices=range(5,17), default=16)
    p.add_argument("--timeout", type=int, default=300, help="hard limit in seconds for each process")
    p.add_argument("--tier", type=int, choices=(3,4), default=4)
    args = p.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    frozen = sources()
    driver = OUT / ("trial-" + uuid.uuid4().hex + ".gd")
    with driver.open("xb") as f:
        f.write((ROOT / SOURCES[-1]).read_bytes())
    try:
        a,b=[run(args, mode, driver, frozen) for mode in ("tap","hold")]
    finally:
        driver.unlink()
    if any(a[k]!=b[k] for k in ("rank","seed","motor","removed","target_loads","levels","start_cash","shock","unlock")) or a["loads"][:3]!=b["loads"][:3]:
        raise RuntimeError("Mismatch in setup, endpoint or trace history through 25M")
    control,held=map(totals,(a,b))
    if control["paid"]!=held["paid"]:
        raise RuntimeError("Differing payouts")
    comparison = {"scope": SCOPE, "source_sha256": frozen,"unlock":a["unlock"],"tap":control,"hold":held,
        "fewer_keydowns_pct":100*(1-held["q_presses"]/control["q_presses"]),
        "elapsed_change_pct":100*(b["ticks"]/a["ticks"]-1)}
    result = OUT / f"compare-{args.tier}-{uuid.uuid4().hex[:10]}.json"
    with result.open("x", encoding="utf8") as f:
        json.dump(comparison, f, indent=2)
    print(json.dumps(comparison, indent=2))
    print("Comparison", result)


if __name__=="__main__":
    main()
