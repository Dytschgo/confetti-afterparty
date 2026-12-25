"""Play the Proprietor fight turn by turn: real renderer, real inputs, and time
that stands still while you think.

    python scripts/play_boss.py start DIR          (keep running in the background)
    python scripts/play_boss.py do DIR "hold w; wait 0.5; tap lmb; wait 0.4" --gap 0.1 --shot
    python scripts/play_boss.py quit DIR

Commands: wait SECONDS, tap KEY, hold KEY, release KEY, look DX DY (mouse
pixels), restart. Keys: w a s d shift ctrl space tab q r f e x c v lmb rmb.
--gap saves a contact sheet with a frame every GAP seconds (at most 24).
--shot saves the last frame at full size. The answer is JSON: what the screen
shows, plus the events with their times. From Python: import do from here.
"""
import json, os, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def do(folder, text="", gap=0.0, shot=False, quit=False, timeout=120):
    folder = Path(folder).resolve()
    turn = len(list(folder.glob("in_*.json")))
    part = folder / "in.tmp"
    part.write_text(json.dumps({"do": text, "gap": gap, "shot": shot, "quit": quit}))
    os.replace(part, folder / f"in_{turn}.json")
    if quit:
        return {}
    answer, stop = folder / f"out_{turn}.json", time.monotonic() + timeout
    while not answer.exists():
        if time.monotonic() > stop:
            raise TimeoutError("The game does not answer. Is `start` running, and has the window opened?")
        time.sleep(0.01)
    time.sleep(0.01)
    return json.loads(answer.read_text(encoding="utf-8"))


def main():
    verb, folder = sys.argv[1], Path(sys.argv[2]).resolve()
    if verb == "start":
        folder.mkdir(parents=True, exist_ok=True)
        if any(folder.glob("in_*.json")):
            sys.exit("Use a new folder for each session.")
        sys.exit(subprocess.run([sys.executable, str(ROOT / "scripts/gpu_run.py"), "--seconds", "5400", "--",
            "--script", "res://verify/focused/boss_play.gd", "--", f"--dir={folder.as_posix()}"]).returncode)
    if verb == "quit":
        do(folder, quit=True)
    else:
        gap = float(sys.argv[sys.argv.index("--gap") + 1]) if "--gap" in sys.argv else 0.0
        print(json.dumps(do(folder, sys.argv[3], gap, "--shot" in sys.argv), indent=1))


if __name__ == "__main__":
    main()
