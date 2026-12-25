"""Floor- and table-anchored venue dressing in Godot coordinates and meters."""

from math import cos, pi, sin, tau

from mathutils import Vector

from prop_mesh import box, cylinder, lathe, material, merge, mesh, tube_ring
from service_props import tube


UP = Vector((0, 1, 0))
ORIGIN = (0, 0, 0)


def _leaflet(start, across, reach, width, rise, finish, fold):
    lateral = UP.cross(across).normalized()
    vertices = [start]
    for t, fullness in ((0.23, 0.72), (0.49, 1.0), (0.76, 0.61)):
        center = start + t * reach * across + UP * (t * rise + 0.028 * sin(pi * t))
        edge = lateral * (width * fullness)
        vertices.extend((center - edge, center + UP * (0.011 * fullness),
                         center + edge, center - UP * (0.003 * fullness)))
    vertices.append(start + reach * across + rise * UP)
    faces = [(0, j + 1, (j + 1) % 4 + 1) for j in range(4)]
    for row in (1, 5):
        for j in range(4):
            a, b = row + j, row + (j + 1) % 4
            faces.append((a, a + 4, b + 4, b))
    faces.extend((9 + j, 13, 9 + (j + 1) % 4) for j in range(4))
    blade = mesh("Folded palm leaflet", vertices, faces, finish)
    blade.data.materials.append(fold)
    for face in blade.data.polygons:
        face.material_index = int(face.index % 4 == 0)
    return blade


def potted_palm():
    brass = material("Fluted satin brass", "bf9050", 0.56, 0.40)
    lip = material("Burnished brass trim", "d4a668", 0.62, 0.33)
    earth = material("Dark potting soil", "45392c", 0.0, 0.95)
    stalk = material("Olive palm stems", "6b7140", 0.0, 0.71)
    dark = material("Palm leaflet folds", "345244", 0.0, 0.72)
    leaves = [material("Palm green", "496b52", 0.0, 0.59),
              material("Young palm green", "647e55", 0.0, 0.60)]

    parts = [cylinder("Planter foot", (0, 0.029, 0), UP, 0.229, 0.058, lip, 48)]
    segments = 160
    pot = lathe("Fluted planter body", ORIGIN, UP,
                [(0.207, 0.035), (0.225, 0.035), (0.240, 0.070), (0.261, 0.127),
                 (0.307, 0.438), (0.311, 0.510), (0.291, 0.510), (0.201, 0.083)], brass, segments)
    for row, depth in enumerate((0, 0, 0.005, 0.012, 0.014, 0.002)):
        for i in range(segments):
            vertex = pot.data.vertices[row * segments + i]
            radius = vertex.co.xy.length
            flute = depth * (0.5 + 0.5 * cos(i * tau / 5))
            vertex.co.x *= 1 + flute / radius
            vertex.co.y *= 1 + flute / radius
    pot.data.update()
    parts.extend((pot,
                  tube_ring("Rolled planter lip", (0, 0.506, 0), UP, 0.302, 0.017, lip, 64, 8),
                  cylinder("Recessed soil", (0, 0.466, 0), UP, 0.289, 0.024, earth, 48)))

    # Each frond grows from the soil, then arches and carries paired leaflets along its spine.
    for index, (angle, reach, height, drop) in enumerate((
        (0.12, 0.69, 1.17, 0.22), (1.02, 0.58, 1.30, 0.20), (1.95, 0.65, 1.16, 0.24),
        (2.90, 0.70, 1.22, 0.25), (3.83, 0.61, 1.27, 0.21), (4.75, 0.70, 1.15, 0.23),
        (5.62, 0.51, 1.34, 0.16), (3.38, 0.33, 1.45, 0.07),
    )):
        outward = Vector((cos(angle), 0, sin(angle)))
        lateral = UP.cross(outward)
        crown = outward * 0.105 + UP * (height - 0.19)
        centers = [outward * 0.057 + UP * 0.472,
                   outward * 0.060 + UP * 0.670,
                   outward * 0.077 + UP * (height - 0.35)]
        for step in range(13):
            t = step / 12
            center = crown + outward * (reach - 0.105) * t
            center += UP * (0.57 * t - (0.38 + drop) * t * t)
            centers.append(center)
        parts.append(tube("Tapering frond stem", centers,
                          [0.018, 0.016, 0.013] + [0.010 - 0.008 * step / 12 for step in range(13)],
                          lateral, stalk, sides=7))
        finish = leaves[index % len(leaves)]
        for step, length in ((0, 0.139), (2, 0.181), (4, 0.188), (6, 0.158), (8, 0.110), (10, 0.069)):
            for side in (-1, 1):
                across = (outward * (0.60 + step * 0.019) + lateral * side * 0.85).normalized()
                parts.append(_leaflet(centers[3 + step], across, length, length * 0.18,
                                      -length * (0.22 + 0.02 * side), finish, dark))
        parts.append(_leaflet(centers[-2], outward, 0.061, 0.011, -0.022, finish, dark))
    return merge("PottedPalm", parts)


def paper_cup():
    paper = material("Warm ivory cup stock", "f1dfbe", 0.0, 0.57)
    inside = material("Shaded paper lining", "ac8764", 0.0, 0.79)
    bottom = material("Recess shadow", "785541", 0.0, 0.85)
    sleeve = material("Coral cup sleeve", "ad594b", 0.0, 0.84)
    ink = material("Gold sleeve printing", "d6a574", 0.05, 0.68)
    parts = [lathe("Tapered cup wall", ORIGIN, UP,
                   [(0.050, 0.000), (0.054, 0.000), (0.056, 0.010), (0.079, 0.146),
                    (0.076, 0.146), (0.053, 0.010), (0.050, 0.008)], paper, 40),
               cylinder("Recessed cup bottom", (0, 0.009, 0), UP, 0.0535, 0.005, bottom, 40, rounded=False),
             tube_ring("Rolled paper rim", (0, 0.146, 0), UP, 0.078, 0.004, paper, 40, 8),
             lathe("Printed paper sleeve", ORIGIN, UP,
                   [(0.062, 0.044), (0.065, 0.044), (0.075, 0.102), (0.071, 0.102)], sleeve, 40)]
    parts[0].data.materials.append(inside)
    for face in parts[0].data.polygons:
        if face.index // 40 in (4, 5):
            face.material_index = 1
    for y in (0.051, 0.095):
        radius = 0.065 + (y - 0.044) * (0.010 / 0.058)
        parts.append(lathe("Sleeve pinstripe", ORIGIN, UP,
                           [(radius - 0.001, y), (radius + 0.0005, y),
                            (radius + 0.001, y + 0.003), (radius - 0.001, y + 0.003)], ink, 40))
    return merge("PaperCup", parts)


def party_debris():
    coral = material("Coral party-hat stock", "bf6451", 0.0, 0.68)
    foil = material("Gold paper trim", "dbae67", 0.36, 0.49)
    teal = material("Teal streamer ribbon", "4d9b92", 0.16, 0.48)
    ivory = material("Worn ivory cup stock", "d9c5a3", 0.0, 0.79)
    axis = Vector((0.37, 0.90, 0.23)).normalized()
    brim = Vector((-0.244, 0.055, -0.069))
    # Seat the tilted hat on the lowest actual wire vertex (Blender Z is up).
    rim = tube_ring("Foil hat brim", brim, axis, 0.106, 0.006, foil, 36, 7)
    lift = -min(v.co.z for v in rim.data.vertices)
    rim.location.z += lift
    brim.y += lift

    # Five bands on the cone itself. The coral bookends meet the rolled brim
    # and raised stripe. Shared vertices leave no decal gap or coplanar faces.
    bands = (coral, foil, teal, foil, coral)
    outer = [(0.109 - 0.33 * h, h) for h in (0, 0.016, 0.022, 0.046, 0.052, 0.300)]
    hat = lathe("Discarded hollow cone hat", brim, axis,
                [(0.102, 0), *outer, (0.006, 0.300)], coral, 36)
    hat.data.materials.append(foil)
    hat.data.materials.append(teal)
    for face in hat.data.polygons:
        row = face.index // 36 - 1
        if 0 <= row < len(bands):
            face.material_index = hat.data.materials.find(bands[row].name)
    parts = [hat, rim,
             lathe("Foil hat stripe", brim, axis,
                   [(0.085, 0.063), (0.089, 0.063), (0.086, 0.072), (0.082, 0.072)], foil, 36)]
    for i in range(7):
        angle = i * tau / 7
        radial = axis.orthogonal().normalized()
        radial = radial * cos(angle) + axis.cross(radial) * sin(angle)
        height = 0.119 + 0.036 * (i % 2)
        center = brim + axis * height + radial * (0.110 - height * 0.33)
        parts.append(box("Foil diamond on hat", center, (0.017, 0.002, 0.017), foil, 0.001,
                         radial + axis * 0.33))

    # A flattened helix sits beside the hat, with a tail still lifted off the floor.
    vertices = []
    for step in range(37):
        t = step / 36
        angle = t * tau * 1.46
        center = Vector((-0.084 + t * 0.351, 0.053 + 0.042 * cos(angle), 0.105 + 0.065 * sin(angle)))
        rim = Vector((0.010, 0.009 * cos(angle + 0.35), 0.010 * sin(angle + 0.35)))
        vertices.extend((center - rim, center + rim))
    faces = [(i, i + 2, i + 3, i + 1) for i in range(0, len(vertices) - 2, 2)]
    ribbon = mesh("Curled paper streamer", vertices, faces, teal, smooth=True)
    ribbon.location.z = -min(v.co.z for v in ribbon.data.vertices)
    ribbon.data.materials[0].use_backface_culling = False
    parts.append(ribbon)

    crushed = lathe("Crushed discarded cup", ORIGIN, UP,
                    [(0.001, 0), (0.049, 0), (0.056, 0.057), (0.073, 0.133),
                     (0.071, 0.137), (0.067, 0.133), (0.053, 0.057), (0.045, 0.006),
                     (0.001, 0.006)], ivory, 32)
    for vertex in crushed.data.vertices:
        co = vertex.co
        height = co.z / 0.137
        angle = vertex.index % 32 * tau / 32
        fold = sin(3 * angle + 3 * height) * (0.09 + 0.17 * sin(height * pi / 2))
        co.x *= 1 + fold
        co.y *= 0.55 + fold
        co.z += co.x * (0.18 + 0.13 * height * sin(2 * angle))
    # Blender Z is height. Roll the cup onto its flattened side and align its lowest point to the floor.
    crushed.rotation_euler.y = pi * 0.47
    crushed.rotation_euler.z = 0.41
    crushed.location.x = 0.243
    crushed.location.y = 0.085
    rotation = crushed.rotation_euler.to_matrix()
    crushed.location.z = -min((rotation @ vertex.co).z for vertex in crushed.data.vertices)
    crushed.data.update()
    parts.append(crushed)

    return merge("PartyDebris", parts)
