"""Tidal Observatory hero kit: reef, fish, mezzanine, liner, submersible,
showcase cabinets, dome ribs and tank moldings.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
    --python-exit-code 1 --python scripts/blender/hero_tidal_reef.py [-- tidal_fish_kit ...]

Everything is authored in Godot metres (+Y up, -Z north); Kit.build()
converts to Blender axes and the Y-up glTF exporter converts back, so the
numbers below are the numbers the map scripts see.

Two kits carry data in TEXCOORD_0.u (Blender writes v flipped, so only u
is used and never depends on the importer's V convention):
  tidal_fish_kit   u = species*4 + kind + 0.9*weight
                   kind 0 body, 1 tail/median fin, 2 paired fin;
                   weight 0 at the fin root .. 1 at the fin tip.
  tidal_coral_kit  u = part + 0.98*t
                   part 0 rock, 1 coral body, 2 glowing tip;
                   t 0 at the holdfast .. 1 at the farthest tip.
reef_school.gd decodes those to recolour the shared reef_garden batch and
to collapse two of the three overlaid fish species per instance.
"""
from math import cos, sin, pi, tau, sqrt, atan2, acos
from pathlib import Path
import random
import sys

import bpy
from mathutils import Vector as V, noise
from mathutils.geometry import tessellate_polygon

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/rebuild"
UP = V((0, 1, 0))
X = V((1, 0, 0))
Z = V((0, 0, 1))


# ------------------------------------------------------------- materials

def _linear(channel):
    value = channel / 255
    return value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def finish(name, rgb, metal=0.0, rough=0.5, glow=0.0, alpha=1.0, double=False):
    color = (*map(_linear, bytes.fromhex(rgb)), 1.0)
    result = bpy.data.materials.new(name)
    result.diffuse_color = color
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Emission Color"].default_value = color
    shader.inputs["Emission Strength"].default_value = glow
    result.use_backface_culling = not double
    if alpha < 1.0:
        shader.inputs["Alpha"].default_value = alpha
        try:
            result.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            result.blend_method = "BLEND"
    return result


# ---------------------------------------------------------------- helpers

def ortho(w):
    w = V(w).normalized()
    a = UP if abs(w.y) < 0.9 else X
    u = a.cross(w).normalized()
    return u, w.cross(u), w


def bez(a, b, c, d, n):
    a, b, c, d = V(a), V(b), V(c), V(d)
    return [a * (1 - t) ** 3 + b * 3 * t * (1 - t) ** 2 + c * 3 * t * t * (1 - t) + d * t ** 3
            for t in (i / (n - 1) for i in range(n))]


def taper(a, b, n, power=1.0):
    return [a + (b - a) * (i / (n - 1)) ** power for i in range(n)]


def smooth(a, b, x):
    x = max(0.0, min(1.0, (x - a) / (b - a)))
    return x * x * (3 - 2 * x)


def rot_y(p, a):
    p = V(p)
    return V((p.x * cos(a) + p.z * sin(a), p.y, -p.x * sin(a) + p.z * cos(a)))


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
    """One mesh in Godot coordinates with per-face material, smoothing and
    an optional per-vertex u code (see module docstring)."""

    def __init__(self):
        self.v, self.u, self.f, self.m, self.sm, self.mats = [], [], [], [], [], []
        self.code = 0.0          # u written for vertices added from now on
        self.code_fn = None      # optional callable(point) -> u, overrides code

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

    def poly(self, pts, faces, mat, smooth=True, closed=False, codes=None):
        base = len(self.v)
        for i, p in enumerate(pts):
            p = V(p)
            self.v.append(p)
            if codes is not None:
                self.u.append(codes[i])
            elif self.code_fn is not None:
                self.u.append(self.code_fn(p))
            else:
                self.u.append(self.code)
        start = len(self.f)
        for i, face in enumerate(faces):
            self.f.append(tuple(base + j for j in face))
            self.m.append(mat)
            self.sm.append(smooth[i] if isinstance(smooth, list) else smooth)
        if closed:
            self._orient(start)

    def rings(self, rings, mat, smooth=True, loop=False, cap0=False, cap1=False, codes=None):
        pts, faces, sm, idx, cd = [], [], [], [], []
        for n, r in enumerate(rings):
            idx.append(list(range(len(pts), len(pts) + len(r))))
            pts.extend(r)
            if codes is not None:
                cd.extend([codes[n]] * len(r))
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
        for flag, ring, first, code in ((cap0, rings[0], True, codes[0] if codes else None),
                                        (cap1, rings[-1], False, codes[-1] if codes else None)):
            if not flag or len(ring) < 3:
                continue
            base = len(pts)
            pts.extend(ring)
            pts.append(sum(ring, V()) / len(ring))
            if codes is not None:
                cd.extend([code] * (len(ring) + 1))
            c = len(pts) - 1
            n = len(ring)
            for j in range(n):
                k = (j + 1) % n
                faces.append((c, base + k, base + j) if first else (c, base + j, base + k))
                sm.append(False)
        closed = loop or ((cap0 or len(rings[0]) == 1) and (cap1 or len(rings[-1]) == 1))
        self.poly(pts, faces, mat, sm, closed, cd if codes is not None else None)

    def tube(self, path, radii, mat, sides=8, caps=True, smooth=True, twist=0.0, codes=None, flat=1.0):
        """Swept tube. flat < 1 squashes the section along the second frame axis."""
        path = [V(p) for p in path]
        if isinstance(radii, (int, float)):
            radii = [radii] * len(path)
        tangents = [(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized() for i in range(len(path))]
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
            rings.append([p + r * (cos(ph + tau * j / sides) * u + flat * sin(ph + tau * j / sides) * v)
                          for j in range(sides)])
        self.rings(rings, mat, smooth, cap0=caps, cap1=caps, codes=codes)

    def loop(self, path, r, mat, sides=6, smooth=True, flat=1.0):
        """Closed tube through a closed polyline."""
        path = [V(p) for p in path]
        n = len(path)
        c = sum(path, V()) / n
        rings = []
        for i, p in enumerate(path):
            t = (path[(i + 1) % n] - path[i - 1]).normalized()
            out = p - c
            out = (out - t * out.dot(t)).normalized()
            side = t.cross(out)
            rings.append([p + r * (cos(tau * j / sides) * out + flat * sin(tau * j / sides) * side)
                          for j in range(sides)])
        self.rings(rings, mat, smooth, loop=True)

    def lathe(self, center, profile, mat, seg=24, axis=UP, smooth=True, loop=False, cap0=False, cap1=False,
              phase=0.0, arc=None, wobble=None):
        """Revolve (radius, height). arc=(a0,a1) makes an open sector."""
        c = V(center)
        u, v, w = ortho(axis)
        rings = []
        for r, h in profile:
            if r < 1e-6:
                rings.append([c + w * h])
                continue
            ring = []
            count = seg if arc is None else seg + 1
            for j in range(count):
                a = phase + (tau * j / seg if arc is None else arc[0] + (arc[1] - arc[0]) * j / seg)
                rr = r * (1 + (wobble(a, h) if wobble else 0.0))
                ring.append(c + w * h + rr * (cos(a) * u + sin(a) * v))
            rings.append(ring)
        if arc is None:
            self.rings(rings, mat, smooth, loop, cap0, cap1)
            return
        # Open sector: build a sheet between rows (no wrap-around faces).
        self.sheet(rings, mat, smooth)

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

    def rbox(self, c, size, mat, bevel=0.03, axes=None, seg=3):
        """Rounded (bevelled) box: a superellipsoid-free chamfered solid."""
        c = V(c)
        ux, uy, uz = axes or (X, UP, Z)
        hx, hy, hz = (s / 2 for s in size)
        b = min(bevel, hx * 0.9, hy * 0.9, hz * 0.9)
        rings = []
        # (height, outward growth) rows: bottom bevel up, then top bevel.
        rows = [(-hy + b - b * cos(pi / 2 * i / seg), b * sin(pi / 2 * i / seg)) for i in range(seg + 1)] + \
               [(hy - b + b * sin(pi / 2 * i / seg), b * cos(pi / 2 * i / seg)) for i in range(seg + 1)]
        for y, grow in rows:
            ring = []
            for q in range(4):
                sx = 1 if q in (0, 3) else -1
                sz = 1 if q in (0, 1) else -1
                a0 = q * pi / 2
                for j in range(seg + 1):
                    a = a0 + (pi / 2) * j / seg
                    ring.append(c + ux * (sx * (hx - b) + grow * cos(a)) + uy * y + uz * (sz * (hz - b) + grow * sin(a)))
            rings.append(ring)
        self.rings(rings, mat, True, cap0=True, cap1=True)

    def bar(self, a, b, w, h, mat, up=None, rounded=0.0):
        a, b = V(a), V(b)
        d = b - a
        fwd = d.normalized()
        ref = V(up) if up is not None else (UP if abs(fwd.y) < 0.95 else X)
        side = fwd.cross(ref).normalized()
        top = side.cross(fwd)
        if rounded > 0:
            self.rbox((a + b) / 2, (w, h, d.length), mat, rounded, (side, top, fwd), 2)
        else:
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

    def blob(self, c, r, mat, level=1, rough=0.22, freq=2.3, seed=0.0, squash=(1, 1, 1), floor=None):
        verts, faces = icosphere(level)
        c = V(c)
        off = V((seed * 1.7, seed * 0.9, seed * 2.3))
        pts = []
        for n in verts:
            k = 1 + rough * noise.noise(n * freq + off)
            p = c + V((n.x * squash[0], n.y * squash[1], n.z * squash[2])) * r * k
            if floor is not None:
                p.y = max(p.y, floor)
            pts.append(p)
        self.poly(pts, faces, mat, True, True)

    def sheet(self, grid, mat, smooth=True):
        pts, faces = [], []
        cols = len(grid[0])
        for row in grid:
            pts.extend(row)
        for i in range(len(grid) - 1):
            for j in range(cols - 1):
                a = i * cols + j
                faces.append((a, a + 1, a + cols + 1, a + cols))
        self.poly(pts, faces, mat, smooth)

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

    def scallop(self, root, out, normal, length, spread, ribs, mat, rows=4, depth=0.07, cup=0.16):
        """Fluted fan shell; root is the hinge, out runs to the scalloped lip."""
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

    def shell_solid(self, root, out, normal, length, spread, ribs, mat, thick=0.03, cup=0.25):
        """A closed, bevelled scallop button: two fluted sheets joined at the lip."""
        out = V(out).normalized()
        n = V(normal)
        n = (n - out * n.dot(out)).normalized()
        side = out.cross(n)
        root = V(root)
        cols = ribs * 2 + 1
        rows = 4
        top, bottom = [], []
        for i in range(1, rows + 1):
            t = i / rows
            rt, rb = [], []
            for j in range(cols):
                phi = -spread + 2 * spread * j / (cols - 1)
                lip = length * (1 - 0.12 * (phi / spread) ** 2) * (1 + 0.04 * (j % 2))
                flute = 0.35 * thick * (1.0 if j % 2 else -0.5) * t
                dome = cup * length * sin(pi * min(1.0, t * 0.95)) * cos(phi * 0.9) * 0.5
                base = root + (cos(phi) * out + sin(phi) * side) * lip * t
                rt.append(base + n * (thick * (1 - t * 0.8) + dome + flute))
                rb.append(base - n * thick * (1 - t * 0.8) * 0.6)
            top.append(rt)
            bottom.append(rb)
        pts = [root + n * thick, root - n * thick * 0.6]
        faces = []
        for grid, apex, flip in ((top, 0, False), (bottom, 1, True)):
            start = len(pts)
            for row in grid:
                pts.extend(row)
            for j in range(cols - 1):
                f = (apex, start + j, start + j + 1)
                faces.append(tuple(reversed(f)) if flip else f)
            for i in range(rows - 1):
                for j in range(cols - 1):
                    a = start + i * cols + j
                    f = (a, a + cols, a + cols + 1, a + 1)
                    faces.append(tuple(reversed(f)) if flip else f)
        # Lip and hinge walls.
        ta = 2 + (rows - 1) * cols
        ba = 2 + rows * cols + (rows - 1) * cols
        for j in range(cols - 1):
            faces.append((ta + j, ba + j, ba + j + 1, ta + j + 1))
        for i in range(rows):
            for jj, flip in ((0, True), (cols - 1, False)):
                t0 = 2 + i * cols + jj
                b0 = 2 + rows * cols + i * cols + jj
                if i == 0:
                    f = (0, 1, b0, t0)
                else:
                    f = (t0 - cols, b0 - cols, b0, t0)
                faces.append(tuple(reversed(f)) if flip else f)
        self.poly(pts, faces, mat, True, True)

    def absorb(self, other, xf, mats):
        """Append another kit, transforming points with xf and remapping materials."""
        base = len(self.v)
        self.v.extend(xf(p) for p in other.v)
        self.u.extend(other.u)
        self.f.extend(tuple(base + j for j in f) for f in other.f)
        self.m.extend(mats[m] for m in other.m)
        self.sm.extend(other.sm)

    def build(self, name, uv=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([V((p.x, -p.z, p.y)) for p in self.v], [], self.f)
        for m in self.mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", self.m)
        mesh.polygons.foreach_set("use_smooth", self.sm)
        if uv:
            layer = mesh.uv_layers.new(name="Code")
            loops = [0.0] * (len(mesh.loops) * 2)
            for li, loop in enumerate(mesh.loops):
                loops[li * 2] = self.u[loop.vertex_index]
                loops[li * 2 + 1] = 0.5
            layer.data.foreach_set("uv", loops)
        mesh.update()
        mesh.validate(clean_customdata=False)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def report(obj):
    data = obj.data
    data.calc_loop_triangles()
    godot = [V((v.co.x, v.co.z, -v.co.y)) for v in data.vertices]
    low = tuple(round(min(p[i] for p in godot), 3) for i in range(3))
    high = tuple(round(max(p[i] for p in godot), 3) for i in range(3))
    return len(data.loop_triangles), low, high


def export(objs, filename, bounds_low, bounds_high, budget, uv=False):
    """Bounds and triangle budget are asserted per file before writing."""
    if not isinstance(objs, (list, tuple)):
        objs = [objs]
    bpy.context.view_layer.update()
    total = 0
    lows, highs = [], []
    for obj in objs:
        tris, low, high = report(obj)
        total += tris
        lows.append(low)
        highs.append(high)
        print(f"HERO {filename}/{obj.name}: {tris} tris, {len(obj.data.materials)} materials, "
              f"low {low}, high {high}", flush=True)
        assert all(low[i] >= bounds_low[i] - 1e-4 for i in range(3)), (filename, obj.name, low, bounds_low)
        assert all(high[i] <= bounds_high[i] + 1e-4 for i in range(3)), (filename, obj.name, high, bounds_high)
    assert total <= budget, f"{filename} over budget {total} > {budget}"
    OUT.mkdir(parents=True, exist_ok=True)
    out_path = OUT / filename
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format='GLB', export_yup=True,
                              use_selection=True, export_materials='EXPORT', export_normals=True,
                              export_texcoords=uv, export_animations=False, export_cameras=False,
                              export_lights=False, export_apply=False)
    assert out_path.exists() and out_path.stat().st_size > 1024, out_path
    print(f"HERO wrote {out_path} ({out_path.stat().st_size} bytes, {total} tris)", flush=True)


# ------------------------------------------------------------ reef fish
# Local +X runs from the tail fork to the nose, as reef_school.gd expects.
# The school's swept test box is x -0.581..0.424, |y| <= 0.247, |z| <= 0.24
# and the shader adds up to 0.094 m of pectoral paddle, so every paired
# fin tip stays inside |z| <= 0.14 and every body/median part inside 0.11.

# Species index matches INSTANCE_CUSTOM.x in reef_school.gd's SKIN shader:
# 0 clownfish, 1 blue tang, 2 butterflyfish.


def _fish_body(k, sp, rib_n, seg):
    """Body of revolution with species-specific half-height and half-width."""
    if sp == 0:      # clownfish: plump, rounded snout
        nose, stock = 0.40, -0.31

        def h(x):
            t = (x - stock) / (nose - stock)
            return 0.040 + 0.150 * sin(pi * min(1.0, t * 0.98)) ** 0.62 * (1 - 0.15 * t * t)

        def w(x):
            t = (x - stock) / (nose - stock)
            return 0.024 + 0.078 * sin(pi * t) ** 0.7

        def yc(x):
            return -0.006 * (x - 0.1)
    elif sp == 1:    # blue tang: deep oval, compressed
        nose, stock = 0.41, -0.30

        def h(x):
            t = (x - stock) / (nose - stock)
            return 0.034 + 0.172 * sin(pi * min(1.0, t)) ** 0.55 * (1 - 0.3 * max(0.0, t - 0.7))

        def w(x):
            t = (x - stock) / (nose - stock)
            return 0.018 + 0.056 * sin(pi * t) ** 0.8

        def yc(x):
            return 0.012 - 0.02 * max(0.0, x - 0.25)
    else:            # butterflyfish: tall disc with a small pointed snout
        nose, stock = 0.42, -0.27

        def h(x):
            t = (x - stock) / (nose - stock)
            disc = 0.035 + 0.185 * sin(pi * min(1.0, t * 1.12)) ** 0.5
            snout = smooth(0.78, 1.0, t)
            return disc * (1 - snout) + (0.022 + 0.03 * (1 - t) * 4) * snout

        def w(x):
            t = (x - stock) / (nose - stock)
            return 0.014 + 0.046 * sin(pi * t) ** 0.85

        def yc(x):
            t = (x - stock) / (nose - stock)
            return 0.01 - 0.03 * smooth(0.75, 1.0, t)
    xs = [stock + (nose - stock) * (1 - cos(pi * i / (rib_n - 1))) / 2 for i in range(rib_n)]
    rings = []
    for i, x in enumerate(xs):
        if i == rib_n - 1:
            rings.append([V((x, yc(x), 0))])
            continue
        hh, ww, c = h(x), w(x), yc(x)
        ring = []
        for j in range(seg):
            a = tau * j / seg
            ca, sa = cos(a), sin(a)
            # Fuller flanks, a keeled back and a slightly flatter belly.
            yy = c + hh * (abs(ca) ** 0.85) * (1 if ca >= 0 else -0.96)
            zz = ww * (abs(sa) ** 0.8) * (1 if sa >= 0 else -1)
            ring.append(V((x, yy, zz)))
        rings.append(ring)
    k.code = sp * 4 + 0.0
    k.rings(rings, k.body, True, cap0=True)
    return stock, nose, h, w, yc


def _fin(k, sp, kind, root_pts, tip_pts, rows, wave=0.010, fold=0.0, side_z=0.0):
    """Curved fin membrane between a root line and an outline. Ray ridges
    alternate in z; fold bends the whole membrane sideways towards the tip."""
    n = len(root_pts)
    grid, codes = [], []
    for i in range(rows + 1):
        t = i / rows
        row = []
        for j in range(n):
            p = root_pts[j].lerp(tip_pts[j], t)
            ridge = wave * t * (1 if j % 2 else -1) * 0.5
            p = p + Z * (ridge + fold * t * t + side_z)
            # Fin rays curl inward near the swept-box ceiling and floor.
            if abs(p.y) > 0.2:
                p.y = (0.2 + 0.044 * (1 - 1 / (1 + (abs(p.y) - 0.2) / 0.044))) * (1 if p.y > 0 else -1)
            row.append(p)
        grid.append(row)
    pts = [p for row in grid for p in row]
    cds = [sp * 4 + kind + 0.9 * (i / rows) for i in range(rows + 1) for _ in range(n)]
    faces = []
    for i in range(rows):
        for j in range(n - 1):
            a = i * n + j
            faces.append((a, a + 1, a + n + 1, a + n))
    k.poly(pts, faces, k.fin, True, False, cds)


def _arc(a, b, bulge, n, normal=UP):
    a, b = V(a), V(b)
    out = []
    for i in range(n):
        t = i / (n - 1)
        out.append(a.lerp(b, t) + V(normal) * bulge * sin(pi * t))
    return out


def _fish_species(k, sp, low):
    rib_n, seg = (9, 10) if low else (15, 16)
    stock, nose, h, w, yc = _fish_body(k, sp, rib_n, seg)
    fr = 4 if low else 6
    fn = 5 if low else 9

    def top(x, inset=0.004):
        return V((x, yc(x) + h(x) - inset, 0))

    def bottom(x, inset=0.004):
        return V((x, yc(x) - h(x) * 0.96 + inset, 0))

    if sp == 0:
        # Rounded spiny + soft dorsal with a notch, rounded anal and tail.
        xs = [0.16 - 0.40 * i / (fn - 1) for i in range(fn)]
        roots = [top(x) for x in xs]
        tips = [top(x) + UP * (0.040 + 0.034 * sin(pi * i / (fn - 1)) - 0.02 * (abs(i - fn * 0.45) < 1))
                for i, x in enumerate(xs)]
        _fin(k, sp, 1, roots, tips, fr)
        xs = [0.02 - 0.24 * i / (fn - 1) for i in range(fn)]
        _fin(k, sp, 1, [bottom(x) for x in xs],
             [bottom(x) - UP * (0.02 + 0.05 * sin(pi * i / (fn - 1))) for i, x in enumerate(xs)], fr)
        # Rounded caudal fan.
        n = fn + 2
        roots = [V((stock + 0.012, yc(stock) + h(stock) * (1 - 2 * i / (n - 1)) * 0.95, 0)) for i in range(n)]
        tips = []
        for i in range(n):
            a = pi * (0.5 - i / (n - 1)) * 0.86
            tips.append(V((stock - 0.20 * cos(a * 0.8) - 0.03, yc(stock) + 0.165 * sin(a), 0)))
        _fin(k, sp, 1, roots, tips, fr, wave=0.012)
        pect = ((0.13, -0.035), (-0.02, -0.075), 0.125)
    elif sp == 1:
        # Long continuous dorsal and anal fins, lunate tail with long lobes.
        xs = [0.26 - 0.54 * i / (fn - 1) for i in range(fn)]
        _fin(k, sp, 1, [top(x) for x in xs],
             [top(x) + UP * (0.018 + 0.03 * sin(pi * min(1.0, i / (fn - 1) * 1.1))) for i, x in enumerate(xs)], fr)
        xs = [0.10 - 0.38 * i / (fn - 1) for i in range(fn)]
        _fin(k, sp, 1, [bottom(x) for x in xs],
             [bottom(x) - UP * (0.016 + 0.03 * sin(pi * min(1.0, i / (fn - 1) * 1.1))) for i, x in enumerate(xs)], fr)
        n = fn + 2
        roots = [V((stock + 0.01, yc(stock) + h(stock) * (1 - 2 * i / (n - 1)), 0)) for i in range(n)]
        tips = []
        for i in range(n):
            s = 1 - 2 * i / (n - 1)
            lobe = abs(s) ** 1.6
            tips.append(V((stock - 0.17 - 0.105 * lobe, yc(stock) + 0.205 * s, 0)))
        _fin(k, sp, 1, roots, tips, fr, wave=0.008)
        pect = ((0.14, -0.02), (0.0, -0.05), 0.12)
    else:
        # Tall sail dorsal, deep anal fin and a squared fan tail.
        xs = [0.18 - 0.44 * i / (fn - 1) for i in range(fn)]
        _fin(k, sp, 1, [top(x) for x in xs],
             [V((x - 0.03 * i / (fn - 1), min(0.243, top(x).y + 0.012 + 0.055 * sin(pi * min(1.0, 0.25 + i / (fn - 1)))), 0))
              for i, x in enumerate(xs)], fr)
        xs = [0.06 - 0.32 * i / (fn - 1) for i in range(fn)]
        _fin(k, sp, 1, [bottom(x) for x in xs],
             [V((x - 0.03 * i / (fn - 1), max(-0.243, bottom(x).y - 0.012 - 0.05 * sin(pi * min(1.0, 0.25 + i / (fn - 1)))), 0))
              for i, x in enumerate(xs)], fr)
        n = fn
        roots = [V((stock + 0.01, yc(stock) + h(stock) * (1 - 2 * i / (n - 1)), 0)) for i in range(n)]
        tips = [V((stock - 0.20 + 0.015 * abs(1 - 2 * i / (n - 1)), yc(stock) + 0.12 * (1 - 2 * i / (n - 1)), 0))
                for i in range(n)]
        _fin(k, sp, 1, roots, tips, fr, wave=0.006)
        pect = ((0.12, -0.03), (0.0, -0.065), 0.11)
    # Paired pectoral and pelvic fins (kind 2), cupped and swept back.
    (rx, ry), (tx, ty), reach = pect
    for s in (-1, 1):
        base_w = w(rx)
        roots = [V((rx + 0.03 - 0.06 * i / (fn - 1), ry + 0.035 * (1 - 2 * i / (fn - 1)), s * base_w * 0.92))
                 for i in range(fn)]
        tips = []
        for i in range(fn):
            q = 1 - 2 * i / (fn - 1)
            tips.append(V((tx - 0.035 * (1 - abs(q)), ty + 0.04 * q, s * min(0.138, reach))))
        _fin(k, sp, 2, roots, tips, fr, wave=0.004, fold=-s * 0.01)
        # Pelvic fin, small and low.
        px = 0.07 if sp else 0.09
        roots = [V((px - 0.05 * i / 3, yc(px) - h(px) * 0.85, s * 0.012)) for i in range(4)]
        tips = [V((px - 0.08 - 0.02 * i / 3, yc(px) - h(px) * 0.85 - 0.045 + 0.012 * i / 3, s * 0.05)) for i in range(4)]
        _fin(k, sp, 2, roots, tips, 3, wave=0.0)
        # Domed eye (kind 3), slightly proud of the flank.
        ex = nose - (0.11 if sp == 0 else 0.10 if sp == 1 else 0.13)
        ey = yc(ex) + h(ex) * 0.32
        ez = w(ex) * 0.86
        k.code = sp * 4 + 3.0
        k.ellipsoid(V((ex, ey, s * ez)), (0.024, 0.024, 0.014), k.eye, 8 if low else 10, 5 if low else 6)
        k.code = sp * 4 + 0.0
    if sp == 1:
        # Scalpel spine on the tail stock, a raised scute.
        for s in (-1, 1):
            k.code = sp * 4 + 0.6
            k.ellipsoid(V((stock + 0.05, yc(stock + 0.05), s * (w(stock + 0.05) + 0.004))), (0.028, 0.008, 0.006),
                        k.body, 6, 4)
    k.code = sp * 4 + 0.0


def tidal_fish_kit():
    """Three overlaid reef species in one mesh per detail level."""
    reset()
    objs = []
    for low in (False, True):
        k = Kit()
        k.body = k.mat(finish("FishBody", "ff8a3c", 0, 0.4))
        k.fin = k.mat(finish("FishFin", "ffd27a", 0, 0.4, double=True))
        k.eye = k.mat(finish("FishEye", "0a1430", 0, 0.1))
        for sp in range(3):
            _fish_species(k, sp, low)
        obj = k.build("ReefFishTrioLow" if low else "ReefFishTrio", uv=True)
        for p in k.v:
            assert -0.58 <= p.x <= 0.424 and abs(p.y) <= 0.247, ("fish outside swept box", tuple(p))
        for p, code in zip(k.v, k.u):
            kind = int(code + 1e-4) % 4
            assert abs(p.z) <= (0.14 if kind == 2 else 0.11), ("fish too wide", tuple(p), code)
        objs.append(obj)
    export(objs, "tidal_fish_kit.glb", (-0.581, -0.247, -0.14), (0.424, 0.247, 0.14), 12000, uv=True)


# ------------------------------------------------------------ reef coral
# Each piece is its own node, holdfast at the origin, standing on +Y.
# Materials make the kit usable directly (wells, liner) and the u code
# lets reef_school.gd repaint it inside its single reef_garden batch.

def _grad(height, part=1):
    return lambda p: part + 0.98 * max(0.0, min(1.0, p.y / height))


def _branch(k, rng, start, direction, length, radius, depth, tips, height, sides):
    d = V(direction).normalized()
    pts = [V(start)]
    for i in range(1, 6):
        bend = V((rng.uniform(-0.12, 0.12), 0.05, rng.uniform(-0.12, 0.12)))
        d = (d + bend * 0.35 + UP * 0.08).normalized()
        pts.append(pts[-1] + d * length / 5)
    radii = taper(radius, radius * 0.62, len(pts))
    k.code_fn = _grad(height)
    k.tube(pts, radii, k.body_mat, sides, caps=False)
    end = pts[-1]
    if depth == 0:
        k.code_fn = lambda p: 2 + 0.98 * max(0.0, min(1.0, p.y / height))
        k.ellipsoid(end, (radius * 0.75, radius * 1.25, radius * 0.75), k.tip_mat, sides, 4,
                    axes=ortho(d)[0:1] + (d,) + (ortho(d)[1],))
        tips.append(end)
        return
    for j in range(2 if depth > 1 else rng.choice((2, 3))):
        a = rng.uniform(0, tau)
        child = (d * 0.75 + V((cos(a), 0.0, sin(a))) * 0.55).normalized()
        child.y = max(child.y, 0.25)
        _branch(k, rng, end - d * 0.01, child, length * rng.uniform(0.62, 0.78), radius * 0.66,
                depth - 1, tips, height, sides)


def coral_staghorn(k, low):
    rng = random.Random(311)
    tips = []
    for i in range(5 if low else 7):
        a = tau * i / (5 if low else 7) + rng.uniform(-0.2, 0.2)
        d = V((cos(a) * 0.55, 1.0, sin(a) * 0.55))
        _branch(k, rng, V((cos(a) * 0.04, 0, sin(a) * 0.04)), d, rng.uniform(0.26, 0.34), 0.034, 2, tips, 0.95,
                5 if low else 6)
    k.code_fn = None


def coral_brain(k, low):
    verts, faces = icosphere(3 if low else 4)
    pts, codes = [], []
    for n in verts:
        if n.y < -0.25:
            n = V((n.x, -0.25, n.z))
        # Meandering grooves: ridged noise along the dome.
        q = n * 6.0
        groove = abs(noise.noise(q) + 0.5 * noise.noise(q * 2.1 + V((3, 1, 2))))
        ridge = 1.0 - min(1.0, groove * 3.2)
        r = 0.36 * (1 + 0.11 * ridge - 0.06)
        p = V((n.x * r, max(0.0, (n.y + 0.25)) * 0.33 + 0.0, n.z * r))
        pts.append(p)
        codes.append(1 + 0.98 * min(1.0, 0.15 + 0.85 * ridge * (0.4 + 0.6 * max(0.0, n.y))))
    k.poly(pts, faces, k.body_mat, True, True, codes)


def coral_fan(k, low):
    """Gorgonian sea fan: a curved lattice of tapering branches."""
    rng = random.Random(977)
    H, W = 0.95, 0.85
    segs = []

    def grow(p, d, length, r, depth):
        q = p + d * length
        segs.append((p, q, r))
        if depth == 0:
            return
        for s in (-1, 1):
            a = s * rng.uniform(0.28, 0.55)
            nd = V((d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a), 0)).normalized()
            grow(q, nd, length * rng.uniform(0.68, 0.82), r * 0.72, depth - 1)
    grow(V((0, 0, 0)), V((0, 1, 0)), 0.22, 0.03, 4 if low else 5)
    sides = 4 if low else 5
    for p, q, r in segs:
        def bow(v):
            # Curve the fan into a shallow cup and keep it inside its width.
            return V((max(-W / 2, min(W / 2, v.x)), min(H, v.y), 0.10 * (v.x / (W / 2)) ** 2 - 0.03 * v.y))
        a, b = bow(p), bow(q)
        if (b - a).length < 1e-3:
            continue
        k.code_fn = _grad(H)
        k.tube([a, (a + b) / 2, b], [r, r * 0.9, r * 0.82], k.body_mat, sides, caps=True)
    # Cross-links make the lattice read as a fan, not a bush.
    ends = [V((max(-W / 2, min(W / 2, q.x)), min(H, q.y), 0.10 * (q.x / (W / 2)) ** 2 - 0.03 * q.y))
            for _, q, _ in segs]
    for i in range(0, len(ends) - 1, 2):
        a, b = ends[i], ends[i + 1]
        if 0.04 < (a - b).length < 0.22:
            k.code_fn = lambda p: 2 + 0.98 * max(0.0, min(1.0, p.y / H))
            k.tube([a, b], 0.008, k.tip_mat, 4, caps=False)
    k.code_fn = None


def coral_anemone(k, low):
    rng = random.Random(4411)
    k.code_fn = _grad(0.42)
    k.lathe(V(), [(0.0, 0.0), (0.13, 0.0), (0.12, 0.06), (0.105, 0.16), (0.12, 0.2), (0.15, 0.22), (0.0, 0.215)],
            k.body_mat, 12 if low else 18)
    count = 22 if low else 40
    for i in range(count):
        a = i * 2.39996
        rr = 0.03 + 0.11 * sqrt((i + 0.5) / count)
        base = V((cos(a) * rr, 0.215, sin(a) * rr))
        out = V((cos(a), 0, sin(a)))
        L = rng.uniform(0.16, 0.24)
        pts = [base + out * (L * 0.55 * t * t + 0.02 * sin(6 * t + i)) + UP * (L * sin(t * 1.25)) for t in
               (q / 5 for q in range(6))]
        k.code_fn = lambda p: 1 + 0.98 * max(0.0, min(1.0, (p.y - 0.18) / 0.26))
        k.tube(pts, taper(0.016, 0.007, 6), k.body_mat, 4 if low else 5, caps=False)
        k.code_fn = lambda p: 2.9
        k.ellipsoid(pts[-1], (0.012, 0.012, 0.012), k.tip_mat, 5, 3)
    k.code_fn = None


def coral_sponge(k, low):
    rng = random.Random(55)
    seg = 10 if low else 16
    for i, (x, z, h, r) in enumerate(((0, 0, 0.62, 0.11), (0.15, 0.08, 0.44, 0.085), (-0.12, 0.11, 0.36, 0.075),
                                      (0.04, -0.15, 0.50, 0.09), (-0.16, -0.08, 0.28, 0.07))):
        lean = V((x, 0, z)) * 0.5
        prof = [(r * 0.8, 0.0), (r * 1.05, h * 0.25), (r * 1.0, h * 0.7), (r * 1.25, h), (r * 1.05, h * 1.03),
                (r * 0.82, h * 0.98), (r * 0.78, h * 0.5)]
        k.code_fn = _grad(0.66)
        base = V((x, 0, z))
        rings = []
        codes = []
        for rad, hh in prof:
            c = base + lean * (hh / h) * 0.3
            rings.append([c + V((cos(tau * j / seg) * rad * (1 + 0.06 * sin(5 * j * tau / seg + i)), hh,
                                 sin(tau * j / seg) * rad)) for j in range(seg)])
            codes.append(2.6 if hh >= h * 0.97 else 1 + 0.98 * min(1.0, hh / 0.66))
        k.code_fn = None
        k.rings(rings, k.body_mat, True, cap0=True, codes=codes)
    k.code_fn = None


def coral_table(k, low):
    """Layered plate (table) coral on a short trunk."""
    seg = 14 if low else 24
    k.code_fn = _grad(0.5)
    k.tube([V((0, 0, 0)), V((0.02, 0.18, 0)), V((0.0, 0.3, 0.02))], [0.07, 0.05, 0.045], k.body_mat, 8)
    for i, (y, r) in enumerate(((0.30, 0.42), (0.40, 0.28), (0.47, 0.16))):
        wob = lambda a, h, i=i: 0.10 * sin(5 * a + i) + 0.05 * sin(11 * a)
        prof = [(0.0, y + 0.03), (r * 0.6, y + 0.025), (r, y), (r * 1.02, y - 0.02), (r * 0.6, y - 0.012),
                (0.0, y - 0.01)]
        k.code_fn = lambda p, r=r: 1 + 0.98 * min(1.0, 0.35 + 0.65 * V((p.x, 0, p.z)).length / 0.42)
        k.lathe(V(), prof, k.body_mat, seg, wobble=wob)
    k.code_fn = None


def reef_rock(k, low, seed=0.0):
    k.code_fn = lambda p: 0 + 0.98 * max(0.0, min(1.0, (p.y + 0.55) / 0.7))
    k.blob(V((0, -0.2, 0)), 0.55, k.rock_mat, 2 if low else 3, 0.28, 2.2, seed, (1.0, 0.62, 0.86), floor=None)
    for i in range(4):
        a = tau * i / 4 + 0.6
        k.blob(V((cos(a) * 0.38, -0.12, sin(a) * 0.32)), 0.22, k.rock_mat, 1 if low else 2, 0.3, 3.1, seed + i,
               (1, 0.7, 1))
    k.code_fn = None


CORALS = (("Staghorn", coral_staghorn, "ff7a8e", "ffd1a6"), ("Brain", coral_brain, "c9b25a", "f4e48a"),
          ("SeaFan", coral_fan, "a45ee8", "ff9bf2"), ("Anemone", coral_anemone, "37c2b8", "ff86c8"),
          ("TubeSponge", coral_sponge, "ef8a3c", "ffcf6e"), ("TableCoral", coral_table, "56b6a0", "b4ffd8"))


def tidal_coral_kit():
    reset()
    objs = []
    for name, fn, body, tip in CORALS:
        for low in (False, True):
            k = Kit()
            k.rock_mat = k.mat(finish("ReefRock", "3b5a68", 0, 0.9))
            k.body_mat = k.mat(finish("Coral" + name, body, 0, 0.55, 0.15, double=True))
            k.tip_mat = k.mat(finish("CoralTip" + name, tip, 0, 0.4, 1.4))
            fn(k, low)
            objs.append(k.build(name + ("Low" if low else ""), uv=True))
    for low in (False, True):
        k = Kit()
        k.rock_mat = k.mat(finish("ReefRock", "3b5a68", 0, 0.9))
        reef_rock(k, low, 4.0)
        objs.append(k.build("ReefRock" + ("Low" if low else ""), uv=True))
    export(objs, "tidal_coral_kit.glb", (-0.95, -0.8, -0.95), (0.95, 1.0, 0.95), 90000, uv=True)


# ------------------------------------------------------- mezzanine bridge
# Origin: the jellyfish tank axis on the deck (layout.gd HUB = (0, -1.30)).
# Every part is above 3.4 m except nothing: the deck soffit is at 4.0 m,
# bracket scrolls bottom out at 3.43 m, stair soffits never drop below
# 3.95 m. The north landings meet the gallery at world z -10.12.

MEZ_A0, MEZ_A1 = 195.0, 345.0
MEZ_RI, MEZ_RO = 2.05, 3.35
MEZ_TOP = 4.40
GALLERY_Z = -10.12 + 1.30   # gallery front edge in hub-local z
GALLERY_Y = 6.44


def _polar(r, deg, y):
    a = deg * pi / 180
    return V((r * cos(a), y, r * sin(a)))


def _stair_path(side):
    start = _polar(2.70, MEZ_A0 if side < 0 else MEZ_A1, MEZ_TOP)
    end = V((side * 3.32, GALLERY_Y, GALLERY_Z + 0.55))
    return bez(start, start + V((side * 1.9, 0.0, -0.9)), end + V((side * 1.5, -0.5, 4.2)), end, 40)


def _chandelier(k, at, brass, gilt, pearl, glow, low):
    """Pearl-shell chandelier hanging from a gilt ceiling rose."""
    at = V(at)
    k.lathe(at, [(0.0, 0.0), (0.42, -0.02), (0.36, -0.12), (0.12, -0.2), (0.0, -0.22)], gilt, 24)
    chain = [at + V((0.03 * sin(i * 1.7), -0.22 - 0.16 * i, 0)) for i in range(12)]
    k.tube(chain, 0.035, brass, 6, caps=False)
    body = chain[-1]
    k.lathe(body, [(0.0, 0.1), (0.16, 0.05), (0.24, -0.15), (0.2, -0.5), (0.12, -0.75), (0.18, -0.95),
                   (0.06, -1.15), (0.0, -1.2)], brass, 20)
    k.ellipsoid(body + V((0, -1.33, 0)), (0.17, 0.2, 0.17), glow, 16, 10)
    for tier, (r, y, n, size) in enumerate(((0.95, -0.40, 12, 0.46), (0.62, -0.88, 9, 0.36))):
        c = body + V((0, y, 0))
        k.loop([c + V((r * cos(tau * i / 48), 0.03 * sin(i), r * sin(tau * i / 48))) for i in range(48)],
               0.035, gilt, 6)
        for i in range(n):
            a = tau * (i + 0.5 * tier) / n
            d = V((cos(a), 0, sin(a)))
            root = c + d * r
            # Shells hang with lips down and out, like a lit tulip.
            k.scallop(root, (d * 0.45 - UP).normalized(), d, size, 0.6, 5, pearl, rows=3, depth=0.03, cup=0.2)
            k.tube(bez(c + d * 0.12, c + d * r * 0.5 + UP * 0.22, root + UP * 0.25, root, 7),
                   taper(0.026, 0.018, 7), brass, 6, caps=True)
            drop = root + (d * 0.45 - UP).normalized() * size * 1.05
            k.ellipsoid(drop, (0.05, 0.065, 0.05), glow, 8, 5)
            if not low and tier == 0:
                k.tube([root + UP * 0.02, root + UP * 0.30], [0.03, 0.012], gilt, 5)
                k.ellipsoid(root + UP * 0.34, (0.045, 0.06, 0.045), glow, 8, 5)


def tidal_mezzanine_bridge():
    reset()
    k = Kit()
    brass = k.mat(finish("MezzanineBrass", "e2a24e", 0.92, 0.26))
    gilt = k.mat(finish("MezzanineGilt", "ffd48a", 0.95, 0.2))
    enamel = k.mat(finish("DeepTealEnamel", "15485e", 0.25, 0.35, double=True))
    deck = k.mat(finish("ParquetDeck", "6d3f35", 0.1, 0.45, double=True))
    ivory = k.mat(finish("IvoryFascia", "f4e6cf", 0.1, 0.4))
    pearl = k.mat(finish("PearlShell", "ffc2dc", 0.2, 0.25, 0.9, double=True))
    glow = k.mat(finish("PearlGlow", "fff1d6", 0.0, 0.3, 3.2))
    sea = k.mat(finish("SeaGlowStrip", "7ef4ff", 0.0, 0.3, 2.4))
    seg = 72
    # Kit.lathe measures angles from +Z towards +X; _polar from +X towards +Z.
    arc = ((90 - MEZ_A1) * pi / 180, (90 - MEZ_A0) * pi / 180)
    # Deck slab: a closed cross-section revolved over the rear arc.
    section = [(MEZ_RI, 4.02), (MEZ_RO - 0.25, 4.0), (MEZ_RO, 4.06), (MEZ_RO + 0.07, 4.16), (MEZ_RO + 0.07, 4.30),
               (MEZ_RO, MEZ_TOP), (MEZ_RI, MEZ_TOP), (MEZ_RI - 0.04, 4.32), (MEZ_RI - 0.04, 4.10)]
    k.lathe(V(), section + [section[0]], enamel, seg, arc=arc)
    k.lathe(V(), [(MEZ_RI + 0.02, MEZ_TOP + 0.01), (MEZ_RO - 0.02, MEZ_TOP + 0.01)], deck, seg, arc=arc)
    for r in (MEZ_RI + 0.18, (MEZ_RI + MEZ_RO) / 2, MEZ_RO - 0.18):
        k.tube([_polar(r, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 60, MEZ_TOP + 0.018) for i in range(61)],
               0.016, gilt, 5, flat=0.4)
    for r, y, g in ((MEZ_RO + 0.09, 4.30, 0.05), (MEZ_RO + 0.09, 4.14, 0.04), (MEZ_RI - 0.05, 4.30, 0.035)):
        k.tube([_polar(r, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, y) for i in range(73)], g, gilt, 8)
    k.tube([_polar(MEZ_RO - 0.12, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, 3.985) for i in range(73)], 0.03, sea, 6,
           flat=0.5)
    # Ivory frieze of pearl scallops on the fascia.
    n = 26
    for i in range(n):
        a = MEZ_A0 + (MEZ_A1 - MEZ_A0) * (i + 0.5) / n
        d = _polar(1, a, 0)
        root = _polar(MEZ_RO + 0.10, a, 4.03)
        k.scallop(root, UP, d, 0.24, 0.85, 5, pearl if i % 2 else ivory, rows=3, depth=0.02, cup=0.12)
    # Cantilevered scroll brackets from the tank's brass collar.
    for i in range(7):
        a = MEZ_A0 + 8 + (MEZ_A1 - MEZ_A0 - 16) * i / 6
        p = [_polar(1.86, a, 3.62), _polar(2.35, a, 3.50), _polar(2.95, a, 3.86), _polar(3.25, a, 3.99)]
        k.tube(bez(*p, 14), taper(0.085, 0.05, 14), brass, 8, flat=0.55)
        k.lathe(_polar(1.86, a, 3.62), [(0.0, -0.06), (0.11, -0.06), (0.12, 0.0), (0.11, 0.06), (0.0, 0.06)],
                gilt, 10, axis=_polar(1, a, 0))
        scroll = [_polar(2.45 + 0.13 * cos(t * 4.2), a, 3.70 + 0.13 * sin(t * 4.2) * (1 - t * 0.6)) for t in
                  (j / 12 for j in range(13))]
        k.tube(scroll, taper(0.04, 0.018, 13), gilt, 6)
        k.ellipsoid(_polar(2.7, a, 3.60), (0.05, 0.065, 0.05), glow, 8, 5)
    # Art-Deco balustrade: newels with pearl globes, sunburst panels, rail.
    newels = 11
    for i in range(newels):
        a = MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / (newels - 1)
        base = _polar(MEZ_RO - 0.06, a, MEZ_TOP)
        k.lathe(base, [(0.0, 0.0), (0.09, 0.0), (0.09, 0.08), (0.06, 0.12), (0.05, 0.85), (0.075, 0.9),
                       (0.075, 1.0), (0.05, 1.04), (0.0, 1.06)], brass, 12)
        k.lathe(base + UP * 1.06, [(0.0, 0.0), (0.045, 0.0), (0.03, 0.06), (0.0, 0.08)], gilt, 8)
        k.ellipsoid(base + UP * 1.2, (0.085, 0.1, 0.085), glow, 12, 7)
        if i == newels - 1:
            continue
        b = MEZ_A0 + (MEZ_A1 - MEZ_A0) * (i + 0.5) / (newels - 1)
        hub = _polar(MEZ_RO - 0.06, b, MEZ_TOP + 0.08)
        tang = _polar(1, b + 90, 0)
        half = 0.5 * (MEZ_RO - 0.06) * (MEZ_A1 - MEZ_A0) / (newels - 1) * pi / 180 - 0.1
        for j in range(9):
            ang = pi * (j + 0.5) / 9
            tip = hub + tang * cos(ang) * half + UP * sin(ang) * 0.72
            k.tube([hub, tip], [0.016, 0.01], gilt, 5)
        k.tube([hub + tang * half * cos(pi * q / 16) + UP * 0.72 * sin(pi * q / 16) for q in range(17)],
               0.018, brass, 6)
        k.lathe(hub, [(0.0, -0.02), (0.11, -0.02), (0.11, 0.02), (0.0, 0.04)], gilt, 12, axis=_polar(1, b, 0))
    for y, g in ((MEZ_TOP + 0.98, 0.05), (MEZ_TOP + 0.08, 0.03)):
        k.tube([_polar(MEZ_RO - 0.06, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, y) for i in range(73)], g, brass, 10)
    k.tube([_polar(MEZ_RI + 0.05, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, MEZ_TOP + 0.85) for i in range(73)],
           0.04, brass, 8)
    for i in range(19):
        a = MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 18
        b0 = _polar(MEZ_RI + 0.05, a, MEZ_TOP)
        k.tube([b0, b0 + UP * 0.85], [0.03, 0.022], brass, 6)
    # Suspension rods to the vault, with Deco collars.
    for i in range(5):
        a = MEZ_A0 + 15 + (MEZ_A1 - MEZ_A0 - 30) * i / 4
        b0 = _polar(MEZ_RO + 0.02, a, MEZ_TOP + 1.18)
        top = _polar(MEZ_RO + 0.02, a, 12.45)
        k.tube([b0, top], 0.032, brass, 8)
        for y in (5.9, 8.0, 10.2, 12.2):
            c = _polar(MEZ_RO + 0.02, a, y)
            k.lathe(c, [(0.0, -0.07), (0.06, -0.07), (0.085, 0.0), (0.06, 0.07), (0.0, 0.07)], gilt, 10)
    # Twin sweeping stairs up to the north gallery.
    for side in (-1, 1):
        path = _stair_path(side)
        tangents = [(path[min(i + 1, 39)] - path[max(i - 1, 0)]) for i in range(40)]
        width = 1.05
        outer_l, outer_r, rail_l, rail_r = [], [], [], []
        for i, p in enumerate(path):
            t = V((tangents[i].x, 0, tangents[i].z)).normalized()
            s = t.cross(UP)
            outer_l.append(p - s * width / 2)
            outer_r.append(p + s * width / 2)
            rail_l.append(p - s * width / 2 + UP * 0.95)
            rail_r.append(p + s * width / 2 + UP * 0.95)
        steps = 14
        for j in range(steps):
            i0 = int(j * 39 / steps)
            i1 = int((j + 1) * 39 / steps)
            p0, p1 = path[i0], path[i1]
            t = V((p1.x - p0.x, 0, p1.z - p0.z))
            run = t.length
            t.normalize()
            s = t.cross(UP)
            tread_y = p0.y + (p1.y - p0.y) * 0.5 + 0.02
            c = V(((p0.x + p1.x) / 2, tread_y, (p0.z + p1.z) / 2))
            k.rbox(c, (width - 0.06, 0.07, run + 0.04), deck, 0.02, (s, UP, t), 2)
            k.tube([c - s * (width / 2 - 0.05) + t * (run / 2) + UP * 0.04,
                    c + s * (width / 2 - 0.05) + t * (run / 2) + UP * 0.04], 0.018, gilt, 5)
        for edge in (outer_l, outer_r):
            k.tube([q - UP * 0.16 for q in edge], 0.10, enamel, 8, flat=1.8)
            k.tube([q - UP * 0.36 for q in edge], 0.05, gilt, 6)
        soffit = [path[i] - UP * 0.30 for i in range(40)]
        k.tube(soffit, 0.12, enamel, 8, flat=0.35)
        for rail in (rail_l, rail_r):
            k.tube(rail, 0.04, brass, 8)
            for i in range(2, 38, 3):
                k.tube([rail[i] - UP * 0.93, rail[i]], [0.025, 0.018], brass, 6)
            for i in range(0, 39, 6):
                k.ellipsoid(rail[i] + UP * 0.14, (0.06, 0.07, 0.06), glow, 8, 5)
                k.tube([rail[i], rail[i] + UP * 0.08], 0.03, gilt, 6)
        # Arched under-rib so the flight reads as a sweeping bridge.
        k.tube([path[i] - UP * (0.42 + 0.25 * sin(pi * i / 39)) for i in range(40)], 0.06, brass, 8)
        # Landing tongue onto the gallery.
        end = path[-1]
        k.rbox(V((end.x, GALLERY_Y - 0.12, GALLERY_Z + 0.2)), (1.15, 0.24, 0.9), enamel, 0.04)
        k.rbox(V((end.x, GALLERY_Y + 0.0, GALLERY_Z + 0.2)), (1.1, 0.04, 0.86), deck, 0.015)
    # Two shell chandeliers over the promenades, on the tank axis line.
    for side in (-1, 1):
        _chandelier(k, V((side * 6.8, 11.95, 0.0)), brass, gilt, pearl, glow, False)
    obj = k.build("MezzanineBridge")
    for p in k.v:
        r = V((p.x, 0, p.z)).length
        # Nothing hangs into walking headroom.
        assert p.y >= 3.40 or r < 1.9, ("mezzanine below headroom", tuple(p))
    export(obj, "tidal_mezzanine_bridge.glb", (-8.2, 3.4, -9.2), (8.2, 12.5, 1.6), 140000)


# ------------------------------------------------------ sunken liner bow
# Origin: seabed under the hull's midship keel. Bow is -Z, the port side
# (-X) faces the observatory; wreck.gd applies the list and pitch.

def _coral_cluster(k, at, scale, seed, mats, low=True, yaw=0.0):
    """Encrust a cluster of kit corals, scaled and yawed, onto a host kit."""
    rng = random.Random(seed)
    pieces = [coral_staghorn, coral_brain, coral_fan, coral_anemone, coral_sponge, coral_table]
    for j in range(3):
        fn = pieces[(seed + j * 2) % len(pieces)]
        c = Kit()
        c.rock_mat, c.body_mat, c.tip_mat = 0, 1 + (seed + j) % (len(mats) - 2), len(mats) - 1
        c.mats = [None] * len(mats)
        fn(c, low)
        sc = scale * rng.uniform(0.75, 1.25)
        off = V((rng.uniform(-0.6, 0.6), 0, rng.uniform(-0.6, 0.6))) * scale
        a = yaw + rng.uniform(0, tau)
        k.absorb(c, lambda p, a=a, sc=sc, off=off: V(at) + off + rot_y(p * sc, a), mats)


def tidal_shipwreck():
    reset()
    k = Kit()
    rng = random.Random(1912)
    red = k.mat(finish("AntifoulRed", "8e2f2a", 0.2, 0.75))
    navy = k.mat(finish("LinerNavy", "1d2b3f", 0.35, 0.55))
    cream = k.mat(finish("LinerCream", "d9cfb5", 0.1, 0.6))
    rust = k.mat(finish("CorrodedPlate", "a2552f", 0.3, 0.85))
    verdi = k.mat(finish("Verdigris", "3f8f80", 0.5, 0.6))
    brass = k.mat(finish("TarnishedBrass", "b98d45", 0.85, 0.35))
    warm = k.mat(finish("SaloonGlow", "ffc66e", 0.0, 0.4, 4.0))
    cool = k.mat(finish("PortholeCyan", "7de9ff", 0.0, 0.3, 2.2))
    dark = k.mat(finish("DarkPortGlass", "0b1622", 0.6, 0.15))
    sand = k.mat(finish("Seabed", "6f8f8c", 0.0, 0.95))
    funnel = k.mat(finish("FunnelBuff", "efd08a", 0.15, 0.5))
    kelp = k.mat(finish("Kelp", "3d7d5a", 0.0, 0.7, 0.05, double=True))
    corals = [k.mat(finish("CoralRock", "3b5a68", 0, 0.9)),
              k.mat(finish("CoralPink", "ff6f96", 0, 0.6, 0.4, double=True)),
              k.mat(finish("CoralOrange", "ff9852", 0, 0.6, 0.35, double=True)),
              k.mat(finish("CoralViolet", "a56ae6", 0, 0.55, 0.5, double=True)),
              k.mat(finish("CoralTeal", "4fd6c0", 0, 0.55, 0.4, double=True)),
              k.mat(finish("CoralTipGlow", "ffe2f4", 0, 0.4, 2.4))]
    BOW, BREAK = -26.0, 14.0

    def deck_y(z):
        return 9.0 + 1.3 * smooth(-12.0, -26.0, z)

    def keel_y(z):
        return 7.2 * smooth(-19.0, -26.2, z) ** 1.3

    def half(z):
        return 3.75 * (1 - smooth(-12.0, -26.4, z) ** 1.25 * 0.985)

    def hull(z, s, side):
        y0, y1 = keel_y(z), deck_y(z)
        flare = 1 + 0.08 * s * smooth(-14, -24, z)
        x = half(z) * sin(min(1.0, s * 1.05) * pi / 2) ** 0.45 * flare
        return V((side * x, y0 + (y1 - y0) * s, z))

    zs = [BOW + (BREAK - BOW) * (1 - cos(pi * i / 44)) / 2 if i < 22 else BOW + (BREAK - BOW) * i / 44
          for i in range(45)]
    zs = sorted(set(round(z, 4) for z in zs))
    rows = 16

    def breach(z, s, side):
        return side < 0 and -3.0 < z < 3.5 and 0.28 < s < 0.62 + 0.08 * sin(z * 1.7)

    for side in (-1, 1):
        for i in range(len(zs) - 1):
            for j in range(rows):
                s0, s1 = j / rows, (j + 1) / rows
                zc, sc = (zs[i] + zs[i + 1]) / 2, (s0 + s1) / 2
                if breach(zc, sc, side):
                    continue
                m = red if sc < 0.3 else cream if sc > 0.9 else navy
                if m is not cream and rng.random() < 0.16:
                    m = rust
                if sc < 0.2 and rng.random() < 0.25:
                    m = verdi
                k.poly([hull(zs[i], s0, side), hull(zs[i + 1], s0, side), hull(zs[i + 1], s1, side),
                        hull(zs[i], s1, side)], [(0, 1, 2, 3) if side > 0 else (0, 3, 2, 1)], m, True)
        # Riveted strakes and the boot-top line.
        for sv in (0.3, 0.52, 0.9, 1.0):
            path = [hull(z, sv, side) + V((side * 0.05, 0, 0)) for z in zs if not breach(z, sv, side)]
            if side < 0 and sv < 0.7:
                for part in ([p for p in path if p.z <= -3.0], [p for p in path if p.z >= 3.5]):
                    if len(part) > 1:
                        k.tube(part, 0.09, brass if sv == 0.3 else navy, 6)
            else:
                k.tube(path, 0.11 if sv == 1.0 else 0.08, brass if sv in (0.3, 1.0) else navy, 6)
        # Two rows of portholes, every third lit.
        for row, sv in enumerate((0.64, 0.78)):
            z = -19.5 + row * 0.7
            n = 0
            while z < 12.5:
                if not breach(z, sv, side) and keel_y(z) < deck_y(z) * sv - 0.5:
                    p = hull(z, sv, side)
                    nrm = V((side, 0, 0))
                    k.torus(p + nrm * 0.06, 0.27, 0.06, brass, nrm, 14, 5)
                    k.cyl(p + nrm * 0.03, 0.23, 0.08, warm if (n + row) % 3 == 0 else cool if n % 7 == 3 else dark,
                          nrm, 12)
                n += 1
                z += 1.45
    # Bow deck plate, stem bar and the breach's lit grand saloon.
    for i in range(len(zs) - 1):
        a, b = zs[i], zs[i + 1]
        k.poly([hull(a, 1, -1), hull(b, 1, -1), hull(b, 1, 1), hull(a, 1, 1)], [(0, 3, 2, 1)], verdi, False)
    k.tube([hull(BOW + 0.2 + 0.25 * t, t, 1) * V((0, 1, 1)) + V((0, 0, -0.08)) for t in (q / 12 for q in range(13))],
           0.16, brass, 8)
    amber = k.mat(finish("SaloonAmber", "c9783a", 0.0, 0.6, 1.2))
    k.rbox(V((-0.6, 4.3, 0.25)), (0.4, 3.4, 7.0), amber, 0.1)
    for j in range(6):
        y = 3.0 + j * 0.5
        k.bar(V((-1.0, y, -3.2)), V((-1.0, y + 0.02, 3.6)), 0.08, 0.05, brass)
    for zc in (-2.0, 0.3, 2.6):
        k.cyl(V((-1.4, 4.4, zc)), 0.14, 3.0, brass, UP, 10)
        k.ellipsoid(V((-1.6, 5.4, zc)), (0.35, 0.45, 0.35), warm, 10, 6)
    # Jagged torn plates around the breach and the broken stern end.
    for i in range(18):
        z = -3.0 + 6.5 * i / 17
        p = hull(z, 0.62 + 0.08 * sin(z * 1.7), -1)
        q = hull(z + 0.36, 0.62 + 0.08 * sin((z + 0.36) * 1.7), -1)
        k.poly([p, q, (p + q) / 2 + V((-0.35, -0.6 - 0.5 * abs(sin(i * 2.1)), 0))], [(0, 1, 2)], rust, False)
    for side in (-1, 1):
        for j in range(rows):
            p = hull(BREAK, j / rows, side)
            k.poly([p, hull(BREAK, (j + 1) / rows, side), p + V((0, 0.4, 0.6 + 1.1 * abs(sin(j * 1.9))))],
                   [(0, 1, 2)], rust, False)
    for zr in (11.5, 12.6, 13.6):
        k.tube([hull(zr, t, -1) - V((-0.1, 0, 0)) for t in (q / 10 for q in range(11))] +
               [hull(zr, t, 1) - V((0.1, 0, 0)) for t in (q / 10 for q in range(10, -1, -1))], 0.12, rust, 6)
    # Superstructure: grand-saloon deck with tall arched Deco windows.
    y0 = deck_y(0)
    k.rbox(V((0, y0 + 1.7, -0.5)), (6.6, 3.4, 25.0), cream, 0.35)
    k.rbox(V((0, y0 + 3.5, -0.5)), (7.0, 0.22, 25.6), navy, 0.08)
    for side in (-1, 1):
        for i in range(14):
            z = -12.0 + 1.7 * i
            c = V((side * 3.32, y0 + 1.55, z))
            shape = [(-0.5, -1.1), (0.5, -1.1), (0.5, 0.55)] + \
                    [(0.5 * cos(pi * q / 8), 0.55 + 0.5 * sin(pi * q / 8)) for q in range(1, 8)] + [(-0.5, 0.55)]
            k.slab(shape, c, V((0, 0, 1)), UP, 0.08, warm if i % 4 != 1 else dark)
            k.loop([c + V((side * 0.05, 0, 0)) + V((0, y, x)) for x, y in shape], 0.045, brass, 5)
            k.bar(c + V((side * 0.06, -1.1, 0)), c + V((side * 0.06, 1.05, 0)), 0.05, 0.05, brass)
    # Upper deck and rounded wheelhouse.
    k.rbox(V((0, y0 + 4.8, -1.5)), (5.4, 2.4, 17.0), cream, 0.9)
    for side in (-1, 1):
        for i in range(11):
            z = -9.0 + 1.5 * i
            k.rbox(V((side * 2.72, y0 + 4.9, z)), (0.08, 0.9, 1.0), warm if i % 3 == 0 else cool, 0.03)
    for i in range(9):
        a = pi * (0.15 + 0.7 * i / 8)
        c = V((cos(a) * 2.2, y0 + 4.95, -10.0 - sin(a) * 0.8))
        k.rbox(c, (0.95, 0.8, 0.08), cool, 0.03, (V((-sin(a), 0, cos(a) * 0)).normalized() if abs(sin(a)) > 1e-3 else X,
                                                   UP, V((cos(a), 0, -sin(a) * 0.3)).normalized()))
    # Deck railings.
    for side in (-1, 1):
        rail = [hull(z, 1, side) + V((-side * 0.15, 1.0, 0)) for z in zs if z > -24.5]
        k.tube(rail, 0.05, brass, 6)
        for p in rail[::2]:
            k.tube([p - UP * 1.0, p], 0.035, brass, 5)
        k.tube([V((side * 3.35, y0 + 3.75 + 0.95, z)) for z in (-13.0, -6.0, 0.0, 6.0, 12.0)], 0.04, brass, 6)
    # Raked Deco funnel and a broken stub.
    fpath = bez(V((0, y0 + 5.8, 2.6)), V((0, y0 + 8.0, 3.1)), V((0, y0 + 10.0, 3.9)), V((0, y0 + 12.4, 4.8)), 10)
    k.tube(fpath, [1.55, 1.6, 1.62, 1.62, 1.6, 1.6, 1.6, 1.6, 1.6, 1.62], funnel, 20, flat=0.7)
    k.tube(fpath[7:], 1.66, red, 20, caps=False, flat=0.7)
    k.tube(fpath[-2:], 1.68, navy, 20, flat=0.7)
    for f in (fpath[2], fpath[5]):
        k.tube([f + V((0, -0.06, 0)), f + V((0, 0.06, 0))], 1.7, brass, 20, flat=0.7)
    k.tube([V((0, y0 + 5.6, 9.6)), V((0.1, y0 + 7.6, 10.2))], [1.25, 1.2], funnel, 16, caps=False, flat=0.75)
    for i in range(10):
        a = tau * i / 10
        top = V((0.1 + 1.2 * cos(a), y0 + 7.6 + 0.6 * abs(sin(i * 2.3)), 10.2 + 0.9 * sin(a)))
        k.poly([V((0.1 + 1.2 * cos(a), y0 + 7.55, 10.2 + 0.9 * sin(a))),
                V((0.1 + 1.2 * cos(a + tau / 10), y0 + 7.55, 10.2 + 0.9 * sin(a + tau / 10))), top],
               [(0, 1, 2)], rust, False)
    # Leaning foremast with stays, anchor and chain.
    k.tube([V((0, deck_y(-18), -18.0)), V((0.9, deck_y(-18) + 9.5, -16.4))], [0.22, 0.12], navy, 10)
    k.tube([V((0.9, deck_y(-18) + 7.0, -16.8)) + V((-2.0, 0, 0)), V((0.9, deck_y(-18) + 7.0, -16.8)) + V((2.4, 0.4, 0))],
           0.08, navy, 6)
    for side in (-1, 1):
        k.tube([V((0.9, deck_y(-18) + 9.3, -16.4)), hull(-22, 1, side)], 0.03, brass, 4, caps=False)
    hawse = hull(-21.5, 0.82, -1) + V((-0.1, 0, 0))
    k.torus(hawse, 0.42, 0.1, brass, V((-1, 0, 0.2)), 14, 6)
    chain = hawse
    for i in range(16):
        axis = V((1, 0, 0)) if i % 2 else V((0, 0, 1))
        k.torus(chain, 0.22, 0.07, navy if i % 3 else rust, axis, 10, 5)
        chain = chain + V((-0.12, -0.5, 0.18))
    k.tube([hawse + V((-0.3, -0.6, 0)), hawse + V((-0.3, -2.4, 0.2))], 0.12, navy, 8)
    for s2 in (-1, 1):
        k.tube(bez(hawse + V((-0.3, -2.3, 0.2)), hawse + V((-0.3, -2.8, 0.2 + s2 * 0.6)),
                   hawse + V((-0.3, -2.4, 0.2 + s2 * 1.1)), hawse + V((-0.3, -1.9, 0.2 + s2 * 1.2)), 8),
               taper(0.12, 0.05, 8), navy, 8)
    # Sand mound burying the keel, coral encrustation and kelp.
    k.blob(V((0, -1.6, -4.0)), 1.0, sand, 3, 0.12, 0.35, 2.0, (9.5, 2.6, 25.0))
    for i, (z, side, y, sc) in enumerate(((-17, -1, 1.2, 2.4), (-9, -1, 0.4, 3.0), (-1, 1, 0.5, 2.6), (6, -1, 0.6, 3.2),
                                          (11, -1, 1.2, 2.2), (-22, 1, 4.0, 1.8), (2, -1, 9.0, 1.6),
                                          (9, 1, 9.0, 1.7), (-13, -1, 9.6, 1.5))):
        h = hull(z, max(0.02, (y - keel_y(z)) / max(0.5, deck_y(z) - keel_y(z))), side)
        _coral_cluster(k, V((h.x + side * 0.4, y, z)), sc, 31 + i * 7, corals, True)
    for i in range(14):
        root = V((-5.0 - 2.0 * (i % 3) + rng.uniform(-0.5, 0.5), -0.6, -22 + 2.6 * i))
        path = [root + V((0.5 * sin(t * 3 + i), t * (5 + 3 * (i % 4)) / 8, 0.4 * cos(t * 2 + i))) for t in range(9)]
        k.tube(path, taper(0.08, 0.03, 9), kelp, 4, caps=False)
        for j in range(1, 8):
            p = path[j]
            k.poly([p, p + V((0.6, 0.4, 0.2)), p + V((0.1, 0.9, 0.05))], [(0, 1, 2)], kelp, True)
    obj = k.build("SunkenLinerBow")
    export(obj, "tidal_shipwreck.glb", (-11.0, -4.5, -30.0), (11.0, 24.0, 21.0), 120000)


# --------------------------------------------------- research submersible
# Origin: hull centre. +Z is forward (cockpit and searchlight); wreck.gd
# yaws it. Extents stay within the old bathyscaphe (about 0.8 x 1.2 m).

def tidal_submersible():
    reset()
    k = Kit()
    paint = k.mat(finish("SubYellow", "ffc21a", 0.25, 0.35))
    brass = k.mat(finish("SubBrass", "e0a24c", 0.92, 0.25))
    navy = k.mat(finish("SubNavy", "1b2c48", 0.4, 0.4))
    red = k.mat(finish("SubRed", "e03a3a", 0.2, 0.4))
    glass = k.mat(finish("CockpitGlass", "8fe6ff", 0.1, 0.05, 0.3, alpha=0.38, double=True))
    lens = k.mat(finish("SearchlightLens", "fff2c4", 0.0, 0.2, 6.0))
    lamp = k.mat(finish("PortLamp", "7de9ff", 0.0, 0.3, 3.0))
    # Teardrop hull of revolution along Z.
    prof = [(0.0, -0.98), (0.16, -0.95), (0.32, -0.82), (0.44, -0.55), (0.5, -0.2), (0.5, 0.2), (0.47, 0.45),
            (0.40, 0.62), (0.0, 0.66)]
    k.lathe(V(), prof, paint, 32, axis=Z)
    for z, r in ((-0.55, 0.455), (-0.05, 0.515), (0.42, 0.485)):
        k.torus(V((0, 0, z)), r, 0.03, brass, Z, 32, 6)
    for i in range(12):
        a = tau * i / 12
        for z, r in ((-0.05, 0.53),):
            k.ellipsoid(V((r * cos(a), r * sin(a), z)), (0.022, 0.022, 0.022), brass, 6, 4)
    # Domed cockpit with a brass collar and frame bars.
    k.torus(V((0, 0.02, 0.6)), 0.4, 0.05, brass, Z, 32, 8)
    k.lathe(V((0, 0.02, 0.6)), [(0.4, 0.0), (0.38, 0.12), (0.31, 0.27), (0.18, 0.37), (0.0, 0.41)], glass, 28, axis=Z)
    for a in (0.5, 1.57, 2.64):
        k.tube([V((0, 0.02, 0.6)) + V((0.4 * cos(a), 0.4 * sin(a), 0)) * (1 - t * t * 0.95) + V((0, 0, 0.41 * sin(t * pi / 2)))
                for t in (q / 8 for q in range(9))], 0.014, brass, 5)
    k.ellipsoid(V((0, -0.05, 0.72)), (0.12, 0.1, 0.1), navy, 10, 6)
    # Conning dome, hatch wheel and the searchlight on a yoke.
    k.lathe(V((0, 0.44, -0.1)), [(0.0, 0.0), (0.24, 0.0), (0.22, 0.1), (0.14, 0.17), (0.0, 0.19)], paint, 20)
    k.torus(V((0, 0.64, -0.1)), 0.09, 0.018, brass, UP, 16, 5)
    for i in range(4):
        a = tau * i / 4
        k.tube([V((0, 0.64, -0.1)), V((0.09 * cos(a), 0.64, -0.1 + 0.09 * sin(a)))], 0.01, brass, 4)
    yoke = V((0, 0.5, 0.25))
    for side in (-1, 1):
        k.tube([yoke + V((side * 0.15, -0.05, 0)), yoke + V((side * 0.15, 0.12, 0.02))], 0.02, brass, 6)
    beam_axis = V((0, -0.22, 1)).normalized()
    k.lathe(yoke + V((0, 0.12, 0.02)), [(0.0, -0.17), (0.09, -0.17), (0.12, -0.05), (0.14, 0.1), (0.15, 0.13)],
            brass, 18, axis=beam_axis)
    k.lathe(yoke + V((0, 0.12, 0.02)) + beam_axis * 0.13, [(0.0, -0.01), (0.135, -0.01), (0.135, 0.0), (0.0, 0.03)],
            lens, 18, axis=beam_axis)
    # Twin side lamps and portholes.
    for side in (-1, 1):
        p = V((side * 0.44, -0.12, 0.35))
        k.lathe(p, [(0.0, -0.1), (0.07, -0.1), (0.085, 0.02), (0.0, 0.05)], brass, 12, axis=Z)
        k.ellipsoid(p + V((0, 0, 0.04)), (0.06, 0.06, 0.03), lens, 8, 4)
        for z in (-0.35, 0.05):
            c = V((side * 0.5, 0.08, z))
            k.torus(c, 0.085, 0.022, brass, V((side, 0, 0)), 14, 5)
            k.cyl(c, 0.07, 0.03, lamp, V((side, 0, 0)), 12)
        # Side thruster pods on pylons.
        pod = V((side * 0.66, -0.18, -0.45))
        k.tube([V((side * 0.42, -0.12, -0.45)), pod], 0.04, navy, 6)
        k.lathe(pod, [(0.0, -0.22), (0.07, -0.2), (0.1, -0.05), (0.09, 0.12), (0.0, 0.18)], paint, 14, axis=Z)
        k.torus(pod + V((0, 0, -0.22)), 0.085, 0.018, brass, Z, 14, 5)
        # Skids.
        k.tube([V((side * 0.3, -0.42, -0.55)), V((side * 0.36, -0.62, -0.5))], 0.03, navy, 6)
        k.tube([V((side * 0.3, -0.42, 0.35)), V((side * 0.36, -0.62, 0.3))], 0.03, navy, 6)
        k.tube(bez(V((side * 0.36, -0.62, -0.75)), V((side * 0.36, -0.66, -0.2)), V((side * 0.36, -0.66, 0.4)),
                   V((side * 0.36, -0.54, 0.7)), 10), 0.035, brass, 6)
    # Rear shroud, four-blade propeller and cruciform fins.
    k.lathe(V((0, 0, -1.02)), [(0.26, -0.12), (0.3, -0.12), (0.3, 0.1), (0.26, 0.1)], navy, 24, axis=Z, loop=True)
    k.torus(V((0, 0, -0.92)), 0.29, 0.02, brass, Z, 24, 5)
    k.ellipsoid(V((0, 0, -1.04)), (0.06, 0.06, 0.08), brass, 10, 6)
    for i in range(4):
        a = tau * i / 4 + 0.3
        d = V((cos(a), sin(a), 0))
        t = V((-sin(a), cos(a), 0))
        k.poly([V((0, 0, -1.02)) + d * 0.05 + t * 0.04, V((0, 0, -1.02)) + d * 0.25 + t * 0.07 + Z * 0.03,
                V((0, 0, -1.02)) + d * 0.25 - t * 0.02 - Z * 0.03, V((0, 0, -1.02)) + d * 0.05 - t * 0.03],
               [(0, 1, 2, 3)], brass, True)
    for i in range(4):
        a = tau * i / 4 + pi / 4
        d = V((cos(a), sin(a), 0))
        k.slab([(-0.75, 0.33), (-0.98, 0.33), (-0.98, 0.5), (-0.82, 0.48)], V((0, 0, 0)), Z, d, 0.025, red)
    # Manipulator claw folded under the bow.
    sh = V((0.12, -0.38, 0.45))
    el = sh + V((0.0, -0.1, 0.25))
    wr = el + V((0.0, 0.02, 0.2))
    k.tube([sh, el, wr], 0.03, navy, 6)
    for j in (-1, 1):
        k.tube(bez(wr, wr + V((j * 0.06, 0, 0.05)), wr + V((j * 0.07, 0, 0.12)), wr + V((j * 0.02, 0, 0.16)), 6),
               taper(0.02, 0.008, 6), brass, 5)
    obj = k.build("ResearchSubmersible")
    export(obj, "tidal_submersible.glb", (-0.8, -0.72, -1.22), (0.8, 0.75, 1.1), 30000)


# --------------------------------------------- pearl-bubble showcase cabinet
# Origin: deck under the Pearl Current focus (layout.gd PEARL = (0, 0.73)).
# Solid footprint x +-0.98, z +-0.37 (the 1.96 x 0.74 add_box), height
# under 1.76 m. The front (+Z) faces the site_1 stance at z = 2.40.

def tidal_pearl_console():
    reset()
    k = Kit()
    ink = k.mat(finish("CabinetInk", "0d2236", 0.3, 0.35))
    brass = k.mat(finish("CabinetBrass", "f0b048", 0.92, 0.22))
    gilt = k.mat(finish("CabinetGilt", "ffe2a0", 0.95, 0.18))
    nacre = k.mat(finish("NautilusNacre", "f6dccb", 0.35, 0.22, 0.25))
    glass = k.mat(finish("BubbleGlass", "a8f4ff", 0.1, 0.03, 0.15, alpha=0.24, double=True))
    sand = k.mat(finish("TankSand", "d9c08e", 0.0, 0.9))
    pearl = k.mat(finish("LuminousPearl", "fff6ea", 0.3, 0.12, 2.6))
    shells = [k.mat(finish("ScallopViolet", "c78af5", 0.35, 0.25, 1.3)),
              k.mat(finish("ScallopTeal", "4ddbd6", 0.35, 0.25, 1.3)),
              k.mat(finish("ScallopCoral", "ff907a", 0.35, 0.25, 1.3))]
    coral = [k.mat(finish("BedCoralPink", "ff6f96", 0, 0.55, 0.3, double=True)),
             k.mat(finish("BedCoralTeal", "4fd6c0", 0, 0.55, 0.3, double=True)),
             k.mat(finish("BedCoralTip", "ffe2f4", 0, 0.4, 2.0))]
    # Plinth with a curved bowed front and stepped brass mouldings.
    W, D = 0.94, 0.335

    def ring(y, inset, bow):
        pts = []
        n = 48
        for i in range(n):
            a = tau * i / n
            cx, cz = cos(a), sin(a)
            x = (W - inset) * (abs(cx) ** 0.25) * (1 if cx >= 0 else -1)
            z = (D - inset) * (abs(cz) ** 0.25) * (1 if cz >= 0 else -1)
            if z > 0:
                z += bow * (1 - (x / W) ** 2)
            pts.append(V((x, y, z)))
        return pts
    body = [(0.0, 0.0, 0.0), (0.0, 0.08, 0.0), (0.04, 0.10, 0.0), (0.04, 0.72, 0.03), (0.0, 0.76, 0.03),
            (0.0, 0.86, 0.03)]
    rings = [ring(y, inset, bow) for inset, y, bow in body]
    k.rings(rings, ink, True, cap0=True, cap1=True)
    for y, inset, g in ((0.09, -0.012, 0.03), (0.74, -0.005, 0.035), (0.86, -0.012, 0.03), (0.40, 0.03, 0.014)):
        k.loop(ring(y, inset, 0.03 if y > 0.2 else 0.0), g, brass if g > 0.02 else gilt, 6)
    # Fluted brass pilasters at the four corners.
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = V((sx * (W - 0.07), 0.1, sz * (D - 0.05) + (0.0 if sz < 0 else 0.004)))
            k.lathe(c, [(0.0, 0.0), (0.055, 0.0), (0.05, 0.05), (0.04, 0.6), (0.055, 0.66), (0.0, 0.68)], brass, 12)
    # Nautilus medallions on both ends.
    for sx in (-1, 1):
        c = V((sx * (W - 0.005), 0.45, 0.0))
        pts = []
        for i in range(60):
            t = i / 59
            a = t * tau * 1.6
            r = 0.03 + 0.2 * (t ** 1.3)
            pts.append(c + V((0, r * sin(a), r * cos(a))))
        k.tube(pts, taper(0.01, 0.05, 60), nacre, 8, flat=0.5)
        k.tube(pts, taper(0.006, 0.02, 60), gilt, 5)
    # Front panel: three sculpted iridescent scallop buttons on gilt cups.
    for i in range(3):
        x = (i - 1) * 0.56
        front = V((x, 0.55, D + 0.035))
        k.lathe(front, [(0.0, 0.0), (0.15, 0.0), (0.155, 0.02), (0.13, 0.035), (0.0, 0.03)], gilt, 20, axis=Z)
        k.shell_solid(front + V((0, -0.11, 0.035)), UP, Z, 0.24, 0.95, 6, shells[i], thick=0.025, cup=0.2)
    # Coral bed, brass jet nozzles and the luminous pearl inside the bubble.
    k.rbox(V((0, 0.885, 0)), (1.8, 0.06, 0.64), sand, 0.025)
    for j, x in enumerate((-0.45, 0.1, 0.55)):
        k.blob(V((x, 0.9, -0.05)), 0.16, sand, 1, 0.2, 2.0, j, (1.4, 0.35, 0.9), floor=0.88)
    for j, x in enumerate((-0.62, -0.25, 0.3, 0.66)):
        c = Kit()
        c.mats = [None] * 3
        c.rock_mat, c.body_mat, c.tip_mat = 0, 1, 2
        [coral_staghorn, coral_anemone, coral_fan, coral_brain][j](c, True)
        sc = 0.28 if j != 3 else 0.32
        k.absorb(c, lambda p, x=x, sc=sc, j=j: V((x, 0.9, -0.12 + 0.05 * j % 2)) + rot_y(p * sc, j * 1.3),
                 [ink, coral[j % 2], coral[2]])
    for i in range(3):
        n = V(((i - 1) * 0.56, 0.93, 0.18))
        k.tube(bez(n, n + V((0, 0.06, 0)), n + V((0.03, 0.12, -0.02)), n + V((0.07, 0.13, -0.04)), 6), 0.028, brass, 8)
        k.torus(n + V((0.07, 0.13, -0.04)), 0.03, 0.01, gilt, X, 10, 4)
    k.ellipsoid(V((0.32, 1.23, 0.0)), (0.09, 0.09, 0.09), pearl, 16, 10)
    # Curved-glass bubble vault on a gilt sill, with brass ribs.
    for i in range(4):
        x = -0.9 + 1.8 * i / 3
        arch = [V((x, 0.88 + 0.8 * sin(pi * q / 16), 0.34 * cos(pi * q / 16))) for q in range(17)]
        k.tube(arch, 0.022, brass, 6)
    shell = []
    for q in range(17):
        a = pi * q / 16
        shell.append([V((-0.92 + 1.84 * j / 24, 0.88 + 0.8 * sin(a) * (1 - 0.18 * (2 * j / 24 - 1) ** 8),
                         0.36 * cos(a))) for j in range(25)])
    k.sheet(shell, glass)
    for sx in (-1, 1):
        cap = [V((sx * 0.92, 0.88, 0))] + [V((sx * 0.92, 0.88 + 0.8 * sin(pi * q / 16), 0.36 * cos(pi * q / 16)))
                                           for q in range(17)]
        k.poly(cap, [tuple(range(18))], glass, False)
    k.tube([V((-0.94, 0.88 + 0.8 * sin(pi * q / 16), 0.37 * cos(pi * q / 16))) for q in range(17)], 0.03, gilt, 6)
    k.tube([V((0.94, 0.88 + 0.8 * sin(pi * q / 16), 0.37 * cos(pi * q / 16))) for q in range(17)], 0.03, gilt, 6)
    k.tube([V((-0.94, 1.685, 0)), V((0.94, 1.685, 0))], 0.03, gilt, 8)
    # Crest: a gilt scallop between rising dolphin-tail scrolls.
    k.scallop(V((0, 1.66, -0.12)), UP, Z, 0.09, 0.9, 6, gilt, rows=3, depth=0.01, cup=0.1)
    for sx in (-1, 1):
        k.tube([V((sx * 0.05, 1.68, -0.1)) + V((sx * 0.1 * sin(t * 3), 0.05 * t, 0)) for t in (q / 6 for q in range(7))],
               taper(0.018, 0.006, 7), brass, 5)
    obj = k.build("PearlBubbleShowcase")
    for p in k.v:
        # Only the raised scallop buttons stand proud of the solid box.
        assert p.y > 0.3 or abs(p.z) <= 0.40, ("plinth outside the cabinet box", tuple(p))
    export(obj, "tidal_pearl_console.glb", (-0.99, 0.0, -0.405), (0.99, 1.76, 0.47), 40000)


# ------------------------------------------- whale camera and sonar shells
# Two nodes, each with its origin on the deck under its console focus:
#   WhaleCameraPedestal  layout WHALE (-12.53, -1.85), faces +X, focus y 1.45
#   SonarCabinet         layout SONAR (12.53, 0.70), faces -X, focus y 1.25
# consoles.gd keeps every live screen, dial, lamp and stick; these are the
# bevelled shells around them.

def _whale_pedestal():
    k = Kit()
    teal = k.mat(finish("PedestalTeal", "0c6c75", 0.35, 0.3))
    brass = k.mat(finish("ConsoleBrass", "f2b04a", 0.92, 0.22))
    gilt = k.mat(finish("ConsoleGilt", "ffe2a0", 0.95, 0.18))
    ivory = k.mat(finish("CameraIvory", "f2e3c8", 0.15, 0.35))
    ink = k.mat(finish("ConsoleInk", "091c31", 0.3, 0.3))
    # Fluted column on a stepped Deco base.
    k.lathe(V(), [(0.0, 0.0), (0.37, 0.0), (0.37, 0.05), (0.33, 0.07), (0.33, 0.13), (0.28, 0.16),
                  (0.26, 0.2), (0.0, 0.2)], brass, 32)
    fl = 16
    rings = []
    for y in (0.2, 0.5, 0.8, 0.95):
        r0 = 0.24 - 0.03 * (y - 0.2)
        # Same winding as Kit.lathe: angles run from +Z towards +X.
        rings.append([V((r0 * (1 - 0.06 * (j % 2)) * sin(tau * j / (fl * 2)), y,
                         r0 * (1 - 0.06 * (j % 2)) * cos(tau * j / (fl * 2)))) for j in range(fl * 2)])
    k.rings(rings, teal, True)
    k.lathe(V(), [(0.0, 0.94), (0.26, 0.94), (0.3, 0.98), (0.3, 1.02), (0.2, 1.06), (0.12, 1.07),
                  (0.11, 1.2), (0.0, 1.2)], brass, 32)
    for y in (0.22, 0.6, 0.92):
        k.torus(V((0, y, 0)), 0.245 - 0.03 * (y - 0.2), 0.016, gilt, UP, 32, 5)
    # Bevelled camera housing (+X face is the screen side).
    eye = V((0, 1.45, 0))
    k.rbox(eye, (0.44, 0.5, 0.76), ivory, 0.07)
    k.rbox(eye + V((0, 0.255, 0)), (0.4, 0.04, 0.7), brass, 0.015)
    k.rbox(eye - V((0, 0.255, 0)), (0.4, 0.04, 0.7), brass, 0.015)
    # Screen bezel frame with an open window for the live screen.
    c = eye + V((0.238, 0, 0))
    outer, inner = (0.36, 0.225), (0.305, 0.18)
    for (z0, y0, z1, y1) in ((-outer[0], inner[1], outer[0], outer[1]), (-outer[0], -outer[1], outer[0], -inner[1]),
                             (-outer[0], -inner[1], -inner[0], inner[1]), (inner[0], -inner[1], outer[0], inner[1])):
        k.rbox(c + V((0, (y0 + y1) / 2, (z0 + z1) / 2)), (0.045, y1 - y0, z1 - z0), brass, 0.012)
    k.loop([c + V((0.025, 0.2 * sin(tau * q / 40), 0.33 * cos(tau * q / 40))) for q in range(40)], 0.008, gilt, 4)
    # Side film reels (bevelled drums) and the lens barrel.
    for side in (-1, 1):
        b = eye + V((0, 0, side * 0.415))
        k.lathe(b, [(0.0, 0.0), (0.2, 0.0), (0.2, 0.02), (0.17, 0.05), (0.0, 0.05)], brass, 24, axis=V((0, 0, side)))
        k.lathe(b + V((0, 0, side * 0.05)), [(0.0, 0.0), (0.13, 0.0), (0.13, 0.03), (0.0, 0.035)], ink, 20,
                axis=V((0, 0, side)))
        k.lathe(b + V((0, 0, side * 0.08)), [(0.0, 0.0), (0.06, 0.0), (0.05, 0.04), (0.0, 0.045)], gilt, 12,
                axis=V((0, 0, side)))
        k.tube([b - V((0, 0.31, 0)), b + V((0, 0.16, 0))], 0.035, teal, 8)
        k.tube([b - V((0, 0.31, 0)), eye - V((0, 0.31, 0))], 0.04, brass, 8)
    lens = eye + V((0, 0.32, -0.19))
    k.lathe(lens - V((0.33, 0, 0)), [(0.0, 0.0), (0.1, 0.0), (0.11, 0.05), (0.1, 0.55), (0.115, 0.6),
                                      (0.11, 0.64), (0.09, 0.66)], brass, 18, axis=X)
    for x in (-0.2, 0.0, 0.2):
        k.torus(lens + V((x, 0, 0)), 0.108, 0.012, gilt, X, 18, 4)
    return k.build("WhaleCameraPedestal")


def _sonar_cabinet():
    k = Kit()
    wood = k.mat(finish("SonarMahogany", "7c3b32", 0.15, 0.4))
    brass = k.mat(finish("ConsoleBrass", "f2b04a", 0.92, 0.22))
    gilt = k.mat(finish("ConsoleGilt", "ffe2a0", 0.95, 0.18))
    ink = k.mat(finish("ConsoleInk", "091c31", 0.3, 0.3))
    # Bevelled mahogany cabinet with a curved front apron (-X faces the room).
    k.rbox(V((0, 0.06, 0)), (0.78, 0.12, 1.88), ink, 0.03)
    k.rbox(V((0, 0.56, 0)), (0.72, 0.9, 1.82), wood, 0.07)
    k.rbox(V((0, 1.04, 0)), (0.76, 0.06, 1.86), brass, 0.02)
    for y in (0.13, 0.98):
        k.rbox(V((0, y, 0)), (0.75, 0.035, 1.85), gilt, 0.012)
    # Deco front: inset panels with sunburst inlay and a ship's wheel.
    for z in (-0.6, 0.6):
        c = V((-0.365, 0.55, z))
        k.rbox(c, (0.03, 0.66, 0.5), wood, 0.03)
        k.loop([c + V((-0.02, 0.3 * sin(tau * q / 32), 0.22 * cos(tau * q / 32))) for q in range(32)], 0.012, gilt, 4)
        for j in range(7):
            a = pi * (j + 0.5) / 7
            k.tube([c + V((-0.025, -0.24, 0)), c + V((-0.025, -0.24 + 0.34 * sin(a), 0.2 * cos(a)))], 0.008, brass, 4)
    wheel = V((-0.39, 0.55, 0))
    k.torus(wheel, 0.2, 0.022, brass, X, 28, 6)
    k.torus(wheel, 0.06, 0.02, gilt, X, 16, 5)
    for j in range(8):
        a = tau * j / 8
        d = V((0, sin(a), cos(a)))
        k.tube([wheel + d * 0.06, wheel + d * 0.28], [0.016, 0.022], brass, 6)
        k.ellipsoid(wheel + d * 0.3, (0.02, 0.025, 0.025), gilt, 8, 5)
    # Porthole CRT housing: a thick riveted brass bezel around the live face.
    focus = V((0, 1.29, 0))
    k.lathe(focus + V((0.13, 0, 0)), [(0.0, 0.0), (0.33, 0.0), (0.36, -0.05), (0.36, -0.25), (0.0, -0.275)], ink, 32,
            axis=X)
    k.torus(focus + V((-0.16, 0, 0)), 0.345, 0.04, brass, X, 36, 8)
    k.torus(focus + V((-0.12, 0, 0)), 0.37, 0.03, gilt, X, 36, 6)
    for j in range(12):
        a = tau * j / 12
        k.ellipsoid(focus + V((-0.19, 0.345 * sin(a), 0.345 * cos(a))), (0.018, 0.018, 0.018), gilt, 6, 4)
    k.lathe(focus + V((0.1, -0.33, 0)), [(0.0, 0.0), (0.2, 0.0), (0.18, 0.08), (0.08, 0.12), (0.0, 0.12)], brass, 20,
            axis=-UP)
    # Joystick collars and dial-bank plates.
    for side in (-1, 1):
        st = V((0, 1.075, side * 0.607))
        k.lathe(st - V((0, 0.035, 0)), [(0.0, 0.0), (0.14, 0.0), (0.14, 0.02), (0.1, 0.07), (0.05, 0.1), (0.0, 0.1)],
                brass, 18)
        k.rbox(st + V((-0.235, -0.03, 0)), (0.08, 0.03, 0.36), gilt, 0.01)
    return k.build("SonarCabinet")


def tidal_activity_console():
    reset()
    whale = _whale_pedestal()
    sonar = _sonar_cabinet()
    export([whale, sonar], "tidal_activity_console.glb", (-0.42, 0.0, -0.95), (0.4, 2.0, 0.95), 50000)


# ------------------------------------------------------------ dome ribs
# Room origin. The barrel vault of interior.gd: x = 12.96 cos a,
# y = 7.92 + 4.85 sin a, ribs at seven z stations, purlins on every other
# glazing seam and fan spokes on both end walls. Everything is >= 7.5 m.

SPAN, SPRING, RISE = 12.96, 7.92, 4.85
RIB_Z = (-11.0, -7.75, -4.4, -1.3, 2.38, 6.32, 11.0)


def _vault(a, z, inset=0.0):
    p = V((SPAN * cos(a), SPRING + RISE * sin(a), z))
    n = V((RISE * cos(a), SPAN * sin(a), 0)).normalized()
    return p - n * inset, n


def _rib(k, z, iron, brass, gilt, glow, seg=64):
    depth, width = 0.36, 0.26
    rings = []
    for i in range(seg + 1):
        a = pi * i / seg
        c, n = _vault(a, z)
        t = Z
        ring = []
        for (dn, dz) in ((-1, -0.75), (-0.75, -1), (0.75, -1), (1, -0.75), (1, 0.75), (0.75, 1), (-0.75, 1),
                         (-1, 0.75)):
            ring.append(c + n * dn * depth / 2 + t * dz * width / 2)
        rings.append(ring)
    k.rings(rings, iron, False, cap0=True, cap1=True)
    for side in (-1, 1):
        for dn in (-1, 1):
            k.tube([_vault(pi * i / seg, z)[0] + _vault(pi * i / seg, z)[1] * dn * 0.15 + Z * side * 0.135
                    for i in range(seg + 1)], 0.028, brass, 6)
        for i in range(1, 40):
            a = pi * i / 40
            c, n = _vault(a, z)
            k.ellipsoid(c + Z * side * 0.14, (0.024, 0.024, 0.016), gilt, 6, 3)
    k.tube([_vault(pi * i / seg, z)[0] - _vault(pi * i / seg, z)[1] * 0.2 for i in range(seg + 1)], 0.03, glow, 6,
           flat=0.5)
    # Deco fan gussets at both springings and a pearl keystone.
    for sx in (-1, 1):
        base = V((sx * (SPAN - 0.05), SPRING - 0.05, z))
        for j in range(7):
            a = pi * 0.5 * (j + 0.5) / 7
            d = V((-sx * sin(a), -cos(a), 0))
            k.tube([base, base + d * (0.55 + 0.12 * (j % 2))], [0.035, 0.018], brass, 5)
        k.tube([base + V((-sx * 0.62 * sin(pi * 0.5 * q / 12), -0.62 * cos(pi * 0.5 * q / 12), 0)) for q in range(13)],
               0.03, gilt, 6)
        k.lathe(base + V((0, -0.62, 0)), [(0.0, 0.0), (0.09, 0.0), (0.06, -0.12), (0.0, -0.16)], gilt, 10)
        k.ellipsoid(base + V((0, -0.82, 0)), (0.07, 0.09, 0.07), glow, 8, 5)
    key, n = _vault(pi / 2, z)
    k.ellipsoid(key - UP * 0.26, (0.13, 0.15, 0.13), glow, 12, 7)
    k.scallop(key - UP * 0.18, -UP, Z, 0.3, 1.2, 6, gilt, rows=3, depth=0.02, cup=0.15)


def tidal_dome_ribs():
    reset()
    k = Kit()
    iron = k.mat(finish("VaultIron", "142a46", 0.55, 0.35))
    brass = k.mat(finish("VaultBrass", "efaa50", 0.92, 0.24))
    gilt = k.mat(finish("VaultGilt", "ffdc8c", 0.95, 0.2))
    glow = k.mat(finish("VaultPearlGlow", "fff1c8", 0.0, 0.3, 2.8))
    for z in RIB_Z:
        _rib(k, z, iron, brass, gilt, glow)
    # T-section purlins on every other glazing seam.
    for i in range(0, 24, 2):
        a = pi * i / 24
        c, n = _vault(a, 0)
        side = Z.cross(n).normalized()
        for z0, z1 in zip(RIB_Z[:-1], RIB_Z[1:]):
            k.bar(V((c.x, c.y, z0 + 0.13)), V((c.x, c.y, z1 - 0.13)), 0.13, 0.05, brass, up=n, rounded=0.015)
            k.bar(V((c.x, c.y, z0 + 0.13)) - n * 0.07, V((c.x, c.y, z1 - 0.13)) - n * 0.07, 0.04, 0.11, iron, up=n)
    # End-wall fan spokes with a half sunburst rosette.
    for end in (-1, 1):
        zc = 11.0 * end - end * 0.16
        center = V((0, SPRING, zc))
        k.lathe(center, [(0.0, 0.0), (0.7, 0.0), (0.74, 0.04), (0.6, 0.08), (0.0, 0.1)], gilt, 32,
                axis=V((0, 0, -end)), arc=(-pi / 2, pi / 2))
        for i in range(0, 24, 3):
            a = pi * i / 24
            rim, n = _vault(a, zc, 0.25)
            k.bar(center + (rim - center).normalized() * 0.7, rim, 0.09, 0.08, brass, up=Z, rounded=0.02)
        k.tube([_vault(pi * q / 48, zc, 0.25)[0] * 0.5 + center * 0.5 for q in range(49)], 0.04, brass, 6)
    obj = k.build("VaultRibs")
    for p in k.v:
        assert p.y >= 6.8, ("vault rib in the walk", tuple(p))
    export(obj, "tidal_dome_ribs.glb", (-13.3, 6.8, -11.3), (13.3, 13.0, 11.3), 120000)


# --------------------------------------------------------- tank moldings
# Origin: tank axis on the deck. Acrylic wall r = 1.765 from y 0.66 to
# 7.53; the walk island is a 20-gon of circumradius 1.87, so the plinth
# never exceeds r = 1.845 below head height.

def tidal_tank_moldings():
    reset()
    k = Kit()
    ink = k.mat(finish("PlinthInk", "102a52", 0.4, 0.3))
    brass = k.mat(finish("TankBrass", "e49146", 0.92, 0.24))
    gilt = k.mat(finish("TankGilt", "ffce74", 0.95, 0.18))
    pearl = k.mat(finish("TankPearl", "ffe5bb", 0.2, 0.25, 2.4))
    orchid = k.mat(finish("OrchidStrip", "ff8fe0", 0.0, 0.3, 2.6))
    r = 1.765
    k.lathe(V(), [(0.0, -0.26), (1.80, -0.26), (1.80, 0.0), (1.845, 0.02), (1.845, 0.12), (1.81, 0.15),
                  (1.79, 0.42), (1.835, 0.45), (1.835, 0.56), (1.80, 0.59), (1.785, 0.64), (1.80, 0.67),
                  (1.80, 0.72), (r, 0.72), (r, 0.66), (0.0, 0.66)], ink, 64,
            wobble=lambda a, h: 0.008 * cos(40 * a) if 0.16 < h < 0.41 else 0.0)
    for y, g in ((0.03, 0.03), (0.13, 0.025), (0.45, 0.028), (0.56, 0.025), (0.70, 0.03)):
        k.torus(V((0, y, 0)), 1.815 if y < 0.6 else 1.785, g, brass if g >= 0.028 else gilt, UP, 64, 6)
    for i in range(16):
        a = tau * i / 16
        d = V((cos(a), 0, sin(a)))
        c = d * 1.80 + UP * 0.29
        k.scallop(c - UP * 0.09, UP, d, 0.14, 0.9, 4, gilt, rows=3, depth=0.01, cup=0.15)
        k.ellipsoid(c + d * 0.015, (0.03, 0.035, 0.03), pearl, 8, 5)
    # Four fluted stays climb the acrylic, with Deco collars and lamps.
    for i in (2, 6, 10, 14):
        a = tau * i / 16
        d = V((cos(a), 0, sin(a)))
        base = d * (r + 0.03)
        k.tube([base + UP * 0.67, base + UP * 7.42], 0.034, brass, 8)
        k.tube([base - d * 0.02 + UP * 0.77, base - d * 0.02 + UP * 7.36], 0.012, orchid, 5)
        for y in (1.4, 2.6, 5.2, 6.4):
            k.lathe(base + UP * y, [(0.0, -0.06), (0.04, -0.06), (0.05, -0.02), (0.05, 0.02), (0.04, 0.06),
                                    (0.0, 0.06)], gilt, 10)
        k.ellipsoid(base + d * 0.06 + UP * 3.95, (0.05, 0.07, 0.05), pearl, 8, 5)
        # Struts from the crown up into the vault.
        top = d * 1.72 + UP * 12.55
        foot = d * 2.63 + UP * 8.52
        k.tube([foot, top], [0.075, 0.05], ink, 10)
        k.tube([foot + (top - foot) * 0.02, top], [0.045, 0.03], brass, 8)
        for t in (0.25, 0.5, 0.75):
            c = foot.lerp(top, t)
            k.lathe(c, [(0.0, -0.05), (0.08, -0.05), (0.1, 0.0), (0.08, 0.05), (0.0, 0.05)], gilt, 10,
                    axis=(top - foot).normalized())
    # Pressure collar carrying the mezzanine brackets.
    k.lathe(V(), [(r + 0.005, 3.50), (1.83, 3.50), (1.86, 3.55), (1.86, 3.70), (1.83, 3.75), (r + 0.005, 3.75)],
            brass, 64, loop=True)
    k.torus(V((0, 3.625, 0)), 1.865, 0.018, gilt, UP, 64, 5)
    obj = k.build("TankMoldings")
    for p in k.v:
        if p.y < 2.2:
            assert V((p.x, 0, p.z)).length <= 1.846, ("plinth outside the tank island", tuple(p))
    export(obj, "tidal_tank_moldings.glb", (-2.7, -0.27, -2.7), (2.7, 12.6, 2.7), 40000)


BUILDERS = {"tidal_fish_kit": tidal_fish_kit, "tidal_coral_kit": tidal_coral_kit,
            "tidal_mezzanine_bridge": tidal_mezzanine_bridge,
            "tidal_shipwreck": tidal_shipwreck,
            "tidal_submersible": tidal_submersible,
            "tidal_pearl_console": tidal_pearl_console, "tidal_activity_console": tidal_activity_console,
            "tidal_dome_ribs": tidal_dome_ribs, "tidal_tank_moldings": tidal_tank_moldings}


if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
    for name in wanted:
        BUILDERS[name]()
