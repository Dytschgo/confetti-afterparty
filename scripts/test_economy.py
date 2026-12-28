"""Offline receipt and command tests. The two focused cases exercise real game logic."""
import contextlib
import csv
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import check_all
import economy
import economy_capture as capture


def sp_fixture():
    # A small campaign with one forced pickup and a gated collection.
    model = dict(start=2, clear=1, finale_bonus=2, win=2, set_bonus=1, max_earned=20,
                 max_earned_applies_to="legacy_credit_only", max_spent=19, reset_price=50,
                 pair_level=1, actives=["spark"], passives=["glow"], works_total=100)
    prices = [dict(id="find", rank=1, cost=4, unlocks=[]),
              dict(id="spark", rank=1, cost=4, unlocks=["glow"]),
              dict(id="spark", rank=2, cost=11, unlocks=[])]
    goals = [dict(id="whole_tree", name="Whole tree", cost=19, steps=prices, ranks=dict(find=1, spark=2, glow=1)),
             dict(id="first", name="First", cost=4, steps=prices[:1], ranks=dict(find=1)),
             dict(id="second", name="Second", cost=8, steps=prices[:2], ranks=dict(find=1, spark=1, glow=1))]

    def event(source, key, optional=False, requires=()):
        return dict(key=key, name=key, source=source, sp=model[capture.AWARDS[source]],
                    units=1, optional=optional, requires=list(requires))

    def path(key, take):
        stages = []
        totals = dict.fromkeys(capture.AWARDS, 0)

        def stage(name, *awards):
            events = [e for e in awards if not e["optional"] or e["key"] in take]
            for e in events:
                totals[e["source"]] += e["sp"]
            stages.append(dict(id=name, name=name.title(), earned=sum(totals.values()), sources=totals.copy(), arcade_cash=0,
                               delta=sum(e["sp"] for e in events), events=events))

        stage("start", event("start", "grant"))
        stage("z", event("clear", "z"), event("set", "required"), event("game", "a", True))
        stage("a", event("clear", "end"), event("finale_bonus", "end"), event("set", "key", True),
              event("game", "b", True), event("game", "c", True, ["b"]), event("set", "part", True, ["b", "c"]))
        stage("works", *(event("quarter", f"q{i}") for i in range(3)), event("clear", "works"))
        stage("boss", event("clear", "victory"))
        pre = stages[-2]["earned"]
        works = [dict(percent=i*25, swept=i*25, spendable=pre-4+i, catch_up=4-i, at_detonation=pre)
                 for i in range(5)]
        reached = {g["id"]: next((s["id"] for s in stages if s["earned"] >= g["cost"]), None) for g in goals}
        return dict(id=key, name=key, description=key, stages=stages, works=works, sources=totals,
                    reached=reached, earned=sum(totals.values()), arcade_cash=0)

    return dict(schema_version=1, model=model, goals=goals, loadouts=[dict(cost=8, count=2), dict(cost=11, count=3)],
                paths=[path("middle", ["key", "a"]), path("completionist", ["key", "part", "a", "b", "c"]),
                       path("straight", [])])


def cash_fixture():
    tracks = [dict(id="vacuum", tiers=1, purchases=1, cost=10), dict(id="motor", tiers=1, purchases=2, cost=10)]
    tracks += [dict(id=k, tiers=1, purchases=1, cost=1) for k in ("luck", "tips")]

    def step(i, swept, purchases):
        key, room, size = [("z", 9, 10), ("a", 1, 10), ("works", 10, 100)][i-1]
        amount = (i-1)*10 + swept
        spent = [0, 10, 15, 22][purchases]
        extra = int(purchases == 3)
        return dict(id=key, name=key.title(), stage=i, room=room, size=size, swept=swept, pct=100*swept/size,
                    pieces=amount, sales=i+int(i == 3 and swept == 100)-int(not swept), base=amount,
                    tips=0, foil=0, earned=amount, spent=spent, net=amount-spent, purchases=purchases+2*extra,
                    levels=dict(vacuum=1, motor=extra, luck=extra, tips=extra), motor=(purchases-1)/2, rate=1.5,
                    halves={"motor": True} if purchases == 2 else {}, tunes=0,
                    pending=0, held=0, carry=0, capacity=100, cents_per_piece=100, foil_per_find=0,
                    next_motor_gate=dict(room=room, target=35, cleaned=0, label="Works 35%") if not swept else {},
                    maxed=purchases == 3)

    def receipt(row, pieces, item=None):
        bought = [dict(id=item, cost=10 if item == "vacuum" else 5, level=row["levels"][item],
                       half=row["purchases"] == 2, tunes=0)] if item else []
        if item and row["maxed"]:
            bought += [dict(id=k, cost=1, level=1, half=False, tunes=0) for k in ("luck", "tips")]
        return dict(row, sold=pieces, paid=pieces, sale_cents=100, pickup_luck=0, bought=bought)

    stages = [step(1, 10, 1), step(2, 10, 2), step(3, 100, 3)]
    events = [receipt(stages[0], 10, "vacuum"), receipt(stages[1], 10, "motor"),
              receipt(step(3, 35, 3), 35, "motor"), receipt(stages[-1], 65)]
    route = dict(id="route", label="Cheapest", cadence="At each sale", stages=stages,
                 events=events, minimum=step(3, 0, 2))
    grid = []
    for sweep in (35, 100):
        for luck, tips in [(0, 0), (0, 1), (1, 0), (1, 1)]:
            paid = luck + tips
            earned = 55 if sweep == 35 else [89, 92, 120][paid]
            grid.append(dict(swept=sweep, pct=sweep, luck=luck, tips=tips, luck_level=luck, tips_level=tips,
                             investment=paid, earned=earned, spent=20+paid, balance=earned-20-paid, purchases=3+paid,
                             other_complete=True, caps_reached=True, aids_affordable=sweep == 100 and paid > 0,
                             best=sweep == 100 and paid == 1))
    return dict(schema_version=1, currency="cash", equipment_cost=22, equipment_purchases=5, tracks=tracks,
                income_grid=grid,
                optional_costs=dict(reset=50, riptide=10, temper=20, tonic=30, second_try=40),
                excluded=dict(first_win_envelopes=0), assumptions=["Paper only"], routes=[route])


class EconomyMath(unittest.TestCase):
    def report(self, **options):
        return economy.build_report(sp_fixture(), cash_fixture(), {}, **options)

    def test_order_uses_doors_and_separates_first_attempt_from_retry(self):
        sp = self.report()["sp"]
        main, full = sp["lines"][:2]
        self.assertEqual([s["id"] for s in main["steps"]], ["start", "z", "a", "works", "boss"])
        self.assertEqual([s["id"] for s in sp["goals"]], ["first", "second", "full_tree"])
        self.assertEqual(main["reached"], dict(first="Z", second="Works 25%", full_tree=None))
        self.assertEqual(full["reached"]["full_tree"], "Works 100%")
        self.assertEqual([w["points"] for w in full["works"]], [15, 16, 17, 18, 19])
        self.assertEqual([w["catch_up"] for w in full["works"]], [4, 3, 2, 1, 0])
        self.assertEqual((main["pre_boss"], main["total"], full["total"]), (11, 12, 20))
        self.assertEqual(sum(s["points"] for s in sp["sources"]), 20)
        self.assertEqual(main["steps"][-1]["sources"]["forced_set"], 1)
        self.assertEqual(main["steps"][-1]["sources"]["set"], 0)
        self.assertEqual(sp["loadout_count"], 5)
        self.assertEqual([w["affordable_loadouts"] for w in main["works"]], [0, 2, 2, 2, 5])

    def test_feasible_sets_need_their_specific_games(self):
        sp = self.report(wins=2, sets=3)["sp"]
        self.assertEqual([(r["wins"], r["sets"]) for r in sp["mixes"] if r["sets"] == 3], [(2, 3), (3, 3)])
        self.assertEqual(sp["frontier"][-1], dict(sets=3, wins=3, pre_boss_wins=3))
        self.assertEqual(sp["frontier"][-2], dict(sets=2, wins=3, pre_boss_wins=None))
        custom = sp["lines"][-1]
        self.assertEqual((custom["wins"], custom["sets"], custom["total"]), (2, 3, 18))
        self.assertEqual(custom["steps"][1]["sources"]["game"], 0)
        self.assertEqual(self.report(wins=0)["sp"]["lines"][-1]["sets"], 2)
        for options in (dict(wins=1, sets=3), dict(wins=0, sets=0), dict(sets=4), dict(wins=4)):
            with self.assertRaisesRegex(ValueError, "infeasible"):
                self.report(**options)

    def test_reward_changes_replay_stamps_and_keep_measured_totals(self):
        lines = self.report(path="straight", rewards={"start": 4, "finale_bonus": 0})["sp"]["lines"]
        self.assertEqual((lines[0]["total"], lines[-1]["total"]), (12, 12))
        self.assertEqual((lines[-1]["reached"]["first"], lines[-1]["baseline_id"]), ("Start", "main"))
        edited = self.report(rewards=dict(clear=0, win=10, set_bonus=0))["sp"]["lines"][-1]
        self.assertEqual(edited["total"], 34)  # Fresh stamp projections are not capped by migration rules.
        self.assertTrue(all(w["catch_up"] == 0 for w in edited["works"]))
        self.assertEqual(edited["frontier"][-1]["wins"], 2)

    def test_installments_round_individually_and_stop_at_first_missed_buy(self):
        cash = self.report(track="motor", price_percent=110)["cash"]
        line = cash["lines"][-1]
        self.assertEqual((line["cost"], line["balance"], line["margin"]), (24, 96, 96))
        self.assertEqual((line["minimum"]["balance"], line["complete_at"]), (4, "Works 35%"))
        self.assertEqual([w["pct"] for w in line["works"]], [0, 35, 100])
        blocked = self.report(price_percent=110)["cash"]["lines"][-1]
        self.assertIn("vacuum short by $1", blocked["first_infeasible"])
        self.assertEqual((blocked["steps"], blocked["spent"], blocked["balance"]), ([], 0, 10))
        self.assertIsNone(blocked["minimum"])
        self.assertIsNone(blocked["complete_at"])
        self.assertGreater(blocked["margin"], 0)
        self.assertEqual(cash["lines"][0]["cost"], 22)

    def test_equipment_state_carries_into_works_and_fixed_route_projections(self):
        cash = self.report(track="motor", price_percent=100)["cash"]
        for line in cash["lines"]:
            for step in (line["steps"][1], line["minimum"], line["works"][0]):
                self.assertEqual(step["halves"], {"motor": True})
                self.assertEqual((step["levels"]["motor"], step["motor"], step["tunes"]), (0, .5, 0))
                self.assertEqual((step["cents_per_piece"], step["foil_per_find"]), (100, 0))
            at_gate = line["works"][1]
            self.assertEqual((at_gate["halves"], at_gate["levels"]["motor"]), ({}, 1))

    def test_scenarios_and_totals_have_to_fit_in_javascript_integers(self):
        for options in (dict(price_percent=1.5), dict(rewards={"win": True}), dict(sets=-1),
                        dict(price_percent=capture.JS_MAX_INT+1), dict(rewards={"win": capture.JS_MAX_INT})):
            with self.subTest(options=options), self.assertRaisesRegex(ValueError, "safe integer"):
                self.report(**options)
        cash = cash_fixture()
        cash["routes"][0]["events"][0]["bought"][0]["cost"] = 101
        with self.assertRaisesRegex(ValueError, "projected cost"):
            economy.build_report(sp_fixture(), cash, {}, price_percent=capture.JS_MAX_INT)


class CaptureTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="receipt-test-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()

    def test_invalid_json_and_semantic_mismatches_are_rejected(self):
        path = self.root / "trial.json"
        with self.assertRaises(FileNotFoundError):
            economy.validate_capture("economy_sp", path)
        for text in ('{', 'null', '{"schema_version":1,"schema_version":1}', '[NaN]', '{}'):
            path.write_text(text)
            with self.assertRaises(ValueError):
                economy.validate_capture("economy_sp", path)
        for name, fixture, changes in [
            ("economy_sp", sp_fixture, [
                lambda s: s.update(schema_version=True), lambda s: s["paths"][0].update(earned=3),
                lambda s: s["paths"][0]["stages"].reverse(), lambda s: s["goals"][0].update(cost=10),
                lambda s: s["goals"][0]["steps"][0].update(rank=99),
                lambda s: s["goals"][1].update(cost=5, steps=[dict(id="find", rank=1, cost=5, unlocks=[])]),
                lambda s: s["goals"][2]["steps"][1].update(unlocks=[]),
                lambda s: s["paths"][0]["works"][0].update(spendable=1),
                lambda s: s["paths"][0]["reached"].update(first=None), lambda s: s["loadouts"].reverse(),
                lambda s: s["paths"][1]["stages"][2]["events"][-1].update(requires=["missing"]),
                lambda s: s["model"].update(win=2.0)]),
            ("economy_cash", cash_fixture, [
                lambda c: c.update(currency="points"), lambda c: c["tracks"][0].update(cost=11),
                lambda c: c.pop("excluded"), lambda c: c["routes"][0]["events"][0].update(motor=99),
                lambda c: c["routes"][0]["events"].pop(), lambda c: c["routes"][0]["events"].reverse(),
                lambda c: c["routes"][0]["events"][0].update(net=1),
                lambda c: c["routes"][0]["events"][1]["bought"][0].update(half=False),
                lambda c: c["routes"][0]["events"][1]["bought"][0].update(tunes=2),
                lambda c: c["routes"][0]["minimum"].update(halves={}),
                lambda c: c["routes"][0]["minimum"].update(halves={"motor": 1}),
                lambda c: c["routes"][0]["minimum"].update(tunes=True),
                lambda c: c["routes"][0]["events"][1]["bought"][0].update(cost=4)])]:
            path.write_text(json.dumps(fixture()))
            self.assertEqual(economy.validate_capture(name, path), fixture())
            for mutate in changes:
                obj = fixture()
                mutate(obj)
                path.write_text(json.dumps(obj))
                with self.subTest(name=name, change=mutate), self.assertRaises(ValueError):
                    economy.validate_capture(name, path)

    def test_validation_command_used_by_powershell(self):
        path = self.root / "cash.json"
        command = [sys.executable, "-B", capture.__file__, "economy_cash", str(path)]
        self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)
        path.write_text(json.dumps(cash_fixture()))
        result = subprocess.run(command, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        path.write_text(json.dumps(dict(cash_fixture(), warnings=["retuned"])))
        self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)

    def test_balance_warnings_require_measurement_and_never_relax_receipts(self):
        path = self.root / "sp.json"
        data = sp_fixture()
        data["model"].update(max_spent=7, max_earned=21)
        for bad in ([], "", "changed", [False], [" "]):
            path.write_text(json.dumps(dict(data, warnings=bad)))
            with self.assertRaises(ValueError):
                capture.validate_capture("economy_sp", path, measure=True)
        data["warnings"] = ["Legacy credit changed", "Tree cost changed"]
        path.write_text(json.dumps(data))
        with self.assertRaisesRegex(ValueError, "strict"):
            capture.validate_capture("economy_sp", path)
        self.assertEqual(capture.validate_capture("economy_sp", path, measure=True), data)
        data["paths"][1]["stages"][2]["events"][-1]["sp"] += 1
        path.write_text(json.dumps(data))
        with self.assertRaisesRegex(ValueError, "award"):
            capture.validate_capture("economy_sp", path, measure=True)

    def test_incomplete_measured_route_reprices_quotes_without_filling_missing_purchases(self):
        path = self.root / "cash.json"
        cash = cash_fixture()
        route = cash["routes"][0]
        route["minimum"]["next_motor_gate"] = {}
        cash["works_motor_target"] = 35
        for row in [*route["events"][-2:], route["stages"][-1]]:
            row.update(maxed=False, levels=route["minimum"]["levels"], purchases=2, spent=15,
                       net=row["earned"] - 15, motor=0.5, halves={"motor": True})
            if "bought" in row:
                row["bought"] = []
        quotes = dict(vacuum=[10], motor=[5, 5], luck=[1], tips=[1])
        for bad in (None, dict(quotes, motor=[6, 4]), dict(quotes, motor=[5, 4]),
                    dict(quotes, motor=[5, 5.0]), dict(quotes, tips=[])):
            payload = dict(cash, warnings=["Cheapest stopped early"])
            if bad is not None:
                payload["installments"] = bad
            path.write_text(json.dumps(payload))
            with self.assertRaises(ValueError):
                capture.validate_capture("economy_cash", path, measure=True)
        cash["installments"] = quotes
        path.write_text(json.dumps(cash))
        with self.assertRaisesRegex(ValueError, "incomplete"):
            capture.validate_capture("economy_cash", path, measure=True)
        cash["warnings"] = ["Cheapest stopped early"]
        path.write_text(json.dumps(cash))
        actual = capture.validate_capture("economy_cash", path, measure=True)
        report = economy.build_report(sp_fixture(), actual, {}, price_percent=90)
        self.assertEqual(report["measurement_notes"], cash["warnings"])
        line = report["cash"]["lines"][-1]
        self.assertFalse(line["purchase_history_complete"])
        self.assertIsNone(line["complete_at"])
        self.assertEqual((line["cost"], line["spent"], line["balance"], line["margin"]), (21, 14, 106, 99))

    def test_income_grid_requires_every_pair_both_tied_minima_and_quoted_aids(self):
        path = self.root / "grid.json"
        data = cash_fixture()
        path.write_text(json.dumps(data))
        validated = capture.validate_capture("economy_cash", path)
        self.assertEqual(sum(row["best"] for row in validated["income_grid"]), 2)
        for change in (lambda d: d.pop("income_grid"), lambda d: d["income_grid"].pop(),
                       lambda d: d["income_grid"].append(d["income_grid"][0]),
                       lambda d: d["income_grid"][1].update(luck_level=1),
                       lambda d: d["income_grid"][2].update(investment=0),
                       lambda d: d["income_grid"][-1].update(best=True),
                       lambda d: d["income_grid"][-2].update(best=False),
                       lambda d: d["income_grid"][0].update(aids_affordable=True),
                       lambda d: d["optional_costs"].update(second_try=100)):
            data = cash_fixture()
            change(data)
            path.write_text(json.dumps(data))
            with self.subTest(change=change), self.assertRaises(ValueError):
                capture.validate_capture("economy_cash", path)

    def test_axes_and_reset_price_must_match_across_captures(self):
        cash = cash_fixture()
        cash.update(warnings=["intentionally changed"])
        cash["excluded"]["first_win_envelopes"] = 1
        with self.assertRaisesRegex(ValueError, "arcade cash"):
            economy.build_report(sp_fixture(), cash, {})
        cash = cash_fixture()
        cash["optional_costs"]["reset"] += 1
        with self.assertRaisesRegex(ValueError, "reset"):
            economy.build_report(sp_fixture(), cash, {})
        cash = cash_fixture()
        cash["routes"][0]["stages"].reverse()
        with self.assertRaisesRegex(ValueError, "order"):
            economy.build_report(sp_fixture(), cash, {})


class CommandTests(unittest.TestCase):
    """Use check_all's real argument assembly and summary checks without launching Godot."""
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="economy-command-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.out = self.root / "evidence/economy"
        for name in ("project.godot", "scripts/check_all.py", "scripts/check_cases.py", "game/reward.gd",
                     "verify/fixtures/receipts.gd", ".godot/global_script_class_cache.cfg", "default_bus_layout.tres"):
            file = self.root / name
            file.parent.mkdir(exist_ok=True, parents=True)
            file.write_bytes(b"original\r\n")
        self.saves = []
        self.imports = 0
        self.problem = None
        catalog = {k: (f"focused/{k}", [check_all.SAVE]) for k in capture.CASES}
        self.budget = self.enterContext(patch.object(economy.check_budget, "apply"))
        self.enterContext(patch.object(capture, "ROOT", self.root))
        self.enterContext(patch.object(economy, "ROOT", self.root))
        self.enterContext(patch.object(check_all, "cases", return_value=catalog))
        self.enterContext(patch.object(check_all, "engine", side_effect=self.engine))
        chart = SimpleNamespace(render=lambda report: "<!doctype html>" + report["source"]["mode"])
        self.enterContext(patch.dict(sys.modules, {"economy_chart": chart}))

    def engine(self, exe, args, home, log, limit, cwd):
        self.budget.assert_called()
        title = "Godot Engine v4.test - local\n"
        if "--import" in args:
            self.imports += 1
            (self.root / "default_bus_layout.tres").write_bytes(b"original\n")
            return title, []
        name = home.name
        self.assertEqual(args[-1], "--economy-measure")
        save = Path(next(arg.split("=", 1)[1] for arg in args if arg.startswith("--save-dir=")))
        self.assertTrue(save.is_absolute())
        self.assertFalse(save.exists())
        self.assertEqual(save, home / "save")
        self.saves.append(save)
        save.mkdir()
        data = sp_fixture() if name == "economy_sp" else cash_fixture()
        if self.problem == "rebalance":
            data["warnings"] = [f"{name} retuned"]
            if name == "economy_sp":
                data["model"]["max_earned"] += 1
        if self.problem != "missing":
            (save / f"{name}.json").write_text(json.dumps(data), encoding="utf-8")
        summary = f"FOCUSED {name.replace('_', '-')} PASS: 4 checks, 0 failures"
        if self.problem == "marker":
            summary = summary.replace(name.replace("_", "-"), "another-test")
        if self.problem == "warning":
            summary += "\nWARNING: ObjectDB instances leaked at exit"
        log.write_text(title + summary, encoding="utf-8")
        return title + summary, ["failed engine"] if self.problem == "error" else []

    def cli(self, *args, code=0):
        message = io.StringIO()
        with contextlib.redirect_stdout(message), contextlib.redirect_stderr(message):
            try:
                status = economy.main(list(map(str, args)))
            except SystemExit as exc:
                status = exc.code
        self.assertEqual(status, code, message.getvalue())
        return message.getvalue()

    def test_default_is_fresh_repeated_runs_are_isolated_and_deterministic(self):
        self.assertIn("Report:", self.cli())
        saved = {f.name: f.read_bytes() for f in self.out.iterdir()}
        self.assertTrue({"report.json", "report.html", "goals.csv", "mixes.csv", "sp.csv", "cash.csv"} <= saved.keys())
        self.assertEqual(json.loads(saved["report.json"])["source"]["mode"], "fresh")
        self.cli()
        self.assertEqual(len(set(self.saves)), 4)
        self.assertEqual(self.imports, 0)
        self.assertEqual(saved, {f.name: f.read_bytes() for f in self.out.iterdir()})

    def test_fresh_capture_shares_one_budget_and_reuse_skips_it(self):
        (self.root / ".godot/global_script_class_cache.cfg").unlink()
        for options, jobs, percent in (((), 1, 15), (("--jobs", 2, "--cpu-percent", 10), 2, 10)):
            self.budget.reset_mock()
            with patch.object(capture, "ThreadPoolExecutor", wraps=capture.ThreadPoolExecutor) as pool:
                self.cli(*options)
                self.budget.assert_called_once_with(percent)
                pool.assert_called_once_with(max_workers=jobs)
        self.assertEqual(self.imports, 2)
        self.budget.reset_mock()
        self.cli("--reuse", self.out)
        self.budget.assert_not_called()
        self.assertEqual(len(self.saves), 4)
        self.assertEqual(self.imports, 2)

    def test_changed_balance_is_visible_in_fresh_and_reused_measurements(self):
        self.problem = "rebalance"
        for options in ((), ("--reuse", self.out)):
            message = self.cli(*options)
            report = capture.read_json(self.out / "report.json")
            self.assertTrue(report["source"]["measurement"])
            self.assertEqual(report["measurement_notes"], ["economy_sp retuned", "economy_cash retuned"])
            for warning in report["measurement_notes"]:
                self.assertIn(warning, report["notes"])
                self.assertIn("Warning: " + warning, message)
        self.assertEqual(len(self.saves), 2)

    def test_reports_prevent_translation_imports_without_hiding_project_sources(self):
        self.cli()
        self.assertTrue((self.out / ".gdignore").is_file())
        paired = self.root / "evidence/paired"
        paired.mkdir()
        economy.write_report(paired, capture.read_json(self.out / "report.json"))
        self.assertTrue((paired / ".gdignore").is_file())
        for directory in (self.root, self.root / "game"):
            self.cli("--out", directory, code=1)
            self.assertFalse((directory / ".gdignore").exists())
        with tempfile.TemporaryDirectory() as external:
            self.cli("--out", external)
            self.assertFalse((Path(external) / ".gdignore").exists())

    def test_first_import_and_reuse_with_new_scenario_without_engine(self):
        (self.root / ".godot/global_script_class_cache.cfg").unlink()
        self.cli()
        self.assertEqual(self.imports, 1)
        self.assertEqual((self.root / "default_bus_layout.tres").read_bytes(), b"original\r\n")
        dest = self.root / "alternate"
        self.cli("--reuse", self.out, "--out", dest, "--wins", 0, "--sets", 1, "--set-sp", 0,
                 "--price-percent", 110, "--track", "motor")
        self.assertEqual(len(self.saves), 2)
        report = capture.read_json(dest / "report.json")
        self.assertEqual(report["source"]["mode"], "reuse")
        self.assertEqual(report["sp"]["lines"][-1]["total"], 11)
        self.assertEqual(report["cash"]["lines"][-1]["cost"], 24)
        with (dest / "cash_routes.csv").open(newline="", encoding="utf-8") as file:
            self.assertEqual(list(csv.DictReader(file))[-1]["cost"], "24")
        with (dest / "cash.csv").open(newline="", encoding="utf-8") as file:
            stage = list(csv.DictReader(file))[1]
            self.assertEqual((stage["motor_level"], stage["motor_half"], stage["tunes"]), ("0", "1", "0"))
        with (dest / "income_grid.csv").open(newline="", encoding="utf-8") as file:
            self.assertEqual(len(list(csv.DictReader(file))), len(report["cash"]["income_grid"]))
        self.assertEqual((dest / "capture.json").read_bytes(), (self.out / "capture.json").read_bytes())
        self.assertEqual((dest / "report.html").read_text(), "<!doctype html>reuse")

    def test_source_and_artifact_drift_never_fall_back_to_previous_reports(self):
        self.cli()
        before = (self.out / "report.html").read_bytes()
        for name in ("game/reward.gd", "verify/fixtures/receipts.gd", "scripts/check_cases.py"):
            path = self.root / name
            original = path.read_bytes()
            path.write_bytes(b"changed")
            self.assertIn("stale", self.cli("--reuse", self.out, code=1))
            path.write_bytes(original)
        file = self.out / "economy_cash.json"
        file.write_bytes(file.read_bytes() + b" ")
        self.assertIn("changed", self.cli("--reuse", self.out, code=1))
        file.unlink()
        self.cli("--reuse", self.out, code=1)
        self.assertEqual((self.out / "report.html").read_bytes(), before)
        self.assertEqual(len(self.saves), 2)

    def test_bad_engine_or_missing_receipt_does_not_publish(self):
        self.cli()
        baseline = (self.out / "report.json").read_bytes()
        for problem in ("marker", "warning", "error", "missing"):
            self.problem = problem
            self.assertNotIn("Report:", self.cli(code=1))
            self.assertEqual((self.out / "report.json").read_bytes(), baseline)

    def test_locked_output_rolls_back_existing_and_new_files(self):
        self.cli()
        (self.out / "goals.csv").unlink()  # A file that this run would add.
        previous = {p.name: p.read_bytes() for p in self.out.iterdir()}
        replace = Path.replace
        for name in ("sp.csv", "capture.json"):
            def locked(source, target):
                if target == self.out / name:
                    raise PermissionError(f"locked {name}")
                return replace(source, target)
            with patch.object(Path, "replace", locked):
                message = self.cli("--reuse", self.out, "--start-sp", 6, code=1)
            self.assertIn(f"locked {name}", message)
            self.assertEqual({p.name: p.read_bytes() for p in self.out.iterdir()}, previous)
        self.cli("--reuse", self.out, "--start-sp", 6)
        self.assertTrue((self.out / "goals.csv").is_file())

    def test_competing_writer_cannot_replace_or_clear_an_active_run(self):
        self.cli()
        output = (self.out / "report.json").read_bytes()
        busy = self.out / ".economy-writing"
        busy.mkdir()
        marker = busy / "keep"
        marker.write_text("other writer")
        self.assertIn("busy", self.cli("--start-sp", 6, code=1))
        self.assertEqual(marker.read_text(), "other writer")
        self.assertEqual((self.out / "report.json").read_bytes(), output)
        self.assertEqual(len(self.saves), 2)

    def test_invalid_inputs_and_existing_user_files(self):
        for options in (("--start-sp", "-2"), ("--wins", "1.1"), ("--price-percent", "0"), ("--win-sp", 2**53),
                        ("--path", "straight", "--sets", "1"), ("--import", "--reuse", self.out),
                        ("--jobs", 0), ("--cpu-percent", 101), ("--cpu-percent", 0)):
            self.cli(*options, code=2)
        self.budget.assert_not_called()
        self.assertFalse(self.saves)
        self.out.mkdir(parents=True)
        path = self.out / "report.html"
        path.write_text("user content")
        self.assertIn("unrelated files", self.cli(code=1))
        self.assertEqual(path.read_text(), "user content")
        self.assertFalse((self.out / "capture.json").exists())
