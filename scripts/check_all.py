"""Tell whether anything is broken. Headless and silent; opens no window.

    python scripts/check_all.py --part 1/40    one part, about a minute
    python scripts/check_all.py                every part, one after the other
    python scripts/check_all.py --long         the four walks that take minutes
    python scripts/check_all.py --only journey,ui_fit
    python scripts/check_all.py --list

Runs every headless test in verify/focused/. Each gets its own new save folder
and its own %APPDATA%, so none can touch the real save. Prints only what broke:
a test that exits with an error, logs a script or engine error, never reaches its
passing line, or runs out of time. A broken test runs once more by itself; if
it then passes it is listed as UNSTEADY and does not fail the command.
Exit code: 0 nothing broken, 1 something broken, 2 wrong use.
"""
import argparse, json, os, re, shutil, subprocess, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOCUSED = ROOT / "verify" / "focused"
TIMES = ROOT / "scripts" / "check_times.json"  # seconds per case, to balance the parts
GODOT = os.environ.get("CONFETTI_GODOT") or os.path.join(
    os.environ["LOCALAPPDATA"], "ConfettiBuildTools", "Godot_v4.6.3-stable_win64_console.exe")

from check_cases import ALLOWED, CASES, ELSEWHERE, LONG, NOT_TESTS, REAL_TIME, SAVE, THEN, TOOL_NAMES  # noqa: E402

BROKEN = re.compile(r"^\s*(?:\x1b\[[0-9;]*m)*(SCRIPT ERROR|USER SCRIPT ERROR|ERROR|Parse Error|FAIL|Failed to load|handle_crash)\b.*", re.M)
# Older tests end in their own words: "PASS", "Voice checks passed", "failures 0".
PASSED = re.compile(r"\bpass(?:ed|es)?\b|failures\W{0,3}0\b|\b0 failures", re.I)


def is_scene_tree(name):
    """Follow `extends` until SceneTree. Starting anything else opens an error window."""
    for _ in range(12):
        text = (FOCUSED / f"{name}.gd").read_text(encoding="utf-8")
        base = re.search(r'^extends\s+(?:"res://verify/focused/(\w+)\.gd"|(\w+))', text, re.M)
        if not base:
            return False
        if base[2]:
            return base[2] == "SceneTree"
        name = base[1]
    return False


def cases():
    found = {}
    for file in sorted(FOCUSED.glob("*.gd")):
        if file.stem in NOT_TESTS or file.stem.endswith(TOOL_NAMES) or not is_scene_tree(file.stem):
            continue
        for label, options in CASES.get(file.stem, {file.stem: [SAVE]}).items():
            found[label] = (f"focused/{file.stem}", options)
    for name, options in ELSEWHERE.items():
        found[name] = (name, options)
    return found


def run(label, script, options, folder, limit, realtime=False):
    """Start the test. Options with THEN in them are several starts, one after
    the other, with the same save. Only the first finds an empty folder."""
    home = folder / label
    shutil.rmtree(home, ignore_errors=True)
    (home / "appdata").mkdir(parents=True)
    (home / "out").mkdir()
    starts, seconds, broken = [[]], 0.0, []
    for option in options:
        if option == THEN:
            starts.append([])
        else:
            starts[-1].append(option)
    for number, own in enumerate(starts):
        log = home / ("log.txt" if number == 0 else f"log-{number + 1}.txt")
        took, broken = start(label, script, own, home, log, limit, realtime)
        seconds += took
        if broken:
            break
    return {"label": label, "seconds": seconds, "broken": broken, "log": log}


def start(label, script, options, home, log, limit, realtime):
    command = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT)]
    # Simulated time runs as fast as the computer can; tests that measure
    # the real clock (threads, sounds) are listed in REAL_TIME.
    simulated = label not in REAL_TIME and not realtime
    if simulated:
        command += ["--fixed-fps", "60"]
    command += ["--script", f"res://verify/{script}.gd", "--",
        *(o.format(save=(home / "save").as_posix(), out=(home / "out").as_posix()) for o in options)]
    started = time.monotonic()
    with open(log, "wb") as sink:
        process = subprocess.Popen(command, stdout=sink, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
            env={**os.environ, "APPDATA": str(home / "appdata")}, creationflags=subprocess.CREATE_NO_WINDOW)
        try:
            code = process.wait(limit)
        except subprocess.TimeoutExpired:
            # The console program starts the engine as a child: end both.
            subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True)
            process.wait(10)
            code = None
    seconds = time.monotonic() - started
    text = log.read_text(encoding="utf-8", errors="replace")
    allowed = ALLOWED.get(label, []) + ALLOWED["*"]
    if simulated:
        # Sounds end on the real clock: the last ones still hold their files.
        allowed = allowed + ["resources still in use at exit"]
    lines = [m[0].strip() for m in BROKEN.finditer(text) if not any(a in m[0] for a in allowed)]
    if code is None:
        lines.insert(0, f"did not finish in {limit:.0f} s")
    elif code:
        lines.insert(0, f"exit code {code}")
    # Only at the end: a test that stopped half way may have praised a step before.
    elif not PASSED.search("\n".join([l for l in text.splitlines() if l.strip() and not l[0].isspace()][-12:])):
        lines.insert(0, "ended without its passing line")
    return seconds, lines


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--part", help="for example 1/40")
    ask.add_argument("--only", help="comma separated names")
    ask.add_argument("--jobs", type=int, default=3, help="tests at once (default 3: the computer is shared)")
    ask.add_argument("--limit", type=float, default=100, help="seconds before a test counts as stuck")
    ask.add_argument("--long", action="store_true", help="only the few walks that take minutes")
    ask.add_argument("--list", action="store_true")
    ask.add_argument("--save-times", action="store_true", help="remember how long each case took")
    ask.add_argument("--real-time", action="store_true", help="never use simulated time")
    ask.add_argument("--no-retry", action="store_true")
    ask.add_argument("--logs", help="keep the logs in this new folder")
    own = ask.parse_args()
    known = json.loads(TIMES.read_text()) if TIMES.exists() else {}
    todo = cases()
    if own.only:
        names = own.only.split(",")
        missing = [n for n in names if n not in todo]
        if missing:
            ask.error("unknown: " + ", ".join(missing))
        todo = {n: todo[n] for n in names}
    else:
        todo = {n: todo[n] for n in todo if (n in LONG) == own.long}
    if own.long:
        own.limit = max(own.limit, 600)
    # Longest first, always into the emptiest part. Same split on every computer.
    order = sorted(todo, key=lambda n: (-known.get(n, 10), n))
    if own.part:
        number, total = map(int, own.part.split("/"))
        if not 1 <= number <= total:
            ask.error("--part needs for example 1/40")
        loads, parts = [0.0] * total, [[] for _ in range(total)]
        for name in order:
            slot = loads.index(min(loads))
            loads[slot] += known.get(name, 10)
            parts[slot].append(name)
        order = parts[number - 1]
    if own.list:
        for name in order:
            print(f"{known.get(name, 0):6.1f} s  {name}  {' '.join(todo[name][1])}")
        print(f"{len(order)} cases, {sum(known.get(n, 10) for n in order):.0f} s of work")
        return 0
    folder = Path(own.logs) if own.logs else Path(tempfile.mkdtemp(prefix="confetti-check-"))
    started = time.monotonic()
    def limit(name):
        return max(own.limit, 600) if name in LONG else own.limit

    with ThreadPoolExecutor(max(1, own.jobs)) as pool:
        results = list(pool.map(lambda n: run(n, *todo[n], folder, limit(n), own.real_time), order))
    broken = []
    for result in results:
        if not result["broken"]:
            continue
        again = None if own.no_retry else run(result["label"], *todo[result["label"]], folder / "again", limit(result["label"]), own.real_time)
        if again and not again["broken"]:
            print(f"UNSTEADY {result['label']}: failed once, then passed alone. First: {result['broken'][0][:160]}")
            continue
        broken.append(result)
        print(f"BROKEN {result['label']} ({result['seconds']:.0f} s)  log: {result['log']}")
        for line in dict.fromkeys(result["broken"][:8]):
            print(f"    {line[:220]}")
    if own.save_times:
        known.update({r["label"]: round(r["seconds"], 1) for r in results})
        TIMES.write_text(json.dumps({k: known[k] for k in sorted(known) if k in cases()}, indent=0) + "\n")
    part = f" in part {own.part}" if own.part else ""
    print(f"{'BROKEN: %d of' % len(broken) if broken else 'Nothing broken:'} {len(results)} cases{part}, "
        f"{time.monotonic() - started:.0f} s" + (f"\nLogs: {folder}" if broken else ""))
    if not broken and not own.logs:
        shutil.rmtree(folder, ignore_errors=True)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
