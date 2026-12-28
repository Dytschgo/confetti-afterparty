"""Offline checks for private setup, scheduling and actual engine starts."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import threading
import unittest
from unittest.mock import patch

import check_all as checks


class RunnerDispatch(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="runner tests "))).resolve()
        self.enterContext(patch.object(checks, "TIMES", self.root / "times.json"))
        self.budget = self.enterContext(patch.object(checks.check_budget, "apply"))
        self.engine = self.enterContext(patch.object(checks, "engine"))

    def cli(self, catalog, *args, code=0):
        coverage = dict(selected=list(catalog), deferred={}, paths=[], base=None,
                        reasons={label: "selected" for label in catalog})
        output = io.StringIO()
        with patch.object(checks, "cases", return_value=catalog), \
                patch.object(checks, "full_coverage", return_value=coverage), contextlib.redirect_stdout(output):
            self.assertEqual(checks.main(args), code, output.getvalue())
        return output.getvalue()

    def test_whole_game_defaults_need_no_stage_or_explicit_from(self):
        for index, tail in enumerate(([], ["--to=3"], ["--from=0"], ["--from=0", "--to=3"])):
            label = f"new_walk_{index}"
            options = [checks.SAVE, "--collection-06", *tail]
            self.engine.return_value = ("FOCUSED whole-game PASS: 9 checks, 0 failures", [])
            with self.subTest(tail=tail), patch.dict(checks.CASES["whole_game"], {label: options}):
                result = checks.run(label, "focused/whole_game", options, self.root, 30)
                self.assertFalse(result["broken"])
                args = self.engine.call_args.args[1]
                self.assertEqual(args[args.index("--") + 1:],
                                 ["--save-dir=" + (self.root / label / "save").as_posix(), "--collection-06", *tail])

    def test_new_manifest_options_stay_private_and_reach_the_fixture_unchanged(self):
        variants = {
            "whole_game": [["--from=5"], ["--from=5", "--to=7", "--new"], ["--from=4", "--from=5", "--to=7"],
                           ["--from=12", "--to=12"], ["--from=bad", "--to=8"], ["--from=-1", "--to=7"]],
            "moved_keys": [["--layout=mouse", "--to=3"], ["--layout=unknown", "--from=1", "--to=3"]],
            "watch_list": [[], ["--place="], ["--place=-1"], ["--place=12"], ["--place=9", "--place=8"]],
            "delivery_saves": [[], ["--place=11"], ["--place=9", "--other"]],
            "parking": [[], ["--place=1"], ["--place=unknown"]],
            "quits": [["--menu=hall"], ["--menu=unknown", "--run=1"]],
            "damaged_settings": [[], ["--part=1/3", "--other"]],
            "room_changes": [[], ["--pair=unknown"]],
            "quick_changes": [[], ["--rooms=9,6", "--other"]],
            "door_save": [["--new"]],
            "card_breaks": [["--way=hall_ocean", "--do=close", "--at=0"]],
        }
        self.engine.return_value = ("", ["stop after dispatch"])
        for name, trials in variants.items():
            for index, tail in enumerate(trials):
                label = f"variant_{name}_{index}"
                options = [checks.SAVE, "--collection-06", *tail]
                with self.subTest(name=name, tail=tail), patch.dict(checks.CASES[name], {label: options}):
                    checks.run(label, f"focused/{name}", options, self.root, 30)
                    args = self.engine.call_args.args[1]
                    self.assertEqual(args[args.index("--") + 1:],
                                     ["--save-dir=" + (self.root / label / "save").as_posix(), *options[1:]])

    def test_listing_prioritizes_untimed_walks_without_inventing_measurements(self):
        catalog = {name: ("focused/" + name, [checks.SAVE])
                   for name in ("whole_game_direct", "new_case", "measured", "zero")}
        checks.TIMES.write_text(json.dumps({"measured": 55, "zero": 0}))
        for mode in ("--full", "--all"):
            body = self.cli(catalog, mode, "--list")
            rows = [line.split()[:3] for line in body.splitlines() if " s  " in line]
            self.assertEqual(rows, [["unknown", "s", "whole_game_direct"], ["55.0", "s", "measured"],
                                    ["unknown", "s", "new_case"], ["0.0", "s", "zero"]])
            self.assertIn("55 s of known work, 2 untimed", body)
        self.engine.assert_not_called()
        self.budget.assert_not_called()

    def test_full_receipt_counts_actual_starts_and_keeps_restarts_private(self):
        first, second = "card_hall_ocean_close7", "card_hall_ocean_close4"
        catalog = {name: ("focused/card_breaks", checks.CASES["card_breaks"][name]) for name in (first, second)}
        logs = self.root / "logs"

        def launch(exe, args, home, log, limit, cwd):
            if "--import" in args:
                self.assertFalse(any(a.startswith("--field-basis=") for a in args))
                return "Godot Engine", []
            self.assertTrue(self.basis(args).is_dir())
            self.assertEqual(self.basis(args).parent, home.parent)
            self.assertIn("--save-dir=" + (home / "save").as_posix(), args)
            restarted = "--do=check" in args
            self.assertEqual(any(arg.startswith("--stage-base=") for arg in args), not restarted)
            self.assertEqual((home / "save").exists(), restarted)
            if home.name == second:
                return "", ["failed before restart"]
            if restarted:
                self.assertEqual(log, logs / first / "log-2.txt")
                return "FOCUSED card-breaks PASS: 17 checks, 0 failures", []
            (home / "save").mkdir()
            return "FOCUSED card-breaks PASS: closed the window on the way hall_ocean", []

        self.engine.side_effect = launch
        self.cli(catalog, "--full", "--import", "--jobs", "2", "--cpu-percent", "8", "--logs", str(logs), code=1)
        self.budget.assert_called_once_with(8)
        rows = json.loads((logs / "summary.json").read_text())
        self.assertEqual({r["label"]: r["process_starts"] for r in rows}, {first: 2, second: 1})
        self.assertEqual([r["label"] for r in rows if r["broken"]], [second])
        receipt = json.loads((logs / "coverage.json").read_text())
        self.assertEqual((receipt["jobs"], receipt["cpu_percent"]), (2, 8))
        self.assertEqual(receipt["process_starts"], self.engine.call_count)
        self.assertEqual(self.engine.call_count, 4)
        paths = {self.basis(call.args[1]) for call in self.engine.call_args_list[1:]}
        self.assertEqual(len(paths), 1)
        self.assertFalse(paths.pop().exists())

    def basis(self, args):
        flag, = [arg for arg in args if arg.startswith("--field-basis=")]
        self.assertGreater(args.index(flag), args.index("--"))
        path = flag.split("=", 1)[1]
        self.assertTrue(Path(path).is_absolute())
        self.assertEqual(Path(path).as_posix(), path)
        return Path(path)

    def test_field_basis_lives_for_one_full_run_across_workers_even_with_kept_logs(self):
        catalog = {"whole_game": ("focused/whole_game", checks.CASES["whole_game"]["whole_game"]),
                   "journey": ("focused/journey", [checks.SAVE])}
        together = threading.Barrier(2, timeout=10)

        def launch(exe, args, home, log, limit, cwd):
            directory = self.basis(args)
            self.assertEqual(directory.parent, home.parent)
            self.assertNotEqual(directory, home)
            (directory / home.name).touch()
            together.wait()
            self.assertEqual({p.name for p in directory.iterdir()}, set(catalog))
            return f"FOCUSED {home.name.replace('_', '-')} PASS: 1 checks, 0 failures", []

        self.engine.side_effect = launch
        paths = set()
        for i in range(2):
            self.engine.reset_mock()
            logs = self.root / f"full {i}"
            self.cli(catalog, "--full", "--jobs", "2", "--logs", str(logs))
            directory, = {self.basis(c.args[1]) for c in self.engine.call_args_list}
            self.assertNotIn(directory, paths)
            self.assertFalse(directory.exists())
            paths.add(directory)
            receipt = json.loads((logs / "coverage.json").read_text())
            self.assertEqual(receipt["process_starts"], 2)
            self.assertEqual(receipt["cpu_percent"], checks.check_budget.DEFAULT_CPU_PERCENT)
            self.assertEqual(receipt["selected"], ["whole_game", "journey"])
            self.assertEqual(catalog["whole_game"][1], [checks.SAVE, "--collection-06", "--from=0", "--to=11"])

    def test_field_report_counts_only_published_columns_in_the_fresh_directory(self):
        logs = self.root / "logs"
        prior = logs / ".field-basis-existing"

        def launch(exe, args, home, log, limit, cwd):
            if "--import" in args:
                prior.mkdir()
                (prior / "columns").write_bytes(b"untouched")
                return "Godot Engine", []
            basis = self.basis(args)
            self.assertEqual(basis.parent, logs)
            self.assertNotEqual(basis, prior)
            for key, filename, data in (("a", "columns", b"abc"), ("b", "columns", b"defgh"),
                                        ("c", "writing", b"unfinished")):
                entry = basis / (key * 64)
                entry.mkdir()
                (entry / filename).write_bytes(data)
            (basis / "columns").write_bytes(b"unrelated")
            return "FOCUSED journey PASS: 1 checks, 0 failures", []

        self.engine.side_effect = launch
        body = self.cli({"journey": ("focused/journey", [checks.SAVE])}, "--full", "--import", "--logs", str(logs))
        self.assertEqual([line for line in body.splitlines() if "pristine field" in line],
                         ["Shared 2 pristine field recipes (8 bytes)."])
        self.assertEqual((prior / "columns").read_bytes(), b"untouched")
        self.assertFalse(self.basis(self.engine.call_args.args[1]).exists())

    def test_field_basis_is_cleaned_on_worker_exception(self):
        self.engine.side_effect = RuntimeError("worker stopped")
        with self.assertRaisesRegex(RuntimeError, "worker stopped"):
            self.cli({"journey": ("focused/journey", [checks.SAVE])}, "--full", "--logs", str(self.root / "logs"))
        self.assertFalse(self.basis(self.engine.call_args.args[1]).exists())

    def test_only_full_offers_deliveries_a_field_basis(self):
        catalog = {"deliveries": checks.cases()["deliveries"]}
        self.engine.return_value = ("FOCUSED deliveries PASS: 1 checks, 0 failures", [])
        for mode in (("--full",), ("--only", "deliveries"), ("--all",), ()):
            with self.subTest(mode=mode):
                self.engine.reset_mock()
                self.cli(catalog, *mode)
                self.engine.assert_called_once()
                args, home = self.engine.call_args.args[1:3]
                expected = ["--save-dir=" + (home / "save").as_posix()]
                if mode == ("--full",):
                    basis = self.basis(args)
                    self.assertEqual(basis.parent, home.parent)
                    expected.append("--field-basis=" + basis.as_posix())
                self.assertEqual(args[args.index("--") + 1:], expected)

    def test_strict_and_reference_scripts_keep_exact_arguments_even_in_full(self):
        catalog = {name: ("focused/" + name, [checks.SAVE]) for name in
                   ("first_sale", "short_press", "concurrent_save", "field_basis", "speed_same", "collection_maps")}
        catalog["skill_cleaning"] = ("focused/skill_cleaning", [checks.SAVE, "--collection-06"])
        catalog["connected_route_collection"] = ("focused/connected_route", [checks.SAVE, "--collection-06"])

        def launch(exe, args, home, log, limit, cwd):
            self.assertEqual(args[args.index("--") + 1:],
                             ["--save-dir=" + (home / "save").as_posix(), *catalog[home.name][1][1:]])
            if home.name == "connected_route_collection":
                return "FOCUSED connected-route-collection PASS: New Game, Ballroom door report", []
            return f"FOCUSED {home.name.replace('_', '-')} PASS: 1 checks, 0 failures", []

        self.engine.side_effect = launch
        self.assertIn("Shared 0 pristine field recipes (0 bytes).", self.cli(catalog, "--full"))
        self.assertEqual(self.engine.call_count, len(catalog))

    def test_no_basis_for_listing_other_modes_or_direct_economy_measurements(self):
        catalog = {"journey": ("focused/journey", [checks.SAVE])}
        self.engine.return_value = ("FOCUSED journey PASS: 1 checks, 0 failures", [])
        with patch.object(tempfile, "TemporaryDirectory") as temp:
            self.assertNotIn("pristine field", self.cli(catalog, "--full", "--list"))
            self.engine.assert_not_called()
            for args in ((), ("--all",), ("--only", "journey")):
                self.assertNotIn("pristine field", self.cli(catalog, *args))
                argv, home = self.engine.call_args.args[1:3]
                self.assertEqual(argv[argv.index("--") + 1:], ["--save-dir=" + (home / "save").as_posix()])
            self.engine.return_value = ("", ["stop after dispatch"])
            checks.run("economy_sp", "focused/economy_sp", [checks.SAVE, "--economy-measure"], self.root, 30)
            argv, home = self.engine.call_args.args[1:3]
            self.assertEqual(argv[argv.index("--") + 1:],
                             ["--save-dir=" + (home / "save").as_posix(), "--economy-measure"])
            temp.assert_not_called()


if __name__ == "__main__":
    unittest.main()
