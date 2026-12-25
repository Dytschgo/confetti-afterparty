"""Check the Foundry marker handoff in paired 720p crown-walk PNGs."""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1] / "evidence" / "express-100m"
PRESETS = {"normal": "1280x720-check", "low": "1280x720-low"}
# Fixed camera crops. The first check sits lower in Low than in Normal.
MARKER = np.s_[460:650, 600:750]
# Keep clear of the old check's radial glints on Normal.
NOZZLE_RIGHT = np.s_[520:620, 780:825]
CROWN = np.s_[440:540, 686:816]
AIM = np.s_[340:380, 620:660]


def read(path):
    with Image.open(path) as image:
        if image.format != "PNG" or image.size != (1280, 720):
            raise ValueError(f"Expected a 1280x720 PNG at {path}")
        return np.asarray(image.convert("RGB"), dtype=np.int16)


def count(mask):
    return int(np.count_nonzero(mask))


def handoff(old, new, delta):
    # Core fill of ForgeShow.ECHO's orange gear (#ffb02e). Mask against
    # the reference first so newly exposed confetti cannot count as retained.
    def gear(frame):
        return np.max(np.abs(frame[MARKER] - (255, 176, 46)), axis=2) <= 10

    reference = gear(old)
    return {
        "old_orange_px": count(reference),
        "new_orange_px": count(gear(new)),
        "retained_orange_px": count(reference & gear(new)),
        "old_orange_changed_by_24_px": count(reference & (delta[MARKER] >= 24)),
        "right_halo_changed_px": count(delta[NOZZLE_RIGHT]),
    }


def check(old, new):
    failures = []
    results = {}
    for preset, folder in PRESETS.items():
        rows = results[preset] = {}
        for index in range(3):
            for tick in (7, 17, 24, 34, 40, 48, 59):
                name = f"arc-{index}-{tick}.png"
                label = f"{preset}/{name}"
                a, b = (read(root / folder / name) for root in (old, new))
                delta = np.max(np.abs(a - b), axis=2)
                row = rows[name] = {"changed_px": count(delta), "aim_changed_px": count(delta[AIM])}
                if row["aim_changed_px"]:
                    failures.append(f"{label}: central 40x40 differs")
                if tick in (7, 17) and row["changed_px"]:
                    failures.append(f"{label}: early discovery changed before handoff")
                if index == 2 and tick in (34, 40, 48):
                    row["crown_changed_px"] = count(delta[CROWN])
                    if row["crown_changed_px"]:
                        failures.append(f"{label}: third seal crown region changed")
                if index == 0 and tick >= 34:
                    row.update(handoff(a, b, delta))
                    if tick in (40, 48):
                        original = row["old_orange_px"]
                        if original < 300:
                            failures.append(f"{label}: insufficient orange reference for comparison")
                        elif row["old_orange_changed_by_24_px"] < 0.8 * original or row["new_orange_px"] > 0.2 * original:
                            failures.append(f"{label}: first orange marker still competes with intake")
                        if row["right_halo_changed_px"]:
                            failures.append(f"{label}: right halo region changed")
    return {
        "old": str(old), "new": str(new), "frames": results,
        "pass": not failures, "failures": failures,
        "limits": (
            "Fixed poses only. Orange means RGB within 10 per channel of #ffb02e. "
            "At ticks 40 and 48 at least 80% of reference orange must change by >=24 in one "
            "channel and at most 20% as many orange pixels may remain in the crop. "
            "Color counts are proxies, not segmentation. Equality preserves the reference "
            "crop, including any pre-existing occlusion. No continuous-motion or readability score."
        ),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--old", type=Path, default=ROOT / "fixed-crown-new")
    parser.add_argument("--new", type=Path, default=ROOT / "fixed-echo-new")
    args = parser.parse_args()
    try:
        result = check(args.old, args.new)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(result, indent=2))
    return 0 if result["pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
