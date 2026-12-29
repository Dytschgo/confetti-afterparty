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


def cash_fixture(*, split=False, finish=True):
    """A tiny cash campaign. Each purchase names the resulting tier and fraction explicitly."""
    quotes = dict(vacuum=[10], motor=[5, 5], luck=[1], tips=[1])
    if split:
        quotes.update(tips=[9, 11], bag=[9, 11], pull=[12, 13, 15])
    tracks = [dict(id=k, label=k.title(), tiers=1, parts=[len(due)], purchases=len(due), cost=sum(due))
              for k, due in quotes.items()]
    levels = dict.fromkeys(quotes, 0)
    partials = {}
    events, stages = [], []
    sales = spent = count = earned = carry = 0
    rate, capacity, cents = 1.0, 100, 100

    def visit(i, swept, sold, *purchases):
        nonlocal sales, spent, count, earned, carry, rate, capacity, cents
        key, room, size = [("z", 9, 10), ("a", 1, 10), ("works", 10, 100)][i-1]
        amount = (i-1)*10 + swept
        sale_cents, luck = cents, levels["luck"]
        paid, carry = divmod(carry + sold * cents * 10_000, 1_000_000)
        sales += int(sold > 0)
        earned += paid
        bought = []
        for item, cost, level, index, parts in purchases:
            spent += cost
            count += 1
            levels[item] = level
            if index:
                partials[item] = [index, parts]
            else:
                partials.pop(item, None)
            if item == "tips":
                cents += 5 if split else 10
            if item == "bag":
                capacity += 50
            if item in ("vacuum", "motor", "pull"):
                rate += .5
            bought.append(dict(id=item, cost=cost, level=level, part_index=index, part_count=parts, tunes=0,
                               rate=rate, capacity=capacity, cents_per_piece=cents))
        row = dict(id=key, name=key.title(), stage=i, room=room, size=size, swept=swept, pct=100*swept/size,
                   pieces=amount, sales=sales, base=amount, tips=earned-amount, foil=0, earned=earned,
                   spent=spent, net=earned-spent, purchases=count, levels=levels.copy(),
                   motor=levels["motor"] + .5*("motor" in partials), rate=rate, partials=partials.copy(), tunes=0,
                   pending=0, held=0, carry=carry, capacity=capacity, cents_per_piece=cents, foil_per_find=0,
                   maxed=all(levels.values()))
        if swept:
            events.append(dict(row, sold=sold, paid=paid, sale_cents=sale_cents, pickup_luck=luck, bought=bought))
        if swept == size:
            stages.append(row)
        return row

    visit(1, 10, 10, ("vacuum", 10, 1, 0, 1))
    visit(2, 10, 10, ("motor", 5, 0, 1, 2))
    minimum = visit(3, 0, 0)
    if not finish:
        visit(3, 35, 35)
        visit(3, 100, 65)
    elif split:
        visit(3, 35, 35, ("motor", 5, 1, 0, 1), ("luck", 1, 1, 0, 1),
              ("bag", 9, 0, 1, 2), ("tips", 9, 0, 1, 2), ("pull", 12, 0, 1, 3))
        visit(3, 65, 30, ("pull", 13, 0, 2, 3))
        visit(3, 100, 35, ("bag", 11, 1, 0, 1), ("tips", 11, 1, 0, 1), ("pull", 15, 1, 0, 1))
    else:
        visit(3, 35, 35, ("motor", 5, 1, 0, 1), ("luck", 1, 1, 0, 1), ("tips", 1, 1, 0, 1))
        visit(3, 100, 65)
    route = dict(id="route", label="Cheapest", cadence="At each sale", stages=stages, events=events, minimum=minimum)
    grid = []
    for sweep in (35, 100):
        for luck_cap, tips in [(0, 0), (0, 1), (1, 0), (1, 1)]:
            luck = luck_cap
            half = split and sweep == 35
            tips_steps = tips * (2 if split and not half else 1)
            paid = luck + sum(quotes["tips"][:tips_steps])
            other, steps = ((41, 5) if half else (80, 8)) if split else (20, 3)
            gross = 55 if sweep == 35 else earned if split else [89, 92, earned][luck + tips]
            if not finish and luck and tips:
                other, steps, luck, tips_steps, paid = 15, 2, 0, 0, 0
            balance = gross - other - paid
            grid.append(dict(swept=sweep, pct=sweep, luck=luck_cap, tips=tips,
                             luck_level=luck, tips_level=int(tips_steps == len(quotes["tips"])),
                             luck_steps=luck, tips_steps=tips_steps, investment=paid, earned=gross,
                             spent=other+paid, balance=balance, purchases=steps+luck+tips_steps,
                             other_complete=not half and other != 15,
                             caps_reached=not (half and tips) and other != 15, aids_affordable=balance >= 70,
                             best=sweep == 100 and paid == 1 and not split))
    return dict(schema_version=2, currency="cash", equipment_cost=sum(t["cost"] for t in tracks),
                equipment_purchases=sum(t["purchases"] for t in tracks), tracks=tracks,
                installments=quotes, works_checkpoint=35, income_grid=grid,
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
        self.assertEqual((line["cost"], line["balance"], line["margin"]), (24, 102, 102))
        self.assertEqual((line["minimum"]["balance"], line["complete_at"]), (4, "Works 35%"))
        self.assertEqual([w["pct"] for w in line["works"]], [0, 35, 100])
        blocked = self.report(price_percent=110)["cash"]["lines"][-1]
        self.assertIn("vacuum short by $1", blocked["first_infeasible"])
        self.assertEqual((blocked["steps"], blocked["spent"], blocked["balance"]), ([], 0, 10))
        self.assertIsNone(blocked["minimum"])
        self.assertIsNone(blocked["complete_at"])
        self.assertFalse(blocked["purchase_history_complete"])
        self.assertEqual((blocked["bought"], blocked["remaining_cost"]), (0, blocked["cost"]))
        self.assertGreater(blocked["margin"], 0)
        self.assertEqual(cash["lines"][0]["cost"], 22)

    def test_equipment_state_carries_into_works_and_fixed_route_projections(self):
        cash = self.report(track="motor", price_percent=100)["cash"]
        for line in cash["lines"]:
            for step in (line["steps"][1], line["minimum"], line["works"][0]):
                self.assertEqual(step["partials"], {"motor": [1, 2]})
                self.assertEqual((step["levels"]["motor"], step["motor"], step["tunes"]), (0, .5, 0))
                self.assertEqual((step["cents_per_piece"], step["foil_per_find"]), (100, 0))
            checkpoint = line["works"][1]
            self.assertEqual((checkpoint["partials"], checkpoint["levels"]["motor"]), ({}, 1))

    def test_projection_stops_inside_a_checkout_without_claiming_its_last_fitting(self):
        money = economy.build_report(sp_fixture(), cash_fixture(split=True), {},
                                     track="pull", price_percent=150)["cash"]
        measured, projected = money["lines"][0], money["lines"][-1]
        self.assertEqual((measured["complete_at"], measured["bought"]), ("Works 100%", 11))
        self.assertEqual((projected["gross"], projected["margin"], projected["shortfall"]), (123, 1, 0))
        self.assertEqual((projected["gross_at_stop"], projected["spent"], projected["balance"]), (55, 39, 16))
        self.assertEqual((projected["bought"], projected["remaining_cost"]), (6, 83))
        self.assertIn("pull short by $2", projected["first_infeasible"])
        self.assertEqual([r["pct"] for r in projected["works"]], [0])
        self.assertIsNone(projected["complete_at"])
        self.assertFalse(projected["purchase_history_complete"])

    def test_scenarios_and_totals_have_to_fit_in_javascript_integers(self):
        for options in (dict(price_percent=1.5), dict(rewards={"win": True}), dict(sets=-1),
                        dict(price_percent=capture.JS_MAX_INT+1), dict(rewards={"win": capture.JS_MAX_INT})):
            with self.subTest(options=options), self.assertRaisesRegex(ValueError, "safe integer"):
                self.report(**options)
        cash = cash_fixture()
        cash["installments"]["vacuum"] = [101]
        with self.assertRaisesRegex(ValueError, "projected cost"):
            economy.build_report(sp_fixture(), cash, {}, price_percent=capture.JS_MAX_INT)


class CaptureTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="receipt-test-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()

    def cash(self, data, *, measure=False):
        path = self.root / "cash.json"
        path.write_text(json.dumps(data))
        return capture.validate_capture("economy_cash", path, measure=measure)

    def test_five_tunes_precede_motor_one_and_tier_boundaries_change_denominators(self):
        def states(key, parts, count):
            due = list(range(1, count+1))
            track = dict(id=key, parts=parts, tiers=len(parts), purchases=count, cost=sum(due))
            return capture._payment_states(track, due)

        motor = states("motor", [1]*3 + [2]*8, 24)
        self.assertEqual(motor[1:6], [(0, 0, 1)]*5)
        self.assertEqual(motor[6:10], [(1, 0, 1), (2, 0, 1), (3, 0, 2), (3, 1, 2)])
        self.assertEqual(motor[-1], (11, 0, 1))
        pull = states("pull", [1] + [2]*4 + [3]*5, 24)
        self.assertEqual(pull[8:13], [(4, 1, 2), (5, 0, 3), (5, 1, 3), (5, 2, 3), (6, 0, 3)])
        self.assertEqual(pull[-1], (10, 0, 1))
        self.assertEqual(states("bag", [1]*5 + [2]*9, 23)[6], (5, 1, 2))
        self.assertEqual(states("tips", [1]*2 + [2]*8, 18)[3], (2, 1, 2))

    def test_simultaneous_halves_and_thirds_reach_the_report_and_csv_as_paid(self):
        cash = self.cash(cash_fixture(split=True))
        report = economy.build_report(sp_fixture(), cash, {}, price_percent=100)
        self.assertEqual(report["capture_schemas"], {"economy_sp": 1, "economy_cash": 2})
        self.assertEqual((report["schema_version"], report["cash"]["tiers"]), (2, 6))
        for line in report["cash"]["lines"]:
            _, first, second, complete = line["works"]
            self.assertEqual(first["partials"], {"bag": [1, 2], "tips": [1, 2], "pull": [1, 3]})
            self.assertEqual(second["partials"]["pull"], [2, 3])
            self.assertEqual((first["cents_per_piece"], second["carry"]), (105, 500_000))
            self.assertEqual((complete["partials"], complete["bought"], complete["carry"]), ({}, 11, 250_000))
        self.assertFalse(any(row["best"] for row in cash["income_grid"]))
        economy.write_report(self.root, report)
        with (self.root / "cash.csv").open(newline="", encoding="utf-8") as file:
            rows = list(csv.DictReader(file))
            step = next(r for r in rows if r["id"] == "works" and r["pct"] == "65.0")
            self.assertEqual((step["pull_level"], step["pull_part_index"], step["pull_part_count"]), ("0", "2", "3"))
            self.assertEqual((step["tips_part_index"], step["tips_part_count"]), ("1", "2"))
        with (self.root / "income_grid.csv").open(newline="", encoding="utf-8") as file:
            first, last = list(csv.DictReader(file))[3::4]
            self.assertEqual((first["tips_level"], first["tips_steps"], first["caps_reached"]), ("0", "1", "False"))
            self.assertEqual((last["tips_level"], last["tips_steps"], last["caps_reached"]), ("1", "2", "True"))
            self.assertEqual((first["investment"], last["investment"]), ("10", "21"))

    def test_invalid_tier_progress_and_payment_order_fail_even_when_measuring(self):
        for mutate in (
            lambda d: d["tracks"][-1].update(parts=[True]),
            lambda d: d["tracks"][-1].update(parts=[2]),
            lambda d: d["tracks"][-1].update(parts=[3, 1]),
            lambda d: d["installments"]["pull"].reverse(),
            lambda d: d["routes"][0]["events"][2]["bought"].reverse(),
            lambda d: d["routes"][0]["events"][2]["bought"][-1].update(part_index=2),
            lambda d: d["routes"][0]["events"][2]["bought"][-1].update(part_count=2),
            lambda d: d["routes"][0]["events"][2]["bought"][-2].update(cents_per_piece=100),
            lambda d: d["routes"][0]["events"][2]["bought"][-3].update(capacity=100),
            lambda d: d["routes"][0]["events"][3]["bought"][0].update(level=1, part_index=0),
            lambda d: d["routes"][0]["events"][3]["bought"][0].update(part_index=True),
            lambda d: d["routes"][0]["events"][4]["bought"][-1].update(part_count=3),
            lambda d: d["routes"][0]["events"][4]["partials"].update(pull=[1, 3]),
            lambda d: d["routes"][0]["events"][3].update(sale_cents=110),
            lambda d: d["routes"][0]["events"][3].update(pending=1),
            lambda d: d["income_grid"][3].update(caps_reached=True),
            lambda d: d["income_grid"][3].update(tips_level=1),
            lambda d: d["income_grid"][3].update(tips_steps=2),
            lambda d: d["income_grid"][3].update(tips=0, tips_steps=1),
            lambda d: d["income_grid"][3].update(investment=1),
            lambda d: d["income_grid"][-1].update(purchases=10),
        ):
            data = cash_fixture(split=True)
            data["warnings"] = ["Test change"]
            mutate(data)
            with self.subTest(change=mutate), self.assertRaises(ValueError):
                self.cash(data, measure=True)
        for wrong in ([1], [0, 3], [1, 2], [1.0, 3], [True, 3], [3, 3], [2, 3, 4], [1, 3], True, None):
            data = cash_fixture(split=True)
            data["routes"][0]["events"][3]["partials"]["pull"] = wrong
            with self.subTest(part=wrong), self.assertRaises(ValueError):
                self.cash(data)

    def test_deferred_and_no_income_routes_may_end_short_without_balance_warnings(self):
        cash = cash_fixture(split=True)
        unfinished = cash_fixture(split=True, finish=False)["routes"][0]
        for key in ("tips-last", "luck-last", "low"):
            cash["routes"].append(dict(unfinished, id=key, label=key))
        actual = self.cash(cash)
        report = economy.build_report(sp_fixture(), actual, {}, cash_route="low", track="tips", price_percent=200)
        self.assertEqual(report["measurement_notes"], [])
        for line in report["cash"]["lines"][1:]:
            self.assertEqual((line["bought"], line["spent"], line["balance"]), (2, 15, 105))
            self.assertFalse(line["purchase_history_complete"])
            self.assertIsNone(line["complete_at"])
            self.assertIsNone(line["first_infeasible"])
        projected = report["cash"]["lines"][-1]
        self.assertEqual((projected["remaining_cost"], projected["shortfall"], projected["margin"]), (106, 1, -1))
        cash["routes"][-1] = dict(cash["routes"][0], id="low")
        with self.assertRaisesRegex(ValueError, "income purchases"):
            self.cash(cash)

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
                lambda c: c.update(schema_version=1), lambda c: c.update(currency="points"),
                lambda c: c["tracks"][0].update(cost=11), lambda c: c.pop("installments"),
                lambda c: c.update(works_checkpoint=34), lambda c: c.update(works_motor_target=35),
                lambda c: c["routes"][0]["minimum"].update(next_motor_gate={}),
                lambda c: c.pop("excluded"), lambda c: c["routes"][0]["events"][0].update(motor=99),
                lambda c: c["routes"][0]["events"].pop(), lambda c: c["routes"][0]["events"].reverse(),
                lambda c: c["routes"][0]["events"][0].update(net=1),
                lambda c: c["routes"][0]["events"][1]["bought"][0].update(half=False),
                lambda c: c["routes"][0]["events"][1]["bought"][0].update(tunes=2),
                lambda c: c["routes"][0]["minimum"].update(partials={}),
                lambda c: c["routes"][0]["minimum"].update(partials={"motor": [True, 2]}),
                lambda c: c["routes"][0]["events"][-1].update(sale_cents=100),
                lambda c: c["routes"][0]["events"][-1].update(pickup_luck=0),
                lambda c: c["routes"][0]["events"][-1].update(carry=0),
                lambda c: c["routes"][0]["events"][2].update(maxed=False),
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
        cash = cash_fixture(finish=False)
        quotes = cash["installments"]
        for bad in (None, dict(quotes, motor=[6, 4]), dict(quotes, motor=[5, 4]),
                    dict(quotes, motor=[5, 5.0]), dict(quotes, tips=[])):
            payload = dict(cash, warnings=["Cheapest stopped early"])
            if bad is None:
                payload.pop("installments")
            else:
                payload["installments"] = bad
            path.write_text(json.dumps(payload))
            with self.assertRaises(ValueError):
                capture.validate_capture("economy_cash", path, measure=True)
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
            self.assertEqual((stage["motor_level"], stage["motor_part_index"], stage["motor_part_count"],
                              stage["tunes"]), ("0", "1", "2", "0"))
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
