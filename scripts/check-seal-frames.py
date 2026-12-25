"""Compare matched 720p arc-walk captures. Read PNGs only, print a JSON receipt."""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1] / "evidence" / "express-100m"
PRESETS = {"normal": "1280x720-check", "low": "1280x720-low"}
RETICLE = np.s_[345:375, 625:655]
MOUTH = np.s_[440:650, 620:880]
CROWN = np.s_[440:505, 690:810]
# A successful _sweep also advances the arc that tick. The walk's
# zero-based tick 34 can already include 36 updates (0.60 s > 0.58 s).
ARRIVAL = (34, 40, 48)


def read_frame(path):
    with Image.open(path) as image:
        if image.format != "PNG" or image.size != (1280, 720):
            raise ValueError(f"Expected a 1280x720 PNG at {path}")
        return np.asarray(image.convert("RGB"), dtype=np.int16)


def count(mask):
    return int(np.count_nonzero(mask))


def luma(rgb):
    # Encoded 8-bit Rec. 709 luma proxy, not display luminance.
    return rgb @ np.array([0.2126, 0.7152, 0.0722])


def bright_edges(y, bright):
    """Count strong horizontal/vertical transitions touching a bright reference pixel."""
    return sum(
        count((np.abs(np.diff(y, axis=axis)) >= 64) & adjacent)
        for axis, adjacent in enumerate((bright[1:] | bright[:-1], bright[:, 1:] | bright[:, :-1]))
    )


def visibility(old, new):
    before, after = luma(old[MOUTH]), luma(new[MOUTH])
    bright = before >= 180
    return {
        "bright_reference_px": count(bright),
        "darkened_by_64_px": count(bright & (before - after >= 64)),
        "strong_edges_old": bright_edges(before, bright),
        "strong_edges_new": bright_edges(after, bright),
    }


def compare(old, new):
    failures = []
    results = {}
    for preset, folder in PRESETS.items():
        rows = results[preset] = {}
        for seal in range(3):
            for tick in (7, 17, 24, 34, 40, 48, 59):
                name = f"arc-{seal}-{tick}.png"
                label = f"{preset}/{name}"
                a, b = (read_frame(root / folder / name) for root in (old, new))
                diff = np.max(np.abs(a - b), axis=2)
                changed = count(diff)
                row = rows[name] = {"changed_px": changed}
                if tick not in ARRIVAL:
                    if changed:
                        failures.append(f"{label}: mismatch outside the arrival window")
                    continue
                reticle = count(diff[RETICLE])
                outside = changed - count(diff[MOUTH])
                visible = count(diff[MOUTH] >= 24)
                row.update(
                    reticle_changed_px=reticle,
                    changed_outside_nozzle_px=outside,
                    nozzle_delta24_px=visible,
                    crown_delta24_px=count(diff[CROWN] >= 24),
                    bright=visibility(a, b),
                )
                if reticle:
                    failures.append(f"{label}: central 30x30 changed")
                if outside:
                    failures.append(f"{label}: change beyond nozzle window")
                if tick != 34 and visible < 100:
                    failures.append(f"{label}: fewer than 100 nozzle pixels changed by 24 RGB steps")
        # Compare old-to-new deltas within each view. Subtracting the two
        # different plates' camera views directly would count the scenery.
        first = rows["arc-0-40.png"]["crown_delta24_px"]
        third = rows["arc-2-40.png"]["crown_delta24_px"]
        if third < first + 50:
            failures.append(f"{preset}: third crown lacks a distinct footprint at tick 40")
    return {
        "old": str(old), "new": str(new), "frames": results, "failures": failures,
        "pass": not failures,
        "limits": (
            "Matched RGB differences only. Tick 59 equality excludes added residue versus the old capture. "
            "The bright mask uses old nozzle pixels with encoded luma >=180 including prior effects. "
            "Edges are adjacent luma differences >=64 there. These proxies do not establish human legibility."
        ),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--old", type=Path, default=ROOT / "pass-arc-2")
    parser.add_argument("--new", type=Path, default=ROOT / "pass-arc-3")
    args = parser.parse_args()
    try:
        report = compare(args.old, args.new)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(report, indent=2))
    return 0 if report["pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
