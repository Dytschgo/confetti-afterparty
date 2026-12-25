"""Private Windows player. Run 'start' in one terminal; use another for commands.

  python -B scripts/whole-game/player-view.py start evidence/view-01 --build evidence/verify-...
  python -B scripts/whole-game/player-view.py status evidence/view-01
  python -B scripts/whole-game/player-view.py step evidence/view-01 --click 615 385
  python -B scripts/whole-game/player-view.py step evidence/view-01 --ticks 60 --keys W SHIFT --mouse LMB --look 80 -50
  python -B scripts/whole-game/player-view.py step evidence/view-01 --steps '[{"ticks":2,"keys":["B"],"shot":true},{"ticks":20}]'
  python -B scripts/whole-game/player-view.py stop evidence/view-01

For a cold reopen, start a NEW directory with --resume evidence/view-01 after stop.
Only the game's last saved checkpoint carries over. Frames are game-only pixels.
Commands drive fixed 60 Hz game ticks, not real-time performance. Idle time is paused.
"""
import argparse
import ctypes as c
import ctypes.wintypes as w
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import uuid

HERE = Path(__file__).resolve().parent
EVIDENCE = HERE.parents[1] / "evidence"
EXE = "ConfettiAfterparty.exe"
KIND = "private-player-view-v1"
KEYS = "A B C D E F G I P Q R S V W X SHIFT SPACE TAB ENTER ESCAPE UP DOWN LEFT RIGHT".split()
BUTTONS = ["LMB", "RMB"]


def require(ok, why):
    if not ok:
        raise ValueError(why)


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def publish(path, data):
    # Windows rename fails if the destination exists. Never replace a command.
    tmp = path.with_name("." + uuid.uuid4().hex)
    try:
        tmp.write_text(json.dumps(data, separators=(",", ":"), allow_nan=False), encoding="utf-8")
        tmp.rename(path)
    finally:
        tmp.unlink(missing_ok=True)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest().upper()


def plain(path):
    info = path.lstat()
    require(not (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)
            and (stat.S_ISDIR(info.st_mode) or (stat.S_ISREG(info.st_mode) and info.st_nlink == 1)),
            f"Expected local directory or ordinary unlinked file: {path}")


def evidence(path):
    # Reject links, drive aliases and traversal before inspecting any session files.
    path = Path(path)
    require(".." not in path.parts, "No parent traversal")
    path = path.absolute()
    rel = path.relative_to(EVIDENCE)
    require(rel.parts and all(re.fullmatch(r"[a-zA-Z0-9_-][a-zA-Z0-9_.-]*", part)
                              and not part.endswith(".") for part in rel.parts), "Use a named evidence directory")
    for p in (EVIDENCE, *(EVIDENCE.joinpath(*rel.parts[:i+1]) for i in range(len(rel.parts)))):
        if os.path.lexists(p):
            plain(p)
    require(path.resolve() == path, "Unexpected redirection")
    return path


def _walk_error(error):
    raise error


def saves(root):
    files = {}
    if os.path.lexists(root):
        plain(root)
        require(root.is_dir(), "Invalid shift directory")
        for folder, dirs, names in os.walk(root, onerror=_walk_error):
            for name in dirs + names:
                item = Path(folder) / name
                plain(item)
                if name in names:
                    files[item.relative_to(root).as_posix()] = digest(item)
    return files


def session(folder):
    plain(folder / "session.json")
    s = read(folder / "session.json")
    require(s.get("kind") == KIND and s.get("folder") == folder.as_posix(), "Not a private player-view session")
    return s


def reopen(prior, target, sha):
    s = session(prior)
    plain(prior / "finished.json")
    result = read(prior / "finished.json")
    require(result.get("ok") and s["sha256"] == result["sha256"] == sha and result["token"] == s["token"],
            "Resume needs a clean stop on the same verified candidate")
    files = saves(prior / "shift")
    require(files and files == result["saves"], "No checkpoint or save contents changed")
    shutil.copytree(prior / "shift", target / "shift", symlinks=True)
    require(saves(target / "shift") == files, "Resume copy mismatch")
    return result["last_id"] + 1


def command(number, steps, ready):
    require(type(number) is int and 1 <= number <= 999999 and isinstance(steps, list) and 1 <= len(steps) <= 120,
            "Need 1..120 steps and a valid command number")
    total = 0
    for row in steps:
        require(isinstance(row, dict) and row.keys() <= {"ticks","keys","mouse","look","click","shot"},
                "Unknown step field")
        ticks = row.get("ticks")
        require(type(ticks) is int and 1 <= ticks <= 3600 and type(row.get("shot", False)) is bool,
                "Each step needs 1..3600 integer ticks and optional boolean shot")
        total += ticks
        for field, allowed in (("keys", KEYS), ("mouse", BUTTONS)):
            value = row.get(field, [])
            require(isinstance(value, list) and all(x in allowed for x in value)
                    and len(value) == len(set(value)), f"Expected unique {field} from {allowed}")
        for field in ("look", "click"):
            if field in row:
                pair = row[field]
                require(isinstance(pair, list) and len(pair) == 2 and all(type(x) is int for x in pair),
                        "Use integer pixel pairs")
                x, y = pair
                if field == "click":
                    require(0 <= x < ready["width"] and 0 <= y < ready["height"]
                            and not row.keys() & {"keys","mouse","look"}, "Use a standalone on-screen click")
                else:
                    require(max(abs(x), abs(y)) <= 16384, "Look delta out of range")
    data = {"id": number, "steps": steps}
    require(total <= 7200 and len(json.dumps(data, separators=(",", ":"))) <= 65536, "Batch exceeds limits")
    return data


def check_png(path, ready):
    plain(path)
    with path.open("rb") as src:
        header = src.read(24)
    require(header[:8] == b"\x89PNG\r\n\x1a\n"
            and [int.from_bytes(header[i:i+4], "big") for i in (16, 20)] == [ready["width"], ready["height"]],
            f"Invalid frame {path}")


def receipt(folder, data, ready):
    prefix = f"{data['id']:06d}"
    rec = read(folder / (prefix + ".json"))
    steps = data["steps"]
    files = [f"{prefix}-{i:03d}.png" for i, row in enumerate(steps, 1) if row.get("shot")]
    files.append(prefix + ".png")
    ticks = sum(row["ticks"] for row in steps)
    require(rec["id"] == data["id"] and rec["ticks"] == ticks and rec["steps"] == len(steps)
            and abs(rec["active_sec"]-ticks/60) < .001 and rec["wall_ms"] >= 0
            and sorted(rec["files"]) == sorted(files), f"Unexpected receipt {prefix}")
    for name in files:
        check_png(folder / name, ready)
    return rec


def last_id(folder, s):
    plain(folder / "commands")
    names = sorted((folder / "commands").glob("??????.json"))
    return int(names[-1].stem) if names else s["first_id"] - 1


def state(folder):
    s = session(folder)
    last = last_id(folder, s)
    done = folder / "finished.json"
    ready = folder / "ready.json"
    pending = last >= s["first_id"] and not (folder / f"{last:06d}.json").is_file()
    phase = ("finished" if done.exists() else "stopping" if (folder/"STOP").exists()
             else "starting" if not ready.exists() else "busy" if pending else "ready")
    shot = last - int(pending)
    if shot < s["first_id"]:
        shot = 0
    out = dict(folder=str(folder), state=phase, latest=str(folder / f"{shot:06d}.png") if ready.exists() else None,
               last_id=last, pending=pending, ready=read(ready) if ready.exists() else None)
    if done.exists():
        result = read(done)
        out.update(ok=result["ok"], error=result.get("error"), saved=bool(result.get("saves")))
    return out


def step(folder, args):
    lock = folder / "step.lock"
    with lock.open("x"):
        pass
    try:
        info = state(folder)
        require(info["state"] == "ready", f"Session is {info['state']}")
        number = info["last_id"] + 1
        if args.steps is not None:
            require(all(x is None for x in (args.keys,args.mouse,args.look,args.click,args.ticks)),
                    "Use --steps or individual flags")
            steps = json.loads(sys.stdin.read(65537) if args.steps == "-" else args.steps)
        else:
            single = {k: getattr(args, k) for k in ("keys","mouse","look","click") if getattr(args, k) is not None}
            single["ticks"] = args.ticks if args.ticks is not None else 2
            steps = [single]
        data = command(number, steps, info["ready"])
        require(not (folder/"command.json").exists(), "Previous command still pending")
        publish(folder / "commands" / f"{number:06d}.json", data)
        publish(folder / "command.json", data)
        end = time.monotonic() + 235
        while not (folder / f"{number:06d}.json").exists():
            require(not (folder / "finished.json").exists() and time.monotonic() < end, "Command interrupted, inspect status")
            time.sleep(.1)
        return dict(folder=str(folder), receipt=receipt(folder, data, info["ready"]), latest=str(folder / f"{number:06d}.png"))
    finally:
        lock.unlink(missing_ok=True)


class Entry(c.Structure):
    _fields_ = [("size", w.DWORD), ("usage", w.DWORD), ("pid", w.DWORD), ("heap", c.c_size_t),
                ("module", w.DWORD), ("threads", w.DWORD), ("parent", w.DWORD), ("priority", w.LONG),
                ("flags", w.DWORD), ("name", w.WCHAR * 260)]


def other_player(win, pid):
    # A title lookup misses startup, renamed windows and games on a different desktop.
    snapshot = win.func(win.k, "CreateToolhelp32Snapshot", w.HANDLE, w.DWORD, w.DWORD)
    first = win.func(win.k, "Process32FirstW", w.BOOL, w.HANDLE, c.POINTER(Entry))
    more = win.func(win.k, "Process32NextW", w.BOOL, w.HANDLE, c.POINTER(Entry))
    handle = snapshot(2, 0)
    if handle == w.HANDLE(-1).value:
        raise c.WinError(c.get_last_error())
    try:
        entry = Entry()
        entry.size = c.sizeof(entry)
        if not first(handle, c.byref(entry)):
            raise c.WinError(c.get_last_error())
        while True:
            if entry.pid != pid and entry.name.casefold() == EXE.casefold():
                return True
            if not more(handle, c.byref(entry)):
                if c.get_last_error() != 18:  # ERROR_NO_MORE_FILES
                    raise c.WinError(c.get_last_error())
                return False
    finally:
        win.release(handle)


def watch(win, pi, out, s, initial):
    start = last = time.monotonic()
    ready = stopping = busy = None
    number = s["first_id"]
    samples = 0
    while win.wait(pi.proc, 50) != 0:
        samples += 1
        foreground = w.DWORD()
        win.u.GetWindowThreadProcessId(win.u.GetForegroundWindow(), c.byref(foreground))
        require(foreground.value != pi.pid and win.clip() == initial, "Foreground or pointer isolation lost")
        if samples % 5 == 1:
            require(not win.playtest_open() and not other_player(win, pi.pid), "Playtest opened, private run stopped")
        if samples % 20 == 1:
            require(shutil.disk_usage(out).free > 2*1024**3, "Insufficient space")
            log = out / "godot.log"
            if log.exists():
                with log.open("rb") as f:
                    f.seek(max(0, log.stat().st_size - 65536))
                    require(b"SCRIPT ERROR:" not in f.read(), "Script error, see godot.log")
        now = time.monotonic()
        if ready is None:
            require(now - start < 40, "Waiting for title timed out")
            if (out/"ready.json").exists():
                ready = read(out/"ready.json")
                require(ready["first_id"] == number and ready["resume"] == s["resume"]
                        and [ready["width"],ready["height"]] == s["dimensions"], "Unexpected initial view")
                check_png(out/"000000.png", ready)
                print(json.dumps(state(out)), flush=True)
                last = now
        else:
            journal = out / "commands" / f"{number:06d}.json"
            if journal.exists():
                if busy is None:
                    busy = now
                if (out / journal.name).exists():
                    receipt(out, read(journal), ready)
                    number += 1
                    last, busy = now, None
                else:
                    require(now - busy < 230, "Input command timed out")
            if busy is None and now-last >= 600:
                (out/"STOP").touch()
        if (out/"STOP").exists():
            stopping = stopping or now
            require(now-stopping < 12, "Stop timed out")
    code = w.DWORD()
    if not win.status(pi.proc, c.byref(code)):
        raise c.WinError(c.get_last_error())
    require(samples and ready and not code.value and win.clip() == initial, f"Session failed, exit {code.value}")
    # STOP or Quit may race the final poll. Do not certify missing commands.
    end = last_id(out, s)
    for n in range(number, end+1):
        receipt(out, read(out/"commands"/f"{n:06d}.json"), ready)
    return dict(last_id=end, foreground_samples=samples, clip_same=True, exit=code.value)


def launch(win, home, out, s, size):
    exe = home / EXE
    argv = [str(exe), "--audio-driver", "Dummy", "--fixed-fps", "60", "--resolution", size,
            "--log-file", str(out / "godot.log"), "--", out.as_posix(),
            "--save-dir=" + (out/"shift").as_posix(), "--player-view"]
    command_line = c.create_unicode_buffer(subprocess.list2cmdline(argv))
    si, pi = win.SI(), win.PI()
    si.cb = c.sizeof(si)
    si.desktop = "PlayerView" + uuid.uuid4().hex
    initial = win.clip()
    desktop = win.desk(si.desktop, None, None, 0, 511, None)
    if not desktop:
        raise c.WinError(c.get_last_error())
    try:
        win.require_idle_player()
        if not win.create(str(exe), command_line, None, None, False, 16384, None, str(home),
                          c.byref(si), c.byref(pi)):
            raise c.WinError(c.get_last_error())
        try:
            return watch(win, pi, out, s, initial)
        finally:
            if win.wait(pi.proc, 0) != 0:
                win.stop(pi.proc, 1)
                win.wait(pi.proc, 2000)
            win.release(pi.thread)
            win.release(pi.proc)
    finally:
        win.close(desktop)


def start(args, out):
    require(os.name == "nt", "Requires private Windows desktop")
    win = runpy.run_path(str(HERE/"run-extra.py"))["win"]
    win.require_idle_player()
    build = args.build.resolve(strict=True)
    original = build / "candidate" / EXE
    proof = read(build/"verification.json")
    sha = digest(original)
    require(proof["sha256"].upper() == sha and proof["working_tree_dirty"] is False, "Need a verified clean build")
    source = HERE/"player-view.gd.txt"
    probe = digest(source)
    prior = evidence(args.resume) if args.resume else None
    if prior:
        require(not out.is_relative_to(prior), "Do not nest new sessions inside a prior session")
    for parent in out.parents:
        if parent == EVIDENCE:
            break
        require(not (parent/"session.json").exists() and parent.name.lower() not in {"candidate","shift"},
                "Keep sessions outside existing runs, packages and saves")
    out.mkdir(parents=True)
    (out/"commands").mkdir()
    require(shutil.disk_usage(out).free > 3*1024**3, "Insufficient space")
    first = reopen(prior, out, sha) if prior else 1
    require(first <= 999999, "No remaining command IDs")
    with tempfile.TemporaryDirectory(prefix="PlayerView-", dir=os.environ["TEMP"]) as tmp:
        home = Path(tmp).absolute()
        exe = home / EXE
        actor = home / "player.gd"
        shutil.copyfile(original, exe)
        shutil.copyfile(source, actor)
        require(digest(exe) == sha and digest(actor) == probe, "Temporary copy mismatch")
        (home/"override.cfg").write_text(
            f'[autoload]\nPlayerView="{actor.as_posix()}"\n[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n',
            encoding="utf-8")
        token = uuid.uuid4().hex
        s = dict(kind=KIND, folder=out.as_posix(), token=token, first_id=first, sha256=sha, revision=proof["revision"],
                 resume=bool(prior), parent=str(prior) if prior else None, exe_dir=home.as_posix(), probe=probe,
                 dimensions=[int(x) for x in args.size.split("x")], private_desktop=True, audio="Dummy", fixed_hz=60)
        publish(out/"session.json", s)
        result = dict(ok=False, token=token, sha256=sha)
        try:
            try:
                result.update(launch(win, home, out, s, args.size))
            finally:
                result.update(copy_sha256=digest(exe), source_sha256=digest(original))
                require(result["copy_sha256"] == result["source_sha256"] == sha, "Executable changed")
            result.update(saves=saves(out/"shift"), ok=True)
        except BaseException as e:
            result["error"] = str(e)
            raise
        finally:
            publish(out/"finished.json", result)
    return state(out)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    subs = p.add_subparsers(dest="action", required=True)
    for name in ("start","status","step","stop"):
        sub = subs.add_parser(name)
        sub.add_argument("folder", type=Path)
        if name == "start":
            sub.add_argument("--build", required=True, type=Path)
            sub.add_argument("--resume", type=Path)
            sub.add_argument("--size", choices=("1280x720","1920x1080"), default="1280x720")
        elif name == "step":
            sub.add_argument("--ticks", type=int, help="default 2, fixed 60 Hz")
            sub.add_argument("--keys", nargs="+", type=str.upper, choices=KEYS)
            sub.add_argument("--mouse", nargs="+", type=str.upper, choices=BUTTONS)
            for field in ("look","click"):
                sub.add_argument("--"+field, nargs=2, type=int, metavar=("X","Y"))
            sub.add_argument("--steps", help="JSON array of steps, or - to read stdin")
    args = p.parse_args()
    out = evidence(args.folder)
    if args.action == "start":
        return start(args, out)
    session(out)
    plain(out / "commands")
    if args.action == "step":
        return step(out, args)
    if args.action == "stop" and not (out/"finished.json").exists():
        (out/"STOP").touch()
        until = time.monotonic()+25
        while not (out/"finished.json").exists():
            require(time.monotonic()<until, "Waiting for exit timed out, check status")
            time.sleep(.1)
    return state(out)


if __name__ == "__main__":
    try:
        print(json.dumps(main()), flush=True)
    except (ValueError, KeyError, TypeError, OSError, RuntimeError) as error:
        sys.exit(json.dumps({"error":str(error)}))
