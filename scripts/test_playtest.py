"""Offline Windows playtest checks. No Godot, player profile, Git or network."""
import contextlib
import hashlib
import io
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import playtest as pt


PASS = ("PACK LOCAL PROFILE fresh\nPACK PASS fresh\nPACK LOCAL PROFILE resume\n"
        "PACK PASS resume\nPASS Windows game, fresh and resumed")
KEY = "art.png-" + hashlib.md5(b"res://assets/art.png").hexdigest()
CACHE = ".godot/imported/" + KEY


class Playtest(unittest.TestCase):
    def setUp(self):
        temp = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        self.root = temp / "dirty checkout"
        self.dist = self.root / "dist"
        self.write("project.godot", '[application]\nconfig/name="Game"\n'
                   'config/use_custom_user_dir=true\nconfig/custom_user_dir_name="Player"')
        self.write("default_bus_layout.tres", "pending change")
        self.write("game/new.gd", "first edit")
        self.write("ui/fonts/Cinzel-OFL.txt", "notice")
        self.write("ui/fonts/Shrikhand-OFL.txt", "second notice")
        self.write("assets/art.png")
        self.sidecar = self.write("assets/art.png.import",
                                  f'[remap]\nimporter="texture"\npath="res://{CACHE}.ctex"\n'
                                  f'[deps]\nsource_file="res://assets/art.png"\ndest_files=["res://{CACHE}.ctex"]\n'
                                  '[params]\ncompress/mode=2\n')
        self.import_art(self.root, b"unproven")
        self.restored = []
        self.console = temp / "editor_console.exe"
        self.console.write_bytes(b"console")
        self.binary = temp / "editor.exe"
        self.binary.write_bytes(b"editor")
        self.release = temp / "ConfettiBuildTools/release-imports-v1.bin"
        self.release.parent.mkdir()
        self.release.write_bytes(b"leave beta alone")
        self.slot = self.release.with_name("playtest-imports-v1.bin")
        templates = temp / "appdata/Godot/export_templates/4.6.3.stable"
        templates.mkdir(parents=True)
        (templates / "windows_release_x86_64.exe").write_bytes(b"template")
        self.enterContext(patch.dict(os.environ, APPDATA=str(temp / "appdata"), LOCALAPPDATA=str(temp),
                                     CONFETTI_COLD_IMPORT="0"))
        self.enterContext(patch.object(pt, "GODOT", str(self.console)))
        self.enterContext(patch.object(pt, "ROOT", self.root))
        self.enterContext(patch.object(pt, "MIN_EXE_BYTES", 1))
        self.step = self.enterContext(patch.object(pt, "step"))
        self.budget = self.enterContext(patch.object(pt.check_budget, "apply"))
        self.engine = self.enterContext(patch.object(pt, "engine", side_effect=self.fake_engine))
        self.audit = self.enterContext(patch.object(pt.check_windows_package, "audit", return_value=1000))
        self.runner = self.enterContext(patch.object(pt, "run", return_value=PASS))

    def write(self, name, content="fixture"):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
        return path

    def import_art(self, source, data):
        (source / ".godot/imported").mkdir(parents=True, exist_ok=True)
        (source / (CACHE + ".ctex")).write_bytes(data)
        asset = (source / "assets/art.png").read_bytes()
        fingerprint = f'source_md5="{hashlib.md5(asset).hexdigest()}"\ndest_md5="{hashlib.md5(data).hexdigest()}"\n\n'
        (source / (CACHE + ".md5")).write_bytes(fingerprint.encode())

    def fake_engine(self, program, args, editor, log, timeout, source):
        self.assertEqual(args[:2], ["--path", source])
        self.assertEqual(source.parent, editor.parent)
        self.assertEqual(editor, log.parent)
        self.assertNotEqual(source, self.root)
        project = (source / "project.godot").read_text()
        self.assertIn('config/name="Game - LOCAL PLAYTEST"', project)
        self.assertIn('config/custom_user_dir_name="Confetti Afterparty/Local Playtest"', project)
        self.assertEqual((editor / "appdata/Godot/export_templates/4.6.3.stable/windows_release_x86_64.exe")
                         .read_bytes(), b"template")
        self.assertFalse((source / "default_bus_layout.tres").samefile(self.root / "default_bus_layout.tres"))
        layout = source / "default_bus_layout.tres"
        cached = source / (CACHE + ".ctex")
        if args[2] == "--editor":
            self.assertEqual(args[2:], ["--editor", "--import", "--quit"])
            self.assertFalse((source / ".godot").exists())
            self.restored.append(None)
            layout.write_text("editor rewrite")
            self.import_art(source, b"imported")
        else:
            self.assertEqual(args[2:4], ["--export-release", "Windows Desktop"])
            if not (editor / "import.txt").exists():
                self.assertEqual({p.name for p in (source / ".godot").iterdir()}, {"imported"})
                self.restored.append(cached.read_bytes())
            self.assertEqual(cached.read_bytes(), b"imported")
            self.assertEqual(layout.read_bytes(), (self.root / "default_bus_layout.tres").read_bytes())
            self.assertFalse(args[-1].exists())
            args[-1].write_bytes((source / "game/new.gd").read_bytes())
        log.touch(exist_ok=False)
        return "ok", []

    def test_offline_cli_checks_the_fresh_exe_and_keeps_only_playtest_files(self):
        with patch.object(sys, "platform", "win32"):
            pt.main([])
        self.budget.assert_called_once_with(15)
        self.assertEqual(self.engine.call_count, 2)
        exe = self.engine.call_args.args[1][-1]
        self.assertEqual(self.audit.call_args.args[0].name, str(exe))
        self.runner.assert_called_once_with(sys.executable, "-B", "-X", "utf8",
                                            self.root / "scripts/verify_windows_game.py", exe, cwd=exe.parent)
        self.assertFalse(exe.parent.exists())
        (output,) = self.dist.iterdir()
        self.assertIn(str(output / pt.EXE), self.step.call_args.args[0])
        self.step.assert_any_call("PASS Windows game, fresh and resumed")
        self.assertEqual({p.name for p in output.iterdir()}, {pt.EXE, pt.MARKER, "licenses"})
        self.assertEqual((output / pt.EXE).read_text(), "first edit")
        self.assertEqual((output / "licenses/Cinzel-OFL.txt").read_text(), "notice")
        self.assertEqual((output / "licenses/Shrikhand-OFL.txt").read_text(), "second notice")
        self.assertIn("Player", (self.root / "project.godot").read_text())
        self.assertEqual((self.root / "default_bus_layout.tres").read_text(), "pending change")
        self.assertEqual((self.root / (CACHE + ".ctex")).read_bytes(), b"unproven")
        self.assertEqual(self.restored, [None])
        self.assertEqual(self.release.read_bytes(), b"leave beta alone")

    def test_no_release_options_or_cpu_bypass(self):
        for args in (["--publish"], ["beta"], ["--skip-tests", "x"], ["--cpu-percent", "99"], ["--from-zip", "x"],
                     ["--jobs", "1"], ["--dry-run"], ["--exhaustive"], ["promote"]):
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                pt.main(args)
        self.budget.assert_not_called()
        self.engine.assert_not_called()

    def test_snapshot_excludes_private_or_stale_inputs_and_does_not_follow_orphan_imports(self):
        excluded = [".git/config", ".godot/editor/cache.cfg", ".godot/uid_cache.bin", ".godot/imported/old.ctex",
                    ".godot/exported/old.scn", "override.cfg", "dist/last.exe", "docs/demo.png", "evidence/screen.png",
                    "game/.env", "game/saves/shot.png", "game/old.gd.uid", "game/shift-1.save", "game/.hidden/pic.png",
                    "game/.journey-publish/token/old.gd", "game/logs/log.png", "game/private.json", "game/debug.log",
                    "ui/tests/skip.gd", "assets/secret/.gdignore", "assets/secret/image.png", "assets/references/x.png",
                    "assets/audio/foley/generated/take.wav", "verify/focused/skip.gd", "scripts/other.gd"]
        included = ["verify/driver.gd", "game/new.gd.uid", "game/new_room/room.tscn", "game/new_room/model.glb",
                    "assets/audio/voice_scripts_neon.json", "ui/new.gd", "game/new.gd", "assets/art.png.import"]
        for path in included + excluded:
            if path not in ("game/new.gd", "assets/art.png.import"):
                self.write(path)
        snapshot = self.root.parent / "snapshot"
        pt.snapshot(self.root, snapshot, pt.inputs(self.root))
        self.assertFalse((snapshot / ".godot").exists())
        for path in included:
            self.assertFalse((snapshot / path).samefile(self.root / path))
        for path in excluded:
            self.assertFalse((snapshot / path).exists(), path)
        (self.root / "assets/art.png").unlink()
        next_copy = self.root.parent / "deleted"
        pt.snapshot(self.root, next_copy, pt.inputs(self.root))
        self.assertFalse((next_copy / "assets/art.png.import").exists())

    def test_profile_overrides_stop_before_import(self):
        project = self.root / "project.godot"
        original = project.read_text()
        for override in ('config/custom_user_dir_name.windows="Player"', 'config/use_custom_user_dir.windows=false',
                         '  "config/custom_user_dir_name.release.x86_64" = "Player"', 'config/use_custom_user_dir=false'):
            project.write_text(original + "\n" + override)
            with self.subTest(override=override), self.assertRaisesRegex(ValueError, "isolate"):
                pt.build(self.root)
        self.engine.assert_not_called()

    def test_only_proven_playtest_imports_survive_gameplay_edits(self):
        self.write(".git")
        os.utime(self.root / (CACHE + ".md5"), (10, 10))
        with patch("subprocess.check_output", side_effect=[b"assets/art.png\0assets/art.png.import\0", b""]):
            pt.build(self.root)
        self.assertEqual(self.restored, [None])
        saved = self.slot.read_bytes()
        self.write(".godot/global_script_class_cache.cfg", "stale classes")
        self.write(".godot/uid_cache.bin", "stale UIDs")
        self.write("game/new.gd", "class_name Edited\nextends Node")
        for _ in range(2):
            self.assertEqual(pt.build(self.root).read_text(), "class_name Edited\nextends Node")
        self.assertEqual(self.restored, [None, b"imported", b"imported"])
        self.assertEqual([call.args[1][2] for call in self.engine.call_args_list],
                         ["--editor", "--export-release", "--export-release", "--export-release"])
        self.assertEqual(self.audit.call_count, 3)
        self.assertEqual(self.runner.call_count, 3)
        self.assertEqual(self.slot.read_bytes(), saved)
        self.assertEqual(self.release.read_bytes(), b"leave beta alone")

    def test_warm_export_errors_stop_without_retry_or_replacing_a_good_build(self):
        old = pt.build(self.root)
        saved = self.slot.read_bytes()
        self.write("game/untracked.gd", "class_name Broken\nextends")

        def failed(program, args, editor, log, timeout, source):
            self.assertEqual((source / "game/untracked.gd").read_text(), "class_name Broken\nextends")
            self.fake_engine(program, args, editor, log, timeout, source)
            # Even an apparently complete EXE must be rejected.
            return "", ["SCRIPT ERROR: Parse Error"]

        self.engine.reset_mock()
        self.engine.side_effect = failed
        with self.assertRaisesRegex(ValueError, "export failed\nSCRIPT ERROR"):
            pt.build(self.root)
        self.assertEqual(self.engine.call_count, 1)
        self.assertEqual(self.restored, [None, b"imported"])
        self.audit.assert_called_once()
        self.runner.assert_called_once()
        self.assertEqual(self.slot.read_bytes(), saved)
        self.assertEqual(old.read_text(), "first edit")

    def test_import_key_uses_actual_sidecar_asset_project_and_both_engine_binaries(self):
        pt.build(self.root)
        project = self.root / "project.godot"
        for path, data in ((self.sidecar, self.sidecar.read_bytes().replace(b"mode=2", b"mode=1")),
                           (self.root / "assets/art.png", b"changed"), (project, project.read_bytes() + b"\n[rendering]"),
                           (self.root / "default_bus_layout.tres", b"changed layout\r\n"),
                           (self.console, b"updated"), (self.binary, b"update")):
            with self.subTest(path=path):
                stamp = path.stat()
                path.write_bytes(data)
                os.utime(path, ns=(stamp.st_atime_ns, stamp.st_mtime_ns))
                pt.build(self.root)
                self.assertIsNone(self.restored[-1])
                pt.build(self.root)
                self.assertEqual(self.restored[-1], b"imported")
        self.assertEqual(self.release.read_bytes(), b"leave beta alone")

    def test_unverified_imports_fall_back_to_cold_and_failed_imports_do_not_seed(self):
        def failed(*args):
            self.fake_engine(*args)
            return "", ["import error"]

        self.engine.side_effect = failed
        with self.assertRaisesRegex(ValueError, "import error"):
            pt.build(self.root)
        self.assertFalse(self.slot.exists())
        self.engine.side_effect = self.fake_engine
        pt.build(self.root)
        self.slot.write_bytes(self.slot.read_bytes().replace(b"imported", b"corrupted"))
        pt.build(self.root)
        with patch.dict(os.environ, CONFETTI_COLD_IMPORT="1"):
            pt.build(self.root)
        self.sidecar.unlink()
        pt.build(self.root)
        self.assertEqual(self.restored, [None] * 5)
        self.assertEqual(self.release.read_bytes(), b"leave beta alone")

    def test_partial_restore_never_reaches_the_editor(self):
        old = pt.build(self.root)
        self.write("game/new.gd", "new edit")
        self.engine.reset_mock()

        def interrupted(slot, key, outputs, source):
            (source / ".godot").mkdir()
            raise OSError("incomplete restore")

        with (patch.object(pt.release_imports, "_restore", side_effect=interrupted),
              self.assertRaisesRegex(ValueError, "Cannot confirm a clean playtest import")):
            pt.build(self.root)
        self.engine.assert_not_called()
        self.assertEqual(old.read_text(), "first edit")

    def test_post_import_scripts_bind_gameplay_helpers_to_the_cache(self):
        self.sidecar.write_text(self.sidecar.read_text() + 'import_script/path="res://game/rig_import.gd"\n')
        pt.build(self.root)
        self.write("game/new.gd", "changed helper")
        pt.build(self.root)
        self.assertEqual(self.restored, [None, None])

    def test_equal_size_edit_with_preserved_timestamp_cannot_install(self):
        old = pt.build(self.root)
        script = self.write("game/new.gd", "next edit")
        stamp = script.stat()

        def change(*args, **kwargs):
            script.write_text("last edit")
            os.utime(script, ns=(stamp.st_atime_ns, stamp.st_mtime_ns))
            return PASS

        self.runner.side_effect = change
        with self.assertRaisesRegex(ValueError, "changed during"):
            pt.build(self.root)
        self.assertEqual(old.read_text(), "first edit")

    def test_reuse_only_our_unchanged_output_and_never_previous_source_or_profile(self):
        regular = self.write("dist/ConfettiAfterparty/ConfettiAfterparty.exe", "release")
        unknown = self.write("dist/Local-Playtest-1/" + pt.EXE, "somebody else's build")
        first = pt.build(self.root)
        self.write("game/new.gd", "second edit")
        self.assertEqual(pt.build(self.root), first)
        self.assertEqual(first.read_text(), "second edit")
        self.assertNotEqual(self.engine.call_args_list[0].args[2], self.engine.call_args_list[2].args[2])
        first.write_bytes(b"manually replaced")
        second = pt.build(self.root)
        self.assertNotEqual(first, second)
        self.assertEqual(first.read_bytes(), b"manually replaced")
        self.assertEqual(regular.read_text(), "release")
        self.assertEqual(unknown.read_text(), "somebody else's build")
        self.write("game/new.gd", "third edit")
        # A real Windows handle denies deletion. Simulate that on other platforms.
        with second.open("rb") if os.name == "nt" else patch.object(os, "replace", side_effect=PermissionError):
            third = pt.build(self.root)
        self.assertNotEqual(third, second)
        self.assertEqual(third.read_text(), "third edit")
        self.assertEqual(second.read_text(), "second edit")

    def test_failures_never_install_a_stale_or_unverified_game(self):
        old = pt.build(self.root)
        self.write("game/new.gd", "new edit")
        for output in ("", "PACK PASS fresh", PASS.replace("PACK PASS fresh", ""), PASS + "\ntruncated",
                       PASS.replace("PACK LOCAL PROFILE fresh", ""), PASS.replace("PACK LOCAL PROFILE resume", ""),
                       "PACK FAIL checkpoint\n" + PASS, "SCRIPT ERROR: broken\n" + PASS):
            self.runner.return_value = output
            with self.subTest(output=output), self.assertRaisesRegex(ValueError, "packaged game"):
                pt.build(self.root)
        self.runner.side_effect = lambda *a, **k: self.write("game/edited_during_export.gd") and PASS
        with self.assertRaisesRegex(ValueError, "changed during"):
            pt.build(self.root)
        self.audit.side_effect = ValueError("bad pack")
        with self.assertRaisesRegex(ValueError, "bad pack"):
            pt.build(self.root)
        self.engine.side_effect = [("", [])]
        with self.assertRaisesRegex(ValueError, "complete Windows game"):
            pt.build(self.root)
        self.engine.side_effect = [("", ["import error"])]
        with patch.dict(os.environ, CONFETTI_COLD_IMPORT="1"), self.assertRaisesRegex(ValueError, "import error"):
            pt.build(self.root)
        self.assertEqual(old.read_text(), "first edit")
        self.assertEqual(list(self.dist.iterdir()), [old.parent])

    @unittest.skipUnless(os.name == "nt", "Windows file sharing")
    def test_locked_notice_cannot_leave_a_partially_replaced_build(self):
        old = pt.build(self.root)
        self.write("game/new.gd", "new edit")
        with (old.parent / pt.MARKER).open("rb"):
            new = pt.build(self.root)
        self.assertNotEqual(new, old)
        self.assertEqual(old.read_text(), "first edit")
        self.assertEqual(new.read_text(), "new edit")

    def test_directory_links_cannot_redirect_inputs_cache_or_output(self):
        elsewhere = self.root.parent / "elsewhere"
        elsewhere.mkdir()

        def link(path):
            if os.name == "nt":
                import _winapi
                _winapi.CreateJunction(str(elsewhere), str(path))
            else:
                path.symlink_to(elsewhere, target_is_directory=True)

        link(self.slot)
        pt.build(self.root)
        self.assertEqual(self.restored, [None])
        self.assertTrue(self.slot.samefile(elsewhere))
        link(self.root / "game/linked")
        with self.assertRaisesRegex(ValueError, "Linked"):
            pt.inputs(self.root)
        other = self.root.parent / "other"
        other.mkdir()
        link(other / "dist")
        with self.assertRaisesRegex(ValueError, "dist"):
            pt.build(other)
        link(self.root / "other")
        self.assertFalse(pt.reusable(self.root / "other", {}))
        self.assertEqual(list(elsewhere.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
