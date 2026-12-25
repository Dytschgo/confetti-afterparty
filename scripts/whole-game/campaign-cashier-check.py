"""Audit staged cashier economics and both original capture timelines, read-only."""
import argparse
from copy import deepcopy
from pathlib import Path
import re
import runpy

HERE = Path(__file__).resolve().parent
MEDIA = runpy.run_path(str(HERE / "campaign-media.py"))
read, need = MEDIA["read"], MEDIA["need"]

STAGING = ("Hotel IDs, earnings, initial purchases, Ballroom column cuts and station/door positions staged. "
           "Synthetic E, B and focused Enter. Same disposable save throughout.")
BASE = dict(bag=2, empty=0, find=0, magnet=0, motor=2, overdrive=0, shock=0,
            speed=2, sprint=1, tips=0, vacuum=1, walk=1, wide=3)

# Screenshot, wallet delta, new Ballroom pieces, bag after event, shop focus, chapter.
STEPS = [
    ("01-before-service-pending", 0, 1800, 1800, "", "01-before-service / Staged Ballroom lot · 1,800 scraps"),
    ("01-before-service-paid", 1800, 0, 0, "", "01-before-service / E · station paid $1,800"),
    ("02-price", 0, 0, 0, "Buy_motor", "Motor III / $620 before fitting"),
    ("03-paid-motor", -620, 0, 0, "Buy_motor", "Motor III paid / optional refund $1,228"),
    ("04-offer", 0, 0, 0, "Buy_service", "Free service / refund Lobby Vac and Motors I–III"),
    ("05-refund", 1228, 0, 0, "Buy_service", "Service returned $1,228 once"),
    ("06-after-service-pending", 0, 1800, 1800, "", "06-after-service / Staged Ballroom lot · 1,800 scraps"),
    ("06-after-service-paid", 1800, 0, 0, "", "06-after-service / E · station paid $1,800"),
    ("07-tip", -120, 37, 37, "Buy_tips", "Tip Jar I / $120 · staged 37 scraps worth $74"),
    ("08-carry", 0, 0, 37, "", "Staged Lobby door approach / keep the same bag"),
    ("09-resume", 0, 0, 37, "", "Cold scene Resume / staged station approach · 37 × $2"),
    ("10-lobby-sale", 74, 0, 0, "", "Timed Lobby unload / $74 paid"),
]


def match(row, expected, label):
    for key, value in expected.items():
        actual = row.get(key)
        need(type(actual) is type(value) and actual == value, f"{label}.{key}: expected {value}, got {actual}")


def verify(game, preset):
    chapters = ["Fresh title", "Staged hotel earnings and purchases / no free service"] + [r[-1] for r in STEPS]
    match(game, dict(route="cashier", assisted=True, staged=True, fixed=True, low=preset == "low",
                     chapters=chapters), preset)
    need([x["title"] for x in game["events"]] == chapters, "cashier chapter order")
    details = game["details"]
    need(details["staging"] == STAGING and len(details["cashier"]) == len(STEPS), "staged controls")
    shots = game["shots"]
    need(sorted(shots, key=lambda k: shots[k]["tick"]) == ["00-title"]+[s[0] for s in STEPS], "shot order")
    match(shots["00-title"], dict(scene="res://main.tscn", mode="", room=0, bag=0, cash=0, left=520,
                                 lifetime=0, levels=dict.fromkeys(BASE, 0), focus="StartButton"), "clean title")
    cash, lifetime = 392, 1900
    for i, (name, change, collected, bag, focus, _) in enumerate(STEPS):
        cash += change
        lifetime += collected
        motor, tips, serviced = (3 if i >= 3 else 2), int(i >= 8), i >= 5
        pending = bag * (1 + tips)
        refund = 0 if serviced else 108 + 160 + 340 + (620 if motor == 3 else 0)
        label = "" if focus else (f"+${pending:,} pending" if pending else "Bag is empty")
        match(details["cashier"][i], dict(shot=name, cash=cash, bag=bag, lifetime=lifetime, pending=pending,
              pending_label=label, motor=motor, refund=refund, serviced=serviced,
              capacity=1815 if motor == 2 else 150015), name)
        shot = shots[name]
        lobby = i >= 10
        match(shot, dict(cash=cash, bag=bag, lifetime=lifetime, levels=dict(BASE, motor=motor, tips=tips),
                         room=0 if lobby else 2, left=0 if lobby else 1000000-(lifetime-1900),
                         scene="res://main.tscn" if lobby else "res://game/scale/grand_tour.tscn",
                         mode="shop" if focus else "", focus=focus), name)
        event = game["events"][i+2]
        need(shot["tick"] == event["tick"]+17 and shot["draw_us"] >= event["draw_us"], name+" chapter")
        if i+1 < len(STEPS):
            nxt = game["events"][i+3]
            need(shot["draw_us"] < nxt["draw_us"] and nxt["tick"]-shot["tick"] >= 77, name+" hold")
    need(game["ticks"]-shots["10-lobby-sale"]["tick"] >= 77, "final hold")
    need(shots["10-lobby-sale"]["tick"]-shots["09-resume"]["tick"] >= 94+60, "timed Lobby sale")
    return cash


def negative_controls(game, preset):
    for fault in ("wallet", "chapter", "refund", "label"):
        bad = deepcopy(game)
        if fault == "wallet":
            bad["shots"]["01-before-service-paid"]["cash"] += 1
            bad["details"]["cashier"][1]["cash"] += 1
        elif fault == "chapter":
            bad["chapters"].pop(7)
            bad["events"].pop(7)
        elif fault == "refund":
            bad["details"]["cashier"][4]["refund"] -= 620
        else:
            bad["details"]["cashier"][6]["pending_label"] = "+$18 pending"
        try:
            verify(bad, preset)
        except ValueError:
            continue
        raise ValueError(f"accepted corrupt {fault}")


def audit(root, sha):
    summary = read(root / "summary.json")
    need(re.fullmatch("[0-9a-fA-F]{64}", sha) and summary["sha256"].lower() == sha.lower(), "package SHA-256")
    match(summary, dict(route="cashier", assisted=True, staged=True), "summary")
    need(set(summary["runs"]) == {"normal", "low"}, "expected Normal and Low")
    # The launcher appends both helpers. Compare the entire exact input, including the hand actor.
    driver = b"\n".join((HERE / f"campaign-{tag}.gd.txt").read_bytes() for tag in ("walk", "cashier", "hand"))
    for preset in ("normal", "low"):
        folder = root / preset / "cashier"
        receipt = read(folder / "receipt.json")
        need(receipt == summary["runs"][preset], preset+" receipt vs summary")
        match(receipt, dict(route="cashier", preset=preset, revision=summary["revision"], shots=13, chapters=14,
                            probe=summary["runs"]["normal"]["probe"], observer=summary["runs"]["normal"]["observer"]),
              preset)
        need((folder / "capture.gd").read_bytes() == driver, "cashier driver changed")
        facts = MEDIA["audit"](folder, sha)
        game = read(folder / "campaign.json")
        cash = verify(game, preset)
        negative_controls(game, preset)
        print(f"{preset} PASS staged cashier, 13 shots, 14 chapters, final ${cash:,}, 4 corruptions rejected. "
              f"Capture holds {facts['long_holds']}, delayed chapters {facts['delayed_chapters']}, "
              f"missing {facts['missing_chapters']}. No pacing claim.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--sha256", required=True)
    args = parser.parse_args()
    audit(args.root, args.sha256)
