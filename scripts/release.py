"""Build, test and publish the game. This PC does the work, GitHub keeps the result.

  python scripts/release.py beta 0.10.0-beta.1     build and test HEAD, publish it on the beta branch
  python scripts/release.py beta 0.10.0-beta.1 --dry-run     build a local zip without fetching or publishing
  python scripts/release.py beta 0.10.0-beta.1 --from-zip PATH --publish     reuse that tested zip
  python scripts/release.py promote 0.10.0-beta.1  make that exact tested build the main version 0.10.0

Everything is built from a clean checkout of the commit, so a file that exists
only on this PC breaks the release here and not on the next PC.
Set CONFETTI_COLD_IMPORT=1 to rebuild and refresh the local import cache.
GitHub gets one commit per release, without the local working history.
"""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path
import check_budget
import release_imports
from check_all import FULL_TARGET_SECONDS, GODOT, LONG, THEN, cases, default_jobs, engine, errors
from verify_windows_game import digest as exe_digest

ROOT = Path(__file__).resolve().parents[1]
REPO = "Dytschgo/confetti-afterparty"
PUSH = "git@github.com:%s.git" % REPO
NAME = "Confetti Afterparty"
MAIL = "confetti-afterparty@users.noreply.github.com"
VERSION = r"\d+\.\d+\.\d+"
PRACTICE_FILE = "ConfettiAfterparty/Play-Proprietor-Maxed.cmd"
PRACTICE_FLAG = "--boss-maxed"
# Resolve from the extracted launcher, even when the caller has another cwd.
PRACTICE_CMD = (
    '@echo off\r\n'
    'setlocal DisableDelayedExpansion\r\n'
    'if not exist "%~dp0ConfettiAfterparty.exe" (\r\n'
    '    echo Extract the whole ZIP before starting Proprietor practice.\r\n'
    '    pause\r\n'
    '    exit /b 1\r\n'
    ')\r\n'
    f'start "" /D "%~dp0." "%~dp0ConfettiAfterparty.exe" -- {PRACTICE_FLAG}\r\n'
).encode("ascii")
WRITER_TOKEN = r"[0-9]+-[0-9a-f]{24}"
LOCAL_SAVE = re.compile(
    r"journey-[01]\.save(?:\.writing-.*)?|(?:shift|tour)-[01]\.save(?:\.writing)?|"
    r"\.journey-conflict-[0-9a-f]{24}|"
    rf"\.journey-publish(?:-{WRITER_TOKEN})?|"
    rf"\.writer-{WRITER_TOKEN}(?:\.reap(?:-.*)?)?", re.ASCII | re.I)
SECRETS = r"gh[opsu]_[A-Za-z0-9]{30}|github_pat_|sk-[A-Za-z0-9_-]{24}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30}|BEGIN [A-Z ]*PRIVATE KEY"


def run(*args, cwd=ROOT, env=None, ok=(0,), stream=False, log=None):
    done = subprocess.run([str(a) for a in args], cwd=cwd, env=env, text=True, encoding="utf-8",
                          errors="replace", stdout=None if stream else subprocess.PIPE, stderr=subprocess.STDOUT)
    output = done.stdout or ""
    if log is not None:
        log.write_text(output, encoding="utf-8")
    if done.returncode not in ok:
        sys.exit("STOPPED at: %s\n%s" % (" ".join(map(str, args))[:200], output[-3000:]))
    return output.strip()


def step(text):
    print("%s  %s" % (time.strftime("%H:%M:%S"), text), flush=True)


def private_text():
    """Nothing private may be in a public file."""
    # A forced add bypasses .gitignore. Check the snapshot's names before reading any blobs.
    for path in run("git", "ls-tree", "-rz", "--name-only", "HEAD").split("\0"):
        if any(LOCAL_SAVE.fullmatch(part) for part in path.split("/")):
            sys.exit("STOPPED: local save or recovery file in HEAD")
    words = [re.escape(w) for w in (os.environ.get("USERNAME", ""), run("git", "config", "user.email")) if len(w) > 3]
    found = run("git", "grep", "-lIiE", "|".join(words), "HEAD", ok=(0, 1)) if words else ""
    found += run("git", "grep", "-lIE", SECRETS, "HEAD", "--", ".", ":!scripts/release.py", ok=(0, 1))
    if found:
        sys.exit("STOPPED: private text in\n" + found)


def release_parent(offline):
    if not offline:
        run("git", "fetch", "origin")
    heads = run("git", "for-each-ref", "--format=%(refname:short)", "refs/remotes/origin").split()
    return next((ref for ref in ("origin/beta", "origin/main") if ref in heads), None)


def snapshot(version, parent):
    if not parent:
        return run("git", "rev-parse", "HEAD")  # offline checkout with no remote
    env = dict(os.environ, GIT_AUTHOR_NAME=NAME, GIT_AUTHOR_EMAIL=MAIL, GIT_COMMITTER_NAME=NAME, GIT_COMMITTER_EMAIL=MAIL)
    return run("git", "commit-tree", "HEAD^{tree}", "-p", parent, "-m", "%s %s" % (NAME, version), env=env)


def check_engine(exe, args, home, name, cwd, timeout):
    log = home / (name + ".txt")
    text, broken = engine(exe, args, home, log, timeout, cwd)
    if broken:
        sys.exit(f"STOPPED: {name} failed. See {log}\n" + "\n".join(broken[:12]))
    return text


# A release template ignores --script. This external autoload leaves the
# packaged main scene and its inputs alone until the startup window is over.
STARTUP_DRIVER = """extends Node

const FRAMES := 400

func _practice_ready(host) -> bool:
    if not host.has_method("_make_boss") or host._campaign_return or host._campaign_journey != null or host._save_dir != "":
        return false
    var boss = host._active
    if not boss or not boss.has_method("_hud_view") or not boss._built or not boss._maxed_practice:
        return false
    var view: Dictionary = boss._hud_view()
    if view.ultra_list.size() != 6 or view.passives.size() != 6 or boss._loadout.skills.size() != 12:
        return false
    for skill in boss._loadout.skills.values():
        if not skill.mastered:
            return false
    return view.ultra_ready and view.flasks_max == 6 and boss.help.get("second_try", false) and boss._start_ammo == boss.DEFAULT_AMMO

func _players() -> Array[Node]:
    var players: Array[Node] = []
    for kind in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
        players.append_array(get_tree().root.find_children("*", kind, true, false))
    return players

func _ready() -> void:
    var tree := get_tree()
    # process_frame fires before _process. Count complete frames from the first one.
    await tree.process_frame
    for frame in FRAMES:
        await tree.process_frame
    if not tree.current_scene or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
        push_error("Expected a live headless scene with Dummy audio")
        tree.quit(1)
        return
    var args := OS.get_cmdline_user_args()
    if "--boss-maxed" in args and not _practice_ready(tree.current_scene):
        push_error("Maxed practice did not open with a complete, isolated loadout")
        tree.quit(1)
        return

    # The journey score lives beside the current scene. Stop its crossfade
    # and the room's own controllers from starting more voices during drain.
    var pending: Array[WeakRef] = []
    for player in _players():
        if player.has_stream_playback():
            pending.append(weakref(player.get_stream_playback()))
        player.stop()
    for branch in tree.root.get_children():
        if branch != self:
            branch.process_mode = Node.PROCESS_MODE_DISABLED
    var sounds = load("res://game/sounds.gd")
    await sounds.drain(tree)
    # Observe mixer ownership without retaining the playbacks ourselves.
    var deadline := Time.get_ticks_msec() + 4000
    var held := func(ref: WeakRef) -> bool: return ref.get_ref() != null
    while pending.any(held) and Time.get_ticks_msec() < deadline:
        await tree.process_frame
    if pending.any(held) or _players().any(func(player): return player.has_stream_playback()):
        push_error("Startup playback still held or restarted during mixer drain")
        tree.quit(1)
        return

    var mode := "campaign"
    if "--factory-playtest" in args:
        mode = "factory"
    elif "--boss-playtest" in args:
        mode = "boss"
    elif "--boss-maxed" in args:
        mode = "practice"
    print("STARTUP PASS ", mode, " ", FRAMES, " frames, mixer drained")
    tree.quit()
"""


def startup(exe, work, *, jobs=None):
    from concurrent.futures import ThreadPoolExecutor

    def start(name, way):
        home = work / name
        home.mkdir()
        save = home / "save"  # Must not exist until the game opens the new profile.
        text = check_engine(game, ["--verbose", "--", "--save-dir=" + save.as_posix(),
            "--collection-06", *way], home, "startup", game.parent, 90)
        scenes = ["main"] if not way else ["main", "factory_host"]
        for scene in scenes:
            if not re.search(r"Loading resource: res://\.godot/exported/[^/]+/export-[0-9a-f]+-" + scene + r"\.scn\b", text):
                sys.exit(f"STOPPED: {name} did not load the packaged {scene} scene. See {home}")
        if not way and not save.is_dir():
            sys.exit(f"STOPPED: campaign did not open its disposable save. See {home}")
        if name == "practice" and save.exists():
            sys.exit(f"STOPPED: practice opened a campaign save. See {home}")
        # The factory host preloads the boss scene in both modes. Only the
        # actual room loads its track, so a second valley launch cannot pass.
        track = {"factory": "valley", "boss": "boss_phase1", "practice": "boss_phase1"}.get(name)
        if track and f"Loading resource: res://assets/audio/room_music/{track}.ogg" not in text:
            sys.exit(f"STOPPED: {name} did not reach its own room. See {home}")
        # The console and engine log may both contain the same confirmation.
        confirmations = {line for line in text.splitlines() if line.startswith("STARTUP ")}
        if confirmations != {f"STARTUP PASS {name} 400 frames, mixer drained"}:
            sys.exit(f"STOPPED: {name} did not confirm startup and mixer drain. See {home}")

    modes = [("campaign", []), ("factory", ["--factory-playtest"]), ("boss", ["--boss-playtest"]),
             ("practice", [PRACTICE_FLAG])]
    if jobs is None:
        jobs = default_jobs(True)
    # Only the private copy sees override.cfg. All workers share these three
    # files read-only and keep separate profiles, saves and both engine logs.
    with tempfile.TemporaryDirectory(prefix="confetti-startup-") as folder:
        stage = Path(folder).resolve()
        game = stage / exe.name
        expected = exe_digest(exe)
        shutil.copyfile(exe, game)
        if exe_digest(game) != expected:
            sys.exit("STOPPED: staged startup EXE differs from input")
        driver = stage / "Startup.gd"
        driver.write_text(STARTUP_DRIVER, encoding="utf-8")
        override = stage / "override.cfg"
        override.write_text(f'[autoload]\nStartupSmoke="{driver.as_posix()}"\n', encoding="utf-8")
        for path in (game, driver, override):
            path.chmod(0o555)
        if jobs == 1:
            for name, way in modes:
                start(name, way)
        else:
            # Join every launch before raising the first failure in mode order.
            with ThreadPoolExecutor(min(jobs, len(modes))) as pool:
                launches = [pool.submit(start, name, way) for name, way in modes]
            for launch in launches:
                launch.result()
        if exe_digest(game) != expected or exe_digest(exe) != expected:
            sys.exit("STOPPED: EXE changed during startup")


def verify_export(source, work, exe, tests, *, jobs=None):
    step("inspect Windows package")
    print(run(sys.executable, "scripts/check_windows_package.py", exe, cwd=source))
    step("start the finished game four ways, including maxed practice")
    startup(exe, work, jobs=jobs)
    if tests:
        log = work / "windows-game.txt"
        step(f"play the packaged game from New Game and Continue. Log: {log}")
        text = run(sys.executable, "scripts/verify_windows_game.py", exe, cwd=source, log=log)
        print(text)
        lines = text.splitlines()
        if (errors(text) or any(line.startswith("PACK FAIL ") for line in lines)
                or "PACK PASS fresh" not in lines or "PACK PASS resume" not in lines
                or lines[-1] != "PASS Windows game, fresh and resumed"):
            sys.exit(f"STOPPED: packaged playthrough failed or incomplete. See {log}")


def regression_suite(catalog, exhaustive):
    if exhaustive:
        return {"selected": list(catalog)}, {"ordinary": len(set(catalog) - LONG), "long": sorted(LONG)}

    # The runner sees a Git archive. Never let the publishing checkout's diff
    # or the runner's own receipt decide which labels a beta must have passed.
    try:
        from full_plan import build as plan_for
        plan = plan_for(catalog, paths=())
    except (ImportError, ValueError, OSError) as exc:
        sys.exit(f"STOPPED: cannot plan the full regression suite: {exc}")
    if (not isinstance(plan, dict) or not isinstance(plan.get("selected"), list)
            or not all(isinstance(name, str) for name in plan["selected"])):
        sys.exit("STOPPED: invalid full regression plan")
    names = set(plan["selected"])
    deferred, reasons = plan.get("deferred"), plan.get("reasons")
    if (not names or len(names) != len(plan["selected"]) or not isinstance(deferred, dict)
            or not isinstance(reasons, dict) or names != reasons.keys()
            or names & deferred.keys() or (names | deferred.keys()) != set(catalog)
            or any(not isinstance(r, str) or not r.strip() for r in {**reasons, **deferred}.values())):
        sys.exit("STOPPED: full regression plan must account for every case exactly once")
    membership = hashlib.sha256("\n".join(sorted(names)).encode("utf-8")).hexdigest()
    return plan, {"suite": "full", "selected_count": len(names), "deferred_count": len(deferred),
                  "ordinary": len(names - LONG), "long": sorted(names & LONG), "membership_sha256": membership}


def read_receipt(path):
    def unique(pairs):
        data = dict(pairs)
        if len(data) != len(pairs):
            raise ValueError("duplicate field")
        return data

    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
    except (OSError, ValueError):
        sys.exit(f"STOPPED: missing or invalid receipt: {path.name}")


def matches_receipt(actual, expected):
    # JSON booleans and floats aren't integer counts, even when Python considers them equal.
    return actual == expected and all(type(actual[k]) is type(v) for k, v in expected.items())


def regressions(source, work, *, exhaustive=False, jobs=None, cpu_percent=check_budget.DEFAULT_CPU_PERCENT):
    catalog = cases()
    plan, coverage = regression_suite(catalog, exhaustive)
    logs = work / "checks"
    if jobs is None:
        jobs = default_jobs(True)
    # Match the inherited job even when the beta command overrides the CPU cap.
    run(sys.executable, "scripts/check_all.py", "--all" if exhaustive else "--full", "--no-retry", "--logs", logs,
        "--jobs", jobs, "--cpu-percent", cpu_percent, cwd=source, stream=True)
    results = read_receipt(logs / "summary.json")
    expected = set(plan["selected"])
    if (not isinstance(results, list) or not results or len(results) != len(expected)
            or any(not isinstance(row, dict) or not isinstance(row.get("label"), str)
                   or row.get("broken") != [] or "retry" in row for row in results)
            or {row["label"] for row in results} != expected):
        sys.exit(f"STOPPED: incomplete or failed test run. See {logs}")
    if not exhaustive:
        # Import ran separately. Every successful case must reach every THEN restart.
        starts = {name: 1 + catalog[name][1].count(THEN) for name in expected}
        if any(type(row.get("process_starts")) is not int or row["process_starts"] != starts[row["label"]]
               for row in results):
            sys.exit(f"STOPPED: incorrect case launch counts. See {logs}")
        receipt = read_receipt(logs / "coverage.json")
        elapsed = receipt.get("elapsed_seconds") if isinstance(receipt, dict) else None
        if type(elapsed) not in (int, float) or not 0 <= elapsed < float("inf"):
            sys.exit(f"STOPPED: invalid full suite timing. See {logs}")
        # The runner schedules by duration. The two receipts must agree on that
        # order, but the public membership digest is independent of scheduling.
        archive = dict(selected=[row["label"] for row in results], deferred=plan["deferred"], reasons=plan["reasons"],
                       jobs=jobs, cpu_percent=cpu_percent, process_starts=sum(starts.values()),
                       paths=[], base=None, elapsed_seconds=elapsed, target_seconds=FULL_TARGET_SECONDS,
                       overrun=elapsed >= FULL_TARGET_SECONDS)
        if not matches_receipt(receipt, archive):
            sys.exit(f"STOPPED: incomplete or inconsistent full coverage. See {logs}")
    return coverage


def notices(source):
    return {"ConfettiAfterparty/licenses/" + path.name: path.read_bytes()
            for path in sorted((source / "ui/fonts").glob("*-OFL.txt"))}


def player_zip(pack, source, exe, info):
    with zipfile.ZipFile(pack, "w", zipfile.ZIP_DEFLATED, compresslevel=3) as z:
        z.write(exe, "ConfettiAfterparty/ConfettiAfterparty.exe")
        z.writestr(PRACTICE_FILE, PRACTICE_CMD)
        z.writestr("ConfettiAfterparty/build.json", json.dumps(info, indent=2))
        for name, content in notices(source).items():
            z.writestr(name, content)


def import_archive(commit, work, *, cold=False):
    """Import the committed project into a fresh release workspace."""
    source, editor = work / "source", work / "editor"
    source.mkdir()
    editor.mkdir()
    step("clean checkout in %s" % work)
    # Only committed files. The archive needs no shared Git index, worktree
    # registration or pruning, even if the process is interrupted.
    with tempfile.TemporaryFile(dir=work) as archive:
        subprocess.run(["git", "archive", "--format=zip", "-0", commit], cwd=ROOT, stdout=archive, check=True)
        with zipfile.ZipFile(archive) as z:
            z.extractall(source)
            imports = release_imports.prepare(z, GODOT, step)
    templates = Path(os.environ["APPDATA"]) / "Godot/export_templates/4.6.3.stable"
    dest = editor / "appdata/Godot/export_templates/4.6.3.stable"
    dest.mkdir(parents=True)
    for name in ("windows_release_x86_64.exe", "windows_debug_x86_64.exe", "version.txt"):
        if (templates / name).is_file():
            shutil.copyfile(templates / name, dest / name)
    layout = source / "default_bus_layout.tres"
    original = layout.read_bytes()
    step("import")
    with release_imports.reuse(source, imports, step, cold=cold):
        check_engine(GODOT, ["--path", source, "--editor", "--import", "--quit"], editor, "import", source, 900)
        layout.write_bytes(original)
    return source, editor


def build(commit, version, tests, *, jobs, cpu_percent, exhaustive=False):
    revision = run("git", "rev-parse", "HEAD")
    work = Path(tempfile.mkdtemp(prefix="confetti-release-"))
    out = work / "out"
    out.mkdir()
    try:
        source, editor = import_archive(commit, work)
        coverage = None
        if tests:
            step("all ordinary and long cases, no retries" if exhaustive else "adaptive full suite, no retries")
            coverage = regressions(source, work, jobs=jobs, cpu_percent=cpu_percent, exhaustive=exhaustive)
        step("export")
        exe = out / "ConfettiAfterparty.exe"
        check_engine(GODOT, ["--path", source, "--export-release", "Windows Desktop", exe], editor, "export", source, 900)
        if not exe.is_file() or exe.stat().st_size < 100_000_000:
            sys.exit("STOPPED: the export made no complete game")
        verify_export(source, work, exe, tests, jobs=jobs)
        with exe.open("rb") as f:
            digest = hashlib.file_digest(f, "sha256").hexdigest().upper()
        if revision != run("git", "rev-parse", "HEAD"):
            sys.exit("STOPPED: HEAD changed during the build")
        pack = work / ("ConfettiAfterparty-%s-windows.zip" % version)
        player_zip(pack, source, exe, {"version": version, "commit": commit,
            "revision": revision, "sha256": digest, "tested": tests, "coverage": coverage})
        return work, pack, digest
    finally:
        if (work / "source").is_dir():
            shutil.rmtree(work / "source")


def tested_zip(pack, version, parent, *, exhaustive=False):
    with zipfile.ZipFile(pack) as z:
        binary = "ConfettiAfterparty/ConfettiAfterparty.exe"
        metadata = "ConfettiAfterparty/build.json"
        extras = {PRACTICE_FILE: PRACTICE_CMD, **notices(ROOT)}
        if (sorted(z.namelist()) != sorted([binary, metadata, *extras])
                or any(z.read(name) != data for name, data in extras.items())):
            sys.exit("STOPPED: unexpected zip contents")
        info = read_receipt(zipfile.Path(z, metadata))
        with z.open(binary) as f:
            digest = hashlib.file_digest(f, "sha256").hexdigest().upper()
    _, coverage = regression_suite(cases(), exhaustive)
    commit = info.get("commit") if isinstance(info, dict) else None
    if (not isinstance(commit, str) or info.keys() != {"version", "commit", "revision", "sha256", "tested", "coverage"}
            or info.get("version") != version or info.get("tested") is not True or info.get("sha256") != digest
            or not matches_receipt(info.get("coverage"), coverage)
            or info.get("revision") != run("git", "rev-parse", "HEAD")
            or not re.fullmatch("[a-f0-9]{40}", commit) or not parent
            or run("git", "rev-parse", commit + "^{tree}") != run("git", "rev-parse", "HEAD^{tree}")
            or run("git", "show", "-s", "--format=%P", commit) != run("git", "rev-parse", parent)):
        sys.exit("STOPPED: expected a tested zip for this version, revision and current beta parent")
    return commit, digest


def beta(a):
    if not re.fullmatch(VERSION + r"-beta\.\d+", a.version):
        sys.exit("A beta is named like 0.10.0-beta.1")
    if not a.from_zip:
        check_budget.apply(a.cpu_percent)
    if run("git", "status", "--porcelain"):
        sys.exit("STOPPED: commit your changes first")
    if a.skip_tests is not None and not a.skip_tests.strip():
        sys.exit("STOPPED: --skip-tests requires a reason")
    if (a.from_zip and a.skip_tests) or (a.publish and (not a.from_zip or a.dry_run)):
        sys.exit("STOPPED: --from-zip requires tested builds and --publish cannot be used with --dry-run")
    private_text()
    offline = a.dry_run or (a.from_zip and not a.publish)
    parent = release_parent(offline)
    if not parent and not offline:
        sys.exit("STOPPED: no origin/beta or origin/main parent")
    if a.from_zip:
        pack = a.from_zip.resolve()
        commit, digest = tested_zip(pack, a.version, parent, exhaustive=a.exhaustive)
        if not a.publish:
            step(f"verified local zip, nothing published: {pack}")
            return
    else:
        commit = snapshot(a.version, parent)
        work, pack, digest = build(commit, a.version, not a.skip_tests, jobs=a.jobs, cpu_percent=a.cpu_percent,
                                   exhaustive=a.exhaustive)
    if a.dry_run:
        step("dry run, nothing published: %s" % pack)
        return
    step("publish")
    tag = "v" + a.version
    run("git", "push", "--atomic", PUSH, commit + ":refs/heads/beta", commit + ":refs/tags/" + tag)
    notes = a.notes or "Test version."
    passed = "All automated tests" if a.exhaustive else "The adaptive full suite and packaged game checks"
    notes += "\n\nSHA-256 of the game: `%s`\n\n%s" % (digest, passed + " passed on this exact version."
        if not a.skip_tests else "Automated tests were skipped for this build: " + a.skip_tests)
    run("gh", "release", "create", tag, pack, "-R", REPO, "--verify-tag", "--target", "beta",
        "--prerelease", "--title", "Beta " + a.version, "--notes", notes)
    if not a.from_zip:
        summary = work / "checks/summary.json"
        if summary.exists() and any(row.get("warnings") for row in json.loads(summary.read_text(encoding="utf-8"))):
            step(f"ObjectDB warnings retained for review: {summary}")
        else:
            shutil.rmtree(work)
    step("published https://github.com/%s/releases/tag/%s" % (REPO, tag))


def promote(a):
    """The main version is the very file that was tested as a beta, never a new build."""
    source, version = "v" + a.version, a.version.split("-")[0]
    run("git", "fetch", "origin")
    commit = run("gh", "api", "repos/%s/commits/%s" % (REPO, source), "--jq", ".sha")
    with tempfile.TemporaryDirectory(prefix="confetti-promote-") as folder:
        run("gh", "release", "download", source, "-R", REPO, "-D", folder)
        old = next(Path(folder).glob("*.zip"))
        with zipfile.ZipFile(old) as z:
            info = json.loads(z.read("ConfettiAfterparty/build.json"))
            digest = hashlib.sha256(z.read("ConfettiAfterparty/ConfettiAfterparty.exe")).hexdigest().upper()
        if digest != info["sha256"] or info["commit"] != commit:
            sys.exit("STOPPED: the download is not the build that was tested")
        if not info["tested"] and not a.untested:
            sys.exit("STOPPED: this beta skipped its tests. Add --untested \"reason\" to publish it anyway")
        pack = old.rename(old.with_name("ConfettiAfterparty-%s-windows.zip" % version))
        # A plain push: GitHub refuses it if main holds something this beta does not.
        run("git", "push", "--atomic", PUSH, commit + ":refs/heads/main", commit + ":refs/tags/v" + version)
        notes = (a.notes or "Main version.") + "\n\nSame file as %s. SHA-256 of the game: `%s`" % (source, digest)
        run("gh", "release", "create", "v" + version, pack, "-R", REPO, "--verify-tag", "--latest", "--title", "%s %s" % (NAME, version), "--notes", notes)
    step("published https://github.com/%s/releases/tag/v%s" % (REPO, version))


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    s = p.add_subparsers(dest="what", required=True)
    b = s.add_parser("beta"); b.add_argument("version"); b.add_argument("--notes")
    check_budget.add_arguments(b)
    b.set_defaults(jobs=default_jobs(True))
    b.add_argument("--exhaustive", action="store_true", help="run or require all ordinary and long cases")
    b.add_argument("--dry-run", action="store_true"); b.add_argument("--skip-tests", metavar="REASON")
    b.add_argument("--from-zip", type=Path, help="verify a tested local zip for the current commit")
    b.add_argument("--publish", action="store_true", help="publish the verified --from-zip artifact")
    m = s.add_parser("promote"); m.add_argument("version"); m.add_argument("--notes"); m.add_argument("--untested", metavar="REASON")
    a = p.parse_args(argv)
    {"beta": beta, "promote": promote}[a.what](a)


if __name__ == "__main__":
    main()
