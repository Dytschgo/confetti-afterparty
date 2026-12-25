"""Build the room wall assemblies in meters, using Godot coordinates."""

import argparse
from collections import defaultdict
from math import pi
from pathlib import Path
import sys

import bpy
import numpy as np


sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from booth_101 import build_booth, cut_panel, rib_spans
from bellhop import build_harbour
from prop_mesh import material, point


BOTTOM, TOP = -0.025, 5.325
SIDE_POSTS = (-8, -4, 0, 4, 8)


class Wall:
    """Draw across a wall in (along, height, inward) coordinates."""

    def __init__(self, batch, origin, inward):
        self.batch = batch
        self.origin = origin
        self.inward = inward

    def prism(self, name, start, end, profile, finish, vertical=False, exposed_only=False):
        """Extrude a counterclockwise trim profile along or up the wall."""
        if end <= start:
            raise ValueError(f"{name} has a non-positive extrusion length")
        x, z = self.origin
        nx, nz = self.inward
        vertices, uv, faces = self.batch[finish]
        offset = len(vertices)
        for t in (start, end):
            for a, d in profile:
                u, y = (a, t) if vertical else (t, a)
                vertices.append(point((x + nz * u + nx * d, y, z - nx * u + nz * d)))
                uv.append((u, y, d))
        count = len(profile)
        # Swapping the height and along axes reverses the winding.
        ends = [list(reversed(range(count))), list(range(count, 2 * count))]
        sides = [(i, (i + 1) % count, (i + 1) % count + count, i + count) for i in range(count)]
        # The rib backing and rails fully cover its rear face and both end caps.
        for face in sides[1:] if exposed_only else ends + sides:
            faces.append(tuple(offset + i for i in (reversed(face) if vertical else face)))

    def block(self, name, x0, x1, y0, y1, back, front, finish, edge=0.0):
        # Bevel the exposed long edges in the extrusion profile.
        profile = [(y0, back), (y1, back), (y1, front - edge)]
        if edge:
            profile.extend([(y1 - edge, front), (y0 + edge, front)])
        profile.append((y0, front - edge))
        self.prism(name, x0, x1, profile, finish)

    def upright(self, name, x0, x1, y0, y1, back, front, finish, edge, exposed_only=False):
        self.prism(name, y0, y1, [(x0, back), (x1, back), (x1, front - edge),
                                 (x1 - edge, front), (x0 + edge, front), (x0, front - edge)],
                   finish, vertical=True, exposed_only=exposed_only)

    def frame(self, name, x0, x1, y0, y1, back, front, width, finish):
        for bottom in (y0, y1 - width):
            self.block(name, x0, x1, bottom, bottom + width, back, front, finish, width * 0.23)
        for left in (x0, x1 - width):
            self.upright(name, left, left + width, y0 + width, y1 - width,
                         back, front, finish, width * 0.23)


def new_batch():
    return defaultdict(lambda: ([], [], []))


def finish_mesh(name, batch):
    """Join each material's geometry into one surface for the full assembly."""
    vertices, faces, uvs, materials = [], [], [], []
    for material_index, (points, coords, polygons) in enumerate(batch.values()):
        offset = len(vertices)
        vertices.extend(points)
        uvs.extend(coords)
        faces.extend(tuple(offset + index for index in face) for face in polygons)
        materials.extend([material_index] * len(polygons))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    for finish in batch:
        mesh.materials.append(finish)
    uv = mesh.uv_layers.new(name="Wall surface coordinates")
    for polygon, material_index in zip(mesh.polygons, materials, strict=True):
        polygon.material_index = material_index
        coords = [uvs[vertex] for vertex in polygon.vertices]
        along, height, _ = zip(*coords)
        for loop, (u, y, d) in zip(polygon.loop_indices, coords, strict=True):
            # Project the cut ends onto depth to keep their UVs non-degenerate.
            uv.data[loop].uv = (d if min(along) == max(along) else u,
                                d if min(height) == max(height) else y)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)


def finish_texture(finish, rgb, walnut=False):
    """Create and pack a periodic color map from seeded surface variation."""
    size = 256
    rng = np.random.default_rng(744 if walnut else 1095)
    u, v = np.meshgrid(np.arange(size) * (2 * pi / size), np.arange(size) * (2 * pi / size))
    if walnut:
        # Long grain follows the pilasters, with shallow variation along their height.
        warped = u + 0.022 * np.sin(2 * v + 5 * u) + 0.009 * np.sin(7 * v - 4 * u)
        variation = 0.065 * np.sin(warped * 19) + 0.04 * np.sin(warped * 43 + v)
        variation += 0.08 * np.sin(warped * 8 + np.sin(v))
        variation += 0.05 * np.sin(warped * 56 + 0.2 * np.sin(3 * v)) ** 7
    else:
        variation = np.zeros_like(u)
        for scale, amplitude in ((3, 0.038), (10, 0.032), (26, 0.020), (75, 0.011)):
            for _ in range(7):
                ix, iy = rng.integers(1, scale + 1, size=2)
                iy *= rng.choice([-1, 1])
                phase = rng.uniform(0, 2 * pi)
                variation += amplitude * np.sin(ix * u + iy * v + phase) / 2.6
        variation += 0.018 * rng.standard_normal(u.shape)
    color = np.array(list(bytes.fromhex(rgb))) / 255
    pixels = np.ones((size, size, 4), dtype=np.float32)
    pixels[:, :, :3] = np.clip(color * (1 + variation[:, :, None]), 0, 1)
    image = bpy.data.images.new(finish.name, width=size, height=size)
    image.colorspace_settings.name = "sRGB"
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    nodes = finish.node_tree.nodes
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    finish.node_tree.links.new(texture.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])


def hotel_finishes():
    plaster = material("Troweled honey plaster", "c2a483", 0, 0.84)
    walnut = material("Quartered walnut", "694536", 0, 0.55)
    finish_texture(plaster, "c2a483")
    finish_texture(walnut, "694536", walnut=True)
    return {
        "back": plaster,
        "molding": material("Warm plaster molding", "c9a985", 0, 0.73),
        "shadow": material("Plaster and joinery shadow", "6d4c38", 0, 0.75),
        "petrol": material("Petrol painted rails", "224c4d", 0.10, 0.56),
        "panel": material("Petrol inset enamel", "28585a", 0.11, 0.49),
        "bead": material("Petrol panel bead", "3a6664", 0.15, 0.50),
        "plinth": material("Honed dark stone plinth", "322f2e", 0, 0.79),
        "post": walnut,
        "metal": material("Champagne brass trim", "d5a05b", 0.53, 0.42),
        "dark_metal": material("Aged brass backing", "88623c", 0.37, 0.54),
        "lens": material("Ribbed warm opal", "ffdab1", 0, 0.52, 0.45),
    }


def club_finishes():
    return {
        "back": material("Charcoal plaster", "252d32", 0.03, 0.80),
        "felt": material("Rib panel acoustic backing", "1e262d", 0, 0.86),
        "rib": material("Graphite acoustic rib", "354049", 0.17, 0.68),
        "petrol": material("Petrol acoustic rib", "30434a", 0.15, 0.66),
        "oxblood": material("Oxblood acoustic rib", "633d3d", 0.07, 0.69),
        "plinth": material("Brushed graphite base plate", "31393e", 0.30, 0.64),
        "post": material("Graphite steel column", "374148", 0.25, 0.62),
        "shadow": material("Blackened steel frame", "1c252b", 0.18, 0.58),
        "metal": material("Satin steel fixing", "62646a", 0.48, 0.50),
        "dark_metal": material("Smoked bronze trim", "9b7049", 0.47, 0.48),
        "lens": material("Recessed cyan diffuser", "70ddd7", 0, 0.48, 0.90),
    }


def hotel_bay(wall, left, right, finish, window=False):
    wall.block("Wainscot back", left, right, 0.16, 1.08, 0, 0.055, finish["petrol"])
    wall.block("Stone plinth", left, right, 0, 0.182, 0, 0.104, finish["plinth"], 0.014)
    wall.block("Wainscot skirt bead", left, right, 0.188, 0.229, 0.053, 0.086, finish["bead"], 0.008)
    wall.block("Rail shadow", left, right, 1.006, 1.114, 0.050, 0.100, finish["shadow"], 0.009)
    wall.block("Brass dado cap", left, right, 1.042, 1.117, 0.045, 0.117, finish["metal"], 0.012)
    count = max(1, round((right - left) / 1.65))
    width = (right - left) / count
    for index in range(count):
        a = left + index * width + 0.075
        b = left + (index + 1) * width - 0.075
        wall.block("Recessed petrol panel", a, b, 0.270, 0.975, 0.055, 0.064, finish["panel"])
        wall.frame("Recessed panel shadow", a, b, 0.270, 0.975, 0.054, 0.076, 0.064, finish["shadow"])
        wall.frame("Profiled panel bead", a + 0.008, b - 0.008, 0.278, 0.967,
                   0.060, 0.098, 0.043, finish["bead"])
    if window:
        hotel_window(wall, (left + right) / 2, finish)
        return
    # Thin picture molding leaves the central plaster free for the existing labels.
    a, b = left + 0.15, right - 0.15
    wall.frame("Raised plaster picture molding", a, b, 1.258, 4.64,
               0, 0.043, 0.053, finish["molding"])


def hotel_window(wall, center, finish):
    # Window boxes project outwards. No pilaster, socket or wall backing crosses the opening.
    walnut, gold = finish["post"], finish["metal"]
    for width, y0, y1, back, front, section, key in (
        (1.735, 1.118, 4.588, -0.335, 0.109, 0.139, "post"),
        (1.694, 1.159, 4.547, 0.108, 0.126, 0.024, "metal"),
        (1.596, 1.257, 4.449, -0.261, -0.082, 0.054, "petrol"),
        (1.548, 1.304, 4.402, -0.20, -0.068, 0.022, "metal"),
    ):
        wall.frame("Recessed sash", center-width, center+width, y0, y1,
                   back, front, section, finish[key])
    wall.block("Honed stone stool", center-1.77, center+1.77, 1.118, 1.205,
               -0.16, 0.216, finish["plinth"], 0.021)
    wall.block("Sill front inlay", center-1.73, center+1.73, 1.151, 1.169,
               0.215, 0.219, gold, 0.002)
    for offset in (-0.977, 0.977):
        x = center + offset
        wall.upright("Casement", x-0.04, x+0.04, 1.325, 4.381, -0.234, -0.060, walnut, 0.011)
        wall.upright("Brass glazing stop", x-0.014, x+0.014, 1.325, 4.381,
                     -0.061, -0.053, gold, 0.004)
    wall.block("Transom", center-1.526, center+1.526, 3.606, 3.696, -0.255, -0.043, walnut, 0.012)
    wall.block("Transom bead", center-1.526, center+1.526, 3.637, 3.665, -0.047, -0.036, gold, 0.006)
    for offset in (-0.52, 0.0, 0.52):
        wall.upright("Fanlight", center+offset-0.014, center+offset+0.014,
                     3.696, 4.381, -0.215, -0.091, gold, 0.005)
    for offset in (-1.238, 1.238):
        wall.frame("Side light", center+offset-0.158, center+offset+0.158,
                   1.452, 3.48, -0.187, -0.158, 0.018, gold)


def night_city():
    """An enclosed night panorama with parallax between three rows of rooftops."""
    rng = np.random.default_rng(4512)
    sky = material("Predawn sky", "ffffff", 0, 1, 0.82)
    height, width = 512, 2048
    pixels = np.ones((height, width, 4), dtype=np.float32)
    for channel, stops in enumerate(zip((24, 52, 67), (228, 138, 120), (71, 108, 143), (19, 35, 73))):
        pixels[:, :, channel] = np.interp(np.linspace(-9, 20, height),
                                          (-9, 2.3, 5.8, 16), stops)[:, None] / 255
    for _ in range(460):
        pixels[rng.integers(283, height), rng.integers(width), :3] = rng.uniform(0.6, 0.97)
    image = bpy.data.images.new("Twilight", width=width, height=height, alpha=False)
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    nodes = sky.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    for socket in ("Base Color", "Emission Color"):
        sky.node_tree.links.new(tex.outputs["Color"], nodes["Principled BSDF"].inputs[socket])
    # Back, returns, roof and base fill even the most oblique glance from the window sill.
    shell = bpy.data.meshes.new("Dawn horizon")
    coords = [(x, y, z) for x in (-20.0, -9.15) for y, z in ((-9, 39), (-9, -39), (20, -39), (20, 39))]
    faces = [(0, 1, 2, 3), (0, 3, 7, 4), (1, 5, 6, 2), (0, 4, 5, 1), (2, 6, 7, 3)]
    shell.from_pydata([point(v) for v in coords], [], faces)
    shell.materials.append(sky)
    uv = shell.uv_layers.new(name="Panorama")
    for loop in shell.loops:
        x, y, z = coords[loop.vertex_index]
        uv.data[loop.index].uv = ((39-z)/78, (y+9.0)/29)
    bpy.context.collection.objects.link(bpy.data.objects.new("DawnHorizon", shell))
    build_harbour()


def hotel_post(wall, x, finish, sconce=False):
    wall.upright("Walnut pilaster", x - 0.19, x + 0.19, 0.20, 5.125,
                 0, 0.225, finish["post"], 0.025)
    for side in (-1, 1):
        groove = x + side * 0.113
        wall.upright("Pilaster reeding", groove - 0.014, groove + 0.014, 1.16, 4.98,
                     0.224, 0.242, finish["dark_metal"], 0.005)
    for y0, y1, half_width, depth, key in (
        (0.0, 0.20, 0.232, 0.272, "plinth"),
        (0.20, 0.248, 0.215, 0.250, "dark_metal"),
        (1.024, 1.127, 0.212, 0.254, "metal"),
        (4.79, 4.96, 0.213, 0.252, "molding"),
        (4.947, 5.095, 0.233, 0.271, "molding"),
        (5.092, 5.325, 0.251, 0.292, "molding"),
    ):
        wall.block("Stepped pilaster cap", x - half_width, x + half_width, y0, y1,
                   0, depth, finish[key], 0.022)
    if sconce:
        hotel_sconce(wall, x, finish)


def hotel_sconce(wall, x, finish):
    wall.block("Sconce wall plate", x - 0.131, x + 0.131, 2.45, 3.49,
               0.221, 0.270, finish["dark_metal"], 0.016)
    wall.upright("Faceted opal diffuser", x - 0.132, x + 0.132, 2.63, 3.32,
                 0.269, 0.395, finish["lens"], 0.052)
    for y in (2.62, 3.33):
        wall.block("Sconce stepped endcap", x - 0.156, x + 0.156, y - 0.05, y + 0.05,
                   0.268, 0.415, finish["metal"], 0.019)
    for offset in (-0.09, 0, 0.09):
        front = 0.399 if offset == 0 else 0.381
        wall.upright("Brass diffuser mullion", x + offset - 0.011, x + offset + 0.011,
                     2.638, 3.313, 0.34, front, finish["metal"], 0.005)


def club_bay(wall, left, right, finish, accent=False, booth=False):
    if booth:
        cut_panel(wall, left, right, 0.22, 4.71, 0, 0.031, finish["felt"])
        build_booth(wall, finish)
    else:
        wall.block("Acoustic panel carrier", left, right, 0.22, 4.71, 0, 0.031, finish["felt"])
    wall.block("Graphite kick plate", left, right, 0, 0.243, 0, 0.104, finish["plinth"], 0.012)
    wall.block("Bronze kick edge", left, right, 0.16, 0.209, 0.097, 0.114, finish["dark_metal"], 0.008)
    wall.block("Lower graphite pan", left, right, 0.233, 0.972, 0.025, 0.088, finish["post"], 0.010)
    wall.block("Recessed rail channel", left, right, 0.940, 1.116, 0.026, 0.124, finish["shadow"], 0.009)
    wall.block("Cyan rail diffuser", left, right, 1.000, 1.043, 0.118, 0.132, finish["lens"], 0.005)
    wall.block("Rib cap", left, right, 4.639, 4.729, 0.027, 0.096, finish["post"], 0.006)
    count = round((right - left) / 0.097)
    pitch = (right - left) / count
    for index in range(count):
        x = left + (index + 0.5) * pitch
        band = accent and abs(x - (left + right) / 2) < 0.40
        key = "oxblood" if band else ("petrol" if index % 5 in (1, 2) else "rib")
        for low, high in rib_spans(x) if booth else [(1.110, 4.658)]:
            wall.upright("Formed acoustic rib", x - 0.038, x + 0.038, low, high,
                         0.030, 0.077, finish[key], 0.015, exposed_only=True)


def club_post(wall, x, finish):
    wall.upright("Boxed steel column", x - 0.196, x + 0.196, 0.0, TOP,
                 0, 0.294, finish["post"], 0.028)
    for y0, y1 in ((0.025, 0.262), (4.604, 5.188)):
        wall.block("Column splice plate", x - 0.233, x + 0.233, y0, y1,
                   0.059, 0.330, finish["shadow"], 0.016)
        for offset in (-0.151, 0.151):
            for y in (y0 + 0.060, y1 - 0.060):
                notch = 0.017
                wall.upright("Raised splice fixing", x + offset - 0.029, x + offset + 0.029,
                             y - 0.025, y + 0.025, 0.329, 0.347, finish["metal"], notch)
    for y in (1.021, 1.155):
        wall.block("Column rail channel", x - 0.215, x + 0.215, y - 0.042, y + 0.042,
                   0.040, 0.313, finish["shadow"], 0.008)
        wall.block("Cyan column diffuser", x - 0.209, x + 0.209, y - 0.018, y + 0.018,
                   0.306, 0.322, finish["lens"], 0.004)


def wall_run(wall, left, right, posts, finish, dance, gate=False, end_wall=False, windows=False, booth=False):
    if windows:
        for y0, y1 in ((BOTTOM, 1.249), (4.46, TOP)):
            wall.block("Window support", left, right, y0, y1, -0.32, 0, finish["back"])
        start = left
        for center in (-6, -2, 2, 6):
            wall.block("Window pier", start, center-1.61, 1.249, 4.46, -0.32, 0, finish["back"])
            start = center+1.61
        wall.block("Window end pier", start, right, 1.249, 4.46, -0.32, 0, finish["back"])
    elif booth:
        cut_panel(wall, left, right, BOTTOM, TOP, -0.32, 0, finish["back"])
    else:
        wall.block("Perimeter wall shell", left, right, BOTTOM, TOP, -0.32, 0, finish["back"])
    # Keep the original end-wall rail in front of its new mounting fascia.
    for y0, y1, front, key in ((4.70, 4.96, 0.100, "shadow"), (4.86, TOP, 0.143, "post")) if dance else (
        (4.69, 4.83, 0.105, "molding"), (4.82, 4.896, 0.117, "shadow"),
        (4.88, 5.141, 0.142, "molding"), (5.131, TOP, 0.176, "molding"),
    ):
        wall.block("Continuous cornice", left, right, y0, y1, 0, front, finish[key], 0.012)
    # Negative and positive ends of the run meet the adjoining shells; leave the bevels visible.
    bays = [(left + 0.16, right - 0.16)]
    if gate:
        gate_half_width = 1.75 if dance else 1.72
        bays = [(left + 0.16, -gate_half_width), (gate_half_width, right - 0.16)]
        if dance:
            # Continue the same wall behind the freestanding gate without a new floor obstruction.
            club_bay(wall, -gate_half_width, gate_half_width, finish)
        else:
            wall.frame("Plaster overdoor frame", -1.74, 1.74, 3.58, 4.64,
                       0, 0.047, 0.055, finish["molding"])
    for a, b in bays:
        if dance:
            boundaries = [a, *(x for x in posts if a < x < b), b]
            for index, (x0, x1) in enumerate(zip(boundaries, boundaries[1:])):
                club_bay(wall, x0, x1, finish, not end_wall and index in (2, 4),
                         booth=booth and index == 0)
        else:
            boundaries = [a, *(x for x in posts if a + 0.6 < x < b - 0.6), b]
            for x0, x1 in zip(boundaries, boundaries[1:]):
                hotel_bay(wall, x0, x1, finish, windows and x1-x0 > 3)
    for x in posts:
        if dance:
            club_post(wall, x, finish)
        else:
            hotel_post(wall, x, finish, not end_wall or (gate and abs(x) < 3))


def gate_surround(wall, finish, dance):
    # Mate to the gate's existing 3.32 m frame and title plane at local z=0.28.
    steel = finish["shadow" if dance else "dark_metal"]
    metal = finish["dark_metal" if dance else "metal"]
    for side in (-1, 1):
        a, b = sorted((side * 1.617, side * 1.660))
        if not dance:
            wall.block("Hotel jamb return", *sorted((side * 1.63, side * 1.76)), 0.001, 3.045,
                       -0.221, 0.165, steel, 0.010)
        wall.upright("Outer jamb bead", a, b, 0.046, 2.989, 0.219, 0.270, metal, 0.010)
    wall.block("Overdoor canopy", -1.742, 1.742, 3.006, 3.150,
               -1.625 if dance else -0.222, 0.269, steel, 0.018)
    wall.block("Overdoor edge bead", -1.747, 1.747, 3.071, 3.117,
               0.254, 0.278, metal, 0.007)
    plaque_back = -0.49 if dance else 0.113
    wall.block("Recessed title plaque", -1.771, 1.771, 3.150, 3.531,
               plaque_back, 0.234, steel, 0.026)
    wall.frame("Title plaque bead", -1.766, 1.766, 3.156, 3.525,
               0.230, 0.254, 0.023, metal)


def ceiling_trim(walls, finish, dance):
    """Stepped ceiling coffers around each pendant and the four neon mounts."""
    wall = Wall(walls, (0, 0), (0, 1))
    outer_x, outer_z = (10.96, 9.65) if dance else (8.02, 9.05)
    inner_x, inner_z = (1.72, 2.84) if dance else (1.52, 1.35)
    for side in (-1, 1):
        for row in (-1, 1):
            x0, x1 = sorted((side*inner_x, side*outer_x))
            z0, z1 = sorted((row*inner_z, row*outer_z))
            for inset, thickness, rise, key in (
                (0, 0.29, 0.047, "shadow"),
                (0.043, 0.206, 0.148, "post" if dance else "molding"),
                (0.095, 0.099, 0.181, "dark_metal"),
                (0.116, 0.057, 0.190, "metal"),
                (0.396, 0.04, 0.024, "dark_metal"),
            ):
                a, b = x0+inset, x1-inset
                c, d = z0+inset, z1-inset
                for front in (c, d-thickness):
                    wall.block("Coffer rail", a, b, 5.275-rise, 5.276, front, front+thickness, finish[key], 0.008)
                for left in (a, b-thickness):
                    wall.block("Coffer return", left, left+thickness, 5.275-rise, 5.276,
                               c+thickness, d-thickness, finish[key], 0.008)


def build_room(dance):
    width, depth = (25.0, 22.0) if dance else (18.0, 20.0)
    x, z = width / 2, depth / 2
    finish = club_finishes() if dance else hotel_finishes()
    walls = new_batch()
    gate = new_batch()
    ceiling_trim(walls, finish, dance)
    if dance:
        end_posts = ((-8.8, -5.7, 5.7, 8.8), (-8.5, -4.35, 4.35, 8.5))
    else:
        end_posts = ((-8.28, -2.10, 2.10, 5.72, 8.28), (-8.28, -4.3, 0, 4.3, 8.28))
    if not dance:
        night_city()
    for side, posts in zip((-1, 1), end_posts, strict=True):
        wall_run(Wall(walls, (0, side * (z - 0.16)), (0, -side)), -x, x,
                 posts, finish, dance, gate=(side > 0) == dance, end_wall=True, booth=dance and side < 0)
        wall_run(Wall(walls, (side * (x - 0.16), 0), (-side, 0)),
                 -z + 0.16, z - 0.16, SIDE_POSTS, finish, dance, windows=not dance and side < 0)
    gate_surround(Wall(gate, (0, 9.22 if dance else -9.62), (0, -1 if dance else 1)), finish, dance)
    finish_mesh("DanceWallModules" if dance else "LobbyWallModules", walls)
    finish_mesh("DanceGateSurround" if dance else "LobbyGateSurround", gate)


def main():
    names = ("lobby-walls", "dance-walls")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rooms", nargs="*", choices=names)
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[2] / "assets/architecture")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for name in args.rooms or names:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        build_room(dance=name == "dance-walls")
        bpy.ops.export_scene.gltf(filepath=str(args.output_dir / f"{name}.glb"), export_format="GLB",
                                  export_animations=False, export_cameras=False, export_lights=False)


if __name__ == "__main__":
    main()
