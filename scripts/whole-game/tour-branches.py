"""Fork a completed private rehearsal into disposable progression probes."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys
import tempfile
import uuid

here = Path(__file__).resolve().parent
base = here.parents[1] / "evidence" / "whole-game"
scripts = base.parents[1] / "scripts"
sys.path.insert(0, str(scripts))
runner = runpy.run_path(str(scripts / "private-tour-run.py"))
sha = runner["b"].sha


def copy_pair(source, target, key):
    target.mkdir()
    for i in range(2):
        src = source / f"{key}-{i}.save"
        if not src.is_file() or src.is_symlink():
            raise ValueError(f"Missing isolated generation {src}")
        dest = target / src.name
        shutil.copyfile(src, dest)
        if sha(src) != sha(dest):
            raise ValueError("save copy mismatch")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("tour", type=Path, help="completed private tour directory")
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--hotel", type=Path, help="optional private hotel directory")
    parser.add_argument("--low", action="store_true")
    args = parser.parse_args()
    probe = here / "tour-branches.gd.txt"
    source = args.tour.resolve()
    digest = sha(args.package)
    prior = json.loads((source / "receipt.json").read_text())
    if source.parent != base or digest != args.sha256.upper() or prior.get("sha256") != digest or prior.get("medals") != 511 or prior.get("exit") != 0:
        parser.error("expected an exact copy of a completed release rehearsal")
    out = base / ("branches-" + uuid.uuid4().hex[:12])
    out.mkdir()
    print(out, flush=True)
    copy_pair(source / "isolated", out / "earned", "tour")
    if args.hotel:
        hotel = args.hotel.resolve()
        if hotel.parent != base:
            parser.error("expected a private hotel rehearsal in evidence/whole-game")
        copy_pair(hotel / "walk-save", out / "hotel", "shift")
    receipt = dict(sha256=digest, probe_sha256=sha(probe), low=args.low, source=source.name,
                   private_desktop=True, foreground_samples=0, passed=False)
    try:
        with tempfile.TemporaryDirectory(prefix="TourBranches-") as tmp:
            cwd = Path(tmp)
            shutil.copyfile(args.package, cwd / "Test.exe")
            if sha(cwd / "Test.exe") != digest:
                raise RuntimeError("copy mismatch")
            driver = cwd / "tour-branches.gd"
            shutil.copyfile(probe, driver)
            (cwd / "override.cfg").write_text(
                '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
                f'[autoload]\nProbe="{driver.as_posix()}"\n'
                '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n', encoding="utf-8")
            runner["capture"](cwd, out, args.low, receipt)
        report = json.loads((out / "branches.json").read_text(encoding="utf-8"))
        log = (out / "godot.log").read_text(encoding="utf-8", errors="replace")
        if sha(probe) != receipt["probe_sha256"] or "TOUR BRANCHES PASS" not in log or "ERROR:" in log:
            raise RuntimeError("check log and driver")
        if len(report["promotions"]) != 5 or len(report["quota_cases"]) != 2:
            raise RuntimeError("missing progression coverage")
        receipt["quota_cases"] = report["quota_cases"]
        receipt["checks"] = len(report["checks"])
        if any(item["false_prestige_offer"] for item in report["quota_cases"]):
            raise RuntimeError("misleading prestige offer at quota, see branches.json and screenshots")
        receipt["passed"] = True
    finally:
        (out / "receipt.json").write_text(json.dumps(receipt, indent=2))
        print(receipt, flush=True)


if __name__ == "__main__":
    main()
