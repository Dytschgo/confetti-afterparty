"""Build the venue banquette and cocktail table in Godot-local coordinates."""

from math import cos, pi, sin

from mathutils import Vector

from prop_mesh import box, cylinder, lathe, material, merge, mesh
from service_props import tube


UP = (0, 1, 0)
TABLE_AXIS = (-1.27, 0, 0)


def rounded_outline(half_width, half_height, radius):
    for corner, (x, y) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        corner_x = x * (half_width - radius)
        corner_y = y * (half_height - radius)
        for step in range(5):
            angle = (corner + step / 4) * pi / 2
            yield corner_x + radius * cos(angle), corner_y + radius * sin(angle)


def upholstered_pad(name, center, axes, outline, profile, fabric, welt, seam_ring):
    """Loft a crowned cushion with a continuous welt."""
    origin = Vector(center)
    u, v = map(Vector, axes)
    normal = u.cross(v)
    width, height, radius = outline
    rings = [
        [origin + u * x + v * y + normal * depth
         for x, y in rounded_outline(width - inset, height - inset, radius - inset)]
        for depth, inset in profile
    ]
    count = len(rings[0])
    faces = [tuple(reversed(range(count)))]
    for row in range(len(rings) - 1):
        lower = row * count
        upper = lower + count
        for i in range(count):
            j = (i + 1) % count
            faces.append((lower + i, lower + j, upper + j, upper + i))
    faces.append(tuple(range((len(rings) - 1) * count, len(rings) * count)))
    pad = mesh(name, [vertex for ring in rings for vertex in ring], faces, fabric, smooth=True)
    pad.data.polygons[0].use_smooth = False
    pad.data.polygons[-1].use_smooth = False

    seam = rings[seam_ring]
    piping = tube(f"{name} welt", seam, [0.004] * count, normal, welt, sides=5, closed=True)
    return [pad, piping]


def banquette(petrol, coral, welt, graphite, brass):
    parts = [
        box("Recessed plinth", (0.015, 0.069, 0), (0.80, 0.138, 2.50), graphite, 0.035),
        box("Plinth brass reveal", (0.015, 0.128, 0), (0.825, 0.025, 2.54), brass, 0.011),
        box("Petrol upholstered skirt", (0, 0.348, 0), (1.03, 0.45, 2.70), petrol, 0.077),
        box("Petrol outer back", (0.498, 0.848, 0), (0.154, 0.802, 2.70), petrol, 0.066),
        box("Upholstered seat deck", (-0.045, 0.550, 0), (0.96, 0.138, 2.64), petrol, 0.054),
    ]
    parts.extend(upholstered_pad(
        "Coral bench cushion", (-0.112, 0.604, 0), ((1, 0, 0), (0, 0, -1)),
        (0.449, 1.286, 0.118),
        [(-0.059, 0.050), (-0.043, 0.017), (-0.015, 0.0),
         (0.034, 0.002), (0.072, 0.021), (0.102, 0.056), (0.109, 0.079), (0.111, 0.105)],
        coral, welt, seam_ring=2,
    ))
    for i in range(7):
        parts.extend(upholstered_pad(
            "Coral channel back", (0.465, 0.93, -1.14 + i * 0.38), ((0, 0, 1), UP),
            (0.171, 0.330, 0.085),
            [(-0.047, 0.030), (-0.024, 0.010), (0.014, 0.0),
             (0.045, 0.007), (0.065, 0.025), (0.077, 0.051), (0.081, 0.072)],
            coral, welt, seam_ring=4,
        ))
        z = -1.14 + i * 0.38
        parts.append(cylinder("Recessed welt", (0.383, 0.966, z), (-1, 0, 0),
                              0.026, 0.004, petrol, 16, rounded=False))
        parts.append(cylinder("Leather covered stud", (0.381, 0.966, z), (-1, 0, 0),
                              0.019, 0.006, welt, 16, rounded=False))
    return parts


def cocktail_table(graphite, brass):
    parts = [
        cylinder("Weighted graphite foot", (-1.27, 0.036, 0), UP, 0.293, 0.072, graphite, 48),
        lathe("Spun brass foot", TABLE_AXIS, UP,
              [(0.065, 0.052), (0.279, 0.052), (0.287, 0.061), (0.283, 0.075),
               (0.263, 0.091), (0.146, 0.112), (0.101, 0.131), (0.084, 0.155),
               (0.065, 0.155)], brass, 48),
        lathe("Tapered brass column", TABLE_AXIS, UP,
              [(0.035, 0.13), (0.081, 0.13), (0.076, 0.172), (0.061, 0.253),
               (0.054, 0.592), (0.060, 0.743), (0.074, 0.802), (0.035, 0.802)],
              brass, 32),
        cylinder("Brass upper collar", (-1.27, 0.766, 0), UP, 0.079, 0.021, brass, 32),
        cylinder("Graphite underside", (-1.27, 0.843, 0), UP, 0.449, 0.026, graphite, 48, rounded=False),
        cylinder("Table mounting plate", (-1.27, 0.817, 0), UP, 0.146, 0.035, brass, 32),
        lathe("Rolled brass rim", TABLE_AXIS, UP,
              [(0.440, 0.850), (0.456, 0.850), (0.465, 0.855), (0.470, 0.866),
               (0.470, 0.894), (0.464, 0.903), (0.451, 0.906), (0.439, 0.904)],
              brass, 48),
        cylinder("Graphite tabletop inset", (-1.27, 0.883, 0), UP, 0.446, 0.054, graphite, 48),
    ]
    # Flush brass liner and compass points on the outer band, clear of the cups.
    for radius, width in ((0.393, 0.006), (0.418, 0.003)):
        parts.append(lathe("Inlaid brass pinstripe", TABLE_AXIS, UP,
                           [(radius-width, 0.909), (radius, 0.909),
                            (radius, 0.9106), (radius-width, 0.9106)], brass, 64))
    for i in range(8):
        angle = pi * i / 4
        vertices = [(-1.27 + r*cos(angle) - s*sin(angle), 0.9107,
                     r*sin(angle) + s*cos(angle))
                    for r, s in ((0.316, 0), (0.363, 0.014), (0.384, 0), (0.363, -0.014))]
        parts.append(mesh("Compass marker", vertices, [(0, 1, 2, 3)], brass))
    parts.append(lathe("Pedestal reveal", TABLE_AXIS, UP,
                       [(0.054, 0.238), (0.064, 0.238), (0.064, 0.252), (0.054, 0.252)], graphite, 32))
    return parts


def booth_furniture():
    petrol = material("Petrol upholstery", "235457", 0.0, 0.62)
    coral = material("Coral upholstery", "bb5e51", 0.0, 0.57)
    welt = material("Coral piping", "e0876c", 0.0, 0.66)
    graphite = material("Satin graphite", "323e42", 0.1, 0.45)
    brass = material("Satin brass", "c99854", 0.52, 0.36)
    parts = banquette(petrol, coral, welt, graphite, brass)
    parts.extend(cocktail_table(graphite, brass))
    return merge("BoothFurniture", parts)
