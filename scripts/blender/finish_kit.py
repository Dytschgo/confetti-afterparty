"""Mesh kit for scenery that shares the Neon hall's single painted surface.

Colours are the hall's own "rrggbbaa" dyes (game/scale/maps/neon/fabrication.gd):
alpha is a finish code read by finish.gdshader, so any number of paints still
draws in one call. Coordinates are Godot metres, Y up and +Z toward the viewer.
Normals are area weighted across every edge softer than the part's angle, which
rounds a one-step bevel and keeps the faces it joins flat.
"""
from math import cos, pi, radians, sin, tau

import bpy
import numpy as np

X, Y, Z = np.eye(3)
UP = np.eye(3)
FRONT = np.column_stack([X, Z, -Y])     # A lathe that faces the viewer.
SIDE = np.column_stack([-Z, X, -Y])     # A lathe lying along X.


def dye(code):
    return np.array([int(code[i:i+2], 16) / 255 for i in (0, 2, 4, 6)])


def shade(paint, k):
    return np.append(np.clip(paint[:3] * k, 0, 1), paint[3])


def mix(a, b, t):
    return np.append(a[:3] + (b[:3] - a[:3]) * min(max(t, 0), 1), a[3])


def turn_y(a):
    return np.array([[cos(a), 0, sin(a)], [0, 1, 0], [-sin(a), 0, cos(a)]])


def turn_x(a):
    return np.array([[1, 0, 0], [0, cos(a), -sin(a)], [0, sin(a), cos(a)]])


def turn_z(a):
    return np.array([[cos(a), -sin(a), 0], [sin(a), cos(a), 0], [0, 0, 1]])


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def looking(axis):
    """A frame with Y along the axis."""
    y = unit(axis)
    x = unit(np.cross(y, Z if abs(y[2]) < .9 else X))
    return np.column_stack([x, y, np.cross(x, y)])


def rounded(w, h, r, steps=3):
    """Outline of a rounded rectangle. r may differ per corner: ++, -+, --, +-."""
    rs = r if isinstance(r, (tuple, list)) else (r,) * 4
    out = []
    for i, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        q = min(rs[i], w*.49, h*.49)
        if q <= 0:
            out.append((sx*w/2, sy*h/2))
            continue
        for j in range(steps + 1):
            a = (i + j/steps) * pi/2
            out.append((sx*(w/2-q) + q*cos(a), sy*(h/2-q) + q*sin(a)))
    return out


def circle(r, n=16, ry=None):
    return [(r*cos(tau*i/n), (ry or r)*sin(tau*i/n)) for i in range(n)]


def star_outline(r, ratio=.47, points=5):
    return [(r*(ratio if i % 2 else 1)*cos(pi/2 + i*pi/points),
             r*(ratio if i % 2 else 1)*sin(pi/2 + i*pi/points)) for i in range(points*2)]


def ccw(path):
    path = [tuple(p) for p in path]
    area = sum(a[0]*b[1] - a[1]*b[0] for a, b in zip(path, path[1:] + path[:1]))
    return path if area > 0 else path[::-1]


def grow(path, d):
    """Offset a counterclockwise outline outward with mitred corners."""
    out = []
    n = len(path)
    for i in range(n):
        a, b, c = (np.array(path[(i+k) % n], float) for k in (-1, 0, 1))
        u, v = unit(b-a), unit(c-b)
        p, q = np.array((u[1], -u[0])), np.array((v[1], -v[0]))
        m = (p+q) / max(1 + p@q, .3)
        out.append(tuple(b + m*d))
    return out


class Kit:
    def __init__(self):
        self.position, self.normal, self.colour, self.sizes = [], [], [], []
        self.axes, self.at = np.eye(3), np.zeros(3)

    def pose(self, at=(0, 0, 0), axes=UP):
        self.at, self.axes = np.asarray(at, float), axes

    def part(self, points, faces, paint, angle=48, sheet=False, toward=None):
        """paint: one dye, one per face, or (per point) an array of dyes.
        Solids turn themselves outward. A sheet keeps its winding, or faces toward."""
        points = [np.asarray(p, float) for p in points]
        key = [tuple(np.round(p, 5)) for p in points]
        clean = []
        paints = []
        for i, f in enumerate(faces):
            ring = [v for k, v in enumerate(f) if key[v] != key[f[k-1]]]
            if len(ring) >= 3:
                clean.append(ring)
                paints.append(paint[i] if isinstance(paint, list) else None)
        normals = []
        for f in clean:
            n = np.zeros(3)
            for a, b in zip(f, f[1:] + f[:1]):
                n += np.cross(points[a], points[b])
            normals.append(n / 2)
        if toward is not None:
            if sum(normals) @ toward < 0:
                clean = [f[::-1] for f in clean]
                normals = [-n for n in normals]
        elif not sheet:
            middle = np.mean(points, axis=0)
            if sum((points[f[0]] - middle) @ n for f, n in zip(clean, normals)) < 0:
                clean = [f[::-1] for f in clean]
                normals = [-n for n in normals]
        flat = [unit(n) for n in normals]
        around = {}
        for i, f in enumerate(clean):
            for v in f:
                around.setdefault(key[v], []).append(i)
        limit = cos(radians(angle)) - 1e-6
        for i, f in enumerate(clean):
            if np.linalg.norm(normals[i]) < 1e-9:
                continue
            for v in f:
                n = sum(normals[j] for j in around[key[v]] if flat[j] @ flat[i] >= limit)
                self.position.append(self.axes @ points[v] + self.at)
                self.normal.append(self.axes @ unit(n))
                self.colour.append(paints[i] if paints[i] is not None else
                                   paint[v] if getattr(paint, "ndim", 1) == 2 else paint)
            self.sizes.append(len(f))

    def loft(self, rows, paint, closed=True, caps=True, angle=48, sheet=False, loop=False, toward=None):
        """Join equal rows. paint: a dye, one per band, or a function of (row, column)."""
        n = len(rows[0])
        points = [p for r in rows for p in r]
        bands = len(rows) if loop else len(rows)-1
        faces, paints = [], []
        listed = isinstance(paint, list)
        if listed and len(paint) != bands:
            raise ValueError(f"{len(paint)} dyes for {bands} bands")
        for j in range(bands):
            k = (j+1) % len(rows)
            for i in range(n if closed else n-1):
                q = (i+1) % n
                faces.append((j*n+i, j*n+q, k*n+q, k*n+i))
                paints.append(paint[j] if listed else paint)
        if caps and closed and not loop:
            faces += [tuple(reversed(range(n))), tuple(range((len(rows)-1)*n, len(rows)*n))]
            paints += [paint[0], paint[-1]] if listed else [paint, paint]
        if callable(paint):
            paints = np.array([paint(j, i) for j in range(len(rows)) for i in range(n)])
        self.part(points, faces, paints, angle, sheet, toward)

    def box(self, at, size, paint, bevel=.008, axes=UP):
        h = np.asarray(size, float) / 2
        b = min(bevel, *(h*.8))
        at = np.asarray(at, float)
        points, index = [], {}
        for s in np.ndindex(2, 2, 2):
            s = np.array(s)*2 - 1
            for k in range(3):
                p = s * (h - b)
                p[k] = s[k]*h[k]
                index[(*s, k)] = len(points)
                points.append(at + axes @ p)
        faces = []
        for k in range(3):
            i, j = (k+1) % 3, (k+2) % 3
            for s in (-1, 1):
                ring = []
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    c = [0]*3
                    c[k], c[i], c[j] = s, u, v
                    ring.append(index[(*c, k)])
                faces.append(tuple(ring if s > 0 else ring[::-1]))
            for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                c, d = [0]*3, [0]*3
                c[k], c[i], c[j] = -1, u, v
                d[k], d[i], d[j] = 1, u, v
                ring = (index[(*c, i)], index[(*d, i)], index[(*d, j)], index[(*c, j)])
                faces.append(ring if u*v < 0 else ring[::-1])
        for s in np.ndindex(2, 2, 2):
            s = np.array(s)*2 - 1
            ring = tuple(index[(*s, k)] for k in range(3))
            faces.append(ring if s[0]*s[1]*s[2] > 0 else ring[::-1])
        self.part(points, faces, paint)

    def bar(self, a, b, width, paint, depth=None, bevel=None):
        a, b = np.asarray(a, float), np.asarray(b, float)
        self.box((a+b)/2, (width, np.linalg.norm(b-a), depth or width), paint,
                 width*.2 if bevel is None else bevel, looking(b-a))

    def slab(self, at, outline, depth, paint, bevel=.008, u=X, v=Y, face=None, edge=None, angle=48):
        """An extruded outline in the u, v plane, with its far face at +depth/2."""
        path = ccw(outline)
        at, n = np.asarray(at, float), np.cross(u, v)
        h = depth/2
        def row(inset, z):
            return [at + u*x + v*y + n*z for x, y in (grow(path, -inset) if inset else path)]
        if bevel:
            b = min(bevel, h*.9)
            rows = [row(b, -h), row(0, -h+b), row(0, h-b), row(b, h)]
            paints = [paint, edge if edge is not None else paint, face if face is not None else paint]
        else:
            rows, paints = [row(0, -h), row(0, h)], [edge if edge is not None else paint]
        n_side = len(path)
        faces = [(j*n_side+i, j*n_side+(i+1) % n_side, (j+1)*n_side+(i+1) % n_side, (j+1)*n_side+i)
                 for j in range(len(rows)-1) for i in range(n_side)]
        colours = [p for p in paints for _ in range(n_side)]
        faces += [tuple(reversed(range(n_side))), tuple(range((len(rows)-1)*n_side, len(rows)*n_side))]
        colours += [paint, face if face is not None else paint]
        self.part([p for r in rows for p in r], faces, colours, angle)

    def flat(self, at, outline, paint, u=X, v=Y):
        """Paint on a surface: one face along u x v."""
        at = np.asarray(at, float)
        path = ccw(outline)
        self.part([at + u*x + v*y for x, y in path], [tuple(range(len(path)))], paint, sheet=True)

    def rim(self, at, outline, profile, paints, u=X, v=Y, angle=40):
        """Sweep (outward, forward) round an outline: frames, trims and gaskets."""
        at, n = np.asarray(at, float), np.cross(u, v)
        path = ccw(outline)
        rows = [[at + u*x + v*y + n*z for x, y in (grow(path, o) if o else path)] for o, z in profile]
        count = len(path)
        faces, colours = [], []
        for j in range(len(rows)-1):
            for i in range(count):
                q = (i+1) % count
                faces.append(((j+1)*count+i, (j+1)*count+q, j*count+q, j*count+i))
                colours.append(paints[j] if isinstance(paints, list) else paints)
        self.part([p for r in rows for p in r], faces, colours, angle, sheet=True)

    def lathe(self, at, profile, paint, n=16, axes=UP, start=0.0, end=tau, angle=40, squash=1.0):
        """Turn (radius, height) points about Y. paint: a dye or one per step."""
        at = np.asarray(at, float)
        whole = end-start > tau-1e-6
        count = n if whole else n+1
        rows = []
        for r, h in profile:
            rows.append([at + axes @ np.array((r*cos(start+(end-start)*i/n), h,
                         squash*r*sin(start+(end-start)*i/n))) for i in range(count)])
        self.loft(rows, paint, closed=whole, caps=False, angle=angle)

    def ball(self, at, r, paint, n=14, rows=8, axes=UP, low=-1.0, high=1.0):
        """An ellipsoid, or a slice of one between two heights."""
        rx, ry, rz = r if isinstance(r, (tuple, list)) else (r, r, r)
        at = np.asarray(at, float)
        from math import asin
        a, b = asin(low), asin(high)
        rings = []
        for j in range(rows+1):
            t = a + (b-a)*j/rows
            rings.append([at + axes @ np.array((rx*cos(t)*cos(tau*i/n), ry*sin(t), rz*cos(t)*sin(tau*i/n)))
                          for i in range(n)])
        f = (lambda j, i: paint(sin(a+(b-a)*j/rows))) if callable(paint) else paint
        self.loft(rings, f, caps=False, angle=80)

    def tube(self, path, r, paint, n=8, loop=False, caps=True):
        path = [np.asarray(p, float) for p in path]
        radii = r if isinstance(r, (list, tuple)) else [r]*len(path)
        count = len(path)
        rows = []
        side = None
        for i, p in enumerate(path):
            a = path[(i-1) % count] if loop or i else p
            b = path[(i+1) % count] if loop or i+1 < count else p
            t = unit(b-a)
            if side is None:
                side = looking(t)[:, 0]
            side = unit(side - t*(side @ t))
            up = np.cross(t, side)
            rows.append([p + radii[i]*(side*cos(tau*j/n) + up*sin(tau*j/n)) for j in range(n)])
        self.loft(rows, paint, caps=caps and not loop, angle=60, loop=loop)

    def ring(self, at, radius, wire, paint, n=24, m=6, axes=UP, start=0, end=tau, squash=1.0):
        at = np.asarray(at, float)
        whole = end-start > tau-1e-6
        path = [at + axes @ np.array((radius*cos(start+(end-start)*i/n), 0,
                radius*squash*sin(start+(end-start)*i/n))) for i in range(n if whole else n+1)]
        self.tube(path, wire, paint, m, whole)

    def star(self, at, r, depth, light, dark, u=X, v=Y, back=.0, ratio=.46, points=5):
        """A folded star with a ridge along every arm, alternately lit and shaded."""
        at, n = np.asarray(at, float), np.cross(u, v)
        path = star_outline(r, ratio, points)
        count = len(path)
        ps = [at + u*x + v*y for x, y in path] + [at + n*depth]
        faces = [(i, (i+1) % count, count) for i in range(count)]
        paints = [light if i % 2 else dark for i in range(count)]
        if back:
            base = len(ps)
            ps += [at + u*x + v*y - n*back for x, y in path]
            faces += [(base+i, base+(i+1) % count, (i+1) % count, i) for i in range(count)]
            paints += [dark]*count
        self.part(ps, faces, paints, 3, sheet=True)

    def globe(self, at, r, hot, warm, n=10, rows=5, axes=UP, low=-1.0):
        """A lamp, warmer toward the socket at its lower pole."""
        self.ball(at, r, lambda h: mix(warm, hot, h*.8+.72), n, rows, axes, low)

    def socketed(self, at, r, hot, warm, brass, axes=UP):
        """A marquee lamp seated on a surface, its hidden back left off."""
        self.lathe(at, [(r*.86, 0), (r*.86, r*.22), (r*.58, r*.72)], brass, 8, axes)
        self.globe(np.asarray(at, float) + axes @ (0, r*1.45, 0), r, hot, warm, 10, 4, axes, -.72)


def write(path, kits):
    """Export {name: Kit} as separate meshes carrying the dyes in COLOR_0."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = bpy.data.materials.new("Neon finish")
    for name, kit in kits.items():
        data = bpy.data.meshes.new(name)
        # Share a vertex only where position, normal and colour all agree.
        table = np.round(np.hstack([kit.position, kit.normal, kit.colour]), 5)
        _, first, shared = np.unique(table, axis=0, return_index=True, return_inverse=True)
        shared = shared.ravel()
        faces, k = [], 0
        for size in kit.sizes:
            faces.append(tuple(int(v) for v in shared[k:k+size]))
            k += size
        data.from_pydata([(x, -z, y) for x, y, z in (kit.position[i] for i in first)], [], faces)
        paint = data.color_attributes.new("Finish", "FLOAT_COLOR", "CORNER")
        paint.data.foreach_set("color", np.asarray(kit.colour, dtype=np.float32).ravel())
        data.color_attributes.active_color = paint
        data.materials.append(material)
        data.polygons.foreach_set("use_smooth", [True]*len(faces))
        data.normals_split_custom_set([(x, -z, y) for x, y, z in kit.normal])
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        triangles = sum(s-2 for s in kit.sizes)
        print(f"  {name}: {triangles} triangles, {len(first)} vertices")
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_texcoords=False, export_normals=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True)
    print(f"VERIFIED {path.name} {path.stat().st_size:,} bytes")
