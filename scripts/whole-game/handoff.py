"""Record the real hotel rear-door handoff using copied private hotel generations."""
import argparse
import ctypes as c
import ctypes.wintypes as w
import hashlib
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
tour = runpy.run_path(str(scripts / "private-tour-run.py"))
observer = runpy.run_path(str(scripts / "private-hotel-run.py"))["OBSERVER"]
win = tour["b"]
win.u.GetForegroundWindow.restype = w.HWND
win.u.GetWindowThreadProcessId.argtypes = [w.HWND, c.POINTER(w.DWORD)]
shots = ["01-resume", "02-after-hours", "03-grand-tour-door",
         "04-ballroom", "05-big-sweep", "05b-resume-game", "06-reopened"]


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def copy_ending(source, out):
    # Never copy a previous Tour save into the handoff under test.
    target = out / "shift"
    target.mkdir()
    records = []
    hashes = {}
    for name in ["shift-0.save", "shift-1.save", "room-0-before.png",
                 "room-0-after.png", "room-1-before.png", "room-1-after.png"]:
        src = source / name
        if not src.exists() and name.endswith(".png"):
            continue
        if not src.is_file() or src.is_symlink():
            raise ValueError(name)
        hashes[name] = win.sha(src)
        dest = target / name
        shutil.copyfile(src, dest)
        if win.sha(dest) != hashes[name]:
            raise RuntimeError("source changed while copying")
        if name.endswith(".save"):
            checksum, body = dest.read_bytes().split(b"\n", 1)
            if checksum.strip().decode().lower() != hashlib.sha256(body).hexdigest():
                raise ValueError("hotel generation checksum")
            records.append(json.loads(body))
    latest = max(records, key=lambda row: row["revision"])
    if not latest["ending"] or latest["room"] != 1 or latest["levels"].get("width") != 1:
        raise ValueError("need completed hotel ending with Big Sweep I")
    return hashes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--hotel", type=Path, required=True)
    parser.add_argument("--package", type=Path)
    parser.add_argument("--sha256")
    parser.add_argument("--no-video", action="store_true")
    args = parser.parse_args()
    hotel = args.hotel.resolve(strict=True)
    info = read(hotel / "summary.json")
    if hotel.parent != base or not info["phases"].get("fresh"):
        parser.error("wait for a successful private hotel fresh phase")
    source = (args.package or Path(info["package"])).resolve(strict=True)
    digest = win.sha(source)
    if digest != info["sha256"] or (args.sha256 and digest != args.sha256.upper()):
        parser.error("package must match private hotel-01")
    out = base / ("handoff-" + uuid.uuid4().hex[:12])
    (out / "frames").mkdir(parents=True)
    print(out, flush=True)
    hashes = copy_ending(hotel / "walk-save", out)
    (out / "observer.json").write_text(json.dumps(dict(fps=24, shots=shots)))
    receipt = dict(sha256=digest, source=hotel.name, copies=hashes, private_desktop=True,
                   foreground_samples=0, passed=False)
    try:
        with tempfile.TemporaryDirectory(prefix="HotelToTour-") as tmp:
            cwd = Path(tmp)
            shutil.copyfile(source, cwd / "Test.exe")
            if win.sha(cwd / "Test.exe") != digest:
                raise RuntimeError("package copy mismatch")
            # Adapt observer paths only. No --walk flag, which would start
            # the game's own automated hotel route a second time.
            note = observer.replace('var cfg: Dictionary =',
                'folder = OS.get_cmdline_user_args()[0]\n\twalk = folder\n\tvar cfg: Dictionary =')
            note = note.replace('"%06d.jpg"', '"frames/%05d.jpg"')
            recorder, probe = cwd / "observer.gd", cwd / "handoff.gd"
            recorder.write_text(note, encoding="utf-8")
            shutil.copyfile(here / "handoff.gd.txt", probe)
            receipt.update(observer=win.sha(recorder), probe=win.sha(probe))
            (cwd / "override.cfg").write_text(
                f'[autoload]\nHotelObserver="{recorder.as_posix()}"\nHandoffProbe="{probe.as_posix()}"\n'
                '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n', encoding="utf-8")
            tour["capture"](cwd, out, False, receipt)
        log = (out / "godot.log").read_text(encoding="utf-8", errors="replace")
        if "HANDOFF PASS" not in log or "ERROR:" in log or win.sha(source) != digest:
            raise RuntimeError("inspect godot.log and package digest")
        cap = read(out / "capture.json")
        if cap["dropped"] or cap["fault"] or not cap["exported"] or cap["driver"] != "Dummy":
            raise RuntimeError("master capture failed")
        if [item[0] for item in cap["shots"]] != shots or len(cap["frames"]) < 25:
            raise RuntimeError("missing chapter or frame")
        pcm = out / "master.f32"
        if pcm.stat().st_size != cap["samples"]*8 or not pcm.read_bytes().strip(b"\0"):
            raise RuntimeError("missing or silent Master")
        checks = read(out / "handoff.json")
        if checks["big_sweep"] != 1 or abs(checks["radius_m"]-0.87)>0.001 or len(checks["guard_hooks"]) != 2:
            raise RuntimeError("handoff verification incomplete")
        if not checks["campaign_resume"] or not all(h["path_ok"] and h["pre_ready"] and h["hotel"] for h in checks["guard_hooks"]):
            raise RuntimeError("Resume Game did not return to the same campaign")
        receipt.update(checks, frames=len(cap["frames"]), seconds=cap["samples"]/cap["rate"])
        if not args.no_video:
            data = dict(rate=int(cap["rate"]), samples=cap["samples"],
                        frame_samples=[row[1] for row in cap["frames"]],
                        chapters=[dict(name=name, sample=sample) for name, _, sample in cap["shots"]])
            tour["encode"](out, data)
            (out / "grand-tour.mp4").rename(out / "handoff.mp4")
        receipt["passed"] = True
    finally:
        (out / "receipt.json").write_text(json.dumps(receipt, indent=2))
        print(receipt, flush=True)


if __name__ == "__main__":
    main()
