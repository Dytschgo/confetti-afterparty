r"""Replay closed player-view journals into a fresh isolated candidate for visual comparisons.

Check inputs only
    python -B scripts/whole-game/player-replay.py evidence/play-01 evidence/play-02 --check

Record under a new local directory, optionally ending after a given command
    python -B scripts/whole-game/player-replay.py evidence/play-01 evidence/play-02 \
        --build evidence/verify-... --out evidence/fix-01 --until 49

Use absolute input paths across checkouts. The source profiles are never loaded.
Each cold restart uses only a checkpoint from the new synthetic replay.
"""
import argparse
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import time
from types import SimpleNamespace
from urllib.parse import quote

HERE = Path(__file__).resolve().parent
journal = runpy.run_path(str(HERE / "player-diary.py"))
view = journal["view"]
require = journal["require"]


def plan(folders, out, until):
    data = journal["build"](folders, out)
    require(data["observer_sha256"] == view["digest"](HERE / "player-view.gd.txt"),
            "Observer changed, cannot promise identical input semantics")
    limit = data["commands"] if until is None else until
    require(1 <= limit <= data["commands"], "Last command outside the recorded range")
    tasks = []
    for s in data["sessions"]:
        if s["first_id"] > limit:
            break
        require(s["dimensions"] in ([1920, 1080], [1280, 720]), "Unsupported viewport")
        rows = [row for row in s["commands"] if row["id"] <= limit]
        require(rows, "Empty replay session")
        tasks.append(dict(dimensions=s["dimensions"], initial=s["initial"], commands=rows))
    require(tasks and tasks[-1]["commands"][-1]["id"] == limit, "Incomplete input sequence")
    return dict(revision=data["revision"], sha256=data["sha256"], probe=data["observer_sha256"],
                commands=limit, ticks=sum(row["ticks"] for task in tasks for row in task["commands"]),
                sessions=tasks)


def run_session(folder, previous, task, build, sha, probe):
    runner = [sys.executable, "-B", str(HERE / "player-view.py")]
    size = "x".join(map(str, task["dimensions"]))
    cmd = runner + ["start", str(folder), "--build", str(build), "--size", size]
    if previous:
        cmd.extend(["--resume", str(previous)])
    first = task["commands"][0]["id"]
    require(not os.path.lexists(folder), "Fresh replay folder required")
    with folder.with_suffix(".log").open("xb") as log:
        child = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                                 creationflags=subprocess.CREATE_NO_WINDOW)
        own = False
        try:
            timeout = time.monotonic() + 100
            while not (folder / "ready.json").is_file():
                require(child.poll() is None and time.monotonic() < timeout, "Start failed, inspect replay log")
                time.sleep(0.2)
            session = view["session"](folder)
            require(session["sha256"] == sha and session["probe"] == probe and
                    session["first_id"] == first and session["dimensions"] == task["dimensions"] and
                    session["resume"] is bool(previous), "Unexpected private session identity")
            own = True
            for row in task["commands"]:
                require(child.poll() is None and view["state"](folder)["last_id"] == row["id"] - 1,
                        "Unexpected journal position")
                args = SimpleNamespace(steps=json.dumps(row["steps"], separators=(",", ":")),
                                       ticks=None, mouse=None, keys=None, click=None, look=None)
                rec = view["step"](folder, args)["receipt"]
                require(rec["id"] == row["id"] and rec["ticks"] == row["ticks"], "Command mismatch")
        finally:
            if own and child.poll() is None:
                subprocess.run(runner + ["stop", str(folder)], stdin=subprocess.DEVNULL,
                               stdout=log, stderr=subprocess.STDOUT, timeout=32, check=True,
                               creationflags=subprocess.CREATE_NO_WINDOW)
            # The bridge owns its watchdog. Never terminate other players by name.
            require(child.wait(timeout=45) == 0, "Private session failed, see replay log")


def compare(original, replay):
    require(original["commands"] == replay["commands"] and original["ticks"] == replay["ticks"]
            and original["probe"] == replay["probe"], "Recording mismatch")
    pairs = []

    def pair(key, old, new):
        require(Path(old["file"]).name == Path(new["file"]).name, "Mismatched screenshot")
        pairs.append({"id": key, "source": old, "replay": new, "identical": old["sha256"] == new["sha256"]})

    for n, (before, after) in enumerate(zip(original["sessions"], replay["sessions"], strict=True), 1):
        require(before["dimensions"] == after["dimensions"], "Viewport mismatch")
        pair(f"{n:02d}/000000", before["initial"], after["initial"])
        for a, b in zip(before["commands"], after["commands"], strict=True):
            require(all(a[k] == b[k] for k in ("id", "ticks", "steps")), "Different gesture")
            for frame, repeat in zip(a["frames"], b["frames"], strict=True):
                pair(f"{n:02d}/" + Path(frame["file"]).stem, frame, repeat)
    return pairs


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("sessions", nargs="+", type=Path)
    ap.add_argument("--until", type=int)
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--build", type=Path)
    ap.add_argument("--out", type=Path)
    args = ap.parse_args()
    require(bool(args.build) == bool(args.out), "Use --build and --out together")
    out = view["evidence"](args.out or view["EVIDENCE"] / "replay-input-check")
    trace = plan(args.sessions, out, args.until)
    print(f'{trace["commands"]} verified commands / {trace["ticks"]} ticks / {len(trace["sessions"])} sessions',
          flush=True)
    if args.check:
        require(compare(trace, trace), "No frames")
        return
    require(os.name == "nt" and not os.path.lexists(out), "Use a fresh Windows evidence directory")
    build = args.build.resolve(strict=True)
    proof = view["read"](build / "verification.json")
    sha = view["digest"](build / "candidate" / view["EXE"])
    require(proof["working_tree_dirty"] is False and proof["sha256"] == sha, "Unverified target")
    require(not out.is_relative_to(build) and not {"candidate", "shift", "dist"} &
            {p.lower() for p in out.parts}, "Keep comparisons separate from packages and profiles")
    out.mkdir(parents=True)
    folders = []
    for n, task in enumerate(trace["sessions"], 1):
        folder = out / f"replay-{n:02d}"
        run_session(folder, folders[-1] if folders else None, task, build, sha, trace["probe"])
        folders.append(folder)
        print(f'Closed {folder.name} at command {task["commands"][-1]["id"]}', flush=True)
    replay = plan(folders, out, None)
    require(replay["sha256"] == sha, "Target changed")
    pairs = compare(trace, replay)
    note = ("Repeated viewport inputs on an independent clean profile. Inspect both images. "
            "Equal inputs do not establish equal gameplay state, performance or personal reactions.")
    result = dict(source=trace["sha256"], source_rev=trace["revision"], replay=sha, revision=proof["revision"],
                  probe=trace["probe"], commands=trace["commands"], ticks=trace["ticks"], scope=note, frames=pairs)
    view["publish"](out / "comparison.json", result)
    lines = ["# Repeated input comparison", "", note, "", f'Original `{trace["sha256"]}`', "",
             f'Replay `{sha}`', "", "View | Original | Replay | Identical PNG",
             "--- | --- | --- | ---"]
    for row in pairs:
        a, b = (quote(row[k]["file"]) for k in ("source", "replay"))
        lines.append(f'{row["id"]} | [Original]({a}) | [Replay]({b}) | {row["identical"]}')
    (out / "comparison.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f'Paired {len(pairs)} frames; see {out / "comparison.md"}')


if __name__ == "__main__":
    try:
        main()
    except (KeyError, ValueError, TypeError, OSError, subprocess.SubprocessError) as exc:
        sys.exit(f"Replay rejected: {exc}")
