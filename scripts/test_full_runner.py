"""Offline CLI and execution checks. The selection policy and engine are both stubbed."""
import contextlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

import check
import check_all as checks


class FullRunner(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        self.logs = self.root / "full logs"
        matrices = {"boss_build", "boss_decisions", "boss_fairness", "boss_melee_duels", "boss_melee_gunners",
                    "deliveries_live"}
        self.required = sorted((set(checks.GATES) - matrices).union(
            checks.ECONOMY_CAPTURES, check.GROUPS["quick"], check.GROUPS["settings-load"], """
            whole_game connected_route_collection field_basis stage_slots arcade_win_commit paper_play_calm_9
            boss_matchups boss_loadouts boss_tactics boss_telegraphs works_retry works_reentry finale_retry
            boss_second_half collection_route orbital_link machine_bank gallery_voice controls beta_ui
            moved_mouse_1_3 skill_tree_shop skill_point_notice old_saves_halls_1 beta_migration concurrent_save
            door_save quick_floor place_choice_1 place_choice_2 place_choice_3 quit_loading_8_100
            quit_hotel_0 quit_hall_11 quit_valley_0 quit_boss_11
            card_hall_ocean_early card_lobby_club_restless card_orbital_works_close6
            """.split()))
        self.selected = [*self.required, "ui_art"]
        extras = (matrices | checks.LONG | {"works_reserve", "finale_saves"}) - set(self.selected)
        self.catalog = {name: ("focused/" + name, [checks.SAVE]) for name in [*self.selected, *extras]}
        self.plan = dict(selected=self.selected, deferred={name: "Additional coverage" for name in extras},
                         reasons={name: f"Exercise {name}" for name in self.selected})
        self.build = Mock(return_value=self.plan)
        self.enterContext(patch.dict(sys.modules, full_plan=SimpleNamespace(build=self.build)))
        self.enterContext(patch.multiple(checks, ROOT=self.root, TIMES=self.root / "times.json",
                                         cases=Mock(return_value=self.catalog)))
        self.git = self.enterContext(patch.object(subprocess, "check_output"))
        self.budget = self.enterContext(patch.object(checks.check_budget, "apply"))
        self.engine = self.enterContext(patch.object(checks, "engine", return_value=("Godot Engine", [])))
        self.run_case = self.enterContext(patch.object(checks, "run", side_effect=self.passing))
        self.report = self.enterContext(patch.object(checks, "economy_report"))

    def passing(self, name, script, options, folder, limit, realtime):
        self.assertEqual((script, options), self.catalog[name])
        self.assertEqual(limit, 600 if name in checks.LONG else 100)
        self.assertFalse(realtime)
        return dict(label=name, seconds=20, broken=[], warnings=[], checks=1, log=str(folder / name))

    def cli(self, *args, code=0, main=checks.main):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            try:
                result = main(args)
            except SystemExit as exc:
                result = exc.code
        self.assertEqual(result, code, out.getvalue())
        return out.getvalue()

    def test_both_previews_show_changes_and_explain_the_entire_catalog_without_launching(self):
        (self.root / ".git").touch()  # Linked worktree.
        files = [b"old name\0staged\0", b"unstaged\0", b"new\0", b"committed\0staged\0"]
        self.git.side_effect = files * 2
        args = ("--base", "main", "--list", "--import", "--logs", str(self.logs))
        body = self.cli("full", *args, main=check.main)
        self.assertEqual(body, self.cli("--full", *args))
        paths = ["committed", "new", "old name", "staged", "unstaged"]
        self.build.assert_called_with(self.catalog, paths=paths)
        self.assertIn("main...HEAD", self.git.call_args.args[0])
        for text in paths + list(self.plan["reasons"].values()) + ["Deferred whole_game_direct: Additional coverage"]:
            self.assertIn(text, body)
        self.assertFalse(self.logs.exists())
        self.budget.assert_not_called()
        self.engine.assert_not_called()
        self.run_case.assert_not_called()

    def test_archive_uses_baseline_but_does_not_silently_ignore_a_base_or_git_error(self):
        self.assertIn("baseline", self.cli("full", "--list", main=check.main))
        self.build.assert_called_once_with(self.catalog, paths=[])
        self.build.reset_mock()
        self.cli("--full", "--base", "main", "--list", code=2)
        self.git.assert_not_called()
        (self.root / ".git").mkdir()
        self.cli("full", "--base", " ", "--list", main=check.main, code=2)
        self.git.assert_not_called()
        for error in (FileNotFoundError("git"), subprocess.CalledProcessError(1, "git")):
            self.git.side_effect = error
            self.cli("--full", "--list", code=2)
        self.build.assert_not_called()

    def test_incompatible_flags_and_mixed_groups_never_launch(self):
        for args in (("--part", "1/2"), ("--only", "journey"), ("--all",), ("--long",), ("--gates",)):
            self.cli("--full", *args, code=2)
        self.cli("--base", "main", code=2)
        for args in (("full", "quick"), ("quick", "full"), ("full", "--only", "options"), ("full", "--part", "1/2")):
            self.cli(*args, main=check.main, code=2)
        self.build.assert_not_called()
        self.budget.assert_not_called()
        self.run_case.assert_not_called()

    def test_bad_partitions_and_unexplained_decisions_fail_closed(self):
        plan, reasons = self.plan, self.plan["reasons"]
        bad = [None, {}, dict(plan, selected="journey"), dict(plan, selected=[[]]),
               dict(plan, selected=self.selected * 2), dict(plan, selected=[*self.selected, "unknown"]),
               dict(plan, deferred={}), dict(plan, deferred=dict(plan["deferred"], journey="twice")),
               dict(plan, deferred={"unknown": "extra"}), dict(plan, deferred=dict(plan["deferred"], boss_build="  ")),
               dict(plan, reasons={}), dict(plan, reasons=dict(reasons, unknown="extra")),
               dict(plan, reasons=dict(reasons, journey=None)), dict(plan, reasons=dict(reasons, journey=""))]
        for index, invalid in enumerate(bad):
            with self.subTest(index=index):
                self.build.return_value = invalid
                self.cli("--full", "--import", "--logs", str(self.logs), code=2)
        for label in self.required:
            with self.subTest(label=label):
                names = [name for name in self.selected if name != label]
                self.build.return_value = dict(selected=names, deferred={**plan["deferred"], label: "skip"},
                                               reasons={name: reasons[name] for name in names})
                self.assertIn(label, self.cli("--full", "--list", code=2))
        self.assertFalse(self.logs.exists())
        self.engine.assert_not_called()
        self.run_case.assert_not_called()

    def test_new_quick_or_gate_requirements_override_a_matrix_deferral(self):
        with patch.dict(check.GROUPS, quick=(*check.GROUPS["quick"], "whole_game_direct")):
            self.assertIn("whole_game_direct", self.cli("--full", "--list", code=2))
        with patch.object(checks, "GATES", (*checks.GATES, "works_reserve")):
            self.assertIn("works_reserve", self.cli("--full", "--list", code=2))
        self.run_case.assert_not_called()

    def test_missing_cpu_budget_stops_before_git_or_import(self):
        (self.root / ".git").touch()
        self.budget.side_effect = SystemExit("budget unavailable")
        self.cli("full", "--import", main=check.main, code="budget unavailable")
        self.git.assert_not_called()
        self.build.assert_not_called()
        self.engine.assert_not_called()
        self.run_case.assert_not_called()

    def test_windows_full_worker_defaults_and_overrides_match_help(self):
        with patch.object(sys, "platform", "win32"):
            local_help = " ".join(self.cli("--help", main=check.main).split())
            self.assertIn("Windows defaults to 3 for full, up to 3 for groups and changed, and 1 for failed", local_help)
            runner_help = " ".join(self.cli("--help").split())
            self.assertIn("default 3 for the full suite on Windows, 1 otherwise", runner_help)
            for main, full in ((check.main, "full"), (checks.main, "--full")):
                self.assertIn("3 workers", self.cli(full, "--list", main=main))
                self.assertIn("1 worker.", self.cli(full, "--list", "--jobs", "1", main=main))
                self.assertIn("2 workers", self.cli(full, "--list", "--jobs", "2", main=main))

    def test_windows_quick_and_smoke_share_the_budget_and_never_retry(self):
        def run(*args):
            self.budget.assert_called_once_with(15)
            row = self.passing(*args)
            if row["label"] == "piles":
                row["broken"].append("failed assertion")
            return row

        self.run_case.side_effect = run
        with patch.object(sys, "platform", "win32"), \
                patch.object(checks, "ThreadPoolExecutor", wraps=checks.ThreadPoolExecutor) as pool:
            self.cli("quick", "smoke", "--logs", str(self.logs), main=check.main, code=1)
        pool.assert_called_once_with(3)
        self.assertCountEqual([c.args[0] for c in self.run_case.call_args_list], check.GROUPS["quick"])
        self.report.assert_called_once()
        self.assertEqual(check.failed_cases(self.logs / "summary.json"), ["piles"])

    def test_windows_budget_covers_git_import_and_workers_and_records_wall_time(self):
        (self.root / ".git").mkdir()
        checks.TIMES.write_text(json.dumps({"whole_game": 180, "whole_game_direct": 5}))

        def git(*args, **kwargs):
            self.budget.assert_called_once_with(15)
            return b"ui/settings.gd\0"

        self.git.side_effect = git
        with patch.object(sys, "platform", "win32"), patch.object(checks, "time") as clock, \
                patch.object(checks, "ThreadPoolExecutor", wraps=checks.ThreadPoolExecutor) as pool:
            clock.monotonic.side_effect = [123, 633.5]
            body = self.cli("full", "--logs", str(self.logs), "--import", main=check.main)
        self.budget.assert_called_once_with(15)
        self.assertEqual(self.git.call_count, 3)
        self.build.assert_called_once_with(self.catalog, paths=["ui/settings.gd"])
        self.engine.assert_called_once()
        self.assertIn("--import", self.engine.call_args.args[1])
        pool.assert_called_once_with(3)
        self.report.assert_called_once()
        self.assertEqual(self.report.call_args.args[1].keys(), checks.ECONOMY_CAPTURES)
        rows = json.loads((self.logs / "summary.json").read_text())
        receipt = json.loads((self.logs / "coverage.json").read_text())
        self.assertEqual((receipt["jobs"], receipt["cpu_percent"]), (3, 15))
        self.assertEqual(rows[0]["label"], "whole_game")
        self.assertEqual(receipt["selected"], [r["label"] for r in rows])
        self.assertCountEqual(receipt["selected"], self.selected)
        self.assertEqual(receipt["paths"], ["ui/settings.gd"])
        self.assertEqual(receipt["deferred"], self.plan["deferred"])
        self.assertEqual(receipt["reasons"], self.plan["reasons"])
        self.assertEqual(receipt["elapsed_seconds"], 510.5)
        self.assertEqual(receipt["target_seconds"], 600)
        self.assertIs(receipt["overrun"], False)
        self.assertNotIn("OVERRUN", body)

    def test_overrun_preserves_failures_without_truncation_or_retry(self):
        def fail(*args):
            row = self.passing(*args)
            if row["label"] == "journey":
                row["broken"].append("failed assertion")
            return row

        self.run_case.side_effect = fail
        self.report.side_effect = ValueError("bad totals")
        checks.TIMES.write_text(json.dumps({"journey": 33, "whole_game_direct": 5}))
        with patch.object(sys, "platform", "win32"), patch.object(checks, "time") as clock, \
                patch.object(checks, "ThreadPoolExecutor", wraps=checks.ThreadPoolExecutor) as pool:
            clock.monotonic.side_effect = [0, 612]
            body = self.cli("--full", "--jobs", "1", "--cpu-percent", "9", "--logs", str(self.logs),
                            "--save-times", code=1)
        pool.assert_called_once_with(1)
        self.budget.assert_called_once_with(9)
        self.assertIn("OVERRUN", body)
        self.assertIn("bad totals", body)
        self.assertEqual(self.run_case.call_count, len(self.selected))
        rows = json.loads((self.logs / "summary.json").read_text())
        self.assertCountEqual([r["label"] for r in rows], self.selected)
        self.assertTrue(all("retry" not in r for r in rows))
        self.assertCountEqual(check.failed_cases(self.logs / "summary.json"), ["journey", *checks.ECONOMY_CAPTURES])
        self.assertIs(json.loads((self.logs / "coverage.json").read_text())["overrun"], True)
        times = json.loads(checks.TIMES.read_text())
        self.assertEqual((times["journey"], times["whole_game_direct"], times["whole_game"]), (33, 5, 20))

    def test_overrun_alone_is_advisory_and_worker_overrides_survive_the_shortcut(self):
        with patch.object(sys, "platform", "linux"), patch.object(checks, "time") as clock, \
                patch.object(checks, "ThreadPoolExecutor", wraps=checks.ThreadPoolExecutor) as pool:
            clock.monotonic.side_effect = [0, 600]
            self.assertIn("1 worker", self.cli("--full", "--list"))
            self.assertIn("OVERRUN", self.cli("full", "--jobs", "3", main=check.main))
        pool.assert_called_once_with(3)

    def test_all_long_and_gates_keep_the_original_matrices_without_the_policy(self):
        with patch.dict(sys.modules, full_plan=None, full_manifest=None):
            self.cli("--full", "--list", code=2)
            for mode, expected in (("--long", checks.LONG), ("--gates", checks.GATES)):
                rows = self.cli(mode, "--list").splitlines()
                self.assertCountEqual([row.split()[2] for row in rows if " s  " in row], expected)
            self.cli("--all", "--no-retry", "--logs", str(self.logs))
        self.assertCountEqual([c.args[0] for c in self.run_case.call_args_list], self.catalog)
        self.assertFalse((self.logs / "coverage.json").exists())


if __name__ == "__main__":
    unittest.main()
