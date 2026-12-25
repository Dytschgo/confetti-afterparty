"""Dawn harbour for the Lobby, built in Godot metre coordinates."""

from functools import cache
import math
import random

import bpy
import numpy as np

from prop_mesh import point


@cache
def linear(hexcode):
    """Blender and glTF expect linear RGB in the point colour attribute."""
    def channel(c):
        u = c / 255
        return u / 12.92 if u <= 0.04045 else ((u + 0.055) / 1.055) ** 2.4

    return tuple(channel(c) for c in bytes.fromhex(hexcode))


def build_harbour():
    """Draw the clock, hotel and railway as a single opaque, unlit surface."""
    rng = random.Random(101)
    vertices, colors, triangles = [], [], []

    def face(corners, dye):
        base = len(vertices)
        vertices.extend(corners)
        if isinstance(dye, str):
            colors.extend([linear(dye)] * len(corners))
        else:
            colors.extend(map(linear, dye))
        for i in range(2, len(corners)):
            triangles.append([base, base + i - 1, base + i])

    # Coordinates are across the west windows (z), above the lobby floor (y)
    # and into the distance (decreasing x). Omit every hidden rear face.
    def pane(x, z, y, w, h, dye):
        r = w / 2
        face([(x, y, z + r), (x, y, z - r), (x, y + h, z - r), (x, y + h, z + r)], dye)

    def roof(x, z, y, w, d, dye):
        r = w / 2
        face([(x, y, z + r), (x, y, z - r), (x - d, y, z - r), (x - d, y, z + r)], dye)

    def tower(x, z, base, y, w, d, wall, end, lid):
        pane(x, z, base, w, y - base, wall)
        roof(x, z, y, w, d, lid)
        for sign in (1, -1):
            edge = z + sign * w / 2
            side = [(x, base, edge), (x, y, edge), (x - d, y, edge), (x - d, base, edge)]
            face(side[::sign], end)

    def coin(x, z, y, radius, dye, sides=20):
        angles = (i * math.tau / sides for i in range(sides))
        face([(x, y + radius * math.sin(a), z - radius * math.cos(a)) for a in angles], dye)

    def stroke(x, z, y, dz, dy, w, dye):
        d = math.hypot(dz, dy)
        face([(x, y + dy * i + dz * w * j / d, z + dz * i - dy * w * j / d)
              for i, j in ((0, 0), (0, 1), (1, 1), (1, 0))], dye)

    def gradient(lower, upper):
        return [lower, lower, upper, upper]

    # Broken strokes catch the bridge lamps in the lower panes.
    roof(-9.52, 0, -2.16, 76, 10.35, gradient("173d52", "aa7182"))
    for _ in range(78):
        roof(rng.uniform(-15.6, -10.5), rng.uniform(-15, 15), -2.13,
             rng.uniform(0.16, 1.3), 0.06, rng.choice(("487889", "60899d", "bd897d")))

    # Receding silhouettes merge into lavender haze. Leave two sightlines open.
    rows = (
        (-18.63, "756881", "605977", "b2858a", 1.65, (2.4, 5.15), 3, 0.21, ("ba9099", "d9a79e")),
        (-15.90, "354766", "253554", "927288", 2.08, (1.1, 3.26), 4, 0.31, ("f6b577", "e29b76", "87b6ca")),
        (-12.82, "18364a", "142a3e", "467081", 2.78, (0.05, 1.59), 4, 0.22, ("e4ac70", "80ccc9")),
    )
    for row, (x, wall, side, cap, width, heights, cols, chance, lamps) in enumerate(rows):
        count = int(35 / width)
        for i in range(-count, count + 1):
            z = i * width + (0.36 if row != 2 else -0.12)
            clearance = min(abs(z + 9.65), abs(z - 2.10))
            if row == 1 and clearance < 2.15:
                continue
            if row == 2 and (abs(z) < 2 or abs(z - 6) < 1.2):
                continue
            w = width - rng.uniform(0.10, 0.41)
            top = rng.uniform(*heights)
            if row == 0 and clearance < 2:
                top = 2.2
            front = x + rng.uniform(-0.1, 0.45)
            tower(front, z, -2.3, top, w, 0.94, gradient(side, wall), side, cap)
            roofline = top
            if rng.random() < 0.67:
                roofline += 0.22
                tower(front - 0.10, z, top, roofline, w * 0.53, 0.54, wall, side, cap)
            if row == 0 and i % 3 == 0:
                pane(front - 0.26, z, roofline, 0.066, top + 0.60 - roofline, side)
            for floor in range(int((top + 1.5) / 0.47)):
                for col in range(cols):
                    if rng.random() < chance:
                        pane(front + 0.015, z + w * ((col + 0.5) / cols - 0.5),
                             top - 0.33 - floor * 0.47, 0.56 * w / cols, 0.135, rng.choice(lamps))

    # Beacon hotel. A stepped gold crown and lit elevator shaft catch the dawn.
    x, z = -16.48, -9.65
    gold, amber, navy, brass, teal = "ffdf9f", "ed9561", "1d2c4c", "b57962", "6cd5c9"
    tiers = ((-2.3, 2.65, 2.86), (2.65, 3.36, 2.16), (3.36, 4.03, 1.52),
             (4.03, 4.56, 0.96), (4.56, 5.04, 0.48))
    for i, (base, y, w) in enumerate(tiers):
        front = x - 0.13 * i
        tower(front, z, base, y, w, w * 0.46, gradient(navy, "495175"), "253451", brass)
        pane(front + 0.018, z, y - 0.13, w, 0.083, gold if i > 1 else amber)
        for sign in (-1, 1):
            pane(front + 0.014, z + sign * (w * 0.5 - 0.07), base + 0.03, 0.073, y - base - 0.20, brass)
            for h in np.arange(max(-1.78, base + 0.13), y - 0.25, 0.44):
                pane(front + 0.018, z + sign * w * 0.24, h, 0.17 if i < 3 else 0.085, 0.16,
                     teal if i < 2 else gold)
    for j in (-1, 0, 1):
        pane(x + 0.04, z + j * 0.22, -1.86, 0.105, 4.24, amber if j else gold)
    pane(x - 0.57, z, 5.04, 0.078, 0.78, brass)
    coin(x - 0.55, z, 5.78, 0.124, gold, 8)

    # The winged station clock is permanently quarter past two.
    x, z = -14.45, 2.10
    tower(x, z, -2.30, 3.58, 2.12, 0.94, gradient("142c45", "2b5668"), "20304a", brass)
    for i in range(5):
        pane(x + 0.035, z - 0.81 + i * 0.405, -1.95, 0.115, 3.93, "497780")
    for i in range(3):
        pane(x + 0.06, z, 2.40 + i * 0.22, 2.06 + i * 0.37, 0.105, amber)
    coin(x + 0.08, z, 2.84, 0.885, navy, 8)
    coin(x + 0.10, z, 2.84, 0.796, brass, 8)
    coin(x + 0.12, z, 2.84, 0.695, gold)
    for i in range(12):
        angle = i * math.pi / 6
        pane(x + 0.14, z + 0.571 * math.sin(angle), 2.80 + 0.571 * math.cos(angle), 0.064, 0.080, navy)
    stroke(x + 0.16, z, 2.88, -0.48, 0, 0.078, navy)
    stroke(x + 0.18, z - 0.026, 2.895, -0.31, 0.16, 0.088, navy)
    coin(x + 0.20, z, 2.84, 0.083, navy, 10)

    # Near viaduct gives parallax between the four casements.
    x = -10.98
    tower(x, 0, 0.85, 1.08, 75, 0.57, "132d41", navy, "477987")
    pane(x + 0.02, 0, 0.939, 75, 0.069, "e28a66")
    for j in range(-11, 12):
        z = j * 3.2 + 1.5
        tower(x - 0.12, z, -2.31, 0.85, 0.35, 0.35, "142e40", navy, "325162")
        if abs(z) > 18:
            continue
        for sign in (-1, 1):
            stroke(x + 0.025, z, 0.034, sign * 0.76, 0.76, 0.08, "193046")
        tower(x - 0.21, z, 1.08, 1.74, 0.093, 0.10, "142e40", navy, "486575")
        pane(x - 0.23, z, 1.76, 0.25, 0.25, gradient("ed9051", "fff1b3"))
        pane(x - 0.21, z, 1.73, 0.34, 0.046, navy)
        pane(x - 0.21, z, 2.01, 0.34, 0.053, navy)
        for k in range(1, 4):
            pane(x - 0.22, z + 0.8 * k, 1.08, 0.055, 0.24, "30586a")
        pane(x - 0.20, z + 1.6, 1.32, 3.20, 0.052, "44737b")

    mesh = bpy.data.meshes.new("CityLights")
    mesh.from_pydata([point(v) for v in vertices], [], triangles)
    mesh.update()
    if mesh.validate() or len(mesh.polygons) != 3300:
        raise ValueError("Check harbour topology or update the triangle budget")

    attr = mesh.color_attributes.new(name="HarbourDawn", type="FLOAT_COLOR", domain="POINT")
    rgba = np.column_stack([colors, np.ones(len(colors))]).astype("f")
    attr.data.foreach_set("color", rgba.ravel())

    material = bpy.data.materials.new("HarbourDawn")
    if not material.use_nodes:
        material.use_nodes = True
    material.use_backface_culling = True
    nodes = material.node_tree.nodes
    nodes.clear()
    tint = nodes.new("ShaderNodeVertexColor")
    tint.layer_name = attr.name
    tint.location = (-250, 0)
    output = nodes.new("ShaderNodeOutputMaterial")
    # glTF recognises a direct colour connection as KHR_materials_unlit.
    material.node_tree.links.new(tint.outputs["Color"], output.inputs["Surface"])
    mesh.materials.append(material)
    bpy.context.collection.objects.link(bpy.data.objects.new("CityLights", mesh))
