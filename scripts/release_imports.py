"""One disposable, per-user cache for the Windows release editor's imported assets.

The Git archive supplies every filename. The cache contains no paths, executable
scripts, editor state or test results. Only the editor can populate a cold project.
"""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path, PureWindowsPath
import re
import stat
import tempfile


MAX_CACHE = 1024**3
MAX_FILE = 64 * 1024**2
FORMATS = {
    ".glb": ("scene", "scn"), ".wav": ("wav", "sample"), ".mp3": ("mp3", "mp3str"),
    ".ogg": ("oggvorbisstr", "oggvorbisstr"), ".ttf": ("font_data_dynamic", "fontdata"),
    ".png": ("texture", "ctex"), ".jpg": ("texture", "ctex"), ".svg": ("texture", "ctex"),
}
# The only editor scripts in this project are rig_import and its preload, rig_paint.
# If either changes or a plugin appears, include *all* files until the new
# dependency graph has been reviewed. These hashes ignore checkout line endings.
TOOLS = {
    "game/factory/boss/rig_import.gd": "64992fbeb59fee61498202aec30841e27d15aad3c48737d3a48be75a96de1bbf",
    "game/factory/boss/rig_paint.gd": "f78e6d8ae17aac105372e362d27ba25b249944b3c093496a427c7495cc89ac50",
}
# These commands run outside the editor. Keep asset generators and unknown
# scripts in the key, even if they also live under scripts/.
BUILD_SCRIPTS = {
    "check.py", "check_all.py", "check_budget.py", "check_cases.py", "check_windows_package.py",
    "full_manifest.py", "full_plan.py", "playtest.py", "release.py", "release_imports.py", "verify_windows_game.py",
}


def _non_input(name, path):
    # The packaged check copies this text to a private Smoke.gd after export.
    if name in ("README.md", "verify/packaged/windows_game.gd.txt"):
        return True
    if len(path.parts) != 2:
        return False
    if path.parts[0] == "docs":
        return path.suffix == ".md"
    return path.parts[0] == "scripts" and (
        path.name in BUILD_SCRIPTS or (path.name.startswith("test_") and path.suffix == ".py"))


def _embedded_scene(data):
    # GLB buffers and images can reference external files of any extension.
    # Inspect only the JSON chunk. Unrecognized scenes need the full key.
    if (data[:8] != b"glTF\x02\x00\x00\x00" or data[16:20] != b"JSON"
            or int.from_bytes(data[8:12], "little") != len(data)):
        return False
    end = 20 + int.from_bytes(data[12:16], "little")
    if end > len(data):
        return False

    def reject_uri(obj):
        if "uri" in obj:
            raise ValueError("possible external scene dependency")
        return obj

    try:
        scene = json.loads(data[20:end], object_hook=reject_uri)
        return scene["asset"]["version"] == "2.0"
    except (ValueError, KeyError, TypeError, RecursionError):
        return False


def _plain(path, *, directory=False):
    info = path.lstat()
    if (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
            or not (stat.S_ISDIR(info.st_mode) if directory else stat.S_ISREG(info.st_mode) and info.st_nlink == 1)):
        raise ValueError(f"unsafe file or directory: {path}")
    return info.st_size


def _slot():
    root = Path(os.environ.get("LOCALAPPDATA", ""))
    if (not root.is_absolute() or ".." in root.parts or root.drive.startswith("\\\\")
            or any(part.casefold() in (".git", ".godot") for part in root.parts)):
        raise ValueError("need a local, absolute LOCALAPPDATA directory")
    for parent in (*reversed(root.parents), root):
        _plain(parent, directory=True)
    folder = root / "ConfettiBuildTools"
    folder.mkdir(exist_ok=True)
    _plain(folder, directory=True)
    slot = folder / "release-imports-v1.bin"
    if os.path.lexists(slot):
        _plain(slot)
    return slot


def _outputs(name, text):
    """Accept only the single-output Godot importers and remaps used by this game."""
    asset = PureWindowsPath(name)
    uri = "res://" + name
    # MD5 is Godot's filename and .md5 convention. Cache integrity uses SHA-256.
    stem = asset.name + "-" + hashlib.md5(uri.encode()).hexdigest()
    if asset.suffix.lower() not in FORMATS:
        raise ValueError(f"unsupported asset: {name}")
    importer, extension = FORMATS[asset.suffix.lower()]
    variant = ".bptc" if importer == "texture" and "path.bptc=" in text else ""
    payload = stem + variant + "." + extension
    target = '"res://.godot/imported/' + payload + '"'
    expected = [f'importer="{importer}"', "path" + variant + "=" + target,
                f'source_file="{uri}"', "dest_files=[" + target + "]"]
    field = r"^\s*(?:importer|path(?:\.\w+)?|source_file|dest_files|valid)\s*="
    if [line for line in text.splitlines() if re.match(field, line)] != expected:
        raise ValueError(f"unsupported import settings: {name}")
    return payload, stem + ".md5"


def _files(archive):
    names = set()
    for entry in sorted(archive.infolist(), key=lambda row: row.filename):
        name = entry.filename.removesuffix("/")
        path = PureWindowsPath(name)
        mode = stat.S_IFMT(entry.external_attr >> 16)
        if (not name or path.anchor or path.as_posix() != name or re.search(r'[<>:"|?*\x00-\x1f]', name)
                or any(part.endswith((" ", ".")) or PureWindowsPath(part).is_reserved() for part in path.parts)
                or name.casefold() in names or entry.external_attr & stat.FILE_ATTRIBUTE_REPARSE_POINT
                or mode not in (0, stat.S_IFDIR if entry.is_dir() else stat.S_IFREG)):
            raise ValueError(f"unsafe archive entry: {name}")
        names.add(name.casefold())
        if entry.is_dir():
            continue
        if entry.file_size > MAX_FILE:
            raise ValueError(f"oversized archive input: {name}")
        yield name, path, archive.read(entry)


def _inputs(archive, engine):
    """Hash the actual archive bytes, including Git's export and EOL conversions."""
    digest = hashlib.sha256(b"release-imports-v1")
    if not engine.is_absolute():
        raise ValueError("need an absolute Godot executable")
    binaries = [engine]
    if engine.name.lower().endswith("_console.exe"):
        binaries.append(engine.with_name(engine.name[:-len("_console.exe")] + ".exe"))
    for binary in binaries:
        _plain(binary)
        with binary.open("rb") as stream:
            digest.update(hashlib.file_digest(stream, "sha256").digest())

    assets, pairs, deferred = {}, {}, []
    include_all = project = False
    for name, path, data in _files(archive):
        suffix = path.suffix.lower()
        if suffix in FORMATS:
            assets[name] = hashlib.md5(data).hexdigest()
        if suffix == ".glb" and not _embedded_scene(data):
            include_all = True
        if (suffix in (".import", ".tscn", ".tres", ".godot", ".cfg", ".svg")
                and re.search(rb"\.(?:md|py|gd\.txt)\b", data, re.I)):
            include_all = True
        if suffix == ".import":
            asset = name[:-len(".import")]
            text = data.decode("utf-8")
            pairs[asset] = _outputs(asset, text)
            hooks = ('import_script/path=""', 'import_script/path="res://game/factory/boss/rig_import.gd"',
                     "nodes/root_script=null", "_subresources={}")
            if any(line.lstrip().startswith(("import_script/path", "nodes/root_script", "_subresources"))
                   and line not in hooks for line in text.splitlines()):
                include_all = True
        if name in TOOLS:
            include_all |= hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest() != TOOLS[name]
        elif suffix == ".gd" and (b"@tool" in data or b"extends Editor" in data):
            include_all = True
        if name == "project.godot":
            project = True
            include_all |= b"[editor_plugins]" in data or b"[autoload]" in data
        if ("addons" in name.casefold().split("/") or suffix in (".gdextension", ".cs")
                or path.name.casefold() in ("plugin.cfg", "override.cfg")):
            include_all = True
        record = name.encode() + b"\0" + hashlib.sha256(data).digest()
        if (_non_input(name, path)
                or (suffix == ".gd" and name not in TOOLS and path.parts[0] in ("game", "ui", "verify"))):
            deferred.append(record)
        else:
            digest.update(record)
    if not pairs or pairs.keys() != assets.keys() or not project:
        raise ValueError("incomplete asset, sidecar or project membership")
    if include_all:
        for record in deferred:
            digest.update(record)
    if len({name.casefold() for pair in pairs.values() for name in pair}) != 2 * len(pairs):
        raise ValueError("duplicate imported output")
    return digest.digest(), [(*pair, assets[asset]) for asset, pair in pairs.items()]


def _fingerprint(source_hash, data):
    return f'source_md5="{source_hash}"\ndest_md5="{hashlib.md5(data).hexdigest()}"\n\n'.encode()


def _restore(slot, key, outputs, source):
    # Records follow the archive's deterministic order. No extraction paths or
    # file modes come from the cache, even when the file is corrupt.
    if _plain(slot) > MAX_CACHE:
        raise ValueError("oversized cache")
    with slot.open("rb") as stream, tempfile.TemporaryDirectory(dir=source.parent) as stage:
        if stream.read(32) != key:
            raise ValueError("inputs changed")
        digest = hashlib.sha256(key)
        folder = Path(stage) / ".godot/imported"
        folder.mkdir(parents=True)
        for name, checksum, source_hash in outputs:
            header = stream.read(4)
            size = int.from_bytes(header, "little")
            if not 0 < size <= MAX_FILE:
                raise ValueError("invalid record size")
            data = stream.read(size)
            fingerprint = _fingerprint(source_hash, data)
            if len(data) != size or stream.read(len(fingerprint)) != fingerprint:
                raise ValueError(f"bad cached fingerprint for {name}")
            digest.update(header)
            digest.update(data)
            digest.update(fingerprint)
            (folder / name).write_bytes(data)
            (folder / checksum).write_bytes(fingerprint)
        if stream.read(33) != digest.digest():
            raise ValueError("cache checksum or membership mismatch")
        folder.parent.rename(source / ".godot")


def _save(slot, key, outputs, source):
    folder = source / ".godot/imported"
    _plain(folder.parent, directory=True)
    _plain(folder, directory=True)
    if {f.name for f in folder.iterdir()} != {f for payload, checksum, _ in outputs for f in (payload, checksum)}:
        raise ValueError("unexpected or missing imported files")
    # Keep interrupted writes with the disposable build when on the same volume.
    # Each writer owns a private file. Readers see a complete old or new slot.
    parent = source.parent if source.parent.stat().st_dev == slot.parent.stat().st_dev else slot.parent
    with tempfile.TemporaryDirectory(dir=parent, prefix="confetti-import-") as stage:
        pending = Path(stage) / "imports"
        with pending.open("xb") as stream:
            stream.write(key)
            digest = hashlib.sha256(key)
            for name, checksum, source_hash in outputs:
                path = folder / name
                size = _plain(path)
                if not 0 < size <= MAX_FILE:
                    raise ValueError("invalid or oversized import")
                data = path.read_bytes()
                fingerprint = _fingerprint(source_hash, data)
                if (len(data) != size or _plain(folder / checksum) != len(fingerprint)
                        or (folder / checksum).read_bytes() != fingerprint):
                    raise ValueError(f"bad Godot fingerprint for {name}")
                if stream.tell() + 4 + size + len(fingerprint) + 32 > MAX_CACHE:
                    raise ValueError("oversized cache")
                header = size.to_bytes(4, "little")
                digest.update(header)
                digest.update(data)
                digest.update(fingerprint)
                stream.write(header)
                stream.write(data)
                stream.write(fingerprint)
            stream.write(digest.digest())
        pending.replace(slot)


def prepare(archive, executable, report):
    try:
        return _slot(), *_inputs(archive, Path(executable))
    except (OSError, ValueError) as exc:
        report(f"import cache unavailable: {exc}")
        return None


@contextmanager
def reuse(source, plan, report, *, cold=False):
    if any(os.path.lexists(source / name) for name in (".godot", ".git")):
        raise SystemExit("STOPPED: expected a clean release archive without .godot or .git")
    if plan is None:
        yield
        return
    slot, key, outputs = plan
    hit = False
    if cold or os.environ.get("CONFETTI_COLD_IMPORT") == "1":
        report("import cache bypassed, forcing a cold import")
    elif os.path.lexists(slot):
        try:
            _restore(slot, key, outputs, source)
            hit = True
            report(f"import cache hit, verified {len(outputs)} assets")
        except (OSError, ValueError) as exc:
            if os.path.lexists(source / ".godot"):
                raise SystemExit(f"STOPPED: cannot confirm a clean import after cache failure: {exc}")
            report(f"import cache miss: {exc}")
    else:
        report("import cache empty")
    yield  # The real editor must succeed. Never catch or retry a failed import.
    if not hit:
        try:
            if _slot() != slot:
                raise ValueError("local cache directory changed")
            _save(slot, key, outputs, source)
            report(f"stored {len(outputs)} verified imports")
        except (OSError, ValueError) as exc:
            report(f"import cache not saved: {exc}")
