"""Compare two offline drift audit roots. Use --require-pass for a release gate."""

import argparse
import json
from pathlib import Path


SEEDS = (4819, 9173)
VIEWS = {
    f"drift/{state}/{pose}"
    for state in ("before", "partial", "after")
    for pose in ("wide/normal", "doorway/normal", "front/normal", "oblique/normal",
                 "incut/normal", "doorway/low", "front/low")
}
MASKS = {"solid": "30 cm solid", "interior": "8 px eroded"}


def unique_object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("duplicate JSON key")
    return obj


def read_views(root, seed):
    path = root / f"audit-{seed}" / "holes.json"
    report = json.loads(path.read_text(encoding="utf-8-sig"), object_pairs_hook=unique_object)
    views = report["views"]
    if not isinstance(views, dict) or views.keys() != VIEWS:
        raise ValueError(f"{path} must contain exactly the 21 frozen views")
    for name, row in views.items():
        def count(key, minimum, maximum):
            value = row[key]
            if type(value) is not int or not minimum <= value <= maximum:
                raise ValueError(f"{path} {name} invalid {key}")
            return value

        collision = count("collision_px", 1, 960 * 540)
        count("removed_ids_visible", 0, count("visible_pieces", 0, 960 * 540))
        for mask in MASKS:
            pixels = count(f"{mask}_px", 1, collision)
            holes = count(f"hole_{mask}_px", 0, pixels)
            rate = row[f"hole_{mask}_pct"]
            # Use the same rounding and threshold as dense_pilot_audit.py.
            if type(rate) not in (int, float) or rate != round(100.0 * holes / pixels, 3):
                raise ValueError(f"{path} {name} inconsistent {mask} hole percentage")
    return views


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--require-pass", action="store_true",
                        help="exit 1 if any candidate mask exceeds 1%% or a removed ID appears")
    args = parser.parse_args()
    try:
        runs = [{seed: read_views(root, seed) for seed in SEEDS}
                for root in (args.baseline, args.candidate)]
    except (OSError, ValueError, TypeError, KeyError) as error:
        parser.error(str(error))

    for label, run in zip(("baseline", "candidate"), runs):
        failed = set()
        for seed, views in run.items():
            for mask, title in MASKS.items():
                key = f"hole_{mask}_pct"
                worst = max(sorted(views), key=lambda name: views[name][key])
                over = [name for name, row in views.items() if row[key] > 1]
                failed.update((seed, name) for name in over)
                print(f"{label} {seed} {title}  {len(over)}/21 over 1%  "
                      f"worst {views[worst][key]:.3f}% {worst}")
            leaks = {name: row["removed_ids_visible"] for name, row in views.items()
                     if row["removed_ids_visible"]}
            failed.update((seed, name) for name in leaks)
            print(f"{label} {seed} visible removed IDs across views  {sum(leaks.values())}"
                  f" in {len(leaks)}/21 views")
        print(f"{label}  {'FAIL' if failed else 'PASS'}  {len(failed)}/42 views failed")
    for mask, title in MASKS.items():
        key = f"hole_{mask}_pct"
        changes = [runs[1][seed][view][key] - runs[0][seed][view][key]
                   for seed in SEEDS for view in VIEWS]
        print(f"{title}  {sum(d < 0 for d in changes)} improved, "
              f"{changes.count(0)} tied, {sum(d > 0 for d in changes)} worse")
    return int(args.require_pass and bool(failed))


if __name__ == "__main__":
    raise SystemExit(main())
