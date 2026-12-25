"""World-scale sheet: floor scraps against each packed paper profile, drawn at the same millimetre scale.

    python scripts/packed_paper_scale_sheet.py <out.png> <out.json>

Rows use each source's own recipe. Floor rows cut the paper_view.gd atlas regions at the floor
shader's 0.38 alpha cutoff and apply its scallop and plus discards. Pile rows draw the 16-rim fan
polygons from packed_paper.gdshader. Colors are what the native Compatibility frames display: the
floor and matched profiles show the palette hex, the legacy pile shows the linearized values.
Each cell shows the largest piece of its shape (k = 10) with the smallest (k = 0) outlined inside it.
"""

import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
REGIONS = [(82, 265, 484, 172), (744, 160, 372, 357), (112, 731, 411, 420), (665, 784, 525, 308),
           (808, 216, 248, 248), (808, 216, 248, 248)]
NAMES = ["strip", "torn square", "disc", "card", "scalloped", "plus"]
PALETTE = ["#ff526a", "#ffe373", "#4cf2cb", "#ff83d5", "#98eb76", "#79adff", "#ff984b"]
PX_PER_MM = 0.8
CELL = 360
LABEL_W = 250


def hex_rgb(c):
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], float) / 255.0


def linear(rgb):
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def floor_mask(shape, size_mm):
    """Floor scrap: atlas alpha of its region on a quad of aspect * size, with the shader's discards."""
    atlas = np.asarray(Image.open(ROOT / "assets/art/confetti-pieces.png").convert("RGBA")).astype(float) / 255.0
    x, y, w, h = REGIONS[shape]
    aspect = np.array([w, h]) / max(w, h)
    quad = aspect * size_mm * PX_PER_MM
    region = Image.fromarray((atlas[y:y + h, x:x + w] * 255).astype(np.uint8))
    region = np.asarray(region.resize((max(1, int(quad[0])), max(1, int(quad[1]))), Image.BILINEAR)).astype(float) / 255
    mask = region[..., 3] >= 0.38
    hh, ww = mask.shape
    v, u = np.mgrid[0:hh, 0:ww]
    p = np.stack([np.abs((u + 0.5) / ww * 2 - 1), np.abs((v + 0.5) / hh * 2 - 1)], -1)
    big, small = p.max(-1), p.min(-1)
    if shape == 4:
        mask &= ~(((big - 1.23) ** 2 + small ** 2 < 0.57 ** 2) | ((np.maximum(p - 0.83, 0) ** 2).sum(-1) > 0.14 ** 2))
    if shape == 5:
        mask &= ~((((p - 0.85) ** 2).sum(-1) < 0.62 ** 2) |
                  (np.maximum(big - 0.67, 0) ** 2 + np.maximum(small - 0.12, 0) ** 2 > 0.30 ** 2))
    return mask, region[..., :3]


def rim(count=16):
    corners = [(1, -1), (1, 1), (-1, 1), (-1, -1)]
    points = []
    for side in range(4):
        a, b = np.array(corners[side], float), np.array(corners[(side + 1) % 4], float)
        for step in range(count // 4):
            points.append(a + (b - a) * step / (count // 4))
    return np.array(points)


def legacy_outline(shape, q, phase=0.0):
    angle = math.atan2(q[1], q[0])
    d = np.array([math.cos(angle), math.sin(angle)])
    if shape == 0:
        return q * [1.0, 0.355]
    if shape == 3:
        return q * [1.0, 0.59]
    if shape == 1:
        return q * 0.9 * (1 + 0.07 * math.sin(angle * 5 + phase))
    if shape == 2:
        return d * 0.92 * (1 + 0.06 * math.sin(angle * 3 + phase))
    if shape == 4:
        return q * 0.86 * (0.8 + 0.2 * abs(math.cos(2 * angle)))
    return d * (0.42 + 0.53 * abs(math.cos(2 * angle)) ** 1.6)


def matched_outline(shape, q, phase=0.0):
    angle = math.atan2(q[1], q[0])
    d = np.array([math.cos(angle), math.sin(angle)])
    if shape == 0:
        return q * [0.931, 0.287]
    if shape == 3:
        return np.array([q[0] * 0.85 + q[1] * 0.10, q[1] * 0.24])
    if shape == 1:
        return q * [0.88, 0.85] * (1 + 0.04 * math.sin(angle * 5 + phase))
    if shape == 2:
        return d * 0.905 * (1 + 0.03 * math.sin(angle * 3 + phase))
    x_side = abs(q[0]) >= abs(q[1])
    n = np.array([np.sign(q[0]), 0.0]) if x_side else np.array([0.0, np.sign(q[1])])
    t = q[1] if x_side else q[0]
    along = np.array([0.0, 1.0]) if x_side else np.array([1.0, 0.0])
    s = abs(t)
    if shape == 4:
        scoop = 0.34 * max(0.0, 1.0 - (s / 0.5) ** 2)
        return 0.964 * (n * (1.0 - scoop) + along * t)
    if s <= 0.5:
        c = np.array([0.97, 0.0]) + (np.array([0.90, 0.30]) - np.array([0.97, 0.0])) * s / 0.5
    else:
        c = np.array([0.90, 0.30]) + (np.array([0.412, 0.412]) - np.array([0.90, 0.30])) * (s - 0.5) / 0.5
    return n * c[0] + along * np.sign(t) * c[1]


def polygon(fn, shape, half_mm):
    return np.array([fn(shape, q) for q in rim()]) * half_mm * PX_PER_MM


def floor_size(k, shape, bank=False):
    size = 0.082 + k * 0.0054
    if shape in (0, 3):
        size *= 1.24
    return size * (1.68 if bank else 1.0) * 1000.0


def extent_mm(points):
    best = None
    for a in np.linspace(0, math.pi, 180, endpoint=False):
        r = points @ np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
        span = r.max(0) - r.min(0)
        if best is None or span[0] * span[1] < best[0] * best[1]:
            best = span
    return sorted((best / PX_PER_MM).tolist(), reverse=True)


def main():
    out_png, out_json = sys.argv[1], sys.argv[2]
    rows = [("Floor scrap · paper_view", "floor", False), ("Fan / bank paper · paper_view ×1.68", "floor", True),
            ("Pile LEGACY (staged default)", "legacy", None), ("Pile BANK profile (opt-in)", "matched", True),
            ("Pile FLOOR profile (opt-in)", "matched", False)]
    sheet = Image.new("RGB", (LABEL_W + CELL * 6, 60 + CELL * len(rows) + 40), (34, 40, 44))
    draw = ImageDraw.Draw(sheet)
    draw.text((10, 10), f"World scale {PX_PER_MM} px/mm. Largest piece of each shape (fill) with the smallest outlined. "
              "Native display colors. Grid = 50 mm. Approximate silhouettes, not a Godot frame.", fill=(240, 240, 240))
    for shape in range(6):
        draw.text((LABEL_W + shape * CELL + 8, 36), NAMES[shape], fill=(240, 240, 240))
    table = {}
    for r, (label, kind, bank) in enumerate(rows):
        top = 60 + r * CELL
        draw.text((10, top + CELL // 2 - 20), label, fill=(240, 240, 240))
        for gx in range(LABEL_W, LABEL_W + CELL * 6, int(50 * PX_PER_MM)):
            draw.line([(gx, top), (gx, top + CELL - 1)], fill=(46, 54, 58))
        for gy in range(top, top + CELL, int(50 * PX_PER_MM)):
            draw.line([(LABEL_W, gy), (LABEL_W + CELL * 6, gy)], fill=(46, 54, 58))
        for shape in range(6):
            color_hex = PALETTE[(shape * 3 + r) % 7]
            rgb = hex_rgb(color_hex)
            shown = linear(rgb) if kind == "legacy" else rgb
            center = np.array([LABEL_W + shape * CELL + CELL / 2, top + CELL / 2])
            spans = []
            for k in (10, 0):
                if kind == "floor":
                    mask, paper = floor_mask(shape, floor_size(k, shape, bank))
                    tint = (shown * (0.46 + 0.54 * paper) * 255).clip(0, 255).astype(np.uint8)
                    hh, ww = mask.shape
                    origin = (int(center[0] - ww / 2), int(center[1] - hh / 2))
                    ys, xs = np.nonzero(mask)
                    spans.append(extent_mm(np.stack([xs, ys], -1).astype(float)))
                    if k == 10:
                        rgba = np.concatenate([tint, (mask * 255).astype(np.uint8)[..., None]], -1)
                        piece = Image.fromarray(rgba, "RGBA")
                        sheet.paste(piece, origin, piece)
                    else:
                        draw.rectangle([origin, (origin[0] + ww, origin[1] + hh)], outline=(255, 255, 255))
                else:
                    half = (0.14 + 0.06 * k / 10) * 1000 if kind == "legacy" else floor_size(k, shape, bank) / 2
                    fn = legacy_outline if kind == "legacy" else matched_outline
                    pts = polygon(fn, shape, half)
                    spans.append(extent_mm(pts))
                    xy = [tuple(p) for p in (pts + center)]
                    if k == 10:
                        draw.polygon(xy, fill=tuple((shown * 0.92 * 255).astype(int)))
                    else:
                        draw.polygon(xy, outline=(255, 255, 255))
            table.setdefault(label, {})[NAMES[shape]] = {
                "long_mm": [round(spans[1][0]), round(spans[0][0])], "short_mm": [round(spans[1][1]), round(spans[0][1])]}
    bar_y = 60 + CELL * len(rows) + 14
    draw.rectangle([(LABEL_W, bar_y), (LABEL_W + 100 * PX_PER_MM, bar_y + 8)], fill=(255, 255, 255))
    draw.text((LABEL_W + 100 * PX_PER_MM + 10, bar_y - 3), "100 mm", fill=(240, 240, 240))
    sheet.save(out_png)
    Path(out_json).write_text(json.dumps(table, indent=2))


main()
