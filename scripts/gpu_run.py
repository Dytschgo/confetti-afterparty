"""Run Godot with the real renderer while sharing one GPU between checkouts.

    python scripts/gpu_run.py [--seconds 90] [--exclusive] [--audible] -- <godot args>
    python scripts/gpu_run.py -- --script res://verify/focused/room_gallery.gd -- \
        --save-dir=C:/tmp/save --out=C:/tmp/shots --room=7

At most two windows run at once. --exclusive takes both slots, for frame timings
that must not include another run. Runs are silent (Dummy audio still mixes, so
bus captures work) unless --audible. The run is killed after --seconds, or
2 s after the first script error, since a failed script never quits by itself.
"""
import msvcrt, os, subprocess, sys, tempfile, threading, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("CONFETTI_GODOT") or os.path.join(
    os.environ["LOCALAPPDATA"], "ConfettiBuildTools", "Godot_v4.6.3-stable_win64_console.exe")


def take(name, wait=True):
    """The OS drops the lock when this process ends, however it ends."""
    handle = open(Path(tempfile.gettempdir()) / f"confetti-gpu-{name}.lock", "a+b")
    while True:
        try:
            handle.seek(0)
            msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
            return handle
        except OSError:
            if not wait:
                handle.close()
                return None
            time.sleep(0.25)


def main():
    args = sys.argv[1:]
    split = args.index("--") if "--" in args else len(args)
    own, godot = args[:split], args[split + 1:]
    if not any(a.startswith("--script") for a in godot) and not any("save-dir=" in a for a in godot):
        # The game alone would open the player's real save.
        sys.exit(__doc__ + "\nNothing started: give a --script or a --save-dir after the first --.")
    seconds = float(own[own.index("--seconds") + 1]) if "--seconds" in own else 90
    turn = take("turn")  # one waiter at a time, so exclusive runs can't deadlock
    if "--exclusive" in own:
        held = [take("0"), take("1")]
    else:
        held = []
        while not held:
            held = [h for h in [take("0", False) or take("1", False)] if h]
            if not held:
                time.sleep(0.25)
    turn.close()
    audio = [] if "--audible" in own else ["--audio-driver", "Dummy"]
    run = subprocess.Popen([GODOT, "--path", str(ROOT), *audio, *godot],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    failed = threading.Event()

    def relay():
        for line in run.stdout:
            print(line, end="", flush=True)
            if line.lstrip().startswith("SCRIPT ERROR"):
                failed.set()

    reader = threading.Thread(target=relay, daemon=True)
    reader.start()
    stop, code = time.monotonic() + seconds, None
    while code is None:
        try:
            code = run.wait(0.25)
        except subprocess.TimeoutExpired:
            if failed.is_set():
                stop = min(stop, time.monotonic() + 2)
                failed.clear()
            if time.monotonic() > stop:
                subprocess.run(["taskkill", "/T", "/F", "/PID", str(run.pid)], capture_output=True)
                print("GPU_RUN STOPPED: script error or time limit")
                code = 124
    reader.join(2)
    print(f"GPU_RUN EXIT={code}", flush=True)
    for handle in held:
        handle.close()
    return code


sys.exit(main())
