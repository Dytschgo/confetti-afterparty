"""Build a local-only Windows playtest of the current working files.

    python -B scripts/playtest.py

Uses the installed editor and templates and a private import cache. Checks
the embedded package, New Game and Continue. Manual play uses a separate
Local Playtest save. Never distribute this build. Use release.py for betas.
"""
import argparse
from contextlib import contextmanager
import hashlib
from itertools import count
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import sys
import tempfile
import time
from zipfile import ZipInfo

import check_budget
import check_windows_package
import release_imports
from check_all import GODOT, ROOT, engine, errors
from release import notices, run, step
from verify_windows_game import digest


EXE = "ConfettiAfterparty-LOCAL-ONLY.exe"
MARKER = "LOCAL-PLAYTEST.txt"
MIN_EXE_BYTES = 100_000_000
PROJECT = {"project.godot", "export_presets.cfg", "main.tscn", "drift_pilot.tscn", "default_bus_layout.tres",
           "verify/driver.gd", "verify/driver.gd.uid", *check_windows_package.DIALOGUE}
RESOURCES = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".res", ".glb", ".png", ".jpg",
             ".svg", ".ttf", ".wav", ".mp3", ".ogg", ".import", ".uid"}
SKIP = {"dist", "evidence", "generated", "logs", "private", "references", "saves", "scratch", "screenshots",
        "tests", "tools", "__pycache__"}
IMPORT_SLOT = "playtest-imports-v1.bin"


def plain(info):
    return not (stat.S_ISLNK(info.st_mode) or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)


def inputs(root):
    """Only game resources, including new ones. Never descend into a link or junction."""
    files = {}

    def scan(prefix):
        with os.scandir(root / prefix) as entries:
            for item in entries:
                name, path = item.name.lower(), prefix + item.name
                if not prefix and path not in PROJECT and path not in {"assets", "game", "ui", "verify"}:
                    continue
                if prefix == "verify/" and path not in PROJECT:
                    continue
                if name.startswith(".") or name in SKIP or any(s in name for s in (".save", ".writing", ".log")):
                    continue
                info = item.stat(follow_symlinks=False)
                if not plain(info):
                    raise ValueError(f"Linked project input: {path}")
                if stat.S_ISDIR(info.st_mode):
                    if not os.path.lexists(root / path / ".gdignore"):
                        scan(path + "/")
                elif stat.S_ISREG(info.st_mode) and (
                    path in PROJECT or Path(name).suffix in RESOURCES
                    or (prefix == "ui/fonts/" and name.endswith("-ofl.txt"))
                ):
                    files[path] = (info.st_size, info.st_mtime_ns)

    scan("")
    return {p: stamp for p, stamp in files.items()
            if not p.endswith((".import", ".uid")) or p.rsplit(".", 1)[0] in files}


class ProjectFiles:
    """Give the archive validator the staged project without writing a second copy."""

    def __init__(self, source, files):
        self.source, self.files = source, files

    def infolist(self):
        return (ZipInfo.from_file(self.source / name, name, strict_timestamps=False) for name in self.files)

    def read(self, entry):
        return (self.source / entry.filename).read_bytes()


def import_slot():
    slot = release_imports._slot().with_name(IMPORT_SLOT)
    if os.path.lexists(slot):
        release_imports._plain(slot)
    return slot


@contextmanager
def imports(source, files):
    """Yield True only after restoring every verified import into this snapshot."""
    # Share validation and atomic storage with beta, but never its slot or key.
    if os.path.lexists(source / ".godot"):
        raise ValueError("Expected a clean playtest snapshot without .godot")
    try:
        slot = import_slot()
        key, outputs = release_imports._inputs(ProjectFiles(source, files), Path(GODOT))
        key = hashlib.sha256(IMPORT_SLOT.encode() + key).digest()
    except (OSError, ValueError) as exc:
        step(f"Playtest import cache unavailable: {exc}")
        yield False
        return
    if os.environ.get("CONFETTI_COLD_IMPORT") != "1" and os.path.lexists(slot):
        try:
            release_imports._restore(slot, key, outputs, source)
        except (OSError, ValueError) as exc:
            if os.path.lexists(source / ".godot"):
                raise ValueError("Cannot confirm a clean playtest import") from exc
            step(f"Playtest import cache miss: {exc}")
        else:
            step(f"Playtest import cache hit, verified {len(outputs)} assets")
            yield True
            return
    step("Cold playtest import")
    yield False  # An editor failure must propagate without seeding the cache.
    try:
        if slot != import_slot():
            raise ValueError("local cache directory changed")
        release_imports._save(slot, key, outputs, source)
        step(f"Stored {len(outputs)} verified playtest imports")
    except (OSError, ValueError) as exc:
        step(f"Playtest import cache not saved: {exc}")


def snapshot(root, source, files):
    source.mkdir()
    copied = {}
    for folder in {Path(path).parent for path in files}:
        (source / folder).mkdir(parents=True, exist_ok=True)
    for path in files:
        data = (root / path).read_bytes()
        (source / path).write_bytes(data)
        copied[path] = hashlib.sha256(data).hexdigest()
    # A double-click must also stay away from the player's normal saves.
    project = source / "project.godot"
    text = project.read_text(encoding="utf-8")
    # Accept only the two unqualified settings. A feature override can win
    # over the base value even when the editor shows the expected directory.
    settings = re.findall(r'(?m)^[ \t]*"?(?:application/)?(?:config/)?'
                          r'(?:use_custom_user_dir|custom_user_dir_name)\b', text)
    text, changed = re.subn(r'(?m)^config/custom_user_dir_name=.*$',
                            'config/custom_user_dir_name="Confetti Afterparty/Local Playtest"', text)
    if len(settings) != 2 or changed != 1 or "config/use_custom_user_dir=true" not in text.splitlines():
        raise ValueError("Cannot isolate the playtest save in project.godot")
    text = re.sub(r'(?m)^config/name="(.*)"$', r'config/name="\1 - LOCAL PLAYTEST"', text)
    project.write_text(text, encoding="utf-8")
    return copied


def export(source, editor, exe, files):
    template_dir = "Godot/export_templates/4.6.3.stable"
    templates = Path(os.environ["APPDATA"]) / template_dir
    dest = editor / "appdata" / template_dir
    dest.mkdir(parents=True)
    for name in ("windows_release_x86_64.exe", "windows_debug_x86_64.exe", "version.txt"):
        if name.startswith("windows_release") or (templates / name).is_file():
            shutil.copyfile(templates / name, dest / name)

    def godot(label, *args):
        step(label)
        _, broken = engine(GODOT, ["--path", source, *args], editor, editor / (label + ".txt"), 900, source)
        if broken:
            raise ValueError(f"{label} failed\n" + "\n".join(broken[:12]))

    layout = source / "default_bus_layout.tres"
    original = layout.read_bytes()
    with imports(source, files) as restored:
        if not restored:
            godot("import", "--editor", "--import", "--quit")
            layout.write_bytes(original)
    # --export-release runs the editor's own project scan. A hit supplies
    # only imported assets, so class_name and UID data are rebuilt from scratch.
    godot("export", "--export-release", "Windows Desktop", exe)
    if (list(exe.parent.iterdir()) != [exe] or not plain(exe.lstat())
            or not exe.is_file() or exe.stat().st_size < MIN_EXE_BYTES):
        raise ValueError("No complete Windows game was exported")


def verify(exe):
    with exe.open("rb") as stream:
        checked = check_windows_package.audit(stream)
    step(f"Windows package PASS ({checked} files). Playing New Game and Continue")
    text = run(sys.executable, "-B", "-X", "utf8", ROOT / "scripts/verify_windows_game.py", exe, cwd=exe.parent)
    lines = text.splitlines()
    if (errors(text) or any(line.startswith("PACK FAIL ") for line in lines)
            or "PACK PASS fresh" not in lines or "PACK PASS resume" not in lines
            or "PACK LOCAL PROFILE fresh" not in lines or "PACK LOCAL PROFILE resume" not in lines
            or lines[-1] != "PASS Windows game, fresh and resumed"):
        raise ValueError("Incomplete or failed packaged game check\n" + text[-1500:])
    step(lines[-1])


def marker(exe):
    return f"Local playtest only. Do not distribute.\nSHA-256 {digest(exe)}\n".encode("ascii")


def reusable(folder, licenses):
    # Leave unfamiliar, modified and locked builds alone, including any sidecar PCK or override.
    try:
        if not plain(folder.lstat()) or {p.name for p in folder.iterdir()} != {EXE, MARKER, "licenses"}:
            return False
        if not all(plain((folder / name).lstat()) for name in (EXE, MARKER, "licenses")):
            return False
        existing = list((folder / "licenses").iterdir())
        return ({f.name for f in existing} == licenses.keys()
                and all(plain(f.lstat()) and f.read_bytes() == licenses[f.name] for f in existing)
                and (folder / MARKER).read_bytes() == marker(folder / EXE))
    except OSError:
        return False


def install(source, staged, dist):
    licenses = {Path(name).name: data for name, data in notices(source).items()}
    (staged / "licenses").mkdir()
    for name, data in licenses.items():
        (staged / "licenses" / name).write_bytes(data)
    (staged / MARKER).write_bytes(marker(staged / EXE))
    for slot in count(1):
        folder = dist / f"Local-Playtest-{slot}"
        if not os.path.lexists(folder):
            staged.rename(folder)
        elif reusable(folder, licenses):
            # Claim the slot first. A locked marker must not leave a new EXE
            # paired with an old digest, and Windows locks a running image.
            previous = staged.parent / MARKER
            try:
                (folder / MARKER).rename(previous)
            except (FileNotFoundError, PermissionError):
                continue
            try:
                (staged / EXE).replace(folder / EXE)
            except OSError as exc:
                previous.rename(folder / MARKER)
                if isinstance(exc, PermissionError):
                    continue
                raise
            (staged / MARKER).rename(folder / MARKER)
        else:
            continue
        return folder / EXE


def build(root):
    dist = root / "dist"
    dist.mkdir(exist_ok=True)
    if not plain(dist.lstat()):
        raise ValueError("dist must not be a link or junction")
    with tempfile.TemporaryDirectory(prefix=".playtest-", dir=dist) as folder:
        work = Path(folder)
        source, staged = work / "source", work / "out"
        staged.mkdir()
        files = inputs(root)
        copied = snapshot(root, source, files)
        step(f"Copied {len(files)} project files")
        export(source, work / "editor", staged / EXE, files)
        verify(staged / EXE)
        if files != inputs(root) or any(digest(root / path) != expected for path, expected in copied.items()):
            raise ValueError("Project files changed during the build. Run playtest again.")
        return install(source, staged, dist)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.parse_args(argv)
    if sys.platform != "win32" or not os.environ.get("APPDATA"):
        parser.error("Run on Windows with the editor and export templates installed")
    start = time.monotonic()
    check_budget.apply(check_budget.DEFAULT_CPU_PERCENT)
    step("LOCAL PLAYTEST ONLY. No full suite or publishing")
    try:
        exe = build(ROOT)
    except (OSError, ValueError, struct.error) as exc:
        sys.exit(f"STOPPED: {exc}")
    step(f"LOCAL ONLY ({time.monotonic() - start:.1f}s). Play: {exe}")


if __name__ == "__main__":
    main()
