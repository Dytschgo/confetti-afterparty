"""First-person crew gloves in pickup-camera and Lobby Vac local space."""

from math import cos, radians, sin, tau

from mathutils import Matrix, Vector

from prop_mesh import material, merge, mesh, point
from service_props import tube


SIDES = 24
RIGHT = (1, 0, 0)
UP = (0, 1, 0)
BACK = (0, 0, 1)


def finishes():
    return {
        "canvas": material("Crew teal canvas", "296467", 0, 0.83),
        "hem": material("Crew teal bound hem", "204f52", 0, 0.87),
        "leather": material("Warm ivory glove leather", "e2c29b", 0, 0.68),
        "cuff": material("Ivory glove gauntlet", "bb8e63", 0, 0.77),
        "stitch": material("Glove topstitch", "855934", 0, 0.83),
    }


def shell(name, sections, across, finish, cloth_folds=None, soften=0):
    """Loft elliptical sections along their centers with a stable width axis."""
    centers = [Vector(center) for center, _, _ in sections]
    across = Vector(across)
    rings = []
    for index, (_, width, thickness) in enumerate(sections):
        before = centers[max(0, index - 1)]
        after = centers[min(len(centers) - 1, index + 1)]
        axis = (after - before).normalized()
        wide = (across - axis * across.dot(axis)).normalized()
        deep = axis.cross(wide)
        ring = []
        for j in range(SIDES):
            angle = j * tau / SIDES
            profile = 1.0
            if cloth_folds is not None:
                depth, direction = cloth_folds[index]
                # The fold runs round one side of the elbow and dies out on the other.
                profile += depth * max(0.0, cos(angle - direction)) ** 2
            ring.append(centers[index] + wide * width * cos(angle) * profile
                        + deep * thickness * sin(angle) * profile)
        rings.append(ring)

    # Chaikin refinement along the cloth only. Keep both end rings seated
    # and derive the stitched seam from the same refined canvas surface.
    for _ in range(soften):
        rounded = [rings[0]]
        for a, b in zip(rings, rings[1:]):
            for t in (0.25, 0.75):
                rounded.append([p.lerp(q, t) for p, q in zip(a, b)])
        rings = rounded + [rings[-1]]

    faces = [tuple(reversed(range(SIDES)))]
    for row in range(len(rings) - 1):
        start = row * SIDES
        for j in range(SIDES):
            k = (j + 1) % SIDES
            faces.append((start + j, start + k, start + k + SIDES, start + j + SIDES))
    faces.append(tuple(range((len(rings) - 1) * SIDES, len(rings) * SIDES)))
    obj = mesh(name, [vertex for ring in rings for vertex in ring], faces, finish, smooth=True)
    obj.data.polygons[0].use_smooth = False
    obj.data.polygons[-1].use_smooth = False
    return obj, rings


def sleeve(parts, centers, across, f):
    """Join a turned canvas hem and leather gauntlet around the wrist."""
    end, fold, wrist, hand = map(Vector, centers)
    axis = (hand - wrist).normalized()
    sleeve_mesh, _ = shell("Tapered canvas sleeve", [
        (end, 0.089, 0.073),
        (end.lerp(fold, 0.66), 0.084, 0.068),
        (fold, 0.075, 0.060),
        (fold.lerp(wrist, 0.52), 0.063, 0.054),
        (wrist - axis * 0.025, 0.061, 0.050),
        (wrist, 0.058, 0.048),
    ], across, f["canvas"])
    hem, _ = shell("Bound canvas hem", [
        (wrist - axis * 0.028, 0.060, 0.050),
        (wrist - axis * 0.020, 0.064, 0.054),
        (wrist - axis * 0.006, 0.064, 0.053),
        (wrist + axis * 0.002, 0.058, 0.048),
    ], across, f["hem"])
    cuff, rings = shell("Rolled leather gauntlet", [
        (wrist - axis * 0.010, 0.055, 0.045),
        (wrist + axis * 0.003, 0.059, 0.049),
        (wrist + axis * 0.018, 0.057, 0.046),
        (wrist + axis * 0.032, 0.051, 0.041),
        (hand, 0.045, 0.034),
    ], across, f["cuff"])
    seam = tube("Gauntlet stitching", rings[2], [0.0018] * SIDES, axis, f["stitch"], sides=5, closed=True)
    parts.extend([sleeve_mesh, hem, cuff, seam])


def crew_pickup():
    f = finishes()
    parts = []
    sleeve(parts, [
        (0.565, -0.486, -0.264), (0.459, -0.402, -0.528),
        (0.389, -0.350, -0.689), (0.371, -0.335, -0.737),
    ], RIGHT, f)
    palm, rings = shell("Padded pickup palm", [
        ((0.373, -0.338, -0.720), 0.042, 0.032),
        ((0.363, -0.326, -0.748), 0.051, 0.037),
        ((0.352, -0.314, -0.776), 0.063, 0.045),
        ((0.352, -0.313, -0.808), 0.062, 0.038),
        ((0.351, -0.318, -0.828), 0.055, 0.028),
    ], RIGHT, f["leather"])
    parts.append(palm)

    # The index leads the reach. The ring and little fingers curl down sooner.
    fingers = [
        ("Index", 0.309, -0.928, 0.016, -0.008, 0.000),
        ("Middle", 0.338, -0.937, 0.017, -0.002, 0.002),
        ("Ring", 0.368, -0.924, 0.016, 0.003, 0.006),
        ("Little", 0.395, -0.895, 0.014, 0.008, 0.012),
    ]
    for name, x, tip_z, radius, spread, curl in fingers:
        parts.append(tube(name + " pickup finger", [
            (x, -0.315, -0.805),
            (x, -0.310, -0.827),
            (x + spread * 0.5, -0.313, tip_z + 0.066),
            (x + spread, -0.326 - curl * 0.5, tip_z + 0.039),
            (x + spread, -0.348 - curl, tip_z + 0.016),
            (x + spread, -0.367 - curl, tip_z + 0.016),
            (x + spread, -0.372 - curl, tip_z + 0.020),
        ], [radius, radius * 1.04, radius, radius * 0.94, radius * 0.82, radius * 0.65, radius * 0.33],
            RIGHT, f["leather"], sides=12))
    parts.append(tube("Opposed pickup thumb", [
        (0.321, -0.334, -0.748), (0.299, -0.335, -0.767),
        (0.281, -0.337, -0.792), (0.274, -0.346, -0.819),
        (0.274, -0.357, -0.843), (0.280, -0.369, -0.853),
        (0.284, -0.373, -0.855),
    ], [0.026, 0.024, 0.022, 0.018, 0.016, 0.013, 0.006], UP, f["leather"], sides=12))
    for columns in ((15, 16, 16, 15), (21, 20, 20, 21)):
        stitch_path = [ring[column] for ring, column in zip(rings[1:], columns)]
        parts.append(tube("Pickup back-of-hand stitching", stitch_path, [0.002] * 4, UP, f["stitch"], sides=6))
    # Keep the heel and first knuckle sewn to the glove. Beyond the knuckle,
    # each digit opens on its own axis and curls back toward the thumb pad.
    # Map local vertex positions rather than depending on Blender join order.
    digits = {}
    for part in parts:
        if "pickup finger" not in part.name and "pickup thumb" not in part.name:
            continue
        for vertex in part.data.vertices:
            digits[tuple(vertex.co)] = (part.name.split()[0], vertex.index // 12)
    glove = merge("CrewPickup", parts)
    glove.shape_key_add(name="Basis")
    for name, opened in (("Spread", True), ("Pinch", False)):
        key = glove.shape_key_add(name=name, from_mix=False)
        for vertex in glove.data.vertices:
            entry = digits.get(tuple(vertex.co))
            if not entry:
                continue
            digit, segment = entry
            if digit == "Opposed":
                pivot = point((0.299, -0.335, -0.767))
                splay, bend = (20, 14) if opened else (-22, -12)
            else:
                i = ("Index", "Middle", "Ring", "Little").index(digit)
                pivot = point((fingers[i][1], -0.310, -0.827))
                splay = (13, 5, -4, -15)[i] if opened else (0, 3, 5, 7)[i]
                bend = (23, 21, 17, 13)[i] if opened else (-23, -26, -29, -32)[i]
            weight = (0, 0, 0.60, 0.87, 1, 1, 1)[segment]
            rotation = Matrix.Rotation(radians(splay * weight), 3, 'Z') @ Matrix.Rotation(
                radians(bend * weight), 3, 'X')
            key.data[vertex.index].co = pivot + rotation @ (vertex.co - pivot)
    return glove


def _grip_digits(parts, f):
    """Overhand right grip. The near end (+Z) is the index/thumb side."""
    # Match the 43 mm handle in service_props. Keep a compressed inner pad
    # against the bar and shape the OUTSIDE over each individual knuckle.
    # The width steps down toward the tip, with a break at each flexion.
    for name, z, width, knuckle, end, bias in [
        ("Index", 0.176, 0.0153, 0.0060, 215, 0.003),
        ("Middle", 0.144, 0.0160, 0.0080, 232, 0.001),
        ("Ring", 0.112, 0.0148, 0.0040, 226, -0.001),
        ("Little", 0.084, 0.0124, 0.0010, 202, -0.002),
    ]:
        centers, sizes = [], []
        for angle, mass, lift, splay in [
            (-12, 1.16, 0.009, -0.8), (14, 1.14, 0.007, -0.5),
            (40, 1.03, 0.004, 0.0), (63, 1.00, 0.001, 0.5),
            (83, 1.05, knuckle, 1.0), (96, 1.00, knuckle*0.60, 1.0),
            (113, 0.92, 0.001, 1.0), (133, 0.96, 0.002, 0.7),
            (148, 0.93, 0.001, 0.5), (166, 0.82, 0.001, 0.0),
            (181, 0.83, 0.001, -0.5), (end-11, 0.74, 0.002, -0.7),
            (end-4, 0.53, 0.004, -0.8), (end, 0.23, 0.007, -0.9),
        ]:
            t = radians(angle)
            depth = z + splay*bias
            handle_y = 0.651 + (depth - 0.075) * (0.003 / 0.109)
            r = 0.043 + width * mass + lift
            centers.append((0.075 + r*cos(t), handle_y + r*sin(t), depth))
            sizes.append(width*mass)
        finger = tube(name + " saddle finger", centers, sizes, BACK, f["leather"], sides=12)
        # Tangent cross BACK points away from the handle. Sew a darker,
        # non-slip palm into the inward half, with an ochre welt at the edge.
        finger.data.materials.append(f["hem"])
        finger.data.materials.append(f["stitch"])
        for face in finger.data.polygons[:-2]:
            side = face.index % 12
            face.material_index = 1 if 3 <= side <= 7 else 2 if side in (2, 8) else 0
        parts.append(finger)

    # The thumb crosses the *near* bend of the handle. Give the thenar pad
    # a separate dark gusset so the thumb reads against pale enamel as well
    # as black lacquer. Neither the web nor the tip rides on the index.
    web, _ = shell("Thumb saddle", [
        ((0.180, 0.634, 0.215), 0.028, 0.019),
        ((0.153, 0.650, 0.219), 0.038, 0.030),
        ((0.138, 0.668, 0.211), 0.035, 0.028),
        ((0.122, 0.687, 0.202), 0.022, 0.016),
        ((0.104, 0.696, 0.197), 0.010, 0.010),
    ], BACK, f["hem"], soften=1)
    parts.append(web)
    parts.append(tube("Opposed grip thumb", [
        (0.182, 0.636, 0.215), (0.155, 0.643, 0.233),
        (0.135, 0.658, 0.238), (0.113, 0.675, 0.236),
        (0.091, 0.683, 0.237), (0.072, 0.685, 0.238),
        (0.052, 0.681, 0.236), (0.039, 0.673, 0.230),
        (0.031, 0.665, 0.223), (0.027, 0.658, 0.215),
        (0.026, 0.654, 0.210),
    ], [0.023, 0.026, 0.023, 0.020, 0.017, 0.018, 0.017, 0.015, 0.013, 0.010, 0.005],
        UP, f["leather"], sides=14))


def vacuum_grip():
    f = finishes()
    parts = []
    # Bend the forearm back toward the player. The upper arm carries the sleeve
    # past the bottom of the gameplay frame even at the sweep extremes.
    wrist = Vector((0.218, 0.603, 0.248))
    palm_heel = Vector((0.184, 0.637, 0.204))
    axis = (palm_heel - wrist).normalized()
    canvas, rings = shell("Bent canvas forearm", [
        ((-0.165, 0.034, 0.920), 0.084, 0.075),
        ((-0.154, 0.131, 0.867), 0.081, 0.073),
        ((-0.092, 0.218, 0.802), 0.079, 0.071),
        ((-0.007, 0.267, 0.739), 0.078, 0.067),
        ((0.070, 0.319, 0.673), 0.073, 0.063),
        ((0.098, 0.348, 0.643), 0.074, 0.064),
        ((0.123, 0.372, 0.612), 0.071, 0.061),
        ((0.153, 0.399, 0.570), 0.073, 0.061),
        ((0.184, 0.431, 0.524), 0.070, 0.060),
        ((0.212, 0.474, 0.460), 0.065, 0.055),
        ((0.230, 0.516, 0.397), 0.061, 0.051),
        ((0.233, 0.535, 0.365), 0.068, 0.056),
        ((0.233, 0.543, 0.352), 0.056, 0.046),
        ((0.232, 0.550, 0.339), 0.062, 0.050),
        ((0.230, 0.559, 0.316), 0.067, 0.054),
        ((0.229, 0.566, 0.301), 0.054, 0.044),
        (wrist - axis * 0.018, 0.054, 0.045),
        (wrist, 0.052, 0.043),
    ], BACK, f["canvas"], cloth_folds=[
        (0.0, 0.0), (0.0, 0.0), (0.0, 0.0), (0.06, -0.85),
        (-0.085, -1.08), (0.09, -1.23), (-0.08, -1.40), (0.07, -1.55),
        (-0.05, -1.75), (0.0, 0.0), (-0.05, -1.95), (0.09, -1.68),
        (-0.11, -1.46), (0.03, -1.84), (0.10, -2.35), (-0.06, -2.42),
        (0.0, 0.0), (0.0, 0.0),
    ], soften=2)
    seam_path = [ring[15] for ring in rings]
    canvas_seam = tube("Flat-felled canvas seam", seam_path, [0.0015] * len(seam_path), UP, f["hem"], sides=5)
    hem, _ = shell("Bound canvas hem", [
        (wrist - axis * 0.033, 0.054, 0.046),
        (wrist - axis * 0.027, 0.063, 0.053),
        (wrist - axis * 0.014, 0.062, 0.052),
        (wrist + axis * 0.002, 0.054, 0.043),
    ], BACK, f["hem"])
    cuff, roll = shell("Creased leather cuff", [
        (wrist - axis * 0.015, 0.056, 0.046),
        (wrist - axis * 0.009, 0.062, 0.055),
        (wrist + axis * 0.001, 0.062, 0.054),
        (wrist + axis * 0.010, 0.057, 0.049),
        (wrist + axis * 0.026, 0.054, 0.043),
        (wrist + axis * 0.033, 0.052, 0.041),
        (palm_heel, 0.043, 0.032),
    ], BACK, f["cuff"])
    piping = tube("Gauntlet piping", roll[2], [0.0035] * SIDES, axis, f["leather"], sides=8, closed=True)
    seam = tube("Gauntlet welt", roll[4], [0.0026] * SIDES, axis, f["stitch"], sides=6, closed=True)
    parts.extend([canvas, canvas_seam, hem, cuff, piping, seam])
    palm, rings = shell("Padded grip palm", [
        ((0.199, 0.622, 0.222), 0.042, 0.031),
        ((0.186, 0.640, 0.191), 0.055, 0.036),
        ((0.159, 0.654, 0.154), 0.062, 0.037),
        ((0.142, 0.669, 0.133), 0.054, 0.033),
        ((0.131, 0.684, 0.129), 0.049, 0.024),
    ], BACK, f["leather"])
    parts.append(palm)
    stitch_path = [ring[column] for ring, column in zip(rings[1:], (5, 4, 4, 5))]
    parts.append(tube("Grip back-of-hand stitching", stitch_path, [0.0018] * 4, UP, f["stitch"], sides=6))

    _grip_digits(parts, f)
    grip = merge("VacuumGrip", parts)
    grip.shape_key_add(name="Basis")
    brace = grip.shape_key_add(name="Brace", from_mix=False)
    # Forearm takes the changing load. Both the glove and handle stay seated.
    for vertex in grip.data.vertices:
        distance = -vertex.co.y
        if 0.30 < distance < 0.80:
            load = sin((distance - 0.30) * tau) ** 2
            brace.data[vertex.index].co += point((0.054, 0.019, -0.012)) * load
    return grip
