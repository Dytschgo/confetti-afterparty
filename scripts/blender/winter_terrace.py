"""Winter Garden exterior. Each terrace is built facing inward in local +Z.

Reuse the hall's opaque materials, lighting and batches. Keep the apron low
enough to frame the chalets from the first-person path along the glass.
"""
from math import cos, pi, sin, tau
from random import Random

from mathutils import Vector


# Along, depth, width and height factor. The west gable lines up with
# the high arrival window and remains visible from the west aisle.
LODGES = (
    (8.70, -18.10, 3.30, .91),    # North
    (-1.30, -17.55, 3.95, 1.02),  # West
    (-4.90, -18.00, 3.18, .90),   # South
    (5.10, -18.25, 3.60, .97),    # East
)


def ring(x, z, radius, y, phase, sides, fringe=0.0):
    points = []
    for i in range(sides):
        angle = i * tau / sides + phase
        points.append(Vector((x + radius * cos(angle), y - fringe * (i % 2), z + radius * sin(angle))))
    return points


def band(hall, finish, bottom, top):
    n = len(bottom)
    faces = [(j, j + n, n + (j + 1) % n, (j + 1) % n) for j in range(n)]
    hall.add(finish, bottom + top, faces)


def fir(hall, rng, x, z, height, near):
    # Alternating low branch tips. Snow shares the edge of the shaded
    # underside so there is no second cone intersecting the first.
    start = -.16
    sides = 10 if near else 6
    hall.spar("iron", (x, -1.23, z), (x, start + height * .46, z), height * .045, 6)
    shadow = "foliage" if near else "far"
    lean = rng.uniform(-.24, .24)
    for tier in range(3):
        phase = rng.random() + tier * .29
        radius = height * (.221 - .045 * tier)
        base = start + height * (.145 + .222 * tier)
        cx = x + tier * lean * .4
        low = ring(cx, z, radius, base, phase, sides, .106 * radius)
        mid = ring(cx, z, radius * .73, base + height * .088, phase, sides, .15 * radius)
        peak = ring(cx, z, .033, base + height * .391, phase, sides)
        hall.add(shadow, low, [tuple(range(sides))])
        band(hall, shadow, low, mid)
        band(hall, "white" if near or tier == 2 else "far", mid, peak)
        hall.add("white", peak, [tuple(reversed(range(sides)))])


def island(hall, x, z, radius, y):
    bottom = ring(x, z, radius, -1.24, .27, 10)
    rim = ring(x, z, radius, y - .14, .27, 10)
    cap = ring(x, z, radius * .90, y, .27, 10)
    band(hall, "far", bottom, rim)
    band(hall, "white", rim, cap)
    hall.add("white", cap, [tuple(reversed(range(len(cap))))])


def lodge(hall, x, z, width, scale):
    y = 2.96 * scale
    top = y + width * .415
    depth = width * .69
    mid = z - depth * .5
    hall.slab("far", (x, -.47, mid), (width + .30, 1.46, depth + .35))
    hall.slab("white", (x, .30, mid), (width + .44, .13, depth + .46))
    hall.slab("panel", (x, (.365 + y) * .5, mid), (width, y - .365, depth))
    for offset in (0, -depth):
        face = z + offset
        corners = [(x - width * .5, y, face), (x + width * .5, y, face), (x, top + .068, face)]
        hall.add("iron", corners, [(0, 1, 2) if not offset else (2, 1, 0)])

    # Pitch both slopes, winding the snow and visible soffits in opposite directions.
    for side in (-1, 1):
        end = x + side * width * .57
        for finish, dy in (("iron", -.14), ("white", 0)):
            a = Vector((x, top + dy + .12, z + .33))
            b = Vector((end, y + dy - .07, z + .33))
            c, d = b - hall.Z * (depth + .66), a - hall.Z * (depth + .66)
            upper = finish == "white"
            hall.quad(finish, *((a, b, c, d) if (side == 1) == upper else (a, d, c, b)))
            if upper:
                lip = .14 * hall.Y
                edge = (a, a - lip, b - lip, b) if side == 1 else (a, b, b - lip, a - lip)
                hall.quad(finish, *edge)
                hall.slab("white", (end, b.y - .067, mid), (.094, .15, depth + .66))
        hall.slab("metal", (end, y - .24, mid), (.115, .11, depth + .7))
        hall.slab("iron", (x + side * width * .46, y * .5 + .17, z + .025), (.12, y - .34, .16))

    # Timber braces, brass trim and circular lantern in the gable.
    hall.slab("iron", (x, y - .043, z + .095), (width + .12, .095, .16))
    hall.slab("metal", (x, y - .041, z + .186), (width + .115, .046, .04))
    for side in (-1, 1):
        a = (x + side * width * .31, y - .49, z + .11)
        b = (x + side * width * .45, y - .093, z + .11)
        hall.spar("iron", a, b, .052, 5)
    cy = y + (top - y) * .37
    for finish, radius, thickness in (("metal", width * .109, .036), ("accent", width * .081, .067)):
        hall.spar(finish, (x, cy, z), (x, cy, z + thickness), radius, 12)

    # Lit panes appear from the side as the player passes the glass.
    for i in range(3):
        u = x + (i - 1) * width * .295
        front = z + .048
        hall.slab("iron", (u, y * .57, front), (width * .25, y * .55, .115))
        hall.slab("accent", (u, y * .57, front + .065), (width * .213, y * .49, .022))
        hall.slab("metal", (u, y * .57, front + .094), (.061, y * .5, .042))
        hall.slab("metal", (u, y * .68, front + .094), (width * .224, .056, .042))
        hall.slab("white", (u, y * .295, front + .073), (width * .281, .083, .245))
    for side in (-1, 1):
        for offset in (.25, .70):
            u = z - depth * offset
            hall.slab("iron", (x + side * width * .5, y * .55, u), (.076, y * .56, width * .222))
            hall.slab("accent", (x + side * (width * .5 + .045), y * .55, u), (.025, y * .44, width * .175))
    chimney = x + width * .29
    hall.slab("iron", (chimney, top - .11, z - depth * .64), (.32, width * .48, .37))
    hall.slab("white", (chimney, top - .11 + width * .24, z - depth * .64), (.46, .16, .49))


def terrace(hall, rng, site):
    # Mitred canal corners keep the four water surfaces from overlapping.
    d = 13.55
    hall.quad("far", (-d, -.18, -d), (d, -.18, -d), (21, -.18, -21), (-21, -.18, -21))
    for _ in range(29):
        x = rng.uniform(-13.5, 13.5)
        z = rng.uniform(-16.85, -13.64)
        w = rng.uniform(.11, .86)
        hall.quad("white", (x-w, -.16, z), (x+w, -.16, z), (x+w, -.16, z-.049), (x-w, -.16, z-.049))

    lodge(hall, *site)
    center, _, width, _ = site
    for i in range(11):
        x = (i - 5) * 2.42 + rng.uniform(-.3, .3)
        if abs(x - center) < width * .5 + 1.2:
            continue
        z = rng.uniform(-17.91, -17.10)
        height = rng.uniform(2.8, 5.3)
        island(hall, x, z, 1.08, .14 + i * .003)
        fir(hall, rng, x, z, height, True)
    for i in range(12):
        x = (i - 5.5) * 2.67 + rng.uniform(-.42, .42)
        z = rng.uniform(-22.2, -20.7)
        fir(hall, rng, x, z, rng.uniform(3.9, 7.4), False)

    # A low rail leaves the centre of each pane open from standing height.
    z = -13.86
    hall.slab("iron", (0, .22, z), (27.6, 1.12, .23))
    hall.slab("white", (0, .84, z), (27.65, .12, .32))
    for i in (-3, -2, -1, 1, 2, 3):
        x = i * 4.08 + .41
        hall.spar("iron", (x, .9, z), (x, 1.56, z), .071, 6)
        hall.spar("metal", (x, 1.53, z), (x, 1.62, z), .205, 6)
        hall.spar("accent", (x, 1.62, z), (x, 1.97, z), .143, 6, .176)
        hall.spar("iron", (x, 1.97, z), (x, 2.05, z), .243, 6)
        hall.spar("white", (x, 2.05, z), (x, 2.18, z), .252, 6, .055)


def snowbell(hall):
    rng = Random(215)
    for index, site in enumerate(LODGES):
        hall.basis(index * pi / 2)
        terrace(hall, rng, site)
    hall.basis()
