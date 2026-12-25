"""Dance-floor props, authored in Godot's Y-up coordinates and meters."""

from math import cos, pi, sin, sqrt, tau
from random import Random

import bpy
from mathutils import Vector

from prop_mesh import box, cylinder, lathe, material, merge, mesh, tube_ring


FORWARD = (0, 0, 1)
SIDE = (1, 0, 0)


def dance_stage():
    graphite = material("Stage graphite enamel", "27363d", 0.20, 0.54)
    deck = material("Smoked deck boards", "3a4548", 0.12, 0.61)
    rubber = material("Blackened stage steel", "1a2329", 0.25, 0.55)
    brass = material("Brushed stage brass", "b88951", 0.47, 0.39)
    bronze = material("Dark stage bronze", "795736", 0.38, 0.47)
    pink = material("Rose strip diffuser", "ff639e", 0.04, 0.43, 0.62)
    cyan = material("Aqua strip diffuser", "68efe7", 0.04, 0.43, 0.52)

    box("Recessed stage base", (0, 0.083, 0), (11.54, 0.166, 1.63), rubber, 0.034)
    box("Deck subframe", (0, 0.31, 0), (11.68, 0.408, 1.71), graphite, 0.025)
    for i in range(10):
        x = (i - 4.5) * 1.16
        box("Deck panel", (x, 0.505, -0.012), (1.154, 0.05, 1.67), deck, 0.008)
        box("Recessed fascia panel", (x, 0.286, 0.854), (1.132, 0.137, 0.03), rubber, 0.009)
    box("Rounded stage nosing", (0, 0.485, 0.8375), (11.7, 0.09, 0.075), brass, 0.017)
    box("Lower fascia trim", (0, 0.141, 0.853), (11.68, 0.06, 0.037), bronze, 0.009)
    for y, glow in ((0.401, pink), (0.158, cyan)):
        box("Recessed light channel", (0, y, 0.854), (11.64, 0.065, 0.036), graphite, 0.011)
        for i in range(6):
            x = (i - 2.5) * 1.93
            box("Fascia light diffuser", (x, y, 0.871), (1.91, 0.024, 0.008), glow, 0.003)
    for side in (-1, 1):
        box("Fascia end cap", (side * 5.815, 0.303, 0.84), (0.07, 0.275, 0.06), bronze, 0.013)

    # Bring the backing in front of the room's acoustic ribs and cyan wall rail.
    box("Recessed curtain backing", (0, 2.047, -0.83875), (11.02, 3.026, 0.1815), rubber, 0.012)
    box("Curtain pelmet", (0, 3.505, -0.766), (11.08, 0.134, 0.178), graphite, 0.023)
    cylinder("Brass curtain rod", (0, 3.450, -0.708), SIDE, 0.032, 10.95, brass, 12)
    for side in (-1, 1):
        box("Curtain side return", (side * 5.50, 2.052, -0.761),
            (0.19, 3.04, 0.31), rubber, 0.028)

    foil_finishes = [
        material("Gold foil", "db9d45", 0.62, 0.34, 0.065),
        material("Pale gold foil", "f2c67b", 0.68, 0.29, 0.09),
        material("Amber foil", "bc7c36", 0.53, 0.43, 0.045),
    ]
    random = Random(137)
    ribbons = [([], []) for _ in foil_finishes]
    strand_count, segments = 84, 5
    # Stagger the two shallow rows so the nearer ribbons break up gaps in the rear.
    for depth, offset, half_width_range, finish_weights in (
        (-0.718, 0.26, (0.022, 0.032), (44, 9, 47)),
        (-0.671, 0.74, (0.027, 0.038), (54, 25, 21)),
    ):
        root_depth = min(depth, -0.699)
        for i in range(strand_count):
            finish = random.choices(range(len(foil_finishes)), weights=finish_weights)[0]
            vertices, faces = ribbons[finish]
            x = -5.40 + (i + offset) * (10.80 / strand_count) + random.uniform(-0.012, 0.012)
            half_width = random.uniform(*half_width_range)
            tip_y = random.uniform(0.59, 0.76)
            phase = random.uniform(0, tau)
            start = len(vertices)
            for row in range(segments + 1):
                t = row / segments
                y = tip_y + (3.49 - tip_y) * t
                center = x + (1 - t) * sin(phase + row * 1.4) * 0.024
                # Tuck the roots behind the pelmet, then let the foil hang clear.
                z = depth + (root_depth - depth) * t ** 6 + cos(phase - row * 1.1) * 0.005
                twist = sin(phase + row * 1.9) * 0.010
                fold = random.uniform(0.002, 0.008)
                vertices.extend([(center - half_width, y, z - twist),
                                 (center, y, z + fold),
                                 (center + half_width, y, z + twist)])
            # Two facets across the foil give each crimp a different reflection angle.
            for row in range(segments):
                for facet in range(2):
                    lower = start + row * 3 + facet
                    faces.append((lower, lower + 1, lower + 4, lower + 3))
    for (vertices, faces), finish in zip(ribbons, foil_finishes, strict=True):
        mesh("Crimped tinsel fringe", vertices, faces, finish)

    for side, glow in ((-1, cyan), (1, pink)):
        box("Backdrop light channel", (side * 4.59, 3.608, -0.824), (1.50, 0.053, 0.035), graphite, 0.009)
        box("Backdrop light diffuser", (side * 4.59, 3.608, -0.804), (1.43, 0.023, 0.009), glow, 0.004)
        box("Marquee bracket", (side * 2.96, 3.635, -0.812), (0.17, 0.47, 0.16), bronze, 0.024)
    # The runtime Label3D sits at (0, 3.75, -0.59), in front of this blank face.
    box("Marquee brass surround", (0, 3.75, -0.752), (6.83, 0.66, 0.162), brass, 0.053)
    box("Marquee inset enamel", (0, 3.75, -0.668), (6.66, 0.514, 0.044), graphite, 0.029)
    merge("DanceStage", list(bpy.context.scene.objects))


def stage_speaker():
    cabinet = material("Crinkle-finish graphite", "30393e", 0.14, 0.62)
    baffle = material("Blackened speaker baffle", "171f25", 0.13, 0.59)
    cone = material("Pressed fiber speaker cone", "495255", 0.16, 0.52)
    rubber = material("Woofer surround rubber", "20282b", 0.03, 0.69)
    steel = material("Smoked gunmetal", "626f73", 0.49, 0.39)
    brass = material("Cabinet badge brass", "c18d50", 0.43, 0.4)

    box("Road cabinet", (0, 0.935, -0.058), (0.794, 1.79, 0.644), cabinet, 0.06)
    box("Front baffle", (0, 0.941, 0.269), (0.777, 1.67, 0.056), baffle, 0.025)
    for side in (-1, 1):
        x = side * 0.415
        box("Vertical grille frame", (side * 0.398, 0.937, 0.319), (0.072, 1.71, 0.10), cabinet, 0.026)
        for y in (0.169, 1.705):
            box("Cabinet corner guard", (x, y, 0.281), (0.05, 0.187, 0.155), steel, 0.016)
        box("Recessed handle cup", (side * 0.398, 1.07, -0.039), (0.012, 0.385, 0.274), baffle, 0.006)
        for y in (0.875, 1.265):
            box("Carry handle end flange", (side * 0.412, y, -0.039), (0.035, 0.035, 0.31), steel, 0.008)
        for z in (-0.176, 0.098):
            box("Carry handle side flange", (side * 0.412, 1.07, z), (0.035, 0.375, 0.035), steel, 0.008)
        for y in (0.921, 1.219):
            box("Recessed handle mount", (side * 0.428, y, -0.039), (0.022, 0.051, 0.088), cabinet, 0.009)
        box("Rubber carry grip", (side * 0.433, 1.07, -0.039), (0.022, 0.274, 0.059), rubber, 0.01)
        for z in (-0.259, 0.233):
            box("Cabinet rubber foot", (side * 0.283, 0.028, z), (0.103, 0.056, 0.115), rubber, 0.013)
    for y in (0.102, 1.769):
        box("Horizontal grille frame", (0, y, 0.317), (0.814, 0.072, 0.104), cabinet, 0.025)

    for y in (0.43, 1.065):
        center = (0, y, 0)
        lathe("Cast woofer basket", center, FORWARD,
              [(0.257, 0.292), (0.297, 0.292), (0.309, 0.311),
               (0.304, 0.332), (0.277, 0.337), (0.254, 0.315)], steel)
        lathe("Sloped fiber cone", center, FORWARD,
              [(0.009, 0.302), (0.084, 0.302), (0.249, 0.322), (0.269, 0.326),
               (0.270, 0.334), (0.246, 0.330), (0.083, 0.311), (0.009, 0.311)], cone)
        tube_ring("Rolled woofer surround", (0, y, 0.329), FORWARD, 0.266, 0.013, rubber, 32, 8)
        lathe("Domed dust cap", center, FORWARD,
              [(0.003, 0.304), (0.086, 0.304), (0.083, 0.315),
               (0.062, 0.326), (0.032, 0.331), (0.003, 0.333)], rubber)
        for i in range(-5, 6):
            dy = i * 0.051
            span = 2 * sqrt(0.300 ** 2 - dy ** 2)
            box("Open woofer grille rib", (0, y + dy, 0.352), (span, 0.012, 0.015), cabinet, 0.003)

    # Four sloping walls make a real horn flare ahead of the compression driver.
    horn = [(x, 1.545 + y, z) for w, h, z in ((0.28, 0.118, 0.350), (0.065, 0.028, 0.304))
            for x, y in ((-w, -h), (w, -h), (w, h), (-w, h))]
    mesh("Compression horn flare", horn,
         [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)], steel)
    cylinder("Horn compression driver", (0, 1.545, 0.313), FORWARD, 0.035, 0.012, rubber, 20)
    for y in (1.425, 1.665):
        box("Horn lip", (0, y, 0.348), (0.575, 0.024, 0.026), cabinet, 0.006)
    for x in (-0.283, 0.283):
        box("Horn side lip", (x, 1.545, 0.348), (0.023, 0.247, 0.026), cabinet, 0.006)
    box("Brass maker badge", (0, 0.102, 0.373), (0.127, 0.041, 0.014), brass, 0.007)
    box("Recessed input plate", (0, 0.371, -0.374), (0.32, 0.20, 0.012), baffle, 0.005)
    for x in (-0.072, 0.072):
        tube_ring("Rear socket collar", (x, 0.371, -0.379), FORWARD, 0.041, 0.006, steel, 16, 6)
    merge("StageSpeaker", list(bpy.context.scene.objects))


def mirror_ball():
    grout = material("Mirror tile grout", "48545d", 0.22, 0.58, 0.07)
    tiles = [
        material("Silver mirror", "d9e7e8", 0.76, 0.20, 0.21),
        material("Smoked silver mirror", "93aab5", 0.79, 0.27, 0.16),
        material("Bright silver mirror", "eef2ef", 0.66, 0.16, 0.31),
        material("Aqua mirror", "8edbd7", 0.68, 0.23, 0.25),
        material("Rose mirror", "e8a0be", 0.67, 0.23, 0.25),
    ]
    random = Random(619)
    vertices, faces, surface_finishes = [], [], []
    bands = 18
    step = pi / bands
    for row in range(bands):
        latitude = -pi / 2 + (row + 0.5) * step
        columns = max(4, round(38 * cos(latitude)))
        half_width = 0.472 * cos(latitude) * sin(pi / columns) - 0.0022
        half_height = 0.472 * sin(step / 2) - 0.0022
        for column in range(columns):
            azimuth = (column + 0.5 * (row % 2)) * tau / columns
            normal = Vector((cos(latitude) * cos(azimuth), sin(latitude), cos(latitude) * sin(azimuth)))
            across = Vector((sin(azimuth), 0, -cos(azimuth)))
            up = normal.cross(across)
            base = len(vertices)
            for radius, inset in ((0.463, 0), (0.476, 0.0015)):
                w, h = half_width - inset, half_height - inset
                vertices.extend(radius * normal + x * across + y * up
                                for x, y in ((-w, -h), (w, -h), (w, h), (-w, h)))
            faces.extend((base + i, base + (i + 1) % 4,
                          base + 4 + (i + 1) % 4, base + 4 + i) for i in range(4))
            faces.append(tuple(range(base + 4, base + 8)))
            finish = random.choices(range(1, 6), weights=(52, 23, 13, 6, 6))[0]
            surface_finishes.extend((0, 0, 0, 0, finish))
    facets = mesh("Individual beveled mirror tiles", vertices, faces, grout)
    for finish in tiles:
        facets.data.materials.append(finish)
    for face, finish in zip(facets.data.polygons, surface_finishes):
        face.material_index = finish

    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=32, radius=0.466)
    core = bpy.context.object
    core.data.materials.append(grout)
    for face in core.data.polygons:
        face.use_smooth = True
    spindle = cylinder("Mirror ball spindle", (0, 0.540, 0), (0, 1, 0), 0.022, 0.159, grout, 12)
    mount = cylinder("Flush ceiling plate", (0, 0.620, 0), (0, 1, 0), 0.108, 0.037, grout, 20)
    collar = cylinder("Mirror ball swivel collar", (0, 0.472, 0), (0, 1, 0), 0.053, 0.038, tiles[1], 18)
    merge("MirrorBall", [facets, core, spindle, mount, collar])
