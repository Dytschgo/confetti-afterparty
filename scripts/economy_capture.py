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
SCHEMAS = {"economy_sp": 1, "economy_cash": 2}
CASES = tuple(SCHEMAS)
MANIFEST_VERSION = 2
DOLLAR = 1_000_000  # Kit.carry is recorded in millionths of a dollar.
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
    require(row["carry"] < DOLLAR and row["pending"] ==
            (row["carry"] + row["held"] * row["cents_per_piece"] * (DOLLAR // 100)) // DOLLAR,
            "wrong pending sale or fractional change")
    require(type(row["maxed"]) is bool and isinstance(row["levels"], dict) and row["levels"].keys() == tracks.keys()
            and isinstance(row["partials"], dict) and row["partials"].keys() <= tracks.keys()
            and "halves" not in row and "next_motor_gate" not in row, "invalid equipment state")
    for key, track in tracks.items():
        tier = row["levels"][key]
        require(type(tier) is int and 0 <= tier <= track["tiers"], f"invalid equipment tier {key}")
        if key in row["partials"]:
            part = row["partials"][key]
            require(tier < track["tiers"] and isinstance(part, list) and len(part) == 2
                    and all(type(n) is int for n in part) and 0 < part[0] < part[1] == track["parts"][tier],
                    f"invalid partial fitting on {key}")
    for key in ("pct", "rate", "motor"):
        value = row[key]
        require(type(value) in (int, float) and math.isfinite(value) and value >= 0, f"invalid {key}")
    fitted, count = row["partials"].get("motor", (0, 1))
    require(row["motor"] == row["levels"]["motor"] + fitted / count,
            "Motor level disagrees with installed parts")
    require(abs(row["pct"] - 100 * row["swept"] / row["size"]) < 0.01, "wrong progress percentage")


def _payment_states(track, due):
    """Map each paid step count to (whole levels, fitted parts, next tier size)."""
    key, parts = track["id"], track["parts"]
    require(isinstance(due, list) and len(due) == track["purchases"] and
            all(type(n) is int and n > 0 for n in due) and sum(due) == track["cost"],
            f"invalid installment schedule for {key}")
    require(isinstance(parts, list) and len(parts) == track["tiers"] > 0 and
            all(type(n) is int and 1 <= n <= (3 if key == "pull" else 2) for n in parts),
            f"invalid tier parts for {key}")
    tunes = len(due) - sum(parts)
    require(tunes == 0 or (key == "motor" and tunes > 0), f"wrong number of installments for {key}")
    # A completed tier reports zero fitted parts and the size of the NEXT
    # tier. Tuning purchases precede Motor I. A maxed track reports 0/1.
    return ([(0, 0, 1)] * tunes +
            [(level, index, count) for level, count in enumerate(parts) for index in range(count)] +
            [(len(parts), 0, 1)])


def _income_grid(data, tracks, route, states):
    """Caps are whole tiers. Charge exactly the steps installed, including partials."""
    size = route["stages"][-1]["size"]
    aids = data["optional_costs"]["tonic"] + data["optional_costs"]["second_try"]
    prices = {k: list(itertools.accumulate(data["installments"][k], initial=0)) for k in ("luck", "tips")}
    other = sum(t["cost"] for k, t in tracks.items() if k not in prices)
    purchases = sum(t["purchases"] for k, t in tracks.items() if k not in prices)
    limit = {k: tracks[k]["tiers"] for k in prices}
    remaining = {(s, luck, tips) for s in (data["works_checkpoint"], size) for luck in range(limit["luck"] + 1)
                 for tips in range(limit["tips"] + 1)}
    best = {}
    for row in data["income_grid"]:
        _ints(row, "swept luck tips investment earned spent balance purchases luck_level tips_level luck_steps tips_steps")
        key = (row["swept"], row["luck"], row["tips"])
        require(key in remaining, f"duplicate or unknown income scenario {key}")
        remaining.remove(key)
        require(type(row["pct"]) in (int, float) and abs(row["pct"] - 100 * row["swept"] / size) < 0.01,
                "wrong income checkpoint")
        steps = {k: row[k + "_steps"] for k in prices}
        caps = {k: sum(tracks[k]["parts"][:row[k]]) for k in prices}
        require(all(steps[k] <= caps[k] and states[k][steps[k]][0] == row[k + "_level"] for k in prices)
                and row["caps_reached"] is (steps == caps), "wrong income steps, levels or caps")
        paid = sum(prices[k][n] for k, n in steps.items())
        equipment = row["spent"] - paid
        count = row["purchases"] - sum(steps.values())
        require(paid == row["investment"] and row["spent"] + row["balance"] == row["earned"] and
                0 <= equipment <= other and 0 <= count <= purchases, "wrong income investment or balance")
        require(row["other_complete"] is (equipment == other) and row["other_complete"] is (count == purchases),
                "wrong equipment completion in income grid")
        require(row["aids_affordable"] is (row["balance"] >= aids), "wrong boss aid affordability")
        if row["swept"] == size and all(row[k] == limit[k] for k in prices):
            final = route["stages"][-1]
            require(all(row[k] == final[k] for k in ("earned", "spent", "purchases")) and
                    row["balance"] == final["net"] and all(
                        row[k + "_level"] == final["levels"][k] and
                        states[k][steps[k]][1] == final["partials"].get(k, [0])[0] for k in prices),
                    "unrestricted income run disagrees with the final sale")
        if row["caps_reached"] and row["other_complete"] and row["aids_affordable"]:
            best[row["swept"]] = min(paid, best.get(row["swept"], paid))
    require(not remaining, f"incomplete income grid ({len(remaining)} missing)")
    for row in data["income_grid"]:
        eligible = row["caps_reached"] and row["other_complete"] and row["aids_affordable"]
        require(row["best"] is (eligible and row["investment"] == best[row["swept"]]),
                "wrong minimum qualifying income investment")


def _cash_route(data, route, tracks, states, order):
    _name(route["label"])
    _name(route["cadence"])
    require(list(_rows(route["stages"])) == order, f"wrong stage order for {route['id']}")
    minimum = route["minimum"]
    _snapshot(minimum, tracks)
    last = route["stages"][-1]
    require(minimum["id"] == "works" and minimum["swept"] == 0 and
            all(minimum[k] == last[k] for k in ("stage", "room", "name", "size", "foil_per_find")),
            "invalid Works arrival")
    counts = dict.fromkeys(tracks, 0)
    levels, partials = counts.copy(), {}
    tuning = tracks["motor"]["purchases"] - sum(tracks["motor"]["parts"])
    pieces = stage = swept = sales = sold = sale_count = spent = carry = foil = 0
    capacity = rate = None
    stock_cents = cents = route["events"][0]["sale_cents"]
    for event in route["events"]:
        _snapshot(event, tracks)
        _ints(event, "sold paid sale_cents pickup_luck")
        require(stage < len(order) and event["id"] == order[stage] and event["stage"] == stage + 1,
                "cash events out of campaign order")
        require(all(event[k] == route["stages"][stage][k] for k in ("room", "size", "name", "foil_per_find")),
                "inconsistent room in cash receipts")
        require(event["swept"] > swept and event["pieces"] == pieces + event["swept"],
                "cash event skipped or repeated paper")
        swept = event["swept"]
        require(event["pickup_luck"] == levels["luck"] and event["sale_cents"] == cents and cents > 0,
                "income rate changed before shopping")
        require(event["foil"] >= foil and (levels["luck"] or event["foil"] == foil),
                "foil receipts disagree with pickup Luck")
        foil = event["foil"]
        paid, carry = divmod(carry + event["sold"] * cents * (DOLLAR // 100), DOLLAR)
        require((paid, carry) == (event["paid"], event["carry"]), "sale price or fractional change disagrees")
        sold += event["sold"]
        sale_count += int(event["sold"] > 0)
        require(sold + event["held"] == event["pieces"] and sale_count == event["sales"] and
                not (event["sold"] and event["held"]), "sale receipts disagree with pickups")
        sales += paid
        require(sales == event["base"] + event["tips"] and event["base"] == sold * stock_cents // 100,
                "sale receipts disagree with cash earned")
        require(isinstance(event["bought"], list), "missing equipment receipts")
        for item in event["bought"]:
            _ints(item, "cost level tunes part_index part_count capacity cents_per_piece")
            key = item["id"]
            require(key in counts and (counts["vacuum"] or key == "vacuum"), "expected the vacuum first")
            require("half" not in item and counts[key] < tracks[key]["purchases"] and
                    data["installments"][key][counts[key]] == item["cost"], f"wrong installment on {key}")
            counts[key] += 1
            level, index, count = states[key][counts[key]]
            require((item["level"], item["part_index"], item["part_count"]) == (level, index, count)
                    and item["tunes"] == min(counts["motor"], tuning), f"invalid equipment progress on {key}")
            levels[key] = level
            if index:
                partials[key] = [index, count]
            else:
                partials.pop(key, None)
            spent += item["cost"]
            require(spent <= event["earned"], f"unaffordable installment on {key}")
            require(type(item["rate"]) in (float, int) and math.isfinite(item["rate"]) and item["rate"] >= 0,
                    "invalid equipment rate")
            require((item["cents_per_piece"] > cents if key == "tips" else item["cents_per_piece"] == cents)
                    and (capacity is None or (item["capacity"] > capacity if key == "bag" else item["capacity"] == capacity))
                    and (rate is None or (item["rate"] > rate if key in ("vacuum", "motor", "pull", "speed")
                                          else item["rate"] == rate)), f"inconsistent equipment effects on {key}")
            cents, capacity, rate = item["cents_per_piece"], item["capacity"], item["rate"]
        require(event["cents_per_piece"] == cents and (capacity is None or event["capacity"] == capacity)
                and (rate is None or event["rate"] == rate), "shop effects disagree with receipts")
        capacity, rate = event["capacity"], event["rate"]
        require(spent == event["spent"] and sum(counts.values()) == event["purchases"],
                "equipment invoices disagree with cash spent or purchase count")
        require((levels, partials, min(counts["motor"], tuning)) ==
                (event["levels"], event["partials"], event["tunes"]), "installed equipment disagrees with invoices")
        require(event["maxed"] == (event["purchases"] == data["equipment_purchases"]),
                "equipment status disagrees with invoices")
        if swept == event["size"]:
            final = route["stages"][stage]
            _snapshot(final, tracks)
            require(not event["held"] and all(event[k] == v for k, v in final.items()),
                    "cash stage differs from closing sale")
            if stage == len(order) - 2:
                preserved = ("pieces", "base", "tips", "foil", "earned", "spent", "purchases", "sales", "carry",
                             "levels", "partials", "tunes", "motor", "held", "pending", "capacity", "cents_per_piece",
                             "maxed", "rate")
                require(all(minimum[k] == final[k] for k in preserved), "Works arrival changed the preceding balance")
            pieces += swept
            swept = 0
            stage += 1
    require(stage == len(order), f"incomplete cash route {route['id']}")
    if route["id"] == "checkpoint":
        require(any(e["id"] == "works" and e["swept"] == data["works_checkpoint"] for e in route["events"]),
                "missing extra Works checkpoint")
    if route["id"] == "low":
        require(not counts["luck"] and not counts["tips"], "unexpected income purchases on low route")
    if route["id"] in ("tips-last", "luck-last"):
        key = route["id"].split("-")[0]
        require(not minimum["levels"][key] and key not in minimum["partials"], f"expected {key} deferred until Works")


def _cash(data, changed):
    require(data["currency"] == "cash", "expected cash capture")
    _ints(data, "equipment_cost equipment_purchases works_checkpoint")
    _ints(data["excluded"], "first_win_envelopes")
    _ints(data["optional_costs"], "riptide temper tonic second_try reset")
    require(isinstance(data["assumptions"], list) and all(_name(s) for s in data["assumptions"]),
            "invalid cash assumptions")
    tracks = _rows(data["tracks"], ["vacuum", "motor", "luck", "tips"])
    schedule = data["installments"]
    require(isinstance(schedule, dict) and schedule.keys() == tracks.keys(), "missing equipment quotes")
    states = {}
    for key, track in tracks.items():
        _name(track["label"])
        _ints(track, "cost purchases tiers")
        states[key] = _payment_states(track, schedule[key])
    for key in ("cost", "purchases"):
        require(sum(t[key] for t in tracks.values()) == data["equipment_" + key],
                f"equipment {key} does not equal track totals")
    routes = _rows(data["routes"], ["route"])
    order = list(_rows(routes["route"]["stages"]))
    require(len(order) >= 2 and order[-1] == "works", "cash route must end in the Works")
    size = routes["route"]["stages"][-1]["size"]
    require(0 < data["works_checkpoint"] == size * 35 // 100 and
            "works_motor_target" not in data and "gate" not in routes, "invalid Works checkpoint")
    for route in routes.values():
        _cash_route(data, route, tracks, states, order)
        # The late-income and no-income comparisons can exhaust the entire
        # floor with items still on the shelf. This is a measured outcome.
        require(changed or route["id"] in ("tips-last", "luck-last", "low") or route["stages"][-1]["maxed"],
                f"unexpected incomplete equipment on {route['id']}")
    _income_grid(data, tracks, routes["route"], states)


def validate_capture(label, path, *, measure=False):
    """Read a single engine artifact. Used by check_all even for sharded runs."""
    try:
        data = read_json(path)
        require(type(data["schema_version"]) is int and data["schema_version"] == SCHEMAS[label],
                f"expected {label} schema version {SCHEMAS[label]}")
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
                and prior["schema_version"] == MANIFEST_VERSION and prior.get("capture_schemas") == SCHEMAS,
                "unsupported capture manifest, rerun without --reuse")
        _ints(prior["capture_schemas"], " ".join(CASES))
        source = prior["source"]
        require(source["measurement"] is True, "expected a measured economy capture")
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
    metadata = {"schema_version": MANIFEST_VERSION, "capture_schemas": SCHEMAS,
                "producer": "scripts/economy.py", "source": source}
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
