"""Sculpt and export NICK THE CLEANER, the third-person avatar of the Proprietor fight.

    blender --background --factory-startup --python scripts/blender/cleaner_avatar.py
    blender ... --python scripts/blender/cleaner_avatar.py -- --render <dir>   # preview stills
    blender ... --python scripts/blender/cleaner_avatar.py -- --verify         # re-import and report

Writes game/factory/boss/assets/cleaner_avatar.glb, matching factory concept
"06 - The Proprietor - third person": a teal night-shift bellhop coat with gold
buttons, cuffs, shoulder trim and split coattails, dark trousers, brown leather
boots, a peaked teal-and-gold cap over curly brown hair, white gloves, a brass
keyring at the hip and the brass-and-glass rainbow confetti tank on his back
with its side wheel gauge. The ribbed hose to the right hand is drawn live by
cleaner_rig.gd between the HoseOutlet and HoseInlet sockets.

Authoring space is the game's: +Y up, Nick faces -Z, his right hand is +X,
metres, feet on the origin. G() converts to Blender Z-up and the glTF exporter
(export_yup) converts back, so node names and origins arrive in Godot exactly
as written here. Every pivot is an empty (or a mesh with its own origin) at its
joint with an identity rest rotation except WeaponMount, so cleaner_rig.gd animates each limb with
plain Euler offsets:

    CleanerAvatar
      Pelvis ── PelvisMesh, Keyring, CoatTails (CoatTailL, CoatTailR),
      │         LegL/LegR ── ThighL/R, ShinL/R ── ShinLMesh/R, FootL/R ── FootLMesh/R
      └── Torso ── TorsoMesh, Head ── HeadMesh, HairMesh, CapMesh
             ArmL/ArmR ── UpperArmL/R, ForearmL/R ── ForearmLMesh/R, GloveL/R
                                       ForearmR ── WeaponMount, HoseInlet
             BackpackTank ── BackpackMesh, TankGlass, TankConfetti, TankGauge,
                             TankNeedle, HoseOutlet

Material names (NK_*) are the contract with cleaner_rig.gd, which swaps the
glass for a transparent fresnel material and animates the tank glow.
"""
import math
import random
import re
import sys
from math import cos, pi, radians, sin, tau
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def _arg(flag, default=None):
    if flag in ARGS and ARGS.index(flag) + 1 < len(ARGS):
        return ARGS[ARGS.index(flag) + 1]
    return default


OUT_DIR = Path(_arg("--out", str(ROOT / "game" / "factory" / "boss" / "assets"))).resolve()
RENDER_DIR = Path(_arg("--render")).resolve() if _arg("--render") else None
VERIFY = "--verify" in ARGS
NAME = "cleaner_avatar"

# --- space ----------------------------------------------------------------------

C3 = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def G(p):
    """Game point (+Y up, -Z front) to Blender (+Z up)."""
    return Vector((p[0], -p[2], p[1]))


def game_matrix(rot=None, loc=(0, 0, 0)):
    r = (C3 @ (rot if rot is not None else Matrix.Identity(3)) @ C3.transposed()).to_4x4()
    return Matrix.Translation(G(loc)) @ r


def rx(a):
    return Matrix.Rotation(a, 3, "X")


def lerp(a, b, t):
    return a + (b - a) * t


def catmull(stations, per=4):
    """Smooth a list of equal-length tuples (Catmull-Rom, endpoints held)."""
    out = []
    n = len(stations)
    for i in range(n - 1):
        p0 = stations[max(i - 1, 0)]
        p1 = stations[i]
        p2 = stations[i + 1]
        p3 = stations[min(i + 2, n - 1)]
        for k in range(per):
            t = k / per
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2
                                    + (-a + 3 * b - 3 * c + d) * t3)
                             for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(tuple(stations[-1]))
    return out


# --- materials --------------------------------------------------------------------

MATS = {}


def _linear(hex_rgb):
    def ch(v):
        v /= 255
        return v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return tuple(ch(b) for b in bytes.fromhex(hex_rgb))


def make_material(name, rgb, metallic=0.0, roughness=0.5, emit=None, strength=0.0,
                  coat=0.0, sheen=0.0, alpha=1.0):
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
    bsdf.inputs["Coat Weight"].default_value = coat
    # glTF stores sheen colour, with no separate Blender weight input.
    bsdf.inputs["Sheen Weight"].default_value = 1.0 if sheen else 0.0
    bsdf.inputs["Sheen Tint"].default_value = (sheen, sheen, sheen, 1.0)
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*_linear(emit), 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            pass
    m.diffuse_color = (color[0], color[1], color[2], alpha)
    m.metallic = metallic
    m.roughness = roughness
    m.use_backface_culling = True
    MATS[name] = m
    return m


CONFETTI = ["F70D80", "FFB200", "08CBFF", "FF3728", "7923DE", "05D391"]


def palette():
    MATS.clear()
    make_material("NK_Coat", "15475D", roughness=.81, sheen=.12)
    make_material("NK_CoatDark", "123044", roughness=.82, sheen=.09)
    make_material("NK_Lapel", "24556A", roughness=.78, sheen=.12)
    make_material("NK_Trouser", "133045", roughness=.85, sheen=.08)
    make_material("NK_Press", "214356", roughness=.83)
    make_material("NK_Gold", "F9CB78", .9, .25, coat=.14)
    make_material("NK_Brass", "C18A49", .91, .29, coat=.12)
    make_material("NK_Filigree", "EEC179", .52, .41)
    make_material("NK_Bronze", "684531", .88, .31)
    make_material("NK_Iron", "372731", .78, .32)
    make_material("NK_Leather", "532C23", roughness=.49, coat=.11)
    make_material("NK_Boot", "573024", roughness=.47, coat=.16)
    make_material("NK_BootCuff", "663528", roughness=.45, coat=.14)
    make_material("NK_Welt", "B1744D", roughness=.5)
    make_material("NK_Sole", "271D1D", roughness=.68)
    make_material("NK_Glove", "FFF7E6", roughness=.73, sheen=.18)
    make_material("NK_Stitch", "C5B29C", roughness=.72)
    make_material("NK_Tie", "1C233D", roughness=.48)
    make_material("NK_Skin", "D7936D", roughness=.57)
    make_material("NK_Rose", "BE7055", roughness=.55)
    make_material("NK_Lip", "BA604F", roughness=.51)
    make_material("NK_Smile", "682F28", roughness=.61)
    make_material("NK_Hair", "251616", roughness=.47)
    make_material("NK_Curl", "39211A", roughness=.44)
    make_material("NK_Glint", "5B3728", roughness=.48)
    make_material("NK_Cap", "1A445A", roughness=.79, sheen=.13)
    make_material("NK_CapPeak", "122332", .12, .31, coat=.37)
    make_material("NK_Eye", "1A1012", roughness=.22)
    make_material("NK_Iris", "693B21", roughness=.3)
    make_material("NK_Dial", "F8E6C4", roughness=.43)
    make_material("NK_Red", "CE3623", .3, .3)
    make_material("NK_Glass", "89C2DE", roughness=.085, alpha=.115, coat=.55)
    glass = MATS["NK_Glass"].node_tree.nodes.get("Principled BSDF")
    glass.inputs["Transmission Weight"].default_value = .6
    make_material("NK_TankGlow", "AA306A", 0, .5, "E54980", .33)
    make_material("NK_Pilot", "FFAB44", 0, .28, "FF901B", 6)
    make_material("NK_Spark", "FFFAE4", 0, .22, "FFF0C5", 3)
    for i, c in enumerate(CONFETTI):
        make_material("NK_Confetti%d" % i, c, .32, .38, c, .57)


    grain("Wool",["NK_Coat","NK_CoatDark","NK_Trouser","NK_Cap","NK_Lapel"])
    grain("Calfskin",["NK_Leather","NK_Boot","NK_BootCuff"])


def grain(name, names):
    """Pack tileable weave and leather grain into the GLB, without external maps."""
    size = 128
    rng = np.random.default_rng(8128)
    y,x = np.indices((size,size))
    noise = rng.standard_normal((size,size))
    # Periodic octave noise keeps the flecks continuous across UV boundaries.
    def octave(k):
        f = np.fft.fftfreq(size)
        filtered = np.fft.fft2(noise)*np.exp(-(f[:,None]**2+f[None,:]**2)*k*k)
        a = np.fft.ifft2(filtered).real
        return a/a.std()

    pattern = .012*octave(24)+.015*octave(9)+.029*noise
    if name=="Wool":
        pattern += .045*np.sin((x+y)*tau/4)+.024*np.cos((x-y)*tau/8)
    else:
        pattern += .033*octave(4)-.062*np.exp(-abs(octave(13))*9)
    for key in names:
        # Store the tint in the image itself so glTF and Cycles use identical albedo.
        mat = MATS[key]
        color = np.asarray(mat.diffuse_color[:3])**(1/2.2)
        pixels = np.ones((size,size,4),dtype=np.float32)
        pixels[:,:,:3] = np.clip(color[None,None,:]*(1+pattern[:,:,None]),0,1)
        img = bpy.data.images.new(key+"_Grain",size,size,alpha=False)
        img.pixels.foreach_set(pixels.ravel())
        img.pack()
        tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = img
        mat.node_tree.links.new(tex.outputs["Color"],
                                mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


# --- mesh building ------------------------------------------------------------------


class Mesh:
    """Accumulates game-space geometry for one Blender object."""

    def __init__(self):
        self.solids = []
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

    def grid(self, rows, mat, closed=False, flat=False, mat_fn=None):
        n = len(rows[0])
        base = self.add([p for r in rows for p in r])
        for j in range(len(rows) - 1):
            for i in range(n if closed else n - 1):
                i2 = (i + 1) % n
                q = (base + j * n + i, base + j * n + i2, base + (j + 1) * n + i2, base + (j + 1) * n + i)
                self.face(q, mat_fn(i, j) if mat_fn else mat, flat)
        return base

    def cap(self, ring, center, mat, flat=False):
        base = self.add(ring)
        c = self.add([center])
        n = len(ring)
        for i in range(n):
            self.face((base + i, base + (i + 1) % n, c), mat, flat)

    def loft(self, rings, mat, cap0=False, cap1=False, mat_fn=None):
        self.solids.append(len(self.v))
        self.grid(rings, mat, closed=True, mat_fn=mat_fn)
        if cap0:
            self.cap(rings[0], _centroid(rings[0]), mat)
        if cap1:
            self.cap(rings[-1], _centroid(rings[-1]), mat)

    def lathe(self, profile, mat, center=(0, 0, 0), segs=24, sx=1.0, sz=1.0, cap0=False, cap1=False):
        cx, cy, cz = center
        rings = [[(cx + r * cos(tau * i / segs) * sx, cy + h, cz + r * sin(tau * i / segs) * sz)
                  for i in range(segs)] for r, h in profile]
        self.loft(rings, mat, cap0, cap1)

    def tube(self, path, radius, mat, sides=10, taper=None, caps=True, loop=False, flat=False, smooth=1):
        self.solids.append(len(self.v))
        pts = [Vector(p) for p in path]
        if len(pts) > 2 and not loop and smooth > 1:
            pts = [Vector(p) for p in catmull([tuple(p) for p in pts], smooth)]
        n = len(pts)
        tangents = []
        for i in range(n):
            if loop:
                t = pts[(i + 1) % n] - pts[(i - 1) % n]
            else:
                t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            tangents.append(t.normalized() if t.length > 1e-9 else Vector((0, 1, 0)))
        ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.9 else Vector((1, 0, 0))
        normal = (ref - tangents[0] * ref.dot(tangents[0])).normalized()
        rows = []
        for i in range(n):
            t = tangents[i]
            normal = normal - t * normal.dot(t)
            normal = normal.normalized() if normal.length > 1e-9 else ref
            b = t.cross(normal)
            r = radius * (taper(i / max(n - 1, 1)) if taper else 1.0)
            rows.append([pts[i] + r * (cos(a) * normal + sin(a) * b) for a in (tau * k / sides for k in range(sides))])
        if loop:
            rows.append(rows[0])
        self.grid(rows, mat, closed=True, flat=flat)
        if caps and not loop:
            self.cap(rows[0], pts[0], mat)
            self.cap(rows[-1], pts[-1], mat)

    def ellipsoid(self, c, r, mat, segs=14, rings=9, rot=None, flat=False):
        self.solids.append(len(self.v))
        c = Vector(c)
        R = rot if rot is not None else Matrix.Identity(3)
        rows = []
        for j in range(1, rings):
            phi = -pi / 2 + pi * j / rings
            rows.append([c + R @ Vector((r[0] * cos(phi) * cos(tau * i / segs), r[1] * sin(phi),
                                         r[2] * cos(phi) * sin(tau * i / segs))) for i in range(segs)])
        self.grid(rows, mat, closed=True, flat=flat)
        self.cap(rows[0], c + R @ Vector((0, -r[1], 0)), mat, flat)
        self.cap(rows[-1], c + R @ Vector((0, r[1], 0)), mat, flat)

    def box(self, c, half, mat, axes=((1, 0, 0), (0, 1, 0), (0, 0, 1))):
        self.solids.append(len(self.v))
        c = Vector(c)
        ax = [Vector(a).normalized() * h for a, h in zip(axes, half)]
        corners = [c + sx * ax[0] + sy * ax[1] + sz * ax[2] for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
        b = self.add(corners)
        for q in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.face(tuple(b + i for i in q), mat, True)

    def sheet(self, rows, thickness, mat, edge_mat=None):
        """A curved panel with real thickness (offset along the local normal)."""
        self.solids.append(len(self.v))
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
        self.grid(rows, mat)
        self.grid(offs, mat)
        side = edge_mat or mat
        for a, b in (([r[0] for r in rows], [r[0] for r in offs]), ([r[-1] for r in rows], [r[-1] for r in offs]),
                     (rows[0], offs[0]), (rows[-1], offs[-1])):
            self.grid([a, b], side, flat=True)


def _centroid(ring):
    s = Vector((0, 0, 0))
    for p in ring:
        s += Vector(p)
    return s / len(ring)


def sring(y, a, zf, zb, n=2.6, segs=28, cx=0.0, cz=0.0):
    """Superellipse cross-section in the XZ plane; the front (-Z) and back depths differ."""
    pts = []
    for i in range(segs):
        t = tau * i / segs
        c, s = cos(t), sin(t)
        x = a * math.copysign(abs(c) ** (2 / n), c)
        q = math.copysign(abs(s) ** (2 / n), s)
        pts.append((cx + x, y, cz + (zb if q > 0 else zf) * q))
    return pts


# --- scene graph ----------------------------------------------------------------------

# name: (parent, absolute game-space joint position, rest rotation)
JOINTS = {}
OBJECTS = {}


def joint(name, parent, pos, rot=None):
    JOINTS[name] = (parent, Vector(pos), rot)
    parent_pos = JOINTS[parent][1] if parent else Vector((0, 0, 0))
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_size = 0.04
    bpy.context.collection.objects.link(ob)
    ob.parent = OBJECTS[parent] if parent else OBJECTS["CleanerAvatar"]
    ob.matrix_basis = game_matrix(rot, Vector(pos) - parent_pos)
    OBJECTS[name] = ob
    return ob


def emit(name, mesh, owner, origin=None, sharp=42.0):
    """Turn accumulated geometry into an object under `owner`. With `origin` the
    object is its own pivot at that absolute point (it can spin or swing)."""
    owner_pos = JOINTS[owner][1]
    pivot = Vector(origin) if origin is not None else owner_pos
    me = bpy.data.meshes.new(name)
    me.from_pydata([G(Vector(p) - pivot) for p in mesh.v], [], mesh.f)
    for nm in mesh.names:
        me.materials.append(MATS[nm])
    me.polygons.foreach_set("material_index", mesh.m)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    # Weld caps and sheet edges only within their own solid. Distinct pieces
    # of trim can meet at a point without creating a non-manifold junction.
    verts = list(bm.verts)
    targets = {}
    for start, end in zip(mesh.solids, mesh.solids[1:] + [len(verts)]):
        targets.update(bmesh.ops.find_doubles(bm, verts=verts[start:end], dist=1e-6)["targetmap"])
    bmesh.ops.weld_verts(bm, targetmap=targets)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if VERIFY:
        # A closed orientable shell must have paired, oppositely wound edges
        # and positive signed volume, even for the individual paper fragments.
        bad = sum(not e.is_manifold or not e.is_contiguous for e in bm.edges)
        bad += sum(not v.is_manifold for v in bm.verts)
        unseen = set(bm.faces)
        inverted = 0
        while unseen:
            start = unseen.pop()
            pending = [start]
            volume = 0.0
            base = start.verts[0].co
            while pending:
                face = pending.pop()
                a, b, *rest = [v.co-base for v in face.verts]
                for c in rest:
                    volume += a.dot(b.cross(c))
                    b = c
                for edge in face.edges:
                    for other in edge.link_faces:
                        if other in unseen:
                            unseen.remove(other)
                            pending.append(other)
            inverted += volume <= 0
        if bad or inverted:
            raise ValueError(f"{name} non-manifold or inconsistent elements={bad}, inverted solids={inverted}")
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    me.set_sharp_from_angle(angle=radians(sharp))
    me.validate()
    # Box project only the textured garment faces, at a constant textile scale.
    cloth = {i for i,key in enumerate(mesh.names) if MATS[key].node_tree.nodes.get("Image Texture")}
    if cloth:
        uv = me.uv_layers.new(name="Cloth")
        for poly in me.polygons:
            if poly.material_index in cloth:
                axis = max(range(3),key=lambda i:abs(poly.normal[i]))
                a,b = ((1,2),(0,2),(0,1))[axis]
                for loop in poly.loop_indices:
                    pos = me.vertices[me.loops[loop].vertex_index].co
                    uv.data[loop].uv = (pos[a]*9,pos[b]*9)
    if VERIFY:
        me.calc_loop_triangles()
        print("PART", name, len(me.loop_triangles), "closed, outward")
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.parent = OBJECTS[owner]
    ob.matrix_basis = game_matrix(None, pivot - owner_pos)
    OBJECTS[name] = ob
    if origin is not None:
        JOINTS[name] = (owner, pivot, None)
    return ob


# --- the cleaner ----------------------------------------------------------------------------

# All solids are authored in absolute game metres. Trim uses the very same
# surfaces as the garment so that the piping follows its changing cross-section.
X, Y, Z = (Vector(v) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1)))
WOOL, EDGE, LAPEL = "NK_Coat", "NK_CoatDark", "NK_Lapel"
GOLD, BRASS, THREAD = "NK_Gold", "NK_Brass", "NK_Filigree"
BRONZE, IRON, INK = "NK_Bronze", "NK_Iron", "NK_Eye"
HIDE, RUSSET, WELT = "NK_Leather", "NK_BootCuff", "NK_Welt"
SKIN, HAIR, WHITE = "NK_Skin", "NK_Hair", "NK_Glove"


def sample(profile, y):
    for a, b in zip(profile, profile[1:]):
        if y <= b[0]:
            t = max(0, (y - a[0]) / (b[0] - a[0]))
            return [lerp(i, j, t) for i, j in zip(a[1:], b[1:])]
    return profile[-1][1:]


def line(m, points, radius, mat, sides=5, loop=False, taper=None, smooth=1):
    m.tube(points, radius, mat, sides, taper=taper, loop=loop, smooth=smooth)


def bead(m, p, r, mat=GOLD, seg=7):
    m.ellipsoid(p, (r, r, r), mat, seg, 4)


def hoop(m, c, a, b, r, mat, count=20):
    line(m, [Vector(c) + a*cos(tau*i/count) + b*sin(tau*i/count)
             for i in range(count)], r, mat, 5, True)


def turned(m, center, axis, profile, mat, n=20):
    """Solid of revolution about an arbitrary axle. Profile is (distance, radius)."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    m.loft([[Vector(center) + axis*h + r*(u*cos(tau*i/n) + v*sin(tau*i/n))
             for i in range(n)] for h, r in profile], mat, True, True)


def plaque(m, c, a, b, d, radius, mat, bevel=.0015):
    """Rounded rectangular casting with a chamfer on either face."""
    w, h = a.length, b.length
    u, v = a.normalized(), b.normalized()
    rows = []
    for depth, inset in ((-1, bevel), (-.65, 0), (.65, 0), (1, bevel)):
        row = []
        for j, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
            for k in range(3):
                t = (j + k/2)*pi/2
                row.append(Vector(c) + d*depth + u*(sx*(w-radius)+(radius-inset)*cos(t))
                           + v*(sy*(h-radius)+(radius-inset)*sin(t)))
        rows.append(row)
    m.loft(rows, mat, True, True)


def buckle(m, c, u, v, w, h, normal, radius=.0026):
    u, v, c = u.normalized(), v.normalized(), Vector(c)
    pts = []
    for j, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for k in range(3):
            t = (j+k/2)*pi/2
            pts.append(c + u*(sx*(w-.005)+.005*cos(t)) + v*(sy*(h-.005)+.005*sin(t)))
    line(m, pts, radius, GOLD, 6, True)
    line(m, [c-v*h-u*w*.72, c-v*h+u*w*.72], radius*1.43, BRASS, 8)
    line(m, [c-v*h, c+normal*.004, c+v*h*.53+normal*.002], radius*.69, GOLD)


def uniform_button(m, p, normal, r):
    n = normal.normalized()
    turned(m, p, n, [(-.003,r*.76), (.001,r), (.004,r*.93), (.006,r*.64)], BRASS, 10)
    turned(m, p, n, [(.005,r*.56), (.007,r*.41)], GOLD, 8)


def build_pelvis():
    m = Mesh()
    m.loft([sring(y, w, f, b, 2.4, 24) for y,w,f,b in
            catmull([(.834,.017,.03,.048),(.849,.066,.063,.084),(.875,.127,.089,.105),
                     (.948,.17,.113,.118),(1.008,.166,.108,.113),(1.053,.15,.091,.094)],2)], "NK_Trouser", True, True)
    line(m,[(0,.849,-.064),(0,.875,-.09),(0,.91,-.106),(0,.948,-.114),(0,.981,-.114)],.0017,EDGE,5)
    line(m,[(.003,.887,-.096),(.017,.898,-.101),(.019,.963,-.114)],.0012,"NK_Press",4)
    belt = [sring(y, .18+d, .129+d, .133+d, 2.45, 36) for y,d in
            [(.996,-.003),(.999,0),(1.046,0),(1.049,-.003)]]
    m.loft(belt, HIDE, True, True)
    for row in belt[1:3]:
        line(m,row,.0013,WELT,4,True)
    buckle(m, (0,1.022,-.136), X, Y, .031,.027,-Z,.004)
    for s in (-1,1):
        for x,z in ((.067,-.125),(.124,-.103)):
            m.box((s*x,1.022,z),(.008,.03,.004),RUSSET,(X+s*.42*Z,Y,Z-s*.42*X))
        for i in range(3):
            x = .045+i*.014
            m.ellipsoid((s*x,1.022,-.131+.006*i/3),(.0025,.0025,.001),IRON,6,4)
        # Gusseted cases at the side of the belt, with rounded envelope flaps.
        u, n = (Z+s*.32*X).normalized(), (s*X-.32*Z).normalized()
        p = Vector((s*.171,1.009,-.045))
        plaque(m,p,u*.044,Y*.048,n*.019,.01,HIDE)
        plaque(m,p+Y*.018+n*.019,u*.044,Y*.025,n*.004,.01,RUSSET)
        uniform_button(m,p+n*.024+Y*.006,n,.006)
        line(m,[p+n*.02+u*x+Y*y for x,y in ((-.038,-.01),(-.036,-.036),(0,-.041),
                                             (.036,-.036),(.038,-.01))],.0013,WELT)
    clip = Vector((.178,.962,.03))
    line(m,[(.175,1.047,.03),(.187,1.019,.03),clip, (.172,.982,.03)],.011,HIDE,8)
    bead(m,(.197,1.008,.03),.005)
    emit("PelvisMesh",m,"Pelvis")

    k = Mesh()
    # Follow the actual right hip socket. Turn the ring out toward the chase camera.
    u = (X*.98-Z*.2).normalized()
    n = Y.cross(-u)
    c = clip + Vector((-.054,-.046,.112))
    strap = [clip,clip+Vector((.002,.019,.027)),clip+Vector((-.012,.021,.07)),c+Y*.03]
    k.sheet([[Vector(v)-u*.01,Vector(v)+u*.01] for v in catmull(strap,3)],.006,HIDE)
    bead(k,c+Y*.045+Z*.005,.0048,BRASS)
    for off in (-.0017,.0017):
        hoop(k,c+n*off,u*.03,Y*.03,.0019,GOLD,20)
    for i, (a,length) in enumerate(((-.78,.09),(-.26,.11),(.22,.085),(.74,.101))):
        d = -Y*cos(.42*a)+u*sin(.42*a)+Z*.37
        side = u*cos(.42*a)+Y*sin(.42*a)
        top = c+.029*(u*sin(a)-Y*cos(a))+n*(.003*i-.005)
        hoop(k,top+d*.009,side*.009,d*.012,.0026,BRASS,12)
        turned(k,top,d,[(.019,.0045),(.026,.0045),(.029,.0029),
                        (length-.006,.0029),(length,.004)],GOLD,7)
        for h in (.031,length-.014):
            turned(k,top,d,[(h,.0043),(h+.004,.0043)],BRASS,7)
        for h,w in ((.004,.006),(.01,.004)):
            k.box(top+d*(length-h)+side*w,(.0023,.0024,w),GOLD,(n,d,side))
    emit("Keyring",k,"Pelvis",origin=clip)


def build_coattails():
    # The two panels wrap around the hip and flare away below the seat.
    # Map the embroidery in panel coordinates so it bends with the hem.
    for s,name in ((-1,"CoatTailL"),(1,"CoatTailR")):
        m = Mesh()

        def cloth(u,v,offset=0):
            a = u*1.81
            gap = .001+.035*max(0,(v-.31)/.69)**1.28
            width = .179+.057*v**1.32
            x = gap+(width-gap)*sin(a)
            length = .536-.19*u**1.7-.055*u**6
            z = (.132*cos(a)+.081*v**1.55+.015*math.exp(-((v-.25)/.16)**2)
                 +.006*sin(3*pi*u)*v)
            return Vector((s*(x+offset*sin(a)),1.021-v*length,z+offset*cos(a)))

        rows = [[cloth(i/16,j/14) for i in range(17)] for j in range(15)]
        m.sheet(rows,-s*.007,WOOL,EDGE)
        for u in (0,1,.49):
            line(m,[cloth(u,j/14,.001) for j in range(15)],.0036 if u!=.49 else .0014,
                 THREAD if u!=.49 else EDGE)
        for v,r in ((1,.0045),(.977,.0013)):
            line(m,[cloth(i/24,v,.001) for i in range(25)],r,THREAD)
        # A quarter-sun in each inside corner, two arcs and alternating lance rays.
        def ray(t,r):
            return cloth(.011+cos(t)*r/.358,.989-sin(t)*r/.529,.0028)
        for r in (.037,.046):
            line(m,[ray(i*pi/24,r) for i in range(13)],.0018,THREAD)
        for j in range(1,12):
            t = pi*j/24
            end = .111 if j%2==0 else .081
            line(m,[ray(t,r) for r in (.045,.064,end)],.002,THREAD,4,
                 taper=lambda f: 1-.83*f)
            if j%2==0:
                bead(m,ray(t,end+.009),.0024,THREAD,5)
        for u,v,r in ((.072,.69,.021),(.392,.814,.025),(.56,.855,.012),(.287,.731,.008)):
            center = cloth(u,v,.003)
            for j in range(4):
                a = j*pi/4
                du, dv = r*sin(a)/.35,r*cos(a)/.48
                if j%2:
                    du,dv = .55*du,.55*dv
                line(m,[cloth(u-du,v-dv,.003),center,cloth(u+du,v+dv,.003)],
                     .0026,THREAD,4,taper=lambda f:.11+.89*sin(f*pi))
        emit(name,m,"CoatTails",origin=(s*.07,1,.118))


def garment(m,stations,mat,s,n=18,folds=(),crease=False):
    """Elliptical sections plus localized angled compression folds at joints."""
    rings = []
    for y,x,z,w,d in stations:
        row = []
        for i in range(n):
            a = tau*i/n
            f = sum(amp*math.exp(-((y-h-slope*cos(a))/spread)**2)
                    for h,slope,amp,spread in folds)
            ridge = .003*abs(sin(a))**36 if crease else 0
            row.append((s*(x+(w+f)*cos(a)),y,z+(d+f+ridge)*sin(a)))
        rings.append(row)
    m.loft(rings,mat,True,True)
    return rings


def build_leg(s,suffix):
    thigh,shin,foot = Mesh(),Mesh(),Mesh()
    pant = "NK_Trouser"
    x = s*.1
    folds = [(.535,.014,-.006,.012),(.505,-.012,.004,.011),(.47,-.018,-.005,.01)]
    rings = garment(thigh,catmull([(.465,.1,.005,.047,.049),(.49,.1,.002,.063,.067),
            (.52,.1,-.003,.065,.071),(.557,.101,-.004,.064,.067),
            (.67,.101,.001,.076,.082),(.83,.091,.001,.094,.105),
            (.915,.086,.004,.097,.112),(.953,.085,.004,.073,.09)],3),pant,s,20,folds,True)
    line(thigh,[r[0] for r in rings],.0016,"NK_Press",4)
    emit("Thigh"+suffix,thigh,"Leg"+suffix)
    rings = garment(shin,catmull([(.255,.1,.014,.049,.054),(.286,.1,.012,.056,.057),
            (.302,.1,.014,.064,.068),(.321,.1,.014,.062,.065),(.353,.099,.013,.064,.07),
            (.416,.098,.009,.062,.065),(.463,.1,.006,.057,.06),
            (.492,.1,.001,.062,.066),(.522,.1,.002,.054,.055)],3),pant,s,20,
            folds+[(.306,.011,-.008,.007),(.332,-.011,.006,.01),(.355,.016,-.004,.01)],True)
    line(shin,[r[0] for r in rings],.0016,"NK_Press",4)
    boot = "NK_Boot"
    shaft = [(.068,.1,.009,.053,.066),(.098,.1,.006,.055,.072),
             (.127,.1,.002,.054,.066),(.15,.1,.007,.052,.058),(.167,.1,.01,.05,.057),
             (.19,.1,.011,.052,.057),(.234,.1,.01,.056,.061),(.269,.1,.011,.06,.063)]
    rings = garment(shin,catmull(shaft,2),boot,s,20,[(.142,.007,-.004,.008),(.164,-.006,.003,.006)])
    line(shin,[r[5] for r in rings],.0023,RUSSET)
    cuff = garment(shin,[(.214,.1,.011,.065,.069),(.218,.1,.011,.068,.071),
                     (.229,.1,.011,.065,.069),(.269,.1,.011,.064,.068),
                     (.279,.1,.011,.066,.071),(.282,.1,.011,.062,.066)],RUSSET,s,24)
    for k in (1,4):
        line(shin,cuff[k],.0019,WELT,4,True)
    # A gusseted tongue and two rows of brass eyelets climbing the instep.
    lace = [(.089,-.127,.028),(.103,-.102,.026),(.117,-.083,.025),(.132,-.069,.023),
            (.151,-.057,.022),(.174,-.054,.021),(.196,-.055,.022),(.218,-.065,.024),
            (.24,-.064,.026),(.257,-.064,.029)]
    for obj,parts in ((foot,lace[:4]),(shin,lace[3:])):
        obj.sheet([[(x+w*t,y,z+.008*t*t) for t in (-1.4,-1,0,1,1.4)]
                   for y,z,w in parts],.005,HIDE)
        for sign in (-1,1):
            line(obj,[(x+sign*w*1.37,y,z+.01) for y,z,w in parts],.002,WELT,4)
        for j,(y,z,w) in enumerate(parts):
            for sign in (-1,1):
                p = Vector((x+sign*w,y,z+.0005))
                hoop(obj,p,X*.005,Y*.005,.0017,GOLD,7)
                if j+1<len(parts):
                    yy,zz,ww = parts[j+1]
                    line(obj,[p,(x,(y+yy)/2,(z+zz)/2-.006-.0014*sign),
                              (x-sign*ww,yy,zz+.0005)],.0026,"NK_Sole",5)
    emit("Shin"+suffix+"Mesh",shin,"Shin"+suffix)

    # Continuous curved last, slightly asymmetric toe, inset waist and raised heel.
    stations = catmull([(-.194,.011,.048),(-.185,.04,.068),(-.163,.057,.079),
                        (-.125,.062,.088),(-.086,.057,.106),(-.036,.052,.143),
                        (.006,.054,.15),(.05,.056,.125),(.075,.043,.105),(.083,.018,.082)],3)
    rows = []
    for z,w,h in stations:
        row = []
        for i in range(20):
            a = tau*i/20
            dy = (h-.034)*sin(a) if i<=10 else .012*sin(a)
            row.append((x+w*cos(a),.034+dy,z))
        rows.append(row)
    foot.loft(rows,boot,True,True,mat_fn=lambda i,j:RUSSET if j<8 else boot)
    for j in (7,8):
        line(foot,rows[j][:11],.00145,WELT if j==7 else HIDE)
    sole = [(x+w,y,z) for y in (0,) for z,w,h in stations[::2]]
    sole += [(2*x-xx,y,z) for xx,y,z in reversed(sole)]
    rows = [[(x+(xx-x)*f,y+max(0,-z-.158)*.19,z*f)
             for xx,_,z in sole] for f,y in ((1,.008),(1.055,.012),(1.058,.025),(1.02,.031))]
    foot.loft(rows,"NK_Sole",True,True)
    line(foot,rows[2],.0023,WELT,5,True)
    for z in (-.159,-.138,-.117,-.096,-.075,-.054,.009,.031,.053):
        w = .049 if z<0 else .043
        for side in (-1,1):
            foot.box((x+side*w*.5,.0055,z),(.49*w,.0055,.007),"NK_Sole",
                     (X+Z*.1*side,Y,Z-X*.1*side))
    emit("Foot"+suffix+"Mesh",foot,"Foot"+suffix)


def build_torso():
    m = Mesh()
    profile = catmull([(.99,.171,.118,.121),(1.06,.166,.115,.112),(1.17,.177,.127,.119),
                       (1.30,.202,.139,.125),(1.38,.21,.129,.117),(1.43,.202,.107,.101),
                       (1.465,.16,.087,.085),(1.503,.091,.068,.067),(1.519,.061,.054,.055)],3)
    m.loft([sring(y,w,f,b,2.5,36) for y,w,f,b in profile],WOOL,True,True)

    def front(x,y,lift=0):
        w,f,b = sample(profile,y)
        return Vector((x,y,-f*max(.01,1-(abs(x)/w)**2.5)**.4-.002-lift))

    def panel(rows,mat,lift,trim=False):
        grid = []
        for y,x0,x1 in rows:
            # Roll the tips of the lapels into the button stand at the chest.
            depth = lift*min(1,max(.08,(y-1.245)/.11)) if trim else lift
            grid.append([front(lerp(x0,x1,i/7),y,depth) for i in range(8)])
        m.sheet(grid,math.copysign(.009 if trim else .004,rows[0][2]-rows[0][1]),mat,EDGE)
        if trim:
            border = [row[-1] for row in grid]
            if rows[-1][0]==1.305:
                border = border[:3]+[front(.019,1.322,.009)]
            line(m,border,.003,THREAD,6)
            if rows[-1][0]>1.4:
                line(m,grid[-1][6:],.0024,THREAD)

    # Cutaway front skirts, trouser crease and double breasted overlap.
    for s in (-1,1):
        skirt = []
        for j in range(6):
            t = j/5
            row = []
            for i in range(13):
                u = i/12
                a = u*pi*.55
                x = .047*t*(1-u)+(.169+.017*t)*sin(a)
                row.append((s*x,1.029-t*(.102-.042*u),-(.118+t*.012)*cos(a)))
            skirt.append(row)
        m.sheet(skirt,s*.006,WOOL,EDGE)
        line(m,skirt[-1],.004,THREAD,6)
        line(m,[row[0] for row in skirt],.0028,THREAD)
        line(m,[front(s*x,y) for x,y in ((.111,1.05),(.12,1.19),(.126,1.33),(.12,1.39))],
             .0016,EDGE,5,smooth=4)
    line(m,[front(.081,y,.002) for y in (1.045,1.12,1.19,1.245)],.003,THREAD,6,smooth=3)
    for y,x in ((1.088,.062),(1.154,.062),(1.22,.066),(1.297,.106)):
        for s in (-1,1):
            uniform_button(m,front(s*x,y,.002),Vector((s*x*2,0,-1)),.0127)

    m.lathe([(.069,1.474),(.076,1.5),(.071,1.535),(.065,1.539)],WHITE,sz=1.02,
            cap0=True,cap1=True)
    panel([(1.508,-.048,.048),(1.472,-.078,.078),(1.428,-.055,.055),
           (1.385,-.027,.027),(1.35,-.001,.001)],WHITE,.004)
    panel([(1.456,-.012,.012),(1.428,-.021,.021),(1.38,-.023,.023),
           (1.35,-.003,.003)],"NK_Tie",.009)
    panel([(1.488,-.021,.021),(1.476,-.025,.025),(1.451,-.011,.011)],"NK_Tie",.017)
    for s in (-1,1):
        panel([(1.528,s*.054,s*.055),(1.493,s*.006,s*.067),(1.476,s*.019,s*.069),
               (1.44,s*.044,s*.046)],WHITE,.013)
        # Faceted peaked revers. The second lapel crosses the centre seam.
        panel([(1.504,s*.064,s*.075),(1.474,s*.062,s*.106),(1.426,s*.047,s*.139),
               (1.421,s*.044,s*.081)],LAPEL,.011,True)
        end = .081 if s<0 else -.012
        panel([(1.425,s*.045,s*.086),(1.388,s*.028,s*.142),
               (1.35,s*.004,s*.094),(1.307 if s<0 else 1.321,-s*.029 if s<0 else -.017,s*.031 if s<0 else .038),
               (1.245 if s<0 else 1.305,end,end+s*.004)],LAPEL,.018 if s<0 else .012,True)
        # Shoulder boards, brass button and underarm return on leather braces.
        c = Vector((s*.189,1.455,0))
        u = Vector((s,-.37,0)).normalized()
        n = Vector((s*.37,1,0)).normalized()
        plaque(m,c,u*.063,Z*.039,n*.008,.012,EDGE)
        for side in (-1,1):
            line(m,[c-u*.055+Z*.035*side+n*.005,c+u*.052+Z*.035*side+n*.005],.0025,THREAD)
        uniform_button(m,c+u*.037+n*.005,n,.009)
        points = [(s*x,y,z) for x,y,z in [(.152,1.218,-.098),(.167,1.287,-.105),
                  (.168,1.377,-.1),(.156,1.449,-.078),(.14,1.486,-.031),
                  (.139,1.489,.021),(.14,1.459,.075),(.131,1.39,.116),(.119,1.3,.132),
                  (.117,1.18,.126),(.146,1.126,.09),(.183,1.123,.006),(.173,1.156,-.066),
                  (.152,1.219,-.098)]]
        rows = []
        for x,y,z in catmull(points,3):
            u = Vector((s,0,-.53 if z>.08 else (.56 if z<-.072 else 0))).normalized()
            if y<1.248:
                blend = min(1,(1.248-y)/.108)
                u = u.lerp(Vector((s*.16,1,.1 if z>0 else -.1)),blend).normalized()
            rows.append([Vector((x,y,z))+u*d for d in (-.022,.022)])
        m.sheet(rows,-s*.009,HIDE,RUSSET)
        for i in (0,1):
            line(m,[r[i] for r in rows],.0014,WELT,4)
        for p,u,n in [((s*.169,1.335,-.111),s*X+.5*Z,s*.47*X-Z),
                      ((s*.135,1.417,.114),s*X-.43*Z,s*.43*X+Z)]:
            buckle(m,p,u,Y,.022,.023,n)
            for h in (-.039,.037):
                rivet = Vector(p)+Y*h
                if p[2]>0:
                    rivet.z += -.031 if h>0 else .007
                bead(m,rivet,.0038,BRASS)
    collar = [sring(y,w,f,b,2,28) for y,w,f,b in
              [(1.472,.11,.048,.093),(1.494,.091,.056,.085),(1.521,.076,.046,.077)]]
    m.loft(collar,WOOL,True,True)
    line(m,collar[-1],.0026,THREAD,5,True)
    emit("TorsoMesh",m,"Torso")


def build_head():
    m = Mesh()
    m.lathe([(.057,1.482),(.055,1.546),(.065,1.603)],SKIN,center=(0,0,.003),
            sz=1.09,cap0=True,cap1=True)
    # Sculpt the broad cheek plane, recessed sockets, bridge, alae and muzzle
    # into the skin itself, keeping a continuous silhouette in profile.
    profile = catmull([(1.546,.019,.084,-.043),(1.555,.045,.099,.001),
                       (1.58,.068,.108,.045),(1.612,.081,.109,.075),
                       (1.645,.088,.106,.097),(1.682,.089,.101,.104),
                       (1.717,.09,.102,.103),(1.747,.082,.094,.093),
                       (1.778,.053,.064,.065),(1.79,.019,.025,.02)],5)

    def gaussian(x,y,w,h):
        return math.exp(-((x/w)**2+(y/h)**2))

    def face(x,y,lift=0):
        w,f,b = sample(profile,y)
        a = abs(x)
        z = f*max(0,1-(a/w)**2.32)**.431
        z += (.011*gaussian(a-.047,y-1.646,.028,.022)
              -.009*gaussian(a-.035,y-1.673,.024,.014)
              +.006*gaussian(a-.035,y-1.696,.032,.01)
              +.016*gaussian(x,y-1.66,.012,.042)
              +.021*gaussian(x,y-1.637,.017,.014)
              +.012*gaussian(a-.014,y-1.632,.009,.008)
              +.0045*gaussian(x,y-1.604,.035,.014)
              -.002*gaussian(a-.039,y-1.61,.007,.012)
              +.005*gaussian(x,y-1.57,.029,.014))
        return Vector((x,y,-z-lift))

    rings = []
    # Save the fine spacing for the features. The dome under the cap is hidden.
    for y,w,f,b in profile[:31]+profile[32::3]+[profile[-1]]:
        row = []
        for i in range(48):
            t = tau*i/48
            if i>24:
                # Concentrate meridians around the nose and philtrum.
                t -= .185*sin(2*(t-1.5*pi))
            x = w*cos(t)
            row.append((x,y,b*sin(t)) if i<=24 else face(x,y))
        rings.append(row)
    m.loft(rings,SKIN,True,True)
    for s in (-1,1):
        m.ellipsoid((s*.084,1.645,-.006),(.018,.033,.021),SKIN,12,8)
        m.ellipsoid((s*.097,1.646,-.008),(.006,.021,.013),"NK_Rose",10,6)
        line(m,[(s*.099,1.63,-.006),(s*.103,1.645,.001),(s*.097,1.658,-.006),
                (s*.093,1.65,-.017)],.004,SKIN,6,smooth=3)
        m.ellipsoid(face(s*.012,1.628,.001),(.0045,.002,.0028),"NK_Smile",8,5)
        # Almond sclera and two tapered lid margins over the orbital depression.
        p = Vector((s*.035,1.673,-.094))
        rot = Matrix.Rotation(-s*.32,3,"Y")
        m.ellipsoid(p,(.018,.0091,.010),WHITE,16,9,rot)
        iris = p+Vector((-s*.002,.0001,-.009))
        m.ellipsoid(iris,(.0089,.0087,.0028),"NK_Iris",12,7,rot)
        m.ellipsoid(iris-Z*.002,(.0064,.0068,.0018),INK,10,6,rot)
        bead(m,iris-Z*.0036+Y*.003+X*.0025,.00195,"NK_Spark")
        for top in (1,-1):
            pts = []
            for k in range(13):
                a = pi*k/12
                pts.append(p+rot@Vector((.0185*cos(a),top*.0083*sin(a),-.002-.003*sin(a))))
            line(m,pts,.0035,SKIN,6)
            if top==1:
                line(m,[v-Z*.0028-Y*.001 for v in pts],.0018,HAIR,
                     taper=lambda t:.18+.82*sin(pi*t)**.5)
        brow = [face(s*x,y,.003) for x,y in ((.012,1.693),(.024,1.698),
                (.043,1.7),(.057,1.696),(.066,1.69))]
        line(m,brow,.0057,HAIR,7,taper=lambda t:.13+.87*sin(pi*t)**.45,smooth=3)
    for y,r,mat in ((1.601,.0031,"NK_Lip"),(1.607,.0024,"NK_Lip"),(1.605,.00145,"NK_Smile")):
        pts = []
        for i in range(-9,10):
            t = i/9
            h = y+.008*t*t+(.0015*sin(2*pi*abs(t)) if y>1.605 else 0)
            pts.append(face(.039*t,h,.003 if mat=="NK_Smile" else .0017))
        line(m,pts,r,mat,6,taper=lambda t:.09+.91*sin(pi*t)**.65)
    emit("HeadMesh",m,"Head",sharp=62)

    # Swept C and S locks in staggered rows. Each lock has a tapered tip,
    # a defined root and a ridge catching light along its curl.
    hair = Mesh()
    rng = random.Random(1907)
    hair.ellipsoid((0,1.688,.032),(.097,.105,.091),HAIR,18,10)
    for j,(count,height,spread,rad) in enumerate(((10,1.616,1.18,.088),
            (13,1.649,1.40,.104),(15,1.676,2.04,.105),(14,1.696,2.02,.099))):
        for k in range(count):
            a = spread*(2*k/(count-1)-1)+rng.uniform(-.049,.049)
            n = Vector((sin(a),0,cos(a)))
            u = Vector((cos(a),0,-sin(a)))
            scale = rng.uniform(.74,1.19)
            h = height+rng.uniform(-.009,.009)+.01*abs(a)
            c = n*rad+Y*h+Z*.009
            sign = -1 if rng.random()<.5 else 1
            pts = []
            for i in range(10):
                t = i/9
                theta = sign*(t*5.05+rng.uniform(-.035,.035))
                pts.append(c+scale*(u*(.018-.009*t)*sin(theta)+Y*(.023-.011*t)*cos(theta)
                                    +n*(.014*sin(t*pi)-.006+.014*t)))
            mat = "NK_Curl" if rng.random()<.42 else HAIR
            line(hair,pts,.0138*scale,mat,6,taper=lambda t:(1-.96*t**4)*(.86+.2*sin(t*pi)))
            if (k+j)%2:
                line(hair,[v+n*(.012*scale) for v in pts[:8]],.0022,"NK_Glint",4,
                     taper=lambda t:.17+.83*sin(t*pi))
    # Compress roots into the band. The exposed curls fan out below its rim.
    def tuck(x,y,z):
        # Follow the sloping hatband round the nape, and clear the ear rims.
        f = min(1,max(0,(y-1.67+.106*z)/.031))
        ear = gaussian(abs(x)-.10,y-1.648,.032,.023)*gaussian(z,0,.027,1.)
        return x*(1-.25*f-.23*ear),y,z*(1-.28*f)
    hair.v = [tuck(*v) for v in hair.v]
    emit("HairMesh",hair,"Head",sharp=62)

    cap = Mesh()

    def crown(r,h,slope,fold=0):
        row = []
        for i in range(40):
            a = tau*i/40
            w = r+fold*cos(16*a)
            row.append((w*cos(a),h-slope*sin(a),-.005+1.105*w*sin(a)))
        return row

    band = [crown(*p) for p in ((.104,1.701,.012),(.108,1.705,.012),
            (.108,1.745,.014,.0008),(.112,1.762,.016))]
    cap.loft(band,EDGE,True,True)
    # A softly sprung crown, with six shaped wool sections meeting at the button.
    # Keep the rear silhouette round from Nick's over-the-shoulder camera.
    top = [crown(*p) for p in ((.107,1.751,.014),(.117,1.756,.017,.0014),
           (.124,1.765,.018),(.126,1.776,.019),(.124,1.790,.019),
           (.116,1.806,.017),(.102,1.821,.015),(.084,1.833,.012),
           (.061,1.842,.008),(.034,1.847,.004),(.009,1.849,.001))]
    cap.loft(top,"NK_Cap",True,True)
    for i in (3,10,17,23,30,37):
        line(cap,[ring[i] for ring in top[2:]],.00165,LAPEL,4)
    turned(cap,(0,1.849,-.005),Y,[(-.003,.009),(.001,.010),(.004,.007),(.005,.004)],BRASS,12)
    for row,r,mat in ((band[1],.0026,THREAD),(top[2],.0026,LAPEL),(band[2],.0019,BRASS)):
        line(cap,row,r,mat,5,True)
    rows = []
    for j in range(5):
        t = j/4
        row = []
        for i in range(25):
            a = 1.39*(i/12-1)
            w = .099+(.007+.051*cos(a)**2)*t
            row.append((w*sin(a),1.716+.013*cos(a)-.008*t-.004*t*t,-.006-w*1.09*cos(a)))
        rows.append(row)
    cap.sheet(rows,.005,"NK_CapPeak")
    line(cap,rows[-1],.0026,IRON)
    for dy in (0,.005):
        line(cap,[(.109*sin(a),1.724+dy+.01*cos(a),-.006-.121*cos(a))
                  for a in [1.4*(k/12-1) for k in range(25)]],.0026,GOLD,6)
    for s in (-1,1):
        uniform_button(cap,Vector((s*.103,1.728,-.024)),s*X,.009)
    c = Vector((0,1.754,-.131))
    turned(cap,c,-Z,[(-.009,.017),(0,.022),(.004,.021),(.006,.016)],BRASS,20)
    hoop(cap,c-Z*.006,X*.016,Y*.016,.0019,GOLD)
    for k in range(12):
        a = tau*k/12
        d = X*cos(a)+Y*sin(a)
        line(cap,[c-Z*.007+d*.005,c-Z*.007+d*(.014 if k%2 else .019)],.0017,GOLD,4,
             taper=lambda t:1-.88*t)
    bead(cap,c-Z*.008,.007,GOLD,10)
    emit("CapMesh",cap,"Head")


def build_arm(s,suffix):
    upper,fore,glove = Mesh(),Mesh(),Mesh()
    sleeve = catmull([(1.102,.235,.01,.027,.037),(1.123,.235,.01,.049,.052),
                      (1.151,.235,.01,.054,.058),(1.18,.234,.007,.052,.058),
                      (1.21,.232,.004,.056,.061),(1.27,.227,.003,.059,.066),
                      (1.36,.217,.001,.067,.074),(1.412,.208,0,.069,.074),
                      (1.45,.201,0,.057,.063),(1.468,.197,0,.027,.036)],3)
    folds = [(1.176,.019,-.006,.011),(1.202,-.017,.005,.012),(1.227,-.013,-.003,.015)]
    rows = garment(upper,sleeve,WOOL,s,20,folds)
    line(upper,[r[2] for r in rows],.00145,EDGE,4)
    # Chevron patches curve around the outer sleeve, on a navy backing.
    for h in (1.342,1.305):
        for mat,lift,width in ((EDGE,.002,.013),(THREAD,.005,.008)):
            patch = []
            for dy in (-width,width):
                row = []
                for i in range(-5,6):
                    a = i*.143
                    y = h+dy+abs(i)*.006
                    x,z,w,d = sample(sleeve,y)
                    row.append((s*(x+(w+lift)*cos(a)),y,z+(d+lift)*sin(a)))
                patch.append(row)
            upper.sheet(patch,-s*.0025,mat)
    emit("UpperArm"+suffix,upper,"Arm"+suffix)
    rows = garment(fore,catmull([(.922,.246,.001,.045,.048),(.989,.244,.003,.048,.049),
                   (1.054,.242,.005,.051,.055),(1.098,.238,.007,.056,.06),
                   (1.134,.236,.01,.053,.056),(1.155,.235,.01,.051,.054),
                   (1.178,.235,.009,.04,.045)],3),WOOL,s,18,
                   [(1.113,.011,-.004,.008),(1.083,-.013,.004,.01)])
    line(fore,[r[2] for r in rows],.0015,EDGE,4)
    rows = garment(fore,[(.917,.246,0,.056,.056),(.921,.246,0,.057,.057),
                   (.991,.244,.003,.053,.056),(1.005,.244,.003,.054,.057),
                   (1.011,.244,.003,.051,.054)],LAPEL,s,20)
    for i,r in ((1,.0018),(2,.0017),(3,.0036)):
        line(fore,rows[i],r,THREAD,5,True)
    for y in (.94,.968):
        uniform_button(fore,Vector((s*.299,y,.009)),X*s,.0078)
    if s>0:
        turned(fore,(.252,.94,.04),Z,[(-.006,.022),(.012,.022),(.019,.016)],BRONZE,12)
        hoop(fore,(.252,.94,.059),X*.015,Y*.015,.0025,BRASS,12)
    emit("Forearm"+suffix+"Mesh",fore,"Forearm"+suffix)
    rows = garment(glove,[(.841,.251,-.005,.026,.044),(.859,.251,-.005,.031,.045),
                   (.882,.247,-.002,.032,.039),(.9,.246,0,.034,.036),
                   (.903,.246,0,.039,.041),(.916,.246,0,.038,.039),
                   (.932,.245,0,.037,.038)],WHITE,s,16)
    for i in (3,4,5):
        line(glove,rows[i],.002,WHITE if i==4 else "NK_Stitch",5,True)
    glove.ellipsoid((s*.254,.838,-.003),(.029,.056,.048),WHITE,16,10)
    for i,z in enumerate((-.032,-.011,.01,.03)):
        if s>0:
            # Finger pads close under the grip on the mount's local Y axis.
            path = [(.264,.84,z),(.268,.816,z),(.257,.798,z),
                    (.234,.798,z),(.22,.81,z),(.221,.831-.002*i,z)]
        else:
            y = (.75,.743,.752,.765)[i]
            path = [(.257,.824,z),(.258,.799,z),(.254,y+.019,z*1.08),
                    (.242,y,z*1.09),(.234,y+.002,z*1.08)]
        line(glove,[(s*x,y,zz) for x,y,zz in path],.0128-i*.00044,WHITE,8,
             taper=lambda t:(1-.14*t)*(1-.84*t**13),smooth=3)
        if i<3:
            line(glove,[(s*.277,.823,z+.01),(s*.282,.843,z+.01),(s*.275,.871,z*.65)],
                 .0012,"NK_Stitch",4,smooth=2)
    thumb = [(.247,.871,-.026),(.231,.851,-.043),(.219,.832,-.046),
             (.215,.817,-.025),(.222,.812,-.009)] if s>0 else [
             (.248,.869,-.024),(.237,.846,-.047),(.224,.827,-.056),(.217,.802,-.059),(.219,.791,-.055)]
    line(glove,[(s*x,y,z) for x,y,z in thumb],.018,WHITE,9,
         taper=lambda t:(1-.31*t)*(1-.86*t**13),smooth=4)
    emit("Glove"+suffix,glove,"Forearm"+suffix)


def build_backpack():
    m,glass,fill,wheel,needle = (Mesh() for _ in range(5))
    axis = Vector((0,0,.263))
    plaque(m,(0,1.247,.143),X*.123,Y*.215,Z*.018,.038,HIDE,.004)
    for s in (-1,1):
        plaque(m,(s*.113,1.238,.162),X*.013,Y*.186,Z*.011,.01,BRONZE)
        for y in (1.088,1.344):
            plaque(m,(s*.117,y,.177),X*.032,Y*.015,Z*.01,.008,HIDE)
            uniform_button(m,Vector((s*.137,y,.187)),Z,.008)
    # Cast base, rolled cap rims, domed spun brass crown and knurled finial.
    turned(m,axis,Y,[(.986,.091),(.997,.109),(1.015,.117),(1.125,.117),
                     (1.14,.111),(1.148,.098)],IRON,32)
    turned(m,axis,Y,[(.992,.1),(.997,.114),(1.009,.119),(1.018,.119)],BRONZE,32)
    turned(m,axis,Y,[(1.142,.113),(1.15,.108),(1.168,.106)],BRONZE,32)
    turned(m,axis,Y,[(1.362,.108),(1.378,.109),(1.399,.104),(1.419,.092),
                     (1.437,.073),(1.45,.045),(1.455,.022)],BRASS,36)
    for h in (1.15,1.366):
        turned(m,axis,Y,[(h-.014,.107),(h-.011,.114),(h+.009,.114),(h+.014,.11)],BRASS,36)
        for dy in (-.01,.01):
            hoop(m,axis+Y*(h+dy),X*.114,Z*.114,.0026,GOLD,32)
        for k in range(12):
            a = tau*k/12
            n = X*sin(a)+Z*cos(a)
            p = axis+Y*h+n*.114
            turned(m,p,n,[(-.001,.006),(.002,.006),(.004,.004)],BRONZE,8)
            bead(m,p+n*.003,.0035,GOLD,6)
    for h,r in ((1.01,.118),(1.128,.117),(1.395,.106),(1.45,.042)):
        hoop(m,axis+Y*h,X*r,Z*r,.003,BRASS,32)
    turned(m,axis,Y,[(1.451,.027),(1.457,.029),(1.464,.029),(1.468,.014),
                     (1.483,.014),(1.485,.024),(1.496,.024),(1.5,.018)],GOLD,18)
    for k in range(10):
        n = X*cos(tau*k/10)+Z*sin(tau*k/10)
        line(m,[axis+n*.024+Y*h for h in (1.485,1.495)],.0022,BRONZE)
    for a in (-2.27,-1.08,1.08,2.27):
        n = X*sin(a)+Z*cos(a)
        turned(m,axis+n*.106,Y,[(1.16,.009),(1.177,.009),(1.182,.005),
                                 (1.335,.005),(1.339,.009),(1.36,.009)],BRASS,9)
        line(m,[axis+n*.111+Y*h for h in (1.176,1.338)],.0017,GOLD)
    # Raised instrument panel with recessed lamp wells.
    c = Vector((.01,1.073,.382))
    plaque(m,c,X*.091,Y*.062,Z*.022,.018,BRONZE,.004)
    plaque(m,c+Z*.021,X*.082,Y*.054,Z*.006,.012,BRASS,.003)
    plaque(m,c+Z*.027,X*.077,Y*.049,Z*.005,.011,IRON)
    for dy in (-.025,0,.025):
        p = c+Y*dy+Z*.032
        plaque(m,p,X*.053,Y*.0095,Z*.004,.007,BRONZE)
        plaque(m,p+Z*.005,X*.045,Y*.005,Z*.003,.004,"NK_Pilot",.001)
    for sx in (-1,1):
        for sy in (-1,1):
            p = c+X*(sx*.065)+Y*(sy*.037)+Z*.032
            turned(m,p,Z,[(-.002,.006),(.003,.006),(.005,.004)],GOLD,6)
            m.box(p+Z*.005,(.003,.0008,.0004),BRONZE)
    for s in (-1,1):
        for y in (1.031,1.11):
            for i in range(3):
                a = s*(.91+i*.25)
                bead(m,axis+Y*y+.117*(X*sin(a)+Z*cos(a)),.005,BRASS,6)
    outlet = Vector((.176,.995,.238))
    d = Vector((.65,-.72,-.19)).normalized()
    line(m,[(.09,1.075,.253),(.124,1.072,.252),outlet-.044*d,outlet],
         .022,BRONZE,12,smooth=3)
    turned(m,outlet,d,[(-.059,.026),(-.046,.032),(-.032,.032),(-.028,.025),(-.001,.024)],BRASS,10)
    for i in range(4):
        u = d.orthogonal().normalized()
        hoop(m,outlet-d*(.003+i*.007),u*.024,d.cross(u)*.024,.0025,GOLD,14)

    # The rig turns both instruments around X. Axial displacement along
    # those lines puts the wheel on the viewer's left without moving either
    # socket or introducing orbital motion as the valves turn.
    hub = Vector((.162,1.25,.3))
    wc = hub-X*.316
    turned(m,wc,X,[(-.004,.021),(.022,.024),(.029,.017),(.047,.017),(.069,.027)],BRONZE)
    for r,x,th,mat in ((.093,0,.011,BRASS),(.093,-.009,.0036,GOLD),(.083,-.003,.0025,GOLD)):
        hoop(wheel,wc+X*x,Y*r,Z*r,th,mat,36)
    for k in range(6):
        a = tau*k/6
        n = Y*cos(a)+Z*sin(a)
        turned(wheel,wc,n,[(.014,.009),(.028,.0065),(.074,.0045),(.086,.009)],GOLD,8)
        bead(wheel,wc+n*.093-X*.009,.004,BRONZE)
    turned(wheel,wc,-X,[(-.012,.019),(.008,.025),(.014,.022),(.019,.015)],BRASS,18)
    hoop(wheel,wc-X*.016,Y*.017,Z*.017,.003,GOLD)
    turned(wheel,wc,-X,[(.018,.012),(.026,.012),(.029,.008)],BRONZE,6)
    bead(wheel,wc-X*.029,.005,GOLD)
    emit("TankGauge",wheel,"BackpackTank",origin=hub)

    dial = Vector((-.152,1.32,.3))
    dc = dial+X*.304
    turned(m,dc,X,[(-.069,.02),(-.037,.021),(-.031,.044),(-.025,.05),(-.004,.05),(0,.046)],BRONZE,24)
    turned(m,dc,X,[(-.001,.044),(.002,.044)],"NK_Dial",28)
    hoop(m,dc,Y*.046,Z*.046,.005,GOLD,28)
    for i in range(17):
        a = radians(-120+15*i)
        n = Y*cos(a)+Z*sin(a)
        line(m,[dc+X*.002+n*r for r in (.029 if i%4==0 else .034,.04)],
             .0017 if i%4==0 else .001,INK if i<14 else "NK_Red",4)
    line(needle,[dc+X*.005-Y*.012,dc+X*.005,dc+X*.005+Y*.035],.0037,"NK_Red",6,
         taper=lambda t:1-.91*t**2)
    bead(needle,dc+X*.007,.006,BRASS,8)
    emit("TankNeedle",needle,"BackpackTank",origin=dial)
    emit("BackpackMesh",m,"BackpackTank")

    turned(glass,axis,Y,[(1.157,.101),(1.17,.104),(1.345,.104),(1.358,.101)],"NK_Glass",40)
    emit("TankGlass",glass,"BackpackTank")
    turned(fill,axis,Y,[(1.159,.058),(1.27,.055),(1.302,.038),(1.31,.017)],"NK_TankGlow",16)
    rng = random.Random(8128)
    # Pack successively denser concentric layers. Solid paper slivers keep
    # their edge highlights and silhouettes from every viewing direction.
    for layer,(r,count) in enumerate(((.058,64),(.073,112),(.09,164))):
        for i in range(count):
            a = i*2.39996+rng.uniform(-.18,.18)
            n = X*sin(a)+Z*cos(a)
            h = rng.uniform(1.161,1.316)+.009*sin(a*3)
            if i%21==0:
                h += .019
            p = axis+n*(r+rng.uniform(-.005,.003))+Y*h
            angle = rng.uniform(0,pi)
            u = Y*cos(angle)+Y.cross(n)*sin(angle)
            v = n.cross(u)
            tilt = rng.uniform(-.85,.85)
            v = v*cos(tilt)+n*sin(tilt)
            fill.box(p,(rng.uniform(.007,.013),rng.uniform(.0045,.0095),.0012),
                     "NK_Confetti%d"%rng.randrange(6),(u,v,u.cross(v)))
            if i%12==0:
                bead(fill,p+n*.006,.0026,"NK_Spark",5)
    emit("TankConfetti",fill,"BackpackTank")


def build():
    root = bpy.data.objects.new("CleanerAvatar", None)
    bpy.context.collection.objects.link(root)
    OBJECTS["CleanerAvatar"] = root
    JOINTS.clear()
    joint("Pelvis", None, (0.0, 0.95, 0.0))
    joint("Torso", "Pelvis", (0.0, 1.04, 0.0))
    joint("Head", "Torso", (0.0, 1.535, -0.005))
    for s, sx in (("L", -1), ("R", 1)):
        joint("Arm" + s, "Torso", (sx * 0.205, 1.43, 0.0))
        joint("Forearm" + s, "Arm" + s, (sx * 0.235, 1.15, 0.01))
    # The weapon socket in the right palm: its -Z runs down the forearm toward
    # the fingers and +Y leaves the back of the hand, so when the arm aims
    # forward Curtain Call's bell (-Z) points where Nick does.
    joint("WeaponMount", "ForearmR", (0.247, 0.835, 0.0), rx(-pi / 2))
    joint("HoseInlet", "ForearmR", (0.252, 0.94, 0.04))
    joint("BackpackTank", "Torso", (0.0, 1.27, 0.14))
    joint("HoseOutlet", "BackpackTank", (0.176, 0.995, 0.238))
    joint("CoatTails", "Pelvis", (0.0, 1.0, 0.115))
    for s, sx in (("L", -1), ("R", 1)):
        joint("Leg" + s, "Pelvis", (sx * 0.095, 0.92, 0.0))
        joint("Shin" + s, "Leg" + s, (sx * 0.1, 0.5, 0.005))
        joint("Foot" + s, "Shin" + s, (sx * 0.1, 0.09, 0.012))
    build_pelvis()
    build_coattails()
    build_torso()
    build_head()
    build_backpack()
    for s, sx in (("L", -1), ("R", 1)):
        build_leg(sx, s)
        build_arm(sx, s)
    return NAME


# --- export and inspection ------------------------------------------------------------------

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    palette()
    OBJECTS.clear()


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


def world_bounds():
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH":
            continue
        for v in ob.data.vertices:
            p = ob.matrix_world @ v.co
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
    # Back to game axes: x, y = blender z, z = -blender y.
    return (lo.x, lo.z, -hi.y), (hi.x, hi.z, -lo.y)


def verify(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    names = sorted(o.name for o in bpy.context.scene.objects)
    required = ["Pelvis", "Torso", "Head", "ArmL", "ArmR", "ForearmL", "ForearmR", "LegL", "LegR", "ShinL", "ShinR",
                "FootL", "FootR", "BackpackTank", "CoatTails", "CoatTailL", "CoatTailR", "WeaponMount",
                "HoseOutlet", "HoseInlet", "TankGauge", "TankNeedle", "Keyring", "TankGlass", "TankConfetti"]
    missing = [n for n in required if n not in names]
    lo, hi = world_bounds()
    tris = stats()
    mats = sorted({s.material.name for o in bpy.context.scene.objects if o.type == "MESH"
                   for s in o.material_slots if s.material})
    print("VERIFY nodes=%d missing=%s" % (len(names), missing))
    print("VERIFY bounds game min=(%.3f, %.3f, %.3f) max=(%.3f, %.3f, %.3f)" % (*lo, *hi))
    print("VERIFY tris=%d materials=%s" % (tris, ",".join(mats)))
    mount = bpy.context.scene.objects.get("WeaponMount")
    if mount is not None:
        w = mount.matrix_world
        print("VERIFY WeaponMount game=(%.3f, %.3f, %.3f)" % (w.translation.x, w.translation.z, -w.translation.y))
    rig = (ROOT / "game/factory/boss/cleaner_rig.gd").read_text(encoding="utf8")
    joints = rig.split("const JOINTS := {",1)[1].split("}",1)[0]
    entries = re.findall(r'&"([^"]+)":\s*\[&"([^"]*)",\s*Vector3\(([^)]+)\)',joints)
    errors = []
    for name,parent,xyz in entries:
        node = bpy.context.scene.objects.get(name)
        pos = tuple(map(float,xyz.split(",")))
        basis = game_matrix(rx(-pi/2) if name=="WeaponMount" else None,pos)
        if (node is None or not node.parent or node.parent.name != (parent or "CleanerAvatar")
                or any((a-b).length>1e-5 for a,b in zip(node.matrix_world,basis))):
            errors.append(name)
    print("VERIFY rig joints=%d errors=%s" % (len(entries),errors))
    ok = (not missing and not errors and len(entries)==23 and abs(hi[1]-1.85)<.025
          and abs(lo[1])<1e-5 and 45000<=tris<=90000)
    print("VERIFY", "OK" if ok else "FAILED")
    return ok


def render(name):
    """Neutral studio lit with two strip rims for the brass and dark wool."""
    out = Path(RENDER_DIR)
    out.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(_arg("--samples","16"))
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for backend in ("OPTIX","CUDA","METAL","HIP"):
        try:
            prefs.compute_device_type = backend
            prefs.refresh_devices()
            if any(d.type==backend for d in prefs.devices):
                for device in prefs.devices:
                    device.use = device.type==backend
                scene.cycles.device = "GPU"
                break
        except (TypeError,ValueError):
            continue
    scene.render.resolution_x = 864
    scene.render.resolution_y = 1440
    scene.render.resolution_percentage = int(_arg("--percent","100"))
    scene.render.use_persistent_data = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.color = (.24,.27,.34)
    cam = bpy.data.objects.new("Cam",bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    scene.collection.objects.link(cam)
    scene.camera = cam
    # Seamless sweep behind the subject, turned to match each camera.
    sweep = [(8,-.001),(-1,-.001)]+[(-1-sin(i*pi/24),.999-cos(i*pi/24)) for i in range(1,13)]+[(-2,9)]
    bg = bpy.data.meshes.new("Backdrop")
    bg.from_pydata([(x,y,z) for y,z in sweep for x in (-8,8)],[],
                   [(i,i+2,i+3,i+1) for i in range(0,len(sweep)*2-2,2)])
    bg.shade_smooth()
    floor = bpy.data.objects.new("Sweep",bg)
    scene.collection.objects.link(floor)
    floor.data.materials.append(make_material("Slate","353742",roughness=.81))
    lights = []
    for w,h,power,color in [(1.8,2.3,225,(1,.77,.6)),(2,2.2,105,(.69,.82,1)),
                            (.55,2.5,260,(1,.76,.5)),(.6,2,160,(.52,.75,1))]:
        lamp = bpy.data.lights.new("Softbox","AREA")
        lamp.shape, lamp.size, lamp.size_y = "RECTANGLE",w,h
        lamp.energy, lamp.color = power,color
        ob = bpy.data.objects.new("Softbox",lamp)
        scene.collection.objects.link(ob)
        lights.append(ob)
    views = {"front":(0,.015,-1),"back":(0,.015,1),"side":(1,.015,0),
             "back_left":(-.78,.26,1),"portrait":(-.33,.025,-1),"tank":(-.55,.2,1), "ready":(-.64,.30,1)}
    for view,direction in views.items():
        center = G((0,.924,.071))
        cam.data.ortho_scale = 1.982
        if view=="portrait":
            center,cam.data.ortho_scale = G((0,1.627,-.025)),.555
        if view=="tank":
            center,cam.data.ortho_scale = G((0,1.229,.244)),.875
        if view=="ready":
            # Preview only, after export. Approximate the base pose in cleaner_rig.gd.
            pose = {"ArmL":(.12,0,-.15),"ArmR":(.3,.1,.14),"ForearmL":(.4,0,0),
                    "ForearmR":(1,0,0),"LegL":(.05,.06,-.06),"LegR":(-.05,-.06,.06),
                    "ShinL":(-.12,0,0),"ShinR":(-.1,0,0),"CoatTails":(-.04,0,0)}
            for joint_name,(x,y,z) in pose.items():
                rotation = Matrix.Rotation(y,3,"Y") @ rx(x) @ Matrix.Rotation(z,3,"Z")
                ob = OBJECTS[joint_name]
                ob.matrix_basis = Matrix.Translation(ob.location) @ game_matrix(rotation)
        d = G(direction).normalized()
        cam.location = center+d*5
        floor.rotation_euler.z = math.atan2(-d.x,d.y)
        cam.rotation_euler = (center-cam.location).to_track_quat("-Z","Y").to_euler()
        right = Vector((0,0,1)).cross(d).normalized()
        for ob,(x,y,z) in zip(lights,[(-1.5,2,2.36),(1.7,1.8,.64),(1.2,-1.4,1.65),(-1.8,-1.2,.32)]):
            ob.location = G((0,1,0))+right*x+d*y+Vector((0,0,z))
            ob.rotation_euler = (G((0,1,0))-ob.location).to_track_quat("-Z","Y").to_euler()
        scene.render.filepath = str(out / ("%s_%s.png" % (name,view)))
        bpy.ops.render.render(write_still=True)


def main():
    reset()
    name = build()
    bpy.context.view_layer.update()
    tris = stats()
    lo, hi = world_bounds()
    path = export(name)
    print("EXPORTED %s %d bytes %d tris" % (path.name, path.stat().st_size, tris))
    print("BOUNDS game min=(%.3f, %.3f, %.3f) max=(%.3f, %.3f, %.3f)" % (*lo, *hi))
    if VERIFY and not verify(path):
        raise ValueError("Cleaner GLB verification failed")
    if RENDER_DIR:
        # When verification is requested, inspect the actual round-tripped
        # geometry, hierarchy, textures and materials under the same lights.
        if VERIFY:
            OBJECTS.clear()
            OBJECTS.update({o.name:o for o in bpy.context.scene.objects})
        render(name)


main()
