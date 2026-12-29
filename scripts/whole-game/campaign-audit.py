"""Read-only consistency audit of one private campaign-tour journey.

python -B scripts/whole-game/campaign-audit.py PATH/normal/journey --pickup-tips [--sha256 EXE_DIGEST]
Use --rehearsal only for the older async headless game.log + save/ fixture.
No engine or file writes. The package digest can be pinned to an external
receipt. This verifies agreement, not authenticity, frame content, individual
inputs, or the order/size of the sales within each floor.
"""

import argparse
import base64
import hashlib
import json
import re
import sys
from pathlib import Path

# Frozen connected route economics. Intentionally independent of game imports.
ROOMS = ("Hotel Lobby", "The After Hours", "Sunrise Ballroom", "Winter Garden",
         "Ocean Terminal", "Neon Arena", "Orbital Pavilion", "Aurora Grand Finale",
         "Ember Foundry", "Tidal Observatory", "Midnight Express")
TOTALS = [520, 1380] + [n * 1_000_000 for n in (1, 3, 10, 30, 60, 100, 40, 70, 100)]
PRICES = {
    "motor": (160, 340, 620, 1750, 3900, 8000, 18000, 36000, 52000, 68000, 86500),
    "tips": (120, 240, 520, 7680),
    "speed": (95, 220, 430, 20520),
    "wide": (85, 210, 420, 18360),
    "bag": (75, 185, 360, 16200),
}
BASE = dict(vacuum=1, motor=3, wide=1, speed=0, bag=0, tips=0, empty=0,
            walk=0, sprint=0, find=0, shock=0, overdrive=0, magnet=0)
EARLY_STORAGE = (84, 192, 1200, 100000, 220000, 520000, 1200000, 2500000, 4800000,
           8600000, 16000000, 25600000)


# Current and archived one-rate routes reach the same final storage.
STORAGE = (84, 192, 1200, 100000, 400000, 1100000, 3000000, 6000000,
                 13000000, 14500000, 16000000, 25600000)


def require(ok, context):
    if not ok:
        raise ValueError(context)


def unique(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "duplicate JSON property")
    return result


def parse(text):
    return json.loads(text, object_pairs_hook=unique)


def match(obj, where, **expected):
    for key, value in expected.items():
        got = obj[key]
        require(got == value and isinstance(got, bool) == isinstance(value, bool),
                f"{where}: {key} was {got!r}, expected {value!r}")


def checkpoint(folder):
    slots = []
    for i in range(2):
        path = folder / f"journey-{i}.save"
        digest, payload = path.read_bytes().split(b"\n", 1)
        require(hashlib.sha256(payload).hexdigest() == digest.decode().strip(), path.name + " checksum")
        data = parse(payload)
        match(data, path.name, format=1)
        require(type(data["seq"]) is int and data["seq"] > 0 and data["seq"] % 2 == i, "slot parity")
        slots.append(data)
    older, final = sorted(slots, key=lambda d: d["seq"])
    require(final["seq"] == older["seq"] + 1, "gap between checkpoints")
    return final


def capacity(levels, room, legacy=False):
    # The skate and all keys through this floor add slots. The last key
    # can be found en route to a station after the bag has already filled.
    storage = EARLY_STORAGE if legacy else STORAGE
    return storage[levels["motor"]] * (4 + levels["bag"]) // 4 + 15 + room - 1


def check_archived_denial(lines, buys):
    denied = [parse(line.split(" ",1)[1]) for line in lines if line.startswith("TOUR_DENIED ")]
    require(len(denied)==1, "one funded Winter denial")
    record = denied[0]
    wallet = buys[0]["after"]
    require(wallet>=3900 and buys[0]["tier"]==4, "solvent denial")
    match(record, "Winter refusal", room=3, tier=5, price=3900, before=wallet, after=wallet, motor=4, denials=1)
    match(record["gate"], "Winter gate", room=3, key="key102", label="Winter 25%", target=750000, cleaned=0)
    order = [line.split()[0] for line in lines if line.startswith(("TOUR_DENIED ", "TOUR_BUY ", "TOUR_FLOOR "))]
    require(order[:4]==["TOUR_FLOOR","TOUR_BUY","TOUR_DENIED","TOUR_BUY"], "refusal order")


def reconcile(lines, legacy=False, paced=False, pickup_tips=False):
    require(not (pickup_tips and legacy), "early multi-rate builds value keys on entry")
    require(not (paced and legacy), "paced requires one-rate")
    hotel = [s for s in lines if s.startswith(("HOTEL ", "CONNECTED "))]
    # Big Sweep can be afforded partway through a multi-piece pull. The first $27 tip has landed by then.
    for line, item, cost, bought, limit in zip(hotel, ("vacuum", "width"), (108, 85), (108, 166), (1, 6)):
        result = re.fullmatch(rf"HOTEL bought {item} for [$]{cost} with (\d+) remaining", line)
        require(result and bought <= 520-int(result[1]) < bought+limit, "hotel debit " + item)
    require(hotel[2:4] == ["HOTEL lobby 520/520, $531",
                          "CONNECTED The After Hours door after 520 pieces, $531"], "lobby receipts")
    after_club = 531 + 1380 * (2 if legacy else 1) + 350 + 80  # with the tips for the Lobby's finds and the dance tiles
    cash = after_club + 108  # service refunds the vacuum
    require(len(hotel) == 8 and hotel[4].startswith("HOTEL fan lane cleared, ")
            and hotel[6:] == [f"HOTEL club 1380/1380, ${after_club}",
                              f"CONNECTED Sunrise Ballroom door after 1380 pieces, ${cash}"], "service receipts")
    crossing = re.fullmatch(r"HOTEL crossed last 37: (\d+) -> (\d+) remaining, no Find", hotel[5])
    require(crossing and int(crossing[1]) > 37 >= int(crossing[2]), "hotel last sweep")
    levels = BASE.copy()
    events = iter((s.split(" ", 1)[0], parse(s.split(" ", 1)[1]))
                  for s in lines if s.startswith(("TOUR_BUY ", "TOUR_FLOOR ")))
    buys, reports, ledger = [], [], []
    for i in range(2, 11):
        # Older builds fixed the tip when loading the room. In this scripted
        # route every purchase precedes the first pickup on that floor.
        arrival_motor = levels["motor"]
        debit = 0
        if i > 2:
            for item, prices in PRICES.items():
                while levels[item] < len(prices) and cash >= prices[levels[item]]:
                    # Only the explicitly selected archival route had one Motor per room.
                    if paced and item=="motor" and levels[item]>=i+1:
                        break
                    price = prices[levels[item]]
                    levels[item] += 1
                    cash -= price
                    debit += price
                    tag, buy = next(events)
                    require(tag == "TOUR_BUY", "missing purchase in " + ROOMS[i])
                    match(buy, ROOMS[i], id=item, tier=levels[item], price=price, after=cash, room=i)
                    buys.append(buy)
        tag, report = next(events)
        require(tag == "TOUR_FLOOR", "unexpected purchase in " + ROOMS[i])
        motor = levels["motor"]
        paid = TOTALS[i] * (1 + levels["tips"])
        if legacy:
            paid = TOTALS[i] * (10 + levels["tips"]) // 10000
        key = 25 << min(5, (motor if pickup_tips else arrival_motor) - 3)
        cash += paid + key
        match(report, ROOMS[i], stage=i-2, ok=True, fault="", initial=TOTALS[i], removed=TOTALS[i],
              live=0, mode="caller", spent=0, model_upgrades=0, inspections=1, cash=cash,
              station_paid=paid, motor=min(4, motor), campaign_motor=motor)
        cap = capacity(levels, i, legacy)
        require(0 < report["holds"] <= report["pulses"] <= report["ticks"]
                and 0 < report["deposits"] <= report["pulses"]
                and report["deposits"] * cap >= TOTALS[i] > (report["deposits"]-1) * (cap-1)
                and report["walk_m"] > 0 and report["end_pull"]["count"] > 0, "drive " + ROOMS[i])
        reports.append(report)
        ledger.append(dict(room=i, name=ROOMS[i], spent=debit, paid=paid, key=key, cash=cash,
                           levels=levels.copy(), deposits=report["deposits"]))
    require(next(events, None) is None, "extra events")
    if paced:
        check_archived_denial(lines, buys)
        require(len(buys)==23 and [b["room"] for b in buys if b["id"]=="motor"]==list(range(3,11)), "drive ladder")
    elif not legacy:
        require(not any(s.startswith("TOUR_DENIED ") or (s.startswith("CHAPTER ") and "funded but locked" in s)
                        for s in lines), "unexpected funded refusal")
        require(len(buys) == 23 and all(b["room"] == 3 for b in buys), "all 23 purchases on Winter entry")
    return buys, reports, ledger, tuple(map(int, crossing.groups()))


def fresh_run(data):
    match(data["kit"], "one-rate wallet", rate_version=2)
    require(data["kit"].get("split_tips", 0) == 0, "orphan split deposit tier")
    # Gallery stamps once. The no-detours route never uses Port Mail,
    # restarts a run or buys a special fitting.
    match(data["travel"], "optional rewards", ticket=1, temper=0, riptide=False,
          skills=[0, 0, 0], elite=[0, 0, 0])
    match(data["marks"], "new run", closed_laps=0, perks=dict(money=0, bag=0, power=0, speed=0))


def saved(data, ledger, legacy):
    if not legacy:
        fresh_run(data)
    match(data, "journey", started=True, completed=True, current=10, visited=2047, ship=0, award=False)
    match(data["marks"], "progress", marks=TOTALS + [0]*3, lifetime=sum(TOTALS), run=0, lap=0, new_games=0)
    require(not any(data["marks"]["perks"].values()), "unexpected permanent perks")
    match(data["travel"], "medals", medals=511, laps=0)
    wall = ["skate", "remote"] + [f"key{k}" for k in range(101, 110)]
    require(set(data["wall"]) == set(wall) and all(data["wall"][k] is True for k in wall), "guest keys")
    cash, levels = ledger[-1]["cash"], ledger[-1]["levels"]
    match(data["kit"], "wallet", cash=cash, levels=levels, serviced=True, count=0, hotel_count=0,
          hotel_due=0, carry=0, split_tail=0)
    hotel = data["hotel"]
    match(hotel, "hotel", levels=levels, cash=cash, bag=0, pending=0, cleared=[True, True],
          relic=True, remote=True, fan=True, ending=True)
    require(len(hotel["masks"]) == 2 and len(data["rooms"]) == 9 and len(data["clocks"]) == 11, "room count")
    match(data["rooms"]["2"], "portraits", gallery_found=7, gallery_mask=7)
    for i, total in enumerate(TOTALS):
        if i < 2:
            blob, length = hotel["masks"][i], total
        else:
            room = data["rooms"][str(i)]
            match(room, ROOMS[i], live=0, total=total, lost_key=True)
            blob, length = room["columns"], 96000
        require(base64.b64decode(blob, validate=True) == bytes(length), "live paper in " + ROOMS[i])
        clock = data["clocks"][i]
        match(clock, ROOMS[i], total=total, removed=total, baseline=0)
        require(clock["usec"] > 0 and min(clock["counts"]) >= 0 and sum(clock["counts"]) == total,
                "pace " + ROOMS[i])
        if not legacy or "stats" in clock:
            paid = (520, 2760 if legacy else 1380)[i] if i < 2 else ledger[i-2]["paid"]
            match(clock["stats"], ROOMS[i], paid=paid, partial=False, times=[], uses=0)


def chapters(lines):
    tags = [re.sub(r" at tick \d+ wall_ms \d+$", "", s[8:]) for s in lines if s.startswith("CHAPTER ")]
    index = -1
    for i, title in enumerate(ROOMS[2:], 2):
        notes = ["Full floor", "Held suction", "70 percent, exit locked", "Paid in full"]
        for extra in ("Found the guest key", "First unload"):
            require(tags.count(title + " / " + extra) == 1, title + ": " + extra)
        if i == 2:
            notes += ["portraits-required", "gallery-complete", "return-to-lobby",
                      "Return to title and reload", "Resume confirmed"]
        notes.append("report")
        if i == 10:
            notes += ["Return to title and reload", "Resume confirmed"]
        for note in notes:
            label = title + " / " + note
            require(tags.count(label) == 1 and tags.index(label) > index, label)
            index = tags.index(label)
    require(tags.index("Midnight Express / report") < tags.index("Last Stop / All eleven rooms")
            < tags.index("Midnight Express / Return to title and reload"), "Last Stop order")
    return tags


def gallery(shots, wallet):
    names = ["clear", "portraits-required", "uncovered-2", "uncovered-1", "uncovered-0",
             "portrait-2", "portrait-1", "portrait-0", "gallery-complete", "return-to-lobby",
             "resume-title", "resume-play", "return-away", "restored", "report"]
    last = -1
    for name in names:
        shot = shots["tour-03-" + name]
        require(shot["tick"] > last, "gallery order " + name)
        last = shot["tick"]
        room = 0 if name in ("resume-title", "resume-play", "return-away") else 2
        match(shot, name, room=room, cash=wallet, bag=0, left=0, levels=BASE, lifetime=sum(TOTALS[:3]))


def first_sale(shots, tag, row, begin):
    i = row["room"]
    first = shots[tag+"first-sale"]
    key_tick = shots[tag+"key-1"]["tick"]
    require(shots[tag+"entry"]["tick"] < first["tick"] < shots[tag+"clear"]["tick"], tag+"sale order")
    cap = capacity(row["levels"], i)
    count = TOTALS[i] - first["left"]
    earned = key_tick < first["tick"]
    require(min(cap-1, TOTALS[i]) <= count <= min(cap if earned else cap-1, TOTALS[i]),
            tag+"first unload before full bag or clear")
    proceeds = count * (1+row["levels"]["tips"])
    match(first, tag+"first sale", bag=0, cash=begin+proceeds+(row["key"] if earned else 0),
          lifetime=sum(TOTALS[:i])+count)


def winter_receipts(shots, wallet):
    prefix = "tour-04-"
    require(prefix+"motor-5-denied" not in shots, "unexpected Winter refusal shot")
    last = shots["tour-03-report"]["tick"]
    for tier in range(4, 12):
        wallet -= PRICES["motor"][tier-1]
        shot = shots[prefix+"motor-"+str(tier)]
        match(shot, f"Winter Motor {tier}", room=3, left=TOTALS[3], bag=0, cash=wallet,
              levels=dict(BASE, motor=tier), lifetime=sum(TOTALS[:3]))
        require(last < shot["tick"], f"Winter Motor {tier} order")
        last = shot["tick"]
    receipt = shots[prefix+"receipt"]
    levels = {**BASE, **{item: len(prices) for item, prices in PRICES.items()}}
    wallet -= sum(sum(prices[BASE[item]:]) for item, prices in PRICES.items() if item != "motor")
    match(receipt, "Winter receipt", room=3, left=TOTALS[3], bag=0, cash=wallet,
          levels=levels, lifetime=sum(TOTALS[:3]))
    require(last < receipt["tick"] < shots[prefix+"entry"]["tick"], "Winter purchases before cleaning")


def recorded(folder, lines, final, buys, reports, ledger, crossing, digest, paced=False):
    proof = parse((folder / "receipt.json").read_bytes())
    campaign = parse((folder / "campaign.json").read_bytes())
    shots = campaign["shots"]
    tags = chapters(lines)
    require(proof["preset"] in ("normal", "low") and proof["foreground_samples"] > 0, "private desktop sampling")
    low = proof["preset"] == "low"
    for field in ("sha256", "probe", "observer"):
        require(re.fullmatch(r"[a-fA-F0-9]{64}", proof[field]), "receipt " + field)
    for actor in ("campaign-tour", "floor-walk"):
        source = Path(__file__).with_name(actor + ".gd.txt")
        require(proof["actors"][actor].lower() == hashlib.sha256(source.read_bytes()).hexdigest(),
                "observer source differs from captured copy: " + actor)
    if digest:
        require(proof["sha256"].lower() == digest.lower(), "unexpected package")
    match(proof, "receipt", route="journey", exit=0, clip_same=True, private_desktop=True,
          shots=len(shots), chapters=len(tags), dropped=0)
    match(campaign, "campaign", route="journey", low=low, staged=False, timescale=1, assisted=True, fixed=True,
          chapters=tags, **{"pass": True})
    match(campaign["details"], "details", reports=reports, purchases=buys)
    match(campaign["marks"]["hotel_last_sweep"], "last 37", before=crossing[0], after=crossing[1])
    require(f"JOURNEY PASS {campaign['ticks']}" in lines, "missing final host pass")
    match(final["hotel"]["settings"], "save preset", low_graphics=low)
    snaps = {}
    last = -1
    for line in lines:
        if not line.startswith("SNAP "):
            continue
        m = re.fullmatch(r"SNAP ([\w-]+) \(\d+, \d+\) (\{.*\})", line)
        require(m and m[1] not in snaps, "invalid/duplicate SNAP")
        name, info = m[1], parse(m[2])
        snaps[name] = info
        require((folder / (name + ".png")).stat().st_size > 0, "missing capture " + name)
        require(last < info["tick"] <= campaign["ticks"] and info["levels"]["find"] == 0, name)
        last = info["tick"]
    require(snaps == shots, "SNAP / campaign mismatch")
    match(shots["00-title"], "new title", lifetime=0, cash=0, bag=0, room=0, left=520,
          levels=dict.fromkeys(BASE, 0))
    gallery(shots, ledger[0]["cash"])
    if not paced:
        winter_receipts(shots, ledger[0]["cash"])
    else:
        denied = shots["tour-04-motor-5-denied"]
        match(denied, "locked Motor V", room=3, cash=buys[0]["after"], bag=0, left=TOTALS[3], focus="Buy_motor", mode="shop",
              lifetime=sum(TOTALS[:3]), levels=dict(BASE,motor=4))
        require(shots["tour-04-motor-4"]["tick"] < denied["tick"] < shots["tour-04-receipt"]["tick"],
                "denial after IV before other purchases")
        anchor = "Winter Garden / Motor V funded but locked"
        require(tags.count(anchor)==1 and tags.index("Winter Garden / Motor 4 installed") < tags.index(anchor)
                < tags.index("Winter Garden / Full floor"), "missing refusal chapter")
        for i in range(3,11):
            prefix = f"tour-{i+1:02d}-"
            require(shots[prefix+"motor-"+str(i+1)]["tick"] < shots[prefix+"receipt"]["tick"]
                    < shots[prefix+"entry"]["tick"], "drive installed before cleaning")
            match(shots[prefix+"receipt"],prefix+"receipt",room=i,levels=ledger[i-2]["levels"],
                  cash=ledger[i-2]["cash"]-ledger[i-2]["paid"]-ledger[i-2]["key"],bag=0,left=TOTALS[i])
    for buy in buys:
        if buy["id"] == "motor":
            tag = f"tour-{buy['room']+1:02d}-motor-{buy['tier']}"
            match(shots[tag], tag, room=buy["room"], cash=buy["after"], bag=0, left=TOTALS[buy["room"]])
            match(shots[tag]["levels"], tag, motor=buy["tier"])
    match(shots["08-ballroom-report"], "after service", room=1, left=0, lifetime=1900,
          cash=2449, bag=0, levels=BASE)
    for row in ledger:
        i = row["room"]
        tag = f"tour-{i+1:02d}-"
        begin = row["cash"] - row["paid"] - row["key"]
        match(shots[tag+"entry"], tag+"entry", room=i, left=TOTALS[i], cash=begin, bag=0,
              levels=row["levels"], lifetime=sum(TOTALS[:i]))
        for label in ("held", "key-1", "first-sale"):
            match(shots[tag+label], tag+label, room=i, levels=row["levels"])
        first_sale(shots, tag, row, begin)
        for label in ("clear", "report"):
            match(shots[tag+label], tag+label, room=i, left=0, cash=row["cash"], bag=0,
                  levels=row["levels"], lifetime=sum(TOTALS[:i+1]))
    for tag, room, row in (("tour-03-", 0, ledger[0]), ("tour-11-", 10, ledger[-1])):
        match(shots[tag+"resume-play"], tag+"Resume", room=room, left=0, bag=0, cash=row["cash"],
              levels=row["levels"], lifetime=sum(TOTALS[:row["room"]+1]))
    match(shots["tour-03-restored"], "return away", room=2, left=0, cash=ledger[0]["cash"])
    match(shots["tour-11-last-stop"], "finish", room=10, left=0, cash=ledger[-1]["cash"])
    return dict(sha256=proof["sha256"], revision=proof["revision"], preset=proof["preset"],
                shots=len(shots), chapters=len(tags), host_ticks=campaign["ticks"])


def audit(folder, rehearsal=False, digest=None, paced=False, pickup_tips=False):
    lines = (folder / ("game.log" if rehearsal else "godot.log")).read_text(encoding="utf-8-sig").splitlines()
    require(not any(s.startswith(("ERROR:", "SCRIPT ERROR:", "CAMPAIGN FAILURE")) for s in lines),
            "error in observer log")
    final = checkpoint(folder / ("save" if rehearsal else "shift"))
    # Only the explicitly selected old source rehearsal predates rate_version.
    legacy = rehearsal and "rate_version" not in final["kit"]
    # An old save flag alone cannot establish a sales restriction. Check the actual transactions.
    if paced:
        require(final.get("drives_paced") is True, "archived paced recording missing its run flag")
    buys, reports, ledger, crossing = reconcile(lines, legacy, paced, pickup_tips)
    saved(final, ledger, legacy)
    if rehearsal:
        require(not digest and f"RESULT true count {87 if paced else 86} reports 9 purchases 23" in lines, "async result")
        source = dict(rehearsal=True, chapters=len(chapters(lines)), package_verified=False)
    else:
        source = recorded(folder, lines, final, buys, reports, ledger, crossing, digest, paced)
    return dict(source=source, tip_at="pickup" if pickup_tips else "entry", seq=final["seq"], lifetime=sum(TOTALS), ballroom_wallet=3829 if legacy else 2449,
                buys=len(buys), tour_spent=sum(b["price"] for b in buys),
                tour_paid=sum(r["paid"] for r in ledger), guest_keys=sum(r["key"] for r in ledger),
                tour_deposits=sum(r["deposits"] for r in ledger), wallet=final["kit"]["cash"],
                floors=[{k: v for k, v in row.items() if k != "levels"} for row in ledger])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--sha256", help="require this independently supplied Windows executable digest")
    parser.add_argument("--paced",action="store_true",help="archived recordings only, require the earlier one-Motor-per-room ladder and funded refusal")
    parser.add_argument("--rehearsal", action="store_true", help="older headless fixture, no native receipts")
    parser.add_argument("--pickup-tips",action="store_true",help="require the motor fitted at each key pickup, after shopping")
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.folder, args.rehearsal, args.sha256, args.paced, args.pickup_tips), indent=2))
    except (KeyError, TypeError, ValueError, IndexError, OSError, StopIteration) as error:
        sys.exit(f"campaign audit failed: {error or type(error).__name__}")
