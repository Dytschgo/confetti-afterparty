"""The hotel cleanup counter and its crew equipment."""

from math import cos, pi, sin, tau

import bpy
from mathutils import Vector

from prop_mesh import beam, box, cylinder, lathe, material, merge, mesh, point, tube_ring


UP = (0, 1, 0)
SIDE = (1, 0, 0)
FORWARD = (0, 0, 1)


def finishes():
    return {
        "graphite": material("Graphite powder coat", "363e43", 0.16, 0.54),
        "steel": material("Satin brushed steel", "c3c6c3", 0.40, 0.36),
        "teal": material("Teal enamel", "198d8c", 0.21, 0.39),
        "brass": material("Warm satin brass", "d7a363", 0.34, 0.40),
        "cream": material("Warm ivory", "ead8b8", 0.08, 0.51),
        "coral": material("Coral enamel", "f36e53", 0.08, 0.49),
        "rubber": material("Dark rubber", "24282b", 0.0, 0.73),
    }


def tube_vertices(centers, radii, reference, sides, closed=False):
    centers = [Vector(p) for p in centers]
    vertices = []
    for i, center in enumerate(centers):
        previous = centers[(i - 1) % len(centers)] if closed or i > 0 else center
        following = centers[(i + 1) % len(centers)] if closed or i + 1 < len(centers) else center
        tangent = (following - previous).normalized()
        u = tangent.cross(Vector(reference)).normalized()
        v = tangent.cross(u)
        vertices.extend(center + radii[i] * (cos(j * tau / sides) * u + sin(j * tau / sides) * v)
                        for j in range(sides))
    return vertices


def tube(name, centers, radii, reference, finish, sides=8, closed=False):
    vertices = tube_vertices(centers, radii, reference, sides, closed)
    faces = []
    for i in range(len(centers) if closed else len(centers) - 1):
        base, next_base = i * sides, (i + 1) % len(centers) * sides
        for j in range(sides):
            k = (j + 1) % sides
            faces.append((base + j, base + k, next_base + k, next_base + j))
    if not closed:
        faces.append(tuple(reversed(range(sides))))
        faces.append(tuple(range(len(vertices) - sides, len(vertices))))
    return mesh(name, vertices, faces, finish, smooth=True)


def stack(name, sections, finish, exponent=0.55, segments=32):
    """Loft rounded rectangular cross sections at the given heights."""
    vertices = []
    for y, width, depth, z_center in sections:
        for i in range(segments):
            angle = i * tau / segments
            x, z = cos(angle), -sin(angle)
            vertices.append((width * x * abs(x) ** (exponent - 1) if x else 0, y,
                             z_center + depth * z * abs(z) ** (exponent - 1) if z else z_center))
    faces = []
    for i in range(len(sections) - 1):
        base = i * segments
        for j in range(segments):
            k = (j + 1) % segments
            faces.append((base + j, base + k, base + k + segments, base + j + segments))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(len(vertices) - segments, len(vertices))))
    obj = mesh(name, vertices, faces, finish, smooth=True)
    obj.data.polygons[-2].use_smooth = False
    obj.data.polygons[-1].use_smooth = False
    return obj


def station_stamp(name, x, y, sections, finish):
    """Fold a sheet around an eight-sided opening, outside edge to inside."""
    vertices, faces = [], []
    for w, h, cut, z in sections:
        start = len(vertices)
        outline = [(-w + cut, h), (w - cut, h), (w, h - cut), (w, -h + cut),
                   (w - cut, -h), (-w + cut, -h), (-w, -h + cut), (-w, h - cut)]
        vertices.extend((x + dx, y + dy, z) for dx, dy in outline)
        if start:
            for i in range(8):
                j = (i + 1) % 8
                faces.append((start - 8 + i, start - 8 + j, start + j, start + i))
    mesh(name, vertices, faces, finish)


def station_service_back(f):
    """The hotel approach sees the +Z back, opposite the working chute."""
    # Fold a single octagonal plate from the 600 mm carcass plane. The
    # recessed brass reveal and pressed lid share edges, not overlay decals.
    vertices, faces = [], []
    for w, h, cut, z in ((0.982, 0.368, 0.064, 0.598),
                         (0.978, 0.364, 0.061, 0.608),
                         (0.963, 0.349, 0.055, 0.608),
                         (0.952, 0.338, 0.048, 0.619),
                         (0.941, 0.327, 0.042, 0.619),
                         (0.933, 0.319, 0.037, 0.615)):
        i = len(vertices)
        vertices.extend((x, 0.805 + y, z) for x, y in (
            (-w + cut, -h), (w - cut, -h), (w, -h + cut), (w, h - cut),
            (w - cut, h), (-w + cut, h), (-w, h - cut), (-w, -h + cut)))
        if i:
            for j in range(8):
                k = (j + 1) % 8
                faces.append((i - 8 + j, i - 8 + k, i + k, i + j))
    faces.append(tuple(range(i, i + 8)))
    lid = mesh("Filter access cover", vertices, faces, f["teal"])
    lid.data.materials.append(f["graphite"])
    lid.data.materials.append(f["brass"])
    for face in lid.data.polygons:
        face.material_index = (1, 1, 0, 2, 2, 0)[face.index // 8]

    # Downturned vanes. Dark throat, steel hem, sloping enamel hood.
    profile = [(-0.024, 0.614), (-0.019, 0.618), (-0.004, 0.618),
               (-0.004, 0.641), (0.003, 0.641), (0.025, 0.614)]
    n = len(profile)
    sides = [(i, i+n, i+n+1, i+1) for i in range(n-1)]
    ends = [tuple(range(n)), tuple(reversed(range(n, n*2)))]
    for side in (-1, 1):
        for row in range(5):
            span = 0.300 - row * 0.034
            y = 1.002 - row * 0.078
            vane = mesh("Folded exhaust louvre",
                        [(side * 0.517 + dx, y + dy, z) for dx in (-span, span)
                         for dy, z in profile], sides + ends, f["graphite"])
            vane.data.materials.append(f["steel"])
            vane.data.materials.append(f["teal"])
            vane.data.polygons[3].material_index = 1
            vane.data.polygons[4].material_index = 2
        for y in (0.567, 1.043):
            x = side * 0.864
            cylinder("Captive screw", (x, y, 0.617), FORWARD, 0.021, 0.008,
                     f["graphite"], 10, rounded=False)
            # Two solid halves leave a real 5 mm slot over the dark spindle.
            arc = (0.14, 0.85, pi/2, pi - 0.85, pi - 0.14)
            for half in (0, pi):
                angles = [a + half + side * 0.47 for a in arc]
                crown = [(x + 0.018*cos(a), y + 0.018*sin(a), z)
                         for z in (0.620, 0.625) for a in angles]
                wall = [(j, (j+1)%5, (j+1)%5+5, j+5) for j in range(5)]
                mesh("Split driver head", crown, wall + [(5, 6, 7, 8, 9)], f["steel"])

    # Quiet stepped brass flutes echo the wings on the hotel marquee.
    for i in range(-2, 3):
        height = 0.381 - abs(i) * 0.084
        box("Brass flute", (i * 0.045, 0.635 + height / 2, 0.617),
            (0.017, height, 0.006), f["brass"], 0)


def cleanup_station():
    f = finishes()
    slot_glow = material("Cyan unload gauge", "65eee4", 0, 0.49, 0.75)
    box("Existing station floor pad", (0, 0.04, 0), (3.3, 0.08, 2.3), f["graphite"], 0.038)
    # Raised rubber chevrons run toward the unload mouth. Keep the platform
    # perimeter and its walk-up edge clear, with no change to the pad envelope.
    tread, faces = [], []
    for side in (-1, 1):
        for column in range(4):
            for row in range(5):
                x = side * (0.036 + 0.293 * column)
                z = -1.035 + row * 0.142
                start = len(tread)
                for dx, dz in ((0, 0.08), (0.258, 0)):
                    tread.extend((x + side * dx, h, z + dz + offset)
                                 for h, offset in ((0.079, -0.028), (0.088, -0.016),
                                                   (0.088, 0.016), (0.079, 0.028)))
                for face in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (0, 3, 2, 1), (4, 5, 6, 7)):
                    faces.append(tuple(start + i for i in (face if side > 0 else reversed(face))))
        box("Pad brass register", (side * 1.235, 0.08, -0.712), (0.022, 0.005, 0.734), f["brass"], 0)
    mesh("Directional grip mat", tread, faces, f["rubber"])
    box("Recessed kickplate", (0, 0.169, 0.235), (2.08, 0.18, 0.68), f["graphite"], 0.035)
    box("Kickplate bright edge", (0, 0.134, -0.107), (2.026, 0.041, 0.032), f["steel"], 0.008)
    box("Painted steel carcass", (0, 0.751, 0.24), (2.18, 1.05, 0.72), f["teal"], 0.055)
    box("Brass worktop underside", (0, 1.293, 0.22), (2.23, 0.054, 0.855), f["graphite"], 0.025)
    box("Rolled brass worktop", (0, 1.371, 0.22), (2.30, 0.138, 0.92), f["brass"], 0.055)
    box("Worktop edge beading", (0, 1.367, -0.237), (2.17, 0.017, 0.014), f["steel"], 0.005)

    box("Unload slot shadow", (0, 1.074, -0.131), (1.91, 0.285, 0.057), f["rubber"], 0.035)
    box("Hooded gauge rail", (0, 1.207, -0.187), (1.98, 0.051, 0.100), f["steel"], 0.017)
    box("Gauge return", (0, 1.181, -0.192), (1.824, 0.012, 0.037), f["graphite"], 0)
    # Continuous rolled sill. The feeder slopes down from the bright rounded
    # outer lip to a dark throat tucked below the independent gauge.
    profile = [(0.915, -0.137), (0.915, -0.281), (0.929, -0.313),
               (0.953, -0.321), (0.982, -0.321), (0.997, -0.311),
               (1.002, -0.287), (0.966, -0.162), (0.952, -0.134)]
    n = len(profile)
    sill = mesh("Rolled receiving trough",
                [(x, y, z) for x in (-0.975, 0.975) for y, z in profile],
                [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)] +
                [tuple(reversed(range(n))), tuple(range(n, 2 * n))], f["steel"])
    sill.data.materials.append(f["brass"])
    sill.data.materials.append(f["graphite"])
    for i in (2, 3, 4):
        sill.data.polygons[i].material_index = 1
    for i in (6, 7):
        sill.data.polygons[i].material_index = 2
    for i in range(-4, 5):
        box("Feeder skid", (0.192 * i, 0.985, -0.222), (0.015, 0.124, 0.012),
            f["steel"], 0, (0, -0.036, 0.125))
    for side in (-1, 1):
        x = side * 0.522
        box("Slot end cap", (side * 0.964, 1.074, -0.181), (0.072, 0.23, 0.081), f["steel"], 0.018)
        box("Door reveal", (x, 0.570, -0.143), (0.995, 0.665, 0.062), f["graphite"], 0.032)
        box("Pressed steel cabinet door", (x, 0.570, -0.176), (0.93, 0.608, 0.075), f["teal"], 0.045)
        station_stamp("Pressed border", x, 0.57, [(0.418, 0.26, 0.046, -0.212),
                      (0.397, 0.239, 0.034, -0.231), (0.376, 0.218, 0.022, -0.231),
                      (0.364, 0.206, 0.016, -0.212)], f["teal"])
        station_stamp("Inlaid brass line", x, 0.57, [(0.393, 0.235, 0.032, -0.232),
                      (0.382, 0.224, 0.026, -0.232)], f["brass"])
        # Pin and alternating leaves remain visible in the reveal.
        hinge = side * 0.979
        for y in (0.397, 0.743):
            box("Hinge lug", (side * 0.961, y, -0.212), (0.079, 0.104, 0.017), f["steel"], 0)
            cylinder("Hinge spindle", (hinge, y, -0.223), UP, 0.012, 0.146, f["graphite"], 8, rounded=False)
            for offset in (-0.046, 0, 0.046):
                cylinder("Hinge knuckle", (hinge, y + offset, -0.223), UP, 0.021, 0.041,
                         f["steel" if offset else "brass"], 10, rounded=False)
        for dx in (-0.167, 0.167):
            cylinder("Handle socket", (x + dx, 0.701, -0.219), FORWARD, 0.044, 0.019,
                     f["brass"], 12, rounded=False)
        studs = [(x - 0.167, 0.701, -0.220), (x - 0.145, 0.701, -0.272),
                 (x - 0.118, 0.701, -0.291), (x + 0.118, 0.701, -0.291),
                 (x + 0.145, 0.701, -0.272), (x + 0.167, 0.701, -0.220)]
        tube("Brushed pull handle", studs, [0.023] * len(studs), UP, f["steel"], sides=10)
        cylinder("Lock collar", (x, 0.49, -0.219), FORWARD, 0.061, 0.019, f["brass"], 16, rounded=False)
        cylinder("Lock insert", (x, 0.49, -0.229), FORWARD, 0.046, 0.008, f["steel"], 14, rounded=False)
        hole = [(-8, -3), (-15, 6), (-15, 17), (-7, 24), (7, 24), (15, 17),
                (15, 6), (8, -3), (14, -27), (-14, -27)]
        mesh("Keyway", [(x + u/1000, 0.49 + v/1000, -0.234) for u, v in hole],
             [tuple(range(len(hole)))], f["rubber"])
        for sx, sy, sz in ((side * 0.964, 1.081, -0.2215), (side * 0.947, 0.397, -0.2205),
                           (side * 0.947, 0.743, -0.2205), (side * 0.905, 0.964, -0.321)):
            cylinder("Slotted head", (sx, sy, sz - 0.002), FORWARD, 0.015, 0.006,
                     f["graphite"], 10, rounded=False)
            arc = (0.19, 0.84, pi/2, pi - 0.84, pi - 0.19)
            mesh("Split steel crown", [(sx + 0.013 * cos(a), sy - 0.013 * sin(a), sz - 0.006)
                                       for half in (0, pi) for a in (t + half + side * 0.55 for t in arc)],
                 [(0, 1, 2, 3, 4), (5, 6, 7, 8, 9)], f["steel"])
    for x in (-1.088, 1.088):
        box("Pressed side panel", (x, 0.68, 0.235), (0.049, 0.84, 0.58), f["teal"], 0.024)
        for y in (0.35, 0.406, 0.462):
            box("Side vent", (x * 1.026, y, 0.235), (0.017, 0.023, 0.36), f["graphite"], 0)
    station_service_back(f)
    box("Vacuum display mat", (-0.59, 1.449, 0.22), (0.80, 0.035, 0.67), f["graphite"], 0.014)
    merge("StationCabinet", list(bpy.context.scene.objects))
    box("UnloadLamp", (0, 1.148, -0.167), (1.75, 0.042, 0.046), slot_glow, 0.013)


def vacuum_wheel(side, f):
    center = (side * 0.270, 0.145, 0.235)
    axis = (side, 0, 0)
    tire_segments = 32
    tire = lathe("Rubber tire with rolled shoulders", center, axis,
                 [(0.101, -0.043), (0.133, -0.046), (0.145, -0.029),
                  (0.145, 0.027), (0.133, 0.046), (0.101, 0.047)], f["rubber"], tire_segments)
    # Recess alternate samples on the tread. Leave both sidewalls smooth.
    origin = point(center)
    for row, groove in ((1, 0.002), (2, 0.006), (3, 0.006), (4, 0.002)):
        for sample in range(1, tire_segments, 2):
            vertex = tire.data.vertices[row * tire_segments + sample]
            radial = vertex.co - origin
            radial.x = 0
            vertex.co -= radial.normalized() * groove

    lathe("Dished steel drive hub", center, axis,
          [(0.027, -0.031), (0.102, -0.034), (0.107, 0.043),
           (0.100, 0.0575), (0.090, 0.052), (0.073, 0.031), (0.033, 0.018)], f["steel"], 20)
    cylinder("Axle cap", (side * 0.297, center[1], center[2]), axis,
             0.034, 0.027, f["steel"], 12, rounded=False)


def drive_wheel(side, f):
    """The held machine's wheel: a round tyre with separate tread blocks.

    Stays inside the plain display wheel, 145 mm in radius and 92 mm wide.
    """
    center = Vector((side * 0.270, 0.145, 0.235))
    axis = (side, 0, 0)
    turn = lambda name, profile, finish, n=56: lathe(name, center, axis, profile, finish, n)
    turn("Round tyre carcass",
         [(0.101, -0.038), (0.108, -0.043), (0.118, -0.0455), (0.128, -0.043), (0.1355, -0.036),
          (0.1395, -0.024), (0.1410, -0.008), (0.1410, 0.008), (0.1395, 0.024), (0.1355, 0.036),
          (0.128, 0.043), (0.1235, 0.0448), (0.1225, 0.0432), (0.1195, 0.0432), (0.1185, 0.0455),
          (0.108, 0.0445), (0.102, 0.041)], f["rubber"])
    # Two staggered rows of chamfered blocks wrap the crown onto the shoulder.
    vertices, faces = [], []
    count, u, v = 30, Vector((0, 1, 0)), Vector((0, 0, 1))
    for row in (-1, 1):
        for i in range(count):
            a = (i + (0.25 if row > 0 else -0.25)) * tau / count
            base = len(vertices)
            for lift, inner, outer, half in ((0.0, 0.0030, 0.0345, 0.0830), (1.0, 0.0044, 0.0325, 0.0700)):
                for across, along, skew in ((inner, -1, 0), (inner, 1, 0), (0.0200, 1, 1), (outer, 1, 1),
                                            (outer, -1, 1), (0.0200, -1, 1)):
                    t = a + along * half - row * 0.016 * skew
                    crown = 0.1398 + 0.0052 * lift - 0.0060 * max(0.0, (across - 0.016) / 0.0185) ** 2
                    vertices.append(center + Vector((row * across * side, 0, 0)) + crown * (u * cos(t) + v * sin(t)))
            loop = list(range(6))
            sides = [(loop[k], loop[(k + 1) % 6], loop[(k + 1) % 6] + 6, loop[k] + 6) for k in loop]
            block = sides + [(6, 7, 8, 11), (11, 8, 9, 10)]
            faces.extend(tuple(base + k for k in (q if row * side > 0 else reversed(q))) for q in block)
    mesh("Tyre tread blocks", vertices, faces, f["rubber"])
    # Pressed steel wheel, dished in three steps around an enamel hubcap.
    turn("Rolled wheel rim", [(0.094, 0.030), (0.103, 0.036), (0.1045, 0.044), (0.1015, 0.049),
                              (0.0965, 0.0490), (0.0935, 0.0445), (0.092, 0.034)], f["steel"], 48)
    turn("Dished wheel disc", [(0.030, 0.010), (0.093, 0.012), (0.0935, 0.0345), (0.087, 0.0300),
                               (0.080, 0.0235), (0.068, 0.0215), (0.062, 0.0240), (0.056, 0.0330),
                               (0.030, 0.0350)], f["steel"], 36)
    turn("Hubcap enamel", [(0.020, 0.030), (0.0535, 0.030), (0.0535, 0.0385), (0.049, 0.0425),
                           (0.036, 0.0445), (0.020, 0.0450)], f["coral"], 32)
    turn("Stepped axle cap", [(0.001, 0.040), (0.0290, 0.040), (0.0290, 0.0480), (0.0265, 0.0505),
                              (0.0205, 0.0512), (0.0195, 0.0560), (0.0165, 0.0585), (0.001, 0.0595)], f["steel"], 24)
    for i in range(10):
        a = (i + 0.5) * tau / 10
        radial, tangent = u * cos(a) + v * sin(a), v * cos(a) - u * sin(a)
        hole = [center + Vector((side * z, 0, 0)) + radial * (0.0745 + r * cos(k * tau / 10))
                + tangent * (1.55 * r * sin(k * tau / 10))
                for r, z in ((0.0072, 0.0205), (0.0070, 0.0262), (0.0054, 0.0266), (0.0050, 0.0242)) for k in range(10)]
        rim = [(j * 10 + k, j * 10 + (k + 1) % 10, j * 10 + 10 + (k + 1) % 10, j * 10 + 10 + k)
               for j in range(3) for k in range(10)]
        flip = (lambda q: tuple(q)) if side > 0 else (lambda q: tuple(reversed(q)))
        eyelet = mesh("Vent eyelet", hole, [flip(q) for q in rim] + [flip(range(30, 40))], f["steel"], smooth=True)
        eyelet.data.materials.append(f["graphite"])
        eyelet.data.polygons[-1].material_index = 1


def vacuum_case_band(f):
    segments = 32
    band = stack("Rolled steel case band", [(0.278, 0.273, 0.253, 0.095), (0.283, 0.278, 0.257, 0.095),
                                            (0.303, 0.276, 0.255, 0.095)], f["steel"], segments=segments)
    # Place the wells on the wide side and rear panels of the rolled trim.
    for panel in (1, 14, 17, 23, 30):
        face = band.data.polygons[segments + panel]
        center = Vector((face.center.x, face.center.z, -face.center.y))
        axis = Vector((face.normal.x, face.normal.z, -face.normal.y))
        lathe("Recessed fastener well", center, axis,
              [(0.0078, -0.002), (0.011, -0.002), (0.0105, 0.0038), (0.0074, 0.0038)],
              f["graphite"], 8)

        # Two half heads leave an open driver slot below the lip of the well.
        u = (Vector(UP) - axis * axis.dot(Vector(UP))).normalized()
        v = axis.cross(u)
        arc = (0.23, 0.9, pi / 2, pi - 0.9, pi - 0.23)
        vertices = [center + axis * 0.0015 + (u * cos(a) + v * sin(a)) * 0.0076
                    for angles in (arc, [a + pi for a in arc]) for a in angles]
        mesh("Slotted steel screw head", vertices, [(0, 1, 2, 3, 4), (5, 6, 7, 8, 9)], f["steel"])
        mesh("Driver slot floor", [vertices[i] - axis * 0.001 for i in (0, 4, 5, 9)],
             [(0, 1, 2, 3)], f["graphite"])


def vacuum_hose_collar(center, axis, depth, mount, f):
    # Both bores stay concentric with the existing sockets. The base flare seats
    # against the housing and the open metal band rings the first hose ribs.
    seat = lathe("Flared hose socket", center, axis,
                 [(0.056, -depth), (0.067, -depth), (0.068, -depth + 0.005),
                  (0.060, 0.007), (0.056, 0.007)], mount, 12)
    segments = 12
    collar = lathe("Rolled hose collar", center, axis,
                   [(0.057, 0.004), (0.065, 0.006), (0.065, depth - 0.004),
                    (0.061, depth), (0.057, depth)], f["graphite"], segments)
    collar.data.materials.append(f["steel"])
    for face in collar.data.polygons[2 * segments:3 * segments]:
        face.material_index = 1
    return seat, collar


def lobby_vac(equipped=False):
    f = finishes()
    stack("Teal canister base", [(0.06, 0.203, 0.176, 0.12), (0.086, 0.263, 0.242, 0.09),
                                (0.118, 0.285, 0.262, 0.09), (0.274, 0.273, 0.257, 0.095)], f["teal"])
    stack("Inset case seal", [(0.272, 0.268, 0.251, 0.095), (0.308, 0.269, 0.251, 0.095)], f["graphite"])
    vacuum_case_band(f)
    stack("Ivory shell skirt", [(0.307, 0.276, 0.255, 0.095), (0.364, 0.270, 0.249, 0.098)], f["cream"])
    stack("Coral body stripe", [(0.364, 0.270, 0.249, 0.098), (0.390, 0.262, 0.235, 0.105)], f["coral"])
    stack("Ivory canister dome", [(0.390, 0.262, 0.235, 0.105), (0.466, 0.237, 0.200, 0.131),
                                (0.527, 0.191, 0.150, 0.15), (0.537, 0.162, 0.139, 0.15)], f["cream"])
    for side in (-1, 1):
        (drive_wheel if equipped else vacuum_wheel)(side, f)
        for y in (0.137, 0.169, 0.201):
            box("Canister intake vent", (side * 0.269, y, -0.030), (0.020, 0.015, 0.155), f["graphite"], 0.006)

    canister = list(bpy.context.scene.objects)
    if equipped:
        box("Nozzle brightwork", (0, 0.101, -0.309), (0.575, 0.123, 0.276), f["steel"], 0.018)
    else:
        box("Nozzle brightwork", (0, 0.092, -0.314), (0.575, 0.141, 0.274), f["steel"], 0.050)
    box("Nozzle inset", (0, 0.163, -0.308), (0.487, 0.026, 0.174), f["teal"], 0.010)
    if equipped:
        box("Straight upper intake lip", (0, 0.105, -0.448), (0.575, 0.040, 0.066), f["steel"], 0.010)
        box("Straight lower intake lip", (0, 0.043, -0.448), (0.575, 0.027, 0.066), f["steel"], 0.010)
        box("Recessed intake", (0, 0.071, -0.448), (0.520, 0.054, 0.026), f["graphite"], 0.006)
        for side in (-1, 1):
            box("Intake end guard", (side * 0.267, 0.074, -0.445), (0.034, 0.067, 0.066), f["steel"], 0.009)
    else:
        box("Floor intake", (0, 0.073, -0.450), (0.477, 0.071, 0.025), f["graphite"], 0.009)
    for i in range(9):
        box("Intake tooth", (-0.194 + i * 0.0485, 0.074, -0.461),
            (0.020, 0.045 if equipped else 0.057, 0.016), f["rubber"], 0.003)
    nozzle = [obj for obj in bpy.context.scene.objects if obj not in canister]

    handle = [(0.075, 0.517, 0.232), (0.075, 0.618, 0.218), (0.075, 0.654, 0.184),
              (0.075, 0.651, 0.075), (0.075, 0.617, 0.042), (0.075, 0.524, 0.03)]
    canister.extend([
        tube("Ivory carrying handle", handle, [0.043] * len(handle), SIDE, f["cream"], sides=12),
        box("Control panel", (0.123, 0.438, -0.075), (0.167, 0.016, 0.136), f["teal"], 0.007, (0, 1, -0.75)),
        cylinder("Coral power switch", (0.138, 0.466, -0.085), (0, 0.81, -0.58), 0.037, 0.018, f["coral"], 12),
    ])
    start, high_a, high_b, end = map(Vector, [(-0.085, 0.194, -0.302), (-0.205, 0.801, -0.394),
                                             (-0.174, 0.773, 0.176), (-0.128, 0.522, 0.149)])
    hose = hose_curve(start, high_a, high_b, end, 88)
    # Four rings per rib keep the edges rounded. The display uses its original sweep.
    radii = [0.048 + 0.008 * cos(i * pi / 2) for i in range(len(hose))]
    if not equipped:
        tube("Ribbed vacuum hose", hose, radii, SIDE, f["rubber"], sides=10)
    nozzle.extend(vacuum_hose_collar(start, hose[4] - start, 0.0415, f["teal"], f))
    canister.extend(vacuum_hose_collar(end, hose[-5] - end, 0.029, f["graphite"], f))
    if not equipped:
        merge("LobbyVac", list(bpy.context.scene.objects))
        return

    # Smooth the turned wheels but keep their machined steps crisp.
    for part in canister:
        if part.name.startswith(("Round tyre", "Rolled wheel", "Dished wheel", "Hubcap", "Stepped axle", "Vent eyelet")):
            part.data.set_sharp_from_angle(angle=0.62)
    merge("Canister", canister)
    nozzle = merge("Nozzle", nozzle, origin=(0.0, 0.073, -0.450))
    intake = bpy.data.objects.new("Intake", None)
    bpy.context.collection.objects.link(intake)
    intake.parent = nozzle
    intake.location = point((0.0, 0.0, -0.031))
    draw = Vector((-0.18, 0.17, -0.24))
    suction_pose = bpy.data.objects.new("SuctionPose", None)
    bpy.context.collection.objects.link(suction_pose)
    suction_pose.parent = nozzle
    suction_pose.location = point(draw)

    # Equal-distance rings give each rib the same pitch in both poses.
    socket_a, socket_b = high_a - start, high_b - end
    rest, length = hose_curve_by_distance(start, high_a, high_b, end, 88)
    hose_mesh = tube("Hose", rest, radii, SIDE, f["rubber"], sides=10)
    hose_mesh.shape_key_add(name="Basis")
    # The midpoint keeps the rotating cross sections round during interpolation.
    for name, amount in (("SuctionMid", 0.5), ("Suction", 1.0)):
        engaged_start = start + draw * amount
        lo, hi = 0.0, 2.0
        for _ in range(16):
            scale = (lo + hi) * 0.5
            pulled, pulled_length = hose_curve_by_distance(
                engaged_start, engaged_start + socket_a * scale, end + socket_b * scale, end, 88)
            if pulled_length < length:
                lo = scale
            else:
                hi = scale
        shape = hose_mesh.shape_key_add(name=name)
        for vertex, position in zip(shape.data, tube_vertices(pulled, radii, SIDE, 10)):
            vertex.co = point(position)


def equipped_lobby_vac():
    lobby_vac(equipped=True)


def hose_curve(start, high_a, high_b, end, sections):
    return [start * (1 - t) ** 3 + high_a * (3 * (1 - t) ** 2 * t)
            + high_b * (3 * (1 - t) * t ** 2) + end * t ** 3
            for t in (i / sections for i in range(sections + 1))]


def hose_curve_by_distance(start, high_a, high_b, end, sections):
    samples = hose_curve(start, high_a, high_b, end, sections * 4)
    distances = [0.0]
    for a, b in zip(samples, samples[1:]):
        distances.append(distances[-1] + (b - a).length)
    length = distances[-1]
    centers = [start]
    segment = 0
    for i in range(1, sections):
        at = length * i / sections
        while distances[segment + 1] < at:
            segment += 1
        ratio = (at - distances[segment]) / (distances[segment + 1] - distances[segment])
        centers.append(samples[segment].lerp(samples[segment + 1], ratio))
    return centers + [end], length


def disco_skate():
    f = finishes()
    sock = material("Padded tongue", "b99978", 0.0, 0.64)
    mirrors = material("Disco charm facets", "e0e1df", 0.59, 0.32)
    for z in (-0.171, 0.160):
        cylinder("Steel skate axle", (0, 0.084, z), SIDE, 0.027, 0.39, f["steel"], 12, rounded=False)
        for side in (-1, 1):
            at = (side * 0.171, 0.084, z)
            lathe("Coral urethane wheel", at, SIDE,
                  [(0.027, -0.042), (0.067, -0.042), (0.080, -0.032), (0.084, -0.022),
                   (0.084, 0.022), (0.080, 0.032), (0.067, 0.042), (0.027, 0.042)], f["coral"], 24)
            cylinder("Wheel bearing", (side * 0.217, at[1], z), SIDE, 0.034, 0.020, f["steel"], 16)
    stack("Graphite truck plate", [(0.129, 0.097, 0.214, 0), (0.174, 0.13, 0.268, -0.018)], f["graphite"])
    cylinder("Teal toe stop", (0, 0.094, -0.265), (0, 0.9, 0.43), 0.055, 0.09, f["teal"], 16)
    stack("Machined stone guard", [(0.174, 0.130, 0.269, -0.018), (0.191, 0.143, 0.288, -0.025),
                                   (0.208, 0.146, 0.288, -0.025)], f["steel"])
    stack("Teal welt", [(0.209, 0.146, 0.287, -0.024), (0.234, 0.146, 0.284, -0.023)], f["teal"])
    stack("Ivory boot upper", [(0.232, 0.145, 0.284, -0.025), (0.277, 0.146, 0.279, -0.021),
                              (0.316, 0.135, 0.257, -0.008), (0.356, 0.121, 0.209, 0.028),
                              (0.406, 0.114, 0.167, 0.065), (0.487, 0.112, 0.121, 0.106),
                              (0.559, 0.111, 0.120, 0.109)], f["cream"], 0.74)
    stack("Padded teal ankle cuff", [(0.545, 0.113, 0.120, 0.110), (0.558, 0.121, 0.128, 0.112),
                                    (0.616, 0.121, 0.123, 0.114), (0.631, 0.110, 0.115, 0.116)], f["teal"], 0.78)
    stack("Inset ankle lining", [(0.630, 0.088, 0.094, 0.117), (0.634, 0.091, 0.097, 0.117)], f["graphite"], 0.85)
    points = [(0, 0.359, -0.178), (0, 0.423, -0.102), (0, 0.497, -0.032), (0, 0.588, -0.014), (0, 0.648, -0.016)]
    tube("Padded contrast tongue", points, [0.055, 0.070, 0.074, 0.072, 0.057], SIDE, sock, sides=12)
    rows = [(0.362, -0.206), (0.404, -0.153), (0.448, -0.106), (0.492, -0.071), (0.539, -0.067), (0.585, -0.067)]
    for i, (y, z) in enumerate(rows):
        for side in (-1, 1):
            tube_ring("Steel lace eyelet", (side * 0.066, y, z), FORWARD, 0.015, 0.004, f["steel"], 12, 5)
        if i + 1 < len(rows):
            next_y, next_z = rows[i + 1]
            for side in (-1, 1):
                tube("Ivory crossed lace", [(side * 0.063, y, z - 0.008), (0, (y + next_y) / 2, (z + next_z) / 2 - 0.057),
                                            (-side * 0.063, next_y, next_z - 0.008)], [0.009] * 3, UP, f["cream"], sides=6)
    for side in (-1, 1):
        bow = [(0, 0.583, -0.105), (side * 0.047, 0.617, -0.113), (side * 0.080, 0.611, -0.115),
               (side * 0.080, 0.590, -0.121), (side * 0.051, 0.573, -0.115), (0, 0.583, -0.104),
               (side * 0.029, 0.550, -0.102), (side * 0.053, 0.537, -0.086)]
        tube("Ivory bow and lace end", bow, [0.008] * len(bow), UP, f["cream"], sides=6)
    for i in range(3):
        tube_ring("Charm chain link", (0.111 + i * 0.018, 0.547 - i * 0.024, 0.153), SIDE if i % 2 else FORWARD,
                  0.018, 0.005, f["steel"], 12, 5)
    charm = lathe("Disco-ball charm", (0.152, 0.445, 0.153), UP,
                  [(0.001, -0.055), (0.032, -0.047), (0.048, -0.026), (0.054, 0),
                   (0.048, 0.026), (0.032, 0.047), (0.001, 0.055)], mirrors, 12)
    for face in charm.data.polygons:
        face.use_smooth = False
    merge("DiscoSkate", list(bpy.context.scene.objects))


def stage_remote():
    f = finishes()
    green = material("Green power button", "78f450", 0.10, 0.43, 0.55)
    box("Remote chassis", (0, 0.067, 0.010), (0.335, 0.134, 0.432), f["graphite"], 0.051)
    box("Steel perimeter bezel", (0, 0.124, 0.010), (0.325, 0.048, 0.423), f["steel"], 0.024)
    box("Graphite face", (0, 0.143, 0.010), (0.289, 0.040, 0.385), f["graphite"], 0.018)
    box("Ivory control plate", (0, 0.161, -0.058), (0.232, 0.025, 0.186), f["cream"], 0.011)
    cylinder("Steel switch collar", (0, 0.175, -0.058), UP, 0.078, 0.026, f["steel"], 24)
    cylinder("Luminous green button", (0, 0.194, -0.058), UP, 0.060, 0.031, green, 24)
    arc = [(0.030 * cos(a), 0.211, -0.058 + 0.030 * sin(a)) for a in (i * pi / 11 - pi / 4 for i in range(18))]
    tube("Recessed power mark", arc, [0.0045] * len(arc), UP, f["rubber"], sides=6)
    box("Power mark stem", (0, 0.210, -0.079), (0.009, 0.007, 0.032), f["rubber"], 0.003)
    for x in (-0.094, 0.094):
        for z in (-0.128, 0.012):
            cylinder("Control plate screw", (x, 0.176, z), UP, 0.012, 0.010, f["steel"], 8, rounded=False)
    box("Speaker trim", (0, 0.163, 0.129), (0.219, 0.026, 0.107), f["steel"], 0.012)
    for i in range(4):
        box("Speaker port", (0, 0.177, 0.091 + i * 0.024), (0.18 - abs(1.5 - i) * 0.013, 0.009, 0.013), f["rubber"], 0.004)
    for x in (-0.057, 0, 0.057):
        accent = box("Coral grip stripe", (x, 0.168, 0.055), (0.030, 0.010, 0.021), f["coral"], 0.004)
        accent.rotation_euler.z = 0.42
    for side in (-1, 1):
        for z in (-0.067, -0.017, 0.033):
            box("Teal side grip", (side * 0.159, 0.091, z), (0.026, 0.034, 0.035), f["teal"], 0.011)
    cylinder("Antenna collar", (-0.084, 0.095, -0.194), FORWARD, 0.039, 0.050, f["steel"], 16)
    cylinder("Rubber antenna", (-0.084, 0.103, -0.245), (0, 0.16, -1), 0.024, 0.085, f["graphite"], 16)
    cylinder("Teal antenna band", (-0.084, 0.106, -0.257), (0, 0.16, -1), 0.025, 0.021, f["teal"], 16)
    cylinder("Antenna cap", (-0.084, 0.110, -0.291), (0, 0.16, -1), 0.029, 0.025, f["steel"], 16)
    strap = [(-0.203 + cos(i * tau / 24) * 0.063, 0.023 + 0.057 * (1 + cos(i * tau / 24)) / 2,
              0.066 + sin(i * tau / 24) * 0.147) for i in range(24)]
    tube("Teal wrist loop", strap, [0.013] * len(strap), UP, f["teal"], sides=6, closed=True)
    tube_ring("Lanyard anchor", (-0.153, 0.073, -0.062), UP, 0.034, 0.009, f["steel"], 16)
    merge("StageRemote", list(bpy.context.scene.objects))
