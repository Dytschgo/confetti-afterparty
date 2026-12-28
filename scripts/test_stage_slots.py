"""Offline dispatch tests. The real save checks live in verify/focused/stage_slots.gd."""
import tempfile
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import patch

import check_all as checks


class StagedStarts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cases = checks.cases()

    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="confetti stages ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.engine = self.enterContext(patch.object(checks, "engine"))

    def launch(self, label, folder=None):
        return checks.run(label, *self.cases[label], folder or self.root, 30)

    def test_stage_slots_is_an_ordinary_case_with_its_own_private_baseline(self):
        self.assertNotIn("stage_slots", checks.LONG)
        self.assertEqual(self.cases["stage_slots"], ("focused/stage_slots", [checks.SAVE, "--collection-06"]))
        self.engine.return_value = ("FOCUSED stage-slots PASS: 34 checks, 0 failures", [])
        self.assertFalse(self.launch("stage_slots")["broken"])
        args = self.engine.call_args.args[1]
        self.assertEqual(args[args.index("--") + 1:],
                         ["--save-dir=" + (self.root / "stage_slots/save").as_posix(), "--collection-06"])

    def test_stage_is_shared_only_by_like_setups(self):
        staged = {"quit_hotel_0": 0, "quit_hall_1": 3, "quit_valley_2": 11, "quit_boss_3": 11,
                  "door_save": 11, "room_changes_0_1": 11, "quick_hotel": 11, "damaged_settings_1": 3,
                  "delivery_saves_6": 6, "watch_list_10": 10, "parking_9": 9, "moved_mouse_11_11": 11,
                  "moved_arrows_0_2": 0, "whole_game_10_11": 10}
        fresh = ("whole_game", "whole_game_direct", "whole_game_0_3", "lobby_first_shift",
                 "connected_route_collection", "quit_loading_8_100", "journey")
        self.engine.return_value = ("", ["stop after inspecting the first command"])
        for label in [*staged, *fresh]:
            with self.subTest(label=label):
                self.launch(label)
                args, home = self.engine.call_args.args[1:3]
                self.assertIn("--save-dir=" + (home / "save").as_posix(), args)
                self.assertFalse((home / "save").exists())
                base = [o for o in args if o.startswith("--stage-base=")]
                expected = self.root / f".stage-{staged.get(label)}"
                self.assertEqual(base, ["--stage-base=" + expected.as_posix()] if label in staged else [])
        self.assertEqual(self.engine.call_count, len(staged) + len(fresh))

    def test_card_restart_and_retry_keep_their_own_saves(self):
        label = "card_hall_ocean_close7"
        first = "FOCUSED card-breaks PASS: closed the window on the way hall_ocean"
        second = "FOCUSED card-breaks PASS: 17 checks, 0 failures"
        self.engine.side_effect = [(first, []), (second, ["exit code 1"]), (first, []), (second, [])]
        self.assertEqual(self.launch(label)["broken"], ["exit code 1"])
        self.assertFalse(self.launch(label, self.root / "again")["broken"])
        for index, call in enumerate(self.engine.call_args_list):
            args = call.args[1]
            folder = self.root if index < 2 else self.root / "again"
            self.assertIn("--save-dir=" + (folder / label / "save").as_posix(), args)
            self.assertEqual(any(a.startswith("--stage-base=") for a in args), index == 0)
            self.assertEqual("--do=check" in args, index % 2 == 1)

    def test_two_workers_build_once_and_a_new_invocation_is_cold(self):
        # Rendezvous before locking so both workers see the missing stage.
        barrier = threading.Barrier(2, timeout=10)
        lock = threading.Lock()

        class Together:
            def __enter__(self):
                barrier.wait()
                lock.acquire()

            def __exit__(self, *args):
                lock.release()

        producers = []

        def start(exe, args, home, log, limit, cwd):
            base = Path(next(o.split("=", 1)[1] for o in args if o.startswith("--stage-base=")))
            if not base.exists():
                base.mkdir()
                producers.append(base)
            menu, run = home.name.split("_")[1:]
            return f"FOCUSED quits PASS: pressed Quit in {menu} on run {run}", []

        self.engine.side_effect = start
        with patch.object(checks, "_STAGE_LOCKS", {11: Together()}), ThreadPoolExecutor(2) as pool:
            results = list(pool.map(self.launch, ["quit_valley_0", "quit_boss_1"]))
        self.assertFalse(any(r["broken"] for r in results))
        self.assertFalse(self.launch("quit_boss_1", self.root / "another")["broken"])
        self.assertEqual(producers, [self.root / ".stage-11", self.root / "another/.stage-11"])


if __name__ == "__main__":
    unittest.main()
