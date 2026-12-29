"""Compare real Godot economy routes and fixed-route changes to their receipts.

    python -B scripts/economy.py
    python -B scripts/economy.py --reuse evidence/economy --path straight --start-sp 4 --finale-sp 2
    python -B scripts/economy.py --reuse evidence/economy --wins 17 --sets 10 --win-sp 2
    python -B scripts/economy.py --reuse evidence/economy --track motor --price-percent 110

Reusing validated captures skips Godot. All projections keep the original
decisions and timing. Change the game and rerun without --reuse to resimulate.
"""
import argparse
import csv
import itertools
import json
import shutil
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

import check_budget
from economy_capture import AWARDS, JS_MAX_INT, ROOT, SCHEMAS, captures, read_json, require, validate_capture

__all__ = ["build_report", "main", "summary", "validate_capture", "write_report"]

SOURCES = {
    "start": ("Starting grant", "Fresh save"),
    "quarter": ("Cleanup milestones", "Each recorded quarter before a full clear"),
    "clear": ("Clears and victory", "Each floor clear and the first boss victory"),
    "finale_bonus": ("Finale bonus", "Extra on the finale clear"),
    "forced_set": ("Required collection", "Collected automatically during cleanup"),
    "game": ("First wins", "One per qualifying game, including first place at Lighthouse"),
    "set": ("Optional collections", "Guest keys, plus the required parts where applicable"),
}
SP_IDS = {"straight": "main", "completionist": "full"}
CASH_IDS = {"route": "cheapest"}
REWARDS = {"start": "start", "clear": "clear", "finale": "finale_bonus", "win": "win", "set": "set_bonus"}


def _legal_mixes(path):
    """Combine local choices in door order, keeping one legal example per count.

    Sets can require an entire arcade trio. Testing per-room subsets keeps
    these links intact without enumerating every campaign-wide combination.
    """
    choices = {(0, 0): frozenset()}
    for stage in path["stages"]:
        extras = [e for e in stage["events"] if e["optional"]]
        if not extras:
            continue
        required = {e["key"] for e in stage["events"] if not e["optional"]}
        local = {}
        # Prefer earlier rooms and sites when several examples fit.
        for n in range(len(extras), -1, -1):
            for events in itertools.combinations(extras, n):
                keys = frozenset(e["key"] for e in events)
                if all(set(e["requires"]) <= keys | required for e in events):
                    wins = sum(e["source"] == "game" for e in events)
                    local.setdefault((wins, n - wins), keys)
        combined = {}
        for (wins, sets), selected in choices.items():
            for (games, collections), keys in local.items():
                combined.setdefault((wins + games, sets + collections), selected | keys)
        choices = combined
    forced = [e["source"] for s in path["stages"] for e in s["events"] if not e["optional"]]
    return {(w + forced.count("game"), s + forced.count("set")): keys
            for (w, s), keys in sorted(choices.items())}


def _mixes(line, choices, cost):
    rows = []
    frontier = {}
    for wins, sets in choices:
        delta = ((wins - line["wins"]) * line["rewards"]["win"] +
                 (sets - line["sets"]) * line["rewards"]["set_bonus"])
        post, pre = line["total"] + delta, line["pre_boss"] + delta
        rows.append({"wins": wins, "sets": sets, "total": post, "pre_boss": pre, "margin": post - cost})
        row = frontier.setdefault(sets, {"sets": sets, "wins": None, "pre_boss_wins": None})
        if row["wins"] is None and post >= cost:
            row["wins"] = wins
        if row["pre_boss_wins"] is None and pre >= cost:
            row["pre_boss_wins"] = wins
    return rows, [frontier[k] for k in sorted(frontier)]


def _sp_line(path, goals, rewards, *, selection=None, label=None, line_id=None):
    projected = line_id is not None
    totals = dict.fromkeys(SOURCES, 0)
    counts = totals.copy()
    steps, checkpoints = [], []
    for stage in path["stages"]:
        before = sum(totals.values())
        for event in stage["events"]:
            if event["optional"] and selection is not None and event["key"] not in selection:
                continue
            source = event["source"]
            key = "forced_set" if source == "set" and not event["optional"] else source
            counts[key] += event["units"]
            totals[key] += rewards[AWARDS[source]] * event["units"] if projected else event["sp"]
            if source == "quarter" and stage["id"] != "works":
                checkpoints.append((f"{stage['name']} {event['name']}", sum(totals.values())))
        points = sum(totals.values())
        if stage["id"] not in ("works", "boss"):
            checkpoints.append((stage["name"], points))
        steps.append({"id": stage["id"], "label": stage["name"], "points": points,
                      "arcade_cash": None if projected else stage["arcade_cash"],
                      "delta": points - before, "sources": totals.copy()})
    cost = goals[-1]["cost"]
    pre = steps[-2]["points"]
    works = []
    for idx, row in enumerate(path["works"]):
        spendable = steps[-3]["points"] + idx * rewards["clear"] if projected else row["spendable"]
        works.append({"pct": row["percent"], "swept": row["swept"], "points": spendable,
                      "catch_up": pre - spendable, "at_detonation": pre, "margin": spendable - cost})
        checkpoints.append((f"Works {row['percent']}%", spendable))
    checkpoints.append((steps[-1]["label"], points))
    reached = {g["id"]: next((name for name, earned in checkpoints if earned >= g["cost"]), None)
               for g in goals}
    baseline = SP_IDS.get(path["id"], path["id"])
    return {"id": line_id or baseline, "baseline_id": baseline if selection is None else None,
            "label": label or path["name"], "kind": "projection" if projected else "measured",
            "description": path["description"] if selection is None else
            "One feasible receipt mix in campaign order, keeping prerequisites and compulsory pickups.",
            "wins": counts["game"], "sets": counts["set"] + counts["forced_set"], "counts": counts,
            "arcade_cash": None if projected else path["arcade_cash"],
            "total": points, "pre_boss": pre, "margin": points - cost, "rewards": rewards,
            "steps": steps, "works": works, "reached": reached}


def _sp_report(data, path, wins, sets, changes):
    model = data["model"]
    rewards = {key: model[key] for key in REWARDS.values()}
    paths = {p["id"]: p for p in data["paths"]}
    paths = {"straight": paths["straight"], "completionist": paths["completionist"], **paths}
    path = {v: k for k, v in SP_IDS.items()}.get(path, path)
    require(path is None or path in paths, f"unknown --path {path}, choose from {', '.join(paths)}")
    goals = [{**g, "id": "full_tree" if g["id"] == "whole_tree" else g["id"], "label": g["name"]}
             for g in data["goals"]]
    goals.sort(key=lambda g: (g["cost"], g["id"] == "full_tree"))
    lines = [_sp_line(p, goals, rewards) for p in paths.values()]
    choices = _legal_mixes(paths["completionist"])
    mixes, frontier = _mixes(lines[0], choices, goals[-1]["cost"])
    full = lines[1]
    sources = []
    for key, (name, rule) in SOURCES.items():
        rate = rewards[AWARDS["set" if key == "forced_set" else key]]
        sources.append({"id": key, "label": name, "count": full["counts"][key], "rate": rate,
                        "points": full["steps"][-1]["sources"][key], "optional": key in ("game", "set"),
                        "rule": f"{rule} ({rate} SP each)"})

    def project(key, route, edits, selection=None):
        rates = {**rewards, **edits}
        labels = {"clear": "quarters, clears and first victory"}
        desc = ", ".join(f"{labels.get(arg, arg)} {edits[k]}" for arg, k in REWARDS.items() if k in edits)
        name = paths[route]["name"] if selection is None else f"{wins} wins, {sets} sets"
        label = name + (" / " + desc if desc else "")
        line = _sp_line(paths[route], goals, rates, selection=selection, label=label, line_id=key)
        line["mixes"], line["frontier"] = _mixes(line, choices, goals[-1]["cost"])
        line["completion_total"] = max(m["total"] for m in line["mixes"])
        require(line["completion_total"] <= JS_MAX_INT, "projected SP exceeds the chart's safe integer range")
        if selection is not None:
            for raw, candidate in paths.items():
                if {e["key"] for s in candidate["stages"] for e in s["events"] if e["optional"]} == selection:
                    line["baseline_id"] = SP_IDS.get(raw, raw)
                    break
            line["selected"] = sorted(selection)
        # Explicitly requesting one of the defaults should only draw it once.
        lines[:] = [other for other in lines if other["label"] != label or other["kind"] == "measured"]
        lines.append(line)

    # Compare a budget-neutral earlier grant and a smaller first-win reward.
    shift = min(2, model["finale_bonus"])
    early = {"start": model["start"] + shift, "finale_bonus": model["finale_bonus"] - shift}
    if shift:
        project("early", "straight", early)
    if model["win"]:
        project("win_less", "completionist", {"win": model["win"] - 1})
    if wins is not None or sets is not None:
        require(path is None, "use --path or a --wins/--sets mix, not both")
        matches = [pair for pair in choices if wins in (None, pair[0]) and sets in (None, pair[1])]
        legal = [s for w, s in choices if wins is None or w == wins]
        reason = (f"sets must be {min(legal)} to {max(legal)}, including required pickups"
                  if legal else f"wins must be {min(choices)[0]} to {max(choices)[0]}")
        require(matches, "infeasible --wins/--sets mix, " + reason)
        wins, sets = max(matches)
        project("custom", "completionist", changes, choices[wins, sets])
    elif changes or path is not None:
        project("custom", path or "completionist", changes or early)
    loadouts = data["loadouts"]
    for line in lines:
        for step in line["steps"] + line["works"]:
            step["affordable_loadouts"] = sum(b["count"] for b in loadouts if b["cost"] <= step["points"])
    return {"model": model, "sources": sources, "goals": goals, "lines": lines, "mixes": mixes,
            "loadouts": loadouts, "loadout_count": sum(b["count"] for b in loadouts), "frontier": frontier}


def _cash_step(event, spent):
    step = {k: event[k] for k in ("id", "swept", "pct", "pieces", "base", "tips", "foil", "motor",
                                  "pending", "held", "carry", "capacity", "rate", "levels", "partials", "tunes",
                                  "cents_per_piece", "foil_per_find")}
    step.update(label=event["name"], gross=event["earned"], spent=spent,
                balance=event["earned"] - spent, bought=event["purchases"])
    return step


def _cash_line(data, route, percent=None, track=None):
    baseline = CASH_IDS.get(route["id"], route["id"])
    title = route["label"]
    cost = data["equipment_cost"]
    if percent is not None:
        title += f" / {track or 'equipment'} at {percent}%"

    def price(key, amount):
        if percent is None or (track and key != track):
            return amount
        # Apply to each actual installment. Whole dollars, halves round up.
        return max(1, (amount * percent + 50) // 100)

    if percent is not None:
        cost = sum(price(key, n) for key, due in data["installments"].items() for n in due)
        require(cost <= JS_MAX_INT, "projected cost exceeds the chart's safe integer range")
    gross = route["stages"][-1]["earned"]
    spent = balance = bought = 0
    steps, works = [], []
    complete_at = failure = None
    for event in route["events"]:
        if event["id"] == "works" and not works:
            works.append(_cash_step(route["minimum"], spent))
        where = f"{event['name']} {event['pct']:.2f}".rstrip("0").rstrip(".") + "%"
        for purchase in event["bought"]:
            amount = price(purchase["id"], purchase["cost"])
            available = event["earned"] - spent
            if amount > available:
                failure = f"{where}, {purchase['id']} short by ${amount - available:,}"
                break
            spent += amount
            bought += 1
        balance = event["earned"] - spent
        if failure:
            break
        if bought == data["equipment_purchases"] and complete_at is None:
            complete_at = where
        if event["id"] == "works":
            works.append(_cash_step(event, spent))
        if event["swept"] == event["size"]:
            steps.append(_cash_step(event, spent))
    return {"id": baseline if percent is None else f"price_{baseline}_{track or 'all'}_{percent}",
            "label": title, "kind": "measured" if percent is None else "projection", "baseline_id": baseline,
            "description": route["cadence"], "gross": gross, "spent": spent, "balance": balance,
            "gross_at_stop": spent + balance, "bought": bought, "remaining_cost": cost - spent,
            "shortfall": max(0, cost - gross),
            "cost": cost, "margin": gross - cost, "complete_at": complete_at, "steps": steps,
            "works": works, "minimum": works[0] if works else None, "first_infeasible": failure,
            "purchase_history_complete": complete_at is not None, "price_percent": percent, "track": track}


def build_report(sp, cash, source, *, path=None, wins=None, sets=None, rewards=None,
                 price_percent=None, track=None, cash_route="route"):
    """Normalize the two independently verified captures and compare their axes."""
    require(sp["schema_version"] == SCHEMAS["economy_sp"] and cash["schema_version"] == SCHEMAS["economy_cash"],
            "unsupported economy capture schemas")
    require(set(rewards or {}) <= set(REWARDS.values()), "unknown SP reward")
    for value in [wins, sets, price_percent, *(rewards or {}).values()]:
        require(value is None or type(value) is int and 0 <= value <= JS_MAX_INT,
                "scenarios need non-negative safe integers")
    require(price_percent != 0, "price percentage must be positive")
    skill = _sp_report(sp, path, wins, sets, rewards or {})
    routes = {r["id"]: r for r in cash["routes"]}
    routes = {"route": routes["route"], **routes}
    cash_route = {v: k for k, v in CASH_IDS.items()}.get(cash_route, cash_route)
    order = [s["id"] for s in skill["lines"][0]["steps"][1:-1]]
    require([s["id"] for s in routes["route"]["stages"]] == order, "cash and SP campaign orders differ")
    require(sp["model"]["reset_price"] == cash["optional_costs"]["reset"], "reset prices disagree")
    require(sp["model"]["works_total"] == routes["route"]["stages"][-1]["size"], "Works sizes disagree")
    require(skill["lines"][1]["arcade_cash"] == cash["excluded"]["first_win_envelopes"],
            "arcade cash and excluded first-win prizes disagree")
    require(cash_route in routes, f"unknown --cash-route {cash_route}, choose from {', '.join(routes)}")
    require(track is None or track in {t["id"] for t in cash["tracks"]}, f"unknown --track {track}")
    lines = [_cash_line(cash, route) for route in routes.values()]
    for percent in (90, 110) if price_percent is None else (price_percent,):
        lines.append(_cash_line(cash, routes[cash_route], percent, track))
    money = {"cost": cash["equipment_cost"], "purchases": cash["equipment_purchases"], "lines": lines,
             "tiers": sum(t["tiers"] for t in cash["tracks"]), "installments": cash["installments"],
             "works_checkpoint": cash["works_checkpoint"],
             "tracks": cash["tracks"], "optional_costs": cash["optional_costs"], "excluded": cash["excluded"],
             "income_grid": cash["income_grid"]}
    warnings = list(dict.fromkeys(sp.get("warnings", []) + cash.get("warnings", [])))
    notes = [
        "Measured lines use headless Godot receipts for staged progress. These are separate SP and paper + foil models.",
        "SP goals are independent builds from zero. Reached means funded by that checkpoint, before other spending.",
        "Works points can be spent before detonation. Catch-up arrives as the arena opens, in time for a retry.",
        "The Works endpoint includes all quarters. Victory SP arrives after the fight. Sets include required pickups.",
        "A custom mix keeps required pickups and chooses one valid set of earlier receipts. Reward edits reprice those stamps.",
        "Arcade cash is measured separately. Lighthouse pays on first finish, even if first place takes another attempt.",
        ("These routes use fresh saves. A new starting grant can invalidate existing credits even at the same final SP. "
         "A different total also needs review against the migrated-save credit cap."),
        "Price projections use unchanged income and purchase order. Each invoice rounds half up, minimum $1.",
        "At the first missed buy the route stops. Gross, margin and shortfall compare the full sweep with all gear.",
        "The extra Works checkpoint is a comparison only. A partial fitting counts as a purchase and earns its effect.",
        "Manual Motor purchases can differ from the hotel's free service. Cash routes do not model menu navigation.",
        *cash["assumptions"],
    ]
    if any(not line["purchase_history_complete"] for line in lines):
        notes.append("An incomplete route keeps its actual purchases. Repricing uses live quotes for the full budget "
                     "but never assumes unbought parts were installed.")
    return {"schema_version": 2, "capture_schemas": SCHEMAS, "source": source, "sp": skill, "cash": money,
            "measurement_notes": warnings, "notes": [*warnings, *notes]}


def _csv(path, header, rows):
    with path.open("w", encoding="utf-8", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow(header)
        writer.writerows(rows)


def _owned(folder):
    prior = folder / "capture.json"
    return prior.is_file() and read_json(prior)["producer"] == "scripts/economy.py"


def _protect_csv(folder):
    # Godot imports every CSV column as a translation on the next editor scan.
    # Hide only our dedicated directory, never an existing project folder.
    if folder.is_relative_to(ROOT) and not (folder / ".gdignore").is_file():
        require(folder != ROOT and (not any(folder.iterdir()) or _owned(folder)),
                "output would hide unrelated files from Godot, choose a dedicated --out")
        (folder / ".gdignore").touch(exist_ok=False)


@contextmanager
def _report_run(out):
    """One writer per destination. Preserve the entire prior set on a locked file."""
    backup = out / ".economy-writing"
    try:
        backup.mkdir()
    except FileExistsError as exc:
        raise ValueError(f"output busy or interrupted, inspect {backup} or choose another --out") from exc
    copies, installed = [], []
    keep = False
    try:
        with tempfile.TemporaryDirectory(dir=backup) as tmp:
            stage = Path(tmp)
            yield stage
            files = sorted(stage.iterdir(), key=lambda p: (p.name == "capture.json", p.name))
            for src in files:
                target = out / src.name
                require(not target.is_symlink(), f"refusing to replace link {target}")
                if target.exists():
                    require(_owned(out), "output would replace unrelated files, choose another --out")
                    copies.append(backup / src.name)
                    shutil.copyfile(target, copies[-1])
            try:
                for src in files:
                    installed.append(src.replace(out / src.name))
            except BaseException:
                for target in reversed(installed):
                    old = backup / target.name
                    try:
                        if old.exists():
                            old.replace(target)
                        else:
                            target.unlink()
                    except OSError:
                        keep = True
                if keep:
                    raise OSError(f"rollback interrupted, previous files retained in {backup}")
                raise
    finally:
        if not keep:
            for path in copies:
                path.unlink(missing_ok=True)
            backup.rmdir()


def write_report(dest, report):
    import economy_chart

    # check_all can render directly to an empty folder. The CLI stages its
    # captures and prepares the final directory before launching the editor.
    if not any(dest.iterdir()):
        _protect_csv(dest.resolve())
    html = economy_chart.render(report)
    require(isinstance(html, str) and html.strip(), "the economy chart is empty")
    (dest / "report.html").write_text(html, encoding="utf-8", newline="\n")
    (dest / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False)
                                      + "\n", encoding="utf-8", newline="\n")
    sp, cash = report["sp"], report["cash"]
    _csv(dest / "sp.csv", ["kind", "line", "label", "stage", "delta", "points", "arcade_cash", *SOURCES],
         ([line["kind"], line["id"], line["label"], s["id"], s["delta"], s["points"],
           s["arcade_cash"], *(s["sources"][k] for k in SOURCES)] for line in sp["lines"] for s in line["steps"]))
    _csv(dest / "goals.csv", ["kind", "line", "goal", "cost", "reached_by", "pre_boss_margin", "post_boss_margin"],
         ([line["kind"], line["id"], g["label"], g["cost"], line["reached"][g["id"]],
           line["pre_boss"] - g["cost"], line["total"] - g["cost"]] for line in sp["lines"] for g in sp["goals"]))
    fields = ["wins", "sets", "pre_boss", "total", "margin"]
    scenarios = [("current", sp["mixes"])] + [(line["id"], line["mixes"]) for line in sp["lines"] if "mixes" in line]
    _csv(dest / "mixes.csv", ["scenario", *fields],
         ([name, *(m[k] for k in fields)] for name, mixes in scenarios for m in mixes))
    _csv(dest / "works.csv", ["kind", "line", "percent", "swept", "spendable", "catch_up", "at_detonation", "loadouts"],
         ([line["kind"], line["id"], w["pct"], w["swept"], w["points"], w["catch_up"],
           w["at_detonation"], w["affordable_loadouts"]]
          for line in sp["lines"] for w in line["works"]))
    fields = ["id", "pct", "pieces", "base", "tips", "foil", "gross", "spent", "balance", "bought", "pending",
              "motor", "tunes", "held", "carry", "capacity", "cents_per_piece", "foil_per_find", "rate"]
    tracks = {t["id"]: [*t["parts"], 1] for t in cash["tracks"]}
    _csv(dest / "cash.csv", ["kind", "line", "label", *fields, *(k + "_level" for k in tracks),
                             *(k + "_part_index" for k in tracks), *(k + "_part_count" for k in tracks)],
         ([line["kind"], line["id"], line["label"], *(s[k] for k in fields), *(s["levels"][k] for k in tracks),
           *(s["partials"].get(k, (0,))[0] for k in tracks),
           *(parts[s["levels"][k]] for k, parts in tracks.items())] for line in cash["lines"]
          for s in [*(s for s in line["steps"] if s["id"] != "works"), *line["works"]]))
    fields = ["kind", "id", "label", "gross", "cost", "margin", "shortfall", "gross_at_stop", "spent", "balance",
              "bought", "remaining_cost", "purchase_history_complete", "complete_at", "first_infeasible"]
    _csv(dest / "cash_routes.csv", fields, ([line[k] for k in fields] for line in cash["lines"]))
    fields = ["swept", "pct", "luck", "tips", "luck_level", "tips_level", "luck_steps", "tips_steps",
              "investment", "earned", "spent",
              "balance", "purchases", "caps_reached", "other_complete", "aids_affordable", "best"]
    _csv(dest / "income_grid.csv", fields, ([row[k] for k in fields] for row in cash["income_grid"]))


def summary(report):
    source, sp, cash = report["source"], report["sp"], report["cash"]
    print(f"{source['mode']} | {source['engine']} | revision {source['revision'][:12]} | "
          f"inputs {source['fingerprint'][:12]}")
    for warning in report["measurement_notes"]:
        print(f"Warning: {warning}")
    print(f"SP | full tree {sp['goals'][-1]['cost']} | Works entry / fully swept / victory (vs full tree)")
    for line in sp["lines"]:
        first = line["reached"].get("three_actives")
        hint = f" | three actives by {first}" if first and line["id"] in ("main", "early", "custom") else ""
        print(f"  {line['kind']:10} {line['label']}: {line['works'][0]['points']} / "
              f"{line['pre_boss']} / {line['total']} ({line['margin']:+}){hint}")
    print("  Sources at completion: " + ", ".join(f"{s['label']} {s['points']}" for s in sp["sources"]))
    print("  Detonation fills in unswept quarters after choosing the first loadout.")
    print("  Fresh saves only. Changing the starting grant can invalidate old credits even at the same final SP.")
    print(f"Cash | paper + foil only | {cash['tiers']} tiers, {cash['purchases']} purchases for ${cash['cost']:,}")
    for line in cash["lines"]:
        if line["first_infeasible"]:
            result = f"stopped at {line['first_infeasible']}"
        else:
            result = f"${line['gross']:,} earned / ${line['balance']:,} left / "
            if line["complete_at"]:
                result += f"all gear at {line['complete_at']}"
            else:
                result += f"{line['bought']}/{cash['purchases']} bought / ${line['remaining_cost']:,} still to buy"
                if line["shortfall"]:
                    result += f" / ${line['shortfall']:,} short"
        print(f"  {line['kind']:10} {line['label']}: {result}")
    for pct in sorted({r["pct"] for r in cash["income_grid"]}):
        if not any(r["best"] and r["pct"] == pct for r in cash["income_grid"]):
            print(f"  No income pair qualifies at {pct:g}% Works with other gear and both aids funded.")
    for row in cash["income_grid"]:
        if row["best"]:
            print(f"  Least income spend at {row['pct']:g}% Works with other gear and both aids funded: "
                  f"Luck {row['luck']}, Tip Jar {row['tips']}, ${row['investment']:,} invested, "
                  f"${row['balance']:,} before aids")


def _nonnegative(value):
    if not value.isascii() or not value.isdecimal() or int(value) > JS_MAX_INT:
        raise argparse.ArgumentTypeError("expected a non-negative safe integer")
    return int(value)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
                                     allow_abbrev=False)
    default = ROOT / "evidence/economy"
    parser.add_argument("--out", type=Path, default=default, help="report directory (default evidence/economy)")
    check_budget.add_arguments(parser)
    run = parser.add_mutually_exclusive_group()
    run.add_argument("--reuse", type=Path, metavar="DIR", help="recheck and reuse a previous output directory")
    run.add_argument("--import", dest="refresh", action="store_true", help="refresh the Godot import cache")
    parser.add_argument("--path", help="SP path for reward edits (default completionist). Without edits, compare the earlier grant")
    parser.add_argument("--wins", type=_nonnegative, help="qualifying first wins (omitted count uses feasible maximum)")
    parser.add_argument("--sets", type=_nonnegative, help="total sets including required ones (same maximum rule)")
    for flag, description in (("start", "starting grant"), ("clear", "each quarter, clear and first victory"),
                              ("finale", "extra on finale clear"), ("win", "each first win"), ("set", "each set")):
        parser.add_argument(f"--{flag}-sp", type=_nonnegative, metavar="N", help=f"project SP for {description}")
    parser.add_argument("--price-percent", type=_nonnegative, help="integer %% of quoted prices (default 90 and 110)")
    parser.add_argument("--track", help="reprice one equipment ID (default all)")
    parser.add_argument("--cash-route", default="route", help="reprice a captured cash strategy (default route)")
    args = parser.parse_args(argv)
    if args.price_percent == 0:
        parser.error("--price-percent must be positive")
    if args.path and (args.wins is not None or args.sets is not None):
        parser.error("use --path or a --wins/--sets mix")
    if args.reuse is None:
        check_budget.apply(args.cpu_percent)
    rewards = {key: value for flag, key in REWARDS.items() if (value := getattr(args, flag + "_sp")) is not None}
    try:
        out = args.out.resolve()
        out.mkdir(parents=True, exist_ok=True)
        _protect_csv(out)
        with _report_run(out) as dest:
            sp, cash, source = captures(dest, args.reuse, args.refresh, jobs=args.jobs)
            report = build_report(sp, cash, source, path=args.path, wins=args.wins, sets=args.sets,
                                  rewards=rewards, price_percent=args.price_percent, track=args.track,
                                  cash_route=args.cash_route)
            write_report(dest, report)
        summary(report)
        print(f"Report: {out / 'report.html'}")
        return 0
    except (OSError, ValueError, KeyError, TypeError, ImportError) as exc:
        print(f"Economy analysis failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
