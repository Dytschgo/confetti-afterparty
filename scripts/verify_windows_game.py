"""Smoke-test a trusted Windows Desktop release with an embedded pack.

    python scripts/verify_windows_game.py path/to/ConfettiAfterparty.exe
    python scripts/verify_windows_game.py path/to/ConfettiAfterparty.exe --rendered-out evidence/new-run

Run on Windows with Python 3.11+. No editor, project import or player save
needed. New game buys Find and Juggernaut Express in Supplies. A second
process with a new APPDATA uses Continue, then scans and sweeps with the
saved skills. Keep stdout for the EXE digest and action log. A failed check
exits nonzero. The temporary game, driver and saves are removed on exit.

Optional rendering uses gpu_run.py on a private desktop with Vulkan and
Dummy audio. Give a new directory for the 1280x720 PNGs and capture log.
"""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile


DRIVER = Path(__file__).resolve().parents[1] / "verify/packaged/windows_game.gd.txt"
SCENE = re.compile(r"Loading resource: res://\.godot/exported/[^/]+/export-[0-9a-f]+-main\.scn")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def launch(game, phase, rendered_out=None):
    home = game.parent
    profile = home / phase
    profile.mkdir()
    log = home / f"{phase}.log"
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile))
    command = [game, "--headless", "--audio-driver", "Dummy"]
    if rendered_out:
        command = [sys.executable, "-X", "utf8", Path(__file__).resolve().with_name("gpu_run.py"),
                   "--package", game, "--",
                   "--windowed", "--resolution", "1280x720", "--rendering-driver", "vulkan", "--max-fps", "60"]
    args = [*command, "--verbose", "--log-file", log, "--", "--collection-06",
            "--save-dir=" + (home / "save").as_posix()]
    if rendered_out:
        args.append("--rendered")
    args.append(phase)
    try:
        # The GPU launcher waits for its slot and owns the game watchdog.
        result = subprocess.run(args, cwd=home, env=env, creationflags=subprocess.CREATE_NO_WINDOW,
                                timeout=None if rendered_out else 90, capture_output=bool(rendered_out))
    finally:
        # Keep the last reached step and any engine errors even on a timeout.
        lines = log.read_text(encoding="utf-8", errors="replace").splitlines() if log.exists() else []
        proof = [line for line in lines if SCENE.search(line)
                 or line.startswith(("PACK ", "ERROR:", "SCRIPT ERROR:", "WARNING:"))
                 or (rendered_out and line.startswith(("Vulkan ", "\twindows_read_data_files_in_registry:")))]
        for line in proof:
            print(line, flush=True)
        if rendered_out:
            (rendered_out / log.name).write_text("\n".join(proof) + "\n", encoding="utf-8")
    if rendered_out and (result.returncode or b"GPU_RUN EXIT=0" not in result.stdout.splitlines()):
        raise RuntimeError(f"Hidden {phase} failed\n" + (result.stdout + result.stderr)[-1500:].decode(errors="replace"))
    if (result.returncode or not any(SCENE.search(line) for line in lines)
            or any("ERROR:" in line for line in lines) or f"PACK PASS {phase}" not in lines):
        raise RuntimeError(f"{phase} failed (exit {result.returncode})\n" + "\n".join(lines[-20:]))


def verify(exe, rendered_out=None):
    # Release templates ignore --script. Only the private, byte-identical
    # copy sees the external autoload. No adjacent PCK or source is copied.
    with exe.open("rb") as stream:
        if stream.read(2) != b"MZ":
            raise ValueError("Expected a Windows executable")
        stream.seek(-4, os.SEEK_END)
        if stream.read() != b"GDPC":
            raise ValueError("No embedded Godot pack footer")
    if rendered_out:
        rendered_out.mkdir(parents=True)
    expected = digest(exe)
    print("EXE SHA-256", expected, flush=True)
    with tempfile.TemporaryDirectory(prefix="confetti-pack-") as folder:
        home = Path(folder).resolve()
        game = home / "Game.exe"
        shutil.copyfile(exe, game)
        if digest(game) != expected:
            raise RuntimeError("Staged EXE differs from input")
        driver = home / "Smoke.gd"
        shutil.copyfile(DRIVER, driver)
        override = f'[autoload]\nPackSmoke="{driver.as_posix()}"\n'
        if rendered_out:
            override += "[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n"
        (home / "override.cfg").write_text(override, encoding="utf-8")
        launch(game, "fresh", rendered_out)
        if not any((home / "save/collection06-v3").glob("journey-*.save")):
            raise RuntimeError("No campaign checkpoint on disk")
        launch(game, "resume", rendered_out)
        if digest(game) != expected or digest(exe) != expected:
            raise RuntimeError("EXE changed during smoke test")
        if rendered_out:
            for scene in ("title", "skills", "lobby", "express"):
                for moment in ("first", "settled"):
                    image = home / f"{scene}-{moment}.png"
                    with image.open("rb") as stream:
                        header = stream.read(24)
                    if (not header.startswith(b"\x89PNG\r\n\x1a\n") or header[16:] != struct.pack(">II", 1280, 720)
                            or image.stat().st_size < 5000):
                        raise RuntimeError(f"Invalid 1280x720 capture: {image.name}")
                    shutil.copyfile(image, rendered_out / image.name)
            (rendered_out / "exe.sha256").write_text(expected + "\n", encoding="ascii")
    print("PASS Windows game, fresh and resumed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("exe", type=Path)
    parser.add_argument("--rendered-out", type=Path, help="Render on a private desktop into a new directory")
    args = parser.parse_args()
    if os.name != "nt" or args.exe.suffix.lower() != ".exe" or not args.exe.is_file():
        parser.error("Run on Windows and supply the exported game EXE")
    try:
        verify(args.exe.resolve(), args.rendered_out)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        raise SystemExit(f"FAIL Windows game: {error}")
