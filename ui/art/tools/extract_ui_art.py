"""Rebuild the retained sprites from the approved modern metallic sheets.

Usage: python -I ui/art/tools/extract_ui_art.py <approved-artwork-dir> [<out-dir>]
Requires Pillow, NumPy and SciPy. See ui/art/PROVENANCE.md.
"""
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

MANIFEST = Path(__file__).with_name("manifest.json")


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
    src = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else MANIFEST.resolve().parents[1]
    recipe = json.loads(MANIFEST.read_text(encoding="utf-8"))
    for sheet, digest in recipe["sources"].items():
        if hashlib.sha256((src / sheet).read_bytes()).hexdigest() != digest:
            raise ValueError(f"Source differs from the approved sheet: {sheet}")

    out.mkdir(parents=True, exist_ok=True)
    for name, sprite in recipe["textures"].items():
        sheet = sprite["source"]
        im = np.array(Image.open(src / sheet).convert("RGBA"))
        if sprite["search_box"]:
            x, y, w, h = sprite["search_box"]
            im = im[y: y + h, x: x + w]
        # Use the approved pixel dimensions. The rounded scale is for reference.
        size = tuple(sprite["size"])
        img = premultiplied_resize(Image.fromarray(isolate(im)), size)
        img.save(out / f"{name}.png", optimize=True)
        print(f"{name:20s} {sheet:28s} -> {size}")


if __name__ == "__main__":
    main()
