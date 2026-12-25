"""Build the room floors and their embedded surface textures with Blender."""

import argparse
from math import tau
from pathlib import Path
import sys

import bpy
import numpy as np


sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import material, point


FLOOR_Y = -0.005
SLAB_BOTTOM = -0.335
TEXTURE_SIZE = 1024


def value_noise(rng, frequency, width=TEXTURE_SIZE, height=TEXTURE_SIZE, rows=None):
    """Smooth, periodic noise on an independently spaced two-axis lattice."""
    rows = frequency if rows is None else rows
    lattice = rng.uniform(-1.0, 1.0, (rows, frequency)).astype(np.float32)
    x = (np.arange(width, dtype=np.float32) + 0.5) * frequency / width
    y = (np.arange(height, dtype=np.float32) + 0.5) * rows / height
    col, row = x.astype(int), y.astype(int)
    tx, ty = x - col, y - row
    tx = (tx * tx * (3.0 - 2.0 * tx)).astype(np.float32)
    ty = (ty * ty * (3.0 - 2.0 * ty)).astype(np.float32)[:, None]
    across = lattice[:, col] * (1.0 - tx) + lattice[:, (col + 1) % frequency] * tx
    return across[row, :] * (1.0 - ty) + across[(row + 1) % rows, :] * ty


def terrazzo_chips(color, rng):
    """Scatter embedded stone fragments with softened polygon edges."""
    palette = np.array([
        [-27, -25, -20],  # muted slate
        [-19, -20, -21],  # sand-brown stone
        [16, 14, 10],     # pale quartz
        [-10, -14, -17],  # buff calcite
        [9, 9, 8],        # light limestone
    ], dtype=np.float32)
    for count, sizes in ((2000, (1.25, 6.0)), (4700, (0.6, 1.65))):
        for _ in range(count):
            center_x, center_y = rng.uniform(0, TEXTURE_SIZE, 2)
            radius = rng.uniform(*sizes)
            extent = int(radius * 1.5 + 2)
            x = np.arange(int(center_x) - extent, int(center_x) + extent + 1)
            y = np.arange(int(center_y) - extent, int(center_y) + extent + 1)
            px, py = np.meshgrid(x + 0.5 - center_x, y + 0.5 - center_y)
            # Intersect uneven planes for tumbled chips with asymmetric facets.
            angles = np.arange(6) * tau / 6.0 + rng.uniform(0, tau)
            angles += rng.uniform(-0.23, 0.23, 6)
            distances = rng.uniform(0.48, 1.0, 6) * radius
            edges = (px[..., None] * np.cos(angles) + py[..., None] * np.sin(angles)
                     - distances)
            coverage = np.clip(0.5 - edges.max(axis=2), 0.0, 1.0)
            rows, cols = np.ix_(y % TEXTURE_SIZE, x % TEXTURE_SIZE)
            offset = palette[rng.integers(len(palette))] * rng.uniform(0.6, 1.1)
            color[rows, cols] += coverage[..., None] * offset


def stone_tiles(dance, tile_width):
    rng = np.random.default_rng(761039 if dance else 925997)
    colors = ([(51, 60, 65), (50, 71, 78), (52, 74, 80), (53, 61, 66)] if dance
              else [(180, 161, 140), (182, 162, 140), (185, 165, 144), (181, 160, 138)])
    half = TEXTURE_SIZE // 2
    palette = np.array(colors, dtype=np.float32).reshape(2, 2, 3)
    tile = np.arange(TEXTURE_SIZE) // half
    color = palette[tile[:, None], tile[None, :]].copy()
    grain = (value_noise(rng, 7) * 1.8 + value_noise(rng, 27) * 1.6
             + value_noise(rng, 113) * 1.7 + value_noise(rng, 363) * 1.5)
    if dance:
        # A soft fractured grain stays below the contrast of the paper silhouettes.
        grain += (0.5 - abs(value_noise(rng, 48))) * 2.8
    else:
        terrazzo_chips(color, rng)
    color += grain[..., None]

    # Bake the narrow filled joint and its honed edge so mipmaps soften it at a distance.
    pixel = (np.arange(TEXTURE_SIZE) % half + 0.5) / half
    edge = np.minimum(pixel, 1.0 - pixel) * tile_width
    edge = np.minimum(edge[:, None], edge[None, :])
    grout = np.clip((edge - 0.0020) / 0.0028, 0.0, 1.0)
    lip = np.clip((edge - 0.0048) / 0.0025, 0.0, 1.0)
    joint_color = np.array((43, 49, 51) if dance else (153, 136, 117))
    return joint_color + (color + (1.0 - lip[..., None]) * 3.0 - joint_color) * grout[..., None]


def brass_grain(dance):
    rng = np.random.default_rng(137)
    color = np.array((164, 132, 90) if dance else (196, 152, 88))
    marks = (value_noise(rng, 4, 128, 32, rows=26) * 4.0
             + value_noise(rng, 13, 128, 32, rows=14) * 1.3)
    return color + marks[..., None]


def texture_material(name, pixels, metallic, roughness):
    height, width, _ = pixels.shape
    image = bpy.data.images.new(name, width=width, height=height, alpha=False)
    image.colorspace_settings.name = "sRGB"
    rgba = np.ones((height, width, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(pixels / 255.0, 0.0, 1.0)
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    finish = material(name, "ffffff", metallic, roughness)
    nodes = finish.node_tree.nodes
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    finish.node_tree.links.new(texture.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    return finish


def room_floor(dance):
    width, depth = (25.0, 22.0) if dance else (18.0, 20.0)
    border_x, border_z, brass_width = (11.34, 9.70, 0.032) if dance else (8.46, 9.46, 0.050)
    tile_width = 1.35 if dance else 1.40
    tile_finish = texture_material("Satin graphite and petrol" if dance else "Honed warm terrazzo",
                                   stone_tiles(dance, tile_width), 0.06, 0.32 if dance else 0.40)
    brass_finish = texture_material("Aged club brass" if dance else "Brushed lobby brass",
                                    brass_grain(dance), 0.52 if dance else 0.60, 0.42)
    margin_finish = material("Graphite skirting stone" if dance else "Dark perimeter limestone",
                             "303739" if dance else "6c5d50", 0.0, 0.62)

    def corners(x, y, z):
        # Counter-clockwise from above in Godot coordinates (normal +Y).
        return [(-x, y, z), (x, y, z), (x, y, -z), (-x, y, -z)]

    # Cut concentric borders into the slab, keeping paper and floor contacts above every strip.
    # Each band names the material on the route to the next smaller rectangle.
    inner_x, inner_z = (8.17, 8.38) if dance else (4.68, 7.26)
    bands = [
        (width / 2, depth / 2, 2),
        (border_x + brass_width / 2, border_z + brass_width / 2, 1),
        (border_x - brass_width / 2, border_z - brass_width / 2, 0),
        (inner_x, inner_z, 1),
        (inner_x - 0.021, inner_z - 0.021, 2),
        (inner_x - 0.142, inner_z - 0.142, 1),
        (inner_x - 0.184, inner_z - 0.184, 0),
    ]
    geometry = bpy.data.meshes.new("Floor slab")
    faces, materials, vertices = [], [], []
    for ring, (x, z, index) in enumerate(bands):
        start = len(vertices)
        vertices.extend(corners(x, FLOOR_Y, z))
        if ring == len(bands) - 1:
            faces.append(tuple(range(start, start+4)))
            materials.append(index)
        else:
            for i in range(4):
                j = (i+1) % 4
                faces.append((start+i, start+j, start+4+j, start+4+i))
                materials.append(index)
    base = len(vertices)
    vertices.extend(corners(width / 2, SLAB_BOTTOM, depth / 2))
    for i in range(4):
        j = (i+1) % 4
        faces.append((i, base+i, base+j, j))
        materials.append(2)
    faces.append(tuple(reversed(range(base, base+4))))
    materials.append(2)
    geometry.from_pydata([point(v) for v in vertices], [], faces)
    geometry.update()
    for finish in (tile_finish, brass_finish, margin_finish):
        geometry.materials.append(finish)

    uv = geometry.uv_layers.new(name="Surface")
    for face, index in zip(geometry.polygons, materials, strict=True):
        face.material_index = index
        for loop in face.loop_indices:
            x, _, z = vertices[geometry.loops[loop].vertex_index]
            if index == 1:
                along, across = (x, z) if face.index % 2 == 0 else (z, x)
                uv.data[loop].uv = (along/0.8, across/brass_width)
            else:
                uv.data[loop].uv = (x / (2 * tile_width) + 0.25, -z / (2 * tile_width) + 0.25)

    obj = bpy.data.objects.new("FloorSlab", geometry)
    bpy.context.collection.objects.link(obj)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[2] / "assets/floors")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for dance, name in ((False, "lobby-floor"), (True, "dance-floor")):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        room_floor(dance)
        bpy.ops.export_scene.gltf(filepath=str(args.output_dir / f"{name}.glb"), export_format="GLB",
                                  export_animations=False, export_cameras=False, export_lights=False)


if __name__ == "__main__":
    main()
