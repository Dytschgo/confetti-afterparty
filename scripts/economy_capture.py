"""Integrity checks shared by the focused runner and the economy report.

Godot owns the prices, rules and simulated decisions. Here we reconcile its
receipts against the totals and ensure the report can consume the evidence.
"""
import hashlib
import itertools
import json
import math
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
CASES = ("economy_sp", "economy_cash")
JS_MAX_INT = 2**53 - 1
AWARDS = {"start": "start", "quarter": "clear", "clear": "clear",
          "finale_bonus": "finale_bonus", "game": "win", "set": "set_bonus"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def _objects(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "duplicate JSON field")
    return result


def _bad_number(value):
    raise ValueError(f"invalid JSON number {value}")


def read_json(path):
    return json.loads(Path(path).read_bytes(), object_pairs_hook=_objects, parse_constant=_bad_number)


def _ints(row, fields):
    for key in fields.split():
        require(type(row[key]) is int and 0 <= row[key] <= JS_MAX_INT, f"{key} must be a non-negative safe integer")


def _name(value):
    require(isinstance(value, str) and value.strip(), "expected a name")
    return value


def _rows(rows, required=()):
    require(isinstance(rows, list) and rows, "expected a non-empty list")
    ids = [_name(row["id"]) for row in rows]
    require(len(set(ids)) == len(ids), "duplicate IDs")
    require(set(required) <= set(ids), f"missing {sorted(set(required) - set(ids))}")
    return dict(zip(ids, rows))


def _sources(row, totals):
    _ints(row["sources"], " ".join(AWARDS))
    _ints(row, "earned")
    require(row["sources"] == totals and row["earned"] == sum(totals.values()),
            "SP receipts do not reconcile with cumulative sources or earnings")


def _sp(data, changed):
    model = data["model"]
    _ints(model, "start clear finale_bonus win set_bonus max_earned max_spent reset_price pair_level works_total")
    require(model["max_earned_applies_to"] == "legacy_credit_only", "review changed SP cap rules")
    ids = ["find", *model["actives"], *model["passives"]]
    require(len(set(ids)) == len(ids), "duplicate skill IDs")
    goals = _rows(data["goals"], ["whole_tree"])
    tree_cost = goals["whole_tree"]["cost"]
    quotes = {(step["id"], step["rank"]): step["cost"] for step in goals["whole_tree"]["steps"]}
    for goal in goals.values():
        _name(goal["name"])
        _ints(goal, "cost")
        require(goal["steps"], "missing goal purchases")
        bought = {}
        for purchase in goal["steps"]:
            _ints(purchase, "rank cost")
            skill, rank = purchase["id"], purchase["rank"]
            require(skill in ids and rank == bought.get(skill, 0) + 1, "unknown skill or invalid rank")
            require(quotes[skill, rank] == purchase["cost"], "goal and full tree prices disagree")
            bought[skill] = rank
            require(isinstance(purchase["unlocks"], list), "invalid skill unlocks")
            for free in purchase["unlocks"]:
                require(free in model["passives"] and free not in bought, "invalid or duplicate passive unlock")
                bought[free] = 1
        require(goal["ranks"] == bought and all(type(n) is int for n in goal["ranks"].values()),
                f"purchases do not match ranks for {goal['id']}")
        require(sum(p["cost"] for p in goal["steps"]) == goal["cost"] <= tree_cost,
                f"goal cost mismatch for {goal['id']}")
    require(set(goals["whole_tree"]["ranks"]) == set(ids), "whole tree omits skills")
    require(changed or tree_cost == model["max_spent"], "inconsistent whole tree cost")
    require(isinstance(data["loadouts"], list) and data["loadouts"], "empty loadout distribution")
    last = -1
    for group in data["loadouts"]:
        _ints(group, "cost count")
        require(group["count"] and last < group["cost"] <= tree_cost, "invalid loadout distribution")
        last = group["cost"]
    if "boss_slots" in goals:
        require(goals["boss_slots"]["cost"] == data["loadouts"][0]["cost"],
                "cheapest max loadout does not match boss goal")
        ranks, full = goals["boss_slots"]["ranks"], goals["whole_tree"]["ranks"]
        combinations = math.prod(math.comb(len(group), sum(ranks.get(k) == full[k] for k in group))
                                 for group in (model["actives"], model["passives"]))
        require(sum(b["count"] for b in data["loadouts"]) == combinations, "incomplete loadout coverage")
    paths = _rows(data["paths"], ["straight", "middle", "completionist"])
    full_path = paths.pop("completionist")
    require(changed or full_path["earned"] == model["max_earned"], "review legacy credit limit")
    stages = _rows(full_path["stages"])
    order = list(stages)
    require(order[0] == "start" and order[-2:] == ["works", "boss"], "invalid campaign endpoints")
    available = {}
    for path in [full_path, *paths.values()]:
        _name(path["name"])
        _name(path["description"])
        require(list(_rows(path["stages"])) == order, f"wrong stage order for {path['id']}")
        totals = dict.fromkeys(AWARDS, 0)
        seen, arcade_cash = set(), 0
        for stage in path["stages"]:
            _name(stage["name"])
            _ints(stage, "delta arcade_cash")
            require(stage["arcade_cash"] >= arcade_cash, "arcade earnings decreased")
            arcade_cash = stage["arcade_cash"]
            before = sum(totals.values())
            require(isinstance(stage["events"], list), "missing SP receipts")
            local = set()
            for event in stage["events"]:
                key, source = _name(event["key"]), event["source"]
                _name(event["name"])
                _ints(event, "sp units")
                require(source in AWARDS and event["units"] == 1 and event["sp"] == model[AWARDS[source]],
                        f"incorrect award for {key}")
                require(type(event["optional"]) is bool and
                        (not event["optional"] or source in ("game", "set")), f"invalid optional flag for {key}")
                require(isinstance(event["requires"], list) and set(event["requires"]) <= local,
                        f"missing or out-of-order prerequisite for {key}")
                # The extra finale award and its clear share a single stamp.
                token = (key, source)
                require(token not in seen, f"duplicate award for {key}")
                if path["id"] == "completionist":
                    available[token] = (stage["id"], event)
                else:
                    require(available.get(token) == (stage["id"], event), f"inconsistent receipt for {key}")
                local.add(key)
                seen.add(token)
                totals[source] += event["sp"]
            require(stage["delta"] == sum(totals.values()) - before, "incorrect stage SP gain")
            _sources(stage, totals)
        _sources(path, totals)
        _ints(path, "arcade_cash")
        require(arcade_cash == path["arcade_cash"], "arcade earnings disagree")
        reached = {key: next((s["id"] for s in path["stages"] if s["earned"] >= g["cost"]), None)
                   for key, g in goals.items()}
        require(path["reached"] == reached, f"incorrect goal checkpoints for {path['id']}")
        mandatory = {key for key, (_, event) in available.items() if not event["optional"]}
        require(mandatory <= seen and (path["id"] != "straight" or seen == mandatory),
                f"required receipts disagree with {path['id']}")
        before, works = path["stages"][-3:-1]
        require([w["percent"] for w in path["works"]] == [0, 25, 50, 75, 100],
                "missing Works checkpoints")
        for index, row in enumerate(path["works"]):
            _ints(row, "percent swept spendable at_detonation catch_up")
            require(row["swept"] * 100 == model["works_total"] * row["percent"] and
                    row["spendable"] == before["earned"] + index * model["clear"] and
                    row["spendable"] + row["catch_up"] == row["at_detonation"] == works["earned"],
                    "Works spendable and detonation totals disagree")


def _snapshot(row, tracks):
    _name(row["name"])
    _ints(row, "stage room size swept pieces sales base tips foil earned spent net purchases "
          "pending held carry capacity cents_per_piece foil_per_find tunes")
    require(row["size"] > 0 and row["swept"] <= row["size"] and row["held"] <= row["capacity"],
            "invalid paper count")
    require(row["earned"] == row["base"] + row["tips"] + row["foil"] == row["net"] + row["spent"],
            "cash sources and balance do not reconcile")
    require(type(row["maxed"]) is bool and isinstance(row["levels"], dict) and row["levels"].keys() == tracks.keys()
            and isinstance(row["halves"], dict) and row["halves"].keys() <= tracks.keys()
            and all(value is True for value in row["halves"].values()), "invalid equipment state")
    gate = row["next_motor_gate"]
    require(isinstance(gate, dict), "invalid Motor gate")
    if gate:
        _ints(gate, "room target cleaned")
        _name(gate["label"])
        require(gate["cleaned"] < gate["target"], "Motor gate is already open")
    for key, track in tracks.items():
        tier = row["levels"][key]
        require(type(tier) is int and 0 <= tier <= track["tiers"] - int(key in row["halves"]),
                f"invalid equipment tier {key}")
    for key in ("pct", "rate", "motor"):
        value = row[key]
        require(type(value) in (int, float) and math.isfinite(value) and value >= 0, f"invalid {key}")
    require(row["motor"] == row["levels"]["motor"] + 0.5 * ("motor" in row["halves"]),
            "Motor level disagrees with installed parts")
    require(abs(row["pct"] - 100 * row["swept"] / row["size"]) < 0.01, "wrong progress percentage")


def installments(data, route):
    """Use the live shop quote when the measured run couldn't buy every part."""
    if "installments" in data:
        return data["installments"]
    schedule = {track["id"]: [] for track in data["tracks"]}
    for event in route["events"]:
        for item in event["bought"]:
            schedule[item["id"]].append(item["cost"])
    return schedule


def _income_grid(data, tracks, route, schedule, changed):
    """Reconcile the grid with the actual gate, installment prices and aid quotes."""
    size = route["stages"][-1]["size"]
    pending = route["minimum"]["next_motor_gate"]
    if "works_motor_target" in data:
        require(changed and pending.get("room") != route["minimum"]["room"], "unexpected Works Motor target")
        gate = data["works_motor_target"]
    else:
        require(pending["room"] == route["minimum"]["room"], "wrong Works Motor gate")
        gate = pending["target"]
    require(type(gate) is int and 0 < gate < size, "invalid Works Motor target")
    aids = data["optional_costs"]["tonic"] + data["optional_costs"]["second_try"]
    prices = {k: list(itertools.accumulate(schedule[k], initial=0)) for k in ("luck", "tips")}
    other = sum(t["cost"] for k, t in tracks.items() if k not in prices)
    purchases = sum(t["purchases"] for k, t in tracks.items() if k not in prices)
    limit = {k: tracks[k]["tiers"] for k in prices}
    require(all(len(prices[k]) == limit[k] + 1 for k in prices), "missing income invoices")
    remaining = {(s, luck, tips) for s in (gate, size) for luck in range(limit["luck"] + 1)
                 for tips in range(limit["tips"] + 1)}
    best = {}
    for row in data["income_grid"]:
        _ints(row, "swept luck tips investment earned spent balance purchases luck_level tips_level")
        key = (row["swept"], row["luck"], row["tips"])
        require(key in remaining, f"duplicate or unknown income scenario {key}")
        remaining.remove(key)
        require(type(row["pct"]) in (int, float) and abs(row["pct"] - 100 * row["swept"] / size) < 0.01,
                "wrong income checkpoint")
        levels = {k: row[k + "_level"] for k in prices}
        require(all(levels[k] <= row[k] for k in prices) and
                row["caps_reached"] is all(levels[k] == row[k] for k in prices), "wrong income caps")
        paid = sum(prices[k][level] for k, level in levels.items())
        equipment = row["spent"] - paid
        count = row["purchases"] - sum(levels.values())
        require(paid == row["investment"] and row["spent"] + row["balance"] == row["earned"] and
                0 <= equipment <= other and 0 <= count <= purchases, "wrong income investment or balance")
        require(row["other_complete"] is (equipment == other) and row["other_complete"] is (count == purchases),
                "wrong equipment completion in income grid")
        require(row["aids_affordable"] is (row["balance"] >= aids), "wrong boss aid affordability")
        if row["caps_reached"] and row["other_complete"] and row["aids_affordable"]:
            best[row["swept"]] = min(paid, best.get(row["swept"], paid))
    require(not remaining, f"incomplete income grid ({len(remaining)} missing)")
    for row in data["income_grid"]:
        eligible = row["caps_reached"] and row["other_complete"] and row["aids_affordable"]
        require(row["best"] is (eligible and row["investment"] == best[row["swept"]]),
                "wrong minimum qualifying income investment")


def _cash(data, changed):
    require(data["currency"] == "cash", "expected cash capture")
    _ints(data, "equipment_cost equipment_purchases")
    _ints(data["excluded"], "first_win_envelopes")
    _ints(data["optional_costs"], "riptide temper tonic second_try reset")
    require(isinstance(data["assumptions"], list) and all(_name(s) for s in data["assumptions"]),
            "invalid cash assumptions")
    tracks = _rows(data["tracks"])
    for track in tracks.values():
        _ints(track, "cost purchases tiers")
    for key in ("cost", "purchases"):
        require(sum(t[key] for t in tracks.values()) == data["equipment_" + key],
                f"equipment {key} does not equal track totals")
    routes = _rows(data["routes"], ["route"])
    order = list(_rows(routes["route"]["stages"]))
    require(order[-1] == "works", "cash route must end in the Works")
    incomplete = any(not r["stages"][-1]["maxed"] for r in routes.values())
    require(not incomplete or (changed and "installments" in data), "incomplete equipment without live quotes")
    schedule = installments(data, routes["route"])
    require(isinstance(schedule, dict) and schedule.keys() == tracks.keys(), "missing equipment quotes")
    for key, track in tracks.items():
        due = schedule[key]
        require(isinstance(due, list) and len(due) == track["purchases"] and
                all(type(n) is int and n > 0 for n in due) and sum(due) == track["cost"],
                f"invalid installment schedule for {key}")
    for route in routes.values():
        _name(route["label"])
        _name(route["cadence"])
        require(list(_rows(route["stages"])) == order, f"wrong stage order for {route['id']}")
        minimum = route["minimum"]
        _snapshot(minimum, tracks)
        require(minimum["id"] == "works" and minimum["swept"] == 0, "invalid Works arrival")
        spent = dict.fromkeys(tracks, 0)
        counts = dict.fromkeys(tracks, 0)
        levels, halves, tunes = dict.fromkeys(tracks, 0), {}, 0
        pieces = stage = swept = sales = sold = sale_count = 0
        for event in route["events"]:
            _snapshot(event, tracks)
            _ints(event, "sold paid sale_cents pickup_luck")
            require(stage < len(order) and event["id"] == order[stage] and event["stage"] == stage + 1,
                    "cash events out of campaign order")
            require(all(event[k] == route["stages"][stage][k] for k in ("room", "size", "name")),
                    "inconsistent room in cash receipts")
            require(event["swept"] > swept and event["pieces"] == pieces + event["swept"],
                    "cash event skipped or repeated paper")
            swept = event["swept"]
            sold += event["sold"]
            sale_count += int(event["sold"] > 0)
            require(sold + event["held"] == event["pieces"] and sale_count == event["sales"],
                    "sale receipts disagree with pickups")
            sales += event["paid"]
            require(sales == event["base"] + event["tips"], "sale receipts disagree with cash earned")
            for item in event["bought"]:
                _ints(item, "cost level tunes")
                require(type(item["half"]) is bool and item["cost"] > 0, "invalid equipment payment")
                key = item["id"]
                require(schedule[key][counts[key]] == item["cost"], f"wrong installment on {key}")
                # A receipt installs a fitting, finishes a tier or adds a tune.
                change = (item["level"] - levels[key], item["tunes"] - tunes)
                if item["half"]:
                    require(key not in halves and change == (0, 0), f"invalid partial fitting on {key}")
                    halves[key] = True
                else:
                    require(change == (1, 0) or (change == (0, 1) and key not in halves),
                            f"invalid equipment progress on {key}")
                    halves.pop(key, None)
                levels[key], tunes = item["level"], item["tunes"]
                spent[key] += item["cost"]
                counts[key] += 1
                if key in ("luck", "tips"):
                    require(not item["half"] and item["level"] == counts[key], "review income-track installments")
            require(sum(spent.values()) == event["spent"] and sum(counts.values()) == event["purchases"],
                    "equipment invoices disagree with cash spent or purchase count")
            require((levels, halves, tunes) == (event["levels"], event["halves"], event["tunes"]),
                    "installed equipment disagrees with invoices")
            require(event["maxed"] == (event["purchases"] == data["equipment_purchases"]),
                    "equipment status disagrees with invoices")
            if swept == event["size"]:
                final = route["stages"][stage]
                _snapshot(final, tracks)
                require(all(event[k] == v for k, v in final.items()), "cash stage differs from closing receipt")
                if stage == len(order) - 2:
                    preserved = ("pieces", "base", "tips", "foil", "earned", "spent", "purchases",
                                 "levels", "halves", "tunes", "motor", "held", "pending", "capacity", "cents_per_piece")
                    require(all(minimum[k] == final[k] for k in preserved),
                            "Works arrival changed the preceding balance")
                pieces += swept
                swept = 0
                stage += 1
        require(stage == len(order), f"incomplete cash route {route['id']}")
        for key, track in tracks.items():
            require(counts[key] <= track["purchases"] and spent[key] <= track["cost"],
                    f"excess purchases on {key}")
            if route["stages"][-1]["maxed"]:
                require(counts[key] == track["purchases"] and spent[key] == track["cost"],
                        f"incomplete payments on {key}")
    _income_grid(data, tracks, routes["route"], schedule, changed)


def validate_capture(label, path, *, measure=False):
    """Read a single engine artifact. Used by check_all even for sharded runs."""
    try:
        data = read_json(path)
        require(type(data["schema_version"]) is int and data["schema_version"] == 1, "unknown schema version")
        # Only the caller may opt into measuring a changed balance. The engine
        # must still disclose deviations, and receipts must always reconcile.
        warnings = data.get("warnings", [])
        require(isinstance(warnings, list) and all(_name(s) for s in warnings), "invalid balance warnings")
        require(not warnings or measure is True, "balance warnings in strict check")
        {"economy_sp": _sp, "economy_cash": _cash}[label](data, bool(warnings))
        return data
    except (ValueError, KeyError, TypeError, IndexError, OverflowError) as exc:
        raise ValueError(f"invalid {label} in {path}: {exc}") from exc


def fingerprint():
    """Include uncommitted changes, new files and deletions, even without Git."""
    digest = hashlib.sha256()
    files = [ROOT / "project.godot", ROOT / "scripts/check_all.py", ROOT / "scripts/check_cases.py"]
    files.extend(sorted(ROOT.glob("*.tscn")))
    for folder in ("game", "ui", "verify"):
        files.extend(sorted(p for p in (ROOT / folder).rglob("*") if p.suffix in {".gd", ".tscn", ".tres", ".json"}))
    for path in files:
        digest.update(path.relative_to(ROOT).as_posix().encode() + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def _fresh(dest, refresh, jobs):
    # Keep imports lazy. check_all also uses validate_capture after a passing case.
    import check_all as checks

    catalog = checks.cases()
    for name in CASES:
        require(name in catalog and catalog[name][0] == f"focused/{name}" and
                catalog[name][1] == [checks.SAVE], f"missing focused case or isolated save for {name}")
    with tempfile.TemporaryDirectory(prefix="confetti-economy-") as private:
        home = Path(private).resolve()
        if refresh or not (ROOT / ".godot/global_script_class_cache.cfg").is_file():
            print("Importing Godot assets...", flush=True)
            layout = ROOT / "default_bus_layout.tres"
            original = layout.read_bytes()
            text, failures = checks.engine(checks.GODOT, ["--path", str(ROOT), "--editor", "--import", "--quit"],
                                           home, home / "import.txt", 900, ROOT)
            # The editor normalizes this tracked file to LF when importing.
            if original != layout.read_bytes() == original.replace(b"\r\n", b"\n"):
                layout.write_bytes(original)
            require(not failures and "Godot Engine" in text, f"Godot import failed: {failures[:4]}")
        before = fingerprint()
        try:
            revision = (subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT,
                                                text=True, stderr=subprocess.DEVNULL).strip()
                        if (ROOT / ".git").exists() else "unversioned")
        except (OSError, subprocess.CalledProcessError):
            revision = "unversioned"

        def execute(name):
            script, options = catalog[name]
            result = checks.run(name, script, [*options, "--economy-measure"], home, 100)
            require(result["label"] == name and not result["broken"] and result["checks"] > 0
                    and not result["warnings"], f"{name} failed: {result['broken'][:5]} {result['warnings'][:2]}")
            filename = name + ".json"
            shutil.copyfile(home / name / "save" / filename, dest / filename)
            log = checks.ANSI.sub("", Path(result["log"]).read_text(encoding="utf-8", errors="replace"))
            engine = next((s.split(" - ")[0] for s in log.splitlines() if s.startswith("Godot Engine ")), "")
            return engine, result["checks"]

        print("Running isolated Godot SP and cash simulations...", flush=True)
        with ThreadPoolExecutor(max_workers=jobs) as pool:
            results = dict(zip(CASES, pool.map(execute, CASES)))
        engines = {engine for engine, count in results.values()}
        require(len(engines) == 1 and "" not in engines, "missing or inconsistent engine version")
        require(before == fingerprint(), "game changed during capture, rerun the simulations")
        return {"revision": revision, "fingerprint": before, "engine": engines.pop(), "measurement": True,
                "checks": {k: n for k, (_, n) in results.items()}}


def captures(dest, reuse=None, refresh=False, *, jobs=1):
    """Copy both artifacts into staging. Only a complete verified pair can be reused."""
    manifest = dest / "capture.json"
    if reuse is None:
        source = _fresh(dest, refresh, jobs)
        source["sha256"] = {k: hashlib.sha256((dest / f"{k}.json").read_bytes()).hexdigest() for k in CASES}
    else:
        prior = read_json(reuse / manifest.name)
        require(prior["producer"] == "scripts/economy.py" and type(prior["schema_version"]) is int
                and prior["schema_version"] == 1, "unsupported capture manifest")
        source = prior["source"]
        require(source["fingerprint"] == fingerprint(), "stale capture, rerun without --reuse")
        _name(source["engine"])
        _name(source["revision"])
        for name in CASES:
            _ints(source["checks"], name)
            require(source["checks"][name] > 0, f"missing {name} result")
            filename = name + ".json"
            shutil.copyfile(reuse / filename, dest / filename)
            digest = hashlib.sha256((dest / filename).read_bytes()).hexdigest()
            require(digest == source["sha256"][name], f"changed {filename}, rerun without --reuse")
    sp, cash = (validate_capture(k, dest / f"{k}.json", measure=True) for k in CASES)
    metadata = {"schema_version": 1, "producer": "scripts/economy.py", "source": source}
    manifest.write_text(json.dumps(metadata, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    return sp, cash, {**source, "mode": "reuse" if reuse else "fresh"}


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="Validate a focused economy receipt.")
    parser.add_argument("label", choices=CASES)
    parser.add_argument("path", type=Path)
    args = parser.parse_args()
    try:
        validate_capture(args.label, args.path)
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")
