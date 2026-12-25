"""Capture a nine-contract release rehearsal on a never-activated Windows desktop."""
import argparse
import ctypes as c
import ctypes.wintypes as w
import importlib.util
import json
import math
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import uuid
from array import array

here = Path(__file__).resolve().parent
base = here.parent / "evidence" / "whole-game"
spec = importlib.util.spec_from_file_location("bench", here / "benchmark-tour.py")
b = importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)


def capture(cwd, out, low, receipt):
    start, proc = b.SI(), b.PI()
    start.cb = c.sizeof(start)
    start.desktop = "TourWalk" + uuid.uuid4().hex
    initial = b.clip()
    handle = b.desk(start.desktop, None, None, 0, 511, None)
    if not handle:
        raise c.WinError(c.get_last_error())
    try:
        exe = cwd / "Test.exe"
        args = [str(exe), "--audio-driver", "Dummy", "--resolution", "1280x720",
                "--log-file", str(out / "godot.log"), "--", out.as_posix(),
                "--save-dir=" + out.as_posix() + "/shift"]
        if low:
            args.append("--low")
        command = c.create_unicode_buffer(subprocess.list2cmdline(args))
        if not b.create(str(exe), command, None, None, False, 16384, None, str(cwd), c.byref(start), c.byref(proc)):
            raise c.WinError(c.get_last_error())
        try:
            deadline = time.monotonic() + 210
            log = out / "godot.log"
            while b.wait(proc.proc, 50) != 0:
                receipt["foreground_samples"] += 1
                pid = w.DWORD()
                b.u.GetWindowThreadProcessId(b.u.GetForegroundWindow(), c.byref(pid))
                if pid.value == proc.pid or b.clip() != initial:
                    raise RuntimeError("foreground or cursor clip changed")
                # A broken autoload leaves the entry scene running without a driver.
                if receipt["foreground_samples"] % 10 == 0 and log.exists():
                    if "SCRIPT ERROR:" in log.read_text(encoding="utf-8", errors="replace"):
                        raise RuntimeError(f"Probe failed, inspect {log}")
                if time.monotonic() > deadline:
                    raise TimeoutError("210 s rehearsal limit")
            code = w.DWORD()
            if not b.status(proc.proc, c.byref(code)):
                raise c.WinError(c.get_last_error())
            receipt.update(exit=code.value, clip_same=b.clip() == initial)
            if code.value or not receipt["foreground_samples"] or not receipt["clip_same"]:
                raise RuntimeError(receipt)
        finally:
            if b.wait(proc.proc, 0) != 0:
                b.stop(proc.proc, 1)
                b.wait(proc.proc, 1500)
            b.release(proc.thread)
            b.release(proc.proc)
    finally:
        b.close(handle)


def verify(out, receipt):
    data = json.loads((out / "tour.json").read_text())
    log = (out / "godot.log").read_text(encoding="utf-8", errors="replace")
    if "WHOLE TOUR PASS" not in log or "ERROR:" in log or not data["reload"]:
        raise RuntimeError("check godot.log")
    if [r["stage"] for r in data["rooms"]] != list(range(9)) or len(data["chapters"]) != 45:
        raise RuntimeError("missing contracts or chapters")
    frames = data["frame_samples"]
    if sorted(set(frames)) != frames or frames[-1] > data["samples"]:
        raise RuntimeError("frame timeline")
    for i in range(len(frames)):
        if (out / "frames" / f"{i:05d}.jpg").stat().st_size < 1024:
            raise RuntimeError("invalid frame")
    audio = out / "master.f32"
    if audio.stat().st_size != data["samples"] * 8:
        raise RuntimeError("short stereo mix")
    peak = 0
    with audio.open("rb") as source:
        while chunk := source.read(262144):
            buf = array("f", chunk)
            if not all(map(math.isfinite, buf)):
                raise RuntimeError("nonfinite mix")
            peak = max(peak, max(buf), -min(buf))
    if peak < 0.001:
        raise RuntimeError("silent master")
    receipt.update(frames=len(frames), seconds=data["samples"]/data["rate"], peak=peak,
                   contracts=len(data["rooms"]), medals=data["medals"], prestige=data["prestige"])
    return data


def encode(out, data):
    # Frame timestamps use the captured Master sample clock. FFmpeg duplicates
    # or drops JPGs for a 30 fps preview. Keep the original timeline and PCM.
    times, rate = data["frame_samples"], data["rate"]
    lines = ["ffconcat version 1.0"]
    for i, stamp in enumerate(times):
        end = times[i+1] if i+1 < len(times) else data["samples"]
        lines += [f"file frames/{i:05d}.jpg", "option framerate 1000",
                  f"duration {(end-(stamp if i else 0))/rate:.9f}"]
    lines += [f"file frames/{len(times)-1:05d}.jpg", "option framerate 1000"]
    (out / "frames.ffconcat").write_text("\n".join(lines)+"\n", encoding="utf-8")
    chapters = [";FFMETADATA1"]
    marks = data["chapters"]
    for i, item in enumerate(marks):
        end = marks[i+1]["sample"] if i+1 < len(marks) else data["samples"]
        if end > item["sample"]:
            chapters.extend(["[CHAPTER]", f"TIMEBASE=1/{rate}", f'START={item["sample"]}',
                             f"END={end}", f'TITLE={item["name"]}'])
    (out / "chapters.ffmeta").write_text("\n".join(chapters)+"\n", encoding="utf-8")
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-f", "concat", "-safe", "0",
                    "-i", "frames.ffconcat", "-f", "f32le", "-ar", str(rate), "-ac", "2",
                    "-i", "master.f32", "-i", "chapters.ffmeta", "-map", "0:v", "-map", "1:a",
                    "-map_chapters", "2", "-vf", "fps=30,format=yuv420p", "-c:v", "libx264",
                    "-threads", "4", "-preset", "veryfast", "-crf", "17", "-c:a", "aac",
                    "-b:a", "192k", "-movflags", "+faststart", "grand-tour.mp4"],
                   cwd=out, check=True, timeout=180)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--low", action="store_true")
    parser.add_argument("--encode", action="store_true")
    args = parser.parse_args()
    probe = here / "tour-walk.gd.txt"
    digest = b.sha(args.package)
    if digest != args.sha256.upper() or not probe.is_file():
        parser.error("candidate hash mismatch or missing driver")
    out = base / ("tour-" + uuid.uuid4().hex[:12])
    (out / "frames").mkdir(parents=True)
    print(out, flush=True)
    receipt = dict(sha256=digest, probe_sha256=b.sha(probe), low=args.low,
                   private_desktop=True, foreground_samples=0, passed=False)
    try:
        with tempfile.TemporaryDirectory(prefix="PrivateTour-") as tmp:
            cwd = Path(tmp)
            shutil.copyfile(probe, cwd / "tour-walk.gd")
            shutil.copyfile(args.package, cwd / "Test.exe")
            if b.sha(cwd / "Test.exe") != digest:
                raise RuntimeError("copy mismatch")
            (cwd / "override.cfg").write_text(
                '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
                f'[autoload]\nProbe="{(cwd / "tour-walk.gd").as_posix()}"\n'
                '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n', encoding="utf-8")
            capture(cwd, out, args.low, receipt)
        if b.sha(probe) != receipt["probe_sha256"] or b.sha(args.package) != digest:
            raise RuntimeError("driver or source package changed during rehearsal")
        data = verify(out, receipt)
        if args.encode:
            encode(out, data)
        receipt["passed"] = True
    finally:
        (out / "receipt.json").write_text(json.dumps(receipt, indent=2))
        print(receipt, flush=True)


if __name__ == "__main__":
    main()
