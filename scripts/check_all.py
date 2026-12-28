"""Run the headless regression cases with fresh saves and Dummy audio.

    python scripts/check_all.py                    ordinary cases
    python scripts/check_all.py --part 1/40        one balanced part
    python scripts/check_all.py --long             uninterrupted walks
    python scripts/check_all.py --all --no-retry   every ordinary and long case once
    python scripts/check_all.py --gates            short real-time checks
    python scripts/check_all.py --full [--base REV] [--list] [--logs DIR]
    python scripts/check_all.py --only journey,ui_fit
    python scripts/check_all.py --list

Betas use --full by default. Add --exhaustive to the beta command for
--all --no-retry. Both --full and --gates disable retries.
After any failed case the runner keeps the logs and exits 1, even if a
diagnostic retry passes. Invalid selections exit 2.
Set CONFETTI_TEST_VERBOSE=1 for Godot's verbose test logs. ObjectDB warnings
are reported for review and retain the logs even on an otherwise clean run.
"""
import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from contextvars import ContextVar
from pathlib import Path

import check_budget
from check_cases import CASES, ELSEWHERE, GATES, LONG, MELEE_CHECKS, NOT_TESTS, REAL_TIME, SAVE, THEN

ROOT = Path(__file__).resolve().parent.parent
FOCUSED = ROOT / "verify" / "focused"
TIMES = ROOT / "scripts" / "check_times.json"
GODOT = os.environ.get("CONFETTI_GODOT") or os.path.join(
    os.environ.get("LOCALAPPDATA", ""), "ConfettiBuildTools", "Godot_v4.6.3-stable_win64_console.exe")

ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
BROKEN = re.compile(
    r"^\s*(?:(?:USER )?(?:SCRIPT |RUNTIME |RESOURCE |PARSE |SHADER |FATAL )?ERROR\b|"
    r"FAIL(?:ED)?\b|handle_crash\b|FOCUSED .+ (?:FAIL\b|PASS: (?:0 checks\b|\d+ checks, [1-9]\d* failures\b))|"
    r"(?:Can't|Cannot|Could not|Unable to) (?:open|load|find) (?:resource|file|script)\b|"
    r"\d+ resources? still in use at exit\b)", re.I)
SUMMARY = re.compile(r"FOCUSED (.+) PASS: ([1-9]\d*) checks, 0 failures")
OBJECT_DB = re.compile(r"^\s*WARNING:.*\bObjectDB\b", re.I)
ECONOMY_CAPTURES = {"economy_sp", "economy_cash"}
FULL_TARGET_SECONDS = 600

# These older tests have their own terminal records. Never accept a single
# "PASS: ..." assertion, "pass" in prose or an unrelated fixture's result.
MARKERS = {
    "checks": r"Deterministic checks complete\. Failures: 0",
    "architecture_contacts": r"Architecture checks [1-9]\d*, failures 0",
    "tour_boost_art": r"Boost art: [1-9]\d* checks, 0 failures",
    "voice_checks": r"Voice checks passed: .+",
    "gallery_foley": r"Gallery foley failures=0",
    "tour": r"TOUR pass checks=[1-9]\d*",
    "drift": r"DRIFT pass checks [1-9]\d* removed \d+ slides \d+",
    "crew_wrist": "CREW WRIST PASS",
    "tour_route": "STANDING ROUTE PASS",
    "express_playtest": "EXPRESS PLAYTEST PASS",
    "express_profile": "EXPRESS PROFILE PASS",
    "pulse_profile": "PULSE PROFILE PASS",
    "vacuum_suction": "FOCUSED vacuum suction PASS",
    "storage_choice": r"FOCUSED storage-choice PASS checks=[1-9]\d* failures=0",
    "connected_gallery": r"FOCUSED connected-gallery PASS: 1900 .+",
    "connected_tour": r"FOCUSED connected-tour PASS: eleven main floors, .+",
    **{key: word + r" PASS checks [1-9]\d* failures 0" for key, word in (
        ("contract_halls", "TOUR HALLS"), ("scale_field", "SCALE FIELD"), ("tour_motion", "TOUR MOTION"))},
    **{key: word + r" PASS checks=[1-9]\d* failed=0" for key, word in (
        ("sweep_sound", "SWEEP SOUND"), ("encore", "ENCORE"))},
    **{key: key.upper() + r" pass checks=[1-9]\d* failures=0" for key in ("dense_pilot", "packed_paper_scale")},
}


def errors(text):
    return [line.strip() for line in ANSI.sub("", text).splitlines() if BROKEN.match(line)]


def passed(label, script, options, text):
    def option(key):
        prefix = f"--{key}="
        return next((arg[len(prefix):] for arg in options if arg.startswith(prefix)), None)

    name = script.split("/")[-1]
    lines = ANSI.sub("", text).splitlines()
    if name in ECONOMY_CAPTURES or name in {"connected_route", "whole_game"}:
        if name in ECONOMY_CAPTURES:
            if label != name:
                return False
        elif CASES[name].get(label) != options:
            return False
        summaries = {s.strip() for s in lines if s.strip().startswith("FOCUSED ")}
        mode = label.replace("_", "-")
        if name == "whole_game" and label != "whole_game_direct":
            mode = "whole-game"
        detail = "New Game, .+" if name == "connected_route" else r"[1-9]\d* checks, 0 failures"
        marker = f"FOCUSED {mode} PASS: {detail}"
        return len(summaries) == 1 and bool(re.fullmatch(marker, summaries.pop()))
    if name == "boss_melee":
        section = option("section")
        if section not in MELEE_CHECKS or label != f"boss_melee_{section}" or options != CASES[name][label]:
            return False
        # The console and engine log may each contain the same summary.
        summary = f"FOCUSED boss-melee-{section} PASS: {MELEE_CHECKS[section]} checks, 0 failures"
        return {s.strip() for s in lines if s.strip().startswith("FOCUSED ")} == {summary}
    expected = {"architecture_movement": "furniture"}.get(name, name)
    if label == "collection_find" or name == "one_instruction":
        expected = label
    marker = MARKERS.get(name)
    for line in reversed(lines):
        line = line.strip()
        if marker:
            if re.fullmatch(marker, line):
                return True
        elif name in {"buried_bank", "campaign_bank", "packed_pile"}:
            if line.startswith("{"):
                try:
                    report = json.loads(line)
                except ValueError:
                    continue
                return (report.get("status") == "pass" and report.get("failures") == 0 and
                        (report.get("checks", 0) > 0 if name == "packed_pile" else report.get("case") == name))
        elif line.startswith("FOCUSED "):
            if name == "quits":
                result = re.fullmatch(r"FOCUSED quits PASS: pressed Quit in (\w+) on run (\d+)", line)
                return bool(result and result.groups() == (option("menu"), option("run")))
            if name == "quit_loading":
                # Only the requested delay is printed. The live state and last mark vary.
                result = re.fullmatch(r"FOCUSED quit_loading PASS: closed after (\d+) ms \((?:card|open), [^()]*\)", line)
                return bool(result and result[1] == option("at"))
            if name == "card_breaks" and (action := option("do")) in ("close", "early"):
                # Restless runs and the separate --do=check restart use the normal summary.
                phrase = "closed the window on the way" if action == "close" else "quit in the first picture after"
                result = re.fullmatch(rf"FOCUSED card-breaks PASS: {phrase} (\w+)", line)
                return bool(result and result[1] == option("way"))
            result = SUMMARY.fullmatch(line)
            return bool(result and result[1].replace("-", "_") == expected)
    return False


def is_scene_tree(name):
    """Only runnable SceneTree scripts may be passed to Godot --script."""
    seen = set()
    while name not in seen:
        seen.add(name)
        text = (FOCUSED / f"{name}.gd").read_text(encoding="utf-8-sig")
        base = re.search(r"""^extends\s+(?:["']res://verify/focused/([\w-]+)\.gd["']|(\w+))\s*(?:#.*)?$""", text, re.M)
        if not base:
            return False
        if base[2]:
            return base[2] == "SceneTree"
        name = base[1]
    return False


def cases():
    found = {}
    names = set()

    def add(label, script, options):
        if not re.fullmatch(r"[\w-]+", label) or label.casefold() in names:
            raise ValueError(f"duplicate or unsafe case name: {label}")
        names.add(label.casefold())
        found[label] = (script, options)

    files = sorted(FOCUSED.rglob("*.gd"))
    missing = set(CASES) - {f.stem for f in files}
    if missing:
        raise ValueError(f"missing case scripts: {sorted(missing)}")
    for file in files:
        if file.parent != FOCUSED:
            raise ValueError(f"nested focused script needs classification: {file}")
        name = file.stem
        if name in NOT_TESTS and name not in CASES:
            continue
        if name in NOT_TESTS or not is_scene_tree(name):
            raise ValueError(f"{file.name} needs a runnable SceneTree or an explicit tool/helper entry")
        variants = CASES.get(name, {name: [SAVE]})
        if not variants:
            raise ValueError(f"no variants for {name}")
        for label, options in variants.items():
            add(label, f"focused/{name}", options)
    for name, options in ELSEWHERE.items():
        if not (FOCUSED.parent / f"{name}.gd").is_file():
            raise ValueError(f"missing test script: {name}.gd")
        add(name, name, options)
    missing = (LONG | REAL_TIME | set(GATES) | ECONOMY_CAPTURES) - found.keys()
    if missing:
        raise ValueError(f"missing named cases: {sorted(missing)}")
    return found


def engine(executable, args, home, log, limit, cwd):
    """Keep console stdout/stderr and the engine log. Either can report a failure."""
    appdata, local = home / "appdata", home / "local"
    appdata.mkdir(parents=True, exist_ok=True)
    local.mkdir(exist_ok=True)
    runtime = log.with_suffix(".godot.log")
    command = [str(executable), "--headless", "--audio-driver", "Dummy", "--log-file", str(runtime), *args]
    with log.open("xb") as sink:
        process = subprocess.Popen(command, stdout=sink, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
            env={**os.environ, "APPDATA": str(appdata), "LOCALAPPDATA": str(local)},
            cwd=cwd, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        try:
            code = process.wait(limit)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                # The Windows console executable starts the engine as a child.
                subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True)
            else:
                process.kill()
            process.wait(10)
            code = None
    text = log.read_text(encoding="utf-8", errors="replace")
    if runtime.exists():
        text += "\n" + runtime.read_text(encoding="utf-8", errors="replace")
    broken = list(dict.fromkeys(errors(text)))
    if code is None:
        broken.insert(0, f"did not finish in {limit:.0f} s")
    elif code:
        broken.insert(0, f"exit code {code}")
    elif not text.strip():
        broken.append("no engine output")
    return text, broken


# Workers can arrive together at a cold stage. Only the locks live beyond a run.
_STAGE_LOCKS = [threading.Lock() for _ in range(12)]

# Opt in by script. Some fixtures (including inherited ones) enforce exact
# argument lists. Benchmarks and field setup checks also need cold fields.
_FIELD_CONSUMERS = {f"focused/{name}" for name in """
    whole_game moved_keys quits watch_list room_changes quick_changes door_save card_breaks
    damaged_settings delivery_saves parking one_instruction paper_play garden_works nothing_hangs
    journey controls arcade_win_commit beta_ui options old_saves place_choice collection_route
    collection_activities collection_economy economy_sp economy_cash route_aurora_and_activities
    skill_training wave7_boosts_keys_voices wave11_swappable_skills_annihilator
    paper_finishes paper_scan portrait_hunt shock_pull deliveries deliveries_live ride_collector roller_contact
    works_winter ocean_sailing neon_encore foundry_crucible orbital_link orbital_strikes
    tidal_tide tidal_jobs express_schedule aurora_sky factory_host works_help works_reentry boss_second_half
""".split()}
_FIELD_BASIS = ContextVar("field_basis", default=None)


def _report_field_basis(directory):
    # A producer renames <recipe>/writing to columns only when complete.
    sizes = []
    for entry in directory.iterdir():
        if entry.is_symlink() or (os.name == "nt" and entry.is_junction()) or not entry.is_dir():
            continue
        columns = entry / "columns"
        if not columns.is_symlink() and columns.is_file():
            sizes.append(columns.stat().st_size)
    noun = "recipe" if len(sizes) == 1 else "recipes"
    print(f"Shared {len(sizes)} pristine field {noun} ({sum(sizes)} bytes).", flush=True)


def _shared_stage(label, script, options):
    """Only share known Collection setups. New or ambiguous options run privately."""
    if (options[:2] != [SAVE, "--collection-06"]
            or CASES.get(script.removeprefix("focused/"), {}).get(label) != options):
        return None
    match script, options[2:]:
        case "focused/door_save", []:
            return 11
        case "focused/quick_changes", ["--rooms=10,7" | "--rooms=9,6" | "--rooms=10,0,1,0"]:
            return 11
        case "focused/room_changes", [pair] if re.fullmatch(r"--pair=(?:[0-9]|10),(?:[0-9]|10)", pair):
            return 11
        case "focused/card_breaks", [way, action, at, *restart]:
            facts = "--facts={out}/facts.json"
            if (re.fullmatch(r"--way=(hall_ocean|aurora_express|lobby_orbital|lobby_club|hall_lobby|"
                             r"orbital_works|works_title|hall_title)", way)
                    and action in {"--do=close", "--do=restless", "--do=early"}
                    and re.fullmatch(r"--at=[0-9]+", at)
                    and restart == [facts, THEN, SAVE, "--collection-06", "--do=check", facts]):
                return 11
        case "focused/quits", [menu, run] if re.fullmatch(r"--run=1?[0-9]", run):
            return {"--menu=hotel": 0, "--menu=hall": 3, "--menu=valley": 11, "--menu=boss": 11}.get(menu)
        case "focused/damaged_settings", [part] if re.fullmatch(r"--part=[123]/3", part):
            return 3
        case "focused/watch_list" | "focused/delivery_saves" | "focused/parking", [place]:
            allowed = {"focused/watch_list": range(12), "focused/delivery_saves": range(2, 11),
                       "focused/parking": (9, 10)}
            return next((n for n in allowed[script] if place == f"--place={n}"), None)
        case ("focused/whole_game", [start, end]) | (
                "focused/moved_keys", ["--layout=arrows" | "--layout=mouse" | "--layout=shuffle", start, end]):
            # A fresh whole-game walk never stages. Moved keys also stage at zero.
            first = 1 if script == "focused/whole_game" else 0
            for n in range(first, 12):
                if start == f"--from={n}" and any(end == f"--to={m}" for m in range(n, 12)):
                    return n
    return None


def run(label, script, options, folder, limit, realtime=False):
    """A THEN restart shares this case's save. Retries get a fresh directory."""
    home = folder / label
    home.mkdir(parents=True)
    (home / "out").mkdir()
    starts = [[]]
    for option in options:
        if option == THEN:
            starts.append([])
        else:
            starts[-1].append(option)
    verbose = os.environ.get("CONFETTI_TEST_VERBOSE") == "1"
    warnings = []
    started = time.monotonic()
    for number, own in enumerate(starts):
        log = home / ("log.txt" if number == 0 else f"log-{number + 1}.txt")
        args = ["--path", str(ROOT)]
        if verbose:
            args.append("--verbose")
        if label not in REAL_TIME and not realtime:
            args += ["--fixed-fps", "60"]
        args += ["--script", f"res://verify/{script}.gd", "--",
                 *(o.format(save=(home / "save").as_posix(), out=(home / "out").as_posix()) for o in own)]
        if script in _FIELD_CONSUMERS and SAVE in own and (basis := _FIELD_BASIS.get()):
            args.append(f"--field-basis={basis.as_posix()}")
        # Only the first start of a staged Collection fixture may share setup.
        # Keep the original options intact for the exact pass-marker checks.
        stage = _shared_stage(label, script, options) if not number and folder.name != "again" else None
        with ExitStack() as cold:
            if stage is not None:
                base = folder / f".stage-{stage}"
                if not base.exists():
                    cold.enter_context(_STAGE_LOCKS[stage])
                    if base.exists():  # Another worker finished while we waited.
                        cold.close()
                args.append(f"--stage-base={base.as_posix()}")
            text, broken = engine(GODOT, args, home, log, limit, ROOT)
        # Console and file logs can contain the same warning. Keep it once per
        # start, including an earlier start that a later log would otherwise hide.
        messages = dict.fromkeys(line.strip() for line in ANSI.sub("", text).splitlines() if OBJECT_DB.match(line))
        for message in messages:
            warnings.append({"message": message, "log": str(log), "engine_log": str(log.with_suffix(".godot.log"))})
        if not broken and not passed(label, script, own, text):
            broken.append("ended without its passing line")
        if broken:
            break
    if not broken and label in ECONOMY_CAPTURES:
        # The economy CLI also uses run(). Only read this attempt's fresh save.
        try:
            from economy import validate_capture
            path = home / "save" / f"{label}.json"
            if options == [SAVE, "--economy-measure"]:
                validate_capture(label, path, measure=True)
            else:
                validate_capture(label, path)
        except (ImportError, OSError, ValueError) as exc:
            broken.append(f"invalid {label}.json: {exc}")
    count = next((int(m[2]) for line in ANSI.sub("", text).splitlines() if (m := SUMMARY.fullmatch(line.strip()))), 0)
    return {"label": label, "seconds": time.monotonic() - started, "broken": broken, "log": str(log),
            "checks": count, "verbose": verbose, "warnings": warnings, "process_starts": number + 1}


def economy_report(folder, pair):
    """Exercise the same cross-capture checks, chart and exports as the analysis CLI."""
    from economy import build_report, validate_capture, write_report
    from economy_capture import fingerprint

    sp, cash = (validate_capture(label, folder / label / "save" / f"{label}.json")
                for label in ("economy_sp", "economy_cash"))
    source = {"mode": "regression", "engine": Path(GODOT).name, "fingerprint": fingerprint(),
              "revision": "working tree" if (ROOT / ".git").exists() else "unversioned",
              "checks": {label: result["checks"] for label, result in pair.items()}}
    report = build_report(sp, cash, source)
    dest = folder / "economy"
    dest.mkdir()
    write_report(dest, report)


def changed_paths(base):
    if base is not None and not base.strip():
        raise ValueError("--base needs a branch or commit")

    def paths(*args):
        data = subprocess.check_output(["git", *args, "--"], cwd=ROOT)
        return set(data.decode("utf-8").split("\0")) - {""}

    # Separate diffs keep a staged edit even if undone in the working tree.
    # Without rename detection both the old and the new path are reported.
    diff = ("diff", "--name-only", "--no-renames", "-z")
    files = paths(*diff, "--cached") | paths(*diff)
    files |= paths("ls-files", "--others", "--exclude-standard", "-z")
    if base is not None:
        files |= paths(*diff, "--end-of-options", f"{base}...HEAD")
    return sorted(files)


def full_coverage(catalog, base):
    from check import GROUPS
    from full_manifest import required_cases
    from full_plan import build

    if (ROOT / ".git").exists():  # Also a file in a linked worktree.
        paths = changed_paths(base)
    elif base is not None:
        raise ValueError("--base requires a Git checkout")
    else:
        paths = []  # A source archive gets the clean baseline.
    plan = build(catalog, paths=paths)
    if not isinstance(plan, dict):
        raise ValueError("invalid full plan")
    selected, deferred, reasons = (plan.get(key) for key in ("selected", "deferred", "reasons"))
    if (not isinstance(selected, list) or not all(isinstance(name, str) for name in selected)
            or not isinstance(deferred, dict) or not isinstance(reasons, dict)):
        raise ValueError("full plan needs a selected list and deferred and reasons dictionaries")
    names = set(selected)
    if len(names) != len(selected) or names & deferred.keys() or (names | deferred.keys()) != catalog.keys():
        raise ValueError("full plan must partition the catalog exactly once between selected and deferred")
    if names != reasons.keys():
        raise ValueError("full plan needs reasons for exactly the selected cases")
    for name, reason in {**reasons, **deferred}.items():
        if not isinstance(reason, str) or not reason.strip():
            raise ValueError(f"full plan needs a reason for {name}")
    missing = (required_cases(GATES, GROUPS) | ECONOMY_CAPTURES) - names
    if missing:
        raise ValueError(f"full plan omitted required cases: {sorted(missing)}")
    return {"selected": selected, "deferred": deferred, "reasons": reasons, "paths": paths, "base": base}


def select(todo, known, own, coverage=None):
    if coverage is not None:
        names = coverage["selected"]
    elif own.only is not None:
        # Preserve the original selector, including in mixed --only lists.
        names = []
        for name in map(str.strip, own.only.split(",")):
            if name == "boss_melee":
                names.extend(CASES[name])
            else:
                names.append(name)
        missing = [n for n in names if n not in todo]
        if missing or len(names) != len(set(names)):
            raise ValueError("--only needs unique, known case names: " + repr(missing or names))
    else:
        names = [n for n in todo if own.all or (n in LONG) == own.long]
    order = sorted(names, key=lambda n: (-known.get(n, 10), n))
    if own.part:
        if not re.fullmatch(r"\d+/\d+", own.part):
            raise ValueError("--part needs for example 1/40")
        number, total = map(int, own.part.split("/"))
        if not 1 <= number <= total <= len(order):
            raise ValueError("--part needs nonempty parts, for example 1/40")
        loads, parts = [0.0] * total, [[] for _ in range(total)]
        for name in order:
            slot = loads.index(min(loads))
            loads[slot] += known.get(name, 10)
            parts[slot].append(name)
        order = parts[number - 1]
    if not order:
        raise ValueError("no cases selected")
    return order


def default_jobs(full):
    return 3 if full and sys.platform == "win32" else check_budget.DEFAULT_JOBS


def main(argv=None):
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
                                  allow_abbrev=False)
    ask.add_argument("--part", help="for example 1/40")
    ask.add_argument("--only", help="comma separated names (boss_melee runs all three melee sections)")
    check_budget.add_arguments(ask, full_jobs=default_jobs(True))
    ask.add_argument("--limit", type=float, default=100, help="seconds before a test counts as stuck")
    group = ask.add_mutually_exclusive_group()
    group.add_argument("--long", action="store_true", help="only the uninterrupted walks")
    group.add_argument("--all", action="store_true", help="all ordinary cases and the uninterrupted walks")
    group.add_argument("--full", action="store_true", help="adaptive suite without retries")
    group.add_argument("--gates", action="store_true", help="short, real-time PowerShell battery")
    ask.add_argument("--base", help="include committed changes since the merge base with this revision in --full")
    ask.add_argument("--import", dest="refresh", action="store_true", help="refresh Godot imports before testing")
    ask.add_argument("--list", action="store_true")
    ask.add_argument("--save-times", action="store_true", help="remember how long each case took")
    ask.add_argument("--real-time", action="store_true", help="never use simulated time")
    ask.add_argument("--no-retry", action="store_true")
    ask.add_argument("--logs", help="keep the logs in this new folder")
    # Keep an explicit --jobs 1 distinct from the Windows full-suite default.
    own = ask.parse_args(argv, namespace=argparse.Namespace(jobs=None))
    own.jobs = own.jobs or default_jobs(own.full)
    if not math.isfinite(own.limit) or own.limit <= 0:
        ask.error("--limit must be positive")
    if (own.all or own.gates) and own.only is not None:
        ask.error("--all and --gates cannot be combined with --only")
    if own.base is not None and not own.full:
        ask.error("--base requires --full")
    if own.full:
        if own.part is not None or own.only is not None:
            ask.error("--full cannot be combined with --part or --only")
        own.no_retry = True
        if not own.list:
            started = time.monotonic()
            check_budget.apply(own.cpu_percent)  # Include Git and planning in the same budget.
    if own.gates:
        own.only = ",".join(GATES)
        own.no_retry = own.real_time = True
    try:
        known = json.loads(TIMES.read_text()) if TIMES.exists() else {}
        todo = cases()
        coverage = full_coverage(todo, own.base) if own.full else None
        order = select(todo, known, own, coverage)
        # Untimed walks can take minutes. Prioritize them after assigning balanced parts.
        order.sort(key=lambda name: name not in LONG)
    except (ValueError, OSError, ImportError, subprocess.CalledProcessError) as exc:
        ask.error(str(exc))
    if coverage:
        workers = "worker" if own.jobs == 1 else "workers"
        print(f"Full coverage: {len(order)} selected, {len(coverage['deferred'])} deferred. "
              f"Target under {FULL_TARGET_SECONDS} s with {own.jobs} {workers}.", flush=True)
    if own.list:
        if coverage:
            print("Affected paths: " + (", ".join(map(repr, coverage["paths"])) or "none (baseline)"))
        for name in order:
            reason = f"  [{coverage['reasons'][name]}]" if coverage else ""
            duration = f"{known[name]:7.1f}" if name in known else "unknown"
            print(f"{duration} s  {name}  {' '.join(todo[name][1])}{reason}")
        if coverage:
            for name, reason in sorted(coverage["deferred"].items()):
                print(f"Deferred {name}: {reason}")
        missing = sum(name not in known for name in order)
        work = sum(known[name] for name in order if name in known)
        print(f"{len(order)} cases, {work:.0f} s of known work, {missing} untimed")
        return 0
    if not own.full:
        check_budget.apply(own.cpu_percent)
    if own.logs:
        folder = Path(own.logs).resolve()
        try:
            folder.mkdir(parents=True)
        except OSError as exc:
            ask.error(f"--logs needs a new folder: {exc}")
    else:
        folder = Path(tempfile.mkdtemp(prefix="confetti-check-")).resolve()
    if not own.full:
        started = time.monotonic()
    if own.refresh:
        log = folder / "import.txt"
        text, failures = engine(GODOT, ["--path", str(ROOT), "--editor", "--import", "--quit"],
                                folder, log, 900, ROOT)
        if failures or "Godot Engine" not in text:
            print(f"Import failed. See {log}", *failures[:10], sep="\n")
            return 1
        print("Import passed.", flush=True)

    def execute(name, dest=folder):
        limit = max(own.limit, 600) if name in LONG or own.long else own.limit
        # Set this in the worker. Direct callers of run(), including the economy
        # CLI, never inherit an unrelated full run's temporary directory.
        token = _FIELD_BASIS.set(basis)
        try:
            return run(name, *todo[name], dest, limit, own.real_time)
        finally:
            _FIELD_BASIS.reset(token)

    longs = len(LONG.intersection(order))
    print(f"Running {len(order) - longs} ordinary and {longs} long cases. Logs: {folder}", flush=True)
    with ExitStack() as resources:
        basis = None
        if own.full:
            # Fixture accepts only a sibling of the case homes. A leading dot
            # also keeps the random directory outside the case label namespace.
            basis = Path(resources.enter_context(tempfile.TemporaryDirectory(prefix=".field-basis-", dir=folder)))
        with ThreadPoolExecutor(own.jobs) as pool:
            results = list(pool.map(execute, order))
        if basis:
            _report_field_basis(basis)
    if [r["label"] for r in results] != order:
        raise RuntimeError("incomplete or mismatched case results")
    broken = [r for r in results if r["broken"]]
    if own.gates:
        for result in results:
            if not result["broken"]:
                print(f"  [PASS] {result['label']:<44} {result['seconds']:5.1f}s  {result['checks']} checks")
        if not broken:
            print(f"ALL {len(results)}/{len(results)} GATES PASSED ({sum(r['checks'] for r in results)} total assertions, 0 failures).")
    for result in broken:
        status = "BROKEN"
        if not own.no_retry:
            retry = result["retry"] = execute(result["label"], folder / "again")
            if not retry["broken"]:
                status = "UNSTEADY"
            print(f"Retry {retry['label']}: {'failed' if retry['broken'] else 'passed'}  log: {retry['log']}")
        print(f"{status} {result['label']} ({result['seconds']:.0f} s)  log: {result['log']}")
        for line in result["broken"][:8]:
            print(f"    {line[:220]}")
    # A report failure belongs to the pair. Rerunning either game alone cannot diagnose it.
    pair = {r["label"]: r for r in results if r["label"] in ECONOMY_CAPTURES and not r["broken"]}
    if pair.keys() == ECONOMY_CAPTURES:
        try:
            economy_report(folder, pair)
        except Exception as exc:
            # A chart crash must still leave a complete release summary.
            reason = f"combined economy report: {type(exc).__name__}: {exc}"
            print(f"BROKEN {reason}")
            for result in pair.values():
                result["broken"].append(reason)
                broken.append(result)
    warned = set()
    for result in results:
        for attempt in (result, result.get("retry")):
            if not attempt:
                continue
            for warning in attempt["warnings"]:
                warned.add(result["label"])
                suffix = " (retry)" if attempt is not result else ""
                print(f"{result['label']}{suffix} {warning['message']}\n"
                      f"    Console: {warning['log']}\n    Engine: {warning['engine_log']}")
    if own.save_times:
        known.update({r["label"]: round(r["seconds"], 1) for r in results if not r["broken"]})
        TIMES.write_text(json.dumps({k: known[k] for k in sorted(known) if k in todo}, indent=0) + "\n")
    (folder / "summary.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    elapsed = time.monotonic() - started
    if coverage:
        # The wall-clock target is advisory. All selected cases and the paired report have finished.
        overrun = elapsed >= FULL_TARGET_SECONDS
        # Count actual launches, including an optional import and only restarts reached.
        starts = int(own.refresh) + sum(r.get("process_starts", 1) for r in results)
        coverage.update(selected=order, elapsed_seconds=elapsed, target_seconds=FULL_TARGET_SECONDS, overrun=overrun,
                        jobs=own.jobs, cpu_percent=own.cpu_percent, process_starts=starts)
        (folder / "coverage.json").write_text(json.dumps(coverage, indent=2), encoding="utf-8")
        status = "OVERRUN" if overrun else "within target"
        print(f"Full suite {status}: {elapsed:.2f} s (target under {FULL_TARGET_SECONDS} s)")
    part = f" in part {own.part}" if own.part else ""
    print(f"{'BROKEN: %d of' % len(broken) if broken else 'Nothing broken:'} {len(results)} cases{part}, "
          f"{elapsed:.0f} s")
    if warned:
        print(f"Review ObjectDB warnings for {len(warned)} case(s). Summary: {folder / 'summary.json'}")
    if not broken and not own.logs and not warned:
        shutil.rmtree(folder)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
