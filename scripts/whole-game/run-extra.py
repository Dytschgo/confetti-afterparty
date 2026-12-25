"""Capture the staged detours and passages privately, without touching the installed package.

python -B scripts/whole-game/run-extra.py --package GAME.exe --out evidence/whole-game/extras-01 --preset both
"""
import argparse
from bisect import bisect_left
import ctypes as c
import ctypes.wintypes as w
import json
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import uuid

HERE = Path(__file__).resolve().parent
SCRIPTS = HERE.parents[1] / "scripts"
sys.path.insert(0, str(SCRIPTS))
win = SimpleNamespace(**runpy.run_path(str(SCRIPTS / "benchmark-tour.py")))
hotel = SimpleNamespace(**runpy.run_path(str(SCRIPTS / "private-hotel-run.py")))
win.u.GetForegroundWindow.restype = w.HWND
win.u.GetWindowThreadProcessId.argtypes = [w.HWND, c.POINTER(w.DWORD)]
PRESETS = {"normal": "1920x1080", "low": "1280x720"}
ROUTES = ("detours", "passages")
EXTRA_ROUTES = ("collector", "current", "garden", "shore", "depot", "claim", "props", "foundry", "ballroom", "choices", "locator", "relay", "orbital", "smith", "riptide")


def launch(home, target, preset):
    argv = [str(home / "Test.exe"), "--audio-driver", "Dummy", "--resolution", PRESETS[preset],
            "--log-file", str(target / "godot.log"), "--", target.as_posix(),
            "--save-dir=" + target.as_posix() + "/shift", "--record=" + target.as_posix(),
            ("--prop-room=" if target.name == "props" else "--walk=") + target.as_posix()]
    if preset == "low":
        argv.append("--low")
    return launch_isolated(home, target, argv, 315 if target.name == "ballroom" else 125)


def launch_isolated(home, target, argv, timeout, min_free=0):
    """Run a private Dummy capture with a first-frame and foreground watchdog."""
    exe = home / "Test.exe"
    if argv[:3] != [str(exe), "--audio-driver", "Dummy"]:
        raise ValueError("Expected isolated Test.exe and Dummy")
    command = c.create_unicode_buffer(subprocess.list2cmdline(argv))
    si, pi = win.SI(), win.PI()
    si.cb = c.sizeof(si)
    si.desktop = "ExtraWalk" + uuid.uuid4().hex
    initial = win.clip()
    desktop = win.desk(si.desktop, None, None, 0, 511, None)
    if not desktop:
        raise c.WinError(c.get_last_error())
    count = 0
    try:
        win.require_idle_player()
        start = time.monotonic()
        if not win.create(str(exe), command, None, None, False, 16384, None, str(home),
                          c.byref(si), c.byref(pi)):
            raise c.WinError(c.get_last_error())
        try:
            while win.wait(pi.proc, 50) != 0:
                count += 1
                foreground = w.DWORD()
                win.u.GetWindowThreadProcessId(win.u.GetForegroundWindow(), c.byref(foreground))
                if foreground.value == pi.pid or win.clip() != initial:
                    raise RuntimeError("Foreground or pointer isolation lost")
                if count % 5 == 1 and win.playtest_open():
                    # Only the private campaign actor can end its recording cleanly.
                    if (target / "capture.gd").is_file():
                        (target / "STOP").touch()
                        for _ in range(25):
                            if win.wait(pi.proc, 50) == 0 or win.clip() != initial:
                                break
                    raise RuntimeError("Player started during capture. Private run incomplete.")
                elapsed = time.monotonic() - start
                log = target / "godot.log"
                if count % 10 == 0 and log.exists() and "SCRIPT ERROR:" in log.read_text(encoding="utf-8", errors="replace"):
                    raise RuntimeError(f"Driver failed, see {log}")
                if (elapsed > timeout or (elapsed > 25 and not (target / "000000.jpg").exists())
                        or (min_free and shutil.disk_usage(target).free < min_free)):
                    raise TimeoutError(str(target / "godot.log"))
            code = w.DWORD()
            if not win.status(pi.proc, c.byref(code)):
                raise c.WinError(c.get_last_error())
        finally:
            if win.wait(pi.proc, 0) != 0:
                win.stop(pi.proc, 1)
                win.wait(pi.proc, 2000)
            win.release(pi.thread)
            win.release(pi.proc)
    finally:
        win.close(desktop)
    if not count or code.value or win.clip() != initial:
        raise RuntimeError(f"Exit {code.value} or isolation failure, inspect {target / 'godot.log'}")
    return count


def validate(target, route, preset):
    log = (target / "godot.log").read_text(encoding="utf-8", errors="replace")
    if "ERROR:" in log or route.upper() + " PASS" not in log:
        raise RuntimeError(f"Failed route, see {target / 'godot.log'}")
    cap = hotel.read(target / "capture.json")
    if not cap["exported"] or cap["driver"] != "Dummy" or cap["fault"] or not cap["frames"]:
        raise RuntimeError("Invalid observer receipt")
    if cap["dropped"] or (target / "master.f32").stat().st_size != 8 * cap["samples"]:
        raise RuntimeError("Incomplete Master capture")
    with (target / "master.f32").open("rb") as pcm:
        if not any(block.strip(b"\0") for block in iter(lambda: pcm.read(65536), b"")):
            raise RuntimeError("No game audio")
    expected = tuple(map(int, PRESETS[preset].split("x")))
    snaps = sorted(target.glob("*.png"))
    if not snaps:
        raise RuntimeError("No route snapshots")
    planned = {"choices": 23, "relay": 14, "orbital": 44, "smith": 19, "riptide": 22}
    if route in planned and len(snaps) != planned[route]:
        raise RuntimeError(f"Incomplete {route} coverage")
    if route == "locator":
        # A short approach can reach its destination before the walking snap.
        fixed = {"01-entry", "02-before-F-arch", "03-first-tick", "04-static-32", "04-static-115",
                 "05-timeout", "06-station", "07-heap-in-range", "08-partial-hit", "08-partial-flight",
                 "09-settled", "10-last-before", "11-last-F", "12-last-in-range", "13-final-hit",
                 "13-final-flight", "14-clear", "15-empty-F"}
        if not fixed <= {p.stem for p in snaps}:
            raise RuntimeError("Incomplete last-scrap evidence")
    if route in ("relay", "choices", "orbital", "smith", "riptide"):
        data = hotel.read(target / (route + ".json"))
        if data["issues"] or len(data["shots"]) != len(snaps):
            raise RuntimeError(f"Failed {route} checks")
        if route in ("relay", "orbital", "smith", "riptide") and data["low"] != (preset == "low"):
            raise RuntimeError(f"{route} preset mismatch")
    for snap in snaps:
        with snap.open("rb") as f:
            header = f.read(24)
        if tuple(int.from_bytes(header[i:i+4], "big") for i in (16, 20)) != expected:
            raise RuntimeError("Unexpected viewport dimensions: " + str(snap))

    # The autoload prints wall_ms relative to its _ready. Map those times to
    # the nearest recorded stereo sample position, never simulation tick time.
    frames = cap["frames"]
    times = [row[0] for row in frames]
    chapters = []
    for title, tick, ms in re.findall(r"CHAPTER (.+?) at tick (\d+) wall_ms (\d+)", log):
        event = int(ms) * 1000
        i = min(bisect_left(times, event), len(times)-1)
        if i and abs(times[i-1]-event) < abs(times[i]-event):
            i -= 1
        chapters.append([title, int(tick), event, frames[i][1]])
    if not chapters:
        raise RuntimeError("Missing CHAPTER markers")
    hotel.write(target / "markers.json", chapters)
    return dict(frames=len(frames), shots=len(snaps), chapters=len(chapters), rate=cap["rate"],
                samples=cap["samples"], dropped=cap["dropped"], duration=cap["samples"]/cap["rate"])


def record(args, out, routes, presets):
    source = args.package.resolve(strict=True)
    digest = win.sha(source)
    if args.sha256 and args.sha256.upper() != digest:
        raise ValueError("Unexpected executable digest")
    for route in routes:
        (HERE / (route + ".gd.txt")).resolve(strict=True)
    if "normal" in presets and "low" in out.as_posix():
        raise ValueError("The route drivers select Low if the output path contains 'low'")
    out.mkdir(parents=True)
    results = {}
    summary = dict(package=str(source), sha256=digest, fps_ceiling=args.fps, staged=True,
                   clock="Master sample positions, chapters rounded to nearest capture", runs=results)
    hotel.write(out / "summary.json", summary)
    with tempfile.TemporaryDirectory(prefix="PrivateExtra-") as tmp:
        home = Path(tmp)
        exe = home / "Test.exe"
        shutil.copyfile(source, exe)
        observer = home / "observer.gd"
        observer_source = hotel.OBSERVER
        if "props" in routes:
            if routes != ["props"]:
                raise ValueError("The props camera needs its own hotel profile")
            observer_source = observer_source.replace("--walk=", "--prop-room=")
        observer.write_text(observer_source, encoding="utf-8")
        for preset in presets:
            for route in routes:
                if win.sha(exe) != digest or shutil.disk_usage(out).free < 3*1024**3:
                    raise ValueError("Changed executable copy or insufficient disk space")
                driver = home / (route + ".gd")
                probe = HERE / (driver.name + ".txt")
                if route in ("collector", "current", "garden", "shore", "depot", "claim", "orbital", "riptide"):
                    # Reuse the same window guard, input injection and staged loadouts.
                    common = (HERE / "passages.gd.txt").read_text(encoding="utf-8")
                    prefix = common[:common.index("func aim(")]
                    staging = common[common.index("func open_stage("):common.index("func marine(")]
                    if route in ("garden", "depot", "orbital", "riptide"):
                        staging = ""
                    if route == "shore":
                        prefix = common[:common.index("func marine(")]
                        staging = ""
                    if route == "collector":
                        prefix = common[:common.index("func step_walk(")]
                    if route in ("current", "claim"):
                        prefix = common[:common.index("func marine(")]
                        staging = common[common.index("func site_job("):common.index("func prize(")]
                    driver.write_text(prefix + staging + probe.read_text(encoding="utf-8"), encoding="utf-8")
                else:
                    shutil.copyfile(probe, driver)
                target = out / preset / route
                target.mkdir(parents=True)
                hotel.write(target / "observer.json", dict(fps=args.fps, shots=[]))
                (home / "override.cfg").write_text(
                    '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
                    f'[autoload]\nCaptureObserver="{observer.as_posix()}"\nProbe="{driver.as_posix()}"\n'
                    '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n', encoding="utf-8")
                print("Recording", target, flush=True)
                polls = launch(home, target, preset)
                receipt = dict(preset=preset, route=route, sha256=digest, observer=win.sha(observer),
                               probe=win.sha(driver), private_desktop=True, foreground_samples=polls,
                               clip_same=True, exit=0, **validate(target, route, preset))
                hotel.write(target / "receipt.json", receipt)
                results[preset + "/" + route] = receipt
                hotel.write(out / "summary.json", summary)
                print("PASS", receipt, flush=True)
        if len(presets) == 2:
            for name in ("relay", "orbital", "smith", "riptide"):
                if name not in routes:
                    continue
                totals = [hotel.read(out / p / name / (name + ".json"))["totals"] for p in presets]
                if totals[0] != totals[1]:
                    raise RuntimeError(f"{name} outcomes differ between presets")
        if win.sha(source) != digest or win.sha(exe) != digest:
            raise RuntimeError("Changed executable")


def encode(target):
    # Use the hotel's time-aware ffconcat encoder without depending on the
    # name of its first phase. Hard links avoid copying a second frame set.
    receipt = hotel.read(target / "receipt.json")
    cap = hotel.read(target / "capture.json")
    cap["shots"] = [[name, usec, sample] for name, _, usec, sample in hotel.read(target / "markers.json")]
    video = target / (receipt["route"] + ".mp4")
    if video.exists():
        raise FileExistsError(video)
    with tempfile.TemporaryDirectory(dir=target, prefix="encode-") as tmp:
        root = Path(tmp)
        phase = root / "fresh"
        phase.mkdir()
        hotel.write(root / "summary.json", {"phases": {"fresh": receipt}})
        hotel.write(phase / "capture.json", cap)
        for src in [target / "master.f32", *target.glob("??????.jpg")]:
            (phase / src.name).hardlink_to(src)
        hotel.PHASES.clear()
        hotel.PHASES["fresh"] = []
        hotel.encode(root)
        timeline = hotel.read(root / "chapters.json")
        if timeline["clock"] != "Master":
            raise RuntimeError("No valid audio")
        hotel.write(target / "chapters.json", timeline)
        (root / "hotel.mp4").rename(video)
    print("Saved", video, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--preset", choices=[*PRESETS, "both"], default="both")
    parser.add_argument("--route", choices=[*ROUTES, *EXTRA_ROUTES, "both"], default="both")
    parser.add_argument("--fps", type=int, choices=range(1, 31), default=15)
    parser.add_argument("--sha256")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--encode-only", action="store_true")
    mode.add_argument("--no-video", action="store_true")
    args = parser.parse_args()
    out = args.out.resolve()
    routes = ROUTES if args.route == "both" else [args.route]
    presets = PRESETS if args.preset == "both" else [args.preset]
    if not args.encode_only:
        if not args.package:
            parser.error("Provide --package for capture")
        record(args, out, routes, presets)
    if not args.no_video:
        for preset in presets:
            for route in routes:
                encode(out / preset / route)
