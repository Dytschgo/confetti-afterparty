"""Index explicitly listed, closed player-view sessions. Never follow a parent path.

python -B scripts/whole-game/player-diary.py evidence/view-01 evidence/view-02 --out evidence/diary
Repeat with --verify evidence/diary to compare both files, or --check to write nothing.
"""
import argparse
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path
import re
import runpy
import sys
from urllib.parse import quote

# Reuse the input grammar and file validators only. No Win32 runner is loaded.
view = runpy.run_path(str(Path(__file__).with_name("player-view.py")))
require, plain, digest = (view[key] for key in ("require", "plain", "digest"))
NOTES = [
    "Commands appear in journal order. Keys and mouse buttons stay down for the indicated ticks. "
    "Look is a relative pixel delta and click is a single viewport position. Inputs release between commands.",
    "Active time sums fixed 60 Hz command ticks, including menus. Engine wall time sums command receipts. "
    "UTC timestamps and elapsed spans use local file modification times, which can change on copy. "
    "Elapsed spans include idle periods and launches. None measures human effort or real-time frame rate.",
    "Restart links are launcher declarations. No save contents, progress, results or reactions are inferred. "
    "Package hashes are checked against the launcher receipts. Evidence hashes are computed at indexing time, "
    "not signed at capture. PNG checks cover dimensions and file boundaries only."
]


def stamp(path):
    return path.stat().st_mtime_ns


def utc(ns):
    return datetime.fromtimestamp(ns / 1e9, timezone.utc).isoformat(timespec="milliseconds").replace("+00:00","Z")


def seconds(start, stop):
    require(stop >= start, "File times moved backwards. Use the original capture.")
    return round((stop - start) / 1e9, 6)


def location(path):
    path = Path(path).absolute()
    require("evidence" in path.parts and ".." not in path.parts, "Use local evidence directories")
    base = Path(*path.parts[:path.parts.index("evidence")+1])
    require(path != base and path.resolve() == path and not {"shift","candidate","dist"} & set(
        part.lower() for part in path.relative_to(base).parts), "Unexpected evidence location")
    for ancestor in (path, *path.parents):
        if os.path.lexists(ancestor):
            plain(ancestor)
        if ancestor == base:
            break
    return path


def build(folders, out):
    sessions, seen = [], set()
    number, total, wall = 1, 0, 0.0
    previous = start = last = identity = None
    for folder in map(location, folders):
        require(not out.is_relative_to(folder), "Output must be separate from source evidence")
        stamps = {}

        def record(path):
            plain(path)
            stamps[path.relative_to(folder).as_posix()] = digest(path)
            return view["read"](path)

        def frame(name):
            path = folder / name
            view["check_png"](path, ready)
            with path.open("rb") as f:
                f.seek(-12, os.SEEK_END)
                require(f.read() == b"\0\0\0\0IEND\xaeB\x60\x82", f"Incomplete PNG: {name}")
            return dict(file=Path(os.path.relpath(path, out)).as_posix(), sha256=digest(path))

        s, ready, done = [record(folder / name) for name in ("session.json","ready.json","finished.json")]
        token = s["token"]
        require(s["kind"] == view["KIND"] and Path(s["folder"]) == folder and token == done["token"]
                and token and token not in seen, "Mismatched or repeated session")
        seen.add(token)
        require(s["resume"] is ready["resume"] is bool(previous) and
                (Path(s["parent"]) == previous if previous else s["parent"] is None),
                "Supply the complete ordered ancestry, beginning at a fresh launch")
        require(s["audio"] == "Dummy" and s["private_desktop"] is True and s["fixed_hz"] == 60
                and s["dimensions"] == [ready["width"], ready["height"]] and ready["width"] > 0 and ready["height"] > 0
                and done["ok"] is True and done["exit"] == 0 and done["clip_same"] is True
                and done["foreground_samples"] > 0, "Session lacks a clean private exit")
        require(re.fullmatch("[0-9a-fA-F]{7,40}", s["revision"])
                and all(re.fullmatch("[A-Fa-f0-9]{64}", s[key]) for key in ("sha256","probe"))
                and s["sha256"] == done["sha256"] == done["source_sha256"] == done["copy_sha256"],
                "Invalid revision or package hashes")
        package = (s["revision"], s["sha256"], s["probe"])
        require(identity is None or identity == package, "Changed package or observer")
        identity = package
        end = done["last_id"]
        require(number == s["first_id"] == ready["first_id"] and type(end) is int and number-1 <= end <= 999999,
                "Non-contiguous command range")
        commands = folder/"commands"
        plain(commands)
        ids = {f"{i:06d}.json" for i in range(number, end+1)}
        require({p.name for p in commands.iterdir()} == ids and not (folder/"command.json").exists()
                and {p.name for p in folder.glob("*.json") if p.stem.isdigit()} == ids,
                "Missing, extra or unfinished command files")
        opened = stamp(folder/"session.json")
        finished = stamp(folder/"finished.json")
        if start is None:
            start = opened
        rows = []
        session = dict(folder=Path(os.path.relpath(folder,out)).as_posix(), restart=bool(previous),
                       opened_utc=utc(opened), finished_utc=utc(finished), elapsed_s=seconds(opened,finished),
                       gap_s=seconds(last,opened) if previous else 0, dimensions=s["dimensions"],
                       first_id=number, last_id=end, initial=frame("000000.png"), records_sha256=stamps, commands=rows)
        last = stamp(folder/"ready.json")
        seconds(opened,last)
        expected = {"000000.png"}
        while number <= end:
            name = f"{number:06d}.json"
            cmd = record(commands/name)
            require(view["command"](number, cmd["steps"], ready) == cmd, "Unexpected command ID or fields")
            receipt = record(folder/name)
            require(view["receipt"](folder,cmd,ready) == receipt and receipt["physics_hz"] == 60
                    and math.isfinite(receipt["wall_ms"]), "Receipt mismatch")
            sent, received = stamp(commands/name), stamp(folder/name)
            frames = [frame(f) for f in receipt["files"]]
            expected.update(receipt["files"])
            total += receipt["ticks"]
            wall += receipt["wall_ms"]
            rows.append(dict(id=number, submitted_utc=utc(sent), receipt_utc=utc(received),
                             gap_s=seconds(last,sent), elapsed_s=seconds(sent,received),
                             engine_wall_ms=receipt["wall_ms"], ticks=receipt["ticks"],
                             active_end_s=round(total/60,6), steps=cmd["steps"], frames=frames))
            last = received
            number += 1
        require(expected == {p.name for p in folder.glob("*.png")}, "Unexpected screenshot outside receipts")
        seconds(last,finished)
        last = finished
        previous = folder
        sessions.append(session)
    require(sessions, "No sessions")
    return dict(revision=identity[0], sha256=identity[1], observer_sha256=identity[2], sessions=sessions,
                commands=number-1, ticks=total, active_s=round(total/60,6), engine_wall_s=round(wall/1000,6),
                elapsed_s=seconds(start,last), notes=NOTES)


def link(frame):
    return f"[{Path(frame['file']).stem}]({quote(frame['file'])})"


def describe(row):
    parts = ["+".join(row.get("keys", []) + row.get("mouse", []))]
    for kind in ("look","click"):
        if kind in row:
            parts.append(kind+" "+",".join(map(str,row[kind])))
    return f"{row['ticks']}t " + (" ".join(parts).strip() or "wait") + (" *" if row.get("shot") else "")


def markdown(data):
    lines = ["# Private player diary", "", f"Revision `{data['revision']}`  ",
             f"Package SHA-256 `{data['sha256']}`", "",
             f"{data['commands']} commands · {data['ticks']} ticks · {data['active_s']:.3f}s active · "
             f"{data['engine_wall_s']:.3f}s engine wall · {data['elapsed_s']:.3f}s elapsed", "",
             *NOTES, "", "An asterisk marks a requested intermediate screenshot. Each command also has a final frame."]
    for i, session in enumerate(data["sessions"], 1):
        label = "Clean restart" if session["restart"] else "Fresh launch"
        lines.extend(["", f"## {i}. {label} · {link(session['initial'])}", "",
                      f"{session['opened_utc']} to {session['finished_utc']} · {session['elapsed_s']:.3f}s elapsed · "
                      f"{session['gap_s']:.3f}s since prior exit", "",
                      "| ID | Submitted UTC | Input steps | Active end | Engine wall | Screenshots |",
                      "|---|---|---|---|---|---|"])
        for row in session["commands"]:
            inputs = " → ".join(map(describe,row["steps"]))
            photos = " ".join(map(link,row["frames"]))
            lines.append(f"| {row['id']:06d} | {row['submitted_utc']} | {inputs} | {row['active_end_s']:.3f}s "
                         f"| {row['engine_wall_ms']:.1f}ms | {photos} |")
    return "\n".join(lines)+"\n"


def main():
    p = argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("sessions", nargs="+", type=Path)
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--out", type=Path)
    mode.add_argument("--verify", type=Path)
    mode.add_argument("--check", action="store_true")
    a = p.parse_args()
    out = location(a.out or a.verify or a.sessions[0].parent/"diary-check")
    data = build(a.sessions, out)
    if a.out:
        out.mkdir(parents=True)
    if not a.check:
        for name,text in [("diary.json",json.dumps(data,indent=2,ensure_ascii=False)+"\n"),("diary.md",markdown(data))]:
            file = out/name
            if a.verify:
                plain(file)
                require(file.read_bytes() == text.encode(), f"{name} or source evidence differs")
            else:
                file.write_bytes(text.encode())
    print(json.dumps({k:v for k,v in data.items() if k not in {"notes","sessions"}}))


if __name__ == "__main__":
    try:
        main()
    except (KeyError, ValueError, TypeError, OSError) as exc:
        sys.exit(f"Diary rejected: {exc}")
