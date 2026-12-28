"""Offline import cache checks. No installed editor, release files or network required."""
from contextlib import contextmanager, redirect_stdout
import hashlib
import io
import json
import os
from pathlib import Path
import stat
import struct
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import zipfile

import release
import release_imports as cache


def scene(payload=b"mesh", **fields):
    document = {"asset": {"version": "2.0"}, "buffers": [{"byteLength": len(payload)}], **fields}
    metadata = json.dumps(document).encode()
    metadata += b" " * (-len(metadata) % 4)
    chunks = struct.pack("<I4s", len(metadata), b"JSON") + metadata
    if payload:
        chunks += struct.pack("<I4s", len(payload), b"BIN\0") + payload
    return struct.pack("<4sII", b"glTF", 2, 12 + len(chunks)) + chunks


def asset(name, data=b"asset"):
    uri = "res://" + name
    stem = Path(name).name + "-" + hashlib.md5(uri.encode()).hexdigest()
    if name.endswith(".png"):
        importer, remap, suffix = "texture", "path.bptc", ".bptc.ctex"
    else:
        importer, remap, suffix = "scene", "path", ".scn"
    target = "res://.godot/imported/" + stem + suffix
    text = (f'[remap]\nimporter="{importer}"\n{remap}="{target}"\n\n[deps]\n'
            f'source_file="{uri}"\ndest_files=["{target}"]\n\n[params]\ncompress/mode=2\n')
    return {name: data, name + ".import": text.encode()}


def archive(files):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return buffer.getvalue()


class ReleaseImports(unittest.TestCase):
    image = "assets/Royal chip.png"
    model = "game/boss.glb"

    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="release imports "))).resolve()
        self.enterContext(patch.dict(os.environ, LOCALAPPDATA=str(self.root), APPDATA=str(self.root),
                                     CONFETTI_COLD_IMPORT="0"))
        self.engine = self.root / "editor_console.exe"
        self.engine.write_bytes(b"console")
        self.binary = self.root / "editor.exe"
        self.binary.write_bytes(b"engine")
        self.slot = cache._slot()
        self.log = []
        self.files = {"project.godot": b"config_version=5", "game/play.gd": b"pass", "ui/menu.gd": b"pass",
                      "default_bus_layout.tres": b"original", **asset(self.image), **asset(self.model, scene())}

    @contextmanager
    def project(self, files=None):
        self.log.clear()
        with tempfile.TemporaryDirectory(dir=self.root) as work:
            source = Path(work) / "source"
            with zipfile.ZipFile(io.BytesIO(archive(files or self.files))) as z:
                z.extractall(source)
                imports = cache.prepare(z, self.engine, self.log.append)
            with cache.reuse(source, imports, self.log.append):
                yield source

    def imported(self, source, marker=b"imported"):
        folder = source / ".godot/imported"
        folder.mkdir(parents=True)
        for name in (self.image, self.model):
            payload = (source / (name + ".import")).read_text().split('dest_files=["res://.godot/imported/')[1].split('"')[0]
            fingerprint = payload.split(".bptc")[0] if ".bptc" in payload else payload.removesuffix(".scn")
            data = marker + name.encode()
            (folder / payload).write_bytes(data)
            src = hashlib.md5((source / name).read_bytes()).hexdigest()
            dest = hashlib.md5(data).hexdigest()
            (folder / (fingerprint + ".md5")).write_bytes(f'source_md5="{src}"\ndest_md5="{dest}"\n\n'.encode())
        (folder.parent / "editor").mkdir()
        (folder.parent / "editor/private.save").write_bytes(b"private")
        (folder.parent / "global_script_class_cache.cfg").write_bytes(b"class cache")
        return folder

    def seed(self):
        with self.project() as source:
            self.assertFalse((source / ".godot").exists())
            folder = self.imported(source)
            files = {f.name: f.read_bytes() for f in folder.iterdir()}
        self.assertTrue(self.slot.is_file(), self.log)
        return files

    def test_hit_after_gameplay_change_restores_only_exact_payloads_and_fingerprints(self):
        expected = self.seed()
        before = self.slot.read_bytes()
        with self.project({**self.files, "game/play.gd": b"new game", "ui/menu.gd": b"new menu"}) as source:
            self.assertIn("cache hit", self.log[-1])
            self.assertEqual([f.name for f in (source / ".godot").iterdir()], ["imported"])
            folder = source / ".godot/imported"
            self.assertEqual({f.name: f.read_bytes() for f in folder.iterdir()}, expected)
            self.assertEqual((source / "game/play.gd").read_bytes(), b"new game")
            next(folder.iterdir()).write_bytes(b"changed by editor")
        self.assertEqual(self.slot.read_bytes(), before)

    def test_non_input_docs_and_build_tools_keep_imports_but_use_current_sources(self):
        names = ("README.md", "docs/releases.md", "scripts/check_all.py", "scripts/test_release_imports.py",
                 "scripts/release.py", "scripts/release_imports.py", "scripts/full_plan.py",
                 "verify/packaged/windows_game.gd.txt")
        self.files.update(dict.fromkeys(names, b"before"))
        expected = self.seed()
        changed = dict.fromkeys(names, b"edited")
        with self.project({**self.files, **changed}) as source:
            self.assertIn("cache hit", self.log[-1])
            self.assertEqual({name: (source / name).read_bytes() for name in names}, changed)
            folder = source / ".godot/imported"
            self.assertEqual({f.name: f.read_bytes() for f in folder.iterdir()}, expected)

    def test_plugins_hooks_and_scene_dependencies_keep_all_inputs_in_the_key(self):
        def key(files):
            with zipfile.ZipFile(io.BytesIO(archive(files))) as z:
                return cache._inputs(z, self.engine)[0]

        sidecar = self.model + ".import"
        contexts = {
            "nested addon": {"scripts/lib/AddOns/reader.py": b"plugin"},
            "plugin config": {"docs/other/Plugin.cfg": b"plugin"},
            "extension": {"lib/native.gdextension": b"extension"},
            "C#": {"game/import.cs": b"reader"},
            "editor plugin": {"project.godot": b"[editor_plugins]"},
            "autoload": {"project.godot": b"[autoload]"},
            "override": {"override.cfg": b"[autoload]"},
            "new tool": {"verify/tool.gd": b"@tool"},
            "changed tool": {next(iter(cache.TOOLS)): b"changed"},
            "import hook": {sidecar: self.files[sidecar] + b'import_script/path="res://game/play.gd"\n'},
            "root script": {sidecar: self.files[sidecar] + b'nodes/root_script="res://game/play.gd"\n'},
            "subresources": {sidecar: self.files[sidecar] + b'_subresources={"nodes": {}}\n'},
            "scene reference": {"main.tscn": b'[ext_resource path="res://docs/releases.md"]'},
            "driver reference": {"main.tscn": b'[ext_resource path="res://verify/packaged/windows_game.gd.txt"]'},
            "sidecar reference": {sidecar: self.files[sidecar] + b'files=["res://scripts/check_all.py"]\n'},
            "external buffer": {self.model: scene(b"", buffers=[{"byteLength": 4, "uri": "../README.md"}])},
            "external image": {self.model: scene(images=[{"uri": "../docs/releases%2Emd"}])},
            "unknown scene": {self.model: b"unknown"},
        }
        names = ("README.md", "docs/releases.md", "scripts/check_all.py", "scripts/test_release.py",
                 "verify/packaged/windows_game.gd.txt")
        for context, extra in contexts.items():
            files = {**self.files, **dict.fromkeys(names, b"before"), **extra}
            original = key(files)
            for name in names:
                with self.subTest(context=context, name=name):
                    self.assertNotEqual(original, key({**files, name: b"edited"}))

    def test_input_changes_miss_even_for_same_size_bytes_and_removed_or_renamed_pairs(self):
        self.seed()
        sidecar = self.image + ".import"
        removed = {k: v for k, v in self.files.items() if k not in (self.image, sidecar)}
        trials = [
            {**self.files, self.image: b"other"}, {**self.files, self.model: scene(b"tree")},
            removed, {**removed, **asset("assets/Renamed.png")}, {**self.files, **asset("assets/extra.png")},
            {**self.files, sidecar: self.files[sidecar].replace(b"mode=2", b"mode=1")},
            {**self.files, "project.godot": b"settings"}, {**self.files, "addons/tool/plugin.cfg": b"plugin"},
            {**self.files, "game/play.gd": b"@tool\nextends EditorScenePostImport"},
            *({**self.files, name: b"changed"} for name in (
                "default_bus_layout.tres", "export_presets.cfg", "main.tscn", "assets/audio/gallery/NOTES.md",
                "game/README.md", "game/test_release.py", "docs/data.json", "docs/rooms/notes.md",
                "scripts/check_times.json", "scripts/melt_models.gd", "scripts/unknown.py", "scripts/blender/model.py",
                "verify/packaged/other.gd.txt", "verify/other/windows_game.gd.txt")),
            *({**self.files, name: b"changed"} for name in cache.TOOLS),
        ]
        for index, files in enumerate(trials):
            with self.subTest(index=index), self.project(files) as source:
                self.assertFalse((source / ".godot").exists(), self.log)
                self.assertIn("inputs changed", self.log[-1])
        for exe in (self.engine, self.binary):
            original = exe.read_bytes()
            exe.write_bytes(b"changed")
            with self.project() as source:
                self.assertFalse((source / ".godot").exists())
            exe.write_bytes(original)

    def test_custom_importers_and_plugins_include_transitive_script_dependencies(self):
        for name in ("addons/tool/plugin.cfg", "extension.gdextension", *cache.TOOLS, "game/editor.gd"):
            with self.subTest(name=name):
                files = {**self.files, name: b"@tool\nconst Helper = preload('res://game/play.gd')"}
                with self.project(files) as source:
                    self.imported(source)
                with self.project({**files, "game/play.gd": b"new helper"}) as source:
                    self.assertFalse((source / ".godot").exists(), self.log)

    def test_new_sidecar_hook_includes_non_tool_helpers(self):
        sidecar = self.model + ".import"
        files = {**self.files, sidecar: self.files[sidecar] + b'import_script/path="res://game/play.gd"\n'}
        with self.project(files) as source:
            self.imported(source)
        with self.project({**files, "ui/menu.gd": b"helper"}) as source:
            self.assertFalse((source / ".godot").exists(), self.log)

    def test_reject_incomplete_sources_and_untrusted_remaps(self):
        self.seed()
        original = self.slot.read_bytes()
        sidecar = self.image + ".import"
        good = self.files[sidecar]
        for invalid in (good.replace(b".godot/imported/", b".godot/imported/../"),
                        good.replace(b"res://assets/", b"res://other/"), good.replace(b".bptc.ctex", b".gd"),
                        good + b'path="res://elsewhere"\n', good + b"valid=false\n", b"\xff"):
            with self.subTest(invalid=invalid), self.project({**self.files, sidecar: invalid}) as source:
                self.assertFalse((source / ".godot").exists())
                self.assertIn("unavailable", self.log[-1])
        for missing in (self.image, sidecar, "project.godot"):
            with self.project({k: v for k, v in self.files.items() if k != missing}) as source:
                self.assertFalse((source / ".godot").exists())
                self.assertIn("unavailable", self.log[-1])
        self.assertEqual(self.slot.read_bytes(), original)

    def test_untrusted_archive_paths_and_preexisting_checkout_state(self):
        link = zipfile.ZipInfo("linked")
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        for name in ("../escape", "/absolute", "C:/outside", "dir/../file", "odd:stream", "file.",
                     "aux.txt", "Game/PLAY.gd", link):
            with (self.subTest(name=name), zipfile.ZipFile(io.BytesIO(archive({**self.files, name: b"bad"}))) as z,
                  self.assertRaisesRegex(ValueError, "unsafe archive")):
                cache._inputs(z, self.engine)
        for name in (".git", ".godot/imported/old.scn"):
            with self.assertRaisesRegex(SystemExit, "clean release archive"), self.project({**self.files, name: b"bad"}):
                self.fail("preexisting editor state was accepted")

    def test_unsafe_local_paths_links_and_missing_real_engine_disable_reuse(self):
        self.seed()
        with patch.dict(os.environ, LOCALAPPDATA=str(self.root / "../untrusted")), self.project() as source:
            self.assertFalse((source / ".godot").exists())
            self.assertIn("unavailable", self.log[-1])
        self.binary.unlink()
        with self.project() as source:
            self.assertFalse((source / ".godot").exists())
        self.binary.write_bytes(b"engine")
        linked = self.root / "other"
        linked.hardlink_to(self.slot)
        with self.project() as source:
            self.assertFalse((source / ".godot").exists())
            self.assertIn("unsafe", self.log[-1])

    def test_reparse_points_are_rejected_even_when_they_report_a_regular_directory(self):
        info = SimpleNamespace(st_mode=stat.S_IFDIR, st_file_attributes=stat.FILE_ATTRIBUTE_REPARSE_POINT)
        with patch.object(Path, "lstat", return_value=info), self.assertRaisesRegex(ValueError, "unsafe"):
            cache._slot()

    def test_corruption_truncation_extra_records_and_failed_restore_never_reach_the_editor(self):
        self.seed()
        good = self.slot.read_bytes()
        for bad in (b"", good[:40], good[:-1], good + b"extra", good[:32] + b"\xff" * 4 + good[36:],
                    good.replace(b"imported", b"modified", 1), good.replace(b"source_md5", b"bad_hashes", 1),
                    good[:-1] + bytes([good[-1] ^ 1])):
            self.slot.write_bytes(bad)
            with self.subTest(size=len(bad)), self.project() as source:
                self.assertFalse((source / ".godot").exists(), self.log)
                self.assertIn("cache miss", self.log[-1])
        self.slot.write_bytes(good)
        with patch.object(Path, "rename", side_effect=OSError("busy")), self.project() as source:
            self.assertFalse((source / ".godot").exists())
            self.assertIn("busy", self.log[-1])
            self.imported(source, b"recovered")
        with self.project() as source:
            self.assertTrue(next((source / ".godot/imported").glob("*.scn")).read_bytes().startswith(b"recovered"))

    def test_only_complete_verified_cold_success_can_seed(self):
        for problem in ("extra", "missing", "link", "fingerprint", "payload", "directory", "oversize"):
            with self.subTest(problem=problem), self.project() as source:
                folder = self.imported(source)
                file = next(folder.glob("*.scn"))
                if problem == "extra":
                    (folder / "extra.gd").write_bytes(b"extra")
                elif problem == "missing":
                    file.unlink()
                elif problem == "link":
                    (source.parent / "other").hardlink_to(file)
                elif problem == "fingerprint":
                    next(folder.glob("*.md5")).write_bytes(b"bad")
                elif problem == "payload":
                    file.write_bytes(b"changed")
                elif problem == "directory":
                    file.unlink()
                    file.mkdir()
                else:
                    with file.open("wb") as f:
                        f.truncate(cache.MAX_FILE + 1)
            self.assertFalse(self.slot.exists(), self.log)
            self.assertIn("not saved", self.log[-1])
        with self.assertRaisesRegex(SystemExit, "import failed"), self.project() as source:
            self.imported(source)
            raise SystemExit("import failed")
        self.assertFalse(self.slot.exists())

    def test_cold_refresh_and_overlapping_or_interrupted_writers_publish_one_complete_slot(self):
        with self.project() as first, self.project() as second:
            self.imported(first, b"first")
            self.imported(second, b"second")
            self.assertFalse(self.slot.exists())
        original = self.slot.read_bytes()
        with patch.dict(os.environ, CONFETTI_COLD_IMPORT="1"):
            with patch.object(Path, "replace", side_effect=PermissionError("busy")), self.project() as source:
                self.assertFalse((source / ".godot").exists())
                self.imported(source, b"interrupted")
            self.assertEqual(self.slot.read_bytes(), original)
            self.assertIn("busy", self.log[-1])
            with self.project() as source:
                self.imported(source, b"new")
        self.assertEqual(list(self.slot.parent.iterdir()), [self.slot])
        with self.project() as source:
            for pattern in ("*.ctex", "*.scn"):
                self.assertTrue(next((source / ".godot/imported").glob(pattern)).read_bytes().startswith(b"new"))

    def test_forced_archive_import_refreshes_without_export_and_never_retries_editor_errors(self):
        self.seed()

        def snapshot(args, *, stdout, **kwargs):
            self.assertEqual(args[-1], "HEAD")
            stdout.write(archive(self.files))

        def editor(exe, args, home, log, timeout, source):
            self.assertEqual(args, ["--path", source, "--editor", "--import", "--quit"])
            if (source / ".godot").exists():
                return "failure", ["editor failure"]
            self.imported(source, b"first run")
            return "OK", []

        with (patch.object(release, "GODOT", str(self.engine)), patch.object(release, "step"),
              patch.object(release.subprocess, "run", side_effect=snapshot),
              patch.object(release, "engine", side_effect=editor) as launch,
              tempfile.TemporaryDirectory(dir=self.root) as cold, tempfile.TemporaryDirectory(dir=self.root) as warm):
            source, _ = release.import_archive("HEAD", Path(cold), cold=True)
            self.assertTrue(next((source / ".godot/imported").glob("*.scn")).read_bytes().startswith(b"first run"))
            saved = self.slot.read_bytes()
            with self.assertRaisesRegex(SystemExit, "editor failure"):
                release.import_archive("HEAD", Path(warm))
            self.assertEqual(launch.call_count, 2)
            self.assertEqual(self.slot.read_bytes(), saved)

    def test_beta_dispatch_runs_real_import_tests_and_packaged_playthrough_on_both_paths(self):
        events = []

        def command(*args, **kwargs):
            if args[:2] in (("git", "status"), ("git", "for-each-ref")):
                return ""
            if args == ("git", "rev-parse", "HEAD"):
                return "a" * 40
            if args[:2] == (sys.executable, "scripts/check_windows_package.py"):
                events.append("inspect")
                return "OK"
            if args[:2] == (sys.executable, "scripts/verify_windows_game.py"):
                events.append("play")
                return "PACK PASS fresh\nPACK PASS resume\nPASS Windows game, fresh and resumed"
            self.fail(args)

        def snapshot(args, *, stdout, **kwargs):
            self.assertEqual(args, ["git", "archive", "--format=zip", "-0", "a" * 40])
            stdout.write(archive(self.files))

        def engine(exe, args, home, log, timeout, source):
            if "--import" in args:
                self.assertEqual(args, ["--path", source, "--editor", "--import", "--quit"])
                warm = (source / ".godot/imported").exists()
                events.append("warm" if warm else "cold")
                if not warm:
                    self.imported(source)
                (source / "default_bus_layout.tres").write_bytes(b"editor rewrite")
            else:
                self.assertIn("--export-release", args)
                events.append("export")
                with args[-1].open("wb") as stream:
                    stream.truncate(100_000_000)
            return "editor", []

        def tests(source, work, **options):
            self.assertEqual((source / "default_bus_layout.tres").read_bytes(), b"original")
            self.assertEqual(options, dict(jobs=2, cpu_percent=12, exhaustive=False))
            events.append("tests")
            return {"suite": "full"}

        def startup(exe, work, *, jobs):
            self.assertEqual(jobs, 2)
            events.append("startup")

        def pack(path, source, exe, info):
            self.assertIs(info["tested"], True)
            self.assertEqual(info["coverage"], {"suite": "full"})
            events.append("pack")

        temp = SimpleNamespace(TemporaryFile=tempfile.TemporaryFile,
                               mkdtemp=lambda **kwargs: tempfile.mkdtemp(dir=self.root, **kwargs))
        with (patch.object(release, "GODOT", str(self.engine)), patch.object(release, "tempfile", temp),
              patch.object(release.check_budget, "apply") as budget, patch.object(release, "private_text"),
              patch.object(release, "run", side_effect=command), patch.object(release.subprocess, "run", side_effect=snapshot),
              patch.object(release, "engine", side_effect=engine), patch.object(release, "regressions", side_effect=tests),
              patch.object(release, "startup", side_effect=startup),
              patch.object(release, "player_zip", side_effect=pack), redirect_stdout(io.StringIO())):
            for expected in ("cold", "warm"):
                events.clear()
                release.main(["beta", "0.0.0-beta.1", "--dry-run", "--jobs", "2", "--cpu-percent", "12"])
                self.assertEqual(events, [expected, "tests", "export", "inspect", "startup", "play", "pack"])
                budget.assert_called_with(12)
                self.files["game/play.gd"] = b"revised gameplay"
                self.files["docs/releases.md"] = b"revised instructions"
                self.files["scripts/check_all.py"] = b"revised tests"
                self.files["verify/packaged/windows_game.gd.txt"] = b"revised packaged check"


if __name__ == "__main__":
    unittest.main()
