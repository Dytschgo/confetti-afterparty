"""Offline hole audit for the experimental dense paper pilot.

Reads the export of verify/focused/dense_pilot.gd, renders matched beauty and ID passes of each pitch
before and after the cut with scripts/blender/packed_pile_render.py (FLOOR silhouettes, native color)
and compares every pixel with the pilot's live collision columns.

    python scripts/dense_pilot_audit.py --export <export-dir> --blender <blender.exe> --out <dir> [--jobs 3]
        [--pitches p12x,p15x]

Use --pitches drift for the three-stage export from verify/focused/drift.gd.

Per pixel whose view ray enters a collision column before the floor:
  hole      no paper anywhere along the ray: floor or room shows through the collision
  deep      the visible piece's center lies more than 0.25 m past the collision surface
The marked interior is that collision mask eroded by ERODE pixels, so the silhouette and the
fringe of scraps around it are measured separately as the edge band. The solid interior is the
world-space alternative: rays that stay inside live collision for at least SOLID meters past their
entry, which excludes grazing passes over stepped crests, shoulders and tapered ends. After the cut, floor pixels in
the emptied passage are classed as bare (no paper) or covered by fringe from the walls. Any removed
ID found in an after-cut ID pass is a failure. Renders are offline Blender EEVEE reconstructions
with approximate room lighting, not Godot frames.
"""

import argparse
from functools import lru_cache
from concurrent.futures import ThreadPoolExecutor
import json
import math
from pathlib import Path
import subprocess
import sys
import time

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
RENDER = ROOT / "scripts/blender/packed_pile_render.py"
PITCHES = ["p1x", "p8x", "p12x", "p15x"]
STATES = ["before", "after"]
VIEWS = [("doorway", "normal"), ("front", "normal"), ("oblique", "normal"), ("incut", "normal"),
         ("doorway", "low"), ("front", "low")]
WIDTH, HEIGHT = 960, 540
ERODE = 8
SOLID = 0.30
SIZE = (2.5, 1.0)


def job_name(pitch, state, camera, preset, id_pass):
    return f"{pitch}-{state}-{camera}-{preset}" + ("-id" if id_pass else "")


def render(blender, export, out, pitch, state, camera, preset, id_pass):
    name = job_name(pitch, state, camera, preset, id_pass)
    target = out / "renders" / f"{name}.png"
    if target.exists() and (pitch != "drift" or target.stat().st_mtime >= max(
            p.stat().st_mtime for p in (RENDER, export / "pilot.json", export / f"{pitch}-{state}-{preset}.f32"))):
        return name, 0.0
    args = [blender, "-b", "--factory-startup", "--python", str(RENDER), "--",
            "--records", str(export / f"{pitch}-{state}-{preset}.f32"), "--cameras", str(export / "pilot.json"),
            "--camera", camera, "--out", str(target), "--width", str(WIDTH), "--height", str(HEIGHT),
            "--native-color", "--floor-silhouettes"]
    if preset == "low":
        args.append("--low")
    if id_pass:
        args.append("--id-pass")
    started = time.perf_counter()
    result = subprocess.run(args, capture_output=True, text=True, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    if result.returncode != 0 or not target.exists():
        sys.exit(f"render failed: {name}\n{result.stdout[-2000:]}\n{result.stderr[-2000:]}")
    return name, time.perf_counter() - started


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


@lru_cache(None)
def _compiled_march(njit):
    """Same 4 mm samples for broad fields, without per-step array allocation."""
    @njit
    def trace(eye, flat, alive, near, far, floor_t, heights, origin, pitch, step, entry, cell):
        cz, cx = heights.shape
        for i in range(len(flat)):
            if not alive[i]:
                continue
            t = near[i]
            while True:
                x = math.floor((eye[0] + flat[i, 0] * t - origin[0]) / pitch[0])
                z = math.floor((eye[2] + flat[i, 2] * t - origin[1]) / pitch[0])
                y = eye[1] + flat[i, 1] * t
                if 0 <= x < cx and 0 <= z < cz and 0 <= y < heights[z, x]:
                    entry[i], cell[i] = t, z * cx + x
                    break
                t += step
                if t >= far[i] or t >= floor_t[i]:
                    break
    return trace


def march(eye, directions, heights, origin, pitch, drift=False):
    """First entry into a live column along each ray (distance, cell) and the floor hit distance."""
    cz, cx = heights.shape
    flat = directions.reshape(-1, 3)
    n = len(flat)
    floor_t = np.where(flat[:, 1] < 0, -eye[1] / np.minimum(flat[:, 1], -1e-9), np.inf)
    entry = np.full(n, np.inf)
    cell = np.full(n, -1, np.int64)
    alive = np.ones(n, bool)
    lo = np.array([origin[0], 0.0, origin[1]])
    size = (cx * pitch[0], cz * pitch[0]) if drift else SIZE
    hi = np.array([origin[0] + size[0], heights.max() + 0.01, origin[1] + size[1]])
    with np.errstate(divide="ignore", invalid="ignore"):
        t0 = (lo - eye) / flat
        t1 = (hi - eye) / flat
    near = np.nanmax(np.minimum(t0, t1), axis=1).clip(min=0.0)
    far = np.nanmin(np.maximum(t0, t1), axis=1)
    alive &= near < far
    step = 0.004
    if drift:
        try:
            from numba import njit
        except ImportError:
            pass
        else:
            _compiled_march(njit)(eye, flat, alive, near, far, floor_t, heights, np.asarray(origin),
                                  np.asarray(pitch), step, entry, cell)
            alive.fill(False)
    index = np.nonzero(alive)[0]
    t = near[index]
    while len(index):
        point = eye + flat[index] * t[:, None]
        x = np.floor((point[:, 0] - origin[0]) / pitch[0]).astype(np.int64)
        z = np.floor((point[:, 2] - origin[1]) / pitch[0]).astype(np.int64)
        valid = (x >= 0) & (x < cx) & (z >= 0) & (z < cz) & (point[:, 1] >= 0.0)
        inside = np.zeros(len(index), bool)
        inside[valid] = point[valid, 1] < heights[z[valid], x[valid]]
        entry[index[inside]] = t[inside]
        cell[index[inside]] = (z * cx + x)[inside]
        t = t + step
        keep = ~inside & (t < far[index]) & (t < floor_t[index])
        index, t = index[keep], t[keep]
    # Solid: the ray stays inside live collision for SOLID meters past its entry (sampled every 5 cm).
    solid = np.isfinite(entry)
    for depth in np.arange(0.05, SOLID + 1e-6, 0.05):
        point = eye + flat * (np.where(solid, entry, 0.0) + depth)[:, None]
        x = np.floor((point[:, 0] - origin[0]) / pitch[0]).astype(np.int64)
        z = np.floor((point[:, 2] - origin[1]) / pitch[0]).astype(np.int64)
        ok = solid & (x >= 0) & (x < cx) & (z >= 0) & (z < cz) & (point[:, 1] >= 0.0)
        inside = np.zeros(n, bool)
        inside[ok] = point[ok, 1] < heights[z[ok], x[ok]]
        solid &= inside
    shape = directions.shape[:2]
    return entry.reshape(shape), cell.reshape(shape), floor_t.reshape(shape), solid.reshape(shape)


def erode(mask, k):
    padded = np.pad(mask.astype(np.int32), k)
    s = padded.cumsum(0).cumsum(1)
    s = np.pad(s, ((1, 0), (1, 0)))
    size = 2 * k + 1
    h, w = mask.shape
    window = s[size:size + h, size:size + w] - s[0:h, size:size + w] - s[size:size + h, 0:w] + s[0:h, 0:w]
    return mask & (window == size * size)


def decode(id_png):
    image = np.asarray(Image.open(id_png).convert("RGB")).astype(np.int64)
    return (image[..., 0] << 16) | (image[..., 1] << 8) | image[..., 2]


def pct(part, whole):
    return round(100.0 * int(part.sum()) / max(int(whole.sum()), 1), 3)


def measure(code, records, heights, before_heights, removed, meta, pose):
    eye = np.array(pose["position"], float)
    directions = rays(pose, code.shape[1], code.shape[0])
    entry, cells, floor_t, solid = march(eye, directions, heights, meta["origin"], meta["pitch_m"], meta.get("drift", False))
    ids = records[:, 12].round().astype(np.int64)
    origin = np.zeros((int(meta["pieces"]) + 1, 3))
    origin[ids] = records[:, [3, 7, 11]]
    seen = code > 0
    piece = np.where(seen, code - 1, 0)
    t_piece = ((origin[piece] - eye) * directions).sum(-1)
    covered = np.isfinite(entry)
    interior = erode(covered, ERODE)
    edge = covered & ~interior
    hole = covered & ~seen
    deep = covered & seen & (t_piece - entry > 0.25)
    shown = np.unique(code[seen]) - 1
    result = {
        "collision_px": int(covered.sum()), "interior_px": int(interior.sum()), "edge_px": int(edge.sum()),
        "hole_interior_pct": pct(hole & interior, interior), "hole_edge_pct": pct(hole & edge, edge),
        "hole_all_pct": pct(hole, covered), "solid_px": int(solid.sum()),
        "hole_solid_pct": pct(hole & solid, solid), "hole_solid_px": int((hole & solid).sum()),
        "hole_interior_px": int((hole & interior).sum()), "hole_solid_eroded_pct": pct(hole & solid & interior, solid & interior), "deep_interior_pct": pct(deep & interior, interior),
        "fringe_outside_collision_px_pct": pct(seen & ~covered, covered),
        "visible_pieces": int(len(shown)), "removed_ids_visible": int(np.isin(shown, removed).sum()),
    }
    # The emptied passage floor: the ray reaches the floor in a column that the cut emptied.
    hit = eye + directions * np.where(np.isfinite(floor_t), floor_t, 0.0)[..., None]
    cz, cx = heights.shape
    x = np.floor((hit[..., 0] - meta["origin"][0]) / meta["pitch_m"][0]).astype(np.int64)
    z = np.floor((hit[..., 2] - meta["origin"][1]) / meta["pitch_m"][0]).astype(np.int64)
    inside = np.isfinite(floor_t) & ~covered & (x >= 0) & (x < cx) & (z >= 0) & (z < cz)
    emptied = np.zeros_like(inside)
    emptied[inside] = (heights[z[inside], x[inside]] == 0) & (before_heights[z[inside], x[inside]] > 0)
    if emptied.any():
        result["passage_floor_px"] = int(emptied.sum())
        result["passage_floor_bare_pct"] = pct(emptied & ~seen, emptied)
    return result, hole & interior, hole & edge, deep & interior


def overlay(beauty, hole_in, hole_edge, deep, target):
    image = np.asarray(Image.open(beauty).convert("RGB")).astype(np.float32)
    image[deep] = image[deep] * 0.5 + np.array([255, 214, 0]) * 0.5
    image[hole_edge] = image[hole_edge] * 0.4 + np.array([60, 160, 255]) * 0.6
    image[hole_in] = np.array([255, 0, 64])
    Image.fromarray(image.astype(np.uint8)).save(target)


def contact(rows, columns, label, target):
    font_h = 22
    cell_w, cell_h = WIDTH // 2, HEIGHT // 2
    sheet = Image.new("RGB", (cell_w * len(columns), (cell_h + font_h) * len(rows) + 34), (18, 20, 24))
    draw = ImageDraw.Draw(sheet)
    draw.text((8, 8), label, fill=(240, 240, 240))
    for r, (title, paths) in enumerate(rows):
        for c, path in enumerate(paths):
            y = 34 + r * (cell_h + font_h)
            sheet.paste(Image.open(path).convert("RGB").resize((cell_w, cell_h)), (c * cell_w, y + font_h))
            draw.text((c * cell_w + 6, y + 4), f"{title} · {columns[c]}", fill=(230, 230, 230))
    sheet.save(target)


def drift_summary(out, results):
    rows = [(camera, [out / "renders" / f"drift-{stage}-{camera}-normal.png"
                      for stage in ("before", "partial", "after")])
            for camera in ("wide", "oblique", "incut")]
    contact(rows, ["before", "partial", "after"], "Offline Blender reconstruction from settled Godot records",
            out / "sequence.png")
    views = results["views"]
    failures = {key: [name for name, view in views.items() if view[key] > limit]
                for key, limit in (("hole_solid_pct", 1), ("hole_interior_pct", 1), ("removed_ids_visible", 0))}
    report = {"views": len(views), "status": "fail" if any(failures.values()) else "pass", "failures": failures}
    (out / "gaps.json").write_text(json.dumps(report, indent=2))
    print("Drift visual audit", report)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--export", required=True)
    parser.add_argument("--blender", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--jobs", type=int, default=3)
    parser.add_argument("--pitches", default=",".join(PITCHES))
    args = parser.parse_args()
    if args.pitches == "drift":
        STATES.insert(1, "partial")
        VIEWS.insert(0, ("wide", "normal"))
    PITCHES[:] = [p for p in args.pitches.split(",") if p]
    export, out = Path(args.export).resolve(), Path(args.out).resolve()
    (out / "renders").mkdir(parents=True, exist_ok=True)
    (out / "overlays").mkdir(exist_ok=True)
    meta = json.loads((export / "pilot.json").read_text())
    if meta.get("status") != "pass":
        sys.exit("the export's proof did not pass")
    jobs = [(p, s, c, preset, i) for p in PITCHES for s in STATES for c, preset in VIEWS for i in (False, True)]
    timings = {}
    started = time.perf_counter()
    with ThreadPoolExecutor(args.jobs) as pool:
        for name, seconds in pool.map(lambda j: render(args.blender, export, out, *j), jobs):
            timings[name] = round(seconds, 2)
    results = {"render_wall_s": round(time.perf_counter() - started, 1), "render_s": timings, "views": {}}
    for pitch in PITCHES:
        pm = meta["pitches"][pitch]
        pm["drift"] = pitch == "drift"
        cols = pm["columns"]

        depth = {s: np.fromfile(export / f"{pitch}-{s}.depths", dtype=np.uint8).reshape(cols[1], cols[0]) for s in STATES}
        for state in STATES:
            stem = f"{pitch}-{state}" if pitch == "drift" else pitch
            removed = np.fromfile(export / f"{stem}-removed.i32", dtype="<i4")
            heights = depth[state].astype(float) * pm["pitch_m"][1]
            for camera, preset in VIEWS:
                records = np.fromfile(export / f"{pitch}-{state}-{preset}.f32", dtype="<f4").reshape(-1, 16)
                code = decode(out / "renders" / f"{job_name(pitch, state, camera, preset, True)}.png")
                key = f"{pitch}/{state}/{camera}/{preset}"
                result, hole_in, hole_edge, deep = measure(code, records, heights, depth["before"], removed, pm, meta["cameras"][camera])
                results["views"][key] = result
                overlay(out / "renders" / f"{job_name(pitch, state, camera, preset, False)}.png", hole_in, hole_edge, deep,
                        out / "overlays" / f"{job_name(pitch, state, camera, preset, False)}.png")
                print(key, json.dumps(result))
    (out / "holes.json").write_text(json.dumps(results, indent=2))
    if args.pitches == "drift":
        drift_summary(out, results)
    note = "APPROXIMATE offline Blender reconstruction from exported Godot records, not a Godot frame."
    for state in STATES:
        rows = [(f"{state} {c} {p}", [out / "renders" / f"{job_name(x, state, c, p, False)}.png" for x in PITCHES]) for c, p in VIEWS]
        contact(rows, PITCHES, f"{note} {state}", out / f"contact-{state}.png")
        rows = [(f"{state} {c} {p}", [out / "overlays" / f"{job_name(x, state, c, p, False)}.png" for x in PITCHES]) for c, p in VIEWS]
        contact(rows, PITCHES, f"{note} Red: interior hole. Blue: edge-band hole. Yellow: visible center >0.25 m inside. {state}",
                out / f"contact-holes-{state}.png")


if __name__ == '__main__':
    main()
