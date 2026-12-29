"""Headless checks for local edits. Run from the project root.

    python -B scripts/check.py --list
    python -B scripts/check.py quick
    python -B scripts/check.py full [--base HEAD~3] [--list] [--logs evidence/full-01]
    python -B scripts/check.py settings controls
    python -B scripts/check.py changed [--base HEAD~3] [--list]
    python -B scripts/check.py smoke --logs evidence/smoke-01
    python -B scripts/check.py failed evidence/smoke-01/summary.json
"""
import argparse
import json
from pathlib import Path
import subprocess
import sys

import check_all
import check_budget
from check_all import changed_paths
from check_cases import CASES, LONG


SETTINGS = ("options", "campaign_menus")
DAMAGED = tuple(CASES["damaged_settings"])
ECONOMY = tuple(sorted(check_all.ECONOMY_CAPTURES))
SMOKE = ("campaign_menus", "piles", "first_sale", "campaign_shop", "journey",
         "collection_activities", "factory_boss", "music")
GROUPS = {
    "settings": SETTINGS,
    "settings-load": (*SETTINGS, *DAMAGED),
    "controls": ("controls", "moved_arrows_0_2", "moved_mouse_1_3"),
    "shop": ("campaign_shop", "collection_shop", "campaign_money_fit"),
    "sp": ("skill_training", *ECONOMY),
    "cash": ("collection_economy", *ECONOMY),
    "economy": ECONOMY,
    "cleaning": ("piles", "vacuum_suction", "first_sale"),
    "passives": ("skill_cleaning", "skill_passives"),
    "tour": ("tour_entry", "scale_field", "tour_motion"),
    "rooms": ("door_save", "quick_hotel", "card_lobby_club_close0"),
    "boss": ("factory_boss", "boss_decisions", "boss_fairness", "skill_passives"),
    "melee": tuple(CASES["boss_melee"]),
    "audio": ("music", "foley", "collector_audio", "voice_checks"),
    "shutdown": ("quit_loading_8_100", "connected_mix", "connected_speech", "works_help"),
    "saves": ("journey", "concurrent_save", "beta_migration", *DAMAGED),
    "smoke": SMOKE,
    "quick": (*SMOKE, *ECONOMY),
}

# Narrow overrides for shared files and features missing from the PowerShell map.
PATH_GROUPS = {
    "ui/settings_panel.gd": ("settings",),
    "ui/campaign_menus.gd": ("settings",),
    "game/options.gd": ("settings-load",),
    "game/ledger.gd": ("saves", "economy"),
    "game/campaign/profile_records.gd": ("saves", "economy"),
    "game/campaign/journey.gd": ("saves", "economy"),
    "game/controls.gd": ("controls",),
    "game/look_motion.gd": ("controls",),
    "ui/campaign_shop.gd": ("shop", "economy"),
    "ui/room_card.gd": ("rooms",),
    "game/factory/boss/boss_scene.gd": ("boss", "economy"),
    "game/factory/boss/boss_melee.gd": ("melee",),
    "game/sounds.gd": ("audio",),
    "default_bus_layout.tres": ("audio",),
}

# full_plan reads PATH_GROUPS as impact topics. Keep local-only selections separate.
LOCAL_CASES = {
    "game/campaign/room_audio.gd": ("music", *GROUPS["shutdown"]),
    "game/sounds.gd": (*GROUPS["audio"], "skill_cleaning"),
    "game/factory/valley/valley_scene.gd": ("beta_journey", *ECONOMY),
    "game/factory/valley/valley_hud.gd": ("beta_journey",),
    "game/factory/valley/valley_audio.gd": ("beta_journey",),
}


def group_cases(groups):
    return list(dict.fromkeys(name for group in groups for name in GROUPS[group]))


def focused_matches(paths):
    """Ask the existing selector once. Filenames are data, never shell commands."""
    data = subprocess.check_output(
        ["pwsh", "-NoProfile", "-NonInteractive", "-File", "scripts/check-paths.ps1"],
        cwd=check_all.ROOT, input=json.dumps(paths).encode("ascii"))
    return [json.loads(line) for line in data.splitlines()]


def changed_cases(paths):
    if not paths:
        raise ValueError("No changed files. Try changed --base HEAD~1 or choose a group with --list.")
    paths = {path.replace("\\", "/").removesuffix(".uid") for path in paths}
    quick = set().union(*GROUPS.values())
    matches = {path: group_cases(groups) for path, groups in PATH_GROUPS.items() if path in paths}
    matches.update({path: names for path, names in LOCAL_CASES.items() if path in paths})
    # A single script can represent dozens of launches or entire walks.
    scripts = {}
    for name, (script, _) in check_all.cases().items():
        path = f"verify/{script}.gd"
        if path in paths:
            scripts.setdefault(path, set()).add(name)
    for path, variants in scripts.items():
        matches[path] = variants - LONG if len(variants) == 1 else variants & quick
    pending = sorted(paths - matches.keys())
    if pending:
        for path, names in zip(pending, focused_matches(pending), strict=True):
            matches[path] = quick.intersection(names)
    unmapped = sorted(path for path, names in matches.items() if not names)
    if unmapped:
        print("No quick check for " + ", ".join(map(repr, unmapped)) +
              ". Pick a group or an exact check_all.py --only case.", file=sys.stderr)
    selected = set().union(*matches.values())
    if selected.intersection(ECONOMY):
        selected.update(ECONOMY)
    if not selected:
        raise ValueError("No matching checks. See --list or run smoke explicitly.")
    return sorted(selected)


def failed_cases(path):
    rows = json.loads(Path(path).read_text(encoding="utf-8-sig"))
    if not isinstance(rows, list) or not rows:
        raise ValueError("Expected a nonempty check_all.py summary.json array")
    catalog = check_all.cases()
    seen = set()
    failed = []
    for i, row in enumerate(rows, 1):
        if not isinstance(row, dict):
            raise ValueError(f"Invalid summary entry {i}")
        label, broken = row.get("label"), row.get("broken")
        if not isinstance(label, str) or label not in catalog or label in seen:
            raise ValueError(f"Unknown or duplicate label in summary entry {i}: {label!r}")
        if not isinstance(broken, list) or any(not isinstance(s, str) or not s.strip() for s in broken):
            raise ValueError(f"Invalid broken list in summary entry {i}")
        seen.add(label)
        if broken:  # A passing diagnostic retry never erases the first failure.
            failed.append(label)
    return failed


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
                                     allow_abbrev=False)
    parser.add_argument("targets", nargs="*", help="groups, full, changed, or failed <summary.json>")
    parser.add_argument("--base", help="include committed changes since the merge base with this revision")
    parser.add_argument("--list", action="store_true", help="show groups or preview a selection without Godot")
    check_budget.add_arguments(parser, workers=False)
    parallel_jobs = check_all.default_jobs(True)
    defaults = f"default {check_budget.DEFAULT_JOBS}"
    if parallel_jobs != check_budget.DEFAULT_JOBS:
        defaults = (f"Windows defaults to {parallel_jobs} for full, up to {parallel_jobs} for groups and changed, "
                    f"and {check_budget.DEFAULT_JOBS} for failed")
    parser.add_argument("--jobs", type=check_budget._jobs, metavar="N",
                        help=f"concurrent cases sharing the budget ({defaults})")
    parser.add_argument("--logs", help="retain results in a new directory")
    parser.add_argument("--import", dest="refresh", action="store_true", help="refresh Godot imports first")
    args = parser.parse_args(argv)
    targets = args.targets
    if args.base is not None and targets not in (["changed"], ["full"]):
        parser.error("--base requires changed or full")
    if not targets:
        if not args.list:
            parser.error("Choose a group, full, changed or failed. Use --list for groups.")
        for group, cases in GROUPS.items():
            print(f"{group:15} {', '.join(cases)}")
        print("full            adaptive regression suite, optionally --base REV")
        print("changed         staged, unstaged and untracked files, optionally --base REV")
        print("failed FILE     broken cases from a check_all.py summary.json")
        return 0
    options = ["--no-retry", "--cpu-percent", str(args.cpu_percent)]
    if args.list:
        options.append("--list")
    if args.refresh:
        options.append("--import")
    if args.logs:
        options.extend(["--logs", args.logs])
    if targets == ["full"]:
        if args.base is not None:
            options.append(f"--base={args.base}")
        return check_all.main(["--full", "--jobs", str(args.jobs or parallel_jobs), *options])

    try:
        if targets == ["changed"]:
            if not args.list and sys.platform == "win32":
                check_budget.apply(args.cpu_percent)  # Include Git and the PowerShell selector.
            names = changed_cases(changed_paths(args.base))
        elif targets[0] == "failed":
            if len(targets) != 2:
                parser.error("failed needs one check_all.py summary.json path")
            names = failed_cases(targets[1])
            if not names:
                print("No failures in the summary. Nothing to rerun.")
                return 0
        else:
            for group in targets:
                if group not in GROUPS:
                    parser.error(f"Unknown group or invalid arguments for {group!r}. See --help and --list.")
            names = group_cases(targets)
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc))

    # Never delegate an unspecified selection: the runner defaults to all ordinary cases.
    if not names:
        parser.error("No cases selected")
    if not args.list:
        print("Selected: " + ", ".join(names), flush=True)
    limit = check_budget.DEFAULT_JOBS if targets[0] == "failed" else parallel_jobs
    jobs = args.jobs or min(limit, len(names))
    return check_all.main(["--only", ",".join(names), "--jobs", str(jobs), *options])


if __name__ == "__main__":
    sys.exit(main())
