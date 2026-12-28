"""Tiny CPU-budget diagnostics. No engine, build or stress workload."""
import contextlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import check_budget


SCRIPTS = Path(__file__).resolve().parent


def report_job():
    """Independently read this process's immediate job while all ancestors are alive."""
    import ctypes as ct
    from ctypes.wintypes import BOOL, DWORD, HANDLE, LPDWORD, LPVOID

    class Members(ct.Structure):
        _fields_ = [("assigned", DWORD), ("count", DWORD), ("pids", ct.c_size_t * 256)]

    query = ct.WinDLL("kernel32", use_last_error=True).QueryInformationJobObject
    query.restype = BOOL
    query.argtypes = (HANDLE, ct.c_int, LPVOID, DWORD, LPDWORD)
    rate, members = (DWORD * 2)(), Members()
    for info, data in ((15, rate), (3, members)):  # CPU control and active process IDs
        if not query(None, info, ct.byref(data), ct.sizeof(data), None):
            raise ct.WinError(ct.get_last_error())
    print(json.dumps([os.getpid(), os.getppid(), list(rate), members.pids[:members.count]]), flush=True)


def console_child():
    report_job()
    # Like check_all inside a beta build, request the same cap again. A nested
    # job would hide the original CLI's PID from the grandchild.
    check_budget.apply(int(sys.argv[1]))
    subprocess.run([sys.executable, "-B", "-c", "from test_check_budget import report_job; report_job()"],
                   check=True, timeout=10)


class BudgetTests(unittest.TestCase):
    @unittest.skipUnless(sys.platform == "win32", "Windows job objects")
    def test_cli_child_and_grandchild_share_one_real_hard_cap(self):
        # Never assign the test runner (or its shell) to a job.
        for options, percent in (([], 15), (["--cpu-percent", "8"], 8)):
            with self.subTest(percent=percent):
                result = subprocess.run(
                    [sys.executable, "-B", "check_budget.py", *options, "--", sys.executable, "-B", "-c",
                     "from test_check_budget import console_child; console_child()", str(percent)],
                    cwd=SCRIPTS, capture_output=True, text=True, timeout=15)
                self.assertEqual(result.returncode, 0, result.stderr)
                child, grandchild = map(json.loads, result.stdout.splitlines())
                child_pid, cli_pid, rate, pids = child
                self.assertEqual(rate, [0x5, percent * 100])
                self.assertTrue({cli_pid, child_pid} <= set(pids))
                grandchild_pid, parent_pid, child_rate, child_pids = grandchild
                self.assertEqual(parent_pid, child_pid)
                self.assertEqual(child_rate, rate)
                self.assertTrue({cli_pid, child_pid, grandchild_pid} <= set(child_pids))

    def test_cap_failure_stops_before_starting_a_child(self):
        with patch.object(sys, "platform", "win32"), patch.object(subprocess, "run") as launch, \
             patch.object(check_budget, "_windows_cap", side_effect=OSError("assignment failed")):
            with self.assertRaisesRegex(SystemExit, "15% Windows CPU hard cap.*assignment failed"):
                check_budget.main(["--", "never-start"])
            launch.assert_not_called()

    def test_wrapper_validates_input_and_preserves_argv_and_exit_code(self):
        argv = ["path with spaces", "--cpu-percent", "50", "a&b", "--", ""]
        with patch.object(check_budget, "apply") as apply, patch.object(subprocess, "run") as launch, \
             contextlib.redirect_stderr(io.StringIO()):
            launch.return_value.returncode = 23
            bad_rates = [["--cpu-percent", n, "--", *argv] for n in ("0", "-1", "101", "1.5", "nan")]
            for args in ([], ["--"], ["command"], *bad_rates):
                with self.assertRaises(SystemExit) as error:
                    check_budget.main(args)
                self.assertEqual(error.exception.code, 2)
            apply.assert_not_called()
            launch.assert_not_called()
            for percent in (1, 100):
                self.assertEqual(check_budget.main(["--cpu-percent", str(percent), "--", *argv]), 23)
                apply.assert_called_with(percent)
                launch.assert_called_with(argv)

    def test_non_windows_reports_that_only_worker_limits_apply(self):
        message = io.StringIO()
        with patch.object(sys, "platform", "linux"), patch.object(check_budget, "_windows_cap") as cap, \
             contextlib.redirect_stderr(message):
            check_budget.apply()
        cap.assert_not_called()
        self.assertIn("no CPU cap", message.getvalue())

    @unittest.skipUnless(shutil.which("pwsh") and shutil.which("python"), "PowerShell gate requires Python")
    def test_gate_forwards_budget_import_and_status_to_stub(self):
        with tempfile.TemporaryDirectory() as folder:
            stub = Path(folder) / "scripts/check_all.py"
            stub.parent.mkdir()
            stub.write_text("import json, sys\nprint(json.dumps(sys.argv[1:]))\nsys.exit(17)\n")
            for options, expected in (([], ["--jobs", "1", "--cpu-percent", "15", "--import"]),
                                      (["-Jobs", "2", "-CpuPercent", "9", "-SkipImport"],
                                       ["--jobs", "2", "--cpu-percent", "9"])):
                result = subprocess.run(["pwsh", "-NoProfile", "-NonInteractive", "-File", SCRIPTS / "run_gates.ps1",
                                         "-Project", folder, "-Godot", sys.executable, *options],
                                        text=True, capture_output=True, timeout=10)
                self.assertEqual(result.returncode, 17, result.stderr)
                self.assertEqual(json.loads(result.stdout), ["--gates", *expected])


if __name__ == "__main__":
    unittest.main()
