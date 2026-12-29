"""Offline proofs only. No engine, recordings, or save files required."""
import json
from pathlib import Path
import runpy
import unittest

audit = runpy.run_path(str(Path(__file__).with_name("campaign-audit.py")))
TOTALS = audit["TOTALS"]


class CampaignAudit(unittest.TestCase):
    def test_unprestiged_ledger(self):
        lines = ["HOTEL bought vacuum for $108 with 412 remaining",
                 "HOTEL bought width for $85 with 353 remaining",
                 "HOTEL lobby 520/520, $531", "CONNECTED The After Hours door after 520 pieces, $531",
                 "HOTEL fan lane cleared, 608 loose remaining",
                 "HOTEL crossed last 37: 41 -> 35 remaining, no Find",
                 "HOTEL club 1380/1380, $2341", "CONNECTED Sunrise Ballroom door after 1380 pieces, $2449"]
        wallet = 2449
        for room, visits in enumerate([10, 1, 1, 1, 2, 2, 1, 2, 2], 2):
            if room == 3:
                for item, costs in audit["PRICES"].items():
                    for tier in range(audit["BASE"][item]+1, len(costs)+1):
                        price = costs[tier-1]
                        wallet -= price
                        lines.append("TOUR_BUY " + json.dumps(dict(
                            room=room, id=item, tier=tier, price=price, after=wallet)))
                self.assertEqual(wallet, 662689)
            total = TOTALS[room]
            paid = total if room == 2 else total*5
            wallet += paid + (25 if room <= 3 else 800)
            report = dict(stage=room-2, ok=True, fault="", initial=total, removed=total, live=0,
                          mode="caller", spent=0, model_upgrades=0, inspections=1, cash=wallet,
                          station_paid=paid, motor=3 if room == 2 else 4, campaign_motor=3 if room == 2 else 11,
                          holds=10, pulses=100, ticks=200, deposits=visits, walk_m=1, end_pull=dict(count=1))
            lines.append("TOUR_FLOOR " + json.dumps(report))
        buys, reports, rows, _ = audit["reconcile"](lines)
        self.assertEqual((len(buys), sum(r["deposits"] for r in reports), rows[-1]["cash"]),
                         (23, 22, 2065668314))
        # Unpaced recordings of older campaigns retain their original audit.
        # With live tips and the same order, Motor XI now pays $800 in Winter.
        updated = lines.copy()
        for i, line in enumerate(updated):
            if line.startswith("TOUR_FLOOR "):
                report = json.loads(line.split(" ",1)[1])
                if report["stage"] > 0:
                    report["cash"] += 775
                    updated[i] = "TOUR_FLOOR " + json.dumps(report)
        current, _, ledger, _ = audit["reconcile"](updated, pickup_tips=True)
        self.assertEqual(ledger[-1]["cash"], 2065669089)
        self.assertEqual([b["room"] for b in current], [3]*23)
        self.assertEqual([b["tier"] for b in current if b["id"] == "motor"], list(range(4, 12)))
        self.assertEqual([b["tier"] for b in current if b["id"] == "bag"], [1, 2, 3, 4])
        # An extra refusal could previously disappear from the event stream.
        for denied in (self.paced_lines(pickup=True)[10], "CHAPTER Winter Garden / Motor V funded but locked"):
            with self.assertRaisesRegex(ValueError, "unexpected funded refusal"):
                audit["reconcile"](updated[:10]+[denied]+updated[10:], pickup_tips=True)
        for item in ("motor", "bag"):
            missing = next(i for i, s in enumerate(updated) if s.startswith("TOUR_BUY ") and f'"id": "{item}"' in s)
            with self.assertRaises(ValueError):
                audit["reconcile"](updated[:missing]+updated[missing+1:], pickup_tips=True)
        with self.assertRaises(ValueError):
            audit["reconcile"](lines, pickup_tips=True)
        with self.assertRaises(ValueError):
            audit["reconcile"](updated)
        with self.assertRaises(ValueError):
            audit["reconcile"](lines, legacy=True, pickup_tips=True)
        for i, old, new in [(6, "2341", "3721"), (9, "1750", "1751"),
                            (8, '"deposits": 10', '"deposits": 9'), (8, '"inspections": 1', '"inspections": 2')]:
            broken = lines.copy()
            broken[i] = broken[i].replace(old, new)
            with self.assertRaises(ValueError):
                audit["reconcile"](broken)

    def test_winter_receipts(self):
        shots = {"tour-03-report": dict(tick=1), "tour-04-entry": dict(tick=13)}
        wallet = 1002474
        untouched = dict(room=3, left=3000000, bag=0, lifetime=1001900)
        for tier, price in enumerate((1750, 3900, 8000, 18000, 36000, 52000, 68000, 86500), 4):
            wallet -= price
            shots[f"tour-04-motor-{tier}"] = dict(untouched, tick=tier, cash=wallet,
                                                   levels=dict(audit["BASE"], motor=tier))
        levels = dict(audit["BASE"], motor=11, tips=4, speed=4, wide=4, bag=4)
        shots["tour-04-receipt"] = dict(untouched, tick=12, cash=662689, levels=levels)
        audit["winter_receipts"](shots, 1002474)
        for tag, change in (("motor-5", dict(left=2250000)), ("motor-6", dict(tick=5)),
                            ("receipt", dict(levels=dict(levels, bag=3))), ("receipt", dict(tick=13))):
            key = "tour-04-"+tag
            with self.assertRaises(ValueError):
                audit["winter_receipts"]({**shots, key: {**shots[key], **change}}, 1002474)
        with self.assertRaises(ValueError):
            audit["winter_receipts"]({**shots, "tour-04-motor-5-denied": dict(tick=5)}, 1002474)

    def paced_lines(self, pickup=False):
        lines = ["HOTEL bought vacuum for $108 with 412 remaining",
                 "HOTEL bought width for $85 with 353 remaining",
                 "HOTEL lobby 520/520, $531", "CONNECTED The After Hours door after 520 pieces, $531",
                 "HOTEL fan lane cleared, 608 loose remaining",
                 "HOTEL crossed last 37: 41 -> 35 remaining, no Find",
                 "HOTEL club 1380/1380, $2341", "CONNECTED Sunrise Ballroom door after 1380 pieces, $2449"]
        wallet = 2449
        for room, visits in enumerate([10,4,5,5,5,4,2,3,2], 2):
            if room>=3:
                for item, costs in audit["PRICES"].items():
                    if room>3 and item!="motor":
                        continue
                    tiers = [room+1] if item=="motor" else range(audit["BASE"][item]+1,len(costs)+1)
                    for tier in tiers:
                        price = costs[tier-1]
                        wallet -= price
                        lines.append("TOUR_BUY " + json.dumps(dict(
                            room=room,id=item,tier=tier,price=price,after=wallet)))
                        if room==3 and item=="motor":
                            self.assertEqual(wallet,1000724)
                            gate=dict(label="Winter 25%",room=3,key="key102",target=750000,cleaned=0)
                            lines.append("TOUR_DENIED " + json.dumps(dict(room=3,tier=5,price=3900,
                                before=wallet,after=wallet,motor=4,denials=1,gate=gate)))
            total = TOTALS[room]
            paid = total if room==2 else total*5
            tips = [25,50,100,200,400,800,800,800,800] if pickup else [25,25,50,100,200,400,800,800,800]
            wallet += paid + tips[room-2]
            report = dict(stage=room-2,ok=True,fault="",initial=total,removed=total,live=0,
                          mode="caller",spent=0,model_upgrades=0,inspections=1,cash=wallet,
                          station_paid=paid,motor=min(4,room+1),campaign_motor=room+1,
                          holds=10,pulses=100,ticks=200,deposits=visits,walk_m=1,end_pull=dict(count=1))
            lines.append("TOUR_FLOOR " + json.dumps(report))
        return lines

    def test_paced_pickup_policy(self):
        lines = self.paced_lines(pickup=True)
        buys, reports, rows, _ = audit["reconcile"](lines, paced=True, pickup_tips=True)
        self.assertEqual([r["key"] for r in rows], [25,50,100,200,400,800,800,800,800])
        self.assertEqual((len(buys), sum(r["deposits"] for r in reports), rows[-1]["cash"]),
                         (23, 40, 2065666639))
        # A route must satisfy the specified rule. Never guess it from the wallet.
        with self.assertRaises(ValueError):
            audit["reconcile"](lines, paced=True)
        with self.assertRaises(ValueError):
            audit["reconcile"](self.paced_lines(), paced=True, pickup_tips=True)
        room = next(i for i,s in enumerate(lines) if s.startswith("TOUR_FLOOR ") and '"stage": 1,' in s)
        for error in (-50, -25, 50):
            bad = lines.copy()
            report = json.loads(bad[room].split(" ",1)[1])
            report["cash"] += error
            bad[room] = "TOUR_FLOOR " + json.dumps(report)
            with self.assertRaises(ValueError):
                audit["reconcile"](bad, paced=True, pickup_tips=True)

    def test_paced_entry_policy(self):
        lines = self.paced_lines()
        buys,reports,rows,_ = audit["reconcile"](lines,paced=True)
        self.assertEqual((len(buys), sum(r["deposits"] for r in reports), rows[-1]["cash"]),
                         (23,40,2065665864))
        with self.assertRaises(ValueError):
            audit["reconcile"](lines)
        for old,new in [("750000","750001"),("key102","key101"),('"denials": 1','"denials": 0'),
                        ('"after": 1000724','"after": 996824'),('"tier": 5','"tier": 6')]:
            bad = lines.copy()
            bad[10] = bad[10].replace(old,new)
            with self.assertRaises(ValueError):
                audit["reconcile"](bad,paced=True)
        for bad in [lines[:10]+lines[11:],lines[:10]+[lines[10]]+lines[10:],lines[:9]+[lines[10],lines[9]]+lines[11:]]:
            with self.assertRaises(ValueError):
                audit["reconcile"](bad,paced=True)

    def test_fresh_run(self):
        data = dict(kit=dict(rate_version=2, split_tips=0),
                    marks=dict(closed_laps=0, perks=dict(money=0, bag=0, power=0, speed=0)),
                    travel=dict(ticket=1, temper=0, riptide=False, skills=[0]*3, elite=[0]*3))
        audit["fresh_run"](data)
        for group, key, bad in [("kit", "split_tips", 2), ("marks", "perks", {}), ("marks", "closed_laps", 1),
                                ("travel", "ticket", 2), ("travel", "temper", 2), ("travel", "riptide", True)]:
            with self.assertRaises(ValueError):
                audit["fresh_run"]({**data, group:{**data[group], key:bad}})

    def test_first_sale(self):
        row = dict(room=2, levels=audit["BASE"], key=25)
        for count, key_tick in [(100015, 4), (100015, 2), (100016, 2), (0, 4), (100016, 4), (100017, 2)]:
            sale = dict(tick=3, bag=0, cash=2449+count+(25 if key_tick==2 else 0),
                        lifetime=1900+count, left=1000000-count)
            shots = {"entry":dict(tick=1), "key-1":dict(tick=key_tick), "first-sale":sale, "clear":dict(tick=5)}
            if count==100015 or (count==100016 and key_tick==2):
                audit["first_sale"](shots, "", row, 2449)
            else:
                with self.assertRaises(ValueError):
                    audit["first_sale"](shots, "", row, 2449)

    def test_exhibits_and_cold_return(self):
        route = ("clear portraits-required uncovered-2 uncovered-1 uncovered-0 portrait-2 portrait-1 portrait-0 "
                 "gallery-complete return-to-lobby resume-title resume-play return-away restored report")
        shots = {"tour-03-"+tag:dict(tick=i, room=0 if 10<=i<=12 else 2, left=0, bag=0,
                                    levels=audit["BASE"], lifetime=1001900, cash=1002474)
                 for i, tag in enumerate(route.split())}
        audit["gallery"](shots, 1002474)
        for key, value in [("room", 2), ("cash", 1002499), ("tick", 15), ("levels", dict(audit["BASE"], find=1))]:
            name = "tour-03-resume-play"
            with self.assertRaises(ValueError):
                audit["gallery"]({**shots, name:{**shots[name], key:value}}, 1002474)
        del shots["tour-03-portrait-0"]
        with self.assertRaises(KeyError):
            audit["gallery"](shots, 1002474)


if __name__ == "__main__":
    unittest.main()
