"""Offline porosity audit for the packed paper size profiles.

Reads the export of verify/focused/packed_paper_scale.gd, renders matched beauty and ID passes with
scripts/blender/packed_pile_render.py and measures, per pixel, how far the visible paper lies behind
the surface of the pile's collision columns (the live depths that gameplay walks and aims against).

    python scripts/packed_paper_scale_audit.py --export <export-dir> --blender <blender.exe> --out <dir>

Classes for pixels whose view ray enters a collision column:
  hole    no paper at all along the ray (the floor or room shows through the collision)
  deep    the visible piece's center lies more than 0.5 m past the collision surface
  surface everything else
The renders are offline Blender EEVEE reconstructions with approximate room lighting, not Godot frames.
"""

import argparse
import json
import math
from pathlib import Path
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
RENDER = ROOT / "scripts/blender/packed_pile_render.py"
PROFILES = ["legacy", "bank", "floor"]
# (scene, camera, preset)
VIEWS = [
    ("r4-before", "overview", "normal"), ("r4-before", "strip", "normal"), ("r4-before", "doorway", "normal"),
    ("r4-before", "overview", "low"), ("r4-before", "strip", "low"),
    ("r4-settled", "overview", "normal"),
    ("r2-50k-cut", "campaign-cut", "normal"), ("r2-50k-cut", "closeup", "normal"),
]
# Recipe 4 barrier columns from game/buried/packed_chokepoint.gd: Rect2i(44, 54, 12, 3).
BARRIER = (44, 54, 56, 57)
WIDTH, HEIGHT = 960, 540


def render(blender, export, out, scene, camera, preset, profile, id_pass):
    name = f"{scene}-{camera}-{preset}-{profile}" + ("-id" if id_pass else "")
    target = out / "renders" / f"{name}.png"
    if target.exists():
        return target
    args = [blender, "-b", "--factory-startup", "--python", str(RENDER), "--",
            "--records", str(export / f"{scene}-{profile}-{preset}.f32"), "--cameras", str(export / "scale.json"),
            "--camera", camera, "--out", str(target), "--width", str(WIDTH), "--height", str(HEIGHT), "--native-color"]
    if preset == "low":
        args.append("--low")
    if profile != "legacy":
        args.append("--floor-silhouettes")
    if id_pass:
        args.append("--id-pass")
    result = subprocess.run(args, capture_output=True, text=True)
    if result.returncode != 0 or not target.exists():
        sys.exit(f"render failed: {name}\n{result.stdout[-2000:]}\n{result.stderr[-2000:]}")
    return target


def rays(pose, width, height):
    yaw, pitch = pose["yaw"], pose["pitch"]
    tan = math.tan(math.radians(pose["fov_v"]) / 2.0)
    u = ((np.arange(width) + 0.5) / width * 2.0 - 1.0) * tan * width / height
    v = (1.0 - (np.arange(height) + 0.5) / height * 2.0) * tan
    uu, vv = np.meshgrid(u, v)
    local = np.stack([uu, vv, -np.ones_like(uu)], -1)
    local /= np.linalg.norm(local, axis=-1, keepdims=True)
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    return local @ (ry @ rx).T


def collision_entry(eye, directions, depths, grid):
    """Distance to the first live collision column along each ray, or inf. Marches 2.5 cm steps."""
    gx, gz, cell, layer = grid["x"], grid["z"], grid["cell"], grid["layer"]
    ox, oz = grid["origin"]
    heights = depths.reshape(gz, gx).astype(np.float32) * layer
    flat = directions.reshape(-1, 3)
    entry = np.full(len(flat), np.inf, np.float32)
    cell_hit = np.full(len(flat), -1, np.int64)
    alive = np.ones(len(flat), bool)
    for t in np.arange(0.05, 25.0, 0.025):
        point = eye + flat * t
        below = point[:, 1] < 0.0
        x = np.floor((point[:, 0] - ox) / cell).astype(np.int64)
        z = np.floor((point[:, 2] - oz) / cell).astype(np.int64)
        valid = alive & (x >= 0) & (x < gx) & (z >= 0) & (z < gz)
        inside = np.zeros(len(flat), bool)
        inside[valid] = point[valid, 1] < heights[z[valid], x[valid]]
        inside &= ~below
        entry[inside] = t
        cell_hit[inside] = (z * gx + x)[inside]
        alive &= ~(inside | below)
        if not alive.any():
            break
    return entry.reshape(directions.shape[:2]), cell_hit.reshape(directions.shape[:2])


def measure(id_png, records, depths, grid, pose):
    image = np.asarray(Image.open(id_png).convert("RGB")).astype(np.int64)
    code = (image[..., 0] << 16) | (image[..., 1] << 8) | image[..., 2]
    eye = np.array(pose["position"], float)
    directions = rays(pose, image.shape[1], image.shape[0])
    entry, cells = collision_entry(eye, directions, depths, grid)
    ids = records[:, 12].round().astype(np.int64)
    origin = np.zeros((ids.max() + 2, 3))
    origin[ids] = records[:, [3, 7, 11]]
    seen = code > 0
    piece = np.where(seen, code - 1, 0)
    t_piece = ((origin[piece] - eye) * directions).sum(-1)
    covered = np.isfinite(entry)
    penetration = np.where(seen, t_piece - entry, np.inf)
    hole = covered & ~seen
    deep = covered & seen & (penetration > 0.5)
    bx0, bz0, bx1, bz1 = BARRIER
    barrier = covered & ((cells % grid["x"]) >= bx0) & ((cells % grid["x"]) < bx1) & \
        ((cells // grid["x"]) >= bz0) & ((cells // grid["x"]) < bz1)
    total = int(covered.sum())
    pen = penetration[covered & seen]
    result = {
        "collision_pixels": total,
        "hole_pct": round(100.0 * hole.sum() / max(total, 1), 3),
        "deep_over_0_5m_pct": round(100.0 * deep.sum() / max(total, 1), 3),
        "past_0_25m_pct": round(100.0 * (covered & ((~seen) | (penetration > 0.25))).sum() / max(total, 1), 3),
        "penetration_p50_m": round(float(np.percentile(pen, 50)), 3) if len(pen) else None,
        "penetration_p90_m": round(float(np.percentile(pen, 90)), 3) if len(pen) else None,
        "visible_pieces": int(len(np.unique(code[seen]))),
        "barrier_pixels": int(barrier.sum()),
        "barrier_hole_pct": round(100.0 * (barrier & ~seen).sum() / barrier.sum(), 3) if barrier.sum() else None,
    }
    return result, hole, deep


def overlay(beauty, hole, deep, target):
    image = np.asarray(Image.open(beauty).convert("RGB")).astype(np.float32)
    image[deep] = image[deep] * 0.45 + np.array([255, 214, 0]) * 0.55
    image[hole] = np.array([255, 0, 64])
    Image.fromarray(image.astype(np.uint8)).save(target)


def contact(out, rows, label, target):
    font_h = 22
    cell_w, cell_h = WIDTH // 2, HEIGHT // 2
    sheet = Image.new("RGB", (cell_w * 3, (cell_h + font_h) * len(rows) + 34), (18, 20, 24))
    draw = ImageDraw.Draw(sheet)
    draw.text((8, 8), label, fill=(240, 240, 240))
    for r, (title, paths) in enumerate(rows):
        for c, (profile, path) in enumerate(paths):
            y = 34 + r * (cell_h + font_h)
            sheet.paste(Image.open(path).convert("RGB").resize((cell_w, cell_h)), (c * cell_w, y + font_h))
            draw.text((c * cell_w + 6, y + 4), f"{title} · {profile}", fill=(230, 230, 230))
    sheet.save(target)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--export", required=True)
    parser.add_argument("--blender", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    export, out = Path(args.export), Path(args.out)
    (out / "renders").mkdir(parents=True, exist_ok=True)
    (out / "overlays").mkdir(exist_ok=True)
    meta = json.loads((export / "scale.json").read_text())
    grid = meta["grid"]
    results = {}
    beauty_rows, overlay_rows = [], []
    for scene, camera, preset in VIEWS:
        depths = np.fromfile(export / f"{scene}.depths", dtype=np.uint8)
        pose = meta["cameras"][camera]
        beauty_paths, overlay_paths = [], []
        for profile in PROFILES:
            beauty = render(args.blender, export, out, scene, camera, preset, profile, False)
            id_png = render(args.blender, export, out, scene, camera, preset, profile, True)
            records = np.fromfile(export / f"{scene}-{profile}-{preset}.f32", dtype="<f4").reshape(-1, 16)
            key = f"{scene}/{camera}/{preset}/{profile}"
            results[key], hole, deep = measure(id_png, records, depths, grid, pose)
            target = out / "overlays" / f"{scene}-{camera}-{preset}-{profile}.png"
            overlay(beauty, hole, deep, target)
            beauty_paths.append((profile, beauty))
            overlay_paths.append((profile, target))
            print(key, json.dumps(results[key]))
        beauty_rows.append((f"{scene} {camera} {preset}", beauty_paths))
        overlay_rows.append((f"{scene} {camera} {preset}", overlay_paths))
    (out / "porosity.json").write_text(json.dumps(results, indent=2))
    note = "APPROXIMATE offline Blender reconstruction from exported Godot records, not a Godot frame."
    contact(out, beauty_rows, note + " Columns: legacy | bank | floor", out / "contact-beauty.png")
    contact(out, overlay_rows, note + " Red: no paper inside collision. Yellow: visible paper > 0.5 m inside.",
            out / "contact-porosity.png")


main()
