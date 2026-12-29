"""Offline checks for the release audit. Run with python scripts/test_windows_package.py."""
import io
import json
from pathlib import Path
import re
import unittest
from unittest.mock import patch

import check_windows_package as package


ROOT = Path(__file__).resolve().parents[1]


def audit(files):
    """Supply the pack index in memory, keeping the real dialogue and import readers."""
    blob = io.BytesIO()
    index = {}
    for name, data in files.items():
        index[name] = (blob.tell(), len(data))
        blob.write(data)
    with patch.object(package, "package_index", return_value=index):
        return package.audit(blob)


def source_imports():
    """Use real import metadata, independently of the release checker's bank lists."""
    for folder in ("assets", "game", "ui/fonts"):
        for sidecar in (ROOT / folder).rglob("*.import"):
            path = sidecar.relative_to(ROOT).as_posix()
            if path.startswith(("assets/references/", "assets/audio/foley/generated/")):
                continue
            if path not in ("assets/art/party-items.png.import", "assets/audio/foley/photo_complete.wav.import"):
                yield sidecar
    for pattern in ("bag_fill.png", "confetti_*.png", "icon_*.png", "item_*.png", "progress_tick.png",
                    "skill_*.png", "slider_thumb.png", "title_party.jpg", "toggle_*.png", "wake_*.png"):
        yield from (ROOT / "ui/art").glob(pattern + ".import")


def registered_scripts():
    """Read the live selectors independently of the standalone package inventory."""
    paths = set()
    for owner in ("game/scale/activities/venue_arcade.gd", "game/scale/arena_show.gd",
                  "game/campaign/skill_registry.gd", "game/factory/boss/boss_ultra_manager.gd",
                  "ui/journey_overlay.gd", "ui/quiet_list.gd", "ui/room_card.gd", "ui/room_assets.gd"):
        for line in (ROOT / owner).read_text(encoding="utf-8").splitlines():
            if "preload(" not in line and not line.lstrip().startswith("#"):
                paths.update(re.findall(r'"res://((?:game|ui)/[^"]+\.gd)"', line))
    # Both the freight activity and the hall itself use relative preloads.
    paths.update(p.relative_to(ROOT).as_posix() for p in (ROOT / "game/scale").rglob("freight.gd"))
    return paths


class WindowsPackage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = {path: b'path="res://project.binary"' for path in package.REQUIRED
                     if not path.endswith((".import", ".gd.remap"))}
        cls.scripts = {p.removesuffix(".remap") for p in package.REQUIRED if p.endswith(".gd.remap")}
        for script in cls.scripts:
            compiled = script.removesuffix(".gd") + ".gdc"
            cls.files[script + ".remap"] = f'[remap]\n\npath="res://{compiled}"\n'.encode()
            cls.files[compiled] = b"GDSC"
        for path in package.DIALOGUE:
            cls.files[path] = (ROOT / path).read_bytes()
        # Stable stand-ins for the 133 generated mesh names in the room preload lists.
        cls.files.update({f"assets/props/melted/{i:032x}.res": b"mesh" for i in range(133)})
        cls.targets = {}
        for sidecar in source_imports():
            name = sidecar.relative_to(ROOT).as_posix()
            cls.files[name] = sidecar.read_bytes()
            # GPU textures use path.bptc instead of the unqualified path key.
            paths = re.findall(rb'(?m)^path(?:\.\w+)?="res://([^"]+)"', cls.files[name])
            cls.targets[name] = [target.decode() for target in paths]
            cls.files.update({target: b"payload" for target in cls.targets[name]})

    def test_live_banks_and_caption_only_boss_dialogue(self):
        self.assertEqual(sum(name.startswith("ui/art/") for name in self.targets), 34)
        self.assertEqual(sum(name.startswith("ui/fonts/") for name in self.targets), 3)
        self.assertEqual(sum(name.startswith("assets/audio/passives/") for name in self.targets), 6)
        self.assertEqual(audit(self.files), len(self.files))

    def test_registered_scripts_are_required(self):
        selected = registered_scripts()
        self.assertEqual(sum(p.endswith(("/arcade.gd", "/orrery_arcade.gd")) for p in selected), 6)
        self.assertEqual(selected - self.scripts, set())
        self.assertFalse({p for p in self.scripts if not (ROOT / p).is_file()})

    def test_missing_script_and_remap(self):
        for script in sorted(self.scripts):
            with self.subTest(script=script):
                files = self.files.copy()
                del files[script + ".remap"], files[script.removesuffix(".gd") + ".gdc"]
                with self.assertRaisesRegex(ValueError, re.escape(f"missing or empty: {script}.remap")):
                    audit(files)

    def test_script_cannot_redirect_to_a_different_arcade(self):
        files = self.files.copy()
        ocean = "game/scale/activities/ocean/arcade.gd.remap"
        files[ocean] = files["game/scale/activities/neon/arcade.gd.remap"]
        del files["game/scale/activities/ocean/arcade.gdc"]
        with self.assertRaisesRegex(ValueError, re.escape(f"wrong compiled script: {ocean}")):
            audit(files)

    def test_script_needs_its_compiled_payload(self):
        files = self.files.copy()
        del files["game/scale/orrery_arcade.gdc"]
        with self.assertRaisesRegex(ValueError, "broken remap: game/scale/orrery_arcade"):
            audit(files)

    def test_missing_asset_even_if_its_import_also_vanished(self):
        for name, targets in self.targets.items():
            with self.subTest(name=name):
                files = self.files.copy()
                del files[name]
                for target in targets:
                    del files[target]
                folder = name.rpartition("/")[0]
                missing = re.escape(f"missing or empty: {name}")
                bank = re.escape(f"incomplete bank: {folder}/*")
                with self.assertRaisesRegex(ValueError, f"{missing}|{bank}"):
                    audit(files)

    def test_named_assets_cannot_be_replaced_by_an_unrelated_import(self):
        for name in ("ui/art/title_party.jpg", "ui/art/wake_prism.png", "ui/art/wake_saw.png",
                     "assets/audio/gallery/place_monocle.mp3", "assets/audio/valley/mill_loop.wav",
                     "assets/audio/passives/time_warp.wav"):
            with self.subTest(name=name):
                files = self.files.copy()
                files[name + ".unused.import"] = files.pop(name + ".import")
                with self.assertRaisesRegex(ValueError, re.escape(f"missing or empty: {name}.import")):
                    audit(files)

    def test_empty_prepared_mesh(self):
        path = next(name for name in self.files if name.startswith("assets/props/melted/"))
        with self.assertRaisesRegex(ValueError, "incomplete bank: assets/props/melted/"):
            audit({**self.files, path: b""})

    def test_voice_source_is_the_packed_table(self):
        path = "assets/audio/voice_scripts_neon.json"
        table = json.loads(self.files[path])
        pool = next(iter(table["cleaner_room_lines"].values()))
        pool[0]["id"] = "new_room_line"
        with self.assertRaisesRegex(ValueError, "night_shift/new_room_line.mp3.import"):
            audit({**self.files, path: json.dumps(table).encode()})
        pool.clear()
        with self.assertRaisesRegex(ValueError, "invalid voice pool"):
            audit({**self.files, path: json.dumps(table).encode()})

    def test_truncated_voice_table(self):
        path = "assets/audio/voice_scripts_muse.json"
        table = json.loads(self.files[path])
        del table["narrator_general"]
        with self.assertRaisesRegex(ValueError, "incomplete voice table"):
            audit({**self.files, path: json.dumps(table).encode()})

    def test_empty_compiled_recording(self):
        path = "assets/audio/narrator/encore_bonus.mp3.import"
        with self.assertRaisesRegex(ValueError, re.escape(f"broken remap: {path}")):
            audit({**self.files, self.targets[path][0]: b""})

    def test_missing_compiled_art_and_font(self):
        for path in ("ui/art/title_party.jpg.import", "ui/art/wake_saw.png.import", "ui/fonts/Cinzel.ttf.import"):
            with self.subTest(path=path):
                files = self.files.copy()
                del files[self.targets[path][0]]
                with self.assertRaisesRegex(ValueError, re.escape(f"broken remap: {path}")):
                    audit(files)

    def test_retired_ui(self):
        for path in ("ui/art/button_primary.png.import", "ui/art/title_backdrop.jpg.import"):
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, re.escape(f"unexpected: {path}")):
                audit({**self.files, path: b'path="res://project.binary"'})

    def test_retired_recordings(self):
        for clip in ("encore/express.ogg", "encore/tidal.ogg", "night_shift/arena_encore.mp3"):
            path = f"assets/audio/{clip}.import"
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, re.escape(f"unexpected: {path}")):
                audit({**self.files, path: b'path="res://project.binary"'})


if __name__ == "__main__":
    unittest.main()
