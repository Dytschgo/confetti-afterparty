"""Cut the Afterglow skill art out of the approved concept sheet.

python -I ui/art/tools/extract_afterglow.py <01-afterglow.png> [<glyph folder>]

The glyph folder holds supernova.png, disco_ball.png and time_warp.png, drawn from
the vector symbols of docs/interaction-options/Afterglow-SP.html.
"""
import pathlib
import sys

import numpy as np
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parents[1]
SIZE = 256
# Centre and radius of each medallion's picture, inside its metal ring.
MEDALS = {
    "phantom_express": (1104, 681, 81), "typhoon_drones": (752, 683, 63), "annihilator": (749, 204, 61),
    "solar_guillotine": (1096, 204, 73), "prism_ricochet": (755, 443, 62), "chrono_singularity": (1104, 440, 79),
    "overdrive": (455, 682, 64), "shock": (449, 205, 61), "magnet": (455, 443, 62),
}
# Grey scenes at the right, light on nothing, so they lie on any dark panel.
WAKES = {"wake_saw": (1236, 138, 1672, 312), "wake_prism": (1240, 380, 1672, 560), "wake_train": (1240, 618, 1672, 822)}
CONFETTI = {"confetti_left": (0, 62, 250, 320), "confetti_floor": (0, 660, 320, 941), "confetti_right": (1304, 806, 1672, 941)}


def disc(image):
    big = image.convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    y, x = np.mgrid[0:SIZE, 0:SIZE] + 0.5 - SIZE / 2
    alpha = np.clip(SIZE / 2 - np.hypot(x, y), 0, 1)
    return Image.fromarray(np.dstack([np.asarray(big), (alpha * 255).astype("uint8")]).astype("uint8"), "RGBA")


def unmark(image):
    """The sheet has a tick badge over two medallions: the opposite corner covers it."""
    rgb = np.asarray(image.convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(float)
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    keep = np.clip((np.hypot(x - 222, y - 222) - 50) / 12, 0, 1)[..., None]
    return Image.fromarray((rgb * keep + rgb[::-1, ::-1] * (1 - keep)).astype("uint8"))


def light(sheet, box, floor, feather):
    """Keep what is brighter than the backdrop, as colour with its own alpha."""
    rgb = np.asarray(sheet.crop(box)).astype(float) / 255
    peak = rgb.max(axis=2)
    alpha = np.clip((peak - floor) / (1 - floor), 0, 1) ** 0.8
    colour = np.clip(rgb / np.maximum(peak, 1e-3)[..., None], 0, 1)
    h, w = peak.shape
    y, x = np.mgrid[0:h, 0:w] + 0.5
    for near in (x, y, w - x, h - y):
        alpha = alpha * np.clip(near / feather, 0, 1)
    return Image.fromarray((np.dstack([colour, alpha]) * 255).round().astype("uint8"), "RGBA")


def main():
    sheet = Image.open(sys.argv[1]).convert("RGB")
    for name, (x, y, r) in MEDALS.items():
        medal = sheet.crop((x - r, y - r, x + r, y + r))
        disc(unmark(medal) if name in ("shock", "magnet") else medal).save(OUT / f"skill_{name}.png", optimize=True)
    for name, box in WAKES.items():
        light(sheet, box, 0.09, 26).save(OUT / f"{name}.png", optimize=True)
    for name, box in CONFETTI.items():
        light(sheet, box, 0.13, 14).save(OUT / f"{name}.png", optimize=True)
    if len(sys.argv) > 2:
        for path in sorted(pathlib.Path(sys.argv[2]).glob("*.png")):
            disc(Image.open(path)).save(OUT / f"skill_{path.name}", optimize=True)


main()
