"""Offline economy model. Run python scripts/tour-pacing.py [--perfect] [--service] [--miss-first].

No engine, save access, random draws or wall-clock measurements. Read the
tables from this checkout. Arithmetic mirrors Tour and GrandTour. A pulse
yield model replaces Field.pull, so these are scenarios, not playtest data.
"""
from argparse import ArgumentParser
from ast import literal_eval
from dataclasses import asdict, dataclass, field, replace
from json import dumps
from math import ceil, floor
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1] / "game/scale"
TOUR = (ROOT / "tour.gd").read_text(encoding="utf-8")


def table(name):
    match = re.search(rf"^const {name} := (.*)$", TOUR, re.M)
    if not match:
        raise ValueError(f"Update model for changed Tour table {name}")
    return literal_eval(match[1])


NAMES, TOTALS, POWER = map(table, ("NAMES", "TOTALS", "BASE_POWER"))
PRICES, STEPS = map(table, ("FITTING_PRICES", "PRICE_STEPS"))
SPECIAL = {"tips": table("TIP_PRICE_STEPS"), "shock": table("SHOCK_PRICE_STEPS")}
# Match the earned prestige path through Harvest. Spend at most one previous
# perfect-clear medal per room. No auto-transfer on this 2/2/1 route.
PROMOTE = (0, 0, 1, 1, 2)
MASTERY = (2, 1, 1, 1, 0, 2, 0, 2)


@dataclass(frozen=True)
class Pace:
    # Hit streak and fill proxies follow verify/focused/tour_pacing.gd.
    hits: int = 26
    reposition: float = 2.1
    fill: float = .68
    tail: float = .18
    search: float = 55
    decisions: float = 25
    buy: float = 7
    service_walk: float = 45


REGULAR = Pace()
PROFILES = {
    "regular": REGULAR,
    "leisurely": Pace(15, 2.8, .50, .10, 100, 45),
    "fluent": Pace(65, 1.5, .90, .34, 25, 12),
    "half yield": replace(REGULAR, fill=.34, tail=.09),
    "double search": replace(REGULAR, search=110),
    "short bursts": replace(REGULAR, hits=12),
    "sparse targets": replace(REGULAR, hits=8, fill=.20, tail=.04, search=100),
}


def price(item, tier, rank):
    if item == "motor":
        return 50 << (rank + tier)
    return PRICES[item] * SPECIAL.get(item, STEPS)[tier]


@dataclass
class Kit:
    rank: int = 0
    cash: int = 0
    tenths: int = 0
    levels: dict = field(default_factory=lambda: dict.fromkeys(table("UPGRADE_IDS"), 0))
    skills: list = field(default_factory=lambda: [0, 0, 0])
    elite: list = field(default_factory=lambda: [0, 0, 0])

    def capacity(self, stage):
        storage = min(8, max(0, max(TOTALS[:stage+1])//10_000_000 - 1))
        base = (200000 + 50000*self.levels["motor"]) * max(1 << self.rank, storage+self.rank)
        if self.skills[2]:
            base *= 2
        return base + base//4 * self.levels["bag"]

    def sell(self, taken, bag):
        units = taken//1000 - (taken-bag)//1000
        paid, self.tenths = divmod(units*(10+self.levels["tips"])+self.tenths, 10)
        self.cash += paid
        return paid

    def shop(self, strategy, final, resetting):
        # At each stop buy the next affordable item. A motor bought just
        # before a promotion would disappear before its first use.
        orders = {
            "motor": ["motor"]*4 + list(PRICES)*4,
            "shock": ["tips", "motor", "shock", "speed", "bag", "empty", "wide",
                      "motor", "tips", "shock", "shock", "shock", "speed", "empty",
                      "motor", "motor"] + list(PRICES)*4,
        }
        desired = dict.fromkeys(self.levels, 0)
        bought = []
        for item in orders[strategy]:
            desired[item] += 1
            tier = self.levels[item]
            if tier >= min(4, desired[item]) or (final and resetting and item == "motor"):
                continue
            cost = price(item, tier, self.rank)
            if cost <= self.cash:
                self.cash -= cost
                self.levels[item] += 1
                bought.append((item, tier+1, cost))
            elif strategy=="shock" and self.rank==3 and item=="shock" and tier>=2 and not final:
                # At rank three save for III/IV rather than draining the reserve
                # on cheaper alternatives at every station visit.
                break
        return bought

    def power(self, flow):
        m = self.levels["motor"]
        base = int(POWER[self.rank]*(1+m*.45+m*m*.035)*(1+self.skills[0]*.25))
        return base + int(base*flow*.25)

    def charge(self):
        return (16 if self.elite[2] else 32) - 2*self.levels["shock"]


def room(stage, k, strategy, pace, perfect=False, service=False, keys=False, primary=False,
         skip_promotions=False, miss_first=False):
    total = TOTALS[stage]
    # Miss Sunrise, then spend one promotion per full exit from Winter
    # through Aurora. The fifth point is earned at the 100M Aurora exit.
    resetting = not skip_promotions and (not miss_first or stage > 0) and k.rank < len(PROMOTE)
    goal = total if resetting or perfect or stage in (5, 8) else int(.7*total)
    machine = stage if stage >= 6 and k.rank == 5 else k.rank
    speed = 3.4 * (1.2 if k.elite[0] else 1.)
    levels = k.levels
    start = k.cash
    purchases = []
    taken = bag = stops = paid = charge = pulses = casts = strikes = chain = streak = 0
    active = travel = gaps = cooldown = recovery = empty = 0.
    # Optional annexes use separate 3x640 scraps. Use primary only in
    # each annex and preserve the earned charge without inventing cash.
    detour = 0.
    claimed = service and stage in (4, 7, 8)
    if claimed:
        clicks = 3*ceil(640/(32+8*levels["motor"]+6*levels["wide"]))
        detour = pace.service_walk + clicks*(.1-.01*levels["speed"])
        charge = min(clicks, k.charge()*(2 if k.elite[2]>=2 else 1))
    while taken < goal:
        flow = chain//6
        power = k.power(flow)
        burst = not primary and charge >= k.charge() and recovery <= 1e-8
        alt = not primary and not burst and k.rank >= 2
        if burst:
            power *= 8+4*levels["shock"]
            charge -= k.charge()
            recovery = .6
            casts += 1
        else:
            charge = min(charge+1, k.charge()*(2 if k.elite[2]>=2 else 1))
        if alt:
            if k.rank >= 4:
                power *= 2
            if machine == 2:
                power += power*flow//10
            if machine == 6:
                power += int(power*flow*.35)
            if cooldown <= 1e-8 and machine in (5, 8):
                power *= 3 if machine==5 else 4
                cooldown = 1.2 if machine==5 else (.5 if claimed else .7)
                strikes += 1
        if claimed and stage == 8 and machine != 8:
            power += power//4  # Express part for non-Piston tools, before Easy Empty.
        if empty > 1e-8:
            power += power//2
        # Spatial reach/radius and aim are folded into yield. In particular
        # there is no invented direct power multiplier for wider brushes.
        fraction = pace.tail if taken >= .97*total else pace.fill
        hit = min(max(1, floor(power*fraction)), k.capacity(stage)-bag, total-taken)
        if hit <= 0 or pulses > 2_000_000:
            raise ValueError("non-progressing route")
        taken += hit
        bag += hit
        pulses += 1
        chain = min(24, chain+(2 if k.elite[0]>=2 else 1))
        streak += 1
        # A player substitutes a Q action for a sweep slot, with no
        # simultaneous clicks. Pause menus do not advance recovery.
        dt = .1-.01*levels["speed"]
        active += dt
        end = taken >= goal
        deposit = bag == k.capacity(stage) or end
        armed = 0.
        if deposit:
            stops += 1
            payment = k.sell(taken, bag)
            paid += payment
            bag = 0
            if payment:
                armed = 2.*levels["empty"]
            if stage < 8 or not end:
                for item,tier,cost in k.shop(strategy, end, resetting):
                    purchases.append((item,tier,cost,taken))
            # Easy Empty is armed by the sale at the pre-purchase tier.
            # See below for the actual armed duration on the next hit.
            travel += 20/speed+2
            dt += 20/speed+2
        elif not end and streak >= pace.hits:
            dt += pace.reposition
            gaps += pace.reposition
        if deposit or streak >= pace.hits:
            streak = 0
            if dt >= (4. if k.elite[0]>=3 else 1.2):
                chain = 0
        cooldown = max(0.,cooldown-dt)
        recovery = max(0.,recovery-dt)
        empty = armed or max(0.,empty-dt)
    # Optional room key is credited late. It has no direct clearance effect.
    key = (25 << k.rank) if keys else 0
    k.cash += key
    spent = sum(p[2] for p in purchases)
    assert k.cash == start+paid+key-spent and bag == 0 and goal <= taken <= total
    travel += 18/speed
    search = pace.search if goal == total else 0.
    menus = pace.decisions + len(purchases)*pace.buy
    seconds = active+travel+gaps+menus+search+detour
    result = dict(room=NAMES[stage], rank=k.rank, target=goal, taken=taken, pulses=pulses,
                  Q=casts, charged_drives=strikes, sales=stops, sales_usd=paid, key_usd=key,
                  spent=spent, wallet=k.cash, forfeited=k.cash if resetting else 0,
                  purchases=purchases, levels=levels.copy(), active=active, gaps=gaps,
                  travel=travel, menus=menus, search=search, annex=detour, seconds=seconds)
    if resetting:
        assert taken==total and total >= TOTALS[k.rank]
        k.skills[PROMOTE[k.rank]] += 1
        k.rank += 1
        k.cash = k.tenths = levels["motor"] = 0
    return result


def route(strategy, pace, **options):
    kit = Kit()
    rows = []
    stars = 0
    for index in range(9):
        if index and sum(kit.elite) < stars:
            kit.elite[MASTERY[sum(kit.elite)]] += 1
        row = room(index,kit,strategy,pace,**options)
        rows.append(row)
        stars += int(row["taken"]==TOTALS[index])
    assert (kit.skills, kit.rank) == (([0,0,0], 0) if options.get("skip_promotions") else ([2,2,1], 5))
    assert sum(r["sales_usd"]+r["key_usd"]-r["spent"]-r["forfeited"] for r in rows)==kit.cash
    return rows


def aurora_storage():
    """Fixed rank-zero kit, only interrupt at full bag, sell the rest on exit."""
    kit = Kit()
    kit.levels.update(motor=4, bag=4)
    rows = {}
    for name, capacity in (("before", kit.capacity(0)), ("after", kit.capacity(5))):
        rows[name] = dict(capacity=capacity, interruptions=(TOTALS[5]-1)//capacity,
                          deposits=ceil(TOTALS[5]/capacity))
    return rows


def check():
    assert len(NAMES)==len(TOTALS)==9 and sum(TOTALS)==414_000_000
    assert [price("shock",j,3) for j in range(4)]==[150,900,5400,24000]
    assert [price("tips",j,1) for j in range(4)]==[120,480,1920,7680]
    kit = Kit()
    kit.levels["tips"] = 1
    assert kit.sell(999,999)==0 and kit.sell(1000,1)==1 and kit.sell(10000,9000)==10
    assert kit.tenths==0 and kit.power(4)==1300 and kit.capacity(0)==200000
    assert [r["interruptions"] for r in aurora_storage().values()] == [124, 15]
    rows = route("shock", REGULAR, perfect=True, service=True)
    assert sum(r["taken"] for r in rows)==414_000_000 and rows[8]["charged_drives"]>0
    assert rows[0]["sales_usd"]==1080 and rows[0]["spent"]==740
    assert ("shock",4,24000,24000000) in rows[3]["purchases"]
    late = route("shock", REGULAR, miss_first=True)
    assert [r["rank"] for r in late] == [0,0,1,2,3,4,5,5,5]
    assert late[0]["target"] == 700_000 and late[5]["taken"] == 100_000_000
    assert all(r["taken"] == TOTALS[i] for i,r in enumerate(late) if 1 <= i <= 5)


def main():
    p = ArgumentParser(description=__doc__)
    policy = p.add_mutually_exclusive_group()
    policy.add_argument("--skip-promotions",action="store_true",help="stay at rank zero and keep motors and cash throughout")
    policy.add_argument("--miss-first",action="store_true",help="skip Sunrise prestige, promote at Winter through Aurora, enter Ember at rank five")
    p.add_argument("--perfect",action="store_true",help="clear every room even at exits where prestige is skipped")
    p.add_argument("--service",action="store_true",help="take three optional annex jobs on entry")
    p.add_argument("--keys",action="store_true",help="assume one lost key collected at every exit")
    p.add_argument("--primary",action="store_true",help="disable RMB and Q for comparison")
    p.add_argument("--json",action="store_true",help="include per-sale purchase detail and all scenarios")
    options = vars(p.parse_args())
    raw = options.pop("json")
    check()
    data = {s:{name:route(s,pace,**options) for name,pace in PROFILES.items()} for s in ("motor","shock")}
    if raw:
        print(dumps(dict(simulation_only=True, options=options, pace={n:asdict(v) for n,v in PROFILES.items()},
                         routes=data, aurora_rank_zero_motor_bag_iv=aurora_storage())))
        return
    print("SIMULATION ONLY | Fresh Grand Tour |", options)
    print("Separate rank-zero comparison | Aurora 100M, Motor IV, Bag IV, final deposit included:", aurora_storage())
    if options["skip_promotions"]:
        print("No prestige. Keep earnings and equipment. Aurora and Midnight require perfect clears.")
    elif options["miss_first"]:
        print("Skip Sunrise prestige. Keep the motor and wallet, then promote at every full exit from Winter through Aurora.")
        print("Turbine x2, Intake x2, Logistics I. Earn the fifth rank at the 100M Aurora exit, before Ember.")
    else:
        print("Prestige: Turbine x2, Intake x2, Logistics I at the first five exits.")
    print("Full clears throughout." if options["perfect"] else "Exit at quota unless promoting or a perfect clear is required.")
    print("Shop at deposits, spend before resets. Shock route reserves cash for III/IV at rank three. No inherited fittings.")
    print("Model: seconds. 20 m + 2 s per sale, 18 m exit, final 3% at tail yield. No hotel, loading or breaks.")
    print("RMB at rank 2+, Q when ready unless --primary. No field geometry or radius bonus converted to power.")
    print("No gallery, Polar wind, shortcuts or shutter delays. Service uses primary, 3 x 640 scraps and assumed detour time.")
    for name,pace in PROFILES.items():
        print(name,asdict(pace))
    for strategy,cases in data.items():
        rows = cases["regular"]
        print("\n",strategy.upper(),"FIRST     min   paid$  buy$   exit$  trips  Q  fittings (motor,wide,speed,bag,tips,empty,shock)")
        for r in rows:
            print(f"{r['room']:21} {r['seconds']/60:5.1f} {r['sales_usd']:6} {r['spent']:6} {r['wallet']:7} {r['sales']:5} {r['Q']:4}",
                  "".join(str(n) for n in r["levels"].values()))
        print("Totals", {k:round(sum(r[k] for r in rows),2) for k in
              ("taken","spent","forfeited","sales","active","gaps","travel","menus","search","annex")})
        for r in rows:
            for item,tier,cost,at in r["purchases"]:
                if item=="shock" and tier==4:
                    print(f"Shockwave IV: ${cost:,} at {at:,} in {r['room']}")
        for name,route_rows in cases.items():
            minutes = sum(r["seconds"] for r in route_rows)/60
            verdict = "short" if minutes<120 else ("long" if minutes>180 else "in range")
            print(f"{name:15} {minutes:6.1f} min | {verdict} | gap to 120 min {120-minutes:+.1f}")


if __name__=="__main__":
    main()
