"""Offline runner and release controls. Run with python scripts/test_check_all.py."""
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch
import zipfile

import check_all as checks
import release


class Harness(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="confetti-runner-test-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.budget = self.enterContext(patch.object(checks.check_budget, "apply"))

    def cli(self, *args):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            try:
                code = checks.main(args)
            except SystemExit as exc:
                code = exc.code
        return code, out.getvalue()

    def test_real_catalog_and_release_partition(self):
        catalog = checks.cases()
        def listing(*args):
            code, body = self.cli("--list", *args)
            self.assertEqual(code, 0, body)
            names = [line.split()[2] for line in body.splitlines()[:-1]]
            self.assertEqual(len(names), len(set(names)))
            return set(names)
        ordinary, long = listing(), listing("--long")
        self.assertEqual(long, {"connected_tour", "ember_route", "wallet_cycles", "whole_game", "whole_game_direct"})
        self.assertFalse(ordinary & long)
        self.assertEqual(ordinary | long, listing("--all", "--no-retry"))
        self.assertEqual(ordinary | long, set(catalog))
        self.assertTrue({"economy_sp", "economy_cash", "connected_route", "connected_route_collection"} <= ordinary)
        for label in ("economy_sp", "economy_cash"):
            self.assertEqual(catalog[label], ("focused/" + label, [checks.SAVE]))
        self.assertGreaterEqual(len(ordinary), 510)
        self.assertTrue(set(json.loads(checks.TIMES.read_text())) <= set(catalog))
        gates = listing("--gates")
        self.assertTrue({"old_saves", "melted_models", "journey", "skill_cleaning"} <= gates <= ordinary)
        self.assertGreaterEqual(len(gates), 36)
        self.assertEqual(catalog["skill_cleaning"][1], [checks.SAVE, "--collection-06"])
        self.assertEqual(catalog["lobby_first_shift"][1], [checks.SAVE, "--collection-06"])
        self.assertEqual(len([s for s, _ in catalog.values() if s == "focused/garden_approach"]), 11)
        self.assertEqual(listing("--part", "1/2") | listing("--part", "2/2"), ordinary)
        self.budget.assert_not_called()

    def test_one_budget_before_import_and_all_workers(self):
        catalog = {name: ("focused/" + name, [checks.SAVE]) for name in ("journey", "options")}
        def fake(exe, args, home, log, limit, cwd):
            self.budget.assert_called_once_with(percent)
            if "--import" in args:
                return "Godot Engine", []
            return f"FOCUSED {home.name} PASS: 1 checks, 0 failures", []
        with patch.object(checks, "cases", return_value=catalog), patch.object(checks, "engine", side_effect=fake) as engine:
            selection = ("--only", "options,journey", "--no-retry", "--import")
            self.assertEqual(self.cli(*selection, "--list")[0], 0)
            for bad in (("--cpu-percent", "-1"), ("--cpu-percent", "101"), ("--jobs", "0")):
                self.assertEqual(self.cli(*selection, *bad)[0], 2)
            self.budget.assert_not_called()
            engine.assert_not_called()
            for options, jobs, percent in (((), 1, 15), (("--jobs", "2", "--cpu-percent", "9"), 2, 9)):
                self.budget.reset_mock()
                engine.reset_mock()
                with patch.object(checks, "ThreadPoolExecutor", wraps=checks.ThreadPoolExecutor) as pool:
                    status, body = self.cli(*selection, *options)
                self.assertEqual(status, 0, body)
                pool.assert_called_once_with(jobs)
                self.assertIn("--import", engine.call_args_list[0].args[1])
                self.assertEqual(engine.call_count, 3)

    def test_connected_route_requires_matching_mode_and_summary(self):
        catalog = checks.cases()
        modes = {"connected_route": [checks.SAVE], "connected_route_collection": [checks.SAVE, "--collection-06"]}
        for label, options in modes.items():
            script, actual = catalog[label]
            self.assertEqual((script, actual), ("focused/connected_route", options))
            other, = modes.keys() - {label}
            line = f"FOCUSED {label.replace('_', '-')} PASS: New Game, Ballroom door report"
            wrong = f"FOCUSED {other.replace('_', '-')} PASS: New Game, Ballroom door report"
            with patch.object(checks, "engine", return_value=(line + "\n" + line, [])) as engine:
                result = checks.run(label, script, options, self.root, 30)
            self.assertFalse(result["broken"])
            args = engine.call_args.args[1]
            self.assertEqual(args[args.index("--fixed-fps") + 1], "60")
            save = "--save-dir=" + (self.root / label / "save").as_posix()
            self.assertEqual(args[args.index("--") + 1:], [save, *options[1:]])
            self.assertFalse(checks.passed(label, script, modes[other], line))
            for bad in (wrong, wrong + "\n" + line, line.split(":")[0], line.replace("New Game", "Continue")):
                self.assertFalse(checks.passed(label, script, options, bad), bad)

    def test_whole_game_direct_is_distinct_from_the_original_walk_and_parts(self):
        full = [checks.SAVE, "--collection-06", "--from=0", "--to=11"]
        script = "focused/whole_game"
        direct = "whole_game_direct"
        catalog = checks.cases()
        self.assertEqual(catalog[direct], (script, full + ["--economy-direct"]))
        self.assertEqual(catalog["whole_game"], (script, full))
        original = "FOCUSED whole-game PASS: 12 checks, 0 failures"
        straight = "FOCUSED whole-game-direct PASS: 12 checks, 0 failures"
        for label in checks.CASES["whole_game"]:
            options = catalog[label][1]
            line, wrong = (straight, original) if label == direct else (original, straight)
            self.assertTrue(checks.passed(label, script, options, line))
            wrong_mode = full if label == direct else catalog[direct][1]
            self.assertFalse(checks.passed(label, script, wrong_mode, line))
            for bad in (wrong, wrong + "\n" + line, line.replace("12 checks", "0 checks"),
                        line.replace("0 failures", "1 failures")):
                self.assertFalse(checks.passed(label, script, options, bad), bad)

    def test_economy_requires_its_own_valid_capture_after_a_clean_pass(self):
        for label in ("economy_sp", "economy_cash"):
            line = f"FOCUSED {label.replace('_', '-')} PASS: 3 checks, 0 failures"
            wrong = "FOCUSED unrelated PASS: 3 checks, 0 failures"
            self.assertTrue(checks.passed(label, "focused/" + label, [checks.SAVE], line + "\n" + line))
            self.assertFalse(checks.passed(label, "focused/" + label, [checks.SAVE], wrong + "\n" + line))
            for error in (None, FileNotFoundError("missing report"), ValueError("stale schema or mismatched totals")):
                with self.subTest(label=label, error=error):
                    folder = Path(tempfile.mkdtemp(dir=self.root))
                    validate = Mock(side_effect=error)
                    with patch.dict(sys.modules, economy=SimpleNamespace(validate_capture=validate)), \
                         patch.object(checks, "engine", return_value=(line, [])) as engine:
                        result = checks.run(label, "focused/" + label, [checks.SAVE], folder, 30)
                    save = folder / label / "save"
                    self.assertEqual(engine.call_args.args[1][-1], "--save-dir=" + save.as_posix())
                    validate.assert_called_once_with(label, save / f"{label}.json")
                    if error:
                        self.assertIn(str(error), result["broken"][0])
                    else:
                        self.assertFalse(result["broken"])
            for body, broken in (("PASS: first step", []), (line, ["exit code 1"])):
                folder = Path(tempfile.mkdtemp(dir=self.root))
                with patch.dict(sys.modules, economy=None), patch.object(checks, "engine", return_value=(body, broken)):
                    result = checks.run(label, "focused/" + label, [checks.SAVE], folder, 30)
                self.assertEqual(result["broken"], ["exit code 1"] if body == line else ["ended without its passing line"])

    def test_only_explicit_economy_measurement_accepts_balance_changes(self):
        from test_economy import cash_fixture, sp_fixture

        def game(exe, args, home, log, limit, cwd):
            data = fixture()
            data["warnings"] = ["Changed balance target"]
            if corrupt:
                data["schema_version"] = 0
            (home / "save").mkdir()
            (home / "save" / f"{label}.json").write_text(json.dumps(data))
            return f"FOCUSED {label.replace('_', '-')} PASS: 3 checks, 0 failures", []

        measure = [checks.SAVE, "--economy-measure"]
        for label, fixture in (("economy_sp", sp_fixture), ("economy_cash", cash_fixture)):
            for options, corrupt in (([checks.SAVE], False), (measure, False), (measure, True), (measure[::-1], False)):
                folder = Path(tempfile.mkdtemp(dir=self.root))
                with self.subTest(label=label, options=options, corrupt=corrupt), \
                     patch.object(checks, "engine", side_effect=game):
                    result = checks.run(label, "focused/" + label, options, folder, 30)
                    self.assertEqual(bool(result["broken"]), corrupt or options != measure, result)

    def test_paired_economy_checks_build_one_report_without_replaying_godot(self):
        import economy
        import economy_chart
        from test_economy import cash_fixture, sp_fixture

        catalog = {label: ("focused/" + label, [checks.SAVE]) for label in ("economy_sp", "economy_cash")}

        def game(exe, args, home, log, limit, cwd):
            self.assertNotIn("--economy-measure", args)
            data = sp_fixture() if home.name == "economy_sp" else cash_fixture()
            if mode == "mismatch" and home.name == "economy_cash":
                data["optional_costs"]["reset"] += 1  # Valid alone, inconsistent with the SP quote.
            save = home / "save"
            save.mkdir()
            (save / f"{home.name}.json").write_text(json.dumps(data))
            return f"FOCUSED {home.name.replace('_', '-')} PASS: 3 checks, 0 failures", []

        for mode in ("release", "pair", "single", "mismatch", "chart", "error"):
            logs = self.root / mode
            selection = ["--only", "economy_sp" if mode == "single" else "economy_cash,economy_sp"]
            if mode == "release":
                selection = ["--all", "--no-retry"]
            with self.subTest(mode=mode), patch.object(checks, "cases", return_value=catalog), \
                 patch.object(checks, "engine", side_effect=game) as launch, \
                 patch.object(economy, "ROOT", self.root), \
                 patch.object(economy_chart, "render", wraps=economy_chart.render) as render:
                if mode == "chart":
                    render.return_value = ""
                if mode == "error":
                    render.side_effect = AssertionError("chart failed")
                code, body = self.cli("--logs", str(logs), *selection)
                failed = mode in ("mismatch", "chart", "error")
                self.assertEqual(code, int(failed), body)
                self.assertEqual(launch.call_count, 1 if mode == "single" else 2)
                self.assertEqual(render.call_count, 0 if mode in ("single", "mismatch") else 1)
                report = logs / "economy"
                self.assertEqual((report / "report.html").is_file(), mode in ("release", "pair"))
                if mode in ("release", "pair"):
                    self.assertTrue((report / ".gdignore").is_file())
                    self.assertTrue((report / "income_grid.csv").is_file())
                    self.assertFalse((logs / ".gdignore").exists())
                for row in json.loads((logs / "summary.json").read_text()):
                    self.assertEqual(bool(row["broken"]), failed)
                    self.assertNotIn("retry", row)

    def test_melee_sections_are_mandatory_and_require_their_own_complete_summary(self):
        catalog = checks.cases()
        counts = {"mechanics": 90, "duels": 17, "gunners": 12}
        labels = {f"boss_melee_{section}" for section in counts}
        self.assertEqual({n for n, (s, _) in catalog.items() if s == "focused/boss_melee"}, labels)
        for selection in (("--gates",), ("--all", "--no-retry"), ("--only", "boss_melee,journey")):
            code, body = self.cli("--list", *selection)
            self.assertEqual(code, 0, body)
            listed = [line.split()[2] for line in body.splitlines()[:-1]]
            self.assertCountEqual([n for n in listed if n.startswith("boss_melee")], labels)
            self.assertIn("journey", listed)
        self.assertEqual(self.cli("--list", "--only", "boss_melee,boss_melee_duels")[0], 2)
        for section, count in counts.items():
            label = f"boss_melee_{section}"
            script, options = catalog[label]
            self.assertEqual(options, [checks.SAVE, f"--section={section}"])
            line = f"FOCUSED boss-melee-{section} PASS: {count} checks, 0 failures"
            # Console and engine logs can repeat a summary, but must agree.
            self.assertTrue(checks.passed(label, script, options, line + "\n" + line))
            for bad in ("PASS: first step", "FOCUSED boss-melee PASS: 119 checks, 0 failures",
                        line.replace(f"{count} checks", "1 checks"), line.replace("0 failures", "1 failures")):
                self.assertFalse(checks.passed(label, script, options, bad), bad)
            for other in labels - {label}:
                wrong = line.replace(label.replace("_", "-"), other.replace("_", "-"))
                self.assertFalse(checks.passed(label, script, options, wrong))
                self.assertFalse(checks.passed(label, script, options, wrong + "\n" + line))
                self.assertFalse(checks.passed(label, script, catalog[other][1], line))

    def test_discovery_cannot_hide_broken_scripts_or_duplicate_labels(self):
        folder = self.root / "focused"
        folder.mkdir()
        def script(name, body):
            (folder / (name + ".gd")).write_text(body, encoding="utf-8")
        script("base", "extends SceneTree\n")
        script("new_bench", "extends 'res://verify/focused/base.gd'\n")
        with patch.multiple(checks, FOCUSED=folder, NOT_TESTS=set(), CASES={}, ELSEWHERE={},
                            LONG=set(), REAL_TIME=set(), GATES=()):
            for name in ("economy_sp", "economy_cash"):
                with self.assertRaisesRegex(ValueError, name):
                    checks.cases()
                script(name, "extends SceneTree\n")
            self.assertEqual(set(checks.cases()), {"base", "new_bench", "economy_sp", "economy_cash"})
            with patch.object(checks, "CASES", {"missing": {"x": []}}), self.assertRaises(ValueError):
                checks.cases()
            with patch.object(checks, "CASES", {"base": {"NEW_BENCH": []}}), self.assertRaises(ValueError):
                checks.cases()
            for body in ("extends Node", "exten SceneTree", 'extends "res://verify/focused/new_bench.gd"'):
                script("new_bench", body)
                with self.assertRaises(ValueError):
                    checks.cases()

    def test_bad_selection_and_existing_artifacts_never_launch_or_delete(self):
        logs = self.root / "keep"
        (logs / "journey").mkdir(parents=True)
        sentinel = logs / "journey/save"
        sentinel.write_text("preserve me")
        with patch.object(checks, "run") as launch, patch.object(checks, "cases", return_value={"journey": ("focused/journey", [])}):
            for args in (("--only", ""), ("--only", "unknown"), ("--only", "journey,journey"),
                         ("--part", "1/2"), ("--part", "bad"), ("--long",), ("--logs", str(logs))):
                self.assertEqual(self.cli(*args)[0], 2, args)
            launch.assert_not_called()
        self.assertEqual(sentinel.read_text(), "preserve me")

    def test_only_case_specific_terminal_success_counts(self):
        def passed(body):
            return checks.passed("journey", "focused/journey", [], body)
        self.assertTrue(passed("FOCUSED journey PASS: 88 checks, 0 failures"))
        for bad in ("PASS: first step", "not passed", "FOCUSED journey PASS: 0 checks, 0 failures",
                    "FOCUSED journey FAIL: 1 checks, 1 failures", "FOCUSED other PASS: 2 checks, 0 failures",
                    "FOCUSED journey PASS: 1 checks, 2 failures", "0 failures"):
            self.assertFalse(passed(bad), bad)
        self.assertTrue(checks.passed("checks", "checks", [], "Deterministic checks complete. Failures: 0"))
        self.assertFalse(checks.passed("packed_pile", "focused/packed_pile", [], '{"status":"pass","failures":1}'))
        self.assertFalse(checks.passed("card", "focused/card_breaks", ["--do=check"],
                                       "FOCUSED card-breaks PASS: closed the window on the way a_b"))
        for problem in ("SCRIPT ERROR: bad call", "USER SCRIPT ERROR: bad call", "Parse Error: syntax",
                        "Runtime Error: invalid", "ERROR: 3 resources still in use at exit",
                        "ERROR: Method/function failed.", "Failed to load resource: res://menu",
                        "FOCUSED journey PASS: 2 checks, 1 failures",
                        "\x1b[31m  ERROR:\x1b[0m Parameter \"m\" is null", "FAIL: first step", "handle_crash"):
            self.assertTrue(checks.errors("FOCUSED journey PASS: 1 checks, 0 failures\n" + problem), problem)

    def test_quit_markers_match_the_requested_menu_run_and_delay(self):
        def accepted(label, line):
            name = "quit_loading" if label.startswith("quit_loading_") else "quits"
            return checks.passed(label, "focused/" + name, checks.CASES[name][label], line)
        quit_line = "FOCUSED quits PASS: pressed Quit in boss on run 19"
        self.assertTrue(accepted("quit_boss_19", quit_line))
        for wrong in ("hotel on run 0", "hotel on run 19", "boss on run 0", "boss on run 190"):
            with self.subTest(wrong=wrong):
                self.assertFalse(accepted("quit_boss_19", quit_line.replace("boss on run 19", wrong)))
        loading = "FOCUSED quit_loading PASS: closed after 1400 ms "
        for state in ("(card, old room)", "(open, drawn)", "(card, )"):
            self.assertTrue(accepted("quit_loading_6_1400", loading + state))
        for wrong in (loading.replace("1400", "2800") + "(open, drawn)", loading + "(other, drawn)", loading):
            with self.subTest(wrong=wrong):
                self.assertFalse(accepted("quit_loading_6_1400", wrong))

    def test_card_marker_matches_action_and_route_before_the_save_check(self):
        def assert_run(action, first, restart, fail_at=None):
            label = "card_hall_ocean_" + action
            options = checks.CASES["card_breaks"][label]
            folder = Path(tempfile.mkdtemp(dir=self.root))
            with patch.object(checks, "engine", side_effect=[(first, []), (restart, [])]) as engine:
                result = checks.run(label, "focused/card_breaks", options, folder, 30)
            self.assertEqual(engine.call_count, fail_at or 2)
            self.assertEqual(bool(result["broken"]), fail_at is not None)

        close = "FOCUSED card-breaks PASS: closed the window on the way hall_ocean"
        early = "FOCUSED card-breaks PASS: quit in the first picture after hall_ocean"
        summary = "FOCUSED card-breaks PASS: 17 checks, 0 failures"
        for action, first, wrong in (
            ("close7", close, [early, early.replace("hall_ocean", "hall_lobby"),
                               close.replace("hall_ocean", "hall_lobby"), summary]),
            ("early", early, [close, early.replace("hall_ocean", "hall_lobby"), summary]),
            ("restless", "FOCUSED card-breaks PASS: 41 checks, 0 failures", [close, early]),
        ):
            assert_run(action, first, summary)
            for bad in wrong:
                with self.subTest(action=action, wrong=bad):
                    assert_run(action, bad, summary, fail_at=1)
            assert_run(action, first, close, fail_at=2)
            assert_run(action, first, early, fail_at=2)

    def test_child_streams_isolation_and_first_run(self):
        # A real subprocess has to receive a fresh absolute save and a private
        # APPDATA. Even a zero exit and a real summary cannot mask stderr.
        original = subprocess.Popen
        inherited = os.environ.get("APPDATA")
        child = """
import os,sys
from pathlib import Path
app = Path(os.environ['APPDATA'])
save = Path(next(a for a in sys.argv if a.startswith('--save-dir=')).split('=',1)[1])
assert app.is_dir() and app.parent == save.parent and save.is_absolute()
assert not save.exists()
save.mkdir()
print('FOCUSED journey PASS: 2 checks, 0 failures')
print('SCRIPT ERROR: from stderr', file=sys.stderr)
Path(sys.argv[sys.argv.index('--log-file')+1]).write_text('ERROR: only in engine log')
"""
        def probe(cmd, **kwargs):
            self.assertEqual(cmd[1:4], ["--headless", "--audio-driver", "Dummy"])
            return original([sys.executable, "-c", child, *cmd[1:]], **kwargs)
        with patch.object(subprocess, "Popen", probe):
            result = checks.run("journey", "focused/journey", [checks.SAVE], self.root, 30)
        self.assertEqual(result["broken"], ["SCRIPT ERROR: from stderr", "ERROR: only in engine log"])
        self.assertIn("FOCUSED journey PASS", Path(result["log"]).read_text())
        self.assertEqual(os.environ.get("APPDATA"), inherited)

    def test_verbose_is_opt_in_and_warnings_keep_the_right_start(self):
        warning = "WARNING: ObjectDB instances leaked at exit (run with --verbose for details)."
        original = subprocess.Popen
        child = """
import os, sys
from pathlib import Path
args, user = sys.argv[1:sys.argv.index('--')], sys.argv[sys.argv.index('--')+1:]
assert args.count('--verbose') == int(os.environ['CONFETTI_TEST_VERBOSE'])
assert user[0].startswith('--save-dir=') and user[1:] in ([], ['--check'])
save = Path(user[0].split('=',1)[1])
assert save.parent == Path(os.environ['APPDATA']).parent == Path(os.environ['LOCALAPPDATA']).parent
assert save.exists() == ('--check' in user)
save.mkdir(exist_ok=True)
print('FOCUSED journey PASS: 1 checks, 0 failures')
if '--check' not in user:
    print('\\x1b[33m' + os.environ['PROBE_MESSAGE'] + '\\x1b[0m', file=sys.stderr)
    Path(args[args.index('--log-file') + 1]).write_text(os.environ['PROBE_MESSAGE'])
"""
        def probe(cmd, **kwargs):
            kwargs["env"]["PROBE_MESSAGE"] = warning
            return original([sys.executable, "-c", child, *cmd[1:]], **kwargs)
        catalog = {"journey": ("focused/journey", [checks.SAVE, checks.THEN, checks.SAVE, "--check"])}
        for verbose in ("0", "1"):
            logs = self.root / verbose
            logs.mkdir()
            with patch.dict(os.environ, CONFETTI_TEST_VERBOSE=verbose), patch.object(checks, "cases", return_value=catalog), \
                 patch.object(tempfile, "mkdtemp", return_value=str(logs)), patch.object(subprocess, "Popen", probe):
                code, body = self.cli("--jobs", "1", "--no-retry")
            self.assertEqual(code, 0, body)
            self.assertEqual(body.count("ObjectDB instances"), 1)
            self.assertIn("journey", body)
            row, = json.loads((logs / "summary.json").read_text())
            self.assertEqual(row["verbose"], verbose == "1")
            item, = row["warnings"]
            self.assertEqual(item["message"], warning)
            self.assertEqual(Path(item["log"]), logs / "journey/log.txt")
            self.assertTrue(Path(item["engine_log"]).exists())
            self.assertTrue((logs / "journey/log-2.txt").exists())
        self.assertTrue(checks.errors("ERROR: ObjectDB reported an invalid object"))

    def test_restart_reuses_save_but_retry_stays_failed_and_isolated(self):
        homes = []
        def fake(exe, args, home, log, limit, cwd):
            homes.append(home)
            save = home / "save"
            if "--check" in args:
                self.assertTrue(save.is_dir())
            else:
                self.assertFalse(save.exists())
                save.mkdir()
            body = "FOCUSED journey PASS: 1 checks, 0 failures"
            if len(homes) == 4:
                body += "\nWARNING: ObjectDB instances leaked at exit."
            return body, ["exit code 2"] if len(homes) == 2 else []
        catalog = {"journey": ("focused/journey", [checks.SAVE, checks.THEN, checks.SAVE, "--check"])}
        logs = self.root / "logs"
        with patch.object(checks, "engine", fake), patch.object(checks, "cases", return_value=catalog):
            code, body = self.cli("--logs", str(logs))
        self.assertEqual(code, 1)
        self.assertIn("UNSTEADY", body)
        self.assertEqual(homes, [logs/"journey"] * 2 + [logs/"again/journey"] * 2)
        row, = json.loads((logs / "summary.json").read_text())
        self.assertTrue(row["broken"])
        self.assertFalse(row["retry"]["broken"])
        self.assertIn("ObjectDB", body)
        self.assertFalse(row["warnings"])
        self.assertEqual(Path(row["retry"]["warnings"][0]["log"]), logs / "again/journey/log-2.txt")

    def test_release_rejects_partial_retried_and_duplicate_receipts(self):
        names = ["journey", *checks.LONG]
        good = [{"label": name, "broken": []} for name in names]
        logs = self.root / "checks"
        logs.mkdir()
        with patch.object(release, "run", return_value="") as call, patch.object(release, "cases", return_value=names):
            for rows in (good[:-1], good[1:], good + good[:1], good[1:] + good[1:2],
                         [dict(good[0], retry={}), *good[1:]], [dict(good[0], broken=["bad"]), *good[1:]]):
                (logs / "summary.json").write_text(json.dumps(rows))
                with self.assertRaises(SystemExit):
                    release.regressions(self.root, self.root, exhaustive=True)
            (logs / "summary.json").write_text(json.dumps(good))
            actual = release.regressions(self.root, self.root, exhaustive=True, jobs=2, cpu_percent=9)
            self.assertEqual(actual, {"ordinary": 1, "long": sorted(checks.LONG)})
            self.assertIn("--all", call.call_args.args)
            self.assertIn("--no-retry", call.call_args.args)
            self.assertNotIn("--only", call.call_args.args)
            self.assertEqual(call.call_args.args[-4:], ("--jobs", 2, "--cpu-percent", 9))
            self.assertTrue(call.call_args.kwargs["stream"])
            self.assertIsNone(call.call_args.kwargs.get("env"))

    def test_release_requires_fresh_and_resumed_game_after_startup(self):
        source = self.root / "source"
        scripts = source / "scripts"
        scripts.mkdir(parents=True)
        exe = self.root / "game with spaces.exe"
        exe.write_bytes(b"stub")
        (scripts / "check_windows_package.py").write_text("print('package checked')")
        play = scripts / "verify_windows_game.py"
        log = self.root / "windows-game.txt"
        before = self.root / "started"
        def startup(game, work, *, jobs=None):
            self.assertEqual((game, work), (exe, self.root))
            before.touch()
        good = "PACK PASS fresh\nPACK PASS resume\nPASS Windows game, fresh and resumed"
        with patch.object(release, "startup", startup), contextlib.redirect_stdout(io.StringIO()):
            release.verify_export(source, self.root, exe, False)
            self.assertTrue(before.exists())
            self.assertFalse(log.exists())
            for output, code in ((good, 0), (good, 1), ("", 0), (good.split("\n", 1)[1], 0),
                                 (good.replace("PACK PASS resume", ""), 0), (good.rsplit("\n", 1)[0], 0),
                                 ("SCRIPT ERROR: failed\n" + good, 0), ("PACK FAIL assertion\n" + good, 0)):
                before.unlink()
                play.write_text(f"""import sys
from pathlib import Path
assert sys.argv[1:] == [{str(exe)!r}] and Path({str(before)!r}).exists()
print({output!r})
sys.exit({code})
""")
                if code == 0 and output == good:
                    release.verify_export(source, self.root, exe, True)
                else:
                    with self.assertRaises(SystemExit):
                        release.verify_export(source, self.root, exe, True)
                self.assertEqual(log.read_text().strip(), output)

    def test_packaged_startup_workers_share_the_budget_and_keep_private_profiles(self):
        modes = ("campaign", "factory", "boss", "practice")
        exe = self.root / "dist" / "game with spaces.exe"
        exe.parent.mkdir()
        exe.write_bytes(b"original game")
        adjacent = exe.parent / "override.cfg"
        adjacent.write_text("do not use or change")

        def launch(command, *, stdout, env, cwd, **kwargs):
            home = Path(stdout.name).parent
            name = home.name
            save, log = home / "save", home / "startup.godot.log"
            flags = [] if name == "campaign" else [f"--{name}-playtest"]
            if name == "practice":
                flags = ["--boss-maxed"]
            game = Path(command[0])
            self.assertNotEqual(cwd, exe.parent)
            self.assertEqual(game, cwd / exe.name)
            self.assertFalse(game.samefile(exe))
            self.assertEqual(game.read_bytes(), exe.read_bytes())
            driver, override = cwd / "Startup.gd", cwd / "override.cfg"
            self.assertEqual(set(cwd.iterdir()), {game, driver, override})
            self.assertEqual(override.read_text(), f'[autoload]\nStartupSmoke="{driver.as_posix()}"\n')
            self.assertEqual(driver.read_text(), release.STARTUP_DRIVER)
            for path in (game, driver, override):
                self.assertFalse(path.stat().st_mode & 0o222)
            self.assertEqual(command, [str(game), "--headless", "--audio-driver", "Dummy", "--log-file", str(log),
                                       "--verbose", "--", "--save-dir=" + save.as_posix(),
                                       "--collection-06", *flags])
            self.assertEqual(Path(stdout.name), work / name / "startup.txt")
            self.assertEqual((env["APPDATA"], env["LOCALAPPDATA"]), (str(home / "appdata"), str(home / "local")))
            self.assertFalse(save.exists())
            if name != "practice":
                save.mkdir()
            scene = "Loading resource: res://.godot/exported/123/export-abc-"
            proof = f"STARTUP PASS {name} 400 frames, mixer drained\n"
            stdout.write((scene + "main.scn\n" + proof).encode())
            if flags:
                track = "valley" if name == "factory" else "boss_phase1"
                log.write_text(scene + f"factory_host.scn\nLoading resource: res://assets/audio/room_music/{track}.ogg\n" + proof)

            def wait(limit):
                self.assertEqual(limit, 90)
                if name in modes[:workers]:
                    together.wait()
                finished[name] = threading.get_ident()
                return 0
            return SimpleNamespace(wait=wait)

        for jobs, workers in ((None, 3), (1, 1), (2, 2), (8, 4)):
            work = self.root / str(jobs)
            work.mkdir()
            together = threading.Barrier(workers, timeout=5)
            finished = {}
            with self.subTest(jobs=jobs), patch.object(sys, "platform", "win32"), \
                 patch.object(subprocess, "Popen", launch), patch.object(release, "run", return_value=""), \
                 patch.object(release.shutil, "copyfile", wraps=release.shutil.copyfile) as copy, \
                 contextlib.redirect_stdout(io.StringIO()):
                release.verify_export(self.root, work, exe, False, jobs=jobs)
                copy.assert_called_once()
                self.assertFalse(copy.call_args.args[1].parent.exists())
                self.assertEqual(exe.read_bytes(), b"original game")
                self.assertEqual(adjacent.read_text(), "do not use or change")
                self.assertCountEqual(finished, modes)
                self.assertEqual(len(set(finished.values())), workers)
                if jobs == 1:
                    self.assertEqual(tuple(finished), modes)
        self.budget.assert_not_called()

    def test_packaged_startup_reports_failures_in_mode_order_and_blocks_playthrough(self):
        boss = threading.Event()

        def fail(exe, args, home, log, limit, cwd):
            if home.name == "campaign":
                self.assertTrue(boss.wait(5))  # Factory fails first, freeing its worker for boss.
                return "", [f"did not finish in {limit} s"]
            if home.name == "factory":
                raise OSError("factory launch failed")
            boss.set()
            return "", ["exit code 1"]

        exe = self.root / "test.exe"
        exe.write_bytes(b"game")
        with patch.object(release, "engine", fail), patch.object(release, "run", return_value="") as run, \
             contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(SystemExit, r"(?s)campaign.*did not finish in 90 s"):
                release.verify_export(self.root, self.root, exe, True, jobs=2)
        run.assert_called_once_with(sys.executable, "scripts/check_windows_package.py", exe, cwd=self.root)

    def test_startup_launch_error_drains_submitted_work_and_stops_serial_runs(self):
        for jobs, starts in ((1, 1), (2, 4)):
            work = self.root / str(jobs)
            work.mkdir()
            (work / "test.exe").write_bytes(b"game")
            with self.subTest(jobs=jobs), patch.object(release, "engine", side_effect=OSError("launch failed")) as engine:
                with self.assertRaisesRegex(OSError, "launch failed"):
                    release.startup(work / "test.exe", work, jobs=jobs)
                self.assertEqual(engine.call_count, starts)
                self.assertFalse(engine.call_args.args[0].parent.exists())

    def test_startup_rejects_a_different_copy_before_launch(self):
        exe = self.root / "test.exe"
        exe.write_bytes(b"game")
        with patch.object(release.shutil, "copyfile", side_effect=lambda src, dst: dst.write_bytes(b"oops")), \
             patch.object(release, "engine") as engine, self.assertRaisesRegex(SystemExit, "differs from input"):
            release.startup(exe, self.root, jobs=3)
        engine.assert_not_called()

    def test_startup_confirmation_cannot_hide_a_timeout_failed_exit_or_resource_leak(self):
        exe = self.root / "test.exe"
        exe.write_bytes(b"game")
        proof = ("Loading resource: res://.godot/exported/123/export-abc-main.scn\n"
                 "STARTUP PASS campaign 400 frames, mixer drained\n")
        leak = "ERROR: 2 resources still in use at exit."
        for mode, error in (("timeout", "did not finish in 90 s"), ("exit", "exit code 1"), ("leak", leak)):
            work = self.root / mode
            work.mkdir()
            process = Mock(pid=123)
            process.wait.side_effect = ([subprocess.TimeoutExpired("game", 90), 0] if mode == "timeout"
                                        else [int(mode == "exit")])

            def launch(command, *, stdout, **kwargs):
                home = Path(stdout.name).parent
                (home / "save").mkdir()
                stdout.write(proof.encode())
                if mode == "leak":
                    (home / "startup.godot.log").write_text(leak)
                return process

            with self.subTest(mode=mode), patch.object(subprocess, "Popen", side_effect=launch) as start, \
                 patch.object(subprocess, "run") as kill, self.assertRaisesRegex(SystemExit, error):
                release.startup(exe, work, jobs=1)
            start.assert_called_once()
            self.assertEqual(process.wait.call_args_list[0].args, (90,))
            if mode == "timeout":
                if os.name == "nt":
                    kill.assert_called_once_with(["taskkill", "/PID", "123", "/T", "/F"], capture_output=True)
                else:
                    process.kill.assert_called_once()
                process.wait.assert_called_with(10)

    def test_startup_requires_scene_save_and_clean_output_in_every_mode(self):
        scene = "Loading resource: res://.godot/exported/123/export-abc-main.scn"
        def run(mode, error):
            folder = self.root / mode
            folder.mkdir()
            (folder / "test.exe").write_bytes(b"game")
            homes = set()
            def fake(exe, args, home, log, limit, cwd):
                self.assertNotIn(home, homes)
                homes.add(home)
                self.assertIn("--save-dir=" + (home / "save").as_posix(), args)
                self.assertIn("--collection-06", args)
                self.assertFalse((home / "save").exists())
                if mode != "nosave" and (home.name != "practice" or mode == "practice-save"):
                    (home / "save").mkdir()
                if mode == "missing":
                    return "Godot Engine", []
                if home.name == "boss" and mode == "bad":
                    return scene, ["Parse Error: broken resource"]
                track = "boss_phase1" if home.name in ("boss", "practice") and mode != "wrong-room" else "valley"
                confirmation = f"STARTUP PASS {home.name} 400 frames, mixer drained"
                if mode == "unconfirmed" and home.name == "factory":
                    confirmation = ""
                if mode == "wrong-mode" and home.name == "boss":
                    confirmation = confirmation.replace("boss", "factory")
                if mode == "early":
                    confirmation = confirmation.replace("400", "399")
                if mode == "conflict":
                    confirmation += "\nSTARTUP FAIL audio restarted"
                if mode == "changed" and home.name == "boss":
                    (folder / "test.exe").write_bytes(b"changed during launch")
                return (scene + "\n" + scene.replace("-main.scn", "-factory_host.scn") +
                        f"\nLoading resource: res://assets/audio/room_music/{track}.ogg\n{confirmation}"), []
            expected = self.assertRaisesRegex(SystemExit, error) if error else contextlib.nullcontext()
            with patch.object(release, "engine", fake), expected:
                release.startup(folder / "test.exe", folder, jobs=2)
            self.assertEqual(homes, {folder / name for name in ("campaign", "factory", "boss", "practice")})
        for mode, error in (("missing", "campaign did not load the packaged main scene"),
                            ("nosave", "campaign did not open its disposable save"),
                            ("practice-save", "practice opened a campaign save"),
                            ("bad", "Parse Error: broken resource"), ("wrong-room", "boss did not reach its own room"),
                            ("unconfirmed", "factory did not confirm"), ("wrong-mode", "boss did not confirm"),
                            ("early", "campaign did not confirm"), ("conflict", "campaign did not confirm"),
                            ("changed", "EXE changed during startup"),
                            ("good", None)):
            with self.subTest(mode=mode):
                run(mode, error)

    def test_default_beta_budget_failure_stops_before_preflight(self):
        self.budget.side_effect = SystemExit("budget unavailable")
        with patch.object(release, "run") as run, patch.object(release, "build") as build:
            with self.assertRaisesRegex(SystemExit, "budget unavailable"):
                release.main(["beta", "0.0.0-beta.1", "--dry-run"])
        self.budget.assert_called_once_with(15)
        run.assert_not_called()
        build.assert_not_called()

    def test_dry_run_and_local_recheck_never_fetch_or_publish(self):
        calls = []
        def local(*args, **kwargs):
            calls.append(args[:2])
            self.assertIn(args[:2], (("git", "status"), ("git", "for-each-ref"), ("git", "commit-tree")))
            return "origin/beta" if args[1] == "for-each-ref" else ""
        pack = self.root / "game.zip"
        version = "0.0.0-beta.1"
        with patch.object(release, "run", local), patch.object(release, "private_text"), \
             patch.object(release, "build", return_value=(self.root, pack, "digest")) as build, \
             patch.object(release, "tested_zip", return_value=("commit", "digest")) as verify, \
             contextlib.redirect_stdout(io.StringIO()):
            release.main(["beta", version, "--dry-run", "--cpu-percent", "9", "--jobs", "2"])
            self.budget.assert_called_once_with(9)
            release.main(["beta", version, "--from-zip", str(pack)])
            self.budget.assert_called_once_with(9)
            build.assert_called_once_with("", version, True, jobs=2, cpu_percent=9, exhaustive=False)
            verify.assert_called_once_with(pack, version, "origin/beta", exhaustive=False)
        self.assertEqual(calls.count(("git", "for-each-ref")), 2)

    def test_offline_zip_contents_and_provenance(self):
        fonts = self.root / "ui/fonts"
        fonts.mkdir(parents=True)
        notice = fonts / "Test-OFL.txt"
        notice.write_bytes(b"verbatim\r\n")
        (fonts / "internal.txt").write_text("private")
        exe = self.root / "game.exe"
        exe.write_bytes(b"test")
        pack = self.root / "game.zip"
        digest = hashlib.sha256(b"test").hexdigest().upper()
        version = "0.0.0-beta.1"
        info = dict(version=version, commit="a"*40, revision="b"*40, tested=True, sha256=digest,
                    coverage=dict(ordinary=1, long=sorted(checks.LONG)))
        def git(*args):
            self.assertEqual(args[0], "git")
            self.assertNotIn(args[1], ("fetch", "push"))
            if args[1] == "for-each-ref":
                return "origin/beta"
            return {"HEAD": "b"*40, "origin/beta": "parent", "a"*40: "parent",
                    "c"*40: "parent", "c"*40 + "^{tree}": "other-tree"}.get(args[-1], "tree")
        with patch.object(release, "ROOT", self.root), patch.object(release, "run", git), \
             patch.object(release, "cases", return_value={"journey", *checks.LONG}):
            parent = release.release_parent(True)
            release.player_zip(pack, self.root, exe, info)
            self.assertEqual(release.tested_zip(pack, version, parent, exhaustive=True), ("a"*40, digest))
            with zipfile.ZipFile(pack) as z:
                self.assertEqual(len(z.namelist()), 4)
                launcher = z.read("ConfettiAfterparty/Play-Proprietor-Maxed.cmd")
                self.assertIn(b'"%~dp0ConfettiAfterparty.exe" -- --boss-maxed\r\n', launcher)
                self.assertNotIn(b"--save-dir", launcher)
                self.assertEqual(z.read("ConfettiAfterparty/licenses/Test-OFL.txt"), notice.read_bytes())
            with self.assertRaises(SystemExit):
                release.tested_zip(pack, version, "advanced", exhaustive=True)
            with zipfile.ZipFile(pack, "a") as z:
                z.writestr("ConfettiAfterparty/private.log", b"private")
            with self.assertRaises(SystemExit):
                release.tested_zip(pack, version, parent, exhaustive=True)
            for change in (dict(tested=False), dict(version="wrong"), dict(revision="stale"),
                           dict(sha256="corrupt"), dict(coverage={}), dict(commit="bad"), dict(commit="c"*40)):
                release.player_zip(pack, self.root, exe, {**info, **change})
                with self.assertRaises(SystemExit):
                    release.tested_zip(pack, version, parent, exhaustive=True)


if __name__ == "__main__":
    unittest.main(verbosity=2)
