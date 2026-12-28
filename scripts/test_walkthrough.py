"""Compare the walkthrough consumers with verify/driver.gd without running the game."""
import json
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parent
DRIVER = (SCRIPTS.parent / "verify/driver.gd").read_text(encoding="utf-8")
VERIFY = (SCRIPTS / "verify.ps1").read_text(encoding="utf-8")
HOTEL = runpy.run_path(str(SCRIPTS / "private-hotel-run.py"))
SHELL = shutil.which("pwsh") or shutil.which("powershell")


def route(name):
    return DRIVER.split(f"\nfunc {name}(", 1)[1].split("\nfunc ", 1)[0]


def shots(body):
    calls = re.findall(r'(?m)^\s*(?:if not )?await (?:shot|cut_mouth_shot|doorway_shots)\((.*)\)', body)
    return [name for call in calls for name in re.findall(r'"([^"]+)"', call)]


PACKED = dict(re.findall(r'"(packed-[^"]+)":\s+await (\w+)\(\)', route("run")))


class WalkthroughTests(unittest.TestCase):
    def test_private_chapters_follow_the_full_route(self):
        # The lobby-only preview exits before the hotel walkthrough continues.
        full = re.sub(r"(?m)^\tif lobby_only:\n(?:\t\t.*\n)+", "", route("walkthrough_route"))
        interrupted, completed = shots(route("reopen_unload"))
        expected = {
            "fresh": shots(full), "reopen": shots(route("reopened")),
            "interrupt": [interrupted], "finish-unload": [completed], "paid-reopen": [],
        }
        self.assertEqual(list(HOTEL["PHASES"].items()), list(expected.items()))

    def test_lobby_clear_survives_reopen(self):
        check = HOTEL["check_progress"]
        proof = dict(status="pass", milestones=dict(full_clear=True),
                     snapshot=dict(room_cleared=[True, False], remaining=[0, 100]))
        check("fresh", proof)
        proof["milestones"].clear()
        with self.assertRaises(RuntimeError):
            check("fresh", proof)
        check("reopen", proof)
        proof["snapshot"]["room_cleared"][0] = False
        with self.assertRaises(RuntimeError):
            check("reopen", proof)

    def test_visual_checkpoints(self):
        packed, hotel = re.findall(r"\$images = (.*?)\n +foreach \(\$image in \$images\)", VERIFY, re.S)
        self.assertCountEqual(re.findall(r"'([^']+)'", hotel), sum(HOTEL["PHASES"].values(), []))
        required = shots("".join(route(name) for name in PACKED.values()))
        self.assertCountEqual(re.findall(r"'([^'{}]+)'", packed), required)
        self.assertNotRegex(VERIFY, r"room-\d+-(?:before|after)\.png")

    def test_packed_phases(self):
        table = VERIFY.split("$packedPhases =", 1)[1].split("\nfunction ", 1)[0]
        self.assertTrue(PACKED)
        self.assertEqual(re.findall(r"'(packed-[^']+)'", table), list(PACKED))
        expected = []
        for phase, name in PACKED.items():
            body = route(name)
            save = "staged-save" if "marks.staged =" in body else "walk-save"
            last = re.findall(r'packed_mark\("([^"]+)"\)', body)[-1]
            expected.append((phase, save, last))
        self.assertEqual(re.findall(r"'(packed-[^']+)'\s*=\s*@\{\s*Save\s*=\s*'([^']+)';"
                                    r"\s*Milestone\s*=\s*'([^']+)'", table), expected)
        guide = (SCRIPTS.parent / "docs/packed-pile.md").read_text(encoding="utf-8")
        self.assertEqual(re.findall(r"\| `(packed-[^`]+)` \| `([^`]+)`", guide),
                         [(phase, save) for phase, save, _ in expected])

    @unittest.skipUnless(SHELL, "PowerShell required to exercise the receipt checks")
    def test_staged_full_clear_requires_progress_and_reward(self):
        phase, = [key for key, name in PACKED.items() if "marks.staged =" in route(name)]
        last = re.findall(r'packed_mark\("([^"]+)"\)', route(PACKED[phase]))[-1]
        marks = dict(staged=dict(staged=True, kept_packed_ids=7), staged_sweep=dict(taken=7),
                     pacing=[dict(milestone=last)])
        state = dict(packed_live=0, remaining=[0, 0], room_cleared=[True, True], cash=350)
        cases = {
            "valid": (marks, state),
            "partial": (dict(marks, staged_sweep=dict(taken=6)), state),
            "missing": (dict(marks, pacing=[]), state),
            "live": (marks, dict(state, packed_live=1)),
            "loose": (marks, dict(state, remaining=[0, 1])),
            "uncleared": (marks, dict(state, room_cleared=[True, False])),
            "unpaid": (marks, dict(state, cash=0)),
            "double": (marks, dict(state, cash=700)),
        }
        # Load only the phase table and validator. The top-level script runs Godot.
        table = re.search(r"(?ms)^\$packedPhases = .*?^}", VERIFY)[0]
        check = re.search(r"(?ms)^function Assert-WalkResult\(.*?^}", VERIFY)[0]
        command = f"""$ErrorActionPreference = 'Stop'
{table}
{check}
foreach ($case in Get-ChildItem -Directory) {{
    try {{ Assert-WalkResult $case.FullName '{phase}' }} catch {{ continue }}
    $case.Name
}}"""
        with tempfile.TemporaryDirectory() as folder:
            for name, (milestones, snapshot) in cases.items():
                path = Path(folder) / name
                path.mkdir()
                result = dict(status="pass", milestones=milestones, snapshot=snapshot)
                (path / f"{phase}-result.json").write_text(json.dumps(result), encoding="utf-8")
            run = subprocess.run([SHELL, "-NoProfile", "-NonInteractive", "-Command", command],
                                 cwd=folder, text=True, capture_output=True, timeout=30)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertEqual(run.stdout.splitlines(), ["valid"])


if __name__ == "__main__":
    unittest.main()
