"""Hero props for Winter Garden, Ocean Terminal and Tidal Observatory.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
    --python-exit-code 1 --python scripts/blender/hero_winter_ocean_tidal.py [-- winter_blossom_tree ...]

Every prop is authored directly in Godot metres (+Y up). prop_mesh.point()
turns those into Blender axes and the Y-up glTF exporter turns them back,
so the numbers below are exactly what the map scripts see. Each prop is a
single mesh with a handful of materials: one node and a few draw calls.
Closed solids are re-wound by signed volume so they always face outward;
open sheets (petals, leaves, shells, sails) use double-sided materials.
"""
from math import cos, sin, pi, tau, sqrt, radians
from pathlib import Path
import random
import sys

import bpy
from mathutils import Matrix, Vector as V, noise
from mathutils.geometry import tessellate_polygon

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import material, point  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/rebuild"
UP = V((0, 1, 0))
X = V((1, 0, 0))
Z = V((0, 0, 1))


# ---------------------------------------------------------------- toolkit

def finish(name, rgb, metal=0.0, rough=0.5, glow=0.0, alpha=1.0, double=False):
    result = material(name, rgb, metal, rough, glow)
    result.use_backface_culling = not double
    if alpha < 1.0:
        shader = result.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Alpha"].default_value = alpha
        try:
            result.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            result.blend_method = "BLEND"
    return result


def ortho(w):
    w = V(w).normalized()
    a = UP if abs(w.y) < 0.9 else X
    u = a.cross(w).normalized()
    return u, w.cross(u), w


def bez(a, b, c, d, n):
    a, b, c, d = V(a), V(b), V(c), V(d)
    out = []
    for i in range(n):
        t = i / (n - 1)
        out.append(a * (1 - t) ** 3 + b * 3 * t * (1 - t) ** 2 + c * 3 * t * t * (1 - t) + d * t ** 3)
    return out


def along(path, t):
    f = t * (len(path) - 1)
    i = min(int(f), len(path) - 2)
    return path[i].lerp(path[i + 1], f - i)


def taper(a, b, n, power=1.0):
    return [a + (b - a) * (i / (n - 1)) ** power for i in range(n)]


_ICO = {}


def icosphere(level):
    if level in _ICO:
        return _ICO[level]
    t = (1 + 5 ** 0.5) / 2
    verts = [V(p).normalized() for p in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t),
                                         (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
             (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(level):
        cache = {}
        nxt = []

        def mid(i, j):
            key = (min(i, j), max(i, j))
            if key not in cache:
                cache[key] = len(verts)
                verts.append(((verts[i] + verts[j]) / 2).normalized())
            return cache[key]
        for a, b, c in faces:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            nxt += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        faces = nxt
    _ICO[level] = (list(verts), faces)
    return _ICO[level]


class Kit:
    """One mesh in Godot coordinates, with per-face material and shading."""

    def __init__(self):
        self.v, self.f, self.m, self.sm, self.mats = [], [], [], [], []

    def mat(self, m):
        self.mats.append(m)
        return len(self.mats) - 1

    def _orient(self, start):
        vol = 0.0
        for face in self.f[start:]:
            a = self.v[face[0]]
            for i in range(1, len(face) - 1):
                vol += a.dot(self.v[face[i]].cross(self.v[face[i + 1]]))
        if vol < 0:
            for i in range(start, len(self.f)):
                self.f[i] = tuple(reversed(self.f[i]))

    def poly(self, pts, faces, mat, smooth=True, closed=False):
        base = len(self.v)
        self.v.extend(V(p) for p in pts)
        start = len(self.f)
        for i, face in enumerate(faces):
            self.f.append(tuple(base + j for j in face))
            self.m.append(mat)
            self.sm.append(smooth[i] if isinstance(smooth, list) else smooth)
        if closed:
            self._orient(start)

    def mpoly(self, pts, faces, mats, smooth=True):
        """Open surface with a material per face (layered petal tiers)."""
        base = len(self.v)
        self.v.extend(V(p) for p in pts)
        for face, m in zip(faces, mats):
            self.f.append(tuple(base + j for j in face))
            self.m.append(m)
            self.sm.append(smooth)

    def rings(self, rings, mat, smooth=True, loop=False, cap0=False, cap1=False):
        pts, faces, sm, idx = [], [], [], []
        for r in rings:
            idx.append(list(range(len(pts), len(pts) + len(r))))
            pts.extend(r)
        pairs = [(i, i + 1) for i in range(len(rings) - 1)] + ([(len(rings) - 1, 0)] if loop else [])
        for a, b in pairs:
            A, B = idx[a], idx[b]
            if len(A) > 1 and len(B) > 1:
                n = len(A)
                for j in range(n):
                    k = (j + 1) % n
                    faces.append((A[j], A[k], B[k], B[j]))
                    sm.append(smooth)
            elif len(A) == 1:
                n = len(B)
                for j in range(n):
                    faces.append((A[0], B[(j + 1) % n], B[j]))
                    sm.append(smooth)
            elif len(B) == 1:
                n = len(A)
                for j in range(n):
                    faces.append((A[j], A[(j + 1) % n], B[0]))
                    sm.append(smooth)
        for flag, ring, first in ((cap0, rings[0], True), (cap1, rings[-1], False)):
            if not flag or len(ring) < 3:
                continue
            base = len(pts)
            pts.extend(ring)
            pts.append(sum(ring, V()) / len(ring))
            c = len(pts) - 1
            n = len(ring)
            for j in range(n):
                k = (j + 1) % n
                faces.append((c, base + k, base + j) if first else (c, base + j, base + k))
                sm.append(False)
        closed = loop or ((cap0 or len(rings[0]) == 1) and (cap1 or len(rings[-1]) == 1))
        self.poly(pts, faces, mat, sm, closed)

    def tube(self, path, radii, mat, sides=8, caps=True, smooth=True, twist=0.0):
        path = [V(p) for p in path]
        if isinstance(radii, (int, float)):
            radii = [radii] * len(path)
        tangents = []
        for i in range(len(path)):
            a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
            tangents.append((b - a).normalized())
        u, v, _ = ortho(tangents[0])
        rings = []
        for i, p in enumerate(path):
            t = tangents[i]
            if i:
                u = u - t * u.dot(t)
                if u.length < 1e-6:
                    u, v, _ = ortho(t)
                u.normalize()
                v = t.cross(u)
            r = radii[i]
            if r < 1e-5:
                rings.append([p])
                continue
            ph = twist * i
            rings.append([p + r * (cos(ph + tau * j / sides) * u + sin(ph + tau * j / sides) * v)
                          for j in range(sides)])
        self.rings(rings, mat, smooth, cap0=caps, cap1=caps)

    def loop(self, path, r, mat, sides=6, smooth=True):
        """A closed tube through a closed polyline (rims, hoops, wreaths)."""
        path = [V(p) for p in path]
        n = len(path)
        rings = []
        for i, p in enumerate(path):
            t = (path[(i + 1) % n] - path[i - 1]).normalized()
            c = sum(path, V()) / n
            out = (p - c)
            out = (out - t * out.dot(t)).normalized()
            side = t.cross(out)
            rings.append([p + r * (cos(tau * j / sides) * out + sin(tau * j / sides) * side) for j in range(sides)])
        self.rings(rings, mat, smooth, loop=True)

    def lathe(self, center, profile, mat, seg=24, axis=UP, smooth=True, loop=False, cap0=False, cap1=False,
              phase=0.0):
        c = V(center)
        u, v, w = ortho(axis)
        rings = []
        for r, h in profile:
            if r < 1e-6:
                rings.append([c + w * h])
            else:
                rings.append([c + w * h + r * (cos(phase + tau * j / seg) * u + sin(phase + tau * j / seg) * v)
                              for j in range(seg)])
        self.rings(rings, mat, smooth, loop, cap0, cap1)

    def torus(self, center, R, r, mat, axis=UP, seg=32, sides=8):
        self.lathe(center, [(R + r * cos(tau * i / sides), r * sin(tau * i / sides)) for i in range(sides)],
                   mat, seg, axis, loop=True)

    def cyl(self, center, r, depth, mat, axis=UP, seg=16, smooth=True):
        self.lathe(center, [(r, -depth / 2), (r, depth / 2)], mat, seg, axis, smooth, cap0=True, cap1=True)

    def box(self, c, size, mat, axes=None):
        c = V(c)
        ux, uy, uz = axes or (X, UP, Z)
        hx, hy, hz = (s / 2 for s in size)
        corners = [c + ux * sx * hx + uy * sy * hy + uz * sz * hz
                   for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        self.poly(corners, faces, mat, False, True)

    def bar(self, a, b, w, h, mat, up=None):
        a, b = V(a), V(b)
        d = b - a
        fwd = d.normalized()
        ref = V(up) if up is not None else (UP if abs(fwd.y) < 0.95 else X)
        side = fwd.cross(ref).normalized()
        top = side.cross(fwd)
        self.box((a + b) / 2, (w, h, d.length), mat, (side, top, fwd))

    def ellipsoid(self, c, radii, mat, seg=12, rows=8, axes=None, smooth=True):
        c = V(c)
        ux, uy, uz = axes or (X, UP, Z)
        rx, ry, rz = radii
        rings = [[c - uy * ry]]
        for i in range(1, rows):
            th = pi * i / rows
            rings.append([c + ux * rx * sin(th) * cos(tau * j / seg) - uy * ry * cos(th)
                          + uz * rz * sin(th) * sin(tau * j / seg) for j in range(seg)])
        rings.append([c + uy * ry])
        self.rings(rings, mat, smooth)

    def blob(self, c, r, mat, level=1, rough=0.22, freq=2.3, seed=0.0, squash=(1, 1, 1)):
        verts, faces = icosphere(level)
        c = V(c)
        off = V((seed * 1.7, seed * 0.9, seed * 2.3))
        pts = []
        for n in verts:
            k = 1 + rough * noise.noise(n * freq + off)
            pts.append(c + V((n.x * squash[0], n.y * squash[1], n.z * squash[2])) * r * k)
        self.poly(pts, faces, mat, True, True)

    def slab(self, poly2d, origin, u, v, thick, mat, smooth=False):
        area = 0.0
        for i in range(len(poly2d)):
            x0, y0 = poly2d[i - 1]
            x1, y1 = poly2d[i]
            area += x0 * y1 - x1 * y0
        if area < 0:
            poly2d = list(reversed(poly2d))
        o, u, v = V(origin), V(u), V(v)
        n = u.cross(v).normalized()
        cnt = len(poly2d)
        bottom = [o + u * x + v * y - n * thick / 2 for x, y in poly2d]
        top = [o + u * x + v * y + n * thick / 2 for x, y in poly2d]
        faces = []
        for tri in tessellate_polygon([[V((x, y, 0)) for x, y in poly2d]]):
            a, b, c = (poly2d[i] for i in tri)
            if (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) < 0:
                tri = (tri[0], tri[2], tri[1])
            faces.append(tuple(cnt + i for i in tri))
            faces.append((tri[0], tri[2], tri[1]))
        for i in range(cnt):
            j = (i + 1) % cnt
            faces.append((i, j, cnt + j, cnt + i))
        self.poly(bottom + top, faces, mat, smooth, True)

    def sheet(self, grid, mat, smooth=True):
        """Open quad sheet from a list of rows of points."""
        pts, faces = [], []
        cols = len(grid[0])
        for row in grid:
            pts.extend(row)
        for i in range(len(grid) - 1):
            for j in range(cols - 1):
                a = i * cols + j
                faces.append((a, a + 1, a + cols + 1, a + cols))
        self.poly(pts, faces, mat, smooth)

    def flower(self, c, normal, r, petal, heart, petals=5, roll=0.0, cup=0.35, notch=True):
        n = V(normal).normalized()
        u, v, _ = ortho(n)
        c = V(c)
        pts, faces = [], []
        for i in range(petals):
            a = roll + tau * i / petals
            d = cos(a) * u + sin(a) * v
            s = -sin(a) * u + cos(a) * v
            base = len(pts)
            pts += [c + d * r * 0.10 + n * r * 0.05,
                    c + d * r * 0.55 + s * r * 0.36 + n * r * cup * 0.45,
                    c + d * r * 0.98 + s * r * 0.20 + n * r * cup,
                    c + d * r * (0.82 if notch else 1.05) + n * r * cup * 0.92,
                    c + d * r * 0.98 - s * r * 0.20 + n * r * cup,
                    c + d * r * 0.55 - s * r * 0.36 + n * r * cup * 0.45]
            for k in range(1, 5):
                faces.append((base, base + k, base + k + 1))
        self.poly(pts, faces, petal, True)
        h = r * 0.17
        tip = c + n * r * 0.22
        ring = [c + n * r * 0.08 + (cos(tau * j / 4 + roll) * u + sin(tau * j / 4 + roll) * v) * h for j in range(4)]
        self.rings([[c], ring, [tip]], heart, True)

    def leaf(self, base, direction, normal, length, width, mat, fold=0.25):
        d = V(direction).normalized()
        n = V(normal)
        n = (n - d * n.dot(d)).normalized()
        s = d.cross(n)
        b = V(base)
        tip = b + d * length
        mid = b + d * length * 0.45
        pts = [b, mid + s * width - n * width * fold, tip, mid - s * width - n * width * fold]
        self.poly(pts, [(0, 1, 2), (0, 2, 3)], mat, True)

    def scallop(self, root, out, normal, length, spread, ribs, mat, rows=4, depth=0.07, cup=0.16):
        """A fluted fan shell. root is the hinge, out runs to the scalloped lip."""
        out = V(out).normalized()
        n = V(normal)
        n = (n - out * n.dot(out)).normalized()
        side = out.cross(n)
        root = V(root)
        grid = []
        cols = ribs * 2 + 1
        for i in range(1, rows + 1):
            t = i / rows
            row = []
            for j in range(cols):
                phi = -spread + 2 * spread * j / (cols - 1)
                lip = length * (1 - 0.10 * (phi / spread) ** 2)
                flute = depth * t * (1.0 if j % 2 else -0.35)
                bowl = -cup * length * sin(pi * t) * 0.5 * cos(phi * 1.1)
                row.append(root + (cos(phi) * out + sin(phi) * side) * lip * t + n * (flute + bowl + 0.18 * length * t * t))
            grid.append(row)
        pts = [root] + [p for row in grid for p in row]
        faces = [(0, 1 + j, 2 + j) for j in range(cols - 1)]
        for i in range(rows - 1):
            for j in range(cols - 1):
                a = 1 + i * cols + j
                faces.append((a, a + 1, a + cols + 1, a + cols))
        self.poly(pts, faces, mat, True)
        return grid[-1]

    def build(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([point(p) for p in self.v], [], self.f)
        for m in self.mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", self.m)
        mesh.polygons.foreach_set("use_smooth", self.sm)
        mesh.update()
        mesh.validate(clean_customdata=False)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(obj, filename, bounds_low, bounds_high, budget):
    bpy.context.view_layer.update()
    data = obj.data
    data.calc_loop_triangles()
    tris = len(data.loop_triangles)
    pts = [obj.matrix_world @ v.co for v in data.vertices]
    # Back to Godot axes for the report and the asserts.
    godot = [V((p.x, p.z, -p.y)) for p in pts]
    low = tuple(round(min(p[i] for p in godot), 3) for i in range(3))
    high = tuple(round(max(p[i] for p in godot), 3) for i in range(3))
    print(f"HERO {filename}: {tris} tris, {len(data.materials)} materials, low {low}, high {high}", flush=True)
    assert tris <= budget, f"{filename} over budget {tris} > {budget}"
    assert all(low[i] >= bounds_low[i] - 1e-4 for i in range(3)), (filename, low, bounds_low)
    assert all(high[i] <= bounds_high[i] + 1e-4 for i in range(3)), (filename, high, bounds_high)
    OUT.mkdir(parents=True, exist_ok=True)
    out_path = OUT / filename
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format='GLB', export_yup=True,
                              export_materials='EXPORT', export_normals=True, export_texcoords=False,
                              export_animations=False, export_cameras=False, export_lights=False)
    assert out_path.exists() and out_path.stat().st_size > 1024, out_path
    print(f"HERO wrote {out_path} ({out_path.stat().st_size} bytes)", flush=True)


# ------------------------------------------------------- winter: sakura

def frames(path):
    """Parallel-transport frames along a polyline: (point, tangent, u, v)."""
    path = [V(p) for p in path]
    out = []
    u = None
    for i, p in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
        t = (b - a).normalized()
        if u is None:
            u, v, _ = ortho(t)
        else:
            u = u - t * u.dot(t)
            if u.length < 1e-6:
                u, v, _ = ortho(t)
            u.normalize()
        v = t.cross(u)
        out.append((p, t, u, v))
    return out


def gnarl(k, path, radii, mat, sides=10, amp=0.16, seed=0.0, flutes=5, caps=True):
    """A bark tube with twisting ridges and burls, not a clean cylinder."""
    if isinstance(radii, (int, float)):
        radii = [radii] * len(path)
    rings = []
    off = V((seed * 1.3, seed * 0.7, seed * 2.1))
    for i, (p, t, u, v) in enumerate(frames(path)):
        r = radii[i]
        ring = []
        for j in range(sides):
            a = tau * j / sides
            d = cos(a) * u + sin(a) * v
            burl = noise.noise(p * 1.9 + d * 0.8 + off)
            ridge = cos(a * flutes + i * 0.42 + seed)
            ring.append(p + d * r * (1 + amp * burl + amp * 0.55 * ridge))
        rings.append(ring)
    k.rings(rings, mat, True, cap0=caps, cap1=caps)


def mini_blossom(k, c, n, r, mat, roll=0.0):
    """Five-petal star in five triangles, for the dense crown of a spray."""
    u, v, _ = ortho(n)
    c = V(c)
    pts = [c + n * r * 0.12]
    faces = []
    for i in range(5):
        a = roll + tau * i / 5
        d = cos(a) * u + sin(a) * v
        s = -sin(a) * u + cos(a) * v
        pts += [c + d * r * 0.66 + s * r * 0.43 + n * r * 0.12, c + d * r * 1.06 + n * r * 0.24,
                c + d * r * 0.66 - s * r * 0.43 + n * r * 0.12]
        b = len(pts) - 3
        faces += [(0, b, b + 1), (0, b + 1, b + 2)]
    k.poly(pts, faces, mat, True)


def winter_blossom_tree():
    """Origin: centre of the fountain basin floor. Soil crown sits at y=0.79.

    Gnarled dark bark, fine forked twigs, and layered blossom sprays: each
    spray is a fan of overlapping puffs clad in open flowers on every side,
    underside included. Every petal, garland and lantern stays
    above 3.15 m so the Petal Ring walk beyond the 2.14 m basin keeps a clear
    head height under the canopy.
    """
    reset()
    k = Kit()
    rng = random.Random(5302)
    bark = k.mat(finish("CherryBarkDark", "3d2519", 0, 0.9))
    warm = k.mat(finish("CherryBarkWarm", "6b3f27", 0, 0.8))
    moss = k.mat(finish("BarkLichen", "5d6b45", 0, 0.9))
    tones = [k.mat(finish("SakuraRose", "e2648f", 0, 0.62, 0.14, double=True)),
             k.mat(finish("SakuraPink", "ff9dbd", 0, 0.58, 0.16, double=True)),
             k.mat(finish("SakuraBlush", "ffc3d6", 0, 0.56, 0.18, double=True)),
             k.mat(finish("SakuraIvory", "fff0f2", 0, 0.52, 0.20, double=True))]
    heart = k.mat(finish("BlossomHeart", "ffcf63", 0.2, 0.5, 0.7))
    cord = k.mat(finish("LanternCord", "8a2c2c", 0, 0.6))
    brass = k.mat(finish("LanternBrass", "c98b3e", 0.85, 0.32))
    paper = k.mat(finish("PaperLantern", "ffb45e", 0, 0.45, 4.2))
    blush_paper = k.mat(finish("PaperLanternRose", "ff9a78", 0, 0.45, 3.6))
    SKIRT, REACH, CEIL = 3.15, 3.55, 6.60

    def clamp(p):
        flat = V((p.x, 0, p.z))
        if flat.length > REACH:
            flat = flat.normalized() * REACH
        return V((flat.x, min(p.y, CEIL), flat.z))

    def lean(t):
        return V((0.20 * sin(t * 2.2) - 0.10 * t, 0, 0.13 * sin(t * 1.7 + 0.5)))

    # Three gnarled strands twist around a fluted heartwood.
    top = 3.20
    gnarl(k, [V((0, 0.62 + t * (top - 0.62), 0)) + lean(t) for t in (i / 12 for i in range(13))],
          taper(0.42, 0.22, 13), bark, sides=14, amp=0.14, seed=0.4, flutes=6)
    for s in range(3):
        a0 = s * tau / 3
        path, radii = [], []
        for i in range(17):
            t = i / 16
            a = a0 + t * 1.35 * pi
            rs = 0.25 * (1 - 0.35 * t) + 0.22 * (1 - t) ** 3
            p = V((rs * cos(a), 0.62 + t * (top - 0.62), rs * sin(a))) + lean(t)
            p += V((noise.noise(V((t * 3, s, 0))), 0, noise.noise(V((0, s, t * 3))))) * 0.06
            path.append(p)
            radii.append((0.25 - 0.10 * t) * (1 + 0.14 * sin(t * 9 + s)) + 0.10 * (1 - t) ** 4)
        gnarl(k, path, radii, warm if s == 1 else bark, sides=11, amp=0.20, seed=s * 1.7, flutes=4)
    # Buttress roots grip the soil crown inside the basin.
    for i in range(9):
        a = i * tau / 9 + rng.uniform(-0.2, 0.2)
        d = V((cos(a), 0, sin(a)))
        gnarl(k, bez(V((0, 1.30, 0)) + d * 0.22 + lean(0.2), V((0, 1.02, 0)) + d * 0.52,
                     V((0, 0.86, 0)) + d * 0.82, V((0, 0.745, 0)) + d * 1.06, 7),
              taper(0.21, 0.035, 7), bark if i % 2 else warm, sides=7, amp=0.22, seed=i * 0.9, flutes=3)
    # Lichen patches on the lower trunk.
    for i in range(6):
        a = i * 2.1
        p = V((0.36 * cos(a), 1.2 + 0.28 * i, 0.36 * sin(a))) + lean((1.2 + 0.28 * i - 0.62) / 2.58)
        k.blob(p, 0.09 + 0.02 * (i % 2), moss, 1, 0.35, 4.0, i, (1.1, 0.55, 1.1))

    crown = V((0, top, 0)) + lean(1.0)
    tips, hooks, drapes = [], [], []

    def fork(base, way, length, radius, depth, idx):
        """Fine forked twigs. Each fork ends in a blossom spray."""
        end = clamp(base + way * length)
        mid = base.lerp(end, 0.5) + UP * 0.06 + V((rng.uniform(-1, 1), 0, rng.uniform(-1, 1))) * 0.05
        gnarl(k, [base, mid, end], [radius, radius * 0.75, radius * 0.45], warm if depth % 2 else bark,
              sides=5, amp=0.12, seed=idx + depth, flutes=2, caps=False)
        if depth >= 2:
            tips.append((end, way, 0.58 + 0.08 * rng.random()))
            return
        for q in (-1, 1):
            side = way.cross(UP)
            if side.length < 1e-4:
                side = X
            side.normalize()
            nw = (way + side * q * rng.uniform(0.45, 0.75) + UP * rng.uniform(0.15, 0.45)).normalized()
            fork(end, nw, length * rng.uniform(0.55, 0.72), radius * 0.62, depth + 1, idx * 3 + q)

    limbs = 7
    for i in range(limbs):
        a = i * tau / limbs + 0.3 + rng.uniform(-0.18, 0.18)
        d = V((cos(a), 0, sin(a)))
        side = d.cross(UP).normalized()
        reach = rng.uniform(2.70, 3.25)
        lift = rng.uniform(4.35, 5.05)
        s0 = crown + UP * (-0.40 + 0.13 * (i % 3)) + d * 0.12
        end = clamp(V((crown.x, 0, crown.z)) + d * reach + UP * lift)
        # Elbowed limbs: a low kink, then a sweep up and out.
        kink = s0 + d * 0.75 + UP * 0.55 + side * 0.18 * (1 if i % 2 else -1)
        path = bez(s0, kink + UP * 0.35, end - d * 0.85 + UP * 0.10, end, 13)
        gnarl(k, path, taper(0.24, 0.07, 13), warm if i % 2 else bark, sides=9, amp=0.18, seed=i * 2.3,
              flutes=3)
        tips.append((end, (d + UP * 0.5).normalized(), 1.08))
        drapes.append(along(path, 0.78))
        for j, t in enumerate((0.38, 0.60, 0.82)):
            base = along(path, t)
            sgn = 1 if (i + j) % 2 else -1
            way = (d * 0.65 + side * sgn * 0.60 + UP * rng.uniform(0.35, 0.75)).normalized()
            end2 = clamp(base + way * rng.uniform(0.95, 1.30))
            gnarl(k, bez(base, base + way * 0.45 + UP * 0.10, end2 - way * 0.30, end2, 7),
                  taper(0.11, 0.035, 7), bark if j % 2 else warm, sides=6, amp=0.15, seed=i + j * 0.7, flutes=2)
            tips.append((end2, way, 0.86))
            if j == 1:
                hooks.append(along(path, 0.52))
            if j == 2:
                drapes.append(end2)
            fork(end2, (way + UP * 0.3).normalized(), rng.uniform(0.55, 0.75), 0.034, 1, i * 7 + j)
    for i in range(4):
        a = i * tau / 4 + 1.0
        d = V((cos(a), 0, sin(a)))
        end = clamp(crown + d * 1.05 + UP * 3.30)
        gnarl(k, bez(crown, crown + UP * 1.1, end - UP * 0.9, end, 9), taper(0.17, 0.05, 9), bark, sides=8,
              amp=0.16, seed=10 + i, flutes=3)
        tips.append((end, (d + UP * 2).normalized(), 1.0))

    def blossom(c, n, r, tone, roll):
        """Lite open blossom: five cupped petals with a notched tip and a
        gold heart, 16 triangles."""
        u, v, _ = ortho(n)
        pts = [c + n * r * 0.06]
        faces, mats = [], []
        for i in range(5):
            a = roll + tau * i / 5
            d = cos(a) * u + sin(a) * v
            s = -sin(a) * u + cos(a) * v
            b = len(pts)
            pts += [c + d * r * 0.45 + s * r * 0.40 + n * r * 0.10, c + d * r * 1.0 + s * r * 0.22 + n * r * 0.26,
                    c + d * r * 0.86 + n * r * 0.24, c + d * r * 1.0 - s * r * 0.22 + n * r * 0.26,
                    c + d * r * 0.45 - s * r * 0.40 + n * r * 0.10]
            faces += [(0, b, b + 1), (0, b + 1, b + 2), (0, b + 2, b + 3)]
            mats += [tone] * 3
        b = len(pts)
        pts += [c + n * r * 0.16 + u * r * 0.16, c + n * r * 0.16 + (-0.5 * u + 0.87 * v) * r * 0.16,
                c + n * r * 0.16 + (-0.5 * u - 0.87 * v) * r * 0.16]
        faces.append((b, b + 1, b + 2))
        mats.append(heart)
        k.mpoly(pts, faces, mats, True)

    puffs = []

    def clump(p, n, R, idx, tone_shift):
        """Reserve one soft puff of bloom; bloom_out() dresses them together."""
        low_y = p.y - R * 0.62
        if low_y < SKIRT + 0.10:
            p = p + UP * (SKIRT + 0.10 - low_y)
        far = V((p.x, 0, p.z)).length + R
        if far > 4.30:
            p = p - V((p.x, 0, p.z)).normalized() * (far - 4.30)
        puffs.append((p, n, R, idx, tone_shift))

    def bloom_out():
        """Each puff is a rounded heart, rose below and blush on top, clad in
        open flowers on every side, so the walk underneath sees blossom too."""
        def inside(q, own, depth):
            return any(i != own and (V(((q - p).x, (q - p).y / 0.62, (q - p).z))).length < R * depth
                       for i, (p, _, R, _, _) in enumerate(puffs))

        for own, (p, n, R, idx, shift) in enumerate(puffs):
            verts, faces = icosphere(1)
            seed = V((idx * 1.7, idx * 0.3, shift * 2.1))
            pts = [p + V((d.x, d.y * 0.60, d.z)) * R * (0.80 + 0.20 * noise.noise(d * 2.2 + seed)) for d in verts]
            kept = [f for f in faces if not all(inside(pts[j], own, 0.72) for j in f)]
            rows = [sum((verts[j] for j in f), V()).y / 3 + 0.18 * noise.noise(pts[f[0]] * 3) for f in kept]
            k.mpoly(pts, kept, [tones[0] if y < -0.05 else tones[1] if y < 0.62 else tones[2] for y in rows], True)
            count = 42 if R > 0.42 else 30
            for m in range(count):
                y = 1 - 2 * (m + 0.5) / count
                ring = sqrt(1 - y * y)
                a = m * 2.39996 + idx
                d = V((cos(a) * ring, y, sin(a) * ring))
                q = p + V((d.x, d.y * 0.62, d.z)) * R * rng.uniform(0.86, 0.98)
                if inside(q, own, 0.86) or q.y < SKIRT + 0.06:
                    continue
                look = (V((d.x, d.y * 1.5, d.z)) + V([rng.uniform(-.35, .35) for _ in range(3)])).normalized()
                light = y + rng.uniform(-0.55, 0.55)
                tone = tones[0] if light < -1.25 else tones[1] if light < -0.15 else tones[2] if light < 0.75 else tones[3]
                r = R * rng.uniform(0.21, 0.29)
                if m % 5 == 0:
                    blossom(q, look, r * 0.92, tone, rng.uniform(0, tau))
                else:
                    mini_blossom(k, q, look, r, tone, rng.uniform(0, tau))

    def spray(p, outward, size, idx):
        """A layered bough spray: overlapping scalloped cushions fanned out
        and up from the twig tip, never a single round cloud."""
        flat = V((outward.x, 0, outward.z))
        flat = flat.normalized() if flat.length > 1e-4 else X
        side = flat.cross(UP).normalized()
        if size >= 1.0:
            layout = [(V((0, 0.10, 0)), 0.62, UP), (flat * 0.45, 0.50, flat * 0.7 + UP),
                      (side * 0.42 + flat * 0.1, 0.46, side * 0.6 + UP), (-side * 0.42 + flat * 0.1, 0.46, -side * 0.6 + UP),
                      (flat * 0.15 + UP * 0.30, 0.44, UP + flat * 0.2)]
        elif size >= 0.8:
            layout = [(V((0, 0.08, 0)), 0.55, UP + flat * 0.3), (flat * 0.40 + side * 0.18, 0.44, flat * 0.7 + UP),
                      (-side * 0.36, 0.42, -side * 0.6 + UP)]
        else:
            layout = [(V((0, 0.05, 0)), 0.52, UP + flat * 0.4), (flat * 0.30 + side * 0.20, 0.40, flat + UP)]
        for c_i, (off, r, nrm) in enumerate(layout):
            n = (V(nrm) + V((rng.uniform(-.2, .2), 0, rng.uniform(-.2, .2)))).normalized()
            clump(p + off * size, n, r * size * rng.uniform(0.9, 1.1), idx * 7 + c_i, (idx + c_i) % 2)

    for idx, (p, outward, size) in enumerate(tips):
        spray(p, outward, size, idx)
    bloom_out()

    # Weeping blossom strands hang from the outer limbs to 3.3 m.
    for i, top_p in enumerate(drapes):
        for s in range(1 + i % 2):
            start = top_p + V((rng.uniform(-.25, .25), -0.05, rng.uniform(-.25, .25)))
            length = min(rng.uniform(0.55, 1.0), start.y - 3.30)
            if length < 0.25:
                continue
            pts = [start + V((0.04 * sin(q * 1.3 + i), -length * q / 6, 0.04 * cos(q * 1.1 + s))) for q in range(7)]
            k.tube(pts, 0.006, warm, 3, caps=False)
            for q in range(1, 7):
                n = V((sin(q * 2.1 + i), 0.3, cos(q * 1.7 + s))).normalized()
                k.flower(pts[q], n, 0.075 + 0.015 * (q % 2), tones[(q + i) % 4], heart, roll=q * 1.3)

    # Garlands swag between neighbouring limbs.
    for i in range(limbs):
        a = drapes[i * 2] if i * 2 < len(drapes) else None
        b = drapes[((i + 1) % limbs) * 2] if ((i + 1) % limbs) * 2 < len(drapes) else None
        if a is None or b is None or (a - b).length > 3.2:
            continue
        pts = []
        for q in range(13):
            t = q / 12
            p = a.lerp(b, t) - UP * 0.55 * sin(pi * t)
            p.y = max(p.y, 3.35)
            pts.append(p)
        k.tube(pts, 0.008, cord, 4, caps=False)
        for q in range(1, 12):
            n = (UP * 0.2 + V((sin(q), 0, cos(q)))).normalized()
            k.flower(pts[q] - UP * 0.03, n, 0.085, tones[(q + i) % 4], heart, roll=q)
            if q % 3 == 0:
                k.leaf(pts[q], (V((cos(q), -0.6, sin(q)))).normalized(), UP, 0.12, 0.04, tones[0])

    # Warm ribbed paper lanterns hang from the lower limbs.
    for i, hook in enumerate(hooks):
        globe = V((hook.x, max(3.42, hook.y - 1.00 - 0.12 * (i % 3)), hook.z))
        k.tube([hook, globe + UP * 0.21], 0.008, cord, 4, caps=False)
        glass = paper if i % 3 else blush_paper
        prof = [(0.0, 0.19)] + [(0.155 * sin(pi * q / 10), 0.19 * cos(pi * q / 10)) for q in range(1, 10)] + [(0.0, -0.19)]
        k.lathe(globe, prof, glass, 18)
        for q in range(2, 9, 2):
            y = 0.19 * cos(pi * q / 10)
            k.torus(globe + UP * y, 0.155 * sin(pi * q / 10) + 0.004, 0.005, brass, UP, 18, 4)
        for f in (-1, 1):
            k.cyl(globe + UP * f * 0.18, 0.07, 0.04, cord, UP, 12)
        k.tube([globe - UP * 0.20, globe - UP * 0.36], [0.02, 0.035], cord, 6)
    obj = k.build("WinterBlossomTree")
    export(obj, "winter_blossom_tree.glb", (-4.5, 0.3, -4.5), (4.5, 8.2, 4.5), 78000)


# -------------------------------------------------- winter: flower clock

def winter_market_clock():
    """Frontispiece for the Clockflower Market gable. Origin: bottom centre
    of the back plate; +Z faces out of the gable towards Market Gate."""
    reset()
    k = Kit()
    rng = random.Random(4471)
    timber = k.mat(finish("ChaletTimber", "7b3f26", 0, 0.7))
    dark = k.mat(finish("ChaletEaves", "4c2618", 0, 0.75))
    gold = k.mat(finish("ClockGilt", "e6b052", 0.88, 0.28))
    jade = k.mat(finish("ConservatoryJade", "1e5b52", 0.15, 0.45))
    face = k.mat(finish("GlowingClockFace", "ffe2a1", 0, 0.3, 1.8))
    ink = k.mat(finish("ClockInk", "2a1a12", 0.3, 0.4))
    leaf = k.mat(finish("WreathLeaf", "3f8a4a", 0, 0.6, double=True))
    reds = [k.mat(finish("WreathRose", "d8344f", 0, 0.55, 0.06, double=True)),
            k.mat(finish("WreathPink", "f690b2", 0, 0.55, 0.08, double=True)),
            k.mat(finish("WreathCream", "fff1df", 0, 0.5, 0.08, double=True))]
    lamp = k.mat(finish("MarketLantern", "ffb85a", 0, 0.25, 4.0))
    W, SPRING, R = 0.95, 1.05, 0.95
    clock = V((0, SPRING, 0.08))

    # Back plate: a round-headed conservatory arch.
    outline = [(-W, 0), (W, 0), (W, SPRING)] + \
              [(R * cos(pi * i / 20), SPRING + R * sin(pi * i / 20)) for i in range(1, 20)] + [(-W, SPRING)]
    k.slab(outline, V((0, 0, 0.03)), X, UP, 0.06, jade)
    arch = [V((-W - 0.02, 0, 0.07)), V((-W - 0.02, SPRING, 0.07))] + \
           [V(((R + 0.02) * cos(pi - pi * i / 24), SPRING + (R + 0.02) * sin(pi * i / 24), 0.07)) for i in range(1, 24)] + \
           [V((W + 0.02, SPRING, 0.07)), V((W + 0.02, 0, 0.07))]
    k.tube(arch, 0.035, gold, sides=6)
    # Glazing bars fan out from the clock into the arch head.
    for i in range(9):
        a = pi * (i + 0.5) / 9
        d = V((cos(a), sin(a), 0))
        k.bar(clock + d * 0.78 + Z * -0.01, clock + d * 0.93 + Z * -0.01, 0.022, 0.03, gold, Z)
    # Pilasters with stepped capitals and lantern sconces.
    for s in (-1, 1):
        x = s * (W - 0.02)
        k.box((x, SPRING / 2, 0.10), (0.15, SPRING, 0.10), jade)
        for y in (0.06, SPRING - 0.12, SPRING - 0.04):
            k.box((x, y, 0.11), (0.20, 0.05, 0.13), gold)
        for f in (-0.035, 0.035):
            k.box((x + f, SPRING / 2, 0.155), (0.018, SPRING - 0.25, 0.012), gold)
        arm = V((x, SPRING + 0.22, 0.16))
        k.tube([V((x, SPRING + 0.1, 0.10)), arm, arm + Z * 0.14], 0.014, gold, sides=5)
        k.lathe(arm + Z * 0.14 + UP * 0.06, [(0.0, 0.05), (0.06, 0.02), (0.05, 0.0), (0.0, 0.0)], gold, 10)
        k.ellipsoid(arm + Z * 0.14 - UP * 0.04, (0.06, 0.08, 0.06), lamp, 10, 6)
    # Clock: gilt bezel, glowing dial, numerals and hands at ten past ten.
    k.cyl(clock + Z * 0.02, 0.50, 0.08, gold, Z, 40)
    k.torus(clock + Z * 0.07, 0.48, 0.035, gold, Z, 40, 8)
    k.cyl(clock + Z * 0.05, 0.43, 0.06, face, Z, 40)
    for i in range(12):
        a = tau * i / 12
        d = V((sin(a), cos(a), 0))
        big = i % 3 == 0
        k.bar(clock + d * (0.31 if big else 0.34) + Z * 0.085, clock + d * 0.40 + Z * 0.085,
              0.04 if big else 0.022, 0.012, ink, Z)
    for ang, length, width in ((radians(-60), 0.24, 0.05), (radians(60), 0.34, 0.032)):
        d = V((sin(ang), cos(ang), 0))
        tip = clock + d * length + Z * 0.095
        k.slab([(-width / 2, -0.05), (width / 2, -0.05), (width * 0.9, length * 0.62),
                (0, length + 0.03), (-width * 0.9, length * 0.62)],
               clock + Z * 0.095, d.cross(Z) * -1, d, 0.012, ink)
        k.ellipsoid(tip - d * 0.06, (0.03, 0.03, 0.01), ink, 8, 4)
    k.cyl(clock + Z * 0.105, 0.035, 0.03, gold, Z, 12)
    # Floral wreath: leaf collar studded with roses, pinks and cream blooms.
    for i in range(30):
        a = tau * i / 30
        d = V((cos(a), sin(a), 0))
        root = clock + d * 0.55 + Z * 0.08
        k.leaf(root, (d + Z * 0.2 + V((-d.y, d.x, 0)) * 0.6).normalized(), Z, 0.22, 0.07, leaf)
        k.leaf(root, (d - V((-d.y, d.x, 0)) * 0.5).normalized(), Z + d * 0.3, 0.18, 0.06, leaf)
    for i in range(22):
        a = tau * (i + 0.5) / 22
        d = V((cos(a), sin(a), 0))
        c = clock + d * (0.64 + 0.05 * sin(i * 2.7)) + Z * 0.14
        kind = reds[i % 3]
        r = 0.075 + 0.02 * ((i * 7) % 3) / 2
        k.blob(c, r * 0.62, kind, 1, 0.12, 3.0, i, (1, 1, 0.75))
        k.flower(c + Z * 0.01, (Z + d * 0.3).normalized(), r * 1.25, kind, kind, 5, i * 1.3, 0.55, False)
    # Chalet eaves: shingled hood, carved bargeboards and a gilt ridge.
    ridge_y, eave_y, eave_x, depth = 2.40, 1.70, 1.22, 0.62
    for s in (-1, 1):
        a = V((0, ridge_y, 0.0))
        b = V((s * eave_x, eave_y, 0.0))
        run = (b - a)
        u = run.normalized()
        normal = Z.cross(u) if s > 0 else u.cross(Z)
        k.box((a + b) / 2 + Z * depth / 2 + normal * 0.03, (run.length + 0.04, 0.06, depth), dark,
              (u, normal, Z))
        for row in range(4):
            t0 = 0.12 + row * 0.22
            y_line = a.lerp(b, t0) + normal * 0.065
            k.bar(y_line, y_line + Z * depth, 0.04, 0.025, timber)
        # Scalloped bargeboard along the front edge.
        for j in range(7):
            t = (j + 0.5) / 7
            p = a.lerp(b, t) + Z * (depth + 0.015) - normal * 0.05
            k.slab([(0.075 * cos(pi + pi * q / 6), 0.075 * sin(pi + pi * q / 6)) for q in range(7)],
                   p, u, normal, 0.03, timber)
        k.tube([a + Z * (depth + 0.03) + normal * 0.06, b + Z * (depth + 0.03) + normal * 0.06], 0.02, gold, 6)
        # Knee brace
        k.tube([V((s * 0.88, eave_y - 0.32, 0.06)), V((s * 1.02, eave_y - 0.06, depth * 0.75))], 0.025, timber, 6)
        # Hanging flower basket under each eave.
        hook = V((s * 1.10, eave_y - 0.05, depth * 0.62))
        basket = hook - UP * 0.42
        k.tube([hook, basket + UP * 0.08], 0.008, gold, 4, caps=False)
        k.lathe(basket, [(0.0, -0.08), (0.10, -0.06), (0.14, 0.02), (0.15, 0.05), (0.0, 0.05)], gold, 12)
        for j in range(7):
            ang = tau * j / 7
            d = V((cos(ang), 0, sin(ang)))
            k.leaf(basket + UP * 0.04 + d * 0.06, (d - UP * 0.6).normalized(), UP, 0.20, 0.05, leaf)
            k.flower(basket + UP * 0.09 + d * 0.09, (UP + d * 0.8).normalized(), 0.06, reds[j % 3], gold,
                     5, j, 0.5, False)
    k.tube([V((0, ridge_y + 0.05, -0.02)), V((0, ridge_y + 0.05, depth + 0.05))], 0.035, gold, 8)
    k.lathe(V((0, ridge_y + 0.08, depth + 0.02)),
            [(0.0, 0.0), (0.04, 0.02), (0.03, 0.12), (0.055, 0.18), (0.0, 0.30)], gold, 10)
    # Gable face behind the hood.
    k.slab([(-eave_x + 0.08, eave_y + 0.02), (eave_x - 0.08, eave_y + 0.02), (0, ridge_y - 0.04)],
           V((0, 0, 0.02)), X, UP, 0.04, timber)
    # Window box of blooms along the sill.
    k.box((0, 0.07, 0.17), (1.70, 0.14, 0.22), timber)
    k.box((0, 0.145, 0.17), (1.76, 0.025, 0.25), gold)
    for i in range(14):
        x = -0.78 + 1.56 * i / 13
        k.leaf(V((x, 0.15, 0.18)), (UP + Z * 0.5 + X * 0.3 * sin(i)).normalized(), Z, 0.20, 0.05, leaf)
        k.flower(V((x + 0.03, 0.27 + 0.04 * sin(i * 1.7), 0.22)), (Z + UP * 0.6).normalized(), 0.065,
                 reds[i % 3], gold, 5, i * 2.1, 0.5, False)
    obj = k.build("WinterMarketClock")
    export(obj, "winter_market_clock.glb", (-1.4, -0.01, -0.06), (1.4, 2.85, 0.75), 30000)


# ------------------------------------------------ winter: corner café

def winter_cafe_arcade():
    """Café Fleuri: an alpine patisserie and flower stall built into the
    north-west corner of the glasshouse, outside the walkable contour.

    Origin: the corner column at world (-12.68, 0, -4.22). One shopfront
    faces +Z into the Clockflower transept, the other faces +X into the
    main hall, so the entry vista frames its striped awnings, wreath clock
    and turret on the left. Nothing projects past x=+0.24 or z=+0.32.
    """
    reset()
    k = Kit()
    rng = random.Random(6604)
    stucco = k.mat(finish("CafeStucco", "f2dfc0", 0, 0.78))
    timber = k.mat(finish("CafeTimber", "6e3622", 0, 0.7))
    jade = k.mat(finish("CafeJade", "1e5b52", 0.15, 0.45))
    deep = k.mat(finish("CafeDeepJade", "0f3d3a", 0.15, 0.5))
    gold = k.mat(finish("CafeGilt", "e6b052", 0.88, 0.28))
    red = k.mat(finish("AwningRed", "d23848", 0, 0.62, 0.05, double=True))
    cream = k.mat(finish("AwningCream", "fff1df", 0, 0.6, 0.06, double=True))
    window = k.mat(finish("CafeWindowGlow", "ffc66e", 0, 0.3, 2.4))
    lamp = k.mat(finish("CafeLantern", "ffb85a", 0, 0.25, 4.5))
    roof = k.mat(finish("CafeRoofSlate", "2e5d63", 0.1, 0.55))
    snow = k.mat(finish("RoofSnow", "fff8fb", 0, 0.7, 0.05))
    face = k.mat(finish("CafeClockFace", "ffe2a1", 0, 0.3, 1.8))
    ink = k.mat(finish("CafeClockInk", "2a1a12", 0.3, 0.4))
    leaf = k.mat(finish("CafeLeaf", "3f8a4a", 0, 0.6, double=True))
    blooms = [k.mat(finish("CafeRose", "d8344f", 0, 0.55, 0.08, double=True)),
              k.mat(finish("CafePink", "f690b2", 0, 0.55, 0.1, double=True)),
              k.mat(finish("CafeCream", "fff1df", 0, 0.5, 0.1, double=True)),
              k.mat(finish("CafeTulip", "ff9a3c", 0, 0.55, 0.08, double=True))]
    pastry = [k.mat(finish("Pastry", "dd8c3a", 0, 0.6, 0.2)), k.mat(finish("Glace", "f58691", 0, 0.5, 0.25)),
              k.mat(finish("Porcelain", "fff6e6", 0.05, 0.35, 0.3))]
    zinc = k.mat(finish("BucketZinc", "9fb0b5", 0.7, 0.35))
    F = -0.12        # both façade planes
    W0, W1 = -2.66, -3.38
    EAVE, RIDGE = 4.50, 5.75
    # The building block sits behind both façades.
    k.box(V(((W0 + F) / 2, EAVE / 2, (W1 + F) / 2)), (F - W0, EAVE, F - W1), stucco)
    # A travertine stoop closes the gap between the floor edge and both
    # façades, so no void shows beneath the awnings.
    stoop = k.mat(finish("CafeStoop", "b39d82", 0.05, 0.4))
    k.box(V(((W0 + F) / 2, -0.155, 0.09)), (F - W0 + 0.02, 0.30, 0.44), stoop)
    k.box(V((0.06, -0.155, (W1 + F) / 2)), (0.38, 0.30, F - W1 + 0.02), stoop)
    k.box(V(((W0 + F) / 2, -0.004, 0.305)), (F - W0, 0.008, 0.03), gold)
    k.box(V((0.235, -0.004, (W1 + F) / 2)), (0.03, 0.008, F - W1), gold)

    def facade(origin, right, out, width, bays, door_bay):
        def P(s, y, d=0.0):
            return origin + right * s + UP * y + out * d
        ax = (right, UP, out)
        # Plinth and gilt string course.
        k.box(P(width / 2, 0.21, 0.03), (width, 0.42, 0.06), deep, ax)
        k.box(P(width / 2, 0.44, 0.05), (width + 0.02, 0.04, 0.10), gold, ax)
        bw = width / bays
        for b in range(bays + 1):
            s = b * bw
            k.box(P(s, 1.36, 0.045), (0.12, 1.88, 0.09), jade, ax)
            k.box(P(s, 2.24, 0.06), (0.16, 0.06, 0.12), gold, ax)
            k.box(P(s, 0.50, 0.06), (0.16, 0.06, 0.12), gold, ax)
        for b in range(bays):
            s0 = b * bw + 0.06
            s1 = (b + 1) * bw - 0.06
            mid = (s0 + s1) / 2
            span = s1 - s0
            if b == door_bay:
                k.box(P(mid, 1.06, 0.015), (span - 0.10, 1.96, 0.03), deep, ax)
                k.box(P(mid, 1.30, 0.035), (span - 0.30, 0.95, 0.02), window, ax)
                arc = [P(mid + (span / 2 - 0.15) * cos(pi * q / 12), 1.78 + 0.22 * sin(pi * q / 12), 0.04)
                       for q in range(13)]
                k.tube(arc, 0.018, gold, 5)
                k.cyl(P(mid + span * 0.30, 1.05, 0.06), 0.025, 0.05, gold, out, 8)
                k.box(P(mid, 0.06, 0.10), (span, 0.12, 0.20), deep, ax)
                continue
            # Glowing display window with a gilt arched transom.
            k.box(P(mid, 1.40, 0.005), (span, 1.62, 0.02), window, ax)
            k.box(P(mid, 0.58, 0.07), (span + 0.02, 0.05, 0.14), gold, ax)
            arc = [P(mid + span / 2 * cos(pi * q / 12), 1.86 + 0.30 * sin(pi * q / 12), 0.03) for q in range(13)]
            k.tube(arc, 0.02, gold, 5)
            k.bar(P(mid, 0.62, 0.03), P(mid, 2.12, 0.03), 0.025, 0.03, gold, out)
            k.bar(P(s0, 1.86, 0.03), P(s1, 1.86, 0.03), 0.025, 0.03, gold, out)
            # Two gilt shelves of pastries and posies.
            for row, y in enumerate((0.92, 1.42)):
                k.box(P(mid, y, 0.05), (span - 0.04, 0.025, 0.09), gold, ax)
                for q in range(3):
                    s = s0 + span * (q + 0.5) / 3
                    c = P(s, y + 0.02, 0.055)
                    kind = (b + row + q) % 4
                    if kind == 0:
                        k.cyl(c + UP * 0.06, 0.07, 0.10, pastry[0], UP, 10)
                        k.cyl(c + UP * 0.12, 0.072, 0.025, pastry[1], UP, 10)
                    elif kind == 1:
                        k.cyl(c + UP * 0.01, 0.075, 0.015, pastry[2], UP, 12)
                        for m in range(3):
                            k.ellipsoid(c + UP * 0.05 + right * (m - 1) * 0.045, (0.035, 0.03, 0.035), pastry[0], 6, 4)
                    elif kind == 2:
                        k.lathe(c, [(0.0, 0.0), (0.035, 0.0), (0.045, 0.10), (0.0, 0.10)], zinc, 8)
                        for m in range(3):
                            k.flower(c + UP * (0.15 + 0.02 * m) + right * (m - 1) * 0.03, (out + UP).normalized(),
                                     0.04, blooms[(b + m) % 4], gold, 5, m, 0.4, False)
                    else:
                        k.lathe(c, [(0.0, 0.0), (0.06, 0.0), (0.05, 0.03), (0.0, 0.16)], pastry[1], 10)
        # Fascia board for the painted name (a Label3D sits on it).
        k.box(P(width / 2, 2.48, 0.05), (width, 0.36, 0.10), deep, ax)
        for y in (2.30, 2.66):
            k.box(P(width / 2, y, 0.08), (width + 0.03, 0.03, 0.06), gold, ax)
        # Striped scalloped awning.
        stripes = max(6, int(round(width / 0.21)))
        step = width / stripes
        for j in range(stripes):
            s0, s1 = j * step, (j + 1) * step
            m = red if j % 2 == 0 else cream
            rows = []
            for q in range(4):
                t = q / 3
                y = 2.76 - 0.36 * t - 0.05 * sin(pi * t)
                d = 0.03 + 0.31 * t
                rows.append([P(s0, y, d), P(s1, y, d)])
            k.sheet(rows, m)
            lip_y = 2.40
            pts = [P((s0 + s1) / 2, lip_y, 0.34)] + [P((s0 + s1) / 2 - step / 2 * cos(pi * q / 6),
                                                       lip_y - 0.13 * sin(pi * q / 6), 0.345) for q in range(7)]
            k.poly(pts, [(0, q, q + 1) for q in range(1, 7)], m, False)
        k.tube([P(0, 2.40, 0.34), P(width, 2.40, 0.34)], 0.016, gold, 6)
        for s in (0.0, width):
            k.tube([P(s, 2.82, 0.02), P(s, 2.40, 0.34)], 0.014, gold, 5)
        # Half-timbered upper storey and two arched shuttered windows.
        for y in (2.86, 4.42):
            k.box(P(width / 2, y, 0.03), (width, 0.10, 0.06), timber, ax)
        # Nameboard above the awning, clear of it from eye height; the
        # painted name is a Label3D at P(width / 2, 2.99, 0.075).
        k.box(P(width / 2, 2.99, 0.05), (width - 0.12, 0.21, 0.04), deep, ax)
        for y in (2.885, 3.095):
            k.box(P(width / 2, y, 0.06), (width - 0.10, 0.022, 0.03), gold, ax)
        for b in range(3):
            s = b * width / 2
            k.box(P(min(max(s, 0.05), width - 0.05), 3.64, 0.03), (0.10, 1.56, 0.06), timber, ax)
        for half in range(2):
            s0 = half * width / 2
            mid = s0 + width / 4
            for q in (-1, 1):
                k.bar(P(mid + q * width * 0.20, 2.92, 0.025), P(mid + q * width * 0.08, 3.30, 0.025),
                      0.07, 0.05, timber, out)
            k.box(P(mid, 3.62, 0.02), (0.46, 0.64, 0.02), window, ax)
            arc = [P(mid + 0.24 * cos(pi * q / 10), 3.94 + 0.18 * sin(pi * q / 10), 0.04) for q in range(11)]
            k.tube(arc, 0.025, jade, 5)
            k.tube([P(mid - 0.24, 3.28, 0.04), P(mid - 0.24, 3.94, 0.04)], 0.025, jade, 5)
            k.tube([P(mid + 0.24, 3.28, 0.04), P(mid + 0.24, 3.94, 0.04)], 0.025, jade, 5)
            k.bar(P(mid, 3.30, 0.04), P(mid, 4.10, 0.04), 0.02, 0.02, gold, out)
            for q in (-1, 1):
                k.box(P(mid + q * 0.36, 3.64, 0.04), (0.20, 0.72, 0.03), red if half else jade, ax)
                for r in range(4):
                    k.box(P(mid + q * 0.36, 3.38 + r * 0.17, 0.06), (0.16, 0.02, 0.012), gold, ax)
            # Window box of blooms.
            k.box(P(mid, 3.20, 0.09), (0.62, 0.14, 0.16), timber, ax)
            k.box(P(mid, 3.275, 0.09), (0.66, 0.02, 0.18), gold, ax)
            for q in range(6):
                s = mid - 0.26 + 0.52 * q / 5
                k.leaf(P(s, 3.28, 0.12), (UP + out * 0.6 + right * 0.3 * sin(q * 2)).normalized(), out, 0.15, 0.04, leaf)
                k.flower(P(s + 0.02, 3.36 + 0.03 * sin(q * 1.7), 0.15), (out + UP * 0.6).normalized(), 0.055,
                         blooms[(q + half) % 4], gold, 5, q * 2.1, 0.5, False)
        # Bracket lanterns at both ends of the shopfront.
        for s in (0.30, width - 0.30):
            arm = P(s, 2.10, 0.18)
            k.tube([P(s, 2.10, 0.0), arm, arm - UP * 0.06], 0.012, gold, 5)
            k.lathe(arm - UP * 0.06, [(0.0, 0.0), (0.06, -0.03), (0.05, -0.05), (0.0, -0.05)], gold, 10)
            k.ellipsoid(arm - UP * 0.17, (0.05, 0.08, 0.05), lamp, 10, 6)
            k.lathe(arm - UP * 0.26, [(0.0, 0.0), (0.04, 0.0), (0.0, -0.06)], gold, 8)
        return P

    # Front facing the transept (+Z) with the door in the middle bay.
    pz = facade(V((W0, 0, F)), X, Z, F - W0, 3, 1)
    # Front facing the main hall (+X): four display bays.
    px = facade(V((F, 0, F)), -Z, X, F - W1, 4, -1)

    # A tiered flower stall at the transept front, inside the pier rail.
    for tier in range(3):
        y = 0.18 + tier * 0.24
        d = 0.26 - tier * 0.09
        k.box(pz(0.42, y, d), (0.70, 0.05, 0.11), timber, (X, UP, Z))
        for q in range(4):
            c = pz(0.14 + q * 0.18, y + 0.025, d)
            k.lathe(c, [(0.0, 0.0), (0.05, 0.0), (0.065, 0.14), (0.0, 0.14)], zinc, 8)
            for m in range(4):
                stem_top = c + UP * (0.26 + 0.05 * m) + V((0.03 * cos(m * 1.6), 0, 0.03 * sin(m * 1.6)))
                k.tube([c + UP * 0.12, stem_top], 0.005, leaf, 3, caps=False)
                k.flower(stem_top, (Z + UP).normalized(), 0.05, blooms[(q + m + tier) % 4], gold, 5, m, 0.55, False)
            k.leaf(c + UP * 0.13, (UP + Z * 0.5 + X * 0.3).normalized(), Z, 0.14, 0.035, leaf)
    for tier in range(3):
        k.box(pz(0.07, 0.30 + tier * 0.24, 0.20 - tier * 0.09), (0.03, 0.66, 0.03), timber, (X, UP, Z))
        k.box(pz(0.77, 0.30 + tier * 0.24, 0.20 - tier * 0.09), (0.03, 0.66, 0.03), timber, (X, UP, Z))
    # Window boxes under the hall-side displays.
    for b in range(4):
        s = (F - W1) * (b + 0.5) / 4
        k.box(px(s, 0.62, 0.12), (0.62, 0.16, 0.12), timber, (-Z, UP, X))
        for q in range(5):
            c = px(s - 0.24 + 0.12 * q, 0.74, 0.13)
            k.leaf(c, (UP + X * 0.4).normalized(), X, 0.12, 0.03, leaf)
            k.flower(c + UP * 0.08, (X + UP).normalized(), 0.045, blooms[(q + b) % 4], gold, 5, q, 0.5, False)

    # Steep slate gable roof, ridge running back from the transept front.
    mid_x = (W0 + F) / 2
    half = (F - W0) / 2 + 0.06
    for s in (-1, 1):
        eave = V((mid_x + s * half, EAVE - 0.04, 0))
        ridge = V((mid_x, RIDGE, 0))
        slope = (ridge - eave)
        u = slope.normalized()
        nrm = Z.cross(u) if s < 0 else u.cross(Z)
        if nrm.y < 0:
            nrm = -nrm
        L = slope.length
        depth = F - W1 + 0.04
        c = (eave + ridge) / 2 + V((0, 0, (W1 + F) / 2 - 0.0))
        c.z = (W1 + F - 0.04) / 2 + 0.02
        k.box(c, (0.06, L, depth), roof, (nrm, u, Z))
        for r in range(6):
            t = (r + 0.5) / 6
            p = eave.lerp(ridge, t) + nrm * 0.04
            k.bar(V((p.x, p.y, W1 - 0.02)), V((p.x, p.y, F - 0.02)), 0.05, 0.03, deep, nrm)
        sn = eave + nrm * 0.05 + u * 0.06
        k.tube([V((sn.x, sn.y, W1)), V((sn.x, sn.y, F - 0.03))], 0.05, snow, 6)
        k.tube([V((eave.x, eave.y - 0.02, F - 0.03)), V((ridge.x, ridge.y + 0.02, F - 0.03))], 0.03, gold, 5)
    k.tube([V((mid_x, RIDGE + 0.04, W1)), V((mid_x, RIDGE + 0.04, F - 0.02))], 0.06, snow, 8)
    # Gable end with the floral wreath clock.
    k.slab([(W0 - 0.02, EAVE - 0.02), (F + 0.02, EAVE - 0.02), (mid_x, RIDGE - 0.02)], V((0, 0, F - 0.02)), X, UP, 0.04,
           stucco)
    k.slab([(W0 - 0.02, EAVE - 0.02), (F + 0.02, EAVE - 0.02), (mid_x, RIDGE - 0.02)], V((0, 0, W1 + 0.02)), X, UP,
           0.04, stucco)
    for s in (-1, 1):
        k.bar(V((mid_x + s * half * 0.98, EAVE, F - 0.01)), V((mid_x, RIDGE, F - 0.01)), 0.09, 0.04, timber, Z)
    clock = V((mid_x, 5.02, F + 0.03))
    k.cyl(clock, 0.34, 0.04, gold, Z, 32)
    k.cyl(clock + Z * 0.02, 0.29, 0.02, face, Z, 32)
    for i in range(12):
        a = tau * i / 12
        d = V((sin(a), cos(a), 0))
        k.bar(clock + d * (0.21 if i % 3 == 0 else 0.24) + Z * 0.035, clock + d * 0.27 + Z * 0.035,
              0.03 if i % 3 == 0 else 0.015, 0.008, ink, Z)
    for ang, length in ((radians(-60), 0.15), (radians(60), 0.22)):
        d = V((sin(ang), cos(ang), 0))
        k.bar(clock + Z * 0.04, clock + d * length + Z * 0.04, 0.025, 0.008, ink, Z)
    k.torus(clock + Z * 0.01, 0.36, 0.03, gold, Z, 32, 6)
    for i in range(32):
        a = tau * i / 32
        d = V((cos(a), sin(a), 0))
        root = clock + d * 0.40 - Z * 0.01
        k.leaf(root, (d + V((-d.y, d.x, 0)) * 0.7).normalized(), Z, 0.17, 0.055, leaf)
        k.leaf(root, (d - V((-d.y, d.x, 0)) * 0.5).normalized(), Z + d * 0.3, 0.13, 0.045, leaf)
    for i in range(18):
        a = tau * (i + 0.5) / 18
        d = V((cos(a), sin(a), 0))
        c = clock + d * (0.45 + 0.03 * sin(i * 2.7)) + Z * 0.01
        k.blob(c, 0.04, blooms[i % 4], 1, 0.12, 3.0, i, (1, 1, 0.7))
        k.flower(c + Z * 0.01, (Z + d * 0.3).normalized(), 0.075, blooms[i % 4], gold, 5, i * 1.3, 0.55, False)
    # Dormer with a round glowing window on the hall-side slope.
    dz = (W1 + F) / 2
    dorm = V((F - 0.55, EAVE + 0.35, dz))
    k.box(dorm, (0.55, 0.62, 0.72), stucco)
    k.cyl(dorm + X * 0.28, 0.17, 0.02, window, X, 16)
    k.torus(dorm + X * 0.29, 0.18, 0.025, gold, X, 16, 5)
    for s in (-1, 1):
        k.box(dorm + V((0.0, 0.47, s * 0.20)), (0.66, 0.04, 0.44), roof, (X, (UP * 0.8 - Z * s * 0.6).normalized(),
                                                                          (Z * 0.8 + UP * s * 0.6).normalized()))
    k.tube([dorm + V((-0.3, 0.64, 0)), dorm + V((0.34, 0.64, 0))], 0.035, snow, 6)
    # Corner turret corbelled out above the awnings, with a conical roof.
    tc = V((F - 0.24, 0, F - 0.24))
    k.lathe(tc, [(0.0, 2.36), (0.10, 2.40), (0.24, 2.62), (0.24, 2.80)], timber, 16)
    k.lathe(tc, [(0.235, 2.80), (0.235, 4.90)], stucco, 16)
    for y in (2.82, 3.95, 4.88):
        k.torus(tc + UP * y, 0.245, 0.02, gold, UP, 20, 5)
    for i in range(3):
        a = -pi / 4 + (i - 1) * 0.85
        d = V((cos(a), 0, sin(a)))
        k.box(tc + UP * 3.45 + d * 0.23, (0.12, 0.42, 0.03), window, (d.cross(UP), UP, d))
        k.box(tc + UP * 3.45 + d * 0.245, (0.02, 0.42, 0.01), gold, (d.cross(UP), UP, d))
    k.lathe(tc, [(0.0, 4.88), (0.30, 4.90), (0.28, 4.98), (0.13, 5.65), (0.03, 6.05), (0.0, 6.10)], roof, 16)
    k.lathe(tc, [(0.31, 4.92), (0.31, 4.97), (0.0, 4.97)], snow, 16)
    k.lathe(tc + UP * 6.05, [(0.0, 0.0), (0.04, 0.03), (0.02, 0.12), (0.05, 0.20), (0.0, 0.36)], gold, 10)
    k.tube([tc + UP * 6.32, tc + UP * 6.32 + Z * 0.16], 0.01, gold, 4)
    k.slab([(0, 0), (0.16, 0.04), (0.16, 0.10), (0, 0.06)], tc + UP * 6.30, Z, UP, 0.01, gold)
    # Hanging flower baskets under both outer awning ends.
    for hook in (pz(0.06, 2.36, 0.26), px(F - W1 - 0.06, 2.36, 0.15)):
        basket = hook - UP * 0.36
        k.tube([hook, basket + UP * 0.06], 0.006, gold, 4, caps=False)
        k.lathe(basket, [(0.0, -0.07), (0.09, -0.05), (0.12, 0.02), (0.0, 0.03)], gold, 10)
        for j in range(6):
            ang = tau * j / 6
            d = V((cos(ang), 0, sin(ang)))
            k.leaf(basket + UP * 0.03 + d * 0.05, (d - UP * 0.6).normalized(), UP, 0.16, 0.04, leaf)
            k.flower(basket + UP * 0.07 + d * 0.07, (UP + d * 0.8).normalized(), 0.05, blooms[j % 4], gold,
                     5, j, 0.5, False)
    obj = k.build("WinterCafeArcade")
    export(obj, "winter_cafe_arcade.glb", (-2.85, -0.32, -3.55), (0.27, 6.5, 0.345), 32000)


def ocean_clock_crest():
    """Origin: centre of the departure desk floor. The dials (radius 1.25)
    face +Z and -Z around (0, 5.26, 0); everything stays behind |z|=0.31
    inside the dial ring so the animated sweep hand at z=+0.362 is clear."""
    reset()
    k = Kit()
    brass = k.mat(finish("DecoBrass", "b9732f", 0.9, 0.3))
    gold = k.mat(finish("DecoGold", "f0b04a", 0.95, 0.22))
    navy = k.mat(finish("LinerNavy", "153d61", 0.25, 0.35))
    dial = k.mat(finish("IvoryDial", "fff2d8", 0, 0.3, 1.3))
    ink = k.mat(finish("DialInk", "10263d", 0.3, 0.35))
    edge = k.mat(finish("GiltEdge", "ffd98a", 0.8, 0.25, 0.35))
    teal = k.mat(finish("DecoTeal", "118784", 0.2, 0.35))
    C = V((0, 5.26, 0))

    # Stepped octagonal plinth, fluted shaft and a set-back capital.
    k.lathe(V((0, 0, 0)), [(1.02, 2.22), (1.02, 2.33), (0.88, 2.33), (0.88, 2.45), (0.74, 2.45), (0.74, 2.58),
                           (0.0, 2.58)], brass, 8, smooth=False, cap0=True, phase=pi / 8)
    k.lathe(V((0, 0, 0)), [(1.05, 2.30), (1.05, 2.335), (0.0, 2.335)], gold, 8, smooth=False, cap0=True,
            phase=pi / 8)
    k.lathe(V((0, 0, 0)), [(0.58, 2.55), (0.58, 4.05), (0.0, 4.05)], navy, 16, cap0=True)
    for i in range(16):
        a = tau * i / 16
        d = V((cos(a), 0, sin(a)))
        k.tube([d * 0.585 + UP * 2.62, d * 0.585 + UP * 3.98], 0.024, gold, 5)
    for y, r in ((2.66, 0.64), (3.35, 0.62), (3.95, 0.66)):
        k.torus(V((0, y, 0)), r, 0.03, gold, UP, 24, 6)
    k.lathe(V((0, 0, 0)), [(0.66, 3.98), (0.80, 4.04), (0.80, 4.12), (0.96, 4.18), (0.96, 4.26), (0.0, 4.26)],
            brass, 8, smooth=False, phase=pi / 8, cap0=True)
    # Two-faced case.
    k.cyl(C, 1.40, 0.40, brass, Z, 56)
    for f in (-1, 1):
        k.torus(C + Z * f * 0.215, 1.335, 0.085, gold, Z, 56, 10)
        k.torus(C + Z * f * 0.24, 1.23, 0.022, ink, Z, 56, 6)
    k.cyl(C, 1.21, 0.48, dial, Z, 56)
    for f in (-1, 1):
        fz = Z * f * 0.245
        for i in range(60):
            a = tau * i / 60
            d = V((sin(a), cos(a), 0))
            if i % 5 == 0:
                k.bar(C + d * 0.90 + fz, C + d * 1.12 + fz, 0.075 if i % 15 == 0 else 0.05, 0.014, ink, Z)
            else:
                k.bar(C + d * 1.07 + fz, C + d * 1.13 + fz, 0.016, 0.01, ink, Z)
        k.torus(C + fz, 0.82, 0.008, ink, Z, 48, 4)
        # 10:09, hour then minute. Spade hands in navy with gilt bosses.
        for ang, length, width, lift in ((-0.969, 0.72, 0.10, 0.258), (0.942, 1.00, 0.065, 0.272)):
            a = ang if f > 0 else -ang
            d = V((sin(a), cos(a), 0))
            s = d.cross(Z)
            k.slab([(-width / 2, -0.16), (width / 2, -0.16), (width / 2, length * 0.55), (width * 1.1, length * 0.72),
                    (0, length), (-width * 1.1, length * 0.72), (-width / 2, length * 0.55)],
                   C + Z * f * lift, s, d, 0.012, ink)
        k.cyl(C + Z * f * 0.27, 0.075, 0.05, gold, Z, 16)
    # Tiered feathered wings: four sweeping tiers of individual bevelled
    # feathers with rounded tips and a raised vane, overlapping like real
    # plumage. Smooth-shaded blades replace the old notched slabs.
    for side in (-1, 1):
        for tier, (L, rise, deg, thick, count) in enumerate(((3.00, 0.64, 17, 0.075, 10), (2.62, 0.35, 10, 0.085, 9),
                                                              (2.15, 0.06, 3, 0.095, 8), (1.55, -0.23, -5, 0.11, 6))):
            a = radians(deg)
            d = V((side * cos(a), sin(a), 0))
            n = V((-d.y * side, d.x * side, 0))
            if n.y < 0:
                n = -n
            root = C + V((side * 1.05, rise, 0))
            mat = gold if tier % 2 == 0 else brass
            k.tube([root - d * 0.05, root + d * L * 0.42], [thick * 1.5, thick * 0.9], mat, 10)
            for j in range(count):
                t = j / (count - 1)
                beta = 0.30 * (1 - t) + 0.02
                way = (d * cos(beta) - n * sin(beta)).normalized()
                base = root + d * (L * (0.05 + 0.34 * t)) + n * 0.03 * (1 - t)
                length = L * (0.40 + 0.36 * t)
                width = 0.15 - 0.03 * t
                z = Z * (0.012 if j % 2 else -0.012)
                blade(k, base + z, way, n, length, width, thick, gold if (j + tier) % 2 else brass,
                      tip_lift=0.10 + 0.06 * tier * t, steps=8, sides=8)
            top_edge = [root + n * 0.13 + d * L * 0.06]
            for q in range(1, 9):
                t = q / 8
                top_edge.append(root + d * L * (0.06 + 0.70 * t) + n * (0.13 + 0.07 * t * t))
            k.tube(top_edge, 0.02, edge, 6)
        k.ellipsoid(C + V((side * 1.18, 0.20, 0)), (0.20, 0.52, 0.24), gold, 14, 10)
    # Nautical crest: sunburst fan, shield medallion and anchor relief.
    top = C + UP * 1.85
    for i in range(13):
        a = pi * i / 12
        d = V((cos(a), sin(a), 0))
        k.bar(top + d * 0.50, top + d * (1.02 if i % 2 else 0.84), 0.07, 0.05, gold if i % 2 else brass, Z)
    k.lathe(C + UP * 1.36, [(0.0, 0.0), (0.30, 0.0), (0.22, 0.10), (0.16, 0.10), (0.16, 0.20), (0.0, 0.20)],
            gold, 8, smooth=False, phase=pi / 8)
    k.lathe(top + UP * 0.05, [(0.0, -0.06), (0.46, -0.06), (0.46, 0.06), (0.0, 0.06)], navy, 32, Z)
    k.torus(top + UP * 0.05, 0.46, 0.04, gold, Z, 32, 6)
    for f in (-1, 1):
        o = top + UP * 0.05 + Z * f * 0.065
        k.tube([o + UP * 0.28, o - UP * 0.22], 0.03, edge, 6)
        k.tube([o + UP * 0.15 + X * -0.12, o + UP * 0.15 + X * 0.12], 0.022, edge, 6)
        k.torus(o + UP * 0.32, 0.055, 0.016, edge, Z, 12, 5)
        k.tube([o + V((-0.22, -0.05, 0)), o + V((-0.14, -0.20, 0)), o + V((0, -0.25, 0)), o + V((0.14, -0.20, 0)),
                o + V((0.22, -0.05, 0))], 0.022, edge, 6)
    k.lathe(top + UP * 0.53, [(0.0, 0.0), (0.09, 0.03), (0.06, 0.14), (0.0, 0.38)], gold, 10)
    for i in range(8):
        a = tau * i / 8
        d = V((cos(a), sin(a), 0))
        k.bar(top + UP * 0.80, top + UP * 0.80 + d * (0.16 if i % 2 else 0.24), 0.04, 0.03, edge, Z)
    # Teal enamel porthole lamps along the shaft.
    for i in range(4):
        a = tau * i / 4 + tau / 8
        d = V((cos(a), 0, sin(a)))
        k.torus(UP * 3.25 + d * 0.60, 0.12, 0.022, gold, d, 16, 6)
        k.cyl(UP * 3.25 + d * 0.59, 0.11, 0.04, teal, d, 16)
    obj = k.build("OceanClockCrest")
    export(obj, "ocean_clock_crest.glb", (-5.0, 2.2, -1.1), (5.0, 8.4, 1.1), 40000)


# --------------------------------------------------- ocean: bell counter

def ocean_luggage_counter():
    """Bellhop desk and brass luggage cart inside a 2.44 x 0.92 m footprint.
    Origin: footprint centre on the floor. Front (+Z) faces the hall."""
    reset()
    k = Kit()
    rng = random.Random(9021)
    oak = k.mat(finish("Mahogany", "6b2a1c", 0.05, 0.42))
    brass = k.mat(finish("CounterBrass", "c58237", 0.9, 0.28))
    gold = k.mat(finish("CounterGilt", "f2bb5a", 0.95, 0.22))
    navy = k.mat(finish("CounterNavy", "153d61", 0.2, 0.4))
    carpet = k.mat(finish("CartCarpet", "a3242c", 0, 0.8))
    trunks = [k.mat(finish("TrunkRed", "b23a30", 0.05, 0.55)),
              k.mat(finish("TrunkTeal", "1d8a84", 0.05, 0.5)),
              k.mat(finish("TrunkCream", "f2dfb8", 0.05, 0.55))]
    leather = k.mat(finish("StrapLeather", "4a2a1a", 0, 0.6))
    lamp = k.mat(finish("DeskLamp", "ffd27a", 0, 0.25, 3.5))
    # Desk spans x in [-1.20, 0.40].
    cx, L, D = -0.385, 1.56, 0.80
    k.box((cx, 0.05, 0), (L + 0.04, 0.10, D + 0.08), navy)
    k.box((cx, 0.11, 0), (L + 0.02, 0.025, D + 0.04), gold)
    k.box((cx, 0.58, -0.01), (L, 0.92, D - 0.02), oak)
    k.box((cx, 1.08, 0.0), (L + 0.08, 0.08, D + 0.06), oak)
    k.tube([V((cx - L / 2 - 0.04, 1.08, D / 2 + 0.035)), V((cx + L / 2 + 0.04, 1.08, D / 2 + 0.035))], 0.022, brass, 8)
    k.box((cx, 1.035, 0), (L + 0.06, 0.02, D + 0.05), gold)
    for p in range(3):
        px = cx - L / 2 + L * (p + 0.5) / 3
        front = D / 2 - 0.01
        k.box((px, 0.58, front), (L / 3 - 0.10, 0.74, 0.02), navy)
        for s in (-1, 1):
            k.box((px + s * (L / 6 - 0.05), 0.58, front + 0.012), (0.025, 0.76, 0.025), gold)
        k.box((px, 0.97, front + 0.012), (L / 3 - 0.08, 0.025, 0.025), gold)
        k.box((px, 0.19, front + 0.012), (L / 3 - 0.08, 0.025, 0.025), gold)
        for r in (0.12, 0.20, 0.28):
            arc = [V((px + r * cos(pi * q / 14), 0.30 + r * sin(pi * q / 14), front + 0.018)) for q in range(15)]
            k.tube(arc, 0.008, brass, 4)
        for q in range(7):
            a = pi * (q + 0.5) / 7
            k.bar(V((px, 0.30, front + 0.02)), V((px + 0.32 * cos(a), 0.30 + 0.32 * sin(a), front + 0.02)),
                  0.008, 0.008, brass if q % 2 else gold, Z)
    # Fluted brass pilaster at each end of the desk.
    for s in (-1, 1):
        x = cx + s * (L / 2 - 0.02)
        k.box((x, 0.58, D / 2 - 0.02), (0.08, 0.94, 0.06), brass)
        for f in (-0.022, 0, 0.022):
            k.box((x + f, 0.58, D / 2 + 0.012), (0.01, 0.84, 0.012), gold)
    # Desk bell, register book and twin amber lamps.
    bell = V((cx + 0.15, 1.12, 0.22))
    k.cyl(bell + UP * 0.006, 0.07, 0.012, brass, UP, 16)
    k.lathe(bell + UP * 0.012, [(0.06, 0.0), (0.058, 0.02), (0.045, 0.05), (0.02, 0.07), (0.0, 0.072)], gold, 16)
    k.ellipsoid(bell + UP * 0.088, (0.012, 0.012, 0.012), gold, 8, 4)
    k.box((cx - 0.15, 1.135, 0.16), (0.30, 0.03, 0.22), leather)
    k.box((cx - 0.15, 1.153, 0.16), (0.28, 0.008, 0.20), trunks[2])
    for s in (-1, 1):
        base = V((cx + s * 0.58, 1.12, -0.12))
        k.cyl(base + UP * 0.012, 0.07, 0.024, brass, UP, 14)
        k.tube([base + UP * 0.02, base + UP * 0.30], 0.012, brass, 6)
        k.lathe(base + UP * 0.30, [(0.0, 0.11), (0.05, 0.10), (0.13, 0.03), (0.135, 0.0), (0.0, 0.0)], lamp, 18)
        k.torus(base + UP * 0.30, 0.135, 0.008, gold, UP, 18, 4)
    # Two valises on the back of the desk.
    for j, (w, h, d, y, rot) in enumerate(((0.46, 0.15, 0.30, 1.12, 0.05), (0.38, 0.12, 0.26, 1.27, -0.12))):
        c = V((cx - 0.45, y + h / 2, -0.14))
        ax = (V((cos(rot), 0, -sin(rot))), UP, V((sin(rot), 0, cos(rot))))
        k.box(c, (w, h, d), trunks[j], ax)
        for s in (-1, 1):
            k.box(c + ax[0] * s * w * 0.32, (0.03, h + 0.01, d + 0.01), leather, ax)
        k.tube([c + UP * h / 2 + ax[0] * -0.06, c + UP * (h / 2 + 0.05), c + UP * h / 2 + ax[0] * 0.06], 0.008, brass, 4)
    # Luggage cart on x in [0.50, 1.20].
    k0, k1, hz = 0.50, 1.20, 0.36
    kc = (k0 + k1) / 2
    k.box((kc, 0.21, 0), (k1 - k0, 0.05, 2 * hz + 0.04), carpet)
    k.loop([V((k0, 0.235, -hz)), V((k1, 0.235, -hz)), V((k1, 0.235, hz)), V((k0, 0.235, hz))], 0.02, brass, 6)
    for x in (k0 + 0.07, k1 - 0.07):
        for z in (-hz + 0.04, hz - 0.04):
            k.cyl(V((x, 0.08, z)), 0.075, 0.04, navy, Z, 14)
            k.cyl(V((x, 0.08, z)), 0.03, 0.05, brass, Z, 10)
    for x in (k0 + 0.02, k1 - 0.02):
        for z in (-hz, hz):
            k.tube([V((x, 0.22, z)), V((x, 1.62, z))], 0.018, brass, 8)
        arc = [V((x, 1.62 + hz * sin(pi * q / 12), -hz * cos(pi * q / 12))) for q in range(13)]
        k.tube(arc, 0.018, brass, 8)
        k.ellipsoid(V((x, 1.62 + hz + 0.03, 0)), (0.035, 0.035, 0.035), gold, 10, 6)
    k.tube([V((k0 + 0.02, 1.62 + hz, 0)), V((k1 - 0.02, 1.62 + hz, 0))], 0.016, brass, 6)
    k.tube([V((k0 + 0.02, 1.25, -hz)), V((k1 - 0.02, 1.25, -hz))], 0.012, gold, 6)
    k.tube([V((k0 + 0.02, 1.25, hz)), V((k1 - 0.02, 1.25, hz))], 0.012, gold, 6)
    y = 0.235
    for j, (w, h, d, rot) in enumerate(((0.62, 0.34, 0.66, 0.0), (0.56, 0.30, 0.58, 0.07), (0.46, 0.24, 0.48, -0.10))):
        c = V((kc, y + h / 2, 0))
        ax = (V((cos(rot), 0, -sin(rot))), UP, V((sin(rot), 0, cos(rot))))
        k.box(c, (w, h, d), trunks[j], ax)
        for s in (-1, 1):
            for t in (-1, 1):
                k.box(c + ax[0] * s * (w / 2 - 0.02) + ax[2] * t * (d / 2 - 0.02), (0.05, h + 0.012, 0.05), brass, ax)
            k.box(c + ax[2] * s * d * 0.22, (w + 0.012, h + 0.006, 0.035), leather, ax)
        k.box(c + UP * (h / 2) * 0.0 + ax[0] * 0, (w + 0.014, 0.02, d + 0.014), gold, ax)
        k.box(c + ax[2] * (d / 2 + 0.005) + UP * h * 0.2, (0.06, 0.05, 0.012), gold, ax)
        y += h
    k.cyl(V((kc + 0.02, y + 0.11, 0.02)), 0.17, 0.22, trunks[1], UP, 20)
    k.torus(V((kc + 0.02, y + 0.22, 0.02)), 0.17, 0.012, gold, UP, 20, 5)
    k.cyl(V((kc + 0.02, y + 0.225, 0.02)), 0.175, 0.02, trunks[2], UP, 20)
    obj = k.build("OceanLuggageCounter")
    export(obj, "ocean_luggage_counter.glb", (-1.22, -0.001, -0.46), (1.22, 2.05, 0.46), 20000)


# --------------------------------------------------- ocean: harbour gate

def blade(k, root, direction, side_n, length, width, thick, mat, tip_lift=0.0, steps=8, sides=8):
    """A sleek bevelled feather: elliptical section, rounded tip, raised
    central vane. direction runs root->tip, side_n is the feather's width axis."""
    d = V(direction).normalized()
    s = V(side_n)
    s = (s - d * s.dot(d)).normalized()
    z = d.cross(s)
    rings = [[V(root)]]
    for i in range(1, steps + 1):
        t = i / (steps + 1)
        w = width * (sin(pi * min(1.0, t * 1.15)) ** 0.55) * (1 - 0.25 * t)
        th = thick * (1 - 0.55 * t)
        c = V(root) + d * length * t + s * tip_lift * t * t
        ring = []
        for j in range(sides):
            a = tau * j / sides
            vane = 1.0 + 0.45 * max(0.0, sin(a)) ** 6
            ring.append(c + s * w * cos(a) + z * th * 0.5 * sin(a) * vane)
        rings.append(ring)
    rings.append([V(root) + d * length + s * tip_lift])
    k.rings(rings, mat, True)


def rivets(k, a, b, count, r, mat, normal):
    a, b = V(a), V(b)
    for i in range(count):
        p = a.lerp(b, (i + 0.5) / count)
        k.ellipsoid(p, (r, r, r), mat, 6, 3, axes=ortho(normal))


def ocean_harbour_gate():
    """Riveted brass-and-teal cladding for the free-standing gatehouse that
    holds the onward door. Origin: gatehouse centre at world (0, 0, -11.02);
    +Z faces the departure hall. The door opening |x|<1.62 below 3.30 m is
    left completely clear. Above the cornice an OPEN maritime arch with a
    porthole medallion frames the gantry crane and lighthouse beyond."""
    reset()
    k = Kit()
    brass = k.mat(finish("GateBrass", "b9732f", 0.9, 0.3, double=True))
    gold = k.mat(finish("GateGold", "f0b04a", 0.95, 0.22))
    teal = k.mat(finish("GateTeal", "118784", 0.25, 0.32, double=True))
    deep = k.mat(finish("GateDeepTeal", "0d5a60", 0.25, 0.35, double=True))
    navy = k.mat(finish("GateNavy", "153d61", 0.25, 0.35))
    glow = k.mat(finish("GateLampGlass", "ffcf7a", 0, 0.25, 4.0))
    amber = k.mat(finish("GateTransomGlass", "ffb050", 0, 0.3, 2.2, double=True))
    iron = k.mat(finish("BollardIron", "1f2d3b", 0.6, 0.45))
    rope = k.mat(finish("MooringRope", "e3b577", 0, 0.75))
    FRONT = 0.715
    # Pier claddings: teal enamel panels in riveted brass frames, front and outer side.
    for s in (-1, 1):
        x0, x1 = s * 1.655, s * 2.125
        xm = (x0 + x1) / 2
        k.box(V((xm, 2.05, FRONT)), (0.46, 3.80, 0.02), teal)
        for y in (0.22, 0.95, 3.55, 3.98):
            k.box(V((xm, y, FRONT + 0.015)), (0.48, 0.07, 0.03), brass)
            rivets(k, V((x0 + s * 0.03, y, FRONT + 0.035)), V((x1 - s * 0.03, y, FRONT + 0.035)), 5, 0.012, gold, Z)
        for x in (x0 + s * 0.02, x1 - s * 0.02):
            k.box(V((x, 2.05, FRONT + 0.015)), (0.04, 3.80, 0.03), brass)
            rivets(k, V((x, 0.30, FRONT + 0.035)), V((x, 3.90, FRONT + 0.035)), 18, 0.012, gold, Z)
        # Anchor relief low on the pier, porthole lamp high on the pier.
        a = V((xm, 1.42, FRONT + 0.03))
        k.tube([a + UP * 0.30, a - UP * 0.22], 0.022, gold, 6)
        k.tube([a + UP * 0.18 - X * 0.10, a + UP * 0.18 + X * 0.10], 0.018, gold, 6)
        k.torus(a + UP * 0.34, 0.045, 0.012, gold, Z, 12, 4)
        k.tube([a + V((-0.16, -0.05, 0)), a + V((-0.10, -0.20, 0)), a + V((0, -0.25, 0)), a + V((0.10, -0.20, 0)),
                a + V((0.16, -0.05, 0))], 0.018, gold, 6)
        port = V((xm, 3.12, FRONT + 0.02))
        k.cyl(port, 0.15, 0.03, glow, Z, 18)
        k.torus(port + Z * 0.02, 0.165, 0.028, brass, Z, 20, 6)
        for i in range(6):
            ang = tau * i / 6
            k.ellipsoid(port + V((0.165 * cos(ang), 0.165 * sin(ang), 0.045)), (0.014, 0.014, 0.014), gold, 6, 3)
        # Outer side (faces the open arches).
        xs = s * 2.145
        k.box(V((xs, 2.05, 0.19)), (0.02, 3.80, 0.98), deep)
        for y in (0.22, 0.95, 3.55, 3.98):
            k.box(V((xs + s * 0.015, y, 0.19)), (0.03, 0.07, 1.0), brass)
            rivets(k, V((xs + s * 0.035, y, -0.26)), V((xs + s * 0.035, y, 0.66)), 8, 0.012, gold, X * s)
        for i in range(3):
            z = -0.18 + i * 0.37
            k.box(V((xs + s * 0.012, 2.25, z)), (0.02, 2.30, 0.22), teal)
            arc = [V((xs + s * 0.025, 3.40 + 0.11 * sin(pi * q / 8), z + 0.11 * cos(pi * q / 8))) for q in range(9)]
            k.tube(arc, 0.012, gold, 4)
    # Transom above the door: a glowing sunrise fanlight in brass.
    tc = V((0, 3.32, 0.17))
    k.box(V((0, 3.72, 0.155)), (3.28, 0.84, 0.03), navy)
    k.box(V((0, 3.31, 0.18)), (3.28, 0.06, 0.05), brass)
    k.box(V((0, 4.12, 0.18)), (3.28, 0.06, 0.05), brass)
    prof = [(0.0, 0.0)] + [(0.0, 0.0)]
    pts = [tc + Z * 0.01] + [tc + Z * 0.01 + V((1.50 * cos(pi * q / 18), 0.74 * sin(pi * q / 18), 0)) for q in range(19)]
    k.poly(pts, [(0, q, q + 1) for q in range(1, 19)], amber, False)
    for q in range(10):
        ang = pi * (q + 0.5) / 10
        d = V((cos(ang), sin(ang) * 0.49, 0))
        k.bar(tc + Z * 0.03 + d * 0.18, tc + Z * 0.03 + d * 1.50, 0.03, 0.03, gold if q % 2 else brass, Z)
    k.tube([tc + Z * 0.035 + V((1.52 * cos(pi * q / 20), 0.76 * sin(pi * q / 20), 0)) for q in range(21)], 0.03, gold, 6)
    k.lathe(tc + Z * 0.02, [(0.0, 0.04), (0.20, 0.04), (0.20, 0.0), (0.0, 0.0)], brass, 16, Z)
    # OPEN attic arch above the cornice: riveted brass with a teal soffit.
    SPRING, RX, RY = 4.62, 1.80, 3.18
    outer = [V((RX * cos(pi * q / 32), SPRING + RY * sin(pi * q / 32), 0)) for q in range(33)]
    inner = [V(((RX - 0.16) * cos(pi * q / 32), SPRING + (RY - 0.16) * sin(pi * q / 32), 0)) for q in range(33)]
    for z in (-0.10, 0.10):
        k.tube([p + Z * z for p in outer], 0.045, brass, 8)
        k.tube([p + Z * z for p in inner], 0.035, gold, 8)
    for q in range(32):
        a0, a1, b0, b1 = outer[q], outer[q + 1], inner[q], inner[q + 1]
        k.poly([a0 - Z * 0.09, a1 - Z * 0.09, a1 + Z * 0.09, a0 + Z * 0.09], [(0, 1, 2, 3)], brass, False)
        k.poly([b0 - Z * 0.09, b0 + Z * 0.09, b1 + Z * 0.09, b1 - Z * 0.09], [(0, 1, 2, 3)], teal, False)
        for z in (-0.095, 0.095):
            k.poly([a0 + Z * z, b0 + Z * z, b1 + Z * z, a1 + Z * z], [(0, 1, 2, 3)], deep, False)
        if q % 2 == 0:
            m = (a0 + b0) / 2
            for z in (-0.12, 0.12):
                k.ellipsoid(m + Z * z, (0.018, 0.018, 0.018), gold, 6, 3)
    # Porthole medallion with an open anchor, carried on sunburst spokes.
    M = V((0, 6.02, 0))
    k.torus(M, 0.62, 0.075, brass, Z, 40, 10)
    k.torus(M, 0.52, 0.03, gold, Z, 40, 6)
    for i in range(16):
        a = tau * i / 16
        k.ellipsoid(M + V((0.62 * cos(a), 0.62 * sin(a), 0.07)), (0.02, 0.02, 0.02), gold, 6, 3)
        k.ellipsoid(M + V((0.62 * cos(a), 0.62 * sin(a), -0.07)), (0.02, 0.02, 0.02), gold, 6, 3)
    k.tube([M + UP * 0.34, M - UP * 0.30], 0.035, gold, 8)
    k.tube([M + UP * 0.18 - X * 0.17, M + UP * 0.18 + X * 0.17], 0.03, gold, 8)
    k.torus(M + UP * 0.40, 0.06, 0.018, gold, Z, 14, 5)
    k.tube([M + V((-0.28, -0.06, 0)), M + V((-0.20, -0.26, 0)), M + V((0, -0.33, 0)), M + V((0.20, -0.26, 0)),
            M + V((0.28, -0.06, 0))], 0.03, gold, 8)
    for s in (-1, 1):
        k.slab([(0, 0), (0.09, 0.05), (0.0, 0.11)], M + V((s * 0.28, -0.06, 0)), X * s, UP, 0.03, gold)
    for i in range(9):
        a = pi * (i + 0.5) / 9 - (0.0 if True else 0)
        a = -0.25 + (pi + 0.5) * i / 8
        d = V((cos(a), sin(a), 0))
        start = M + d * 0.70
        # Find where the ray meets the inner arch.
        end = None
        for q in range(1, 200):
            p = M + d * (0.70 + q * 0.02)
            if (p.x / (RX - 0.16)) ** 2 + ((p.y - SPRING) / (RY - 0.16)) ** 2 >= 1.0 or p.y < SPRING + 0.05:
                end = p
                break
        if end is None or (end - start).length < 0.1:
            continue
        k.tube([start, end], 0.026 if i % 2 else 0.018, gold if i % 2 else brass, 6)
    # Compass-star finial on the crown.
    top = V((0, SPRING + RY + 0.10, 0))
    k.lathe(top - UP * 0.10, [(0.0, 0.0), (0.16, 0.0), (0.12, 0.10), (0.0, 0.12)], brass, 12)
    star = []
    for i in range(16):
        r = 0.42 if i % 4 == 0 else (0.22 if i % 2 == 0 else 0.10)
        a = pi / 2 + tau * i / 16
        star.append((r * cos(a), r * sin(a)))
    k.slab(star, top + UP * 0.42, X, UP, 0.06, gold)
    k.ellipsoid(top + UP * 0.42 + Z * 0.04, (0.07, 0.07, 0.04), glow, 10, 6)
    # Lantern standards, iron dock bollards and a rope swag on the cornice.
    for s in (-1, 1):
        base = V((s * 1.70, 4.56, 0.40))
        k.cyl(base + UP * 0.05, 0.11, 0.10, brass, UP, 12)
        k.lathe(base, [(0.06, 0.10), (0.05, 0.20), (0.035, 0.30), (0.035, 1.05), (0.06, 1.10), (0.0, 1.10)], navy, 10)
        for y in (0.30, 0.70):
            k.torus(base + UP * y, 0.045, 0.012, gold, UP, 12, 4)
        lamp = base + UP * 1.30
        k.lathe(lamp, [(0.0, -0.22), (0.06, -0.20), (0.11, -0.14), (0.0, -0.14)], brass, 12)
        k.lathe(lamp, [(0.10, -0.14), (0.12, 0.08), (0.0, 0.10)], glow, 12)
        for i in range(4):
            a = tau * i / 4 + pi / 4
            k.tube([lamp + V((0.10 * cos(a), -0.14, 0.10 * sin(a))), lamp + V((0.12 * cos(a), 0.08, 0.12 * sin(a)))],
                   0.008, brass, 4)
        k.lathe(lamp + UP * 0.08, [(0.0, 0.0), (0.15, 0.0), (0.10, 0.08), (0.03, 0.16), (0.0, 0.24)], brass, 12)
        bol = V((s * 1.12, 4.56, 0.48))
        k.lathe(bol, [(0.0, 0.0), (0.11, 0.0), (0.10, 0.04), (0.075, 0.08), (0.07, 0.20), (0.10, 0.24), (0.10, 0.27),
                      (0.0, 0.29)], iron, 12)
        k.torus(bol + UP * 0.12, 0.08, 0.018, rope, UP, 14, 5)
        sw = [bol + UP * 0.12 + (lamp - UP * 0.55 - bol - UP * 0.12) * (q / 8) - UP * 0.12 * sin(pi * q / 8)
              for q in range(9)]
        k.tube(sw, 0.016, rope, 6)
    swag = [V((-1.12 + 2.24 * q / 12, 4.68 - 0.18 * sin(pi * q / 12), 0.48)) for q in range(13)]
    k.tube(swag, 0.018, rope, 6)
    obj = k.build("OceanHarbourGate")
    export(obj, "ocean_harbour_gate.glb", (-2.25, 0.0, -0.80), (2.25, 8.9, 0.80), 30000)


# ----------------------------------------------------- ocean: mail boat

def ocean_mail_boat():
    """Red harbour mail packet. Origin: waterline under midships; bow -Z.
    Hull, wheelhouse, raked funnel, mast with signal flags, mail sacks."""
    reset()
    k = Kit()
    red = k.mat(finish("MailRed", "c8302c", 0.1, 0.42, double=True))
    white = k.mat(finish("BootWhite", "fff4e2", 0.05, 0.4, double=True))
    navy = k.mat(finish("BottomNavy", "1c2a3a", 0.1, 0.5, double=True))
    teak = k.mat(finish("DeckTeak", "9a6a3e", 0, 0.62, double=True))
    cream = k.mat(finish("CabinCream", "f4e6cc", 0, 0.5))
    gold = k.mat(finish("BoatBrass", "e0a548", 0.9, 0.28))
    ink = k.mat(finish("FunnelBlack", "1a1a1f", 0.2, 0.5))
    glass = k.mat(finish("WheelhouseGlow", "ffd58a", 0, 0.25, 2.2))
    lamp = k.mat(finish("MastLamp", "fff0b8", 0, 0.25, 5.0))
    tyre = k.mat(finish("FenderTyre", "22262b", 0, 0.8))
    rope = k.mat(finish("BoatRope", "e3b577", 0, 0.75))
    canvas = k.mat(finish("MailSack", "d8c39a", 0, 0.85))
    flags = [k.mat(finish("FlagRed", "e8403a", 0, 0.6, 0.05, double=True)),
             k.mat(finish("FlagYellow", "ffc23a", 0, 0.6, 0.05, double=True)),
             k.mat(finish("FlagBlue", "2c6fd0", 0, 0.6, 0.05, double=True)),
             k.mat(finish("FlagWhite", "fff6e8", 0, 0.6, 0.05, double=True))]
    BOW, STERN = -2.75, 2.45
    stations = 18

    def beam(z):
        t = (z - BOW) / (STERN - BOW)
        return 0.06 + 0.92 * sin(pi * min(1.0, t * 1.25)) ** 0.62 * (1 - 0.18 * max(0.0, t - 0.8) / 0.2)

    def sheer(z):
        t = (z - BOW) / (STERN - BOW)
        return 0.78 + 0.42 * (1 - t) ** 2.4 + 0.10 * t ** 3

    def hull(z, s, side):
        w = beam(z)
        y0 = -0.62 + 0.25 * ((z - BOW) / (STERN - BOW)) ** 3
        y1 = sheer(z)
        x = w * sin(s * pi / 2) ** 0.75
        y = y0 + (y1 - y0) * (1 - cos(s * pi / 2)) ** 0.9
        return V((side * x, y, z))

    zs = [BOW + (STERN - BOW) * i / stations for i in range(stations + 1)]
    levels = [0.0, 0.18, 0.34, 0.48, 0.58, 0.66, 0.80, 0.92, 1.0]
    for side in (-1, 1):
        for i in range(stations):
            for j in range(len(levels) - 1):
                q = [hull(zs[i], levels[j], side), hull(zs[i + 1], levels[j], side),
                     hull(zs[i + 1], levels[j + 1], side), hull(zs[i], levels[j + 1], side)]
                mid_y = (q[0].y + q[2].y) / 2
                m = navy if mid_y < -0.02 else (white if mid_y < 0.14 else red)
                k.poly(q if side > 0 else list(reversed(q)), [(0, 1, 2, 3)], m, True)
        k.tube([hull(z, 1.0, side) + V((side * 0.02, 0.0, 0)) for z in zs], 0.035, gold, 6)
        k.tube([hull(z, 0.80, side) + V((side * 0.03, 0.0, 0)) for z in zs[2:-1]], 0.028, white, 5)
        # Rope-tyre fenders along the topsides.
        for z in (-1.3, -0.3, 0.7, 1.7):
            p = hull(z, 0.86, side) + V((side * 0.08, -0.05, 0))
            k.torus(p, 0.14, 0.06, tyre, X, 14, 6)
            k.tube([p + UP * 0.12, hull(z, 1.0, side) + UP * 0.02], 0.012, rope, 4)
        # Envelope emblem on both bows.
        e = hull(-1.6, 0.74, side) + V((side * 0.035, 0, 0))
        n = V((side, 0, 0))
        k.box(e, (0.02, 0.34, 0.52), white)
        for f in (-1, 1):
            k.bar(e + V((side * 0.012, 0.15, f * 0.25)), e + V((side * 0.012, -0.02, 0)), 0.03, 0.01, red, n)
        k.box(e + V((side * 0.012, 0, 0)), (0.005, 0.36, 0.54), red)
        k.box(e + V((side * 0.016, 0, 0)), (0.005, 0.30, 0.48), white)
    # Transom and deck.
    k.slab([(-beam(STERN), -0.40), (beam(STERN), -0.40), (beam(STERN), sheer(STERN)), (-beam(STERN), sheer(STERN))],
           V((0, 0, STERN)), X, UP, 0.04, red)
    for i in range(stations):
        a, b = hull(zs[i], 0.98, -1), hull(zs[i + 1], 0.98, -1)
        c, d = hull(zs[i + 1], 0.98, 1), hull(zs[i], 0.98, 1)
        k.poly([a, b, c, d], [(0, 1, 2, 3)], teak, False)
    # Bulwark rail, bow fender and anchor.
    k.ellipsoid(V((0, 0.62, BOW - 0.02)), (0.16, 0.20, 0.16), rope, 10, 6)
    an = V((0.26, 0.95, BOW + 0.35))
    k.tube([an + UP * 0.18, an - UP * 0.12], 0.02, ink, 6)
    k.tube([an + V((-0.10, -0.05, 0.0)), an - UP * 0.14, an + V((0.10, -0.05, 0.0))], 0.02, ink, 6)
    # Wheelhouse with glowing windows, brass portholes and a life ring.
    wh = V((0, 0.96, 0.35))
    k.box(wh + UP * 0.48, (1.20, 0.96, 1.30), cream)
    k.box(wh + UP * 1.00, (1.36, 0.08, 1.46), navy)
    k.box(wh + UP * 1.06, (1.30, 0.04, 1.40), gold)
    for s in (-1, 1):
        for z in (-0.35, 0.05, 0.42):
            k.box(wh + V((s * 0.605, 0.64, z)), (0.02, 0.30, 0.28), glass)
            k.box(wh + V((s * 0.61, 0.64, z)), (0.012, 0.34, 0.32), gold)
        k.torus(wh + V((s * 0.62, 0.30, -0.10)), 0.075, 0.018, gold, X, 14, 5)
        k.cyl(wh + V((s * 0.612, 0.30, -0.10)), 0.065, 0.01, glass, X, 12)
    for x in (-0.36, 0.0, 0.36):
        k.box(wh + V((x, 0.66, -0.655)), (0.28, 0.32, 0.02), glass)
    k.torus(wh + V((0, 0.40, 0.66)), 0.20, 0.05, red, Z, 18, 6)
    for i in range(4):
        a = tau * i / 4 + pi / 4
        k.box(wh + V((0.20 * cos(a), 0.40 + 0.20 * sin(a), 0.70)), (0.07, 0.07, 0.03), white,
              (V((cos(a), sin(a), 0)), V((-sin(a), cos(a), 0)), Z))
    # Raked funnel: red, white band, black top.
    fb = wh + V((0, 1.06, 0.30))
    rake = V((0, 1.0, 0.22)).normalized()
    k.lathe(fb, [(0.24, 0.0), (0.24, 0.42)], red, 18, rake, cap0=True)
    k.lathe(fb, [(0.245, 0.42), (0.245, 0.56)], white, 18, rake)
    k.lathe(fb, [(0.24, 0.56), (0.24, 0.80), (0.20, 0.80)], ink, 18, rake, cap1=True)
    # Mast, yard, mast-head lamp and two lines of signal flags.
    mast = wh + V((0, 1.06, -0.40))
    mt = mast + UP * 2.10
    k.tube([mast, mt], [0.045, 0.03], teak, 8)
    k.tube([mast + UP * 1.55 - X * 0.55, mast + UP * 1.55 + X * 0.55], 0.022, teak, 6)
    k.ellipsoid(mt + UP * 0.06, (0.06, 0.08, 0.06), lamp, 10, 6)
    k.lathe(mt + UP * 0.12, [(0.0, 0.0), (0.07, 0.0), (0.0, 0.06)], gold, 8)
    for end in (V((0, sheer(BOW) + 0.05, BOW + 0.05)), V((0, sheer(STERN) + 0.10, STERN - 0.05))):
        line = [mt.lerp(end, q / 10) - UP * 0.22 * sin(pi * q / 10) for q in range(11)]
        k.tube(line, 0.006, rope, 3, caps=False)
        for q in range(1, 10):
            p = line[q]
            dn = (line[q + 1] - line[q - 1]).normalized()
            k.poly([p, p + dn * 0.14, p - UP * 0.20 + dn * 0.07], [(0, 1, 2)], flags[q % 4], False)
    # Cargo: mail sacks and parcels on the aft deck, a bitt and rope coil.
    for i, (x, z, r) in enumerate(((-0.35, 1.55, 0.20), (0.28, 1.62, 0.22), (-0.05, 1.95, 0.19), (0.12, 1.35, 0.17))):
        p = V((x, sheer(z) + r * 0.75, z))
        k.blob(p, r, canvas, 1, 0.18, 2.4, i, (1.0, 0.8, 1.2))
        k.tube([p + UP * r * 0.7, p + UP * (r * 0.7 + 0.12)], [0.05, 0.02], rope, 5)
    for i, (x, z) in enumerate(((-0.45, 2.05), (0.42, 2.08))):
        k.box(V((x, sheer(z) + 0.14, z)), (0.30, 0.26, 0.24), white if i else teak)
        k.box(V((x, sheer(z) + 0.14, z)), (0.31, 0.04, 0.25), red)
    for z in (-2.05, 2.25):
        k.cyl(V((0, sheer(z) + 0.10, z)), 0.06, 0.20, ink, UP, 10)
    k.torus(V((0.30, sheer(-1.9) + 0.06, -1.9)), 0.14, 0.04, rope, UP, 16, 5)
    obj = k.build("OceanMailBoat")
    export(obj, "ocean_mail_boat.glb", (-1.30, -0.80, -3.00), (1.30, 4.70, 2.80), 24000)


# ------------------------------------------- ocean: baggage carousel bay

def ocean_baggage_carousel():
    """Curved brass baggage carousel and stacked vintage trunks for the
    south luggage recess of the west gallery. Origin: world
    (-13.50, 0, 8.00); +X faces the departure hall. Footprint x in
    [-0.47, 0.55], z in [-2.10, 2.10]; the hall floor starts at x=+0.65."""
    reset()
    k = Kit()
    rng = random.Random(4402)
    brass = k.mat(finish("CarouselBrass", "c58237", 0.9, 0.28, double=True))
    gold = k.mat(finish("CarouselGilt", "f2bb5a", 0.95, 0.22))
    teal = k.mat(finish("CarouselTeal", "1d8a84", 0.2, 0.38, double=True))
    navy = k.mat(finish("CarouselNavy", "153d61", 0.2, 0.4))
    plate = k.mat(finish("BeltPlate", "3b4a5c", 0.55, 0.35, double=True))
    lamp = k.mat(finish("CarouselLamp", "ffd27a", 0, 0.25, 3.8))
    leather = k.mat(finish("TrunkLeather", "4a2a1a", 0, 0.6))
    tag = k.mat(finish("LuggageTag", "fff1d8", 0, 0.6, 0.15))
    trunks = [k.mat(finish("TrunkRed", "b23a30", 0.05, 0.5)), k.mat(finish("TrunkTeal", "1d8a84", 0.05, 0.48)),
              k.mat(finish("TrunkCream", "f2dfb8", 0.05, 0.52)), k.mat(finish("TrunkTan", "b8794a", 0.05, 0.55)),
              k.mat(finish("TrunkNavy", "1f4a75", 0.05, 0.5))]

    def centre(z):
        return V((0.22 - 0.36 * (z / 2.0) ** 2, 0, z))

    HW, TOP = 0.24, 0.56
    zs = [-1.90 + 3.80 * i / 40 for i in range(41)]
    rails = []
    for z in zs:
        c = centre(z)
        dz = 0.01
        t = (centre(z + dz) - centre(z - dz)).normalized()
        n = UP.cross(t).normalized()
        rails.append((c, t, n))
    # Riveted brass skirt, teal enamel band and gilt rub-rail on both sides.
    for side in (-1, 1):
        lo = [c + n * side * HW for c, t, n in rails]
        k.sheet([[p + UP * 0.02 for p in lo], [p + UP * 0.20 for p in lo]], brass)
        k.sheet([[p + UP * 0.20 for p in lo], [p + UP * 0.42 for p in lo]], teal)
        k.sheet([[p + UP * 0.42 for p in lo], [p + UP * (TOP - 0.02) for p in lo]], brass)
        k.tube([p + UP * 0.42 + n * side * 0.012 for p, (c, t, n) in zip(lo, rails)], 0.014, gold, 5)
        k.tube([p + UP * TOP + n * side * 0.01 for p, (c, t, n) in zip(lo, rails)], 0.022, gold, 6)
        for i in range(0, len(lo), 2):
            c, t, n = rails[i]
            for y in (0.08, 0.50):
                k.ellipsoid(lo[i] + UP * y + n * side * 0.012, (0.012, 0.012, 0.012), gold, 6, 3)
    # Overlapping slatted belt plates.
    for i in range(len(rails) - 1):
        (c0, t0, n0), (c1, t1, n1) = rails[i], rails[i + 1]
        a = c0 - n0 * (HW - 0.03) + UP * TOP
        b = c0 + n0 * (HW - 0.03) + UP * TOP
        c = c1 + n1 * (HW - 0.03) + UP * (TOP + 0.012)
        d = c1 - n1 * (HW - 0.03) + UP * (TOP + 0.012)
        k.poly([a, b, c, d], [(0, 1, 2, 3)], plate, False)
    # Rounded brass end drums.
    for z, sgn in ((zs[0], -1), (zs[-1], 1)):
        c = centre(z)
        k.cyl(c + UP * 0.28, HW, 0.56, brass, UP, 18)
        k.torus(c + UP * TOP, HW - 0.02, 0.02, gold, UP, 18, 5)
        for y in (0.15, 0.40):
            k.torus(c + UP * y, HW + 0.005, 0.012, gold, UP, 18, 4)
    # Vintage trunks and cases riding the belt.
    for j, z in enumerate((-1.45, -0.80, -0.10, 0.62, 1.30)):
        c, t, n = rails[int((z + 1.90) / 3.80 * 40)]
        rot = rng.uniform(-0.35, 0.35)
        u = (t * cos(rot) + n * sin(rot)).normalized()
        w = n.cross(u) if False else UP.cross(u).normalized()
        ax = (u, UP, w)
        size = (rng.uniform(0.30, 0.40), rng.uniform(0.16, 0.24), rng.uniform(0.22, 0.30))
        p = c + UP * (TOP + 0.02 + size[1] / 2)
        k.box(p, size, trunks[j % 5], ax)
        for s in (-1, 1):
            for f in (-1, 1):
                k.box(p + u * s * (size[0] / 2 - 0.02) + w * f * (size[2] / 2 - 0.02), (0.045, size[1] + 0.01, 0.045), gold, ax)
            k.box(p + u * s * size[0] * 0.25, (0.03, size[1] + 0.012, size[2] + 0.012), leather, ax)
        k.tube([p + UP * size[1] / 2 - u * 0.05, p + UP * (size[1] / 2 + 0.05), p + UP * size[1] / 2 + u * 0.05], 0.009,
               leather, 4)
        k.box(p + w * (size[2] / 2 + 0.01) + UP * 0.02, (0.07, 0.10, 0.008), tag, ax)
    # Stacked steamer trunks against the oak back panel.
    y = 0.0
    for j, (w_, h_, d_) in enumerate(((0.80, 0.42, 0.30), (0.70, 0.36, 0.28), (0.60, 0.32, 0.26), (0.48, 0.26, 0.24))):
        rot = (-0.06, 0.08, -0.10, 0.05)[j]
        ax = (V((sin(rot), 0, cos(rot))), UP, V((cos(rot), 0, -sin(rot))))
        p = V((-0.31, y + h_ / 2, -1.10 + 0.04 * j))
        size = (w_, h_, d_)
        k.box(p, size, trunks[(j + 2) % 5], ax)
        for s in (-1, 1):
            for f in (-1, 1):
                k.box(p + ax[0] * s * (w_ / 2 - 0.025) + ax[2] * f * (d_ / 2 - 0.025), (0.055, h_ + 0.012, 0.055), brass, ax)
            k.box(p + ax[0] * s * w_ * 0.22, (0.035, h_ + 0.014, d_ + 0.014), leather, ax)
        k.box(p + UP * h_ * 0.28, (w_ + 0.012, 0.022, d_ + 0.012), gold, ax)
        y += h_
    k.cyl(V((-0.31, y + 0.12, -1.06)), 0.14, 0.24, trunks[4], UP, 20)
    k.torus(V((-0.31, y + 0.24, -1.06)), 0.14, 0.012, gold, UP, 20, 5)
    y2 = 0.0
    for j, (w_, h_, d_) in enumerate(((0.66, 0.34, 0.28), (0.56, 0.30, 0.26), (0.42, 0.24, 0.24))):
        p = V((-0.31, y2 + h_ / 2, 1.15))
        k.box(p, (d_, h_, w_), trunks[(j + 4) % 5])
        k.box(p, (d_ + 0.012, 0.022, w_ + 0.012), gold)
        for f in (-1, 1):
            k.box(p + Z * f * w_ * 0.25, (d_ + 0.014, h_ + 0.012, 0.035), leather)
        y2 += h_
    # Lamp standards at both ends and a deco "Baggage" signboard.
    for z in (-2.02, 2.02):
        b = V((-0.40, 0, z))
        k.cyl(b + UP * 0.04, 0.08, 0.08, navy, UP, 12)
        k.lathe(b, [(0.03, 0.08), (0.03, 1.55), (0.05, 1.58), (0.0, 1.58)], brass, 10)
        k.ellipsoid(b + UP * 1.70, (0.10, 0.12, 0.10), lamp, 12, 8)
        k.lathe(b + UP * 1.80, [(0.0, 0.0), (0.12, 0.0), (0.0, 0.08)], gold, 12)
    sign = V((0.05, 2.62, 0.0))
    k.box(sign, (0.05, 0.36, 1.60), navy)
    k.box(sign + X * 0.005, (0.05, 0.40, 1.66), gold)
    k.box(sign + X * 0.03, (0.01, 0.30, 1.52), navy)
    for z in (-0.6, 0.6):
        k.tube([sign + V((0, 0.20, z)), sign + V((0, 0.50, z))], 0.012, brass, 5)
    for i in range(7):
        a = pi * (i + 0.5) / 7
        k.bar(sign + V((0.02, 0.20, 0)), sign + V((0.02, 0.20 + 0.22 * sin(a), 0.42 * cos(a))), 0.02, 0.02, gold, X)
    obj = k.build("OceanBaggageCarousel")
    export(obj, "ocean_baggage_carousel.glb", (-0.52, -0.01, -2.16), (0.60, 3.20, 2.16), 24000)


# ------------------------------------------------- tidal: jellyfish crown

def tidal_jellyfish_crown():
    """Origin: tank axis on the floor. The acrylic wall is r=1.765 between
    y=0.66 and y=7.53. The crown seats on its rim; the lid underside glows."""
    reset()
    k = Kit()
    gold = k.mat(finish("ScallopGilt", "f2b552", 0.92, 0.24))
    brass = k.mat(finish("CrownBrass", "e3a24c", 0.9, 0.26))
    pearl = k.mat(finish("PearlShell", "ffb6da", 0.15, 0.28, 1.1, double=True))
    lid = k.mat(finish("BiolumeLid", "b65cff", 0, 0.3, 2.6))
    bell = k.mat(finish("JellyBell", "f05ad6", 0, 0.2, 1.6, alpha=0.58, double=True))
    core = k.mat(finish("JellyCore", "d48bff", 0, 0.3, 3.2))
    trail = k.mat(finish("JellyTentacle", "ff9ad8", 0, 0.35, 1.4))
    orb = k.mat(finish("PearlOrb", "fff0f6", 0.2, 0.2, 2.2))
    rng = random.Random(7717)
    # Pressure band and glowing violet lid.
    k.lathe(V(), [(1.74, 7.38), (1.94, 7.38), (1.94, 7.99), (1.74, 7.99)], brass, 64, loop=True)
    for y in (7.42, 7.95):
        k.torus(V((0, y, 0)), 1.95, 0.035, gold, UP, 64, 6)
    for i in range(32):
        a = tau * i / 32
        k.ellipsoid(V((1.945 * cos(a), 7.685, 1.945 * sin(a))), (0.03, 0.03, 0.03), gold, 6, 4)
    k.lathe(V(), [(0.0, 7.30), (0.9, 7.33), (1.6, 7.40), (1.76, 7.44), (0.0, 7.46)], lid, 48)
    # Sixteen fluted scallops fan out from the band.
    lips = []
    for i in range(16):
        a = tau * i / 16
        d = V((cos(a), 0, sin(a)))
        root = d * 1.88 + UP * 7.92
        out = (d * 0.86 + UP * 0.74).normalized()
        normal = (UP - d * 0.9).normalized()
        lip = k.scallop(root, out, normal, 1.16, 0.54, 7, pearl, rows=4, depth=0.05, cup=0.18)
        k.tube(lip, 0.022, gold, 5)
        k.tube([root, root + out * 1.14], 0.028, gold, 6)
        k.box(root + UP * 0.02, (0.16, 0.08, 0.16), gold, (d.cross(UP), UP, d))
        lips.append(root + out * 1.16)
    k.loop([V((2.68 * cos(tau * i / 64), 8.70, 2.68 * sin(tau * i / 64))) for i in range(64)], 0.05, gold, 8)
    # Upper tier: a stepped gilt dome with eight inward scallops and a pearl.
    k.lathe(V(), [(1.86, 7.99), (1.70, 8.20), (1.38, 8.42), (0.98, 8.70), (0.56, 8.96), (0.0, 9.06)], brass, 48)
    for i in range(8):
        a = tau * (i + 0.5) / 8
        d = V((cos(a), 0, sin(a)))
        root = d * 0.55 + UP * 8.98
        lip = k.scallop(root, (d * 0.7 + UP).normalized(), d - UP * 0.7,
                        0.62, 0.50, 5, pearl, rows=3, depth=0.035, cup=0.16)
        k.tube(lip, 0.016, gold, 5)
    k.lathe(V((0, 9.06, 0)), [(0.0, 0.0), (0.16, 0.04), (0.12, 0.16), (0.0, 0.20)], gold, 16)
    k.ellipsoid(V((0, 9.42, 0)), (0.17, 0.17, 0.17), orb, 16, 10)
    k.lathe(V((0, 9.56, 0)), [(0.0, 0.0), (0.05, 0.02), (0.02, 0.18), (0.0, 0.26)], gold, 10)
    # Six glass medusae hang INSIDE the acrylic: centres at r=1.0, bells
    # r<=0.28, so every bell and tentacle stays within the r=1.66 water
    # column and below the glowing lid underside (y=7.30). Chains drop from
    # the lid itself, never from the scallops outside the glass.
    for i in range(6):
        a = tau * (i + 0.25) / 6
        d = V((cos(a), 0, sin(a)))
        r_c = 0.98 + 0.06 * (i % 2)
        crown_y = 6.92 - 0.22 * (i % 3)
        c = d * r_c + UP * crown_y
        size = 0.85 - 0.06 * (i % 3)
        k.tube([d * r_c + UP * 7.31, c + UP * 0.22 * size], 0.006, gold, 4, caps=False)
        prof = [(0.0, 0.25 * size)]
        for q in range(1, 9):
            t = q / 8
            prof.append((0.32 * size * sin(t * pi * 0.52) * (1 + 0.04 * cos(t * 9)),
                         size * (0.25 * cos(t * pi * 0.5) - 0.02 * t)))
        k.lathe(c, prof, bell, 24)
        k.ellipsoid(c + UP * 0.10 * size, (0.15 * size, 0.10 * size, 0.15 * size), core, 12, 6)
        rim = [c + V((0.33 * size * cos(tau * q / 24), -0.03 + 0.02 * sin(q * 3.0), 0.33 * size * sin(tau * q / 24)))
               for q in range(24)]
        k.loop(rim, 0.015, trail, 5)
        for t in range(9):
            b = tau * t / 9 + i
            start = c + V((0.29 * size * cos(b), -0.03, 0.29 * size * sin(b)))
            length = rng.uniform(0.75, 1.05)
            path = [start + V((0.04 * sin(q * 0.9 + t), -length * q / 9, 0.04 * cos(q * 0.8 + t))) for q in range(10)]
            k.tube(path, taper(0.010, 0.004, 10), trail, 4, caps=False)
        for t in range(4):
            b = tau * t / 4 + i * 0.5
            start = c + V((0.07 * cos(b), -0.02, 0.07 * sin(b)))
            path = [start + V((0.05 * sin(q * 0.7 + b), -0.70 * q / 8, 0.05 * cos(q * 0.6 + b))) for q in range(9)]
            k.tube(path, taper(0.03, 0.007, 9), bell, 5, caps=False, twist=0.3)
    obj = k.build("TidalJellyfishCrown")
    # Every medusa vertex lies inside the water column (r < 1.66).
    for v in obj.data.vertices:
        g = V((v.co.x, v.co.z, -v.co.y))
        if g.y < 7.36:
            assert V((g.x, 0, g.z)).length < 1.66, ("medusa outside the acrylic", tuple(g))
    export(obj, "tidal_jellyfish_crown.glb", (-3.0, 5.3, -3.0), (3.0, 9.9, 3.0), 40000)


# ------------------------------------------------------ tidal: galleon

def tidal_shipwreck():
    """Listing galleon on a sand mound. Origin: seabed under the keel's
    midpoint. Bow is -Z. The broadside (+X) faces the observatory."""
    reset()
    k = Kit()
    rng = random.Random(1715)
    wood = k.mat(finish("SunkenOak", "5f6f63", 0, 0.9, double=True))
    dark = k.mat(finish("SunkenTimber", "2f3c3b", 0, 0.92, double=True))
    brass = k.mat(finish("TarnishedBrass", "8c7d4c", 0.7, 0.45))
    lamp = k.mat(finish("SternLamp", "ffb15a", 0, 0.4, 1.6))
    sand = k.mat(finish("Seabed", "6f8f8c", 0, 0.95))
    sail = k.mat(finish("TatteredSail", "9fb9b1", 0, 0.85, double=True))
    corals = [k.mat(finish("CoralPink", "ff6f96", 0, 0.6, 0.35)),
              k.mat(finish("CoralOrange", "ff9852", 0, 0.6, 0.3)),
              k.mat(finish("CoralViolet", "a56ae6", 0, 0.55, 0.45))]
    glow = k.mat(finish("Anemone", "6ff0ff", 0, 0.4, 2.2))
    kelp = k.mat(finish("Kelp", "3d7d5a", 0, 0.7, 0.05, double=True))
    BOW, STERN = -8.6, 8.2

    def beam(z):
        t = (z - BOW) / (STERN - BOW)
        return 0.25 + 2.6 * sin(pi * min(1.0, t * 1.08)) ** 0.75 + (1.3 * smooth(0.75, 1.0, t))

    def smooth(a, b, x):
        x = max(0.0, min(1.0, (x - a) / (b - a)))
        return x * x * (3 - 2 * x)

    def keel(z):
        t = (z - BOW) / (STERN - BOW)
        return 0.9 * (1 - smooth(0.0, 0.22, t)) + 0.35 * smooth(0.85, 1.0, t)

    def deck(z):
        t = (z - BOW) / (STERN - BOW)
        return 3.3 + 1.0 * (1 - smooth(0.0, 0.25, t)) + 1.4 * smooth(0.72, 0.9, t)

    rows = 11

    def hull_point(z, s, side):
        # s in [0,1] from keel to gunwale, side -1 port / +1 starboard
        w, y0, y1 = beam(z), keel(z), deck(z)
        x = w * sin(s * pi / 2) ** 0.7 * (1 - 0.13 * s ** 4)
        y = y0 + (y1 - y0) * (1 - cos(s * pi / 2)) ** 0.8
        return V((side * x, y, z))

    zs = [BOW + (STERN - BOW) * i / 22 for i in range(23)]
    hole = lambda z, s, side: side > 0 and -1.6 < z < 2.6 and 0.25 < s < 0.85
    for side in (-1, 1):
        for i in range(len(zs) - 1):
            for j in range(rows - 1):
                s0, s1 = j / (rows - 1), (j + 1) / (rows - 1)
                zc, sc = (zs[i] + zs[i + 1]) / 2, (s0 + s1) / 2
                if hole(zc, sc, side) and rng.random() > 0.12:
                    continue
                quad = [hull_point(zs[i], s0, side), hull_point(zs[i + 1], s0, side),
                        hull_point(zs[i + 1], s1, side), hull_point(zs[i], s1, side)]
                k.poly(quad, [(0, 1, 2, 3)], wood if (j // 2) % 2 == 0 else dark, True)
        # Strakes: raised wales along the hull.
        for s in (0.35, 0.62, 0.86, 1.0):
            path = [hull_point(z, s, side) + V((side * 0.04, 0, 0)) for z in zs if not hole(z, s, side)]
            if side > 0 and s < 0.9:
                left = [p for p in path if p.z <= -1.6]
                right = [p for p in path if p.z >= 2.6]
                for part in (left, right):
                    if len(part) > 1:
                        k.tube(part, 0.07, dark, 5)
            else:
                k.tube(path, 0.08 if s == 1.0 else 0.06, dark, 5)
    # Exposed ribs through the broken starboard side.
    for z in (-1.3, -0.5, 0.3, 1.1, 1.9):
        k.tube([hull_point(z, s / 10, 1) + V((-0.05, 0, 0)) for s in range(11)], 0.11, dark, 5)
    # Transom and bow closure.
    sw, sy0, sy1 = beam(STERN), keel(STERN), deck(STERN)
    k.box(V((0, (sy0 + sy1) / 2 + 0.3, STERN + 0.05)), (2 * sw * 0.92, sy1 - sy0 + 0.6, 0.18), dark)
    for i in range(5):
        x = -sw * 0.65 + sw * 1.3 * i / 4
        k.box(V((x, sy1 - 0.45, STERN + 0.16)), (0.34, 0.48, 0.06), lamp if i % 2 == 0 else dark)
        k.box(V((x, sy1 - 0.45, STERN + 0.19)), (0.40, 0.56, 0.02), brass)
    # Deck with a torn hole where the mainmast broke.
    for i in range(len(zs) - 1):
        za, zb = zs[i], zs[i + 1]
        if -1.4 < (za + zb) / 2 < 1.6:
            continue
        a, b = hull_point(za, 0.96, -1), hull_point(zb, 0.96, -1)
        c, d = hull_point(zb, 0.96, 1), hull_point(za, 0.96, 1)
        k.poly([a, b, c, d], [(0, 1, 2, 3)], dark, False)
    # Stern castle and gilded rail.
    castle_z0 = 4.4
    for side in (-1, 1):
        pts = [hull_point(z, 1.0, side) for z in zs if z >= castle_z0]
        k.tube([p + UP * 0.9 for p in pts], 0.06, brass, 6)
        for p in pts[::2]:
            k.tube([p, p + UP * 0.9], 0.05, dark, 5)
    k.box(V((0, deck(6.5) + 0.65, 6.4)), (beam(6.4) * 1.5, 1.3, 2.8), wood)
    for i in range(4):
        k.box(V((beam(6.4) * 0.76, deck(6.5) + 0.7, 5.4 + i * 0.7)), (0.04, 0.34, 0.36), lamp if i == 1 else dark)
    # Bowsprit and figurehead.
    bow_top = V((0, deck(BOW + 0.3), BOW + 0.2))
    k.tube([bow_top, bow_top + V((0, 1.6, -4.0))], [0.17, 0.07], dark, 8)
    k.ellipsoid(bow_top + V((0, -0.5, -0.35)), (0.22, 0.45, 0.3), brass, 10, 6)
    # Masts: broken mainmast stub, foremast with nest, leaning mizzen.
    main = V((0, deck(0), 0.0))
    k.tube([main - UP * 0.4, main + UP * 3.1], [0.30, 0.26], dark, 10)
    for i in range(6):
        a = tau * i / 6
        p = main + UP * 3.1 + V((0.22 * cos(a), 0, 0.22 * sin(a)))
        k.poly([p, p + V((0.12 * cos(a + 1), 0, 0.12 * sin(a + 1))), main + UP * (3.5 + 0.35 * (i % 3)) +
                V((0.1 * cos(a), 0, 0.1 * sin(a)))], [(0, 1, 2)], dark, False)
    fallen_a = V((2.2, deck(0) + 2.4, 0.6))
    fallen_b = V((7.6, 0.15, 3.8))
    k.tube([fallen_a, fallen_b], [0.24, 0.20], dark, 9)
    mid = fallen_a.lerp(fallen_b, 0.55)
    k.tube([mid + V((0.3, 0.9, -2.3)), mid + V((-0.3, -0.7, 2.4))], 0.10, dark, 6)
    fore = V((0, deck(-5.0), -5.0))
    k.tube([fore - UP * 0.3, fore + UP * 5.6], [0.24, 0.16], dark, 9)
    k.lathe(fore + UP * 4.6, [(0.0, -0.05), (0.55, 0.0), (0.62, 0.45), (0.56, 0.48), (0.5, 0.05), (0.0, 0.05)], wood, 12)
    yard = fore + UP * 3.6
    k.tube([yard - X * 2.6, yard + X * 2.6], 0.08, dark, 6)
    mizzen = V((0, deck(5.6), 5.6))
    mz_top = mizzen + V((0.9, 6.4, 0.5))
    k.tube([mizzen - UP * 0.3, mz_top], [0.22, 0.12], dark, 9)
    myard = mizzen.lerp(mz_top, 0.7)
    k.tube([myard - X * 2.1 + UP * 0.2, myard + X * 2.1 - UP * 0.2], 0.07, dark, 6)
    for top_yard, half, drop in ((yard, 2.5, 2.6), (myard, 2.0, 2.1)):
        grid = []
        for r in range(5):
            row = []
            for c in range(7):
                u = c / 6
                p = top_yard + X * (-half + 2 * half * u) - UP * (drop * r / 4) + Z * (0.25 * sin(pi * r / 4) * sin(pi * u))
                p += V((0, 0.12 * sin(c * 2.1 + r), 0)) * (r / 4)
                row.append(p)
            grid.append(row)
        pts, faces = [], []
        for row in grid:
            pts.extend(row)
        for r in range(4):
            for c in range(6):
                if r >= 2 and rng.random() < 0.45:
                    continue
                a = r * 7 + c
                faces.append((a, a + 1, a + 8, a + 7))
        k.poly(pts, faces, sail, True)
    # Rigging lines.
    for side in (-1, 1):
        for mast_top, z in ((fore + UP * 5.4, -5.0), (mz_top - UP * 0.2, 5.6)):
            for dz in (-1.2, 0.0, 1.2):
                k.tube([mast_top, hull_point(z + dz, 1.0, side)], 0.02, dark, 3, caps=False)

    # Coral colonies grown on the hull before it settled.
    def branch_coral(base, direction, size, mat, depth=0):
        tip = base + direction * size
        k.tube([base, base.lerp(tip, 0.5) + V((0.05, 0, 0.05)), tip], [0.07 * size, 0.05 * size, 0.035 * size], mat, 5)
        k.ellipsoid(tip, (0.045 * size, 0.045 * size, 0.045 * size), mat, 6, 4)
        if depth < 2:
            for q in range(2 + (depth == 0)):
                nd = (direction + V((rng.uniform(-0.8, 0.8), 0.25, rng.uniform(-0.8, 0.8)))).normalized()
                branch_coral(tip, nd, size * 0.68, mat, depth + 1)

    def colony(p, normal, scale):
        n = V(normal).normalized()
        for q in range(3):
            off = V((rng.uniform(-1, 1), 0, rng.uniform(-1, 1))) * 0.4 * scale
            branch_coral(p + off, (n + V((rng.uniform(-.3, .3), 0, rng.uniform(-.3, .3)))).normalized(),
                         rng.uniform(0.5, 0.8) * scale, corals[(q + int(p.z)) % 3])
        k.blob(p + n * 0.15 * scale + V((0.3, 0, -0.2)) * scale, 0.35 * scale, corals[(int(p.x * 3)) % 3], 1, 0.35, 5.0,
               p.z, (1, 0.6, 1))
        for q in range(5):
            a = tau * q / 5
            base = p + V((cos(a), 0, sin(a))) * 0.25 * scale
            k.tube([base, base + (n + V((cos(a), 0, sin(a))) * 0.4).normalized() * 0.35 * scale], [0.03, 0.01], glow, 4)

    for z, s in ((-6.0, 0.55), (-3.5, 0.9), (3.4, 0.4), (6.8, 0.75), (-7.5, 0.95), (4.8, 0.2)):
        p = hull_point(z, s, 1)
        colony(p, V((1, 0.6, 0)), 1.5)
    for z in (-4.2, 2.8, 6.0):
        colony(V((0, deck(z) + 0.05, z)), UP, 1.3)
    # Settle: roll towards the observatory, nose down, then sink into sand.
    ship_count = len(k.v)
    turn = Matrix.Rotation(radians(17.0), 3, Z) @ Matrix.Rotation(radians(-4.0), 3, X)
    for i in range(ship_count):
        k.v[i] = turn @ k.v[i] + V((0, -0.85, 0))
    # Sand mound, rocks, sea fans and kelp on the seabed.
    k.blob(V((0.6, -0.55, 0.0)), 1.0, sand, 2, 0.12, 1.6, 2.0, (6.2, 1.25, 11.0))
    for i in range(9):
        a = tau * i / 9 + 0.3
        p = V((6.5 * cos(a), -0.1, 10.5 * sin(a)))
        k.blob(p, rng.uniform(0.5, 1.0), sand if i % 2 else corals[i % 3], 1, 0.35, 3.0, i, (1.2, 0.7, 1.0))
        if i % 2 == 0:
            colony(p + UP * 0.4, UP, 1.6)
    for i in range(5):
        a = tau * i / 5 + 1.1
        base = V((5.4 * cos(a), 0.2, 8.6 * sin(a)))
        out = V((cos(a), 0, sin(a)))
        k.slab([(1.1 * cos(pi * q / 10), 1.1 * sin(pi * q / 10) * 1.2) for q in range(11)],
               base, out.cross(UP), UP, 0.04, corals[2])
    for i in range(10):
        a = tau * i / 10 + 0.15
        base = V((7.2 * cos(a), -0.2, 11.8 * sin(a)))
        height = rng.uniform(5.5, 9.0)
        rows_k = []
        for q in range(12):
            t = q / 11
            sway = V((0.5 * sin(t * 3.0 + i), 0, 0.4 * cos(t * 2.4 + i))) * t
            c = base + UP * height * t + sway
            w = 0.22 * (1 - 0.6 * t) + 0.05
            rows_k.append([c - X * w, c + X * w])
        k.sheet(rows_k, kelp)
    obj = k.build("TidalShipwreck")
    export(obj, "tidal_shipwreck.glb", (-14.0, -2.0, -14.0), (14.0, 13.0, 14.0), 45000)


# ----------------------------------------------- tidal: curio gallery

def tidal_curio_gallery():
    """Brass-and-lacquer curio vitrine for the slim sill behind each
    upholstered back. Origin: sill top centre; +X faces into the hall.
    Footprint x in [-0.28, 0.29], z in [-1.24, 1.24]. Shells, coral,
    pearls and a spotlit mini-bathyscaphe diorama under a gilt shell crest
    with two warm pearl sconces."""
    reset()
    k = Kit()
    rng = random.Random(3133)
    lacquer = k.mat(finish("CurioLacquer", "123f52", 0.2, 0.35))
    velvet = k.mat(finish("CurioVelvet", "1c5a6a", 0, 0.85))
    brass = k.mat(finish("CurioBrass", "e0a24c", 0.9, 0.26))
    gilt = k.mat(finish("CurioGilt", "ffd98a", 0.85, 0.24, 0.2))
    glass = k.mat(finish("CurioGlass", "bfeaf2", 0.1, 0.05, 0.0, alpha=0.16, double=True))
    pearl = k.mat(finish("CurioPearl", "fff0dc", 0.2, 0.2, 1.6))
    glow = k.mat(finish("CurioSconce", "ffcf8f", 0, 0.3, 4.5))
    backlight = k.mat(finish("CurioBacklight", "ffe2b8", 0, 0.3, 2.2))
    beam = k.mat(finish("SpotlightBeam", "fff1c4", 0, 0.3, 1.8, alpha=0.30, double=True))
    sand = k.mat(finish("DioramaSand", "e8cf9e", 0, 0.9))
    shells = [k.mat(finish("ShellPeach", "ffb190", 0.1, 0.35, 0.15, double=True)),
              k.mat(finish("ShellIvory", "f6dfce", 0.1, 0.3, 0.15, double=True)),
              k.mat(finish("ShellRose", "ff8fae", 0.1, 0.35, 0.15, double=True))]
    corals = [k.mat(finish("CurioCoralPink", "ff6f96", 0, 0.55, 0.3)),
              k.mat(finish("CurioCoralOrange", "ff9852", 0, 0.55, 0.3)),
              k.mat(finish("CurioCoralViolet", "b07aff", 0, 0.55, 0.35))]
    sub = k.mat(finish("BathyscapheTeal", "1d8a84", 0.4, 0.3))
    port = k.mat(finish("BathyscaphePort", "8ff4ff", 0, 0.2, 3.0))
    D, HZ = 0.25, 1.18
    # Lacquered drawer base with gilt mouldings and a scalloped apron.
    k.box(V((0, 0.25, 0)), (2 * D, 0.50, 2 * HZ), lacquer)
    k.box(V((0, 0.51, 0)), (2 * D + 0.04, 0.03, 2 * HZ + 0.04), brass)
    k.box(V((0, 0.02, 0)), (2 * D + 0.03, 0.04, 2 * HZ + 0.03), brass)
    for i in range(3):
        z = -HZ + 2 * HZ * (i + 0.5) / 3
        k.box(V((D + 0.006, 0.30, z)), (0.012, 0.30, 2 * HZ / 3 - 0.08), velvet)
        k.box(V((D + 0.012, 0.30, z)), (0.01, 0.32, 2 * HZ / 3 - 0.04), gilt)
        k.box(V((D + 0.014, 0.30, z)), (0.01, 0.28, 2 * HZ / 3 - 0.10), lacquer)
        k.torus(V((D + 0.03, 0.31, z)), 0.03, 0.008, brass, X, 12, 4)
        for q in range(5):
            a = pi * (q + 0.5) / 5
            k.bar(V((D + 0.02, 0.10, z)), V((D + 0.02, 0.10 + 0.07 * sin(a), z + 0.14 * cos(a))), 0.012, 0.01, gilt, X)
    # Vitrine: brass posts, glass, velvet back and a glowing pelmet.
    TOP = 1.86
    for x in (-D + 0.02, D - 0.02):
        for z in (-HZ + 0.02, 0.0, HZ - 0.02):
            k.tube([V((x, 0.52, z)), V((x, TOP, z))], 0.018, brass, 6)
    k.box(V((-D + 0.01, 1.19, 0)), (0.02, 1.34, 2 * HZ - 0.04), velvet)
    k.box(V((-D + 0.025, TOP - 0.05, 0)), (0.01, 0.04, 2 * HZ - 0.08), backlight)
    k.box(V((D - 0.01, 1.19, 0)), (0.006, 1.32, 2 * HZ - 0.06), glass)
    for z in (-HZ + 0.01, HZ - 0.01):
        k.box(V((0, 1.19, z)), (2 * D - 0.04, 1.32, 0.006), glass)
    k.box(V((0, TOP + 0.02, 0)), (2 * D + 0.04, 0.05, 2 * HZ + 0.04), brass)
    k.box(V((0, TOP + 0.06, 0)), (2 * D + 0.02, 0.03, 2 * HZ + 0.02), lacquer)
    for y in (0.98, 1.42):
        k.box(V((0, y, 0)), (2 * D - 0.06, 0.012, 2 * HZ - 0.06), glass)
        k.box(V((D - 0.04, y, 0)), (0.02, 0.02, 2 * HZ - 0.06), brass)

    def branch(base, direction, size, mat, depth=0):
        tip = base + direction * size
        k.tube([base, base.lerp(tip, 0.5) + V((0.004, 0, 0.004)), tip],
               [0.022 * size / 0.2, 0.016 * size / 0.2, 0.010 * size / 0.2], mat, 5)
        k.ellipsoid(tip, (0.012, 0.012, 0.012), mat, 6, 3)
        if depth < 2:
            for q in range(2):
                nd = (direction + V((rng.uniform(-0.7, 0.7), 0.3, rng.uniform(-0.7, 0.7)))).normalized()
                branch(tip, nd, size * 0.68, mat, depth + 1)

    # Lower deck: coral branches, a brain coral, sea fan and starfish.
    for i, z in enumerate((-0.85, -0.35, 0.40, 0.90)):
        branch(V((-0.05, 0.53, z)), (UP + V((0.1, 0, 0.1 * (i - 1.5)))).normalized(), 0.16, corals[i % 3])
    k.blob(V((0.05, 0.60, 0.05)), 0.09, corals[2], 2, 0.18, 7.0, 1, (1.2, 0.8, 1.0))
    k.slab([(0.16 * cos(pi * q / 10), 0.30 * sin(pi * q / 10)) for q in range(11)], V((-0.12, 0.54, -0.55)), Z, UP,
           0.008, corals[0])
    for i, z in enumerate((-0.10, 0.65)):
        star = [((0.07 if q % 2 == 0 else 0.03) * cos(pi * q / 5 + i), (0.07 if q % 2 == 0 else 0.03) * sin(pi * q / 5 + i))
                for q in range(10)]
        k.slab(star, V((0.12, 0.535, z)), X, Z, 0.015, corals[1])
    # Middle deck: scallops, a nautilus, a conch and pearls on stands.
    for i, z in enumerate((-0.95, -0.55, 0.85)):
        root = V((-0.08, 0.995, z))
        lip = k.scallop(root, (UP * 0.8 + X * 0.6).normalized(), (X - UP * 0.4).normalized(), 0.17, 0.62, 6,
                        shells[i % 3], rows=3, depth=0.015, cup=0.12)
        k.tube(lip, 0.004, gilt, 3, caps=False)
    naut = V((0.02, 1.10, -0.10))
    pts = []
    for q in range(60):
        a = q * 0.20
        r = 0.012 * (1.10 ** (a / 0.9))
        pts.append(naut + V((0, r * sin(a), r * cos(a))))
    radii = [0.010 + 0.38 * (p - naut).length * 0.6 for p in pts]
    k.tube(pts, radii, shells[1], 8)
    for q in range(6, 60, 6):
        k.torus(pts[q], radii[q] * 1.02, 0.003, shells[0], (pts[q + 1 if q + 1 < 60 else q] - pts[q - 1]).normalized(),
                10, 3)
    conch = V((0.02, 0.995, 0.35))
    prof = [(0.0, 0.0)] + [(0.07 * sin(pi * min(1, t / 0.7)) * (1 - 0.6 * t), t * 0.22) for t in (q / 10 for q in range(1, 11))]
    k.lathe(conch, [(r, h) for r, h in prof], shells[2], 14, (UP * 0.3 + Z).normalized())
    for i, z in enumerate((-0.30, 0.10, 0.60)):
        c = V((0.13, 0.995, z))
        k.lathe(c, [(0.0, 0.0), (0.035, 0.0), (0.012, 0.03), (0.012, 0.08), (0.03, 0.10), (0.0, 0.10)], brass, 10)
        k.ellipsoid(c + UP * 0.13, (0.035, 0.035, 0.035), pearl, 12, 8)
    # Top deck: a spotlit mini-bathyscaphe over a sand-and-coral diorama.
    dio = V((0.0, 1.435, 0.0))
    k.lathe(dio, [(0.0, 0.0), (0.22, 0.0), (0.20, 0.03), (0.10, 0.06), (0.0, 0.07)], sand, 20, UP)
    k.box(dio + V((0.05, 0.05, -0.45)), (0.10, 0.07, 0.14), brass)
    k.lathe(dio + V((0.05, 0.085, -0.45)), [(0.0, 0.0), (0.07, 0.0), (0.0, 0.05)], shells[0], 10, X)
    for i, z in enumerate((-0.80, 0.55, 0.85)):
        branch(dio + V((0.02, 0.0, z)), UP, 0.10, corals[(i + 1) % 3])
    body = dio + V((0.0, 0.30, 0.05))
    k.ellipsoid(body, (0.08, 0.075, 0.13), sub, 14, 8)
    k.torus(body, 0.08, 0.008, brass, Z, 16, 4)
    k.cyl(body + X * 0.075, 0.035, 0.012, port, X, 12)
    k.torus(body + X * 0.08, 0.04, 0.007, brass, X, 12, 4)
    k.lathe(body + UP * 0.07, [(0.0, 0.0), (0.03, 0.0), (0.025, 0.05), (0.0, 0.06)], brass, 10)
    for i in range(3):
        a = tau * i / 3
        k.bar(body + Z * 0.13, body + Z * 0.17 + V((0.04 * cos(a), 0.04 * sin(a), 0)), 0.012, 0.03, brass, Z)
    for s in (-1, 1):
        k.tube([body + V((0, -0.06, s * 0.08)), dio + V((0, 0.09, s * 0.12))], 0.004, brass, 3)
    lamp = body + V((0.03, -0.03, -0.12))
    k.ellipsoid(lamp, (0.02, 0.02, 0.02), port, 8, 4)
    target = dio + V((0.05, 0.06, -0.45))
    k.lathe(lamp, [(0.005, 0.0), (0.10, (target - lamp).length)], beam, 16, (target - lamp).normalized())
    # Gilt shell crest and two warm pearl sconces.
    crest = V((0.02, TOP + 0.08, 0))
    for i in range(11):
        a = pi * (0.06 + 0.88 * i / 10)
        tip = crest + V((0, 0.42 * sin(a), 0.62 * cos(a)))
        k.tube([crest, tip], [0.022, 0.01], gilt, 5)
        if i < 10:
            b = pi * (0.06 + 0.88 * (i + 1) / 10)
            nxt = crest + V((0, 0.42 * sin(b), 0.62 * cos(b)))
            k.poly([crest, tip, (tip + nxt) / 2 + UP * 0.04, nxt], [(0, 1, 2), (0, 2, 3)], shells[i % 2], True)
    k.ellipsoid(crest + UP * 0.02 + X * 0.03, (0.06, 0.05, 0.06), pearl, 12, 8)
    for z in (-HZ + 0.10, HZ - 0.10):
        base = V((0.05, TOP + 0.08, z))
        k.lathe(base, [(0.0, 0.0), (0.05, 0.0), (0.02, 0.05), (0.015, 0.22), (0.05, 0.26), (0.0, 0.27)], brass, 10)
        for q in range(5):
            a = pi * (q + 0.5) / 5
            k.tube([base + UP * 0.26, base + UP * 0.26 + V((0.09 * cos(a) * 0.4, 0.09 * sin(a), 0.09 * cos(a)))],
                   0.006, gilt, 4)
        k.ellipsoid(base + UP * 0.36, (0.06, 0.07, 0.06), glow, 12, 8)
    obj = k.build("TidalCurioGallery")
    export(obj, "tidal_curio_gallery.glb", (-0.29, -0.01, -1.25), (0.30, 2.50, 1.25), 24000)


BUILDERS = {
    "winter_blossom_tree": winter_blossom_tree,
    "winter_market_clock": winter_market_clock,
    "winter_cafe_arcade": winter_cafe_arcade,
    "ocean_clock_crest": ocean_clock_crest,
    "ocean_luggage_counter": ocean_luggage_counter,
    "ocean_harbour_gate": ocean_harbour_gate,
    "ocean_mail_boat": ocean_mail_boat,
    "ocean_baggage_carousel": ocean_baggage_carousel,
    "tidal_jellyfish_crown": tidal_jellyfish_crown,
    "tidal_shipwreck": tidal_shipwreck,
    "tidal_curio_gallery": tidal_curio_gallery,
}


if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
    for name in wanted:
        BUILDERS[name]()
