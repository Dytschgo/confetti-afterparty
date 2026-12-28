"""Play the Proprietor fight turn by turn: real renderer, real inputs, and time
that stands still while you think.

    python scripts/play_boss.py start DIR [--profile=average] [--seed=0]  (keep running in the background)
    python scripts/play_boss.py do DIR "hold w; wait 0.5; tap lmb; wait 0.4" --gap 0.1 --shot
    python scripts/play_boss.py quit DIR
    python scripts/play_boss.py replay DIR NEW_DIR [--seed=4] [--headless]

Commands: wait SECONDS, tap KEY, hold KEY, release KEY, look DX DY (mouse
pixels), restart. Keys: w a s d shift ctrl space tab q r f e x c v lmb rmb.
--gap saves a contact sheet with a frame every GAP seconds (at most 24).
--shot saves the last frame at full size. The answer is JSON: what the screen
shows, plus the events with their times. From Python: import do from here.
Use --profile=under, --profile=average or --profile=full for a campaign
loadout. Omit the flag for the original practice arena. Keep session.json with
the inputs. Replay uses the recorded profile and seed unless overridden.
"""
import argparse, json, os, shutil, subprocess, sys, time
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


def read_record(path):
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        sys.exit(f"Cannot read recording {path}: {error}")
    if not isinstance(data, dict):
        sys.exit(f"Expected a JSON object in {path}")
    return data


def stage_replay(source, folder):
    """Queue the original requests in a new session. Never wait for a missing turn."""
    session = {}
    header = source / "session.json"
    if header.is_file():
        session = read_record(header)
        if not isinstance(session.get("profile"), str) or type(session.get("seed")) is not int:
            sys.exit(f"Invalid recording metadata in {header}")
    else:
        print("Legacy inputs have no recorded seed or profile. Supply --seed and --profile to repeat a setup.",
              file=sys.stderr)
    inputs = list(source.glob("in_*.json"))
    if not inputs:
        sys.exit(f"No inputs in {source}")
    for turn in range(len(inputs)):
        path = source / f"in_{turn}.json"
        request = read_record(path)
        if request.get("quit"):
            if turn + 1 != len(inputs):
                sys.exit(f"Unexpected inputs after {path}")
        elif not isinstance(request.get("do"), str):
            sys.exit(f"Missing command in {path}")
    for path in inputs:
        shutil.copyfile(path, folder / path.name)
    if not request.get("quit"):
        do(folder, quit=True)
    return session


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    verbs = parser.add_subparsers(dest="verb", required=True)
    start = verbs.add_parser("start")
    replay = verbs.add_parser("replay")
    replay.add_argument("source", type=Path)
    replay.add_argument("--headless", action="store_true", help="skip screenshots and contact sheets")
    for command in (start, replay):
        command.add_argument("folder", type=Path)
        command.add_argument("--profile")
        command.add_argument("--seed", type=int)
    turn = verbs.add_parser("do")
    turn.add_argument("folder", type=Path)
    turn.add_argument("text")
    turn.add_argument("--gap", type=float, default=0.0)
    turn.add_argument("--shot", action="store_true")
    verbs.add_parser("quit").add_argument("folder", type=Path)
    args = parser.parse_args()
    folder = args.folder.resolve()
    if args.verb == "quit":
        do(folder, quit=True)
        return
    if args.verb == "do":
        print(json.dumps(do(folder, args.text, args.gap, args.shot), indent=1))
        return

    folder.mkdir(parents=True, exist_ok=True)
    if (folder / "session.json").exists() or any(folder.glob("in_*.json")) or any(folder.glob("out_*.json")):
        sys.exit("Use a new folder for each session.")
    session = stage_replay(args.source.resolve(), folder) if args.verb == "replay" else {}
    profile = args.profile if args.profile is not None else session.get("profile", "")
    seed = args.seed if args.seed is not None else session.get("seed")
    options = [f"--dir={folder.as_posix()}", f"--save-dir={(folder / 'save').as_posix()}", f"--profile={profile}"]
    if seed is not None:
        options.append(f"--seed={seed}")
    display = ["--headless", "--fixed-fps", "60"] if args.verb == "replay" and args.headless else []
    appdata = folder / "appdata"
    appdata.mkdir(exist_ok=True)
    sys.exit(subprocess.run([sys.executable, str(ROOT / "scripts/gpu_run.py"), "--seconds", "5400", "--",
        *display, "--script", "res://verify/focused/boss_play.gd", "--", *options],
        env={**os.environ, "APPDATA": str(appdata)}).returncode)


if __name__ == "__main__":
    main()
