"""Sews the six faces of `hotel_looks.gd --bake` into the picture the Lobby's mirrors look into.

    python scripts/lobby_mirror.py <dir with front.png ...>
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

W, H = 2048, 1024
src = Path(sys.argv[1])
faces = {n: np.asarray(Image.open(src / f"{n}.png").convert("RGB"), np.float32) for n in ("front", "left", "back", "right", "up", "down")}
lon = ((np.arange(W) + .5) / W - .5) * 2 * np.pi
lat = (np.arange(H) + .5) / H * np.pi
lon, lat = np.meshgrid(lon, lat)
d = np.stack([np.sin(lat) * np.sin(lon), np.cos(lat), -np.sin(lat) * np.cos(lon)], -1)
# Camera axes of each face: right, up, forward.
axes = {"front": ((1, 0, 0), (0, 1, 0), (0, 0, -1)), "left": ((0, 0, -1), (0, 1, 0), (-1, 0, 0)),
        "back": ((-1, 0, 0), (0, 1, 0), (0, 0, 1)), "right": ((0, 0, 1), (0, 1, 0), (1, 0, 0)),
        "up": ((1, 0, 0), (0, 0, 1), (0, 1, 0)), "down": ((1, 0, 0), (0, 0, -1), (0, -1, 0))}
out = np.zeros((H, W, 3), np.float32)
best = np.full((H, W), -1.0)
for name, (r, u, f) in axes.items():
    z = d @ np.array(f, float)
    pick = z > best
    best[pick] = z[pick]
    size = faces[name].shape[0]
    x = np.clip(((d[pick] @ np.array(r, float)) / z[pick] * .5 + .5) * size, 0, size - 1).astype(int)
    y = np.clip((.5 - (d[pick] @ np.array(u, float)) / z[pick] * .5) * size, 0, size - 1).astype(int)
    out[pick] = faces[name][y, x]
to = Path(__file__).resolve().parent.parent / "assets/art/lobby-mirror.webp"
Image.fromarray(out.astype(np.uint8)).filter(ImageFilter.GaussianBlur(.6)).save(to, quality=88, method=6)
print(to, to.stat().st_size)
