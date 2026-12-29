"""Offline tests for the local selector. Never launch an engine."""
import contextlib
import io
import json
from pathlib import Path
import shutil
import subprocess
import unittest
from unittest.mock import patch

import check


class QuickChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = check.check_all.cases()

    def setUp(self):
        self.enterContext(patch.object(check.check_all, "cases", return_value=self.catalog))
        self.runner = self.enterContext(patch.object(check.check_all, "main", return_value=1))
        self.budget = self.enterContext(patch.object(check.check_budget, "apply"))

    def cli(self, *args, code=2):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            try:
                result = check.main(args)
            except SystemExit as exc:
                result = exc.code
        self.assertEqual(result, code, out.getvalue())
        if code != 1:
            self.runner.assert_not_called()
        return out.getvalue()

    def selection(self, *args, jobs=None):
        self.cli(*args, code=1)  # Preserve the runner's failure status.
        self.runner.assert_called_once()
        options, = self.runner.call_args.args
        self.assertNotIn("--all", options)
        self.assertIn("--no-retry", options)
        if jobs is not None:
            self.assertEqual(options[options.index("--jobs") + 1], str(jobs))
        names = options[options.index("--only") + 1].split(",")
        self.assertEqual(len(names), len(set(names)))
        self.assertTrue(set(names) < self.catalog.keys())
        return set(names)

    def test_groups_are_discoverable_bounded_and_real(self):
        listing = self.cli("--list", code=0)
        for group, names in check.GROUPS.items():
            self.assertIn(group, listing)
            self.assertTrue(names and set(names) <= self.catalog.keys(), group)
            self.assertFalse(set(names) & check.LONG, group)
            self.assertEqual(len(names), len(set(names)), group)
        smoke = check.GROUPS["smoke"]
        self.assertTrue(5 <= len(smoke) <= 10)
        self.assertEqual(len(smoke), len({self.catalog[n][0] for n in smoke}))
        for group in ("sp", "cash"):
            self.assertTrue({"economy_sp", "economy_cash"} <= set(check.GROUPS[group]))

    def test_quick_runs_only_smoke_and_both_strict_captures_once(self):
        expected = set(check.GROUPS["smoke"]) | {"economy_sp", "economy_cash"}
        self.assertEqual(len(expected), 10)
        for groups in (("quick",), ("quick", "smoke", "economy", "quick")):
            self.runner.reset_mock()
            with patch.object(check.sys, "platform", "win32"):
                self.assertEqual(self.selection(*groups, jobs=3), expected)
            options, = self.runner.call_args.args
            self.assertEqual(options[options.index("--cpu-percent") + 1], "15")
            self.assertNotIn("--import", options)
        self.runner.reset_mock()
        with patch.dict(check.GROUPS, quick=()):
            self.cli("quick")
        for args in (("quick", "--all"), ("quick", "--only", "journey"), ("quick", "changed"),
                     ("quick", "--cpu-percent", "0"), ("quick", "--cpu-percent", "101")):
            self.cli(*args)

    def test_group_worker_limits_and_overrides(self):
        for platform, args, jobs in (
                ("win32", ("smoke",), 3), ("win32", ("settings-load",), 3),
                ("win32", ("settings", "settings"), 2), ("win32", ("quick", "--jobs", "1"), 1),
                ("linux", ("quick",), 1), ("linux", ("smoke", "--jobs", "4"), 4)):
            with self.subTest(args=args, platform=platform), patch.object(check.sys, "platform", platform):
                self.runner.reset_mock()
                self.assertEqual(self.selection(*args, jobs=jobs), set(check.GROUPS[args[0]]))

    def test_settings_and_runner_options(self):
        args = ("--jobs", "3", "--cpu-percent", "12", "--logs", "private logs", "--import", "--list")
        self.assertEqual(self.selection("settings", "settings", *args, jobs=3), {"options", "campaign_menus"})
        options, = self.runner.call_args.args
        self.assertEqual(options[options.index("--cpu-percent") + 1], "12")
        self.assertEqual(options[options.index("--logs") + 1], "private logs")
        self.assertIn("--list", options)
        self.assertIn("--import", options)
        self.budget.assert_not_called()

    def test_changed_preserves_paired_economy_even_for_narrow_overrides(self):
        for path, topic in (("game/ledger.gd", "saves"), ("game/campaign/journey.gd", "saves"),
                            ("game/campaign/profile_records.gd", "saves"), ("ui/campaign_shop.gd", "shop"),
                            ("game/factory/boss/boss_scene.gd", "boss")):
            with self.subTest(path=path):
                self.assertEqual(set(check.changed_cases([path, path + ".uid"])),
                                 set(check.GROUPS[topic]) | {"economy_sp", "economy_cash"})
        self.assertEqual(self.selection("shop"), {"campaign_shop", "collection_shop", "campaign_money_fit"})

    def test_changed_applies_budget_before_selector_except_for_preview(self):
        def paths(base):
            self.budget.assert_called_once_with(8)
            return ["ui/settings_panel.gd"]
        with patch.object(check.sys, "platform", "win32"), \
                patch.object(check, "changed_paths", return_value=["ui/settings_panel.gd"]):
            self.selection("changed", "--list", "--jobs", "4", jobs=4)
        self.budget.assert_not_called()
        self.runner.reset_mock()
        with patch.object(check.sys, "platform", "win32"), patch.object(check, "changed_paths", side_effect=paths):
            self.selection("changed", "--cpu-percent", "8", jobs=2)

    def test_changed_workers_follow_the_actual_selection(self):
        for platform, path, expected, jobs in (
                ("win32", "game/options.gd", check.GROUPS["settings-load"], 3),
                ("win32", "verify/focused/piles.gd", ("piles",), 1),
                ("linux", "game/options.gd", check.GROUPS["settings-load"], 1)):
            with self.subTest(path=path, platform=platform), patch.object(check.sys, "platform", platform), \
                    patch.object(check, "changed_paths", return_value=[path, path + ".uid"]) as git:
                self.runner.reset_mock()
                self.assertEqual(self.selection("changed", "--base", "main", jobs=jobs), set(expected))
                git.assert_called_once_with("main")

    def test_changed_settings_and_loading(self):
        damaged = {f"damaged_settings_{n}" for n in (1, 2, 3)}
        settings = {"options", "campaign_menus"}
        self.assertEqual(set(check.changed_cases([r"ui\settings_panel.gd", "ui/campaign_menus.gd.uid"])), settings)
        self.assertEqual(set(check.changed_cases(["game/options.gd"])), settings | damaged)
        self.assertEqual(set(check.changed_cases(["verify/focused/damaged_settings.gd"])), damaged)
        self.assertTrue(damaged <= set(check.changed_cases(["game/ledger.gd"])))
        self.assertEqual(set(check.changed_cases(["verify/focused/economy_sp.gd"])), set(check.ECONOMY))

    def test_shared_audio_and_quit_loading_pick_one_close_timing(self):
        shutdown = {"quit_loading_8_100", "connected_mix", "connected_speech", "works_help"}
        self.assertEqual(self.selection("shutdown", "shutdown"), shutdown)
        self.assertEqual(check.changed_cases([r"game\campaign\room_audio.gd.uid"]), sorted(shutdown | {"music"}))
        self.assertEqual(check.changed_cases(["verify/focused/quit_loading.gd"]), ["quit_loading_8_100"])

    def test_mixed_shutdown_changes_keep_other_groups_and_warn_only_for_unknown_paths(self):
        paths = ["game/campaign/room_audio.gd", "verify/focused/quit_loading.gd.uid", "verify/focused/works_help.gd",
                 "game/sounds.gd", "game/unknown.gd"]
        expected = set(check.GROUPS["shutdown"]) | set(check.GROUPS["audio"]) | {"skill_cleaning"}
        errors = io.StringIO()
        with patch.object(check, "focused_matches", return_value=[[]]) as selector, contextlib.redirect_stderr(errors):
            self.assertEqual(check.changed_cases(paths), sorted(expected))
        selector.assert_called_once_with(["game/unknown.gd"])
        self.assertIn("No quick check for 'game/unknown.gd'.", errors.getvalue())

    def test_git_diffs_include_both_sides_and_untracked_paths(self):
        data = [b"ui/old name.gd\0ui/settings_panel.gd\0", b"game/controls.gd\0",
                "untracked/é\nname.gd\0".encode(), b"ui/room_card.gd\0game/controls.gd\0"]
        with patch.object(subprocess, "check_output", side_effect=data) as git:
            files = check.changed_paths("HEAD~2")
        self.assertEqual(files, sorted(["ui/old name.gd", "ui/settings_panel.gd", "game/controls.gd",
                                        "untracked/é\nname.gd", "ui/room_card.gd"]))
        calls = [call.args[0] for call in git.call_args_list]
        self.assertIn("--cached", calls[0])
        self.assertNotIn("--cached", calls[1])
        self.assertIn("--exclude-standard", calls[2])
        self.assertIn("HEAD~2...HEAD", calls[3])
        for command in calls:
            self.assertIn("-z", command)
            if "diff" in command:
                self.assertIn("--no-renames", command)

    @unittest.skipUnless(shutil.which("pwsh"), "PowerShell required for the existing change map")
    def test_passive_checks_reach_changed_files(self):
        cases = {"skill_cleaning", "skill_passives"}
        self.assertEqual(self.selection("passives"), cases)
        paths = ["ui/passive_cues.gd", "game/campaign/passive_bank.gd", "assets/audio/passives/shock.wav",
                 "ui/ability_strip.gd"]
        errors = io.StringIO()
        with contextlib.redirect_stderr(errors):
            self.assertEqual(set(check.changed_cases(paths)), cases)
        self.assertFalse(errors.getvalue())
        self.assertIn("skill_passives", check.changed_cases(["game/factory/boss/boss_scene.gd"]))
        self.assertEqual(set(check.changed_cases(["game/factory/valley/valley_scene.gd"])),
                         set(check.ECONOMY) | {"beta_journey"})

    @unittest.skipUnless(shutil.which("pwsh"), "PowerShell required for the existing change map")
    def test_real_map_filters_catch_all_and_pairs_economy(self):
        paths = ["game/no such feature.gd", "project.godot", "game/campaign/skill_ring.gd", "game/room_music.gd"]
        with patch.object(check, "changed_paths", return_value=paths) as git:
            names = self.selection("changed", "--base", "main")
        git.assert_called_once_with("main")
        self.assertTrue({"music", "economy_sp", "economy_cash"} <= names)
        self.assertNotIn("controls", names)
        self.assertFalse(names & check.LONG)

    def test_no_implicit_run_for_empty_unknown_or_failed_selection(self):
        for args in ((), ("--all",), ("settings", "typo"), ("failed",), ("failed", "a", "b"),
                     ("settings", "--base", "HEAD"), ("changed", "settings"), ("settings", "--jobs", "0")):
            with self.subTest(args=args):
                self.cli(*args)
        with patch.object(check, "changed_paths", return_value=[]):
            self.assertIn("No changed files", self.cli("changed"))
        with patch.object(check, "changed_paths", return_value=["unknown"]), \
                patch.object(check, "focused_matches", return_value=[[]]):
            self.assertIn("unknown", self.cli("changed"))
        with patch.object(check, "changed_paths", return_value=["verify/focused/whole_game.gd"]):
            self.assertIn("No quick check", self.cli("changed"))
        with patch.object(subprocess, "check_output", side_effect=subprocess.CalledProcessError(1, "git")):
            self.cli("changed")

    def test_failed_selects_only_original_failures_including_unsteady(self):
        rows = [{"label": "options", "broken": [], "warnings": ["review"]},
                {"label": "journey", "broken": ["timeout"], "retry": {"label": "journey", "broken": []}},
                {"label": "damaged_settings_1", "broken": ["failed"]}]
        with patch.object(check.sys, "platform", "win32"), patch.object(Path, "read_text", return_value=json.dumps(rows)):
            for args, jobs in (((), 1), (("--jobs", "2"), 2)):
                self.runner.reset_mock()
                self.assertEqual(self.selection("failed", "logs with spaces/summary.json", *args, jobs=jobs),
                                 {"journey", "damaged_settings_1"})

    def test_clean_or_invalid_summaries_never_reach_the_runner(self):
        clean = {"label": "options", "broken": []}
        with patch.object(Path, "read_text", return_value=json.dumps([clean])):
            self.assertIn("Nothing to rerun", self.cli("failed", "summary.json", code=0))
        bad = [None, {}, [], [1], [clean, clean], [{"label": "options"}],
               *[[dict(clean, broken=value)] for value in (False, "bad", [None], [""])],
               *[[dict(clean, broken=["failed"]), {"label": label, "broken": []}]
                 for label in (None, [], "unknown", "options,journey", "boss_melee", "--all")]]
        for body in ["{", *map(json.dumps, bad)]:
            with self.subTest(body=body), patch.object(Path, "read_text", return_value=body):
                self.cli("failed", "summary.json")
        with patch.object(Path, "read_text", side_effect=FileNotFoundError("missing")):
            self.cli("failed", "missing")


if __name__ == "__main__":
    unittest.main()
