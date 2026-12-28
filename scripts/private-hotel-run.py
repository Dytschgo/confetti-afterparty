"""Private Windows hotel walkthrough of a staged embedded Godot export.

python -B scripts/private-hotel-run.py --package path/to/game.exe --out evidence/whole-game/hotel-01

Uses the normal main scene and the five --walk phases in verify.ps1.
An observer autoload in the temporary copy saves viewport JPEGs and Master
PCM. It sends no input, and never sets the user's current desktop. Capturing
and encoding are deliberately separate. These are not performance samples.
"""
import argparse
import ctypes as c
import ctypes.wintypes as w
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import time
import uuid
from types import SimpleNamespace


PHASES = {
    "fresh": ["00-title", "01-lobby-before", "02-shop", "03-lobby-clear",
              "04-dance-before", "14-relic-drift-before", "15-relic-drift-cleared",
              "05-relic", "06-fan-before", "07-fan-moving", "08-fan-lane",
              "09-ending", "10-lane-clean"],
    "reopen": ["11-reopened"],
    "interrupt": ["12-unload-interrupted"],
    "finish-unload": ["13-unload-completed"],
    "paid-reopen": [],
}
OBSERVER = r'''extends Node
var folder := ""
var walk := ""
var shots: Array = []
var frames := []
var chapters := []
var cap := AudioEffectCapture.new()
var stream: FileAccess
var started := 0
var due := 0
var samples := 0
var fps := 15
var fault := ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--walk="):
			walk = arg.trim_prefix("--walk=")
		elif arg.begins_with("--record="):
			folder = arg.trim_prefix("--record=")
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("observer.json")))
	fps = int(cfg.fps)
	shots = cfg.shots
	if walk.is_empty() or AudioServer.get_driver_name()!="Dummy" or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS):
		get_tree().quit(17)
		return
	stream = FileAccess.open(folder.path_join("master.f32"),FileAccess.WRITE)
	if stream==null:
		get_tree().quit(18)
		return
	cap.buffer_length = 4.0
	AudioServer.add_bus_effect(0,cap)
	started = Time.get_ticks_usec()
	RenderingServer.frame_post_draw.connect(_drawn)

func _drain() -> void:
	var n := cap.get_frames_available()
	if n>0:
		var audio := cap.get_buffer(n)
		stream.store_buffer(audio.to_byte_array())
		samples += audio.size()
	while not shots.is_empty() and FileAccess.file_exists(walk.path_join(str(shots[0])+".png")):
		chapters.append([shots.pop_front(),Time.get_ticks_usec()-started,samples])

func _drawn() -> void:
	_drain()
	var now := Time.get_ticks_usec()-started
	if now<due:
		return
	due = now+int(1000000.0/fps)
	var image := get_viewport().get_texture().get_image()
	if image==null or image.is_empty() or image.save_jpg(folder.path_join("%06d.jpg"%frames.size()),0.90)!=OK:
		fault = "viewport image unavailable"
		get_tree().quit(19)
		return
	frames.append([now,samples])

func _exit_tree() -> void:
	if stream==null:
		return
	_drain()
	stream.close()
	var result := {"frames":frames,"shots":chapters,"rate":AudioServer.get_mix_rate(),"samples":samples,
		"dropped":cap.get_discarded_frames(),"wall_us":Time.get_ticks_usec()-started,"fault":fault,
		"driver":AudioServer.get_driver_name(),"exported":not OS.has_feature("editor")}
	var f := FileAccess.open(folder.path_join("capture.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(result))
	f.close()
'''


def write(path, data):
    path.write_text(json.dumps(data, indent=2), encoding="utf-8")


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def check_progress(phase, proof):
    if proof["status"] != "pass":
        raise RuntimeError(f"Walkthrough did not pass: {phase}")
    if phase in ("fresh", "reopen"):
        state = proof["snapshot"]
        if (state["room_cleared"][0] is not True or state["remaining"][0] != 0
                or (phase == "fresh" and proof["milestones"].get("full_clear") is not True)):
            raise RuntimeError(f"Missing Lobby full clear: {phase}")


def run_phase(win, cwd, out, digest, phase, fps, realtime):
    # Use exactly the private desktop and process bindings of benchmark-tour.
    target = out / phase
    target.mkdir()
    write(target / "observer.json", dict(fps=fps, shots=PHASES[phase]))
    exe = cwd / "Test.exe"
    if win.sha(exe) != digest:
        raise ValueError("Changed package copy")
    log = target / "godot.log"
    save = "walk-save" if phase in ("fresh", "reopen") else "transaction-save"
    args = [str(exe), "--audio-driver", "Dummy", "--resolution", "1280x720",
            "--log-file", str(log), "--", "--walk="+(out/"walk").as_posix(),
            "--save-dir="+(out/save).as_posix(), "--phase="+phase, "--record="+target.as_posix()]
    if realtime:
        args.append("--real-time")
    start = win.SI()
    start.cb = c.sizeof(start)
    start.desktop = "HotelWalk"+uuid.uuid4().hex
    proc = win.PI()
    initial = win.clip()
    desktop = win.desk(start.desktop, None, None, 0, 511, None)
    if not desktop:
        raise c.WinError(c.get_last_error())
    samples = 0
    try:
        command = c.create_unicode_buffer(subprocess.list2cmdline(args))
        begin = time.monotonic()
        if not win.create(str(exe), command, None, None, False, 16384, None,
                          str(cwd), c.byref(start), c.byref(proc)):
            raise c.WinError(c.get_last_error())
        try:
            while win.wait(proc.proc, 50) != 0:
                samples += 1
                foreground = w.DWORD()
                win.u.GetWindowThreadProcessId(win.u.GetForegroundWindow(), c.byref(foreground))
                if foreground.value == proc.pid or win.clip() != initial:
                    raise RuntimeError("Foreground or cursor isolation lost")
                if time.monotonic()-begin > (900 if realtime else 220):
                    raise TimeoutError(phase)
                if time.monotonic()-begin > 25 and not (target/"000000.jpg").exists():
                    raise RuntimeError(f"No captured frame, inspect {log}")
            code = w.DWORD()
            if not win.status(proc.proc, c.byref(code)):
                raise c.WinError(c.get_last_error())
        finally:
            if win.wait(proc.proc, 0) != 0:
                win.stop(proc.proc, 1)
                win.wait(proc.proc, 2000)
            win.release(proc.thread)
            win.release(proc.proc)
    finally:
        win.close(desktop)
    result = dict(phase=phase, sha256=digest, private_desktop=True, save=save,
                  foreground_samples=samples, clip_same=win.clip()==initial, exit=code.value)
    write(target/"receipt.json", result)
    if not samples or not result["clip_same"] or code.value or "ERROR:" in log.read_text(encoding="utf-8", errors="replace"):
        raise RuntimeError(f"Package failed, inspect {log}")
    proof = read(out/"walk"/(phase+"-result.json"))
    check_progress(phase, proof)
    cap = read(target/"capture.json")
    if not cap["exported"] or cap["driver"]!="Dummy" or cap["fault"] or not cap["frames"]:
        raise RuntimeError(f"Invalid phase {phase}")
    for shot in PHASES[phase]:
        if (out/"walk"/(shot+".png")).stat().st_size < 5000:
            raise RuntimeError(f"Missing screenshot {shot}")
    if [r[0] for r in cap["shots"]] != PHASES[phase]:
        raise RuntimeError(f"Unobserved walkthrough checkpoint in {phase}")
    result.update(frames=len(cap["frames"]), samples=cap["samples"], dropped=cap["dropped"],
                  wall_us=cap["wall_us"], milestones=proof["milestones"])
    write(target/"receipt.json",result)
    print(phase, result["frames"], "frames,", cap["samples"], "audio samples", flush=True)
    return result


def capture(args, out):
    if os.name!="nt":
        raise RuntimeError("Private desktops require Windows")
    win = SimpleNamespace(**runpy.run_path(str(Path(__file__).with_name("benchmark-tour.py"))))
    win.u.GetForegroundWindow.restype = w.HWND
    win.u.GetWindowThreadProcessId.argtypes = [w.HWND, c.POINTER(w.DWORD)]
    package = args.package.resolve(strict=True)
    digest = win.sha(package)
    if args.sha256 and args.sha256.upper()!=digest:
        raise ValueError("Unexpected source package hash")
    out.mkdir(parents=True)
    if shutil.disk_usage(out).free < 5*1024**3:
        raise ValueError("Keep at least 5 GiB available for frames and encoding")
    phases = {}
    with tempfile.TemporaryDirectory(prefix="HotelWalk-") as folder:
        cwd = Path(folder)
        shutil.copyfile(package, cwd/"Test.exe")
        probe = cwd/"hotel_observer.gd"
        probe.write_text(OBSERVER, encoding="utf-8")
        (cwd/"override.cfg").write_text(
            '[autoload]\nHotelObserver="'+probe.as_posix()+'"\n'
            '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n',encoding="utf-8")
        summary = dict(package=str(package),sha256=digest,observer_sha256=win.sha(probe),
                       realtime=not args.fast, fps_ceiling=args.fps, phases=phases)
        write(out/"summary.json",summary)
        for phase in PHASES:
            phases[phase] = run_phase(win,cwd,out,digest,phase,args.fps,not args.fast)
            write(out/"summary.json",summary)
        if win.sha(package)!=digest or win.sha(cwd/"Test.exe")!=digest:
            raise RuntimeError("Executable changed during capture")


def encode(out):
    summary = read(out/"summary.json")
    if list(summary["phases"]) != list(PHASES):
        raise ValueError("The five phases have not passed")
    captures = {name:read(out/name/"capture.json") for name in PHASES}
    rate = int(captures["fresh"]["rate"])
    # Preserve real sample positions on the game's own audio clock.
    # If a capture is incomplete, retain its raw tracks but use wall time
    # for a silent film. Never fill in missing material from desktop audio.
    audible = all(not cap["dropped"] and cap["rate"]==rate and cap["samples"]>0
                  and (out/name/"master.f32").stat().st_size==8*cap["samples"]
                  for name,cap in captures.items())
    if audible:
        with (out/"fresh"/"master.f32").open("rb") as pcm:
            audible = any(block.strip(b"\0") for block in iter(lambda: pcm.read(65536),b""))
    def seconds(row):
        return row[-1]/rate if audible else row[-2]/1e6

    frames = ["ffconcat version 1.0"]
    chapters = []
    offset = 0.
    for name,cap in captures.items():
        duration = seconds([cap["wall_us"],cap["samples"]])
        chapters.append((offset,name))
        for shot in cap["shots"]:
            chapters.append((offset+seconds(shot),shot[0]))
        times = [seconds(f) for f in cap["frames"]]+[duration]
        times[0] = 0.
        for i,(a,b) in enumerate(zip(times,times[1:])):
            if b>a:
                last = f"file '{name}/{i:06d}.jpg'"
                frames.extend([last,"option framerate 1000",f"duration {b-a:.6f}"])
        offset += duration
    frames.extend([last,"option framerate 1000"])
    (out/"frames.ffconcat").write_text("\n".join(frames)+"\n", encoding="ascii")
    write(out/"chapters.json",dict(clock="Master" if audible else "wall", seconds=offset, chapters=chapters))
    meta = [";FFMETADATA1"]
    for (start,title),(end,_) in zip(chapters,chapters[1:]+[(offset,"")]):
        if round(end*1000)>round(start*1000):
            meta.extend(["[CHAPTER]","TIMEBASE=1/1000",f"START={round(start*1000)}",f"END={round(end*1000)}","title="+title])
    (out/"chapters.txt").write_text("\n".join(meta)+"\n",encoding="utf-8")
    cmd = ["ffmpeg","-nostdin","-loglevel","error","-n","-f","concat","-safe","0","-i","frames.ffconcat",
           "-f","ffmetadata","-i","chapters.txt"]
    if audible:
        tracks = "concat:"+"|".join(name+"/master.f32" for name in PHASES)
        cmd += ["-f","f32le","-ar",str(rate),"-ac","2","-i",tracks,"-map","0:v","-map","2:a","-c:a","aac","-b:a","192k"]
    # A repeated final image can otherwise extend the movie by the
    # previous frame interval when a phase ends on a slow screenshot.
    cmd += ["-t",f"{offset:.6f}","-map_chapters","1","-vf","fps=30,format=yuv420p","-c:v","libx264","-preset","veryfast",
            "-crf","18","-threads","4","-movflags","+faststart","hotel.mp4"]
    subprocess.run(cmd,cwd=out,timeout=900,check=True,creationflags=subprocess.CREATE_NO_WINDOW)
    print(out/"hotel.mp4", "Master audio" if audible else "silent fallback")


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package",type=Path)
    parser.add_argument("--out",type=Path,required=True,help="new, isolated output directory")
    parser.add_argument("--sha256",help="expected embedded package digest")
    parser.add_argument("--fps",type=int,default=15,choices=range(1,31))
    parser.add_argument("--fast",action="store_true",help="use walkthrough's 3x simulation speed")
    parser.add_argument("--no-video",action="store_true",help="capture only, skip FFmpeg")
    parser.add_argument("--encode-only",action="store_true",help="encode an existing capture without launching the game")
    args = parser.parse_args()
    folder = args.out.resolve()
    if not args.encode_only:
        if args.package is None:
            parser.error("--package required for a capture")
        capture(args,folder)
    if not args.no_video:
        encode(folder)
