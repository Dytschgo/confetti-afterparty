"""Writes ui/room_assets.gd: the files each room needs beyond the Lobby.

    python scripts/room_assets.py

Run it after a room got new models or sounds. A stale list does no harm: a file
that is missing here is simply read when the room is built.
"""
import os, re, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("CONFETTI_GODOT") or os.path.join(
    os.environ["LOCALAPPDATA"], "ConfettiBuildTools", "Godot_v4.6.3-stable_win64_console.exe")


def files(room):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        out = subprocess.run([GODOT, "--headless", "--verbose", "--audio-driver", "Dummy", "--path", str(ROOT), "--script",
            "res://verify/focused/room_assets.gd", "--", f"--save-dir={folder}/save", f"--out={folder}/out", f"--room={room}"],
            capture_output=True, text=True, encoding="utf8", errors="replace", timeout=110).stdout
    assert "ASSETS DONE" in out, f"room {room}:\n{out[-2000:]}"
    read = re.findall(r"^Loading resource: (res://\S+)", out.split("ASSETS FROM HERE")[1].split("ASSETS DONE")[0], re.M)
    models = {}
    for path, name in re.findall(r"^MODEL (\S+) (.+?)\s*$", out, re.M):
        models.setdefault(path, []).append(name)
    return [path for path in dict.fromkeys(read) if not path.startswith(("res://.godot", "res://verify"))], models


with ThreadPoolExecutor(3) as pool:
    rooms = dict(zip(range(2, 13), pool.map(files, range(2, 13))))
with open(ROOT / "ui/room_assets.gd", "w", encoding="utf8", newline="\n") as out:
    out.write("extends RefCounted\n## Files read ahead for each room. Written by scripts/room_assets.py.\nconst LIST := {\n")
    for room, (found, _) in rooms.items():
        out.write(f"\t{room}: [\n" + "".join(f'\t\t"{path}",\n' for path in found) + "\t],\n")
    out.write("}\n## Models poured into the hall's own meshes: file -> mesh names.\nconst MODELS := {\n")
    for room, (_, models) in rooms.items():
        if models:
            names = lambda list: ", ".join(f'"{name}"' for name in list)
            out.write(f"\t{room}: {{\n" + "".join(f'\t\t"{path}": [{names(found)}],\n' for path, found in models.items()) + "\t},\n")
    out.write("}\n")
print({room: (len(found), sum(map(len, models.values()))) for room, (found, models) in rooms.items()})
