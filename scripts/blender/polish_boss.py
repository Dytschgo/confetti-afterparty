"""The Proprietor's legs, elbows and sword, and the mountains behind his arena.

    blender -b --factory-startup -noaudio --python-exit-code 1 -P scripts/blender/polish_boss.py -- [--only limbs,sword,mountains]

Writes next to his other assets in game/factory/boss/assets/:
    proprietor_limbs.glb  Thigh, Shin, Knee, Boot (right), Thigh_L, Boot_L, Elbow
    proprietor_sword.glb  MinuteHand: width X, point +Z at 3.75 m, grip origin
    boss_mountains.glb    RidgeA, RidgeB: one unit high, snow in vertex colour

Same space and PR_* materials as proprietor.py. A limb runs along +Y from the
upper joint to the lower one with +Z to the front and +X to the outside; it is
modelled three units long and its node carries the 1/3 that makes it the one
unit the game stretches. At every bend the two rims stay inside the joint's
ball, so no pose opens a gap.
"""
import random
import sys
from math import asin, atan2, cos, exp, hypot, pi, sin, sqrt, tau
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
import bpy
import proprietor as P
from mathutils import Matrix, Vector
from proprietor import Mesh, Pchip, V, catmull, lerp

LONG = 3.0
SEGS = 24


def finish(mesh, name, sharp, long=False, handed=False):
    """`handed` parts get a mirrored twin, Name_L. Flipping them in the game
    would turn their normals inside out."""
    if handed:
        twin = Mesh()
        twin.v = [(-x, y, z) for x, y, z in mesh.v]
        twin.f, twin.m, twin.flat, twin.names = mesh.f, mesh.m, mesh.flat, mesh.names
        finish(twin, name + "_L", sharp, long)
    ob = mesh.to_object(name, sharp=sharp)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    if long:
        ob.scale = (1, 1, 1 / LONG)
    return ob


def tri(x):
    """A zigzag from -1 to 1 with period 1."""
    x = x % 1.0
    return 4 * abs(x - 0.5) - 1


def band(M, y, at, width, proud, mat, segs=SEGS, arc=(0, tau)):
    """A rounded strap that follows the limb: at(a, y) is the point on it."""
    rows = []
    closed = arc[1] - arc[0] > tau - 0.01
    n = segs if closed else segs + 1
    for dy, dr in ((-0.5, -0.02), (-0.4, 1.0), (0.4, 1.0), (0.5, -0.02)):
        row = []
        for i in range(n):
            a = lerp(arc[0], arc[1], i / segs)
            p = at(a, y + dy * width)
            out = V(sin(a), 0, cos(a))
            row.append(p + out * proud * dr)
        rows.append(row)
    M.grid(rows, mat, closed=closed)


def cop(M, radius, reach, points, flute, lip, mat, rim_mat):
    """A fluted shell over the front (+Z) of a ball, its edge drawn to points."""
    n = 32
    rows = []

    def edge(a):
        return reach[0] + (reach[1] - reach[0]) * abs(cos(a * points / 2)) ** 3

    def at(a, f, r):
        t = edge(a) * f
        return V(sin(t) * sin(a) * r, sin(t) * cos(a) * r, cos(t) * r)

    for f in (0.17, 0.45, 0.86):
        rows.append([at(tau * i / n, f, radius + flute * f * (1 if i % 2 else -0.5)) for i in range(n)])
    M.grid(rows, mat, closed=True)
    rim = [[at(tau * i / n, f, radius + d) for i in range(n)]
           for f, d in ((0.85, -0.03), (0.88, lip), (0.97, lip), (0.99, -0.07))]
    M.grid(rim, rim_mat, closed=True)
    # The boss in the middle, stepped like the buttons on his waistcoat.
    M.lathe([(0.21, radius - 0.06), (0.21, radius + 0.035), (0.175, radius + 0.06), (0.15, radius + 0.045),
             (0.12, radius + 0.095), (0.05, radius + 0.125)], 14, rim_mat, axis="z", cap=True)


def side_gear(M, x, radius, mat, hub_mat, teeth=12):
    """A cog on the hinge pin, facing out along X."""
    s = 1 if x > 0 else -1
    ring = []
    for k in range(teeth):
        for frac, r in ((0.0, 0.84), (0.2, 0.84), (0.32, 1.0), (0.62, 1.0), (0.74, 0.84)):
            a = tau * (k + frac) / teeth
            ring.append((cos(a) * r * radius, sin(a) * r * radius))
    rows = [[(x + s * d, u * k, v * k) for u, v in ring] for d, k in
            ((-0.09, 0.97), (0.05, 1.0), (0.08, 0.96), (0.08, 0.35))]
    M.grid(rows, mat, closed=True, flat=True)
    prof = ((0.40, 0.07), (0.38, 0.11), (0.2, 0.12), (0.15, 0.16))
    rows = [[(x + s * d, cos(a) * radius * k, sin(a) * radius * k) for a in (tau * i / 12 for i in range(12))]
            for k, d in prof]
    M.grid(rows, hub_mat, closed=True)
    M.fan_cap(rows[-1], (x + s * 0.167, 0, 0), hub_mat)


def ball(M, r, mat, squash=1.0):
    rows = [[(r * cos(b) * sin(a) * squash, r * sin(b), r * cos(b) * cos(a)) for a in (tau * i / 18 for i in range(18))]
            for b in (lerp(-pi / 2 + 0.05, pi / 2 - 0.05, j / 8) for j in range(9))]
    M.grid(rows, mat, closed=True)


# --- the leg ----------------------------------------------------------------

def build_thigh():
    """Evening trousers: a pressed crease, soft folds behind the knee, a braid
    down the outside and a gilt garter where the clockwork begins."""
    M = Mesh()
    r_of = Pchip([(-1.5, 0.66), (-1.1, 0.74), (-0.5, 0.75), (0.3, 0.68), (0.95, 0.60), (1.3, 0.58)])

    def at(a, y):
        front = max(0.0, cos(a))
        r = r_of(y)
        r += 0.045 * exp(-((atan2(sin(a), cos(a)) / 0.16) ** 2)) * min(1.0, (1.45 - y))
        # Cloth gathers above the garter and at the seat, deepest at the back.
        slack = exp(-((y - 0.62) / 0.26) ** 2) + 0.55 * exp(-((y + 0.95) / 0.3) ** 2)
        r += 0.034 * slack * sin(14 * y + 2.2 * sin(a)) * (1 - 0.65 * front)
        return V(sin(a) * r, y, cos(a) * r * 1.04)

    def rim(a, y):
        # The knee end is cut back behind, to leave the calf its room.
        back = max(0.0, -cos(a)) ** 1.5
        p = at(a, y)
        p.y -= 0.34 * back * max(0.0, min(1.0, (y - 0.4) / 0.6))
        return p

    angles = [tau * i / SEGS for i in range(SEGS)]
    rows = []
    for k in range(3):  # closed over the hip, whichever way he folds
        b = pi / 2 * (1 - k / 3)
        rows.append([V(p.x * cos(b), -1.5 - 0.42 * sin(b), p.z * cos(b)) for p in (at(a, -1.5) for a in angles)])
    ys = [lerp(-1.5, 1.16, j / 17) for j in range(18)]
    rows += [[rim(a, y) for a in angles] for y in ys]
    M.grid(rows, "PR_Black", closed=True)
    # Closed under the garter, down to a core that ends inside the knee.
    lip = [[(lambda p: V(p.x * k, p.y + d, p.z * k))(rim(a, 1.16)) for a in angles] for k, d in ((1.0, 0.0), (0.72, 0.02))]
    core = [[V(sin(a) * 0.43, y, cos(a) * 0.43) for a in angles] for y in (0.80, 1.5)]
    M.grid(lip, "PR_Black", closed=True)
    M.grid(core, "PR_Black", closed=True)
    band(M, 0.99, rim, 0.075, 0.055, "PR_Brass")
    band(M, 1.13, rim, 0.13, 0.085, "PR_Brass")
    # The braid: a raised ribbon between two cords.
    ys = [lerp(-1.42, 0.95, j / 12) for j in range(13)]
    rows = []
    for da, lift in ((-0.15, 0.0), (-0.13, 0.03), (0.13, 0.03), (0.15, 0.0)):
        rows.append([at(pi / 2 + da, y) + V(lift) for y in ys])
    M.grid(rows, "PR_Brass")
    for da in (-0.26, 0.26):
        M.tube([at(pi / 2 + da, y) + V(0.008) for y in ys], 0.024, "PR_Brass", sides=4)
    M.tube([at(-pi / 2, y) - V(0.004) for y in ys], 0.03, "PR_Brass", sides=4)
    return finish(M, "Thigh", 38, True, True)


def build_knee():
    M = Mesh()
    ball(M, 0.58, "PR_Bronze")
    # Lames across the ball: what shows above and below the cop when he kneels.
    for tilt in (-1.32, -0.95, 0.95, 1.32):
        rows = []
        for db, r in ((-0.13, 0.585), (-0.11, 0.625), (0.10, 0.640), (0.13, 0.585)):
            b = tilt + db * (1 if tilt > 0 else -1)
            rows.append([V(sin(a) * r * 0.86, sin(b) * cos(a) * r, cos(b) * cos(a) * r)
                         for a in (lerp(-1.15, 1.15, i / 8) for i in range(9))])
        M.grid(rows, "PR_Bronze")
    cop(M, 0.69, (0.66, 0.98), 2, 0.035, 0.035, "PR_Gold", "PR_Gold")
    for x in (-0.57, 0.57):
        side_gear(M, x, 0.45, "PR_Bronze", "PR_Gold")
    return finish(M, "Knee", 32)


def build_shin():
    """A buttoned gaiter behind, a keeled gilt greave in front."""
    M = Mesh()
    r_of = Pchip([(-1.3, 0.50), (-1.05, 0.53), (-0.55, 0.555), (0.1, 0.47), (0.7, 0.365), (1.22, 0.335)])

    def at(a, y):
        r = r_of(y)
        calf = 0.07 * exp(-((y + 0.5) / 0.5) ** 2) * max(0.0, -cos(a))
        return V(sin(a) * r * 0.94, y, cos(a) * (r + calf))

    def cut(a, y):
        p = at(a, y)
        back = max(0.0, -cos(a)) ** 1.5
        p.y += 0.34 * back * max(0.0, min(1.0, (-0.5 - y) / 0.6))
        p.y -= 0.10 * cos(a) ** 2 * max(0.0, min(1.0, (y - 0.7) / 0.5))
        return p

    angles = [tau * i / SEGS for i in range(SEGS)]
    ys = [lerp(-1.2, 1.24, j / 9) for j in range(10)]
    M.grid([[cut(a, y) for a in angles] for y in ys], "PR_Black", closed=True)
    for y, d in ((-1.2, -0.02), (1.24, 0.02)):
        M.grid([[(lambda p: V(p.x * k, p.y + d * (k < 1), p.z * k))(cut(a, y)) for a in angles] for k in (1.0, 0.6)],
               "PR_Black", closed=True)
    for r, y0, y1 in ((0.42, -1.5, -0.8), (0.25, 1.0, 1.5)):
        M.grid([[V(sin(a) * r, y, cos(a) * r) for a in angles] for y in (y0, y1)], "PR_Black", closed=True)

    # The greave stands off the leg and comes to a keel down the front.
    half = 1.28

    def plate(u, y, off):
        a = u * half
        p = cut(a, y)
        n = V(sin(a), 0, cos(a))
        keel = 0.10 * (1 - abs(u)) ** 1.6
        return p + n * (0.055 + off) + V(0, 0, keel)

    def ends(u):
        # Peaked at the knee, swallow-tailed over the boot.
        return -1.24 - 0.13 * (1 - abs(u)) ** 1.3, 1.10 + 0.12 * (1 - abs(u))

    us = [lerp(-1, 1, i / 14) for i in range(15)]
    fs = [j / 9 for j in range(10)]
    outer = [[plate(u, lerp(*ends(u), f), 0.0) for u in us] for f in fs]
    inner = [[plate(u, lerp(*ends(u), f), -0.05) for u in us] for f in fs]
    M.grid(outer, "PR_Gold")
    for a, b in ((outer[0], inner[0]), (outer[-1], inner[-1]), ([r[0] for r in outer], [r[0] for r in inner]),
                 ([r[-1] for r in outer], [r[-1] for r in inner])):
        M.grid([a, b], "PR_Gold", flat=True)
    # A rolled border, then the engraving: a sunrise over falling chevrons.
    border = [plate(u, ends(u)[0], 0.0) for u in us] + [plate(1, lerp(*ends(1), f), 0.0) for f in fs[1:]]
    border += [plate(u, ends(u)[1], 0.0) for u in reversed(us[:-1])] + [plate(-1, lerp(*ends(-1), f), 0.0) for f in reversed(fs[1:-1])]
    M.tube(border + [border[0]], 0.034, "PR_Bronze", sides=4, closed_ends=False)

    def line(a, b, r=0.02):
        M.tube([plate(lerp(a[0], b[0], k / 3), lerp(a[1], b[1], k / 3), 0.002) for k in range(4)], r, "PR_Bronze",
               sides=4, taper=lambda t: 1.0 - 0.55 * t, closed_ends=False)

    for k in range(7):
        a = lerp(-1.25, 1.25, k / 6)
        line((0.18 * sin(a), -0.62 - 0.12 * cos(a)), (0.74 * sin(a), -0.62 - 0.43 * cos(a)))
    M.tube([plate(0.80 * sin(a), -0.62 + 0.04 * cos(a), 0.0) for a in (lerp(-pi / 2, pi / 2, k / 8) for k in range(9))],
           0.024, "PR_Bronze", sides=4)
    for k in range(5):
        y = -0.36 + 0.27 * k
        for s in (-1, 1):
            line((0.0, y + 0.16), (0.70 * s, y - 0.04), 0.024)
    # Two straps hold it on, each with a stud on the outside.
    for y in (-0.72, 0.52):
        band(M, y, cut, 0.12, 0.04, "PR_Bronze", 10, (half - 0.1, tau - half + 0.1))
        for a in (pi / 2 + 0.12, -pi / 2 - 0.12):
            M.dome(cut(a, y) + V(sin(a), 0, cos(a)) * 0.035, (sin(a), 0, cos(a)), 0.065, 0.05, "PR_Gold", 8, 2)
    return finish(M, "Shin", 34, True)


def build_boot():
    """Seen from his own side: +Y up, +Z to the toe, the buckle at -X."""
    M = Mesh()
    ground = -0.37
    wide = Pchip([(-0.50, 0.20), (-0.44, 0.30), (-0.25, 0.375), (0.05, 0.36), (0.40, 0.37), (0.75, 0.42), (1.02, 0.36),
                  (1.22, 0.20), (1.30, 0.06)])
    top = Pchip([(-0.50, -0.06), (-0.44, 0.06), (-0.25, 0.13), (0.05, 0.14), (0.32, 0.15), (0.55, 0.06), (0.85, -0.05),
                 (1.12, -0.13), (1.30, -0.21)])
    sole = Pchip([(-0.5, -0.20), (0.0, -0.20), (0.5, -0.235), (1.3, -0.235)])
    zs = [-0.50, -0.475, -0.42, -0.25, -0.05, 0.2, 0.38, 0.55, 0.75, 0.90, 1.05, 1.18, 1.25, 1.285, 1.30]

    def section(z, grow=0.0):
        w, h, y0 = wide(z) + grow, top(z) + grow, sole(z)
        row = []
        for i in range(13):
            a = pi * i / 12
            c, s = cos(a), sin(a)
            row.append(V(w * P.sgnpow(c, 0.62), y0 + (h - y0) * s ** 0.72, z))
        return row

    def shell(some, mat, grow=0.0):
        rows = [section(z, grow) for z in some]
        M.grid(rows, mat)
        for r in (rows[0], rows[-1]):
            M.fan_cap(r, sum(r, V(0)) / len(r), mat)

    shell([z for z in zs if z <= 0.9], "PR_Black")
    # The gilt toe cap, stepped, with a ridge to the point.
    shell([z for z in zs if z >= 0.75], "PR_Gold", 0.022)
    shell([0.72, 0.735, 0.785, 0.80], "PR_Gold", 0.05)

    def slab(y0, y1, z0, z1, grow, mat):
        pts = [z for z in zs if z0 < z < z1]
        pts = [z0] + pts + [z1]
        ring = [(wide(z) + grow, z) for z in pts] + [(-wide(z) - grow, z) for z in reversed(pts)]
        rows = [[(x * k, y, z) for x, z in ring] for y, k in ((y0, 0.95), (y0 + 0.02, 1.0), (y1 - 0.02, 1.0), (y1, 0.96))]
        M.grid(rows, mat, closed=True)
        for r in (rows[0], rows[-1]):
            M.fan_cap(r, (0, r[0][1], (z0 + z1) / 2), mat)

    slab(-0.275, -0.195, -0.5, 1.30, 0.045, "PR_Gold")  # welt
    slab(-0.35, -0.265, 0.24, 1.29, 0.03, "PR_Iron")
    slab(ground, -0.265, -0.5, 0.06, 0.03, "PR_Iron")
    # Ankle: a ball the greave turns on, in a gilt collar.
    rows = [[V(0.37 * cos(b) * sin(a), 0.37 * sin(b), 0.37 * cos(b) * cos(a)) for a in (tau * i / 18 for i in range(18))]
            for b in (lerp(-0.2, pi / 2 - 0.04, j / 5) for j in range(6))]
    M.grid(rows, "PR_Iron", closed=True)
    M.torus((0, 0.09, 0.0), V(1), V(0, 0, 1), 0.375, 0.05, "PR_Gold", 22, 6)
    # Strap over the instep, and the buckle.
    strap = [[p + V(0, 0, dz) for p in section(0.47 + dz, g)] for dz, g in ((-0.075, 0.0), (-0.07, 0.035), (0.07, 0.035), (0.075, 0.0))]
    M.grid(strap, "PR_Iron")
    c = section(0.47, 0.05)[10]
    n = V(-0.86, 0.5, 0.1).normalized()
    u = V(0, 0, 1)
    v = n.cross(u).normalized()
    u = v.cross(n)
    for e, d, half in ((u, 0.12, v), (v, 0.10, u)):
        for s in (-1, 1):
            M.box(c + e * d * s, (e, half, n), (0.022, 0.13, 0.03), "PR_Gold")
    M.box(c + n * 0.012, (u, v, n), (0.10, 0.018, 0.02), "PR_Gold")
    # Heel plate with a spur that is only a rivet.
    M.dome((0, -0.06, -0.49), (0, 0.12, -1), 0.10, 0.07, "PR_Gold", 12, 3)
    return finish(M, "Boot", 36, handed=True)


def build_elbow():
    M = Mesh()
    ball(M, 0.50, "PR_Black")
    cop(M, 0.525, (0.86, 1.18), 2, 0.035, 0.03, "PR_Gold", "PR_Bronze")
    for x in (-0.49, 0.49):
        side_gear(M, x, 0.30, "PR_Bronze", "PR_Gold", 10)
    return finish(M, "Elbow", 32)


def build_limbs():
    for part in (build_thigh, build_knee, build_shin, build_boot, build_elbow):
        ob = part()
        ob.data.calc_loop_triangles()
        print("PART", ob.name, len(ob.data.loop_triangles))
    return "proprietor_limbs"


# --- the sword --------------------------------------------------------------

def build_sword():
    P.make_material("PR_Blade", "FFCC66", 0.75, 0.26)
    M = Mesh()
    leaf = Pchip([(0.80, 0.15), (0.95, 0.14), (1.30, 0.225), (2.50, 0.17), (2.80, 0.115), (2.93, 0.105)])
    head = Pchip([(2.93, 0.105), (2.985, 0.36), (3.04, 0.352), (3.22, 0.27), (3.50, 0.13), (3.75, 0.0)])

    def section(z, w, thick, sunk):
        """Edge, bevel, sunk panel and spine; closed all the way round."""
        spine = min(0.030, w * 0.3)
        half = [(w, 0.0), (w * 0.50 + 0.004, thick * 0.72), (w * 0.46, thick * 0.72 - sunk),
                (spine + 0.006, thick * 0.68 - sunk), (spine, thick * 0.9), (0.0, thick)]
        upper = half + [(-x, y) for x, y in reversed(half[:-1])]
        ring = upper + [(x, -y) for x, y in reversed(upper[1:-1])]
        return [(x, y, z) for x, y in ring]

    n = len(section(1.0, 0.2, 0.05, 0.01))
    panels = {2, 7, 12, 17}

    def barb(z, w, thick, _sunk):
        """The arrowhead: two hollow-ground faces either side of a cut line."""
        half = [(w, 0.0), (w * 0.62, thick * 0.30), (w * 0.24 + 0.002, thick * 0.80), (w * 0.17 + 0.001, thick * 0.74),
                (w * 0.13, thick), (0.0, thick)]
        upper = half + [(-x, y) for x, y in reversed(half[:-1])]
        return [(x, y, z) for x, y in upper + [(x, -y) for x, y in reversed(upper[1:-1])]]

    def body(zs, width, thick, sunk, dark, section=section):
        rows = [section(z, max(width(z), 0.0015), thick(z), sunk(z)) for z in zs]
        M.grid(rows, "PR_Blade", closed=True,
               mat_fn=lambda i, j: "PR_Iron" if i in panels and dark[0] <= zs[j] and zs[j + 1] <= dark[1] else "PR_Blade")
        for r in (rows[0], rows[-1]):
            M.fan_cap(r, sum((Vector(p) for p in r), V(0)) / n, "PR_Blade")

    fade = lambda z, a, b: max(0.0, min(1.0, (z - a) / 0.05, (b - z) / 0.05))
    zs = sorted([0.80, 0.86, 0.92, 0.98, 1.02, 1.07, 2.74, 2.79, 2.86, 2.93, 2.97] + [lerp(1.12, 2.70, k / 9) for k in range(10)])
    body(zs, leaf, lambda z: 0.048, lambda z: 0.014 * fade(z, 1.02, 2.79), (1.02, 2.79))
    zs = [2.93, 2.96, 2.985, 3.01, 3.04, 3.13, 3.22, 3.36, 3.50, 3.58, 3.67, 3.75]
    body(zs, head, lambda z: lerp(0.078, 0.004, max(0.0, (z - 3.10) / 0.65)) * min(1.0, 0.6 + (z - 2.93) * 6), lambda z: 0.0, (3.04, 3.58), barb)
    # The minute track: strokes across the enamel, every fifth one a long bar.
    for k in range(16):
        z = 1.12 + k * 0.105
        hour = k % 5 == 0
        w = leaf(z) * 0.46
        inner = 0.030 if hour else lerp(w, 0.030, 0.42)
        bar = 0.011 if hour else 0.0045
        for sx in (-1, 1):
            for sy in (-1, 1):
                M.box((sx * (w + inner) / 2, sy * 0.0225, z), (V(1), V(0, 1), V(0, 0, 1)), ((w - inner) / 2, 0.006, bar), "PR_Blade")
    # The eye, pierced right through, with a dark lining.
    ring = [(0.142, -0.030), (0.158, -0.046), (0.200, -0.040), (0.268, -0.008), (0.268, 0.008), (0.200, 0.040), (0.158, 0.046), (0.142, 0.030)]
    M.lathe([(r, h) for r, h in ring], 32, "PR_Blade", center=(0, 0, 0.63))
    M.lathe([(0.142, 0.030), (0.130, 0.024), (0.130, -0.024), (0.142, -0.030)], 32, "PR_Iron", center=(0, 0, 0.63))
    for k in range(12):
        a = tau * k / 12
        for s in (-1, 1):
            M.dome((sin(a) * 0.215, s * 0.032, 0.63 + cos(a) * 0.215), (0.25 * sin(a), s, 0.25 * cos(a)), 0.013, 0.010, "PR_Iron", 6, 1)
    # Collar, guard and langets.
    M.lathe([(0.050, 0.20), (0.085, 0.215), (0.092, 0.245), (0.072, 0.262), (0.105, 0.285), (0.112, 0.33), (0.088, 0.36), (0.070, 0.41)],
            20, "PR_Gold", axis="z", sz=0.72)
    for s in (-1, 1):
        arm = catmull([(0.05 * s, 0, 0.315), (0.14 * s, 0, 0.300), (0.23 * s, 0, 0.315), (0.300 * s, 0, 0.365), (0.318 * s, 0, 0.425),
                       (0.285 * s, 0, 0.455), (0.258 * s, 0, 0.430)], 3)
        M.tube(arm, 0.044, "PR_Gold", sides=8, taper=lambda t: 1.0 - 0.55 * t ** 1.5)
        M.dome((0.262 * s, 0.0, 0.424), (0, 1, 0), 0.030, 0.030, "PR_Gold", 8, 2)
        M.dome((0.262 * s, 0.0, 0.424), (0, -1, 0), 0.030, 0.030, "PR_Gold", 8, 2)
        # A little sun over the crossing, on both faces.
        for k in range(7):
            a = lerp(-1.2, 1.2, k / 6)
            M.spike(V(0.045 * sin(a), 0.070 * s, 0.31 + 0.045 * cos(a)), V(sin(a), -0.32 * s, cos(a)), V(0, s, 0),
                    0.105 if k % 2 else 0.14, 0.014, 0.014, 0.01, "PR_Gold")
        M.dome((0, 0.066 * s, 0.31), (0, s, 0), 0.052, 0.034, "PR_Signet", 14, 3)
    # Grip: corded leather, a gilt wire laid in the turns, two ferrules.
    prof = []
    for k in range(23):
        t = k / 22
        prof.append((lerp(0.052, 0.045, t) + 0.0025 * cos(pi * k), lerp(-0.62, 0.20, t)))
    M.lathe(prof, 10, "PR_Iron", axis="z")
    M.tube([(cos(tau * 11 * t) * lerp(0.052, 0.045, t), sin(tau * 11 * t) * lerp(0.052, 0.045, t), lerp(-0.60, 0.19, t))
            for t in (k / 99 for k in range(100))], 0.0065, "PR_Gold", sides=3)
    # Pommel: a cog under a stepped finial, the ruby in its end.
    M.lathe([(0.050, -0.60), (0.066, -0.610), (0.066, -0.632), (0.046, -0.645), (0.075, -0.665), (0.098, -0.70), (0.102, -0.735),
             (0.086, -0.775), (0.056, -0.80), (0.048, -0.80)], 24, "PR_Gold", axis="z")
    for k in range(12):
        a = tau * k / 12
        d = V(cos(a), sin(a))
        M.box(d * 0.103 + V(0, 0, -0.718), (d, V(-sin(a), cos(a)), V(0, 0, 1)), (0.016, 0.013, 0.024), "PR_Gold")
    M.dome((0, 0, -0.797), (0, 0, -1), 0.050, 0.034, "PR_Signet", 14, 3)
    finish(M, "MinuteHand", 24)
    return "proprietor_sword"


# --- the mountains ----------------------------------------------------------

ROCK, ROCK_LIT, SNOW, SNOW_BLUE = ((0.022, 0.018, 0.050), (0.050, 0.040, 0.095), (0.69, 0.67, 0.89), (0.33, 0.32, 0.56))


def ridge(name, seed, summits):
    """A height field seen from one side: summits joined by aretes, each fluted
    by gullies, with snow lying where the ground is high and not too steep."""
    rng = random.Random(seed)
    nx, nz = 32, 14
    phases = [rng.random() * tau for _ in range(12)]

    def height(x, z):
        best = 0.0
        for k, (sx, sz, h, wide) in enumerate(summits):
            dx, dz = (x - sx) / wide, (z - sz) / 0.95
            d = hypot(dx, dz)
            a = atan2(dz, dx)
            spur = 0.62 * tri((a + phases[k]) * 5 / tau + 0.35 * d) + 0.38 * tri((a - phases[k + 4]) * 9 / tau - 0.6 * d)
            fall = d * (1.0 + 0.17 * spur * min(1.0, d * 3.0))
            best = max(best, h * (1.0 - fall ** 1.04))
        rough = tri(x * 2.7 + phases[8] + 0.7 * z) * tri(z * 3.1 + phases[9] - 0.5 * x)
        return best + 0.035 * rough * min(1.0, best * 3)

    grid = []
    for j in range(nz + 1):
        row = []
        for i in range(nx + 1):
            x, z = lerp(-1.3, 1.3, i / nx), lerp(-1.0, 1.0, j / nz)
            x += (rng.random() - 0.5) * 0.036
            z += (rng.random() - 0.5) * 0.055
            row.append((x, z))
        grid.append(row)
    # Put a vertex exactly on each summit, so none is cut off.
    for sx, sz, *_ in summits:
        j, i = min(((j, i) for j in range(1, nz) for i in range(1, nx)), key=lambda c: hypot(grid[c[0]][c[1]][0] - sx, grid[c[0]][c[1]][1] - sz))
        grid[j][i] = (sx, sz)
    top = max(height(x, z) for row in grid for x, z in row)
    pts = [[V(x, height(x, z) / top, z) for x, z in row] for row in grid]
    verts, faces, tints = [], [], []
    for j in range(nz):
        for i in range(nx):
            a, b, c, d = pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]
            # Fold each cell along its higher diagonal: that keeps the aretes sharp.
            pair = ((a, d, c), (a, c, b)) if a.y + c.y > b.y + d.y else ((a, d, b), (b, d, c))
            for t in pair:
                if max(p.y for p in t) < 0.03:
                    continue
                n = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
                mid = (t[0] + t[1] + t[2]) / 3
                line = 0.56 + 0.10 * sin(7 * mid.x + phases[10]) + 0.05 * sin(17 * mid.x + phases[11])
                lying = mid.y - line + 0.45 * (n.y - 0.52)
                if lying > 0:
                    col = Vector(SNOW).lerp(Vector(SNOW_BLUE), 0.75 * max(0.0, min(1.0, 0.5 - 0.9 * n.x)))
                else:
                    col = Vector(ROCK).lerp(Vector(ROCK_LIT), max(0.0, min(1.0, 0.45 + 0.6 * n.x + 0.25 * rng.random())))
                base = len(verts)
                verts += [P.G(p) for p in t]
                faces.append((base, base + 1, base + 2))
                tints += [(*col, 1.0)] * 3
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    mat = P.make_material("RidgeStone", "FFFFFF", 0.0, 0.95)
    tint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    tint.layer_name = "Color"
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    mat.node_tree.links.new(tint.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.append(mat)
    layer = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for k, tint in enumerate(tints):
        layer.data[k].color = tint
    me.color_attributes.active_color = layer
    me.shade_flat()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    print("PART", name, len(faces))


def build_mountains():
    ridge("RidgeA", 11, [(0.02, 0.0, 1.0, 1.05), (-0.50, 0.08, 0.74, 0.78), (0.58, -0.06, 0.60, 0.72)])
    ridge("RidgeB", 29, [(-0.24, 0.04, 1.0, 1.0), (0.26, -0.05, 0.86, 0.95), (0.78, 0.04, 0.50, 0.52)])
    return "boss_mountains"


if __name__ == "__main__":
    for key, build in (("limbs", build_limbs), ("sword", build_sword), ("mountains", build_mountains)):
        if P.ONLY and key not in P.ONLY:
            continue
        P.reset()
        name = build()
        path = P.export(name)
        print("EXPORTED", path.name, path.stat().st_size, P.stats())
