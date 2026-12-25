"""Extract the shipped UI texture regions from the approved modern-metallic artwork.

The artwork is ImageGen output reviewed and approved for Confetti Afterparty (see
ui/art/PROVENANCE.md). This script only crops, isolates and downsamples it; it never
regenerates or repaints pixels, except `button_focus_overlay.png`, which keeps only the
teal reveal line of the approved focused-button sprite so it can sit over any face.

Usage: python -I ui/art/tools/extract_ui_art.py <approved-artwork-dir> [<out-dir>]
Requires Pillow, NumPy and SciPy. Output textures are exported at twice their
1280x720 display size; ui/ui_skin.gd draws them at half scale.
"""
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

SRC = Path(sys.argv[1])
OUT = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parents[1]

# name: (sheet, (x, y, w, h) search box in sheet pixels, output width or ("h", height))
SPRITES = {
    "room_plate": ("01-room-and-objective.png", (150, 60, 1870, 290), ("h", 80)),
    "objective_plate": ("01-room-and-objective.png", (300, 420, 1560, 260), ("h", 68)),
    "progress_plate": ("02-cleanup-progress.png", (40, 90, 2100, 370), 680),
    "progress_tick": ("02-cleanup-progress.png", (190, 500, 150, 140), ("k", "progress_plate")),
    "progress_fill": ("02-cleanup-progress.png", (460, 530, 1560, 95), ("k", "progress_plate")),
    "cash_plate": ("03-cash-and-pending.png", (140, 10, 1890, 310), ("h", 80)),
    "pending_plate": ("03-cash-and-pending.png", (520, 330, 1130, 205), ("h", 60)),
    "delta_chip": ("03-cash-and-pending.png", (840, 540, 495, 175), ("h", 56)),
    "bag_plate": ("04-bag-and-tool.png", (90, 0, 1990, 380), 660),
    "bag_fill": ("04-bag-and-tool.png", (110, 390, 1945, 190), ("k", "bag_plate")),
    "tool_plate": ("04-bag-and-tool.png", (450, 580, 1255, 145), ("h", 56)),
    "keycap": ("05-interaction-and-alerts.png", (70, 110, 350, 300), ("h", 72)),
    "prompt_plate": ("05-interaction-and-alerts.png", (470, 125, 1260, 275), ("h", 84)),
    "unload_plate": ("05-interaction-and-alerts.png", (10, 505, 930, 265), 560),
    "alert_plate": ("05-interaction-and-alerts.png", (940, 450, 830, 345), ("h", 116)),
    "relic_shelf": ("06-relic-shelf.png", (200, 15, 1370, 425), 500),
    "slot_empty": ("06-relic-shelf.png", (450, 475, 395, 395), 160),
    "slot_owned": ("06-relic-shelf.png", (930, 475, 395, 395), 160),
    "button_primary": ("07-button-states.png", (350, 0, 1470, 146), ("wh", 960, 92)),
    "button_secondary": ("07-button-states.png", (350, 146, 1470, 146), ("wh", 960, 92)),
    "button_focused": ("07-button-states.png", (350, 292, 1470, 148), ("wh", 960, 92)),
    "button_pressed": ("07-button-states.png", (350, 440, 1470, 146), ("wh", 960, 92)),
    "button_disabled": ("07-button-states.png", (350, 586, 1470, 139), ("wh", 960, 92)),
    "slider_track": ("08-settings-controls.png", (320, 0, 1530, 160), ("h", 40)),
    "slider_fill": ("08-settings-controls.png", (425, 165, 1320, 85), ("k", "slider_track")),
    "slider_thumb": ("08-settings-controls.png", (1000, 245, 175, 165), 56),
    "toggle_off": ("08-settings-controls.png", (560, 385, 500, 185), ("h", 52)),
    "toggle_on": ("08-settings-controls.png", (1115, 385, 500, 185), ("h", 52)),
    "readout_plate": ("08-settings-controls.png", (780, 570, 615, 154), ("h", 60)),
    "shop_shell": ("09-supplies-shop.png", (40, 10, 1460, 615), 1000),
    "shop_row": ("09-supplies-shop.png", (140, 628, 1255, 195), ("h", 152)),
    "shop_row_selected": ("09-supplies-shop.png", (140, 822, 1255, 200), ("h", 152)),
    "icon_width": ("10-upgrade-icons.png", (10, 200, 450, 360), 128),
    "icon_speed": ("10-upgrade-icons.png", (455, 230, 440, 300), 128),
    "icon_capacity": ("10-upgrade-icons.png", (900, 140, 375, 450), ("h", 128)),
    "icon_value": ("10-upgrade-icons.png", (1310, 210, 405, 345), 128),
    "icon_unload": ("10-upgrade-icons.png", (1720, 170, 440, 415), 128),
    "dialog_frame": ("11-menu-shells.png", (15, 10, 1425, 705), 980),
    "stat_plate": ("11-menu-shells.png", (1460, 215, 700, 285), ("h", 112)),
    "photo_frame": ("12-photo-frame.png", (50, 15, 1570, 910), 920),
    "item_skate": ("15-disco-skate.png", None, 256),
    "item_remote": ("16-stage-fan-remote.png", None, ("h", 256)),
    "item_fan": ("17-stage-fan.png", None, 256),
    "item_crown": ("18-party-crown.png", None, 600),
    "item_vac": ("19-lobby-vac.png", None, 400),
}
BACKDROPS = {"title_backdrop": "13-title-backdrop.png", "sunrise_backdrop": "14-sunrise-backdrop.png"}


def isolate(rgba: np.ndarray) -> np.ndarray:
    """Keeps the connected sprite(s) and drops faint generation fringe around them."""
    alpha = rgba[..., 3]
    solid = alpha > 40
    labels, count = ndimage.label(ndimage.binary_closing(solid, iterations=4))
    if count == 0:
        raise ValueError("empty crop")
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    keep = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s >= max(sizes) * 0.02])
    keep = ndimage.binary_dilation(keep, iterations=2)
    out = rgba.copy()
    out[..., 3] = np.where(keep, alpha, 0)
    ys, xs = np.where(out[..., 3] > 8)
    return out[ys.min(): ys.max() + 1, xs.min(): xs.max() + 1]


def premultiplied_resize(img: Image.Image, size: tuple) -> Image.Image:
    # Resize in premultiplied space so transparent edges do not bleed dark fringes.
    return img.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    factors: dict = {}
    manifest = {}
    for name, (sheet, box, target) in SPRITES.items():
        im = np.array(Image.open(SRC / sheet).convert("RGBA"))
        if box:
            x, y, w, h = box
            im = im[y: y + h, x: x + w]
        crop = isolate(im)
        ch, cw = crop.shape[:2]
        if isinstance(target, tuple) and target[0] == "wh":
            # The five button states share one footprint in the art; trim noise differs.
            k = target[2] / ch
        elif isinstance(target, tuple) and target[0] == "h":
            k = target[1] / ch
        elif isinstance(target, tuple) and target[0] == "k":
            k = factors[target[1]]
        else:
            k = target / cw
        factors[name] = k
        size = (max(1, round(cw * k)), max(1, round(ch * k)))
        if isinstance(target, tuple) and target[0] == "wh":
            size = (target[1], target[2])
        img = premultiplied_resize(Image.fromarray(crop), size)
        img.save(OUT / f"{name}.png", optimize=True)
        manifest[name] = {"source": sheet, "search_box": list(box) if box else None, "scale": round(k, 4), "size": list(size)}
        print(f"{name:20s} {sheet:28s} -> {size}")

    # Focus overlay: the teal reveal line that the focused state adds to the secondary face.
    focused = np.array(Image.open(OUT / "button_focused.png")).astype(np.int16)
    secondary = np.array(Image.open(OUT / "button_secondary.png")).astype(np.int16)
    r, g, b = focused[..., 0], focused[..., 1], focused[..., 2]
    teal = (g - r > 35) & (b - r > 25)
    teal &= ~((secondary[..., 1] - secondary[..., 0] > 35) & (secondary[..., 2] - secondary[..., 0] > 25))
    teal = ndimage.binary_opening(teal, iterations=1)
    overlay = np.zeros_like(focused, dtype=np.uint8)
    overlay[..., :3] = focused[..., :3].astype(np.uint8)
    overlay[..., 3] = np.where(ndimage.binary_dilation(teal), 255, 0).astype(np.uint8)
    overlay[..., 3] = ndimage.uniform_filter(overlay[..., 3].astype(float), 2).astype(np.uint8)
    Image.fromarray(overlay).save(OUT / "button_focus_overlay.png", optimize=True)
    manifest["button_focus_overlay"] = {"source": "07-button-states.png", "derived_from": "button_focused"}
    # Only the overlay ships; the full focused face is an intermediate.
    (OUT / "button_focused.png").unlink()
    del manifest["button_focused"]

    for name, sheet in BACKDROPS.items():
        Image.open(SRC / sheet).convert("RGB").save(OUT / f"{name}.jpg", quality=88, optimize=True, progressive=False)
        manifest[name] = {"source": sheet, "scale": 1.0}
    sources = sorted({v["source"] for v in manifest.values()})
    out = {
        "sources": {name: hashlib.sha256((SRC / name).read_bytes()).hexdigest() for name in sources},
        "textures": manifest,
    }
    (OUT / "tools" / "manifest.json").write_text(json.dumps(out, indent=1) + "\n")


if __name__ == "__main__":
    main()
