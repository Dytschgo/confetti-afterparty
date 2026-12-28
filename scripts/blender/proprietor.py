"""Sculpt and export THE PROPRIETOR hero assets (Blender 5.3, headless).

    blender --background --factory-startup --python scripts/blender/proprietor.py
    blender ... --python scripts/blender/proprietor.py -- --render <dir> [--only head,body]

Writes game/factory/boss/assets/:
    proprietor_head.glb    cracked sun mask, fluted clock case and faceted crown (node SunCrown)
    proprietor_body.glb    Torso (waist pivot) with furnace gears, bow tie, epaulettes; Coat (floor)
    proprietor_hand_r.glb  articulated gauntlet, thumb toward +X (rig RIGHT)
    proprietor_hand_l.glb  conducting hand, thumb toward -X (rig LEFT)
    proprietor_wing.glb    left origami wing, root at origin, spans +X (rig mirrors it)
    ruin_facade.glb        arcade and masonry relief
    boss_clockwheel.glb    shattered chapter ring, movement and piers
    boss_gears.glb         two industrial gear assemblies
    boss_chimney.glb       cracked brick flue and ironwork
    boss_hazard_blade.glb  Eclipse blade and expanding shockwave
    boss_hazard_beam.glb   faceted Rift Tear with gold filaments
    origami_crane.glb      ~1.9 m folded crane, beak toward -Z

Authoring space is the game's: +Y up, +Z toward the player (the rig faces +Z),
metres, at rig scale. G() converts to Blender Z-up and the glTF exporter
(export_yup) converts back, so origins, node names and material names arrive in
Godot exactly as written here. Material names (PR_*) are the contract with
proprietor_rig.gd, which swaps in its animated hit-flash and glow materials.
"""
import math
import sys
from math import cos, pi, radians, sin, sqrt, tau
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def _arg(flag, default=None):
    if flag in ARGS and ARGS.index(flag) + 1 < len(ARGS):
        return ARGS[ARGS.index(flag) + 1]
    return default


OUT_DIR = Path(_arg("--out", str(ROOT / "game" / "factory" / "boss" / "assets"))).resolve()
RENDER_DIR = _arg("--render")
ONLY = {s for s in (_arg("--only", "") or "").split(",") if s}

# --- space and math -----------------------------------------------------------

C3 = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def G(p):
    """Game point (+Y up, +Z front) to Blender (+Z up, -Y front)."""
    return Vector((p[0], -p[2], p[1]))


def game_matrix(rot=None, loc=(0, 0, 0)):
    """A game-space 3x3 rotation and translation as a Blender matrix_basis."""
    r = (C3 @ (rot if rot is not None else Matrix.Identity(3)) @ C3.transposed()).to_4x4()
    return Matrix.Translation(G(loc)) @ r


def rx(a):
    return Matrix.Rotation(a, 3, "X")


def ry(a):
    return Matrix.Rotation(a, 3, "Y")


def rz(a):
    return Matrix.Rotation(a, 3, "Z")


def V(x, y=0.0, z=0.0):
    return Vector((x, y, z))


def lerp(a, b, t):
    return a + (b - a) * t


def clamp01(t):
    return max(0.0, min(1.0, t))


def smoothstep(t):
    t = clamp01(t)
    return t * t * (3 - 2 * t)


def sgnpow(v, p):
    return math.copysign(abs(v) ** p, v)


class Pchip:
    """Monotone cubic through (x, y) stations, clamped at the ends."""

    def __init__(self, pts):
        self.x = [p[0] for p in pts]
        self.y = [p[1] for p in pts]
        n = len(pts)
        h = [self.x[i + 1] - self.x[i] for i in range(n - 1)]
        d = [(self.y[i + 1] - self.y[i]) / h[i] for i in range(n - 1)]
        m = [0.0] * n
        m[0], m[-1] = d[0], d[-1]
        for i in range(1, n - 1):
            if d[i - 1] * d[i] <= 0:
                m[i] = 0.0
            else:
                w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
                m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
        self.h, self.m = h, m

    def __call__(self, x):
        xs = self.x
        if x <= xs[0]:
            return self.y[0]
        if x >= xs[-1]:
            return self.y[-1]
        i = max(k for k in range(len(xs) - 1) if xs[k] <= x)
        h = self.h[i]
        t = (x - xs[i]) / h
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * self.y[i] + (t3 - 2 * t2 + t) * h * self.m[i]
                + (-2 * t3 + 3 * t2) * self.y[i + 1] + (t3 - t2) * h * self.m[i + 1])


def catmull(points, per=6):
    pts = [Vector(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(per):
            t = k / per
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1])
    return out


def densify(points, step):
    out = [Vector(points[0])]
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        n = max(1, int((b - a).length / step))
        out.extend(a.lerp(b, k / n) for k in range(1, n + 1))
    return out


# --- materials ----------------------------------------------------------------

MATS = {}


def _linear(hex_rgb):
    def ch(v):
        v /= 255
        return v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return tuple(ch(b) for b in bytes.fromhex(hex_rgb))


def make_material(name, rgb, metallic=0.0, roughness=0.5, emit=None, strength=0.0,
                  coat=0.0, sheen=0.0, sheen_tint="FFFFFF", spec=0.5):
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    nodes = m.node_tree.nodes
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        out = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None) or nodes.new("ShaderNodeOutputMaterial")
        m.node_tree.links.new(bsdf.outputs[0], out.inputs[0])
    color = (*_linear(rgb), 1.0)
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Specular IOR Level"].default_value = spec
    bsdf.inputs["Coat Weight"].default_value = coat
    bsdf.inputs["Coat Roughness"].default_value = 0.12
    bsdf.inputs["Sheen Weight"].default_value = sheen
    bsdf.inputs["Sheen Tint"].default_value = (*_linear(sheen_tint), 1.0)
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*_linear(emit), 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    m.diffuse_color = color
    m.metallic = metallic
    m.roughness = roughness
    m.use_backface_culling = False
    MATS[name] = m
    return m


CONFETTI = ["FF2E93", "FFC92E", "2EDCFF", "FF7A1F", "A35CFF"]


def palette():
    MATS.clear()
    make_material("PR_Gold", "E0A93E", 1.0, 0.26, coat=0.35)
    make_material("PR_Bronze", "9C6A26", 1.0, 0.36, coat=0.15)
    make_material("PR_Shadow", "3B230D", 0.85, 0.55)
    make_material("PR_Eye", "FFB648", 0.0, 0.3, "FFA22A", 7.0)
    make_material("PR_Crack", "2C1705", 0.3, 0.5, "FFB64A", 3.0)
    make_material("PR_Coat", "130D1B", 0.0, 0.62, sheen=0.22, sheen_tint="8C6CC8")
    make_material("PR_Black", "0C0A10", 0.15, 0.34, coat=0.4)
    make_material("PR_Crimson", "9A0F25", 0.0, 0.4, sheen=0.18, sheen_tint="FF8A8A", coat=0.15)
    make_material("PR_Knot", "640818", 0.0, 0.45, sheen=0.15, sheen_tint="FF7070")
    make_material("PR_Shirt", "771129", 0.0, 0.5, sheen=0.15, sheen_tint="C05080")
    make_material("PR_Lace", "E2D5B8", 0.0, 0.62, sheen=0.2)
    make_material("PR_Iron", "1F1814", 0.75, 0.58)
    make_material("PR_Brass", "BE8A33", 1.0, 0.3, coat=0.2)
    make_material("PR_Signet", "B00828", 0.28, 0.16, "F9072A", 0.45, coat=0.9)
    make_material("PR_Fold", "38254E", 0.18, 0.38)
    make_material("PR_Selvedge", "EDAC4C", 0.7, 0.28, "FFBD59", 0.7)
    make_material("PR_Wing", "120C1A", 0.05, 0.52, "4A2A80", 0.12)
    make_material("PR_CranePaper", "100B18", 0.0, 0.45, "5A35A0", 0.25)
    make_material("PR_CraneGold", "FFCA5A", 0.49, 0.32, "FFB945", 0.92)
    make_material("PR_CraneFold", "65438A", 0.17, 0.4, "744E96", 0.25)
    for i, c in enumerate(CONFETTI):
        make_material("PR_Confetti%d" % i, c, 0.0, 0.45, c, 0.7)


# --- mesh building ------------------------------------------------------------


class Mesh:
    """Accumulates game-space geometry for one Blender object."""

    def __init__(self):
        self.v, self.f, self.m, self.flat, self.names = [], [], [], [], []

    def slot(self, name):
        if name not in self.names:
            self.names.append(name)
        return self.names.index(name)

    def add(self, pts):
        i = len(self.v)
        self.v.extend((float(p[0]), float(p[1]), float(p[2])) for p in pts)
        return i

    def face(self, idx, mat, flat=False):
        self.f.append(tuple(idx))
        self.m.append(self.slot(mat))
        self.flat.append(flat)

    def grid(self, rows, mat, closed=False, flat=False, mat_fn=None, flip=False, skip=None):
        """Quads between consecutive rows. Columns run +u, rows +v: normal = u x v."""
        n = len(rows[0])
        base = self.add([p for r in rows for p in r])
        for j in range(len(rows) - 1):
            for i in range(n if closed else n - 1):
                i2 = (i + 1) % n
                a, b = base + j * n + i, base + j * n + i2
                c, d = base + (j + 1) * n + i2, base + (j + 1) * n + i
                if skip and skip(i, j, [self.v[k] for k in (a, b, c, d)]):
                    continue
                q = (a, d, c, b) if flip else (a, b, c, d)
                self.face(q, mat_fn(i, j) if mat_fn else mat, flat)
        return base

    def fan_cap(self, ring, center, mat, flip=False, flat=False):
        base = self.add(ring)
        c = self.add([center])
        n = len(ring)
        for i in range(n):
            tri = (base + i, base + (i + 1) % n, c)
            self.face(tri[::-1] if flip else tri, mat, flat)

    def solid(self, rows, thickness, mat_top, mat_bottom=None, mat_side=None, mat_fn=None, flat=True):
        """A sheet with real thickness: offset copy along each point's local normal."""
        nv, nu = len(rows), len(rows[0])
        offs = []
        for j in range(nv):
            row = []
            for i in range(nu):
                p = Vector(rows[j][i])
                du = Vector(rows[j][min(i + 1, nu - 1)]) - Vector(rows[j][max(i - 1, 0)])
                dv = Vector(rows[min(j + 1, nv - 1)][i]) - Vector(rows[max(j - 1, 0)][i])
                n = du.cross(dv)
                n = n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))
                row.append(p - n * thickness)
            offs.append(row)
        self.grid(rows, mat_top, flat=flat, mat_fn=mat_fn)
        self.grid(offs, mat_bottom or mat_top, flat=flat, mat_fn=mat_fn, flip=True)
        side = mat_side or mat_top
        for edge_a, edge_b in (([r[0] for r in rows], [r[0] for r in offs]),
                               ([r[-1] for r in rows], [r[-1] for r in offs]),
                               (rows[0], offs[0]), (rows[-1], offs[-1])):
            self.grid([edge_a, edge_b], side, flat=True)

    def lathe(self, profile, segs, mat, center=(0, 0, 0), axis="y", start=0.0, sx=1.0, sz=1.0,
              flat=False, mat_fn=None, cap=False, arc=None):
        """Profile [(radius, height)] swept around an axis through center."""
        cx, cy, cz = center
        rows = []
        count = segs if arc is None else segs + 1
        for r, h in profile:
            row = []
            for i in range(count):
                a = start + (tau * i / segs if arc is None else lerp(arc[0], arc[1], i / segs))
                if axis == "y":
                    row.append((cx + r * sin(a) * sx, cy + h, cz + r * cos(a) * sz))
                else:  # axis z: profile height along +Z, angle 0 at +X
                    row.append((cx + r * cos(a) * sx, cy + r * sin(a) * sz, cz + h))
            rows.append(row)
        base = self.grid(rows, mat, closed=arc is None, flat=flat, mat_fn=mat_fn,
                         flip=(axis == "z"))
        if cap:
            self.fan_cap(rows[-1], (cx, cy + profile[-1][1], cz) if axis == "y" else (cx, cy, cz + profile[-1][1]),
                         mat, flip=axis == "z")
        return base

    def tube(self, path, radius, mat, sides=8, taper=None, flat=False, closed_ends=True):
        pts = [Vector(p) for p in path]
        n = len(pts)
        tangents = []
        for i in range(n):
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            tangents.append(t.normalized() if t.length > 1e-9 else Vector((0, 1, 0)))
        ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.9 else Vector((1, 0, 0))
        normal = (ref - tangents[0] * ref.dot(tangents[0])).normalized()
        rows = []
        for i in range(n):
            t = tangents[i]
            normal = (normal - t * normal.dot(t))
            normal = normal.normalized() if normal.length > 1e-9 else ref
            bin_ = t.cross(normal)
            r = radius * (taper(i / max(n - 1, 1)) if taper else 1.0)
            rows.append([pts[i] + r * (cos(a) * normal + sin(a) * bin_)
                         for a in (tau * k / sides for k in range(sides))])
        self.grid(rows, mat, closed=True, flat=flat)
        if closed_ends:
            self.fan_cap(rows[0], pts[0], mat, flip=True, flat=flat)
            self.fan_cap(rows[-1], pts[-1], mat, flip=False, flat=flat)

    def torus(self, center, axis_u, axis_v, major, minor, mat, segs=16, sides=8, stretch=1.0):
        c, u, v = Vector(center), Vector(axis_u).normalized(), Vector(axis_v).normalized()
        w = u.cross(v)
        rows = []
        for j in range(sides + 1):
            b = tau * j / sides
            row = []
            for i in range(segs):
                a = tau * i / segs
                radial = cos(a) * u * stretch + sin(a) * v
                row.append(c + (major + minor * cos(b)) * radial + minor * sin(b) * w)
            rows.append(row)
        self.grid(rows, mat, closed=True)

    def dome(self, center, normal, radius, height, mat, segs=14, rings=4, flat=False):
        n = Vector(normal).normalized()
        u = n.orthogonal().normalized()
        v = n.cross(u)
        c = Vector(center)
        rows = []
        for k in range(rings + 1):
            phi = (pi / 2) * k / rings
            r = radius * cos(phi)
            h = height * sin(phi)
            rows.append([c + n * h + r * (cos(a) * u + sin(a) * v) for a in (tau * i / segs for i in range(segs))])
        self.grid(rows, mat, closed=True, flat=flat)
        self.fan_cap(rows[-1], c + n * height, mat, flat=flat)

    def spike(self, base, d, w_axis, length, hw, ridge, back, mat, mid=0.36, mid_scale=0.74):
        """Faceted pyramid ray: diamond-and-chamfer section tapering to a point."""
        d, w = Vector(d).normalized(), Vector(w_axis).normalized()
        n = w.cross(d)
        sect = [(1, 0), (0.5, 0.74), (0, 1), (-0.5, 0.74), (-1, 0), (-0.46, -0.76), (0, -1), (0.46, -0.76)]

        def ring(center, s):
            return [center + n * (u * hw * s) + w * ((ridge if q > 0 else back) * q * s) for u, q in sect]

        base = Vector(base)
        i0 = self.add(ring(base, 1.0))
        i1 = self.add(ring(base + d * length * mid, mid_scale))
        it = self.add([base + d * length])
        k = len(sect)
        for i in range(k):
            j = (i + 1) % k
            self.face((i0 + i, i0 + j, i1 + j, i1 + i), mat, flat=True)
            self.face((i1 + i, i1 + j, it), mat, flat=True)
        self.face(tuple(i0 + i for i in reversed(range(k))), mat, flat=True)

    def box(self, center, axes, half, mat, flat=True):
        c = Vector(center)
        ax = [Vector(a).normalized() * h for a, h in zip(axes, half)]
        corners = [c + sx * ax[0] + sy * ax[1] + sz * ax[2]
                   for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
        b = self.add(corners)
        for q in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.face(tuple(b + i for i in q), mat, flat)

    def bvh(self):
        return BVHTree.FromPolygons([Vector(p) for p in self.v], self.f)

    def to_object(self, name, sharp=None, parent=None, rot=None, loc=(0, 0, 0)):
        me = bpy.data.meshes.new(name)
        me.from_pydata([G(p) for p in self.v], [], self.f)
        for nm in self.names:
            me.materials.append(MATS[nm])
        me.polygons.foreach_set("material_index", self.m)
        me.update()
        me.shade_smooth()
        if sharp is not None:
            me.set_sharp_from_angle(angle=radians(sharp))
        me.polygons.foreach_set("use_smooth", [not fl for fl in self.flat])
        me.validate()
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        if parent is not None:
            ob.parent = parent
        ob.matrix_basis = game_matrix(rot, loc)
        return ob


def empty(name, parent=None, rot=None, loc=(0, 0, 0)):
    ob = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    ob.matrix_basis = game_matrix(rot, loc)
    return ob


def gear(M, teeth, r_root, r_tip, thick, mat, inner=0.0, spokes=0, hub=0.0, rim=0.07, face_mat=None):
    """Spur gear in the local XY plane, front face +Z, centred on the origin."""
    pts = []
    for k in range(teeth):
        a0 = tau * k / teeth
        step = tau / teeth
        for frac, r in ((0.0, r_root), (0.16, r_root), (0.3, r_tip), (0.56, r_tip), (0.7, r_root)):
            a = a0 + frac * step
            pts.append((cos(a) * r, sin(a) * r))
    hole = inner if inner > 0 else r_root - rim
    front_mat = face_mat or mat
    z0, z1 = -thick / 2, thick / 2
    outer_front = [(x, y, z1) for x, y in pts]
    outer_back = [(x, y, z0) for x, y in pts]
    # Chamfered inner lip ring at the hole.
    inner_front = [(cos(atan) * hole, sin(atan) * hole, z1) for atan in (math.atan2(y, x) for x, y in pts)]
    inner_back = [(x, y, z0) for x, y, _ in inner_front]
    M.grid([inner_front, outer_front], front_mat, closed=True, flat=True)
    M.grid([outer_back, inner_back], front_mat, closed=True, flat=True)
    M.grid([outer_front, outer_back], mat, closed=True, flat=True)
    M.grid([inner_back, inner_front], mat, closed=True, flat=True)
    if inner > 0:
        return
    if hub > 0:
        M.lathe([(hub * 1.15, -thick * 0.6), (hub * 1.15, thick * 0.6), (hub * 0.8, thick * 0.85),
                 (hub * 0.35, thick * 0.9)], 16, mat, axis="z", cap=True, flat=False)
    for s in range(spokes):
        a = tau * s / spokes + 0.3
        mid = (hole + hub) * 0.5
        M.box((cos(a) * mid, sin(a) * mid, 0), [(cos(a), sin(a), 0), (-sin(a), cos(a), 0), (0, 0, 1)],
              ((hole - hub) * 0.55, rim * 0.42, thick * 0.38), mat)


def pleat_ring(rx_, rz_, y, count, depth, phase=0.0, arc=None, yfn=None):
    """Accordion zigzag ring: even points out, odd points in."""
    pts = []
    total = count * 2
    for i in range(total + (1 if arc else 0)):
        f = i / total
        a = (lerp(arc[0], arc[1], f) if arc else tau * f) + phase
        k = 1.0 + (depth * 0.5 if i % 2 == 0 else -depth * 0.5)
        pts.append((sin(a) * rx_ * k, (yfn(i, a) if yfn else y), cos(a) * rz_ * k))
    return pts


# --- THE HEAD ----------------------------------------------------------------

RF = 1.16


def _gauss(X, Y, cx, cy, sx, sy):
    return np.exp(-0.5 * (((X - cx) / sx) ** 2 + ((Y - cy) / sy) ** 2))


def _bez(p0, p1, p2, n=24):
    t = np.linspace(0, 1, n)
    return [((1 - s) ** 2 * p0[0] + 2 * (1 - s) * s * p1[0] + s * s * p2[0],
             (1 - s) ** 2 * p0[1] + 2 * (1 - s) * s * p1[1] + s * s * p2[1]) for s in t]


def _field(X, Y, pts):
    P = np.asarray([(p[0], p[1]) for p in pts], float)
    seg = P[1:] - P[:-1]
    L = np.linalg.norm(seg, axis=1)
    cum = np.concatenate([[0.0], np.cumsum(L)])
    total = max(cum[-1], 1e-9)
    best_d = np.full(X.shape, np.inf)
    best_t = np.zeros(X.shape)
    best_s = np.zeros(X.shape)
    for k in range(len(seg)):
        ax, ay = P[k]
        dx, dy = seg[k]
        l2 = max(L[k] ** 2, 1e-12)
        t = np.clip(((X - ax) * dx + (Y - ay) * dy) / l2, 0, 1)
        d = np.hypot(X - (ax + t * dx), Y - (ay + t * dy))
        side = np.sign(dx * (Y - ay) - dy * (X - ax))
        upd = d < best_d
        best_d = np.where(upd, d, best_d)
        best_t = np.where(upd, (cum[k] + t * L[k]) / total, best_t)
        best_s = np.where(upd, side, best_s)
    return best_d, best_t, best_s


def _taper(t, p=0.5):
    return np.sin(np.pi * np.clip(t, 0, 1)) ** p


def _groove(d, flat, wall):
    g = np.clip((wall - d) / (wall - flat), 0, 1)
    return g * g * (3 - 2 * g)


EYE_SLIT = {s: _bez((0.205 * s, 0.158), (0.414 * s, 0.275), (0.67 * s, 0.171), 24) for s in (-1, 1)}
MOUTH = [(x, -0.48 + 0.17 * (x / 0.58) ** 2 + 0.1 * max(0.0, abs(x) - 0.44) / 0.2)
         for x in np.linspace(-0.66, 0.66, 55)]
CRACK_MAIN = [(0.50, 1.12), (0.45, 0.88), (0.53, 0.68), (0.43, 0.48), (0.49, 0.31), (0.41, 0.17),
              (0.53, 0.02), (0.47, -0.15), (0.61, -0.31), (0.54, -0.51), (0.67, -0.70),
              (0.59, -0.89), (0.68, -1.14)]
CRACK_BRANCHES = [
    [(0.53, 0.02), (0.70, -0.07), (0.85, -0.02), (1.02, -0.11), (1.2, -0.08)],
    [(0.61, -0.31), (0.79, -0.39), (0.92, -0.55), (1.1, -0.6)],
    [(0.45, 0.88), (0.31, 0.96), (0.24, 1.14)],
    [(0.67, -0.70), (0.52, -0.80), (0.42, -0.95)],
]


def face_height(X, Y):
    r = np.sqrt(X * X + Y * Y) / RF
    z = 0.05 + 0.62 * np.clip(1 - r * r, 0, None) ** 0.6
    dark = np.zeros_like(X)
    z += 0.035 * _gauss(X, Y, 0, 0.62, 0.5, 0.26)
    for s in (-1, 1):
        d, t, _ = _field(X, Y, _bez((0.14 * s, 0.335), (0.37 * s, 0.618), (0.71 * s, 0.402), 28))
        z += 0.11 * _taper(t, 0.5) * np.exp(-0.5 * (d / 0.055) ** 2)
        d, t, _ = _field(X, Y, [(0.045 * s, 0.25), (0.085 * s, 0.40)])
        z -= 0.018 * _taper(t, 0.5) * np.exp(-0.5 * (d / 0.014) ** 2)
        z -= 0.17 * _gauss(X, Y, 0.42 * s, 0.18, 0.22, 0.135)
        slit = EYE_SLIT[s]
        d, t, _ = _field(X, Y, slit)
        g = _groove(d, 0.024, 0.056) * _taper(t, 0.3)
        z -= 0.107 * g
        dark = np.maximum(dark, g)
        d, t, _ = _field(X, Y, [(x, y + 0.056) for x, y in slit])
        z += 0.075 * _taper(t, 0.5) * np.exp(-0.5 * (d / 0.028) ** 2)
        d, t, _ = _field(X, Y, [(x, y - 0.06) for x, y in slit])
        z += 0.05 * _taper(t, 0.6) * np.exp(-0.5 * (d / 0.028) ** 2)
        for tip in ((0.76, 0.29), (0.78, 0.2), (0.74, 0.11)):
            d, t, _ = _field(X, Y, [(0.63 * s, 0.2), (tip[0] * s, tip[1])])
            z -= 0.014 * (1 - t) * np.exp(-0.5 * (d / 0.011) ** 2)
        z += 0.209 * _gauss(X, Y, 0.53 * s, -0.07, 0.21, 0.17)
        z += 0.05 * _gauss(X, Y, 0.40 * s, -0.02, 0.12, 0.085)
        z += 0.065 * _gauss(X, Y, 0.1 * s, -0.155, 0.055, 0.042)
        n = _gauss(X, Y, 0.058 * s, -0.192, 0.026, 0.016)
        z -= 0.05 * n
        dark = np.maximum(dark, np.clip((n - 0.45) * 3, 0, 1))
        d, t, _ = _field(X, Y, [tuple(p) for p in catmull([(0.15 * s, -0.11), (0.3 * s, -0.22),
                                                             (0.48 * s, -0.31), (0.6 * s, -0.44)], 6)])
        z -= 0.034 * _taper(t, 0.5) * np.exp(-0.5 * (d / 0.028) ** 2)
        z -= 0.07 * _gauss(X, Y, 0.675 * s, -0.25, 0.035, 0.035)
    d, t, _ = _field(X, Y, [(0, 0.33), (0, -0.06)])
    z += (0.04 + 0.1 * t) * np.exp(-0.5 * (d / 0.072) ** 2)
    z += 0.15 * _gauss(X, Y, 0, -0.1, 0.09, 0.075)
    d, t, _ = _field(X, Y, [(0, -0.22), (0, -0.33)])
    z -= 0.012 * np.exp(-0.5 * (d / 0.014) ** 2)
    d, t, _ = _field(X, Y, MOUTH)
    g = _groove(d, 0.022, 0.058) * (0.55 + 0.45 * _taper(t, 0.25))
    z -= 0.13 * g
    dark = np.maximum(dark, g)
    inner = [(x, y) for x, y in MOUTH if abs(x) < 0.52]
    d, t, _ = _field(X, Y, [(x, y + 0.06) for x, y in inner])
    z += 0.042 * _taper(t, 0.5) * np.exp(-0.5 * (d / 0.03) ** 2)
    inner = [(x, y) for x, y in MOUTH if abs(x) < 0.4]
    d, t, _ = _field(X, Y, [(x, y - 0.085) for x, y in inner])
    z += 0.07 * _taper(t, 0.6) * np.exp(-0.5 * (d / 0.045) ** 2)
    z += 0.05 * _gauss(X, Y, 0, -0.77, 0.2, 0.12)
    z -= 0.03 * _gauss(X, Y, 0, -0.6, 0.18, 0.035)
    # The crack: V-cut with a flat floor, and the outer shard proud by a step.
    d, t, side = _field(X, Y, CRACK_MAIN)
    g = _groove(d, 0.016, 0.051)
    z -= 0.107 * g
    dark = np.maximum(dark, g)
    z += 0.032 * np.exp(-d / 0.22) * (side > 0)
    for br in CRACK_BRANCHES:
        d, t, _ = _field(X, Y, br)
        g = _groove(d, 0.008, 0.03) * (1 - 0.5 * t)
        z -= 0.06 * g
        dark = np.maximum(dark, g)
    return z, dark


def build_face(M, N=150):
    u = np.linspace(-1, 1, N + 1)
    U, Vv = np.meshgrid(u, u)
    X = RF * U * np.sqrt(1 - Vv * Vv / 2)
    Y = RF * Vv * np.sqrt(1 - U * U / 2)
    Z, dark = face_height(X, Y)
    rows = [[(X[j, i], Y[j, i], Z[j, i]) for i in range(N + 1)] for j in range(N + 1)]

    def mat(i, j):
        k = (dark[j, i] + dark[j, i + 1] + dark[j + 1, i] + dark[j + 1, i + 1]) * 0.25
        return "PR_Shadow" if k > 0.36 else "PR_Mask"

    M.grid(rows, "PR_Gold", mat_fn=mat)


def surface_ribbon(M, tree, path, half_widths, lift, mat, normal=(0, 0, 1)):
    """A thin strip laid onto an existing surface by casting down onto it."""
    pts = [Vector((p[0], p[1], 0)) for p in path]
    rows = []
    for k, p in enumerate(pts):
        t = pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]
        t = t.normalized() if t.length > 1e-9 else Vector((1, 0, 0))
        n = Vector((-t.y, t.x, 0))
        hw = half_widths[k]
        row = []
        for off in (-hw, 0.0, hw):
            q = p + n * off
            hit = tree.ray_cast(Vector((q.x, q.y, 3.0)), Vector((0, 0, -1)), 6.0)
            z = hit[0].z if hit[0] is not None else 0.0
            row.append((q.x, q.y, z + lift))
        rows.append(row)
    rows = [list(r) for r in zip(*rows)]  # columns become rows: across = v, along = u
    M.grid(rows, mat)


def build_clock_case(face):
    """A twelve-panel watch case behind the mask. Keep the relief in one
    moving part so the halo can still turn independently of the face."""
    # Cast shoulders either side of a narrow shadow line, rolling down into
    # the domed back. The brass ribs run along meridians of this same arc.
    profile = [(1.40, -0.14), (1.43, -0.23), (1.43, -0.31), (1.38, -0.36),
               (1.37, -0.41), (1.42, -0.44), (1.42, -0.49), (1.38, -0.52)]
    arc = [(1.38 * cos(t), -0.52 - 1.01 * sin(t)) for t in np.linspace(0, 1.16, 12)]
    bands = ["PR_Bronze", "PR_Gold", "PR_Bronze", "PR_Shadow", "PR_Bronze",
             "PR_Gold", "PR_Bronze"]
    face.lathe(profile + arc[1:] + [(0.48, -1.46), (0.07, -1.46)], 72, "PR_Bronze",
               axis="z", mat_fn=lambda i, j: bands[j] if j < len(bands) else
               ("PR_Shadow" if i % 6 in (0, 5) else "PR_Bronze"))
    for hour in range(12):
        angle = tau * hour / 12
        radial = V(cos(angle), sin(angle))
        face.tube([radial * r + V(0, 0, z) for r, z in arc], 0.047, "PR_Gold", sides=6)
        # Each chapter has a stud in its centre set into a dark bezel.
        a = angle + pi / 12
        normal = V(cos(a), sin(a), -0.54).normalized()
        seat = V(cos(a) * arc[4][0], sin(a) * arc[4][0], arc[4][1])
        face.dome(seat, normal, 0.118, 0.054, "PR_Shadow", 12, 3)
        face.dome(seat + normal * 0.03, normal, 0.081, 0.058, "PR_Gold", 10, 3)
    # Winding socket, with a dark square recess instead of a painted centre.
    face.lathe([(0.66, -1.36), (0.65, -1.45), (0.61, -1.50), (0.52, -1.51),
                (0.48, -1.47), (0.39, -1.49), (0.37, -1.58), (0.32, -1.61),
                (0.12, -1.61)], 48, "PR_Gold", axis="z",
               mat_fn=lambda i, j: "PR_Shadow" if j in (3, 4) else "PR_Gold")
    face.lathe([(0.26, -1.58), (0.26, -1.69), (0.17, -1.69), (0.17, -1.54)],
               4, "PR_Bronze", axis="z", start=pi / 4, flat=True,
               mat_fn=lambda i, j: "PR_Gold" if j == 1 else "PR_Shadow")
    face.dome((0, 0, -1.53), (0, 0, -1), 0.21, 0.01, "PR_Shadow", 12, 2)


def build_head():
    make_material("PR_Mask", "CD8B34", 0.65, 0.46, spec=0.33)
    face = Mesh()
    build_face(face)
    tree = face.bvh()
    # Glowing amber slits sit on the floor of the carved eye grooves.
    for s in (-1, 1):
        slit = [Vector((x, y, 0)) for x, y in EYE_SLIT[s]]
        path = densify(slit, 0.012)
        n = len(path)
        widths = [0.003 + 0.033 * sin(pi * k / (n - 1)) ** 0.78 for k in range(n)]
        surface_ribbon(face, tree, path, widths, 0.006, "PR_Eye")
        # A narrow iris interrupting the glow, seated between the eyelids.
        x, y, _ = path[n // 2]
        p = tree.ray_cast(V(x, y, 3), V(0, 0, -1), 6)[0]
        face.dome(p + V(0, 0, 0.041), V(0, 0, 1), 0.029, 0.019, "PR_Shadow", 10, 3)
    for k, br in enumerate([CRACK_MAIN] + CRACK_BRANCHES):
        path = densify(br, 0.01)
        n = len(path)
        top = 0.013 if k == 0 else 0.008
        widths = [top * (0.35 + 0.65 * sin(pi * min(1.0, (i + 1) / n)) ** 0.3) for i in range(n)]
        surface_ribbon(face, tree, path, widths, 0.004, "PR_Crack")
    # Bezel: a heavy cast rim with two beads around the case.
    bezel = [(1.13, -0.02), (1.135, 0.14), (1.17, 0.22), (1.22, 0.27), (1.28, 0.287), (1.33, 0.27),
             (1.36, 0.232), (1.385, 0.238), (1.41, 0.252), (1.44, 0.232), (1.47, 0.17), (1.49, 0.07),
             (1.495, -0.08), (1.47, -0.15), (1.36, -0.19)]

    def bezel_mat(i, j):
        return "PR_Bronze" if j in (5, 6, 9, 10) or j >= 13 else "PR_Gold"

    face.lathe(bezel, 112, "PR_Gold", axis="z", mat_fn=bezel_mat)
    for k in range(24):
        a = tau * k / 24 + tau / 48
        face.dome((cos(a) * 1.455, sin(a) * 1.455, 0.2), (0.3 * cos(a), 0.3 * sin(a), 1), 0.035, 0.03,
                  "PR_Gold", segs=10, rings=3)
    build_clock_case(face)
    head = face.to_object("SunFace", sharp=48)
    # Splay the rays into three planes. Shorten the lower fan where it
    # sweeps over the collar and epaulettes when the head looks down.
    crown = Mesh()
    for k in range(16):
        a = pi / 2 + tau * k / 16
        bottom = abs(((a - 1.5 * pi + pi) % tau) - pi) < radians(52)
        length = (3.55 if k % 4 == 0 else 3.05) if not bottom else 1.69 + 0.53 * abs(cos(a))
        crown.spike(V(cos(a), sin(a), 0) * 1.3 + V(0, 0, -0.02), V(cos(a), sin(a), 0.16), V(0, 0, 1),
                    length - 1.3, 0.26, 0.15, 0.08, "PR_Gold")
    for k in range(16):
        a = pi / 2 + tau * (k + 0.5) / 16
        bottom = abs(((a - 1.5 * pi + pi) % tau) - pi) < radians(52)
        length = 1.72 if bottom else 2.45
        crown.spike(V(cos(a), sin(a), 0) * 1.3 + V(0, 0, -0.15), V(cos(a), sin(a), -0.32), V(0, 0, 1),
                    length - 1.3, 0.2, 0.11, 0.06, "PR_Bronze")
    for k in range(32):
        a = pi / 2 + tau * (k + 0.25) / 32
        length = 1.68 if sin(a) < -0.65 else 1.98 + (0.12 if k % 2 else 0.0)
        crown.spike(V(cos(a), sin(a), 0) * 1.3 + V(0, 0, -0.25), V(cos(a), sin(a), -0.7), V(0, 0, 1),
                    length - 1.3, 0.11, 0.06, 0.04, "PR_Shadow")
    crown.to_object("SunCrown", parent=head)
    return "proprietor_head"


# --- THE BODY ----------------------------------------------------------------

TORSO_A = Pchip([(-0.7, 1.38), (0.0, 1.45), (0.8, 1.58), (1.6, 1.78), (2.4, 1.98), (3.0, 2.12),
                 (3.45, 2.16), (3.8, 1.82), (4.05, 1.15), (4.25, 0.62), (4.95, 0.5)])
TORSO_BF = Pchip([(-0.7, 0.94), (0.0, 0.99), (0.8, 1.08), (1.6, 1.18), (2.4, 1.22), (3.0, 1.15),
                  (3.45, 1.0), (3.8, 0.86), (4.05, 0.7), (4.25, 0.54), (4.95, 0.46)])
TORSO_BB = Pchip([(-0.7, 0.9), (0.0, 0.95), (0.8, 1.0), (1.6, 1.05), (2.4, 1.08), (3.0, 1.06),
                  (3.45, 0.98), (3.8, 0.86), (4.05, 0.72), (4.25, 0.56), (4.95, 0.48)])
OPENING = Pchip([(-0.7, 0.5), (0.0, 0.55), (0.6, 0.78), (1.2, 1.08), (1.8, 1.25), (2.4, 1.28),
                 (3.0, 1.18), (3.45, 0.95), (3.85, 0.62), (4.1, 0.45)])
LAPEL_W = Pchip([(-0.6, 0.16), (0.4, 0.26), (1.2, 0.38), (2.0, 0.5), (2.6, 0.62), (3.1, 0.74),
                 (3.5, 0.78), (3.85, 0.66)])
TORSO_N = 2.6
FURNACE = (0.0, 2.15)
FURNACE_R = 0.9


def zf(x, y):
    a, b = TORSO_A(y), TORSO_BF(y)
    q = min(abs(x) / a, 0.995)
    return b * (1 - q ** TORSO_N) ** (1 / TORSO_N)


def panel_z(x, y):
    return zf(x, y) + 0.025


def torso_point(phi, y, fold=0.0):
    a, bf, bb = TORSO_A(y), TORSO_BF(y), TORSO_BB(y)
    s, c = sin(phi), cos(phi)
    x = a * sgnpow(s, 2 / TORSO_N)
    z = (bf if c >= 0 else bb) * sgnpow(c, 2 / TORSO_N)
    return (x * (1 + fold), y, z * (1 + fold))


def in_furnace(x, y, r):
    return x * x + (y - FURNACE[1]) ** 2 < r * r


def fracture(M, rim, depth):
    """Broken brass skin over a recessed, radially splintered lining (+/- Y)."""
    c = sum(map(Vector, rim), V(0)) / len(rim)
    rows = [rim]
    for r, h in ((0.87, 0.16), (0.7, 0.64), (0.34, 1.0)):
        row = []
        for k, p in enumerate(rim):
            chip = sin(7.3 * k) * cos(1.7 * k)
            row.append(c.lerp(Vector(p), r + 0.085 * chip) + V(0, depth * (h + 0.29 * chip)))
        rows.append(row)
    M.grid(rows, "PR_Iron", closed=True, flat=True, flip=depth > 0,
           mat_fn=lambda i, j: ("PR_Brass", "PR_Bronze", "PR_Iron")[j] if i % 7 else "PR_Shadow")
    M.fan_cap(rows[-1], c + V(0, depth * 0.73), "PR_Shadow", flip=depth > 0, flat=True)


def build_sleeve():
    # Local Y spans exactly one unit. The rig stretches the velvet but keeps
    # the turnover and its chased brass piping at a fixed size.
    sleeve = Mesh()
    profile = Pchip([(0, 0.59), (0.10, 0.93), (0.24, 0.97), (0.43, 0.82),
                     (0.57, 0.69), (0.71, 0.8), (0.84, 0.68), (1, 0.49)])
    rows = []
    for t in np.linspace(0, 1, 49):
        row = []
        gather = sin(pi * t) ** 0.7
        for i in range(48):
            a = tau * i / 48
            # Bias-cut folds bunch diagonally across the elbow, then unravel.
            fold = 43 * t + 2.3 * sin(a + t * 4) + 0.7 * cos(a * 3 - 7 * t)
            r = profile(t) + gather * (0.097 * sin(fold) - 0.033 * cos(2 * fold)
                                       + 0.056 * sin(8 * a + 6 * t) + 0.037 * cos(5 * a - 8 * t))
            row.append((r * sin(a), t - 0.5, r * cos(a) + 0.14 * gather))
        rows.append(row)
    sleeve.grid(rows, "PR_Coat", closed=True)
    for i in (2, 4, 26, 28):
        sleeve.tube([row[i] for row in rows], 0.015, "PR_Brass", sides=4)
    fracture(sleeve, rows[0], 0.055)
    fracture(sleeve, rows[-1], -0.055)
    sleeve.to_object("VelvetSleeve", sharp=45, loc=(3.3, 7, 0))
    cuff = Mesh()
    cuff.lathe([(0.58, -0.43), (0.7, -0.41), (0.74, -0.36), (0.69, -0.32),
                (0.64, -0.19), (0.68, 0.04), (0.73, 0.08), (0.72, 0.14),
                (0.65, 0.17), (0.48, 0.12), (0.5, -0.38), (0.58, -0.43)], 36, "PR_Black",
               mat_fn=lambda i, j: "PR_Brass" if j in (1, 2, 5, 6, 7) else "PR_Black")
    for i in range(12):
        a = tau * i / 12
        d = V(sin(a), 0, cos(a))
        cuff.dome(d * 0.65 + V(0, -0.14), d, 0.068, 0.056, "PR_Gold", 6, 2, True)
    cuff.to_object("SleeveCuff", sharp=32, loc=(3.3, 7.5, 0))


def build_torso(M):
    K = 96
    ys = [-0.7 + 5.65 * (k / 46) ** 0.95 for k in range(47)]
    rows = []
    for y in ys:
        row = []
        for i in range(K):
            phi = tau * i / K
            side = smoothstep((abs(((phi + pi) % tau) - pi) - radians(42)) / radians(30))
            fold = 0.057 * side * (1.0 if i % 4 == 0 else (-0.4 if i % 4 == 2 else 0.3))
            row.append(torso_point(phi, y, fold))
        rows.append(row)

    def skip(i, j, q):
        cx = sum(p[0] for p in q) / 4
        cy = sum(p[1] for p in q) / 4
        cz = sum(p[2] for p in q) / 4
        return cz > 0 and in_furnace(cx, cy, 0.95)

    def mat(i, j):
        y = ys[j]
        phi = tau * (i + 0.5) / K
        x = TORSO_A(y) * sgnpow(sin(phi), 2 / TORSO_N)
        return "PR_Shirt" if cos(phi) > 0 and abs(x) < OPENING(y) else "PR_Coat"

    M.grid(rows, "PR_Coat", closed=True, mat_fn=mat, skip=skip)
    fracture(M, rows[0], 0.31)
    fracture(M, rows[-1], -0.19)


def build_waistcoat(M):
    """Pinstriped accordion pleats either side of a flat button placket."""
    period = 0.19
    xs = [-0.09, 0.09]
    x = 0.09
    while x < 1.42:
        xs += [x + period * 0.45, x + period * 0.55, x + period]
        x += period
    right = sorted(v for v in xs if v > 0.0)
    cols = sorted({-v for v in right} | set(right))
    crest = set()
    for i, v in enumerate(cols):
        frac = ((abs(v) - 0.09) / period) % 1.0 if abs(v) > 0.091 else 0.0
        if abs(frac - 0.45) < 0.02 or abs(frac - 0.55) < 0.02:
            crest.add(i)
    ys = [-0.65 + 4.75 * k / 84 for k in range(85)]

    def lift(xv):
        if abs(xv) <= 0.0901:
            return 0.03
        frac = ((abs(xv) - 0.09) / period) % 1.0
        return 0.078 if 0.4 < frac < 0.6 else 0.0

    rows = [[(xv, y, panel_z(xv, y) + lift(xv)) for xv in cols] for y in ys]

    def skip(i, j, q):
        cx = sum(p[0] for p in q) / 4
        cy = sum(p[1] for p in q) / 4
        return abs(cx) > OPENING(cy) + 0.06 or in_furnace(cx, cy, 0.97)

    def mat(i, j):
        return "PR_Bronze" if i in crest and (i + 1) in crest else ("PR_Knot" if i % 3 == 0 else "PR_Shirt")

    M.grid(rows, "PR_Shirt", mat_fn=mat, skip=skip, flat=True)


def build_lapels(M):
    fr = [0.0, 0.07, 0.34, 0.74, 1.0]
    lifts = [0.065, 0.13, 0.245, 0.16, 0.09]
    for s in (-1, 1):
        ys = [-0.6 + 4.45 * k / 34 for k in range(35)]
        rows = []
        for y in ys:
            inner = OPENING(y) - 0.03
            w = LAPEL_W(y)
            row = []
            for f, l in zip(fr + [1.0], lifts + [0.06]):
                xv = inner + w * f + (0.065 if len(row) == len(fr) else 0.0)
                xq = min(xv, TORSO_A(y) * 0.97)
                row.append((s * xv, y, zf(xq, y) + l))
            rows.append(row)
        # Upturned peak: the lapel flares out and forward past the collar.
        for y, inner, w, l in ((4.08, 0.5, 0.95, 0.14), (4.3, 0.58, 1.25, 0.26), (4.48, 0.66, 1.45, 0.36)):
            row = []
            for k, (f, lf) in enumerate(zip(fr + [1.0], lifts + [0.06])):
                xv = inner + w * f + (0.065 if k == len(fr) else 0.0)
                row.append((s * xv, y + 0.12 * f, zf(min(xv, TORSO_A(min(y, 3.9)) * 0.97), min(y, 3.9)) + l + lf))
            rows.append(row)
        cols = [list(c) for c in zip(*rows)]
        if s < 0:
            cols = cols[::-1]

        def mat(i, j, s=s):
            edge = i if s > 0 else (len(fr) - 1 - i)
            return "PR_Gold" if edge in (0, len(fr) - 1) else "PR_Black"

        M.solid([list(r) for r in zip(*cols)], 0.045, "PR_Black", mat_fn=mat)
        # Couched gold thread follows the actual folded lapel surface.
        def stitch(y, f):
            j = min(33, int((y + 0.6) * 34 / 4.45))
            i = next(k for k in range(4) if f <= fr[k + 1])
            t = (f - fr[i]) / (fr[i + 1] - fr[i])
            a, b = [Vector(row[i]).lerp(Vector(row[i + 1]), t) for row in rows[j:j+2]]
            return a.lerp(b, (y - a.y) / (b.y - a.y)) + V(0, 0, 0.022)

        M.tube([stitch(y, 0.36) for y in np.linspace(-0.35, 3.8, 42)], 0.019, "PR_Brass", sides=5)
        for y0 in (0.27, 0.95, 1.63, 2.31, 2.99):
            vine = [stitch(y0 + t * 0.68, 0.36 + sin(pi * t) * 0.5) for t in np.linspace(0, 1, 14)]
            M.tube(vine, 0.022, "PR_Gold", sides=5)
            M.dome(stitch(y0 + 0.34, 0.58), (0, 0, 1), 0.052, 0.036, "PR_Brass", segs=8, rings=2)


def build_collar(M):
    ys = [3.86, 4.2, 4.5, 4.72, 4.78]
    rows = []
    for k, y in enumerate(ys):
        t = k / (len(ys) - 1)
        rx_, rz_ = lerp(0.78, 1.08, t), lerp(0.74, 0.98, t)
        row = []
        for i in range(25):
            a = lerp(radians(62), radians(298), i / 24)
            row.append((sin(a) * rx_, y, cos(a) * rz_))
        rows.append(row)
    M.grid(rows, "PR_Black", mat_fn=lambda i, j: "PR_Gold" if j >= 3 else "PR_Black")


def build_furnace(M):
    cx, cy = FURNACE
    zc = panel_z(0, cy)
    frame = [(0.9, -0.02), (0.9, 0.08), (0.94, 0.14), (1.0, 0.175), (1.05, 0.15), (1.085, 0.185),
             (1.13, 0.205), (1.18, 0.16), (1.215, 0.06), (1.225, -0.14), (1.12, -0.22)]
    M.lathe(frame, 96, "PR_Gold", center=(cx, cy, zc), axis="z",
            mat_fn=lambda i, j: "PR_Bronze" if j in (3, 4) else "PR_Gold")
    # Sunburst points on the frame face.
    for k in range(16):
        a = tau * k / 16 + tau / 32
        d = V(cos(a), sin(a), 0)
        M.spike(V(cx, cy, zc + 0.12) + d * 1.16, d, V(0, 0, 1), 0.2 if k % 2 else 0.3, 0.06, 0.04, 0.02,
                "PR_Gold")
    for k in range(12):
        a = tau * k / 12
        M.dome((cx + cos(a) * 1.035, cy + sin(a) * 1.035, zc + 0.16), (0, 0, 1), 0.028, 0.024, "PR_Brass",
               segs=8, rings=2)
    back = 0.66
    M.lathe([(FURNACE_R, zc + 0.02 - back), (FURNACE_R, 0.0)], 64, "PR_Iron",
            center=(cx, cy, back), axis="z")
    # Back plate with a radial grate.
    M.lathe([(FURNACE_R + 0.02, 0.0), (0.6, -0.01), (0.3, -0.02), (0.0, -0.02)], 48, "PR_Iron",
            center=(cx, cy, back), axis="z")
    for k in range(14):
        a = tau * k / 14
        M.box((cx + cos(a) * 0.62, cy + sin(a) * 0.62, back + 0.03),
              [(cos(a), sin(a), 0), (-sin(a), cos(a), 0), (0, 0, 1)], (0.26, 0.018, 0.03), "PR_Bronze")
    M.lathe([(0.98, 0.0), (0.98, 0.04), (0.92, 0.05)], 48, "PR_Brass", center=(cx, cy, back), axis="z")
    # Paper confetti caught in the works.
    rng = np.random.default_rng(7)
    for k in range(46):
        a = rng.uniform(0, tau)
        r = rng.uniform(0.42, 0.86)
        z = back + 0.06 + rng.uniform(0.0, 0.3) * (1 if r > 0.75 else 0.25)
        ang = rng.uniform(0, tau)
        tilt = rng.uniform(-0.7, 0.7)
        u = V(cos(ang), sin(ang), tilt).normalized()
        w = V(0, 0, 1)
        vv = w.cross(u).normalized()
        M.box((cx + cos(a) * r, cy + sin(a) * r, z), [u, vv, u.cross(vv)], (0.05, 0.035, 0.006),
              "PR_Confetti%d" % (k % 5))
    return zc


FRONT_GEARS = [  # angle, distance, pitch radius, teeth, spokes
    (140, 0.6, 0.24, 12, 4), (35, 0.6, 0.19, 10, 3), (-45, 0.62, 0.22, 11, 5), (-118, 0.6, 0.17, 9, 0)]


def build_gears(torso):
    cx, cy = FURNACE
    ring = Mesh()
    gear(ring, 26, 0.66, 0.74, 0.07, "PR_Gold", inner=0.44, face_mat="PR_Gold")
    ring.lathe([(0.47, -0.04), (0.5, 0.05), (0.56, 0.06), (0.6, 0.04)], 48, "PR_Bronze", axis="z")
    for k in range(6):
        a = tau * k / 6
        ring.dome((cos(a) * 0.58, sin(a) * 0.58, 0.04), (0, 0, 1), 0.03, 0.025, "PR_Bronze", segs=8, rings=2)
    ring.to_object("Gear_Ring", sharp=30, parent=torso, loc=(cx, cy, 0.84))
    names = "ABCD"
    for (deg, dist, r, teeth, spokes), nm in zip(FRONT_GEARS, names):
        g = Mesh()
        gear(g, teeth, r - 0.035, r + 0.04, 0.06, "PR_Gold", spokes=spokes, hub=0.055 if spokes else 0.0,
             rim=0.06, face_mat="PR_Brass" if nm in "BD" else "PR_Gold")
        if not spokes:
            g.lathe([(r - 0.09, -0.03), (r - 0.09, 0.035), (0.05, 0.04), (0.0, 0.04)], 24, "PR_Bronze",
                    axis="z")
        a = radians(deg)
        g.to_object("Gear_" + nm, sharp=30, parent=torso,
                    loc=(cx + cos(a) * dist, cy + sin(a) * dist, 1.16))


def build_buttons_chain(M):
    for y in (0.95, 0.52, 0.09):
        z = panel_z(0, y) + 0.03
        M.lathe([(0.11, -0.02), (0.115, 0.02), (0.095, 0.05), (0.06, 0.075), (0.0, 0.085)], 20, "PR_Gold",
                center=(0, y, z), axis="z")
        M.torus((0, y, z + 0.035), (1, 0, 0), (0, 1, 0), 0.07, 0.012, "PR_Bronze", segs=16, sides=6)
    path = catmull([(0.08, 0.52), (0.22, 0.24), (0.42, 0.13), (0.6, 0.27), (0.74, 0.6)], 10)
    length = sum((b - a).length for a, b in zip(path, path[1:]))
    count = int(length / 0.062)
    pts = densify(path, 0.004)
    acc = [0.0]
    for a, b in zip(pts, pts[1:]):
        acc.append(acc[-1] + (b - a).length)
    for k in range(count):
        target = (k + 0.5) * length / count
        i = min(range(len(acc)), key=lambda m: abs(acc[m] - target))
        p = pts[i]
        t2 = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        t = V(t2.x, t2.y, 0)
        z = panel_z(p.x, p.y) + 0.06
        side = V(0, 0, 1) if k % 2 else V(-t.y, t.x, 0)
        M.torus((p.x, p.y, z), t, side, 0.024, 0.009, "PR_Gold", segs=10, sides=5, stretch=1.45)
    end = path[-1]
    z = panel_z(end.x, end.y) + 0.08
    M.lathe([(0.0, 0.035), (0.11, 0.03), (0.135, 0.0), (0.13, -0.03), (0.0, -0.035)], 28, "PR_Gold",
            center=(end.x, end.y - 0.12, z), axis="z", mat_fn=lambda i, j: "PR_Lace" if j == 0 else "PR_Gold")
    M.dome((end.x, end.y + 0.03, z), (0, 1, 0), 0.03, 0.04, "PR_Gold", segs=10, rings=2)


def build_bow(torso):
    zf_bow = panel_z(0, 3.92) + 0.2
    B = Mesh()
    for s in (-1, 1):
        rows = []
        stations = [0.0, 0.08, 0.2, 0.34, 0.5, 0.66, 0.8, 0.92, 1.0]
        n_ang = 15
        for t in stations:
            row = []
            for k in range(n_ang):
                f = k / (n_ang - 1)
                a = radians(lerp(-36, 36, f))
                rho = 0.13 + t * 1.24 * (1 + 0.07 * cos(a * 5))
                pleat = (0.14 if k % 2 == 0 else -0.10) * t ** 0.8
                puff = 0.28 * sin(pi * t ** 0.9) - 0.06 * t
                row.append((s * (0.1 + rho * cos(a)), rho * sin(a) * (1 + 0.18 * t), pleat + puff))
            rows.append(row)
        cols = [list(c) for c in zip(*rows)]
        if s > 0:
            cols = cols[::-1]
        B.solid([list(r) for r in zip(*cols)], 0.04, "PR_Crimson", mat_side="PR_Knot",
                mat_fn=lambda i, j: "PR_Knot" if i % 2 else "PR_Crimson")
        # Pleated ribbon tail with a V-cut end.
        rows = []
        for t in np.linspace(0, 1, 9):
            c = V(s * lerp(0.06, 0.34, t), lerp(-0.1, -0.86, t), lerp(0.0, 0.05, t))
            hw = lerp(0.09, 0.14, t)
            row = []
            for k in range(7):
                f = k / 6
                notch = 0.1 * (1 - abs(f - 0.5) * 2) if t == 1.0 else 0.0
                row.append(c + V(lerp(-hw, hw, f), notch, 0.025 if k % 2 else -0.02))
            rows.append(row)
        B.solid(rows[::-1], 0.03, "PR_Crimson", mat_side="PR_Knot")
    rows = []
    for k, y in enumerate(np.linspace(-0.26, 0.26, 11)):
        bulge = 1.0 - 0.18 * (abs(y) / 0.26) ** 2 - (0.06 if k in (3, 7) else 0.0)
        rows.append([(sin(a) * 0.19 * bulge, y, 0.05 + cos(a) * 0.16 * bulge) for a in (tau * i / 28 for i in range(28))])
    B.grid(rows, "PR_Knot", closed=True)
    B.fan_cap(rows[0], (0, -0.27, 0.05), "PR_Knot", flip=True)
    B.fan_cap(rows[-1], (0, 0.27, 0.05), "PR_Knot")
    B.to_object("BowTie", sharp=35, parent=torso, loc=(0, 3.92, zf_bow))


def build_epaulette(torso, s):
    E = Mesh()
    tilt = rz(-0.55 * s)
    # Cascading pleated tiers, alternating black and gold, each gold-hemmed.
    # Each is a 240-degree cone opening toward the neck, so none crosses the chest.
    tiers = [(0.28, 0.85, 0.6, 0.32, "PR_Gold"), (0.45, 1.1, 0.4, 0.02, "PR_Black"),
             (0.62, 1.32, 0.16, -0.3, "PR_Gold"), (0.8, 1.5, -0.1, -0.62, "PR_Black")]
    centre = pi / 2 if s > 0 else -pi / 2
    arc = (centre - radians(120), centre + radians(120))
    for k, (rt, rb, yt, yb, mat) in enumerate(tiers):
        pleats = 16 + 3 * k
        rows = []
        for t in (0.0, 0.5, 0.88, 1.0):
            r = lerp(rt, rb, t)
            y = lerp(yt, yb, t)
            ring = pleat_ring(r, r * 0.82, y, pleats, 0.16 * t + 0.02, arc=arc)
            rows.append([tuple(tilt @ Vector(p)) for p in ring])
        if s < 0:
            rows = [r[::-1] for r in rows]
        E.grid(rows, mat, flat=True, flip=True,
               mat_fn=lambda i, j, m=mat: ("PR_Bronze" if m == "PR_Gold" else "PR_Gold") if j == 2 else m)
    # Upright fan crest facing forward, with a gold-centred rosette.
    for k, (r, z, mat) in enumerate(((0.86, -0.2, "PR_Black"), (0.64, -0.08, "PR_Gold"), (0.4, 0.02, "PR_Black"))):
        rows = []
        for t in (0.12, 0.6, 0.9, 1.0):
            row = []
            for i in range(2 * 14 + 1):
                a = radians(lerp(-8, 188, i / 28))
                rr = r * t * (1.0 if i % 2 == 0 else 0.9)
                zz = z + (0.05 if i % 2 == 0 else -0.04) * t
                row.append(tuple(rz(-0.28 * s) @ ry(0.6 * s) @ V(cos(a) * rr * s, 0.62 + sin(a) * rr, zz + 0.05)))
            rows.append(row)
        if s < 0:
            rows = [r[::-1] for r in rows]
        E.grid(rows, mat, flat=True,
               mat_fn=lambda i, j, m=mat: ("PR_Bronze" if m == "PR_Gold" else "PR_Gold") if j == 2 else m)
    c = rz(-0.28 * s) @ ry(0.6 * s) @ V(0, 0.68, 0.12)
    nrm = rz(-0.28 * s) @ ry(0.6 * s) @ V(0, 0, 1)
    E.dome(c, nrm, 0.17, 0.1, "PR_Gold", segs=18, rings=4)
    E.torus(c, nrm.orthogonal(), nrm.cross(nrm.orthogonal()), 0.19, 0.032, "PR_Bronze", segs=20, sides=6)
    E.to_object("Epaulette_" + ("L" if s > 0 else "R"), sharp=28, parent=torso, loc=(2.1 * s, 3.68, 0.05))


def build_coat():
    M = Mesh()
    y_top = 5.75
    ts = [0.0, 0.03, 0.08, 0.15, 0.23, 0.32, 0.42, 0.52, 0.62, 0.71, 0.8, 0.88, 0.94, 0.958, 1.0]
    P = 26
    rows = []
    for t in ts:
        # Cut away like a tail coat: closed at the sash, behind the hips at the
        # hem, so his thighs never come through the front panels.
        gap = radians(lerp(9, 104, t ** 0.5))
        ax = 1.52 + 2.62 * t ** 1.3
        bz = 1.03 + 2.0 * t ** 1.3
        depth = 0.045 + 0.23 * t ** 1.1
        row = []
        for i in range(2 * P + 1):
            phi = lerp(gap, tau - gap, i / (2 * P))
            k = 1.0 + (depth * 0.5 if i % 2 == 0 else -depth * 0.5)
            y_hem = (0.08 if i % 2 == 0 else 0.77) + 0.38 * (1.0 + sin(3 * phi))
            y = lerp(y_top, y_hem, t ** 0.97)
            row.append((sin(phi + 0.23 * t) * ax * k - 0.9 * t * t, y, cos(phi + 0.23 * t) * bz * k))
        rows.append(row)
    M.grid(rows, "PR_Coat", flat=True, flip=True, mat_fn=lambda i, j: "PR_Gold" if j == len(ts) - 2 else "PR_Coat")
    for edge in (0, -1):
        M.tube([r[edge] for r in rows], 0.045, "PR_Gold", sides=6)
    for i in range(4, P * 2, 4):
        M.tube([r[i] for r in rows[3:]], 0.024, "PR_Brass", sides=5, taper=lambda t: 0.25 + t)
    # Under-dress: finer plum pleats seen through the front of the coat.
    rows = []
    for t in np.linspace(0, 1, 16):
        ax = 1.36 + 1.72 * t ** 1.25
        bz = 0.97 + 1.82 * t ** 1.25
        depth = 0.055 + 0.14 * t
        y = lerp(5.5, 0.22, t)
        row = []
        for i in range(61):
            phi = radians(lerp(-75, 75, i / 60))
            k = 1.0 + (depth * 0.5 if i % 2 == 0 else -depth * 0.5)
            row.append((sin(phi) * ax * k, y - (0.05 if i % 2 == 0 and t == 1.0 else 0.0), cos(phi) * bz * k))
        rows.append(row)
    M.grid(rows, "PR_Knot", flat=True, flip=True,
           mat_fn=lambda i, j: "PR_Bronze" if j == 14 else ("PR_Knot" if i % 2 else "PR_Coat"))
    # Pleated coat-tails, split and flaring behind.
    for s in (-1, 1):
        top, tip = V(0.55 * s, 5.5, -1.02), V(1.5 * s, 0.32, -2.95)
        axis = tip - top
        lateral = V(s, 0, 0)
        normal = lateral.cross(axis).normalized() * s
        rows = []
        for t in np.linspace(0, 1, 15):
            hw = 0.5 * (1 + 0.5 * sin(pi * min(t * 1.4, 1))) * (1 - t ** 3)
            row = []
            for k in range(9):
                f = k / 8
                pleat = (0.07 if k % 2 == 0 else -0.05) * (0.3 + t)
                bow = 0.22 * sin(pi * f) * t
                row.append(top + axis * t + lateral * lerp(-hw, hw, f) + normal * (pleat + bow))
            rows.append(row)
        if s < 0:
            rows = [r[::-1] for r in rows]
        M.solid(rows, 0.045, "PR_Coat", mat_side="PR_Gold",
                mat_fn=lambda i, j: "PR_Gold" if i in (0, 7) else "PR_Coat")
    # Sash with gold piping and a sun buckle.
    rows = []
    for k, y in enumerate((5.1, 5.16, 5.24, 5.5, 5.58, 5.64)):
        r = 1.0 + (0.05 if k in (1, 4) else 0.03)
        a, b = TORSO_A(y - 5.2) * r * 1.02, TORSO_BF(y - 5.2) * r * 1.03
        rows.append([(sin(t) * a, y, cos(t) * (b if cos(t) > 0 else TORSO_BB(y - 5.2) * r * 1.03))
                     for t in (tau * i / 96 for i in range(96))])
    M.grid(rows, "PR_Black", closed=True, mat_fn=lambda i, j: "PR_Gold" if j in (0, 1, 3, 4) else "PR_Black")
    fracture(M, rows[-1], -0.32)
    bz = TORSO_BF(0.17) * 1.06 + 0.04
    M.lathe([(0.0, 0.06), (0.15, 0.055), (0.22, 0.02), (0.23, -0.03)], 32, "PR_Gold", center=(0, 5.37, bz), axis="z")
    for k in range(12):
        a = tau * k / 12
        d = V(cos(a), sin(a), 0)
        M.spike(V(0, 5.37, bz + 0.01) + d * 0.2, d, V(0, 0, 1), 0.16 if k % 2 else 0.24, 0.05, 0.03, 0.015, "PR_Gold")
    return M.to_object("Coat", sharp=30)


def build_body():
    torso_mesh = Mesh()
    build_torso(torso_mesh)
    build_waistcoat(torso_mesh)
    build_lapels(torso_mesh)
    build_collar(torso_mesh)
    zc = build_furnace(torso_mesh)
    build_buttons_chain(torso_mesh)
    torso = torso_mesh.to_object("Torso", sharp=32, loc=(0, 5.2, 0))
    build_gears(torso)
    build_bow(torso)
    for s in (-1, 1):
        build_epaulette(torso, s)
    build_coat()
    build_sleeve()
    print("FURNACE_FRONT_Z", round(zc, 4))
    return "proprietor_body"


# --- THE HANDS ---------------------------------------------------------------

FINGERS = [  # x, knuckle y, length, radius, spread, reach bends, conducting bends
    ("Index", 0.47, 0.73, 1.69, 0.153, 0.32, (-0.1, 0.19, 0.23), (-0.23, 0.04, 0.15)),
    ("Middle", 0.155, 0.82, 1.86, 0.164, 0.085, (-0.06, 0.26, 0.32), (-0.11, 0.31, 0.25)),
    ("Ring", -0.16, 0.79, 1.68, 0.15, -0.15, (0.06, 0.38, 0.4), (0.27, 0.72, 0.48)),
    ("Pinky", -0.45, 0.66, 1.38, 0.133, -0.43, (0.16, 0.5, 0.45), (0.12, 0.48, 0.31)),
]
SEG_FRAC = (0.43, 0.305, 0.265)


def finger_segment(L, r0, r1, distal, signet=False):
    M = Mesh()
    # A dark universal joint, stepped gold ferrule, and raised dorsal ridge.
    M.lathe([(r0 * r, r0 * h) for r, h in ((0.32, -0.82), (0.89, -0.47), (1.0, 0), (0.85, 0.62))],
            12, "PR_Shadow", sz=0.88)
    for side in (-1, 1):
        M.dome((side * r0 * 0.85, 0, 0), (side, 0, 0), r0 * 0.52, r0 * 0.27, "PR_Brass", 8, 2, True)
    profile = [(0, 0.98), (0.09, 1.13), (0.16, 1.13), (0.21, 0.94), (0.3, 1.0)]
    profile += ([(0.56, 0.72), (0.82, 0.38), (1.15, 0.022)] if distal else
                [(0.66, 0.8), (0.81, 0.96), (0.88, 0.98), (0.95, r1 / r0 * 0.78)])
    rows = []
    for t, r in profile:
        hook = r0 * 1.6 * t ** 3 if distal else 0
        rows.append([V(r0 * r * sin(a), L * t, hook + r0 * r * cos(a) * (1.21 if k == 5 else 0.84))
                     for k, a in enumerate(tau * i / 10 for i in range(10))])
    M.grid(rows, "PR_Gold", closed=True, flat=True,
           mat_fn=lambda i, j: "PR_Bronze" if j in (0, 2, 6) or i in (2, 7) else "PR_Gold")
    if distal:
        M.fan_cap(rows[-1], sum(rows[-1], V(0)) / 10, "PR_Gold", flat=True)
    else:
        fracture(M, rows[-1], -0.3 * r1)
    fracture(M, [V(0.32 * r0 * sin(a), -0.82 * r0, 0.282 * r0 * cos(a))
                 for a in (tau * i / 12 for i in range(12))], 0.22 * r0)
    if signet:
        y = L * 0.47
        M.lathe([(0.16, y - 0.13), (0.209, y - 0.1), (0.209, y + 0.1), (0.16, y + 0.13)], 20, "PR_Brass")
        # The back of the outstretched hand faces the viewer. A star-cut
        # ruby sits inside a black enamel surround and scalloped gold bezel.
        c = V(0, y, -0.18)
        M.lathe([(0.155, -0.12), (0.29, -0.11), (0.31, -0.085), (0.26, 0.015), (0.14, 0.08)],
                16, "PR_Gold", center=c, axis="z", mat_fn=lambda i, j: "PR_Black" if j == 0 else "PR_Gold")
        M.torus(c - V(0, 0, 0.13), V(1), V(0, 1), 0.212, 0.031, "PR_Gold", 16, 6)
        for k in range(12):
            a = tau * k / 12
            M.spike(c + V(0.21 * cos(a), 0.21 * sin(a), -0.13), V(cos(a), sin(a)), V(0, 0, -1),
                    0.13 if k % 3 == 0 else 0.083, 0.041, 0.04, 0.03, "PR_Gold")
        M.lathe([(0.0, -0.239), (0.102, -0.235), (0.19, -0.16), (0.17, -0.105)],
                10, "PR_Signet", center=c, axis="z", flat=True)
    return M


def build_palm(M, side):
    A, B, C = 0.72, 0.84, 0.255
    rows = []
    for j in range(29):
        v = lerp(-pi / 2, pi / 2, j / 28)
        row = []
        for i in range(44):
            u = tau * i / 44
            cv = sgnpow(cos(v), 0.7)
            x = A * cv * sgnpow(sin(u), 0.62)
            y = B * sgnpow(sin(v), 0.7)
            z = C * cv * sgnpow(cos(u), 0.62)
            taper = lerp(0.8, 1.0, clamp01((y + B) / (2 * B)))
            x *= taper
            z *= 0.78 if z > 0 else 1.0
            p = Vector((x, y, z))
            n = Vector((x / A ** 2, y / B ** 2, z / C ** 2)).normalized()
            h = 0.0
            if z < 0:  # back of the hand: knuckle guards and plate seams
                for name, fx, fy, *_ in FINGERS:
                    h += 0.07 * math.exp(-0.5 * (((x - fx * side) / 0.1) ** 2 + ((y - fy + 0.06) / 0.08) ** 2))
                for gy in (0.1, 0.44):
                    h -= 0.022 * math.exp(-0.5 * ((y - gy) / 0.018) ** 2)
                h += 0.03 * math.exp(-0.5 * ((x / 0.35) ** 2 + ((y - 0.25) / 0.3) ** 2))
            else:  # palm: thenar and heel pads, cupped centre
                h += 0.13 * math.exp(-0.5 * (((x - 0.42 * side) / 0.2) ** 2 + ((y + 0.34) / 0.28) ** 2))
                h += 0.08 * math.exp(-0.5 * (((x + 0.42 * side) / 0.19) ** 2 + ((y + 0.4) / 0.26) ** 2))
                h -= 0.06 * math.exp(-0.5 * ((x / 0.28) ** 2 + ((y - 0.08) / 0.26) ** 2))
                for name, fx, fy, *_ in FINGERS:
                    h += 0.06 * math.exp(-0.5 * (((x - fx * side) / 0.12) ** 2 + ((y - 0.6) / 0.08) ** 2))
                for cy, ax_ in ((0.34, 0.25), (0.0, -0.15)):
                    h -= 0.022 * math.exp(-0.5 * ((y - cy - ax_ * x * side) / 0.02) ** 2)
            row.append(tuple(p + n * h))
        rows.append(row)

    def mat(i, j):
        y, z = rows[j][i][1], rows[j][i][2]
        return "PR_Bronze" if z < -0.1 and (abs(y - 0.1) < 0.03 or abs(y - 0.44) < 0.03) else "PR_Gold"

    M.grid(rows, "PR_Gold", closed=True, mat_fn=mat)
    # Inside the hand, a recessed socket with a fractured enamel sun inlay.
    surface = M.bvh()
    for k in range(12):
        a = tau * k / 12
        d = V(cos(a), sin(a))
        path = [d * r for r in np.linspace(0.18, 0.51 if k % 2 else 0.39, 12)]
        surface_ribbon(M, surface, path, np.linspace(0.059, 0.005, 12), 0.007, "PR_Shadow")
        surface_ribbon(M, surface, path, np.linspace(0.036, 0.002, 12), 0.012, "PR_Brass")
    M.lathe([(0, 0.25), (0.094, 0.241), (0.137, 0.215), (0.176, 0.249),
             (0.214, 0.224), (0.224, 0.115)], 24, "PR_Brass", axis="z", flat=True,
            mat_fn=lambda i, j: "PR_Iron" if j in (0, 1) else ("PR_Gold" if j == 3 else "PR_Bronze"))
    for _, x, y, _, r, *_ in FINGERS:
        M.dome((x, y - 0.1, -0.14), (0, 0, -1), r, 0.157, "PR_Brass", 10, 3, True)
        path = catmull([(x * 0.38, -0.66, -0.195), (x * 0.74, -0.13, -0.274),
                        (x * 0.92, 0.31, -0.257), (x, y - 0.12, -0.235)])
        M.tube(path, 0.048, "PR_Bronze", sides=6, taper=lambda t: 0.22 + t, flat=True)


def build_cuff(M):
    band = [(0.55, -0.7), (0.63, -0.75), (0.66, -0.8), (0.63, -0.86), (0.67, -0.92), (0.68, -0.99),
            (0.65, -1.05), (0.58, -1.09)]
    M.lathe([(r, h) for r, h in band], 40, "PR_Brass", sz=0.7,
            mat_fn=lambda i, j: "PR_Bronze" if j in (2, 3) else "PR_Brass")
    for k in range(10):
        a = tau * k / 10
        M.dome((sin(a) * 0.68, -0.955, cos(a) * 0.68 * 0.7), (sin(a), 0, cos(a) * 0.7), 0.03, 0.025, "PR_Gold",
               segs=8, rings=2)
    for layer, (r0, r1, y1, ph) in enumerate(((0.6, 1.04, -1.52, 0.0), (0.58, 0.9, -1.4, 0.07))):
        rows = []
        for t in (0.0, 0.35, 0.7, 0.92, 1.0):
            r = lerp(r0, r1, t ** 0.85)
            depth = 0.03 + 0.14 * t

            def yfn(i, a, t=t):
                return lerp(-1.0, y1, t) + (0.04 * cos(a * 26) * t if i % 2 == 0 else 0.0)

            rows.append(pleat_ring(r, r * 0.74, 0, 24, depth, phase=ph, yfn=yfn))
        M.grid(rows, "PR_Lace", closed=True, flat=True, flip=True,
               mat_fn=lambda i, j, L=layer: "PR_Gold" if j == 3 and L == 0 else "PR_Lace")
    M.lathe([(0.47, -1.55), (0.47, -0.9)], 20, "PR_Coat", sz=0.72)
    fracture(M, [(0.47 * sin(a), -1.55, 0.3384 * cos(a)) for a in (tau * i / 20 for i in range(20))], 0.17)


def build_hand(side):
    palm = Mesh()
    build_palm(palm, 1)
    build_cuff(palm)
    if side < 0:
        palm.v = [(-x, y, z) for x, y, z in palm.v]
        palm.f = [tuple(reversed(f)) for f in palm.f]
    root = palm.to_object("Hand", sharp=40)
    for name, fx, fy, length, r0, splay, reach, conduct in FINGERS:
        rest = reach if side > 0 else conduct
        parent = root
        loc = (fx * side, fy, -0.02)
        r = r0
        for k in range(3):
            L = length * SEG_FRAC[k]
            r1 = r * (0.86 if k < 2 else 0.72)
            seg = finger_segment(L, r, r1, k == 2, signet=(name == "Middle" and k == 0 and side > 0))
            rot = (rz(-splay * side) @ rx(rest[0])) if k == 0 else rx(rest[k])
            parent = seg.to_object("%s_%d" % (name, k + 1), sharp=40, parent=parent, rot=rot, loc=loc)
            loc = (0, L, 0)
            r = r1
    parent = root
    loc = (0.5 * side, -0.36, 0.12)
    r = 0.215
    for k, (L, curl) in enumerate(((0.54, 0.19), (0.46, 0.24), (0.39, 0.27))):
        r1 = r * (0.86 if k < 2 else 0.74)
        seg = finger_segment(L, r, r1, k == 2)
        rot = (rz(-0.98 * side) @ ry(-0.6 * side) @ rx(curl)) if k == 0 else rx(curl)
        parent = seg.to_object("Thumb_%d" % (k + 1), sharp=40, parent=parent, rot=rot, loc=loc)
        loc = (0, L, 0)
        r = r1
    return "proprietor_hand_r" if side > 0 else "proprietor_hand_l"


# --- THE WING ----------------------------------------------------------------

def feather(M, root, tip, hw, layer, leading):
    """A swept blade with mountain and valley folds, narrowing to a gilded point."""
    axis = tip - root
    across = V(-axis.y, axis.x, 0).normalized()
    rows = []
    for t, w in ((0, 0.075), (0.27, 0.64), (0.56, 1), (0.76, 0.8), (0.94, 0.27), (1, 0.008)):
        # Broad lower vane and a swept tip. Offset the overlapping rows
        # in depth so that the ridges cast clean, continuous shadows.
        center = root + axis * t + V(0, 0.11, 0.14) * sin(t * pi) * hw
        rows.append([center + (across * u + V(0, 0, h)) * hw * w for u, h in
                     ((0.88, 0.02), (0.81, 0.014), (0.28, -0.14), (0, 0.26),
                      (-0.55, -0.14), (-1.03, 0.016), (-1.10, 0.04))])

    def finish(i, j):
        if (j >= 2 and i == 5) or (i == 0 and j >= (1 if leading else 4)):
            return "PR_Selvedge"
        if i in (1, 3):
            return "PR_Fold" if layer != 1 or i == 3 else "PR_Coat"
        return "PR_Wing"

    M.solid(rows, 0.052, "PR_Wing", mat_side="PR_Wing", mat_fn=finish)
    ridge = [row[3] for row in rows[1:]]
    M.tube(ridge, 0.032 if layer == 0 else 0.022, "PR_Brass", sides=5,
           taper=lambda t: 0.14 + 0.86 * sin(pi * t), flat=True)


def build_wing():
    M = Mesh()
    # Three overlapping fans: long flight feathers, a scissor-cut mantle
    # and short coverts. Everything grows outboard of the shoulder hinge.
    fans = [
        [(10.7, 8.8), (14.9, 8.45), (17.9, 7.1), (19.1, 4.35), (18.2, 1.25),
         (16.5, -1.65), (13.4, -3.8), (10.1, -4.45), (7.15, -3.95)],
        [(8.55, 7.35), (11.9, 6.95), (14.6, 5.55), (15.55, 3.15), (14.5, 0.6),
         (12.3, -1.65), (9.25, -2.6), (6.25, -2.8)],
        [(5.35, 5.35), (8.45, 5.2), (10.75, 4.0), (11.05, 2.1), (9.7, 0.18),
         (7.4, -1.1), (4.9, -1.85)],
    ]
    for layer, tips in enumerate(fans):
        for k, (x, y) in enumerate(tips):
            f = k / (len(tips) - 1)
            z = -1.65 + layer * 0.89 - 0.16 * k
            root = V((2 - layer) * (1.4 - f), (0.55 - f) * (2 - layer) * 1.05, z * 0.55)
            feather(M, root, V(x, y, z), (1.94, 1.49, 1.12)[layer], layer, k == 0)
    # The broken hinge is visible as the fan peels away from the coat.
    M.lathe([(0.18, 0.43), (0.4, 0.42), (0.55, 0.26), (0.6, -0.65),
             (0.45, -0.8), (0.17, -0.76), (0.18, 0.43)], 24, "PR_Iron", axis="z",
            mat_fn=lambda i, j: "PR_Brass" if j in (1, 3) or i % 4 == 0 else "PR_Iron")
    for k in range(12):
        a = tau * k / 12
        d = V(cos(a), sin(a))
        M.spike(d * 0.39 + V(0, 0, 0.29), d, V(0, 0, 1), 0.46 + 0.2 * sin(5 * k),
                0.116, 0.13, 0.24, "PR_Bronze" if k % 3 else "PR_Brass")
    M.to_object("OrigamiWing", sharp=30)
    return "proprietor_wing"


# --- THE CRANE ---------------------------------------------------------------

def build_crane():
    M = Mesh()
    F, Bk, T, D = V(0, 0.02, -0.32), V(0, 0.02, 0.34), V(0, 0.2, 0.0), V(0, -0.16, 0.02)
    for s in (-1, 1):
        S = V(0.11 * s, 0.04, 0.0)
        for tri in ((F, T, S), (T, Bk, S), (Bk, D, S), (D, F, S)):
            M.face([M.add([p]) for p in (tri if s > 0 else tri[::-1])], "PR_CranePaper", True)
        Wf, Wb = V(0, 0.14, -0.2), V(0, 0.14, 0.24)
        Lp, Tp = V(0.46 * s, 0.44, -0.15), V(0.97 * s, 0.8, 0.21)
        Ct, keel = V(0.43 * s, 0.19, 0.13), V(0.3 * s, 0.15, 0.34)
        # Cut gold directly into each facet so the creases read from either
        # side and never fight the paper at grazing angles.
        for a, b, c, mat in ((Wf, Lp, Ct, "PR_CraneFold"), (Lp, Tp, Ct, "PR_CranePaper"),
                              (Tp, keel, Ct, "PR_CraneFold"), (keel, Wb, Ct, "PR_CranePaper"),
                              (Wb, Wf, Ct, "PR_CranePaper")):
            i = M.add([a, b, a.lerp(c, 0.14), b.lerp(c, 0.14), c])
            M.face((i, i+1, i+3, i+2), "PR_CraneGold", True)
            M.face((i+2, i+3, i+4), mat, True)
        M.tube([Wf, Ct, Tp], 0.014, "PR_CraneGold", sides=3, flat=True, closed_ends=False)
        M.face([M.add([p]) for p in (Wf, Wb, S)], "PR_CranePaper", True)
    for base, apex, mat in (((V(0.085, 0.09, -0.2), V(-0.085, 0.09, -0.2), V(0, -0.05, -0.3)), V(0, 0.7, -0.57), "PR_CranePaper"),
                            ((V(0.03, 0.06, 0.26), V(-0.03, 0.06, 0.26), V(0, -0.05, 0.32)), V(0, 0.54, 0.7), "PR_CranePaper"),
                            ((V(0.044, 0.71, -0.57), V(-0.044, 0.71, -0.57), V(0, 0.55, -0.48)), V(0, 0.51, -0.86), "PR_CraneGold")):
        a, b, c = base
        for tri in ((a, b, apex), (b, c, apex), (c, a, apex), (a, c, b)):
            M.face([M.add([p]) for p in tri], mat, True)
    M.tube([(0, 0.02, -0.32), (0, 0.69, -0.57)], 0.019, "PR_CraneGold", sides=3, flat=True)
    M.tube([(0, 0.02, 0.32), (0, 0.54, 0.7)], 0.012, "PR_CraneGold", sides=3, flat=True)
    M.to_object("OrigamiCrane", sharp=1)
    return "origami_crane"


# --- FACTORY PERIMETER --------------------------------------------------------

def build_ruin():
    """Three recessed boiler bays and a broken gallery."""
    make_material("RW_Mortar", "332B40", roughness=0.92)
    make_material("RW_Brick", "79505A", roughness=0.85)
    make_material("RW_Ash", "5F5169", roughness=0.8)
    make_material("RW_Stone", "988298", roughness=0.73)
    make_material("RW_Lattice", "271B2B", 0.48, 0.44)
    make_material("RW_Glass", "CE541B", 0.12, 0.25, "FF8024", 1.1)
    rng = np.random.default_rng(112)
    wall, brick = Mesh(), Mesh()
    axes = (V(1), V(0, 1), V(0, 0, 1))

    def block(mesh, x, y, z, w, h, d, mat="RW_Stone"):
        mesh.box((x, y, z), axes, (w / 2, h / 2, d / 2), mat)

    def arch(x, y, radius, depth, count, missing=()):
        # Individual radial voussoirs with a proud keystone and bevelled face.
        for k in range(count):
            if k in missing:
                continue
            key = k == count // 2
            z = 1.12 + (0.19 if key else rng.uniform(0, 0.075))
            outer = radius + depth + (0.14 if key else 0)
            profile = [(radius, -0.6), (radius, z - 0.065), (radius + 0.065, z),
                       (outer - 0.055, z), (outer, z - 0.065), (outer, -0.6), (radius, -0.6)]
            rows = [[(x + r * cos(a), y + r * sin(a), h) for a in
                     (pi * (k + 0.022) / count, pi * (k + 0.978) / count)] for r, h in profile]
            mat = "RW_Stone" if key or k % 3 else "RW_Ash"
            wall.grid(rows, mat, flat=True)
            for i in range(2):
                wall.face([wall.add([row[i]]) for row in (rows[:-1] if i else rows[-2::-1])], mat, True)

    block(wall, 0, 3.97, -0.52, 11.8, 8.12, 1.42, "RW_Mortar")
    block(wall, 0, 0.47, 0.5, 11.9, 1.12, 1.65, "RW_Ash")
    block(wall, 0, 1.0, 0.68, 11.95, 0.23, 1.68)
    for x in (-3.9, 0, 3.9):
        spring, radius = 5.6, 1.23
        # Glass and cast iron tracery are recessed by nearly a metre.
        block(wall, x, 3.39, 0.235, 2.46, 4.46, 0.07, "RW_Glass")
        crown = [V(x + radius * cos(k * pi / 16), spring + radius * sin(k * pi / 16), 0.27)
                 for k in range(17)]
        center = V(x, spring, 0.27)
        for a, b in zip(crown, crown[1:]):
            wall.face([wall.add([v]) for v in (center, a, b)], "RW_Glass", True)
        arch(x, spring, radius, 0.39, 13)
        for side in (-1, 1):
            block(wall, x + side * 1.405, 3.34, 0.62, 0.36, 4.55, 1.0, "RW_Ash")
            block(wall, x + side * 1.46, spring, 0.74, 0.58, 0.28, 1.07)
        for k in (-1, 0, 1):
            block(wall, x + k * 0.615, 3.38, 0.45, 0.105 if k else 0.16, 4.48, 0.21, "RW_Lattice")
        for k in range(5):
            block(wall, x, 1.98 + 0.905 * k, 0.45, 2.48, 0.095 if k < 4 else 0.18, 0.22, "RW_Lattice")
        for k in (3, 6, 8, 10, 13):
            wall.tube([center + V(0, 0, 0.18), crown[k] + V(0, 0, 0.18)], 0.064, "RW_Lattice", 5)
        wall.torus((x, spring, 0.54), V(1), V(0, 1), 0.43, 0.075, "RW_Lattice", 14, 5)
        # Above the lintel a ruined open arcade silhouettes against the clouds.
        arch(x, 11.1, 1.52, 0.52, 15, {3, 4, 5, 6, 7, 8, 9} if x < 0 else ({8, 9} if x > 0 else ()))
        for j in range(6):
            for k in range(5):
                u = (k - 2) * 0.77 + (0.15 if j % 2 else -0.15)
                v = 5.78 + 0.345 * j
                if math.hypot(u, v - spring) > 1.73:
                    block(brick, x + u, v, 0.45, 0.73, 0.31, rng.uniform(0.65, 0.97), "RW_Brick")
    for y, h, depth in ((7.69, 0.28, 2.47), (7.97, 0.37, 2.15), (8.26, 0.21, 2.8)):
        block(wall, 0, y, 0, 11.94, h, depth, "RW_Ash" if h > 0.3 else "RW_Stone")
    for i, x in enumerate((-5.85, -1.95, 1.95, 5.85)):
        block(wall, x, 5.5, 0.15, 0.79, 11.2, 1.82, "RW_Brick")
        for y in (1.3, 5.48, 8.55, 10.9):
            block(wall, x, y, 0.21, 1.07, 0.31, 2.22)
        for k in range((28, 31, 35, 30)[i]):
            mat = "RW_Ash" if rng.random() < 0.26 else "RW_Brick"
            block(brick, x, k * 0.415 + 0.2, 0.21, rng.uniform(0.74, 0.88), 0.386, rng.uniform(1.83, 2.07), mat)
    for _ in range(24):
        angle = rng.uniform(-0.75, 0.75)
        brick.box((rng.uniform(-5.6, 5.6), 0.25, rng.uniform(1.6, 3.9)),
                  [rz(angle) @ ry(angle * 2) @ v for v in axes], (rng.uniform(0.31, 0.8), 0.38, 0.55), "RW_Ash")
    wall.to_object("Arcade")
    brick.to_object("Brickwork")

    return "ruin_facade"


def foundry_palette():
    # Cool bodies, warm worn edges. A little self-light survives the storm fog.
    make_material("FW_Iron", "393045", 0.46, 0.58)
    make_material("FW_Rust", "95533B", 0.32, 0.61)
    make_material("FW_Brass", "CD913E", 0.52, 0.39, "DC742A", 0.16)
    make_material("FW_Gilt", "FFD47E", 0.47, 0.34, "FFC05D", 0.44)
    make_material("FW_Soot", "1B1525", 0.17, 0.83)


def wheel_point(a, r, z):
    return V(r * cos(a), r * sin(a), z)


def broken_arc(M, a, b, inner, outer, depth, z, mat):
    """Rolled lip on a cast arc, chipped through the section at both ends."""
    w = min(0.12, (outer - inner) * 0.24, depth * 0.22)
    section = [(inner, 0), (inner, depth - w), (inner + w, depth),
               (outer - w, depth), (outer, depth - w), (outer, 0)]
    rows = []
    steps = math.ceil((b - a) * outer / 0.55)
    for k in range(steps + 1):
        row = []
        for q, (r, h) in enumerate(section):
            chip = (0.4 * sin(3.8 * q + k) / outer) if k in (0, steps) else 0
            row.append(wheel_point(lerp(a, b, k / steps) + chip, r, z + h))
        rows.append(row)
    M.grid(rows, mat, closed=True, mat_fn=lambda i, j: "FW_Rust" if i == 5 else mat)
    for end in (0, -1):
        M.fan_cap(rows[end], sum(rows[end], V(0)) / len(section), "FW_Rust", flip=end == 0, flat=True)


def cog_teeth(M, n, r, height, arcs):
    # Crown each tooth along the rim, then bevel both sides of the cast blank.
    for k in range(n):
        a = tau * k / n
        if not any(lo <= a < hi for lo, hi in arcs):
            continue
        h = height * (0.48 if k % 13 == 3 else 1)
        rows = []
        for f, width in ((0, 0.4), (0.25, 0.29), (0.72, 0.23), (0.94, 0.17), (1, 0.13)):
            d = 0.4 if f < 0.9 else 0.34
            row = []
            for u, v in ((-1, -0.71), (-1, 0.71), (-0.74, 1), (0.74, 1),
                         (1, 0.71), (1, -0.71), (0.74, -1), (-0.74, -1)):
                t = a + (u * width + 0.07 * f * f) * tau / n
                row.append(wheel_point(t, r + f * h, v * d))
            rows.append(row)
        M.grid(rows, "FW_Rust", closed=True, flat=True,
               mat_fn=lambda i, j: "FW_Brass" if i in (1, 3) or j == 3 else "FW_Rust")
        tip = M.add(rows[-1])
        M.face(range(tip, tip + len(rows[-1])), "FW_Brass", True)


def spindle(M, r, angles, snapped):
    # Dog-legged, fluted spokes widen into shoes at the rim.
    for k, deg in enumerate(angles):
        a = radians(deg)
        d, t = wheel_point(a, 1, 0), wheel_point(a + pi / 2, 1, 0)
        broken = k in snapped
        reach = r * (0.51 + 0.085 * (k % 3)) if broken else r
        rows = []
        for f, w in ((0.1, 0.54), (0.24, 0.4), (0.68, 0.25), (0.89, 0.29), (1, 0.48)):
            row = []
            for i, (u, z) in enumerate(((-1, -0.26), (-1, 0.25), (-0.7, 0.34), (-0.35, 0.28),
                                        (0, 0.39), (0.35, 0.28), (0.7, 0.34), (1, 0.25), (1, -0.26))):
                chip = 0.38 * sin(4 * i + k) if broken and f == 1 else 0
                row.append(d * (f * reach + chip) + t * (u * w + 0.23 * sin(f * pi)) + V(0, 0, z))
            rows.append(row)
        M.grid(rows, "FW_Iron", closed=True, flat=True,
               mat_fn=lambda i, j: "FW_Brass" if i in (1, 3, 4, 6) else "FW_Iron")
        M.fan_cap(rows[-1], d * reach, "FW_Rust", flat=True)
        if broken:
            M.spike(d * (reach - 0.38), d, V(0, 0, 1), 1.06, 0.21, 0.27, 0.28, "FW_Brass")
    M.lathe([(0.36, 0.98), (0.51, 1.02), (0.62, 0.94), (0.72, 0.63), (1.24, 0.63),
             (1.36, 0.53), (1.36, -0.47), (1.2, -0.6), (0.36, -0.6), (0.36, 0.98)],
            40, "FW_Iron", axis="z", mat_fn=lambda i, j: "FW_Brass" if j in (0, 1, 4, 6) else "FW_Iron")
    for i in range(10):
        c = wheel_point(tau * i / 10, 1, 0.62)
        M.lathe([(0.0, 0.17), (0.107, 0.17), (0.14, 0.13), (0.14, -0.02)], 6,
                "FW_Gilt", center=c, axis="z", flat=True)


def chapter_mark(M, hour, a):
    # Stroke letters give a consistent silhouette without a font dependency.
    numeral = ("XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI")[hour]
    up, right = wheel_point(a, 1, 0), wheel_point(a - pi / 2, 1, 0)
    widths = [0.26 if letter == "I" else 0.62 for letter in numeral]
    x = -sum(widths) * 0.5
    for letter, w in zip(numeral, widths):
        c = up * 10.02 + right * (x + w * 0.5) + V(0, 0, 0.53)
        for side in ([0] if letter == "I" else [-1, 1]):
            p = c + up * 0.59 + right * (side * 0.238)
            q = c - up * 0.59 - right * (side * 0.238 if letter == "X" else 0)
            M.tube([p, q], 0.095 if side <= 0 else 0.066, "FW_Gilt", sides=5, flat=True)
            for tip in (p, q):
                M.tube([tip - right * 0.104, tip + right * 0.104], 0.051, "FW_Gilt", sides=4, flat=True)
        x += w


def build_clockwheel():
    foundry_palette()
    M = Mesh()
    arcs = [(radians(a), radians(b)) for a, b in ((0, 105), (133, 224), (253, 289), (326, 360))]
    # One arc crosses zero. The gap at eleven leaves the XII intact.
    for lo, hi in [(radians(-34), radians(105)), *arcs[1:3]]:
        broken_arc(M, lo, hi, 8.86, 11.15, 0.96, -0.52, "FW_Iron")
        for r, w in ((8.75, 0.43), (10.89, 0.39)):
            broken_arc(M, lo + 0.025, hi - 0.028, r, r+w, 0.38, 0.32, "FW_Brass")
        broken_arc(M, lo + 0.08, hi - 0.05, 8.32, 8.5, 0.32, -0.1, "FW_Brass")
    cog_teeth(M, 60, 11, 0.77, arcs)
    spindle(M, 9.1, [3, 50, 94, 119, 163, 214, 267, 305], {1, 3, 7})
    for k in range(60):
        a = radians((90 - 6 * k) % 360)
        if not any(lo <= a < hi for lo, hi in arcs):
            continue
        if k % 5 == 0:
            chapter_mark(M, k // 5, a)
        elif k % 5 in (2, 3):
            M.tube([wheel_point(a, 10.47, 0.48), wheel_point(a, 10.81, 0.48)], 0.067, "FW_Brass", 4, flat=True)
    for sign in (-1, 1):
        c = V(sign * 11.45, -12.8, -1.53)
        M.lathe([(1.81, 0), (1.8, 2), (1.45, 2.4), (1.1, 11.8), (1.4, 12.1), (1.35, 12.56),
                 (0.95, 12.65), (0.9, 13.5), (0.48, 13.9)], 8, "FW_Iron", center=c, flat=True,
                mat_fn=lambda i, j: "FW_Rust" if j in (1, 4, 6) else "FW_Iron", cap=True)
    M.to_object("ShatteredClockwheel", sharp=34)
    return "boss_clockwheel"


def build_foundry_gears():
    foundry_palette()
    for small in (False, True):
        M = Mesh()
        r = 4.45 if small else 6.74
        spans = ((-26, 53), (78, 194), (207, 307)) if small else ((-18, 99), (132, 245), (268, 318))
        arcs = [(radians(a), radians(b)) for a, b in spans]
        for lo, hi in arcs:
            broken_arc(M, lo, hi, r - 1.02, r, 0.96, -0.48, "FW_Rust")
            broken_arc(M, lo + 0.02, hi - 0.02, r - 0.87, r - 0.65, 0.24, 0.36, "FW_Brass")
            for a in np.linspace(lo + 0.11, hi - 0.11, 6):
                M.dome(wheel_point(a, r - 0.35, 0.46), V(0, 0, 1), 0.112, 0.112, "FW_Gilt", 6, 2, True)
        cog_teeth(M, 19 if small else 27, r - 0.09, 0.94, arcs + [(tau + arcs[0][0], tau)])
        spindle(M, r - 0.76, range(0, 360, 60 if small else 45), {1, 4} if small else {3, 7})
        # A second, seized reduction gear in front of each broken wheel.
        # Its offset shaft is pinned into a surviving spoke.
        axis = radians(120 if small else 225)
        c = wheel_point(axis, r * 0.65, 0.94)
        start = len(M.v)
        pitch = 1.28 if small else 1.92
        gear(M, 12 if small else 16, pitch, pitch + 0.39, 0.46, "FW_Iron",
             spokes=5, hub=0.4, rim=0.34, face_mat="FW_Brass")
        M.lathe([(0.08, 0.47), (0.21, 0.48), (0.265, 0.4), (0.265, -0.98),
                 (0.08, -0.98), (0.08, 0.47)], 8, "FW_Rust", axis="z", flat=True,
                mat_fn=lambda i, j: "FW_Gilt" if j in (0, 1) else "FW_Rust")
        M.v[start:] = [tuple(Vector(p) + c) for p in M.v[start:]]
        M.to_object("Pinion" if small else "Flywheel", sharp=35, loc=(11, -2, -1) if small else (0, 0, 0))
    return "boss_gears"


def build_chimney():
    foundry_palette()
    make_material("FW_Chalk", "D3B5A0", 0, 0.85, "CE9D8D", 0.105)
    make_material("FW_Clinker", "AC483C", 0, 0.85, "AA3421", 0.095)
    make_material("FW_Ash", "775458", 0, 0.9)
    stack, bricks = Mesh(), Mesh()
    rng = np.random.default_rng(939)
    n = 24

    def point(a, h, offset=0):
        r = 2.68 - 0.032 * h + offset
        return V(r * sin(a), h, r * cos(a))

    # Alternate clinker and limewash courses. The mortar core keeps the same
    # striped silhouette and soot-filled fissures with relief disabled on Low.
    heights = [30.1 + 1.17 * sin(3 * tau * i / n) + rng.uniform(-0.91, 0.94) for i in range(n)]
    rows = []
    for k in range(9):
        rows.append([point(tau*i/n, 3.5*k) for i in range(n)])
    for inset, drop in ((0, 0), (-0.51, 0), (-0.54, 4.2)):
        rows.append([point(tau*i/n, heights[i] - drop, inset) for i in range(n)])
    stack.grid(rows, "FW_Ash", closed=True, flat=True,
               mat_fn=lambda i, j: "FW_Soot" if j == 10 else "FW_Ash" if j == 9 else
               ("FW_Clinker" if j % 2 else "FW_Chalk"))
    for course in range(45):
        y = 0.7 * course
        for i in range(n):
            a = (i + (course % 2) * 0.5) * tau / n
            b = a + tau / n
            if y + 0.52 > min(heights[i], heights[(i + 1) % n]):
                continue
            mat = "FW_Clinker" if course // 5 % 2 else "FW_Chalk"
            if rng.random() < 0.13 or y > 29.4:
                mat = "FW_Ash" if mat == "FW_Chalk" else "FW_Rust"
            proud = rng.uniform(0.065, 0.136)
            # Recessed joints and chipped arrises around each wedge.
            face = [point(a+0.009, y+0.046, proud), point(b-0.009, y+0.046, proud),
                    point(b-0.009, y+0.655, proud), point(a+0.009, y+0.655, proud)]
            back = [point(a, y, -0.046), point(b, y, -0.046),
                    point(b, y+0.7, -0.046), point(a, y+0.7, -0.046)]
            bricks.grid([back, face], "FW_Iron", closed=True, flat=True)
            base = bricks.add(face)
            bricks.face(range(base, base+4), mat, True)
    for y in (3.5, 10.5, 17.5, 24.5, 27.86):
        r = 2.68 - 0.032 * y
        stack.lathe([(r, y-0.33), (r+0.27, y-0.24), (r+0.3, y-0.17), (r+0.205, y-0.12),
                     (r+0.205, y+0.12), (r+0.31, y+0.17), (r+0.3, y+0.245), (r, y+0.32)],
                    n, "FW_Iron", mat_fn=lambda i, j: "FW_Rust" if j in (1, 5) else "FW_Iron")
        for i in range(12):
            a = tau * i / 12
            stack.dome(point(a, y, 0.19), V(sin(a), 0, cos(a)), 0.097, 0.087, "FW_Brass", 6, 2, True)
    # Split the masonry along wandering seams, with smaller branching cracks.
    for phase, start in ((0.34, 30.9), (-0.75, 25.4), (2.91, 29.2)):
        path = [(phase + 0.21 * sin(k*1.8) - k*0.029, start - k*0.79) for k in range(15)]
        for branch in (0, 3, 8):
            a, y = path[branch]
            seam = path if not branch else [(a, y), (a+0.42, y-0.59), (a+0.49, y-1.61), (a+0.79, y-2)]
            rows = []
            for k, (u, h) in enumerate(seam):
                w = (0.051 if not branch else 0.033) * (1 - 0.89*k/(len(seam)-1))
                rows.append([point(u+v*w, h, 0.16 if v else 0.175) for v in (-1, 0, 1)])
            stack.grid(rows, "FW_Soot", flat=True, flip=True)
    for s in (-1, 1):
        stack.tube([point(-1.1 + s*0.18, y, 0.48) for y in (0, 28.4)], 0.065, "FW_Iron", 6)
    for k in range(36):
        y = k * 0.8
        stack.tube([point(-1.1 + s*0.18, y, 0.48) for s in (-1, 1)], 0.046, "FW_Rust", 5)
    stack.to_object("BrokenStack", sharp=30)
    bricks.to_object("ClinkerCourses")
    return "boss_chimney"


def hazard_palette():
    make_material("HZ_Violet", "6F349F", 0.34, 0.31, "813BD6", 0.54)
    make_material("HZ_Ice", "EBC1FF", 0.21, 0.23, "D795FF", 1.85)
    make_material("HZ_Gilt", "FFC86A", 0.42, 0.27, "FFAC3C", 1.28)


def build_blade():
    hazard_palette()
    M = Mesh()
    # Two swept, reverse-folded cutting edges. Keep the original 1.1 m span.
    for s in (-1, 1):
        rows = []
        for x, z, w in ((0.02, 0, 0.134), (0.19, -0.014, 0.173),
                        (0.34, 0.02, 0.096), (0.55, 0.146, 0.003)):
            rows.append([(s*x, y*w, s*(z + u*w)) for u, y in
                         ((-1, 0), (-0.79, 0.15), (-0.23, 0.43), (0.2, 0.1),
                          (0.79, 0.12), (1, 0), (0.56, -0.14), (-0.2, -0.41), (-0.79, -0.16))])
        M.grid(rows, "HZ_Violet", closed=True, flat=True,
               mat_fn=lambda i, j: "HZ_Ice" if i in (0, 4, 5, 8) else "HZ_Gilt" if i == 2 else "HZ_Violet")
        for k in (0, -1):
            M.fan_cap(rows[k], sum(map(Vector, rows[k]), V(0))/9, "HZ_Gilt", flip=k == 0, flat=True)
    M.lathe([(0, -0.101), (0.106, -0.025), (0.105, 0.033), (0, 0.101)], 8, "HZ_Gilt",
            flat=True, mat_fn=lambda i, j: "HZ_Ice" if i % 2 else "HZ_Gilt")
    M.to_object("EclipseBlade")
    # Reference radius 10 m. Runtime displaces along the radial vector,
    # preserving the 1.2 m footprint and the 0.9 m feathered crest.
    ring = Mesh()
    rows = []
    for r, h in ((9.4, 0.05), (9.83, 0.094), (9.95, 0.33), (10, 0.95),
                 (10.09, 0.18), (10.23, 0.093), (10.6, 0.05)):
        rows.append([V(r*sin(a), h * (0.56 if i % 2 and h > 0.2 else 1), r*cos(a))
                     for i, a in enumerate(tau*k/128 for k in range(128))])
    ring.grid(rows, "HZ_Gilt", closed=True, flat=True, flip=True)
    ring.to_object("Shockwave", loc=(0, -1.5, 0))
    return "boss_hazard_blade"


def build_beam():
    hazard_palette()
    M = Mesh()
    # The central crystal opens into six split, twisted lances. The rig
    # stretches local Y between the muzzle and aim, preserving radial scale.
    M.lathe([(0, -0.5), (0.105, -0.46), (0.2, -0.09), (0.405, 0.31), (0, 0.5)],
            10, "HZ_Violet", flat=True, mat_fn=lambda i, j: "HZ_Ice" if i % 3 == 0 else "HZ_Violet")
    for k in range(6):
        rows = []
        for j in range(19):
            t = j/18
            a = tau*k/6 + 4.6*t
            r = 0.19 + (0.85 if k % 2 else 0.69) * t
            w = 0.006 + (0.049 + 0.26*t) * sin(t*pi) ** 0.58
            rows.append([V((r+u*w)*sin(a) + v*w*cos(a), t-0.5,
                           (r+u*w)*cos(a) - v*w*sin(a))
                         for u, v in ((1, 0), (0.69, 0.25), (0, 1), (-0.59, 0), (0, -1), (0.69, -0.25))])
        M.grid(rows, "HZ_Violet", closed=True, flat=True,
               mat_fn=lambda i, j: "HZ_Gilt" if i in (0, 5) else "HZ_Ice" if i == 2 else "HZ_Violet")
        for end in (0, -1):
            M.fan_cap(rows[end], sum(rows[end], V(0))/6, "HZ_Gilt", flip=end == 0, flat=True)
    ob = M.to_object("RiftTear")
    # Keep the emissive edge ID through the animated shader override. U is
    # the facet family, V is the axial travel coordinate (glTF flips V).
    uv = ob.data.uv_layers.new()
    for face in ob.data.polygons:
        u = {"HZ_Violet": 0, "HZ_Ice": 0.5, "HZ_Gilt": 1}[M.names[face.material_index]]
        for loop in face.loop_indices:
            uv.data[loop].uv = (u, ob.data.vertices[ob.data.loops[loop].vertex_index].co.z + 0.5)
    return "boss_hazard_beam"


# --- export and inspection -------------------------------------------------------

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    palette()


def stats():
    tris = 0
    for ob in bpy.context.scene.objects:
        if ob.type == "MESH":
            ob.data.calc_loop_triangles()
            tris += len(ob.data.loop_triangles)
    return tris


def export(name):
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / (name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_materials="EXPORT", export_normals=True, export_texcoords=True,
                              export_animations=False, export_cameras=False, export_lights=False,
                              export_apply=True)
    return path


def render(name):
    out = Path(RENDER_DIR)
    out.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE"
    except TypeError:
        scene.render.engine = "CYCLES"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 960
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("Night")
    scene.world = world
    if world.node_tree is None:
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.03, 0.015, 0.06, 1)
    bg.inputs[1].default_value = 1.0
    meshes = [o for o in scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (lo + hi) / 2
    radius = (hi - lo).length / 2

    def light(kind, energy, color, loc, size=4.0):
        data = bpy.data.lights.new(kind, "AREA")
        data.energy = energy
        data.color = color
        data.size = size * radius
        ob = bpy.data.objects.new(kind, data)
        scene.collection.objects.link(ob)
        ob.location = center + G(loc) * radius
        ob.rotation_euler = (center - ob.location).to_track_quat("-Z", "Y").to_euler()

    light("Key", 420 * radius ** 2, (1.0, 0.82, 0.58), (1.4, 0.9, 3.0), 1.2)
    light("Rim", 320 * radius ** 2, (0.6, 0.42, 1.0), (-2.2, 1.6, -2.4), 1.5)
    light("Fill", 80 * radius ** 2, (0.7, 0.6, 1.0), (-2.5, -0.6, 1.8), 2.0)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 70
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    views = {"front": (0, 0.05, 1), "three_quarter": (0.75, 0.3, 1), "side": (1, 0.15, 0.08)}
    for view, direction in views.items():
        d = G(direction).normalized()
        cam.location = center + d * radius * 4.0
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(out / ("%s_%s.png" % (name, view)))
        bpy.ops.render.render(write_still=True)


ASSETS = [("head", build_head), ("body", build_body), ("hand_r", lambda: build_hand(1)),
          ("hand_l", lambda: build_hand(-1)), ("wing", build_wing), ("crane", build_crane),
          ("ruin", build_ruin), ("clockwheel", build_clockwheel), ("gears", build_foundry_gears),
          ("chimney", build_chimney), ("blade", build_blade), ("beam", build_beam)]


def main():
    report = []
    for key, fn in ASSETS:
        if ONLY and key not in ONLY:
            continue
        reset()
        name = fn()
        tris = stats()
        path = export(name)
        report.append((path.name, path.stat().st_size, tris))
        print("EXPORTED %-24s %8d bytes %7d tris" % (path.name, path.stat().st_size, tris))
        if RENDER_DIR:
            render(name)
    print("PROPRIETOR_ASSETS", report)


if __name__ == "__main__":
    main()
