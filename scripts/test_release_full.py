"""Offline beta checks using a stub planner, case results and executable."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch
import zipfile

import check_all as checks
import release


class FullBeta(unittest.TestCase):
    version = "0.0.0-beta.1"

    def setUp(self):
        self.work = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        self.logs = self.work / "checks"
        self.pack = self.work / "stub.zip"
        self.labels = ["options", "whole_game", "card_hall_ocean_close7", "compact_contract"]
        self.catalog = {name: (name, []) for name in [*self.labels, *checks.LONG, "controls"]}
        for name in ("card_hall_ocean_close7", "card_hall_ocean_close4"):  # One selected, one deferred.
            self.catalog[name] = ("focused/card_breaks", checks.CASES["card_breaks"][name])
        self.catalog["compact_contract"] = ("compact", [checks.SAVE, checks.THEN, checks.SAVE, checks.THEN, checks.SAVE])
        self.plan = self.selection(self.labels)
        self.rows = [dict(label=n, broken=[], process_starts=k) for n, k in zip(self.labels, (1, 1, 2, 3), strict=True)]
        self.receipt = dict(self.plan, paths=[], base=None, target_seconds=600, elapsed_seconds=42, overrun=False,
                            jobs=1, cpu_percent=9, process_starts=7)
        self.logs.mkdir()
        self.summary, self.coverage = self.logs / "summary.json", self.logs / "coverage.json"
        self.summary.write_text(json.dumps(self.rows))
        self.coverage.write_text(json.dumps(self.receipt))
        self.planner = Mock(return_value=self.plan)
        self.enterContext(patch.dict(sys.modules, full_plan=SimpleNamespace(build=self.planner)))
        self.enterContext(patch.object(release, "cases", return_value=self.catalog))
        self.run = self.enterContext(patch.object(release, "run", return_value=""))
        self.budget = self.enterContext(patch.object(checks.check_budget, "apply"))

    def selection(self, labels):
        return dict(selected=labels, deferred={n: "covered elsewhere" for n in self.catalog.keys() - set(labels)},
                    reasons={n: "private details" for n in labels})

    def audit(self):
        return release.regressions(self.work, self.work, jobs=1, cpu_percent=9)

    def test_windows_beta_defaults_and_overrides_apply_to_the_whole_command(self):
        with (patch.object(sys, "platform", "win32"), patch.object(release, "step"),
              patch.object(release, "private_text"), patch.object(release, "snapshot", return_value="commit"),
              patch.object(release, "build", return_value=(self.work, self.pack, "hash")) as build,
              patch.object(release, "tested_zip", return_value=("commit", "hash")) as verify):
            for args, jobs, cap in [([], 3, 15), (["--exhaustive"], 3, 15), (["--jobs", "1", "--cpu-percent", "8"], 1, 8),
                                    (["--exhaustive", "--jobs", "2"], 2, 15)]:
                self.budget.reset_mock()
                release.main(["beta", self.version, "--dry-run", *args])
                exhaustive = "--exhaustive" in args
                build.assert_called_with("commit", self.version, True, jobs=jobs, cpu_percent=cap, exhaustive=exhaustive)
                release.main(["beta", self.version, "--from-zip", str(self.pack), *args])
                verify.assert_called_with(self.pack, self.version, None, exhaustive=exhaustive)
                self.budget.assert_called_once_with(cap)

    def test_archive_baseline_uses_actual_routes_and_overrun_is_advisory(self):
        self.summary.write_text(json.dumps(self.rows[::-1]))
        self.coverage.write_text(json.dumps(dict(self.receipt, selected=self.labels[::-1], jobs=3, cpu_percent=15,
                                                 elapsed_seconds=601, overrun=True)))
        with (patch.object(sys, "platform", "win32"),
              patch.object(checks, "changed_paths", side_effect=AssertionError("unexpected Git diff"))):
            coverage = release.regressions(self.work, self.work)
        self.run.assert_called_once_with(sys.executable, "scripts/check_all.py", "--full", "--no-retry",
                                         "--logs", self.logs, "--jobs", 3, "--cpu-percent", 15, cwd=self.work, stream=True)
        self.planner.assert_called_once_with(self.catalog, paths=())
        self.assertEqual(coverage, dict(suite="full", selected_count=4, deferred_count=6,
            ordinary=3, long=["whole_game"],
            membership_sha256=hashlib.sha256("\n".join(sorted(self.labels)).encode()).hexdigest()))

    def test_invalid_plans_stop_before_launch(self):
        for bad in (None, {}, self.selection([]), self.selection(self.labels * 2), self.selection(["unknown"]),
                    dict(self.plan, reasons={}), dict(self.plan, deferred={}),
                    dict(self.plan, deferred=dict(self.plan["deferred"], controls=" "))):
            self.planner.return_value = bad
            with self.assertRaises(SystemExit):
                release.regressions(self.work, self.work)
        self.run.assert_not_called()

    def test_each_restart_must_match_even_when_the_receipts_agree(self):
        # Swap two counts without changing the total, then omit the last restart in both files.
        trials = [((2, 1, 1, 3), 7), ((1, 1, 2, 2), 6)]
        trials.extend(((n, 1, 2, 3), 7) for n in (None, 0, -1, True, 1.0, "1"))
        for counts, total in trials:
            rows = [dict(row, process_starts=n) for row, n in zip(self.rows, counts, strict=True)]
            if counts[0] is None:
                del rows[0]["process_starts"]
            with self.subTest(counts=counts), self.assertRaises(SystemExit):
                self.summary.write_text(json.dumps(rows))
                self.coverage.write_text(json.dumps(dict(self.receipt, process_starts=total)))
                self.audit()

    def test_budget_and_total_count_must_be_exact_integers_without_import(self):
        self.audit()
        self.assertEqual(self.run.call_args.args[-4:], ("--jobs", 1, "--cpu-percent", 9))
        for key, wrong in (("jobs", 2), ("cpu_percent", 15), ("process_starts", 8)):
            valid = self.receipt[key]
            for value in (wrong, 0, None, True, str(valid), float(valid)):
                data = self.receipt.copy()
                if value is None:
                    del data[key]
                else:
                    data[key] = value
                with self.subTest(key=key, value=value), self.assertRaises(SystemExit):
                    self.coverage.write_text(json.dumps(data))
                    self.audit()

    def test_both_receipts_must_match_the_clean_plan(self):
        summary, coverage = self.summary, self.coverage
        rows, receipt = self.rows, self.receipt
        summary.write_text(json.dumps(rows).replace('"broken": []', '"broken": ["failed"], "broken": []', 1))
        with self.assertRaises(SystemExit):
            self.audit()
        for bad in (rows[:-1], rows + [rows[0]], rows[1:] + [rows[1]], rows + [dict(rows[0], label="controls")],
                    [dict(rows[0], broken=["error"]), *rows[1:]], [dict(rows[0], retry=None), *rows[1:]],
                    [dict(label=self.labels[0]), *rows[1:]], [None, *rows[1:]], {}):
            summary.write_text(json.dumps(bad))
            with self.assertRaises(SystemExit):
                self.audit()
        for labels in (self.labels[:-1], ["controls", *self.labels[1:]], list(self.catalog)):
            other = [dict(label=n, broken=[], process_starts=1 + self.catalog[n][1].count(checks.THEN)) for n in labels]
            summary.write_text(json.dumps(other))
            coverage.write_text(json.dumps(dict(receipt, **self.selection(labels),
                                                process_starts=sum(r["process_starts"] for r in other))))
            with self.assertRaises(SystemExit):
                self.audit()
        summary.write_text(json.dumps(rows))
        coverage.unlink()
        with self.assertRaises(SystemExit):
            self.audit()
        for changes in (dict(selected=self.labels[:-1]), dict(selected=self.labels + self.labels[:1]),
                        dict(selected=self.labels[::-1]), dict(deferred={}), dict(reasons={}),
                        dict(deferred=dict(self.plan["deferred"], controls="stale explanation")),
                        dict(deferred=dict(self.plan["deferred"], options="twice")), dict(base="main"),
                        dict(paths=["private"]), dict(elapsed_seconds=-1), dict(elapsed_seconds=float("nan")),
                        dict(target_seconds=700), dict(overrun=True), dict(overrun=0)):
            with self.subTest(changes=changes), self.assertRaises(SystemExit):
                coverage.write_text(json.dumps(dict(receipt, **changes)))
                self.audit()

    def test_zip_requires_current_membership_and_the_requested_suite(self):
        coverage = self.audit()
        self.run.side_effect = lambda *args: "revision" if args[-1] == "HEAD" else "same"
        self.enterContext(patch.object(release, "ROOT", self.work))
        digest = hashlib.sha256(b"stub").hexdigest().upper()
        all_cases = dict(ordinary=len(self.catalog) - 5, long=sorted(checks.LONG))

        def verify(data, exhaustive=False, launcher=release.PRACTICE_CMD, **extra):
            info = dict(version=self.version, commit="a" * 40, revision="revision", tested=True, sha256=digest,
                        coverage=data, **extra)
            with zipfile.ZipFile(self.pack, "w") as z:
                z.writestr("ConfettiAfterparty/ConfettiAfterparty.exe", b"stub")
                z.writestr("ConfettiAfterparty/build.json", json.dumps(info))
                if launcher is not None:
                    z.writestr(release.PRACTICE_FILE, launcher)
            return release.tested_zip(self.pack, self.version, "parent", exhaustive=exhaustive)

        self.planner.return_value = self.selection(self.labels[::-1])
        self.assertEqual(verify(coverage), ("a" * 40, digest))
        for launcher in (None, b"ConfettiAfterparty.exe\r\n", release.PRACTICE_CMD + b"echo changed\r\n"):
            with self.subTest(launcher=launcher), self.assertRaisesRegex(SystemExit, "unexpected zip contents"):
                verify(coverage, launcher=launcher)
        for data in (all_cases, dict(coverage, suite="all"), dict(coverage, ordinary=0),
                     dict(coverage, long=sorted(checks.LONG)),
                     dict(coverage, membership_sha256="stale"), dict(coverage, selected_count=float(len(self.labels))),
                     dict(coverage, deferred_count=0), dict(coverage, paths=["private"])):
            with self.subTest(data=data), self.assertRaises(SystemExit):
                verify(data)
        with self.assertRaises(SystemExit):
            verify(coverage, log="private")
        with self.assertRaises(SystemExit):
            verify(coverage, exhaustive=True)
        self.planner.return_value = self.selection(["controls" if n == "options" else n for n in self.labels])
        with self.assertRaises(SystemExit):
            verify(coverage)
        with patch.dict(sys.modules, full_plan=None):
            with self.assertRaises(SystemExit):
                verify(coverage)
            self.assertEqual(verify(all_cases, exhaustive=True), ("a" * 40, digest))


if __name__ == "__main__":
    unittest.main()
