"""Standalone campaign props: mail cutter, sweeper, cockpit, marquee, sack, plaques.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
    --python-exit-code 1 --python scripts/blender/campaign_props_rebuild.py [-- mail_ship ...]

Everything is authored in the owning script's own Godot coordinates (+Y up),
so the numbers below are what the game sees. COLOR_0 carries sRGB values with
baked occlusion: every consumer sets vertex_color_is_srgb. Material names are
the contract with the game scripts, which route surfaces by them.
The envelopes asserted here mirror the read-only focused tests.
"""
from math import cos, sin, tan, pi, tau, sqrt, radians
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import material, point  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/rebuild"
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


# ------------------------------------------------------------------ toolkit
GLASS_PANE = "2c6478"


def rgb(value):
    return tuple(c / 255 for c in bytes.fromhex(value))


def to_linear(c):
    return c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def to_srgb(c):
    return c * 12.92 if c < 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def table(points, x):
    """Piecewise smooth lookup through (x, y) knots."""
    if x <= points[0][0]:
        return points[0][1]
    for i in range(len(points) - 1):
        (x0, y0), (x1, y1) = points[i], points[i + 1]
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return points[-1][1]


def basis(axis):
    w = V(axis).normalized()
    ref = Y if abs(w.y) < 0.9 else X
    u = ref.cross(w).normalized()
    return u, w.cross(u), w


class Part:
    """One named mesh. Primitives keep their own vertices, so edges between
    primitives stay crisp and curved primitives stay smooth."""

    def __init__(self, name, res=1.0):
        self.name, self.res = name, res
        self.v, self.faces = [], []  # faces: (indices, colour, material, smooth)

    def add(self, pts, faces, color, mat="enamel", smooth=True, closed=False, double=False):
        base = len(self.v)
        pts = [V(p) for p in pts]
        self.v.extend(pts)
        clean = []
        for f in faces:
            ids = []
            for i in f:
                if not ids or (pts[i] - pts[ids[-1]]).length > 1e-6:
                    ids.append(i)
            if len(ids) > 2 and (pts[ids[0]] - pts[ids[-1]]).length <= 1e-6:
                ids.pop()
            if len(ids) < 3:
                continue
            area = V((0, 0, 0))
            for k in range(1, len(ids) - 1):
                area += (pts[ids[k]] - pts[ids[0]]).cross(pts[ids[k + 1]] - pts[ids[0]])
            if area.length > 2e-7:
                clean.append(ids)
        if closed:
            volume = 0.0
            mid = sum(pts, V((0, 0, 0))) / len(pts)
            for f in clean:
                for k in range(1, len(f) - 1):
                    volume += (pts[f[0]] - mid).dot((pts[f[k]] - mid).cross(pts[f[k + 1]] - mid))
            if volume < 0:
                clean = [list(reversed(f)) for f in clean]
        for f in clean:
            centre = sum((pts[i] for i in f), V((0, 0, 0))) / len(f)
            paint = color(centre) if callable(color) else color
            self.faces.append(([base + i for i in f], paint, mat, smooth))
        if double:
            back = len(self.v)
            self.v.extend(pts)
            for f in clean:
                centre = sum((pts[i] for i in f), V((0, 0, 0))) / len(f)
                paint = color(centre) if callable(color) else color
                self.faces.append(([back + i for i in reversed(f)], paint, mat, smooth))

    def rings(self, rings, color, mat="enamel", smooth=True, loop=False, cap0=False, cap1=False,
              closed=None, double=False):
        """Skin consecutive equal-length rings. A one-point ring is an apex."""
        pts, ids, faces = [], [], []
        for ring in rings:
            ids.append(list(range(len(pts), len(pts) + len(ring))))
            pts.extend(ring)
        pairs = [(i, i + 1) for i in range(len(rings) - 1)] + ([(len(rings) - 1, 0)] if loop else [])
        for a, b in pairs:
            A, B = ids[a], ids[b]
            n = max(len(A), len(B))
            for j in range(n):
                k = (j + 1) % n
                faces.append((A[j % len(A)], A[k % len(A)], B[k % len(B)], B[j % len(B)]))
        for flag, ring in ((cap0, rings[0]), (cap1, rings[-1])):
            if flag and len(ring) > 2:
                start = len(pts)
                pts.extend(ring)
                order = list(range(len(ring)))
                if ring is rings[-1] and flag is cap1:
                    order.reverse()
                faces.append(tuple(start + j for j in reversed(order)))
        if closed is None:
            closed = loop or ((cap0 or len(rings[0]) == 1) and (cap1 or len(rings[-1]) == 1))
        self.add(pts, faces, color, mat, smooth, closed, double)

    def lathe(self, center, axis, profile, color, mat="enamel", seg=24, smooth=True, cap0=True,
              cap1=True, loop=False, phase=0.0):
        """profile is (radius, height along axis)."""
        if self.res < 1:
            seg = max(8, 4 * round(seg * self.res / 4))
        c = V(center)
        u, v, w = basis(axis)
        rings = []
        for r, h in profile:
            if r < 1e-6:
                rings.append([c + w * h])
            else:
                rings.append([c + w * h + r * (cos(phase + tau * j / seg) * u + sin(phase + tau * j / seg) * v)
                              for j in range(seg)])
        self.rings(rings, color, mat, smooth, loop, cap0 and not loop, cap1 and not loop, closed=True)

    def cyl(self, center, axis, radius, depth, color, mat="enamel", seg=16, bevel=None):
        b = (min(radius, depth) * 0.16 if self.res == 1 else 0) if bevel is None else bevel
        h = depth / 2
        profile = [(radius - b, -h), (radius, -h + b), (radius, h - b), (radius - b, h)] if b > 0 else \
            [(radius, -h), (radius, h)]
        self.lathe(center, axis, profile, color, mat, seg)

    def torus(self, center, axis, radius, wire, color, mat="metal", seg=24, sides=6, stripes=None):
        if self.res < 1 and stripes is None:
            seg, sides = max(12, round(seg * self.res)), max(4, round(sides * self.res))
        c = V(center)
        u, v, w = basis(axis)
        rings = []
        for j in range(seg):
            a = tau * j / seg
            d = u * cos(a) + v * sin(a)
            rings.append([c + d * (radius + wire * cos(tau * k / sides)) + w * wire * sin(tau * k / sides)
                          for k in range(sides)])
        if stripes is None:
            self.rings(rings, color, mat, loop=True)
            return
        for j in range(seg):
            self.rings([rings[(j + 1) % seg], rings[j]], stripes(j), mat, closed=False)

    def tube(self, path, radius, color, mat="enamel", sides=8, caps=True, loop=False, smooth=True):
        if self.res < 1:
            sides = max(3, round(sides * self.res))
        path = [V(p) for p in path]
        n = len(path)
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * n
        rings, u = [], None
        for i, p in enumerate(path):
            a = path[i - 1] if (i or loop) else p
            b = path[(i + 1) % n] if (i < n - 1 or loop) else p
            t = (b - a).normalized()
            if u is None:
                u = basis(t)[0]
            u = (u - t * u.dot(t)).normalized()
            v = t.cross(u)
            rings.append([p + radii[i] * (cos(tau * j / sides) * u + sin(tau * j / sides) * v)
                          for j in range(sides)])
        self.rings(rings, color, mat, smooth, loop, caps and not loop, caps and not loop, closed=True)

    def ball(self, center, radii, color, mat="enamel", seg=12, rows=8):
        if self.res < 1:
            seg, rows = max(6, round(seg * self.res)), max(3, round(rows * self.res))
        c = V(center)
        rx, ry, rz = radii if isinstance(radii, (list, tuple)) else (radii,) * 3
        rings = [[c - Y * ry]]
        for i in range(1, rows):
            th = pi * i / rows
            rings.append([c + V((rx * sin(th) * cos(tau * j / seg), -ry * cos(th),
                                 rz * sin(th) * sin(tau * j / seg))) for j in range(seg)])
        rings.append([c + Y * ry])
        self.rings(rings, color, mat)

    def chip(self, center, size, color, mat="enamel"):
        """Twelve triangles, for stitches and ticks too small to round."""
        c = V(center)
        hx, hy, hz = (v / 2 for v in size)
        pts = [c + V((sx * hx, sy * hy, sz * hz)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        self.add(pts, faces, color, mat, False, True)

    def rbox(self, center, size, color, mat="enamel", r=0.02, seg=1, rot=None):
        """A box with properly rounded edges and corners."""
        c = V(center)
        half = [s / 2 for s in size]
        r = max(1e-4, min(r, min(half) * 0.95))
        if self.res < 1:
            self._chamfer(c, half, r, color, mat, rot)
            return
        axes = []
        for h in half:
            inner = h - r
            arc = [r * tan(pi / 4 * k / seg) for k in range(seg + 1)]
            values = [-inner - t for t in reversed(arc)] + [inner + t for t in arc]
            axes.append(values)
        pts, faces, seen = [], [], {}

        def vertex(p):
            q = [max(-(half[i] - r), min(half[i] - r, p[i])) for i in range(3)]
            d = V([p[i] - q[i] for i in range(3)])
            out = V(q) + d.normalized() * r
            key = tuple(round(x, 6) for x in out)
            if key not in seen:
                seen[key] = len(pts)
                local = rot @ out if rot is not None else out
                pts.append(c + local)
            return seen[key]

        for axis in range(3):
            a, b = [i for i in range(3) if i != axis]
            for side in (-1, 1):
                for i in range(len(axes[a]) - 1):
                    for j in range(len(axes[b]) - 1):
                        quad = []
                        for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                            p = [0.0, 0.0, 0.0]
                            p[axis] = side * half[axis]
                            p[a], p[b] = axes[a][i + di], axes[b][j + dj]
                            quad.append(vertex(p))
                        faces.append(tuple(quad))
        # Orient each face away from the box centre (the solid is convex).
        fixed = []
        for f in faces:
            a, b, cc, d = (pts[i] for i in f)
            normal = (cc - a).cross(d - b)
            mid = (a + b + cc + d) / 4 - c
            fixed.append(f if normal.dot(mid) >= 0 else tuple(reversed(f)))
        self.add(pts, fixed, color, mat)

    def _chamfer(self, c, half, r, color, mat, rot):
        """The 44 triangle rounded box for budgeted parts."""
        pts, index, faces = [], {}, []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    sign = (sx, sy, sz)
                    for axis in range(3):
                        out = V([sign[i] * (half[i] if i == axis else half[i] - r) for i in range(3)])
                        index[(sign, axis)] = len(pts)
                        pts.append(c + (rot @ out if rot is not None else out))
        for axis in range(3):
            a, b = [i for i in range(3) if i != axis]
            for side in (-1, 1):
                quad = []
                for da, db in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    sign = [0, 0, 0]
                    sign[axis], sign[a], sign[b] = side, da, db
                    quad.append(index[(tuple(sign), axis)])
                faces.append(quad)
            for da in (-1, 1):
                for db in (-1, 1):
                    ends = []
                    for along in (-1, 1):
                        sign = [0, 0, 0]
                        sign[axis], sign[a], sign[b] = along, da, db
                        ends.append(tuple(sign))
                    faces.append([index[(ends[0], a)], index[(ends[1], a)], index[(ends[1], b)], index[(ends[0], b)]])
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    faces.append([index[((sx, sy, sz), axis)] for axis in range(3)])
        fixed = []
        for f in faces:
            normal = (pts[f[1]] - pts[f[0]]).cross(pts[f[2]] - pts[f[0]])
            mid = sum((pts[i] for i in f), V((0, 0, 0))) / len(f) - c
            fixed.append(f if normal.dot(mid) >= 0 else list(reversed(f)))
        self.add(pts, fixed, color, mat)

    def prism(self, outline, z0, z1, color, mat="enamel", bevel=0.006, origin=(0, 0, 0), u=X, v=Y):
        """Extrude a 2D outline from depth z0 to z1 with a chamfer on the z1 face."""
        o, u, v = V(origin), V(u), V(v)
        n = u.cross(v).normalized()
        area = sum(outline[i - 1][0] * outline[i][1] - outline[i][0] * outline[i - 1][1]
                   for i in range(len(outline)))
        if area < 0:
            outline = list(reversed(outline))

        def inset(amount):
            out = []
            for i, p in enumerate(outline):
                a, b, c = V((*outline[i - 1], 0)), V((*p, 0)), V((*outline[(i + 1) % len(outline)], 0))
                n0 = V((-(b - a).y, (b - a).x, 0)).normalized()
                n1 = V((-(c - b).y, (c - b).x, 0)).normalized()
                m = (n0 + n1) / max(0.4, 1 + n0.dot(n1))
                out.append((p[0] + m.x * amount, p[1] + m.y * amount))
            return out

        def ring(shape, depth):
            return [o + u * x + v * y + n * depth for x, y in shape]

        sign = 1 if z1 > z0 else -1
        b = min(bevel, abs(z1 - z0) * 0.6)
        rings = [ring(outline, z0), ring(outline, z1 - sign * b)]
        if b > 0:
            rings.append(ring(inset(b), z1))
        pts, faces = [], []
        for r in rings:
            pts.extend(r)
        count = len(outline)
        for k in range(len(rings) - 1):
            for j in range(count):
                m = (j + 1) % count
                faces.append((k * count + j, k * count + m, (k + 1) * count + m, (k + 1) * count + j))
        for k, flip in ((0, True), (len(rings) - 1, False)):
            shape = inset(b) if (k and b > 0) else outline
            for tri in tessellate_polygon([[V((x, y, 0)) for x, y in shape]]):
                a, bb, cc = (shape[i] for i in tri)
                if (bb[0] - a[0]) * (cc[1] - a[1]) - (bb[1] - a[1]) * (cc[0] - a[0]) < 0:
                    tri = (tri[0], tri[2], tri[1])
                if flip:
                    tri = (tri[0], tri[2], tri[1])
                faces.append(tuple(k * count + i for i in tri))
        self.add(pts, faces, color, mat, True, True)

    def sheet(self, grid, color, mat="enamel", smooth=True, double=False):
        pts, faces = [], []
        cols = len(grid[0])
        for row in grid:
            pts.extend(row)
        for i in range(len(grid) - 1):
            for j in range(cols - 1):
                a = i * cols + j
                faces.append((a, a + 1, a + cols + 1, a + cols))
        self.add(pts, faces, color, mat, smooth, False, double)

    def triangles(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def bounds(self):
        used = {i for f in self.faces for i in f[0]}
        return (V([min(self.v[i][a] for i in used) for a in range(3)]),
                V([max(self.v[i][a] for i in used) for a in range(3)]))


def chamfered(x, y, cx, cy, c):
    """Eight-cornered Art-Deco plate outline."""
    return [(cx - x + c, cy - y), (cx + x - c, cy - y), (cx + x, cy - y + c), (cx + x, cy + y - c),
            (cx + x - c, cy + y), (cx - x + c, cy + y), (cx - x, cy + y - c), (cx - x, cy - y + c)]


def rounded(x, y, cx, cy, r, steps=3):
    out = []
    for corner, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for k in range(steps + 1):
            a = (corner + k / steps) * pi / 2
            out.append((cx + sx * (x - r) + r * cos(a), cy + sy * (y - r) + r * sin(a)))
    return out


# ------------------------------------------------------------------ export

def corner_normals(part):
    """Area weighted normals, hard where faces meet beyond 50 degrees."""
    normals, touching = [], {}
    for index, (ids, _, _, _) in enumerate(part.faces):
        n = V((0, 0, 0))
        for k in range(1, len(ids) - 1):
            n += (part.v[ids[k]] - part.v[ids[0]]).cross(part.v[ids[k + 1]] - part.v[ids[0]])
        normals.append(n)
        for i in ids:
            touching.setdefault(i, []).append(index)
    units = [n.normalized() for n in normals]
    limit = cos(radians(50))
    out = []
    for index, (ids, _, _, smooth) in enumerate(part.faces):
        row = []
        for i in ids:
            if not smooth:
                row.append(units[index])
                continue
            total = V((0, 0, 0))
            for other in touching[i]:
                if units[other].dot(units[index]) > limit:
                    total += normals[other]
            row.append(total.normalized())
        out.append(row)
    return out


def hemisphere(count):
    result = []
    for i in range(count):
        r = sqrt((i + 0.5) / count)
        a = i * 2.399963
        result.append((r * cos(a), r * sin(a), sqrt(max(0.0, 1 - r * r))))
    return result


RAYS = hemisphere(20)


class Shade:
    """occlusion strength and reach; an optional key light for unshaded sets."""

    def __init__(self, strength=0.45, reach=0.2, light=None):
        self.strength, self.reach = strength, reach
        self.light = V(light).normalized() if light else None


def occluders(parts):
    verts, faces = [], []
    for part in parts:
        base = len(verts)
        verts.extend(part.v)
        faces.extend([[base + i for i in f[0]] for f in part.faces])
    return BVHTree.FromPolygons(verts, faces)


def bake(part, tree, shade, normals):
    cache, colors = {}, []
    for (ids, paint, _, _), row in zip(part.faces, normals):
        out = []
        for i, n in zip(ids, row):
            p = part.v[i]
            key = (round(p.x, 4), round(p.y, 4), round(p.z, 4), round(n.x, 1), round(n.y, 1), round(n.z, 1))
            if key not in cache:
                u, v, _ = basis(n)
                hit = 0.0
                for a, b, c in RAYS:
                    found = tree.ray_cast(p + n * 0.003, u * a + v * b + n * c, shade.reach)
                    if found[0] is not None:
                        hit += 1.0 - 0.5 * found[3] / shade.reach
                k = 1.0 - shade.strength * hit / len(RAYS)
                if shade.light:
                    k *= 0.70 + 0.44 * max(0.0, n.dot(shade.light)) + 0.05 * n.y
                cache[key] = k
            k = cache[key]
            out.append(tuple(to_srgb(min(1.0, to_linear(c) * k)) for c in rgb(paint)))
        colors.append(out)
    return colors


MATERIALS = {
    # name: (preview colour, metallic, roughness, emission)
    "enamel": ("ffffff", 0.05, 0.55, 0), "metal": ("ffffff", 0.45, 0.32, 0), "glass": ("ffffff", 0.0, 0.2, 0),
    "cloth": ("ffffff", 0.0, 0.62, 0), "hull": ("ffffff", 0.05, 0.55, 0), "paint": ("ffffff", 0.0, 0.6, 0),
    "brass": ("e6b56f", 0.67, 0.32, 0), "lacquer": ("123134", 0.15, 0.32, 0), "neon": ("75f6df", 0.0, 0.32, 1),
    "gold": ("ffc06b", 0.46, 0.34, 0.2), "inlay": ("11272e", 0.1, 0.34, 0), "velvet": ("8d2740", 0.0, 0.82, 0),
}


def export(filename, parts, shade=None, together=None, budget=60000):
    """shade bakes COLOR_0. together maps a part name to the parts that occlude it."""
    colored = shade is not None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = {}
    total = 0
    for part in parts:
        mesh = bpy.data.meshes.new(part.name)
        mesh.from_pydata([point(p) for p in part.v], [], [f[0] for f in part.faces])
        names = []
        for _, _, mat, _ in part.faces:
            if mat not in names:
                names.append(mat)
        for name in names:
            if name not in made:
                made[name] = material(name, *MATERIALS[name])
            mesh.materials.append(made[name])
        mesh.polygons.foreach_set("material_index", [names.index(f[2]) for f in part.faces])
        mesh.polygons.foreach_set("use_smooth", [True] * len(part.faces))
        assert len(mesh.polygons) == len(part.faces), part.name
        normals = corner_normals(part)
        if colored:
            colors = bake(part, occluders((together or {}).get(part.name, [part])), shade, normals)
            layer = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
            layer.data.foreach_set("color", [c for face in colors for rgb_ in face for c in (*rgb_, 1.0)])
            mesh.color_attributes.active_color = layer
            mesh.color_attributes.render_color_index = 0
        mesh.normals_split_custom_set([point(n) for row in normals for n in row])
        mesh.update()
        obj = bpy.data.objects.new(part.name, mesh)
        bpy.context.collection.objects.link(obj)
        assert obj.name == part.name
        low, high = part.bounds()
        total += part.triangles()
        print(f"PROP {filename}:{part.name} {part.triangles()} tris, materials {names}, "
              f"low {tuple(round(x, 3) for x in low)} high {tuple(round(x, 3) for x in high)}", flush=True)
    assert total <= budget, f"{filename} {total} > {budget}"
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / filename
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_materials="EXPORT", export_normals=True, export_texcoords=False,
                              export_vertex_color="ACTIVE" if colored else "NONE",
                              export_animations=False, export_cameras=False, export_lights=False)
    assert path.exists() and path.stat().st_size > 1024, path
    print(f"PROP wrote {path} ({path.stat().st_size} bytes, {total} tris)", flush=True)


def inside(part, low, high):
    a, b = part.bounds()
    assert all(a[i] >= low[i] - 1e-5 for i in range(3)), (part.name, "low", a, low)
    assert all(b[i] <= high[i] + 1e-5 for i in range(3)), (part.name, "high", b, high)


# ================================================================ mail cutter
# +X is the bow. Parcels stack on the aft deck at y >= 1.41, |z| <= 0.95.

INK, BLUE, RED, GOLD, CREAM, GLASS = "102f44", "126488", "e8492f", "f4ad43", "f6e7bf", "68dbe4"
MAHOGANY, TIMBER, TEAK, TEAK2, HEMP = "7c3f28", "9c5732", "c48a52", "b1773f", "d9b47a"
BRASS, BRASS_HI, DARK = "d39b47", "ffd788", "14202e"

BEAM = [(-3.1, 0.80), (-2.86, 1.10), (-2.55, 1.25), (-2.3, 1.31), (-0.8, 1.33), (0.6, 1.32), (1.35, 1.29),
        (1.8, 1.22), (2.25, 1.10), (2.65, 0.93), (3.0, 0.70), (3.3, 0.45), (3.5, 0.24), (3.64, 0.05)]
SECTION = [(-0.84, 0.05), (-0.77, 0.48), (-0.62, 0.66), (-0.38, 0.79), (-0.05, 0.86), (0.24, 0.89),
           (0.36, 0.905), (0.70, 0.93), (1.06, 0.965), (1.14, 0.985), (1.25, 0.99), (1.39, 1.0)]


def sheer(x):
    return 0.075 * max(0.0, x - 1.15) ** 2 + 0.03 * max(0.0, -2.3 - x) ** 2


def hull(x, y, side, proud=0.0):
    """Point on the flared, raked hull at design station x and height y."""
    t = max(0.0, min(1.0, (y + 0.84) / 2.23))
    flare = 1.0 + 1.5 * smoothstep(0.9, 3.3, x)
    half = table(BEAM, x) * table(SECTION, y) ** flare
    reach = (0.80 + 0.20 * t) if x > 0 else (0.88 + 0.12 * t)
    return V((x * reach, y + sheer(x) * t, side * (half + proud)))


def cutter():
    part = Part("Cutter")
    mat = "hull"
    stations = [-3.1, -2.98, -2.86, -2.62, -2.3, -1.8, -1.2, -0.6, 0.0, 0.6, 1.15, 1.5, 1.85, 2.15, 2.45,
                2.72, 2.95, 3.15, 3.32, 3.47, 3.58, 3.64]
    heights = [h for h, _ in SECTION]
    bands = [RED, RED, RED, RED, RED, CREAM, BLUE, BLUE, BRASS, INK, CREAM]
    for side in (-1, 1):
        for i, color in enumerate(bands):
            run = stations[::side]  # keeps both sides wound outward
            part.sheet([[hull(x, heights[i], side) for x in run],
                        [hull(x, heights[i + 1], side) for x in run]], color, mat)
    # Transom, keel plank and a gilt stem post close the loft.
    for i, color in enumerate(bands):
        part.sheet([[hull(-3.1, heights[i], -1), hull(-3.1, heights[i], 1)],
                    [hull(-3.1, heights[i + 1], -1), hull(-3.1, heights[i + 1], 1)]], color, mat, False)
    part.sheet([[hull(x, -0.84, -1) for x in stations], [hull(x, -0.84, 1) for x in stations]], RED, mat)
    part.tube([hull(3.64, h, 0) + V((0.015, 0, 0)) for h in heights[1:]] + [hull(3.64, 1.39, 0) + V((0.03, 0.13, 0))],
              0.052, BRASS, mat, 8)
    part.ball(hull(3.64, 1.39, 0) + V((0.03, 0.17, 0)), 0.07, BRASS_HI, mat, 10, 6)
    # Lengthwise teak planking with dark seams.
    lanes = 16
    for j in range(lanes):
        rows = []
        for k in (j + 0.955, j + 0.045):
            f = k / lanes * 2 - 1
            rows.append([V((hull(x, 1.39, 1).x, 1.385 + sheer(x), f * table(BEAM, x) * 0.99)) for x in stations])
        part.sheet(rows, TEAK if j % 3 else TEAK2, mat, False)
    part.sheet([[V((hull(x, 1.39, 1).x, 1.372 + sheer(x), s * table(BEAM, x) * 0.99)) for x in stations]
                for s in (1, -1)], "4a2b1e", mat, False)
    for side in (-1, 1):
        # Gunwale cap, timber rub strake and its brass bead follow the sheer.
        part.tube([hull(x, 1.39, side, 0.005) + V((0, 0.012, 0)) for x in stations], 0.042, MAHOGANY, mat, 8)
        part.tube([hull(x, 1.10, side, 0.022) for x in stations], 0.056, TIMBER, mat, 8)
        part.tube([hull(x, 1.10, side, 0.078) for x in stations[:-1]], 0.014, BRASS_HI, mat, 6)
        # Scroll flourish on the bow.
        scroll = []
        for k in range(22):
            a = k / 21 * 3.6 * pi / 2
            r = 0.17 * (1 - k / 30)
            x = 2.55 - 0.3 * (k / 21) + r * cos(a)
            scroll.append(hull(x, 0.80 + r * sin(a) * 0.9, side, 0.012))
        part.tube(scroll, 0.016, BRASS_HI, mat, 5)
        part.tube([hull(x, 0.80, side, 0.012) for x in (-2.55, -1.6, -0.5, 0.5, 1.4, 2.25)], 0.013, BRASS_HI, mat, 5)
        # Portholes: brass flange, dark glass, a glint and eight studs.
        for x in (-1.98, -1.27, -0.56, 1.55, 2.08):
            c = hull(x, 0.60, side)
            along = hull(x + 0.05, 0.60, side) - hull(x - 0.05, 0.60, side)
            up = hull(x, 0.66, side) - hull(x, 0.54, side)
            n = along.cross(up).normalized()
            if n.z * side < 0:
                n = -n
            part.cyl(c + n * 0.012, n, 0.135, 0.03, INK, mat, 20)
            part.torus(c + n * 0.035, n, 0.135, 0.030, BRASS, mat, 20, 6)
            u, v, _ = basis(n)
            part.tube([c + n * 0.031 + (u * cos(a) + v * sin(a)) * 0.078 for a in (0.5, 0.95, 1.4, 1.85)],
                      0.011, GLASS, mat, 5)
            for k in range(8):
                a = tau * k / 8
                part.ball(c + n * 0.065 + (u * cos(a) + v * sin(a)) * 0.137, 0.014, BRASS_HI, mat, 6, 4)
        # Striped life ring with its grab line.
        hub = V((0.71, 0.66, side * 1.355))
        part.torus(hub, Z, 0.275, 0.082, CREAM, mat, 32, 10,
                   stripes=lambda j: RED if j % 8 < 3 else CREAM)
        line = []
        for k in range(33):
            a = tau * k / 32
            r = 0.36 + 0.028 * abs(sin(a * 2))
            line.append(hub + V((r * cos(a), r * sin(a), side * 0.02)))
        part.tube(line[:-1], 0.013, HEMP, mat, 5, loop=True)
        for a in (pi / 4, 3 * pi / 4, 5 * pi / 4, 7 * pi / 4):
            part.torus(hub + V((0.275 * cos(a), 0.275 * sin(a), 0)), V((-sin(a), cos(a), 0)), 0.086, 0.016,
                       BRASS_HI, mat, 16, 5)
        # Turned brass stanchions and a rail beside the parcel deck.
        rail = [V((x, 1.70, side * 1.17)) for x in (-2.66, -2.0, -1.34, -0.68, -0.32)]
        part.tube(rail, 0.030, BRASS_HI, mat, 8)
        for p in rail:
            part.lathe((p.x, 1.39, p.z), Y, [(0.055, 0), (0.026, 0.035), (0.020, 0.13), (0.034, 0.17),
                                             (0.020, 0.22), (0.028, 0.31)], BRASS, mat, 10)
        part.tube([V((x, 1.54, side * 1.17)) for x in (-2.66, -0.32)], 0.014, HEMP, mat, 5)
        # Bitts: two brass-capped posts and a crossbar, aft and forward.
        for x, z in ((-2.42, 1.08), (2.22, 0.74)):
            y = 1.385 + sheer(x)
            part.rbox((x, y + 0.012, side * z), (0.33, 0.035, 0.17), INK, mat, 0.012)
            for dx in (-0.09, 0.09):
                part.lathe((x + dx, y, side * z), Y, [(0.05, 0), (0.036, 0.06), (0.036, 0.15), (0.058, 0.17),
                                                      (0.046, 0.20), (0, 0.215)], BRASS, mat, 12)
            part.tube([(x - 0.14, y + 0.105, side * z), (x + 0.14, y + 0.105, side * z)], 0.022, BRASS_HI, mat, 8)
        # Curved ventilator cowls with red throats.
        base = V((2.24, 1.385 + sheer(2.24), side * 0.38))
        neck = [base, base + V((0, 0.34, 0)), base + V((0.035, 0.47, 0)), base + V((0.14, 0.54, 0))]
        part.tube(neck, [0.09, 0.09, 0.098, 0.12], CREAM, mat, 14, caps=False)
        part.torus(neck[-1], (0.11, 0.07, 0), 0.125, 0.026, BRASS, mat, 18, 6)
        part.cyl(neck[-1] - V((0.015, 0.01, 0)), (0.11, 0.07, 0), 0.108, 0.02, RED, mat, 14, 0)
        # Hanging anchor on the cheek of the bow.
        a = hull(2.86, 0.98, side, 0.07)
        part.tube([a, a - Y * 0.46], 0.028, DARK, mat, 8)
        part.torus(a + Y * 0.05, Z, 0.055, 0.016, DARK, mat, 12, 5)
        part.tube([a - Y * 0.04 - X * 0.13, a - Y * 0.04 + X * 0.13], 0.022, DARK, mat, 6)
        part.tube([a + V((0.18 * cos(t), -0.34 + 0.16 * sin(t), 0)) for t in
                   (pi * 1.05, pi * 1.25, pi * 1.5, pi * 1.75, pi * 1.95)], 0.026, DARK, mat, 7)
        # Bow pulpit.
        pulpit = [V((hull(x, 1.39, side).x, 1.88 + sheer(x), side * (table(BEAM, x) * 0.9)))
                  for x in (2.55, 2.9, 3.2, 3.42)]
        part.tube(pulpit + [V((3.58, 1.90 + sheer(3.64), 0))], 0.028, BRASS_HI, mat, 8)
        for x in (2.55, 2.9, 3.2, 3.42):
            top = V((hull(x, 1.39, side).x, 1.88 + sheer(x), side * (table(BEAM, x) * 0.9)))
            part.tube([(top.x, 1.39 + sheer(x), top.z), top], 0.019, BRASS, mat, 6)

    wheelhouse(part, mat)
    funnel_and_mast(part, mat)
    # Stern lantern and a short ensign staff.
    part.tube([(-2.98, 1.40, 0), (-3.02, 2.28, 0)], 0.026, BRASS, mat, 8)
    part.cyl((-3.022, 2.35, 0), Y, 0.072, 0.12, "fff1c4", mat, 10)
    part.lathe((-3.022, 2.41, 0), Y, [(0.095, 0), (0.04, 0.05), (0, 0.09)], INK, mat, 10)
    part.sheet([[V((-3.005 - 0.0, 2.06 - 0.02 * k, 0.04 * sin(k * 1.4))) + V((-0.04 * k, 0, 0)) for k in range(6)],
                [V((-3.0 - 0.04 * k, 1.72 + 0.01 * k, 0.04 * sin(k * 1.4))) for k in range(6)]], RED, mat)
    low, high = part.bounds()
    assert high.x - low.x > 6.4 and high.y - low.y > 6.6, (low, high)
    inside(part, (-3.23, -0.86, -1.50), (3.80, 6.08, 1.50))
    for f in part.faces:
        for i in f[0]:
            p = part.v[i]
            assert not (-2.74 < p.x < -0.42 and abs(p.z) < 0.95 and 1.412 < p.y < 3.55), ("cargo deck", p)
    return part


def wheelhouse(part, mat):
    cx, hx, hz = 0.78, 0.98, 0.92
    # Timber carcass below the sill with raised, cream-beaded panels.
    part.rbox((cx, 1.45, 0), (hx * 2 + 0.12, 0.12, hz * 2 + 0.12), INK, mat, 0.035)
    part.rbox((cx, 1.96, 0), (hx * 2, 0.98, hz * 2), MAHOGANY, mat, 0.09, 2)
    part.rbox((cx, 2.49, 0), (hx * 2 + 0.12, 0.09, hz * 2 + 0.12), BRASS, mat, 0.035)
    for side in (-1, 1):
        for x in (-0.55, 0.55):
            part.rbox((cx + x, 1.95, side * (hz + 0.008)), (0.34, 0.72, 0.03), TIMBER, mat, 0.012)
            part.tube([(cx + x + dx, 1.95 + dy, side * (hz + 0.028)) for dx, dy in
                       ((-0.14, -0.33), (0.14, -0.33), (0.14, 0.33), (-0.14, 0.33))], 0.014, CREAM, mat, 5, loop=True)
        # The sealed-letter badge repeats the port chute's identity.
        part.prism(chamfered(0.34, 0.27, cx, 2.0, 0.07), side * (hz - 0.01), side * (hz + 0.045), BLUE, mat, 0.012)
        part.prism(rounded(0.26, 0.18, cx, 2.0, 0.02), side * (hz + 0.03), side * (hz + 0.062), CREAM, mat, 0.006)
        for end in (-0.25, 0.25):
            part.tube([(cx + end, 2.17, side * (hz + 0.068)), (cx, 1.99, side * (hz + 0.068))], 0.018, BLUE, mat, 5)
        part.cyl((cx, 1.985, side * (hz + 0.076)), Z, 0.072, 0.03, RED, mat, 14)
    for end in (-1, 1):
        for z in (-0.44, 0.44):
            part.rbox((cx + end * (hx + 0.008), 1.95, z), (0.03, 0.72, 0.58), TIMBER, mat, 0.012)
    # Glazing: slim posts, mullions, transom bar, panes and glint strokes.
    for x in (-hx + 0.05, -0.33, 0.33, hx - 0.05):
        for side in (-1, 1):
            part.rbox((cx + x, 3.0, side * (hz - 0.04)), (0.085 if abs(x) > 0.5 else 0.05, 0.98, 0.075),
                      MAHOGANY, mat, 0.018)
    for end in (-1, 1):
        for z in (-0.30, 0.30):
            part.rbox((cx + end * (hx - 0.04), 3.0, z), (0.075, 0.98, 0.05), MAHOGANY, mat, 0.016)
    for side in (-1, 1):
        part.tube([(cx - hx + 0.05, 3.27, side * (hz - 0.04)), (cx + hx - 0.05, 3.27, side * (hz - 0.04))],
                  0.018, BRASS, mat, 6)
        # The two aft bays are glazed; the forward bay stays open onto the helm.
        for x, width in ((-0.63, 0.54), (0.0, 0.62)):
            part.rbox((cx + x, 3.0, side * (hz - 0.056)), (width, 0.94, 0.02), GLASS_PANE, mat, 0.006)
            for dx, low, high in ((-0.14, 2.74, 3.16), (0.02, 2.66, 2.90)):
                part.tube([(cx + x + dx, low, side * (hz - 0.042)),
                           (cx + x + dx + (high - low) * 0.32, high, side * (hz - 0.042))],
                          0.009, "d8fbff", mat, 4)
    for z in (-0.60, 0.0, 0.60):
        part.rbox((cx - hx + 0.052, 3.0, z), (0.02, 0.94, 0.56), GLASS_PANE, mat, 0.006)
    for end in (-1, 1):
        part.tube([(cx + end * (hx - 0.04), 3.27, -hz + 0.05), (cx + end * (hx - 0.04), 3.27, hz - 0.05)],
                  0.018, BRASS, mat, 6)
    # Helm on its binnacle, clearly seen through the glazing.
    hub = V((cx + 0.55, 2.86, 0))
    part.lathe((cx + 0.64, 2.45, 0), Y, [(0.12, 0), (0.07, 0.1), (0.055, 0.34), (0.1, 0.4), (0, 0.45)],
               TIMBER, mat, 12)
    part.torus(hub, X, 0.25, 0.032, TIMBER, mat, 28, 8)
    part.torus(hub, X, 0.155, 0.015, BRASS, mat, 20, 6)
    for k in range(8):
        a = tau * k / 8
        d = V((0, cos(a), sin(a)))
        part.tube([hub, hub + d * 0.33], 0.017, BRASS_HI, mat, 6)
        part.ball(hub + d * 0.35, 0.034, TIMBER, mat, 8, 5)
    part.cyl(hub, X, 0.06, 0.08, BRASS, mat, 12)
    # Lintel, projecting visor and a cambered roof with a red fascia.
    part.rbox((cx, 3.54, 0), (hx * 2 + 0.05, 0.13, hz * 2 + 0.05), CREAM, mat, 0.04)
    part.rbox((cx + hx + 0.14, 3.47, 0), (0.36, 0.055, hz * 2 - 0.08), INK, mat, 0.022,
              rot=Matrix.Rotation(radians(-17), 3, "Z"))
    plan = [(x - cx, z) for x, z in rounded(1.23, 1.14, cx + 0.02, 0, 0.42, 6)]
    part.prism(plan, 3.60, 3.72, RED, mat, 0.035, origin=(cx, 0, 0), u=X, v=-Z)
    part.tube([(cx + x, 3.625, -z) for x, z in plan], 0.022, BRASS_HI, mat, 6, loop=True)
    part.prism([(x * 0.86, z * 0.84) for x, z in plan], 3.71, 3.87, CREAM, mat, 0.11, origin=(cx, 0, 0), u=X, v=-Z)
    for side in (-1, 1):
        part.cyl((cx + 0.62, 3.92, side * 0.62), X, 0.09, 0.14, BRASS, mat, 14)
        part.cyl((cx + 0.70, 3.92, side * 0.62), X, 0.068, 0.03, "fff1c4", mat, 14)


def funnel_and_mast(part, mat):
    foot = V((0.36, 3.84, 0))
    rake = V((-0.20, 1, 0)).normalized()
    part.lathe(foot, rake, [(0.44, 0), (0.38, 0.09), (0.345, 0.16)], BRASS, mat, 28)
    for a, b, ra, rb, color in ((0.14, 0.45, 0.34, 0.336, RED), (0.45, 0.70, 0.352, 0.348, CREAM),
                                (0.70, 0.93, 0.33, 0.326, RED), (0.93, 1.14, 0.385, 0.40, INK)):
        part.lathe(foot, rake, [(ra, a), (rb, b)], color, mat, 28)
    for h, r in ((0.45, 0.352), (0.70, 0.348), (0.93, 0.355), (1.14, 0.40)):
        part.torus(foot + rake * h, rake, r, 0.022, BRASS_HI, mat, 28, 6)
    part.cyl(foot + rake * 1.15, rake, 0.33, 0.02, "05101a", mat, 24, 0)
    # Brass steam whistle with its pull valve.
    base = V((0.55, 3.84, 0.47))
    part.tube([base, base + Y * 0.62], 0.028, BRASS, mat, 8)
    part.lathe(base + Y * 0.62, Y, [(0.035, 0), (0.08, 0.04), (0.052, 0.08), (0.062, 0.25), (0.074, 0.28),
                                    (0.02, 0.33), (0, 0.38)], BRASS_HI, mat, 14)
    part.tube([base + Y * 0.45, base + V((0.16, 0.50, 0))], 0.014, BRASS, mat, 6)
    part.ball(base + V((0.18, 0.51, 0)), 0.032, RED, mat, 8, 5)
    # Mast, crosstree, lamp, rigging and a waving swallowtail pennant.
    part.tube([(1.29, 3.84, 0), (1.29, 4.9, 0), (1.29, 5.86, 0)], [0.066, 0.05, 0.036], TIMBER, mat, 10)
    part.torus((1.29, 3.90, 0), Y, 0.08, 0.025, BRASS, mat, 14, 6)
    part.tube([(1.29, 4.98, -0.52), (1.29, 4.98, 0.52)], 0.028, TIMBER, mat, 8)
    part.cyl((1.29, 5.91, 0), Y, 0.092, 0.10, "fff6d2", mat, 12)
    part.lathe((1.29, 5.95, 0), Y, [(0.11, 0), (0.045, 0.04), (0.028, 0.05), (0, 0.085)], BRASS_HI, mat, 12)
    top = V((1.29, 5.82, 0))
    for end in ((3.55, 1.95 + sheer(3.6), 0), (-0.30, 3.86, 0.72), (-0.30, 3.86, -0.72)):
        part.tube([top, end], 0.012, DARK, mat, 4, caps=False)
    for side in (-1, 1):
        part.tube([(1.29, 4.98, side * 0.50), (1.55, 3.86, side * 0.86)], 0.011, DARK, mat, 4, caps=False)
        part.ball((1.29, 4.98, side * 0.53), 0.036, BRASS_HI, mat, 8, 5)
    for upper, lower, color in ((5.76, 5.45, RED), (5.45, 5.14, RED)):
        rows = [[], [], []]
        for k in range(9):
            f = k / 8
            wave = 0.09 * sin(f * 7.0) * f
            x = 1.25 - 1.42 * f
            a = upper - 0.14 * f
            b = lower + 0.14 * f
            if f > 0.74:
                notch = (f - 0.74) / 0.26
                if upper > 5.6:
                    b = b + (a - b) * 0.0
                    b = max(b, 5.45 + 0.085 * notch)
                else:
                    a = min(a, 5.45 - 0.085 * notch)
            rows[0].append(V((x, a, wave)))
            rows[1].append(V((x, (a + b) / 2, wave + 0.006)))
            rows[2].append(V((x, b, wave)))
        part.sheet(rows, color, mat)
    part.tube([(1.25 - 1.42 * k / 8, 5.45, 0.09 * sin(k / 8 * 7.0) * k / 8 + 0.014) for k in range(6)],
              0.020, GOLD, mat, 5)


def dock_bollard():
    part = Part("Bollard")
    part.lathe((0, -0.18, 0), Y, [(0.30, 0), (0.30, 0.07), (0.235, 0.12), (0.19, 0.30), (0.175, 0.86),
                                  (0.20, 0.99), (0.23, 1.04)], INK, "hull", 24)
    part.lathe((0, 0.55, 0), Y, [(0.19, 0), (0.212, 0.02), (0.212, 0.22), (0.184, 0.25)], RED, "hull", 24)
    for y in (0.52, 0.82):
        part.torus((0, y, 0), Y, 0.20, 0.022, BRASS, "hull", 24, 6)
    part.lathe((0, 0.99, 0), Y, [(0.23, 0), (0.305, 0.04), (0.29, 0.09), (0.19, 0.13), (0.07, 0.15), (0, 0.155)],
               BRASS_HI, "hull", 24)
    for k in range(3):
        part.torus((0, 0.90 + 0.045 * k, 0), Y, 0.205 - 0.004 * k, 0.025, HEMP, "hull", 24, 6)
    for k in range(6):
        a = tau * k / 6
        part.ball((0.262 * cos(a), -0.095, 0.262 * sin(a)), 0.026, BRASS, "hull", 8, 5)
    return part


def parcel():
    """White paper takes the instance colour; twine and stamp stay legible."""
    part = Part("Parcel")
    part.rbox((0, 0, 0), (0.72, 0.43, 0.88), "ffffff", "paint", 0.07, 2)
    for side in (-1, 1):
        x = side * 0.362
        for end, shade in ((-1, "dddddd"), (1, "e8e8e8")):
            flap = [(x, 0.19, end * 0.40), (x, 0.0, 0.0), (x, -0.19, end * 0.40)]
            part.add(flap[::-end * side], [(0, 1, 2)], shade, "paint", False)  # wound outward
    for axis in ("x", "z"):
        if axis == "x":
            path = [(0, 0.224, -0.40), (0, 0.224, 0.40), (0, 0.17, 0.447), (0, -0.17, 0.447),
                    (0, -0.224, 0.40), (0, -0.224, -0.40), (0, -0.17, -0.447), (0, 0.17, -0.447)]
        else:
            path = [(-0.32, 0.224, 0), (0.32, 0.224, 0), (0.367, 0.17, 0), (0.367, -0.17, 0),
                    (0.32, -0.224, 0), (-0.32, -0.224, 0), (-0.367, -0.17, 0), (-0.367, 0.17, 0)]
        part.tube(path, 0.017, INK, "paint", 6, loop=True)
    for side in (-1, 1):
        part.torus((side * 0.052, 0.248, 0.005 * side), (0.25 * side, 1, 0.4), 0.045, 0.012, INK, "paint", 12, 5)
    part.rbox((0.19, 0.221, 0.22), (0.19, 0.012, 0.17), "fff3d0", "paint", 0.005)
    part.torus((0.19, 0.229, 0.22), Y, 0.05, 0.009, "c23b30", "paint", 16, 5)
    part.rbox((-0.17, 0.221, -0.22), (0.22, 0.01, 0.04), "4b5563", "paint", 0.004)
    part.rbox((-0.15, 0.221, -0.15), (0.17, 0.01, 0.025), "4b5563", "paint", 0.004)
    return part


def build_mail_ship():
    boat = cutter()
    post = dock_bollard()
    load = parcel()
    export("campaign_mail_ship.glb", [boat, post, load], Shade(0.55, 0.32))


# ========================================================= rideable collector
# -Z forward. Tyres touch y=0 exactly; everything stays in the driver bounds.

TIRE, TEAL, JADE, IVORY, MINT = "172033", "137478", "279b94", "ffe9bb", "68ffe1"
LEATHER, LEATHER2, PIPING, STEEL, IRON, LAMP_RED = "7d3641", "8f444c", "c06a4a", "8298a4", "3a4660", "ff594e"
HUB_Y, AXLE_Z, TRACK = 0.23, 0.58, 0.435


def sweeper_wheel():
    """Hub at the origin, axle along +X, outward face +X."""
    part = Part("Wheel", 0.75)
    seg = 32  # phase 0 of an X-axis lathe puts a vertex straight down
    u, v, _ = basis(X)
    assert min(abs((u * cos(tau * j / seg) + v * sin(tau * j / seg)).y + 1) for j in range(seg)) < 1e-6
    part.lathe((0, 0, 0), X, [(0.150, -0.078), (0.190, -0.083), (0.217, -0.074), (0.228, -0.054),
                              (0.230, -0.022), (0.222, -0.012), (0.230, -0.002), (0.230, 0.040),
                              (0.226, 0.060), (0.212, 0.076), (0.188, 0.083), (0.158, 0.078)],
               TIRE, "enamel", seg, cap0=True, cap1=False)
    part.torus((0.080, 0, 0), X, 0.178, 0.006, "2b3650", "enamel", 32, 4)
    part.lathe((0, 0, 0), X, [(0.160, 0.060), (0.160, 0.088), (0.150, 0.097), (0.137, 0.094), (0.132, 0.080)],
               BRASS, "metal", 28, cap0=False, cap1=False)
    part.cyl((0.062, 0, 0), X, 0.138, 0.02, "0f2e35", "enamel", 24, 0)
    part.torus((0.079, 0, 0), X, 0.092, 0.007, TEAL, "enamel", 24, 4)
    for k in range(8):
        a = tau * k / 8
        d = Y * cos(a) + Z * sin(a)
        part.tube([d * 0.040 + X * 0.108, d * 0.085 + X * 0.101, d * 0.140 + X * 0.090],
                  [0.017, 0.011, 0.014], BRASS_HI, "metal", 6, caps=False)
    part.lathe((0, 0, 0), X, [(0.062, 0.070), (0.062, 0.104), (0.050, 0.114), (0.030, 0.117)],
               TEAL, "enamel", 20, cap0=False, cap1=False)
    part.lathe((0, 0, 0), X, [(0.031, 0.114), (0.028, 0.124), (0.014, 0.129), (0, 0.130)],
               BRASS_HI, "metal", 16, cap0=False)
    for k in range(8):
        a = tau * (k + 0.5) / 8
        part.ball((0.098, 0.148 * cos(a), 0.148 * sin(a)), (0.007, 0.009, 0.009), IVORY, "metal", 6, 3)
    part.cyl((-0.064, 0, 0), X, 0.155, 0.018, IRON, "enamel", 20, 0)
    part.cyl((-0.078, 0, 0), X, 0.055, 0.03, STEEL, "metal", 12)
    low, high = part.bounds()
    assert abs(low.y + 0.23) < 1e-6, low
    inside(part, (-0.10, -0.23, -0.231), (0.131, 0.231, 0.231))
    return part


def sweeper_tread():
    part = Part("Tread", 0.75)
    for k in range(12):
        a = tau * (k + 0.5) / 12
        for side in (-1, 1):
            d = Y * cos(a) + Z * sin(a)
            e = Y * cos(a + 0.13) + Z * sin(a + 0.13)
            part.tube([d * 0.2255 + X * (side * 0.016), e * 0.2205 + X * (side * 0.064)], 0.0042,
                      "303c58", "enamel", 4)
    inside(part, (-0.08, -0.2299, -0.2305), (0.08, 0.2305, 0.2305))
    return part


def sweeper_fender():
    """A crowned guard over the tyre, symmetric fore and aft."""
    part = Part("Fender", 0.7)
    profile = [(-0.072, 0.000), (-0.064, 0.022), (-0.018, 0.034), (0.050, 0.033), (0.092, 0.022),
               (0.106, 0.002), (0.094, -0.004), (-0.064, -0.004)]
    rings = []
    count = 16
    for i in range(count + 1):
        a = radians(14 + 152 * i / count)
        flare = 1.0 + 0.08 * (abs(i - count / 2) / (count / 2)) ** 4
        rings.append([V((x, (0.253 + h) * flare * sin(a), (0.253 + h) * flare * cos(a))) for x, h in profile])
    part.rings(rings, TEAL, "enamel", cap0=True, cap1=True, closed=True)
    for x, lift, color, r in ((0.104, 0.008, BRASS_HI, 0.0095), (-0.012, 0.0355, JADE, 0.011),
                              (0.030, 0.0355, IVORY, 0.005)):
        path = []
        for i in range(count + 1):
            a = radians(15 + 150 * i / count)
            flare = 1.0 + 0.08 * (abs(i - count / 2) / (count / 2)) ** 4
            path.append(V((x, (0.253 + lift) * flare * sin(a), (0.253 + lift) * flare * cos(a))))
        part.tube(path, r, color, "metal" if color == BRASS_HI else "enamel", 6)
    inside(part, (-0.08, 0.05, -0.316), (0.116, 0.316, 0.316))
    return part


def arch_section(half, base, shoulder, top, z, count=12):
    """Bonnet hoop: upright flanks under an elliptical crown."""
    pts = [V((-half, base, z))]
    for i in range(count + 1):
        a = pi - pi * i / count
        pts.append(V((half * cos(a), shoulder + (top - shoulder) * sin(a), z)))
    pts.append(V((half, base, z)))
    return pts


def sweeper_body():
    part = Part("Body", 0.65)
    detail = Part("Detail", 0.65)
    # Keel, teal skirt, brass waistline and the deck.
    plan = chamfered(0.335, 0.80, 0, 0, 0.11)
    part.prism(plan, 0.165, 0.335, TIRE, "enamel", 0.03, u=X, v=-Z)
    skirt = chamfered(0.372, 0.822, 0, 0, 0.12)
    part.prism(skirt, 0.330, 0.445, TEAL, "enamel", 0.028, u=X, v=-Z)
    part.tube([(x, 0.447, -z) for x, z in skirt], 0.012, BRASS_HI, "metal", 6, loop=True)
    part.tube([(x * 1.004, 0.352, -z * 1.003) for x, z in skirt], 0.008, BRASS, "metal", 4, loop=True)
    part.prism(chamfered(0.345, 0.79, 0, 0, 0.11), 0.445, 0.474, IRON, "enamel", 0.008, u=X, v=-Z)
    for side in (-1, 1):
        part.rbox((side * 0.425, 0.232, 0), (0.205, 0.05, 0.47), STEEL, "metal", 0.022)
        part.rbox((side * 0.425, 0.262, 0), (0.175, 0.016, 0.43), TIRE, "enamel", 0.006)
        for i in range(-3, 4):
            detail.tube([(side * 0.345, 0.273, i * 0.055), (side * 0.505, 0.273, i * 0.055)], 0.006,
                        STEEL, "metal", 4)
        part.tube([(side * 0.30, 0.24, -0.20), (side * 0.40, 0.205, -0.14)], 0.017, IRON, "enamel", 6)
        part.tube([(side * 0.30, 0.24, 0.20), (side * 0.40, 0.205, 0.14)], 0.017, IRON, "enamel", 6)

    # Streamlined bonnet: a lofted hoop from dashboard to radiator.
    hoops = [arch_section(0.300, 0.474, 0.80, 0.985, -0.265), arch_section(0.318, 0.474, 0.82, 0.995, -0.36),
             arch_section(0.305, 0.474, 0.79, 0.975, -0.52), arch_section(0.268, 0.474, 0.73, 0.925, -0.68),
             arch_section(0.232, 0.474, 0.69, 0.875, -0.775)]
    part.rings(hoops, TEAL, "enamel", cap0=True, cap1=True, closed=True)
    part.tube([V((0, h[7].y + 0.006, h[7].z)) for h in hoops], 0.016, BRASS_HI, "metal", 8)
    for k in (3, 11):
        part.tube([h[k] * 1.0 + V((0, 0.004, 0)) for h in hoops], 0.008, IVORY, "enamel", 5)
    part.tube(arch_section(0.309, 0.474, 0.792, 0.978, -0.50)[0:], 0.013, BRASS, "metal", 6)
    for side in (-1, 1):
        for j in range(4):
            z = -0.36 - j * 0.085
            detail.tube([(side * 0.318, 0.56, z), (side * 0.316, 0.73, z - 0.03)], 0.012, INK, "enamel", 5)
            detail.tube([(side * 0.324, 0.565, z - 0.022), (side * 0.322, 0.735, z - 0.052)], 0.006,
                        BRASS, "metal", 4)
    # Beveled radiator: arched brass surround, fluted bars and a cap.
    outer = arch_section(0.205, 0.50, 0.70, 0.865, -0.792, 14)
    part.prism([(p.x, p.y) for p in outer], -0.772, -0.792, INK, "enamel", 0.004)
    part.tube([p + V((0, 0, -0.006)) for p in outer], 0.022, BRASS_HI, "metal", 8, loop=True)
    for i in range(-4, 5):
        x = i * 0.040
        top = 0.70 + 0.165 * sqrt(max(0.0, 1 - (x / 0.205) ** 2)) - 0.028
        part.tube([(x, 0.53, -0.803), (x, top, -0.803)], 0.0085, BRASS if i % 2 else STEEL, "metal", 6)
    part.tube([(-0.19, 0.635, -0.815), (0.19, 0.635, -0.815)], 0.010, BRASS_HI, "metal", 6)
    part.lathe((0, 0.875, -0.772), Y, [(0.040, 0), (0.028, 0.02), (0.045, 0.045), (0.02, 0.065), (0, 0.07)],
               BRASS_HI, "metal", 16)
    for side in (-1, 1):
        part.tube([(0, 0.955, -0.772), (side * 0.085, 0.985, -0.76)], [0.012, 0.004], BRASS_HI, "metal", 5)
        # Bullet headlamps on brass stalks.
        c = V((side * 0.305, 0.705, -0.775))
        part.tube([(side * 0.20, 0.66, -0.73), c + V((0, 0, 0.03))], 0.018, BRASS, "metal", 6)
        part.lathe(c, -Z, [(0, -0.075), (0.045, -0.05), (0.072, -0.005), (0.078, 0.052)], TEAL, "enamel", 20,
                   cap1=False)
        part.torus(c + V((0, 0, -0.056)), -Z, 0.074, 0.013, BRASS_HI, "metal", 22, 6)
        part.lathe(c, -Z, [(0.066, 0.052), (0.040, 0.070), (0, 0.076)], IVORY, "glass", 18, cap0=False)
        detail.tube([c + V((-0.04, 0, -0.078)), c + V((0.04, 0, -0.078))], 0.004, BRASS, "metal", 4)

    # Pickup apron, intake mouth, helical rollers and mint chevrons.
    part.rbox((0, 0.292, -0.816), (1.066, 0.088, 0.246), TEAL, "enamel", 0.04, 2)
    part.tube([(-0.50, 0.337, -0.918), (0.50, 0.337, -0.918)], 0.011, BRASS_HI, "metal", 6)
    part.tube([(-0.50, 0.337, -0.715), (0.50, 0.337, -0.715)], 0.008, BRASS, "metal", 5)
    part.rbox((0, 0.172, -0.855), (0.215, 0.172, 0.175), INK, "enamel", 0.035)
    part.torus((0, 0.175, -0.938), Z, 0.070, 0.012, BRASS, "metal", 20, 6)
    for j in range(3):
        x = 0.012 + 0.020 * j
        for side in (-1, 1):
            apex = V((side * x, 0.175, -0.945))
            for k in (-1, 1):
                part.tube([apex, apex + V((side * 0.014, 0.022 * k, 0))], 0.0045, MINT, "glass", 4)
    for side in (-1, 1):
        roll = V((side * 0.29, 0.134, -0.853))
        part.cyl(roll, X, 0.080, 0.36, TIRE, "enamel", 18)
        for end in (-1, 1):
            part.cyl(roll + X * (end * 0.19), X, 0.096, 0.025, BRASS, "metal", 20)
        part.ball(roll + X * (side * 0.207), (0.016, 0.040, 0.040), BRASS_HI, "metal", 10, 5)
        for rib in range(5):
            path = []
            for i in range(10):
                f = i / 9
                a = tau * rib / 5 + side * f * 1.9
                path.append(roll + V((side * (f - 0.5) * 0.345, 0.087 * cos(a), 0.087 * sin(a))))
            part.tube(path, 0.0085, IVORY if rib == 0 else JADE, "enamel", 5)
        part.rbox((side * 0.505, 0.20, -0.835), (0.04, 0.20, 0.15), IRON, "enamel", 0.016)

    # Binnacle facing the driver with two bezelled dials and a bar gauge.
    part.rbox((0, 0.852, -0.248), (0.47, 0.125, 0.035), INK, "enamel", 0.015)
    part.tube([(x, y, -0.229) for x, y in rounded(0.238, 0.066, 0, 0.852, 0.03)], 0.009, BRASS_HI, "metal", 5,
              loop=True)
    for x in (-0.155, 0.155):
        part.torus((x, 0.852, -0.228), Z, 0.043, 0.009, BRASS, "metal", 20, 6)
        part.cyl((x, 0.852, -0.233), Z, 0.038, 0.008, IVORY, "enamel", 20, 0)
        detail.tube([(x, 0.852, -0.226), (x + 0.022, 0.872, -0.226)], 0.0035, LAMP_RED, "glass", 4)
    for i in range(6):
        part.chip((-0.052 + i * 0.021, 0.828 + i * 0.0035, -0.228), (0.012, 0.022 + 0.007 * i, 0.008),
                  MINT if i < 4 else BRASS_HI, "glass")

    # Steering column and a sculpted mahogany wheel with brass spokes.
    hub = V((-0.123, 1.02, -0.145))
    axle = V((0, 0.75, 0.66)).normalized()
    part.tube([hub - axle * 0.245, hub], [0.040, 0.028], IRON, "enamel", 10)
    part.torus(hub - axle * 0.13, axle, 0.036, 0.009, BRASS, "metal", 14, 5)
    part.torus(hub, axle, 0.150, 0.020, "8a4327", "enamel", 30, 8,
               stripes=lambda j: BRASS_HI if j % 10 == 9 else "8a4327")
    u, v, _ = basis(axle)
    for i in range(3):
        a = tau * i / 3 + 0.5
        d = u * cos(a) + v * sin(a)
        part.tube([hub, hub + d * 0.07 - axle * 0.012, hub + d * 0.138], [0.017, 0.010, 0.012], BRASS_HI,
                  "metal", 8)
    part.lathe(hub, axle, [(0.050, -0.02), (0.056, 0.016), (0.040, 0.036), (0.018, 0.046), (0, 0.048)],
               BRASS, "metal", 20)
    part.torus(hub + axle * 0.037, axle, 0.030, 0.006, TEAL, "enamel", 16, 4)

    # Tufted oxblood bench on a turned pedestal.
    part.lathe((0, 0.47, 0.254), Y, [(0.17, 0), (0.12, 0.03), (0.105, 0.20), (0.15, 0.235)], IRON, "enamel", 20)
    part.torus((0, 0.66, 0.254), Y, 0.112, 0.014, BRASS, "metal", 22, 6)
    part.rbox((0, 0.722, 0.254), (0.59, 0.075, 0.47), INK, "enamel", 0.035)
    part.rbox((0, 0.768, 0.254), (0.57, 0.06, 0.45), LEATHER, "enamel", 0.028)
    for k in range(-2, 3):
        part.rbox((k * 0.104, 0.808, 0.240), (0.106, 0.070, 0.41), LEATHER if k % 2 else LEATHER2,
                  "enamel", 0.034)
    part.tube([(x, 0.793, -z + 0.254) for x, z in rounded(0.286, 0.228, 0, 0, 0.07)], 0.009, PIPING,
              "enamel", 5, loop=True)
    for k in range(-2, 2):
        for i in range(10):
            z = 0.075 + i * 0.038
            detail.chip(((k + 0.5) * 0.104, 0.840, z), (0.006, 0.004, 0.018), IVORY)
    part.rbox((0, 1.010, 0.478), (0.575, 0.445, 0.085), TEAL, "enamel", 0.04, 2)
    for k in range(-2, 3):
        x = k * 0.101
        height = 0.385 - 0.020 * abs(k)
        part.rbox((x, 1.012 + height * 0.02, 0.430), (0.101, height, 0.062), LEATHER if k % 2 else LEATHER2,
                  "enamel", 0.030)
        detail.ball((x, 1.04, 0.396), (0.010, 0.010, 0.006), BRASS_HI, "metal", 8, 4)
    for k in range(-2, 2):
        for i in range(8):
            detail.chip(((k + 0.5) * 0.101, 0.88 + i * 0.036, 0.398), (0.005, 0.018, 0.004), IVORY)
    crest = []
    for i in range(13):
        x = -0.285 + 0.57 * i / 12
        crest.append(V((x, 1.215 + 0.040 * cos(x / 0.285 * pi / 2), 0.478)))
    part.tube(crest, 0.018, BRASS_HI, "metal", 8)
    for side in (-1, 1):
        hand = side * 0.322
        part.tube([(hand, 0.47, 0.41), (hand, 0.88, 0.41), (hand, 0.928, 0.37), (hand, 0.93, 0.16),
                   (hand, 0.90, 0.11), (hand, 0.82, 0.10)], 0.021, BRASS, "metal", 8)
        part.rbox((hand, 0.958, 0.262), (0.072, 0.038, 0.25), LEATHER, "enamel", 0.018)
        part.torus((hand, 0.485, 0.41), Y, 0.028, 0.010, BRASS_HI, "metal", 14, 5)

    # Fluted collection hopper with a domed lid.
    def flute(y, grow):
        ring = []
        hx, hz, r = 0.338 + grow, 0.188 + grow, 0.09
        outline = rounded(hx, hz, 0, 0, r, 5)
        for i, (x, z) in enumerate(outline):
            ring.append(V((x, y, 0.728 + z)))
        return ring

    part.rings([flute(0.47, -0.035), flute(0.52, 0.0), flute(1.05, 0.0), flute(1.08, -0.01)], TEAL, "enamel",
               cap0=True, cap1=True, closed=True)
    for side in (-1, 1):
        for j in range(5):
            z = 0.628 + j * 0.05
            part.tube([(side * 0.340, 0.56, z), (side * 0.340, 1.015, z)], 0.015, JADE, "enamel", 8)
    for x in (-0.235, -0.19, 0.19, 0.235):
        part.tube([(x, 0.56, 0.917), (x, 1.015, 0.917)], 0.013, JADE, "enamel", 8)
    for y in (0.545, 1.045):
        part.tube(flute(y, 0.008), 0.012, BRASS, "metal", 6, loop=True)
    part.rings([flute(1.075, 0.012), flute(1.095, 0.020), flute(1.115, 0.014)], BRASS_HI, "metal",
               cap0=True, cap1=True, closed=True)
    part.rings([flute(1.11, 0.0), flute(1.145, -0.008), flute(1.175, -0.05)], JADE, "enamel",
               cap0=True, cap1=True, closed=True)
    # "101" badge in raised ivory on a framed enamel plate.
    part.prism(chamfered(0.175, 0.098, 0, 0.822, 0.040), 0.91, 0.936, INK, "enamel", 0.006)
    part.tube([(x, y, 0.938) for x, y in chamfered(0.180, 0.103, 0, 0.822, 0.043)], 0.010, BRASS_HI, "metal",
              6, loop=True)
    for x in (-0.092, 0.092):
        part.tube([(x, 0.775, 0.945), (x, 0.868, 0.945)], 0.0105, IVORY, "enamel", 8)
        part.tube([(x, 0.868, 0.945), (x - 0.028, 0.845, 0.945)], 0.0085, IVORY, "enamel", 6)
        part.tube([(x - 0.027, 0.775, 0.945), (x + 0.027, 0.775, 0.945)], 0.0085, IVORY, "enamel", 6)
    part.tube([(0.030 * cos(tau * i / 20), 0.822 + 0.048 * sin(tau * i / 20), 0.945) for i in range(20)],
              0.0105, IVORY, "enamel", 8, loop=True)
    for x in (-0.145, 0.145):
        for y in (0.75, 0.894):
            detail.ball((x, y, 0.938), 0.008, BRASS, "metal", 8, 4)
    # Rear bumper with twin tail lamps.
    part.tube([(-0.33, 0.37, 0.80), (-0.27, 0.37, 0.90), (0.27, 0.37, 0.90), (0.33, 0.37, 0.80)], 0.024,
              BRASS, "metal", 8)
    for side in (-1, 1):
        part.cyl((side * 0.23, 0.44, 0.842), Z, 0.038, 0.04, BRASS, "metal", 16)
        part.ball((side * 0.23, 0.44, 0.864), (0.028, 0.028, 0.016), LAMP_RED, "glass", 12, 6)
        # Banded exhaust stacks beside the hopper and canisters forward.
        x = side * 0.385
        part.tube([(x, 0.50, 0.80), (x, 1.02, 0.80), (x, 1.09, 0.825), (x, 1.13, 0.87)], 0.030, IRON,
                  "enamel", 12)
        for j in range(4):
            part.cyl((x, 0.60 + j * 0.11, 0.80), Y, 0.043, 0.030, BRASS_HI if j == 3 else BRASS, "metal", 16)
        part.torus((x, 1.135, 0.878), (0, 0.65, 0.76), 0.030, 0.010, BRASS_HI, "metal", 14, 5)
        part.tube([(x, 0.62, 0.80), (side * 0.33, 0.62, 0.78)], 0.016, IRON, "enamel", 6)
        c = V((side * 0.376, 0.70, -0.45))
        part.lathe(c, Y, [(0.05, -0.23), (0.078, -0.19), (0.082, 0.10), (0.060, 0.15), (0.030, 0.17),
                          (0, 0.18)], TEAL, "enamel", 18)
        for k in range(3):
            part.torus(c + Y * (-0.14 + k * 0.10), Y, 0.082, 0.010, BRASS, "metal", 20, 5)
        part.ball(c + Y * 0.20, 0.028, BRASS_HI, "metal", 10, 6)
    # Amber beacon: its finial stays below the driver's eye.
    b = V((0.215, 1.165, 0.73))
    part.lathe(b, Y, [(0.085, 0), (0.062, 0.025), (0.034, 0.035), (0.030, 0.135), (0.055, 0.150)], IRON,
               "enamel", 16)
    part.torus(b + Y * 0.155, Y, 0.060, 0.011, BRASS, "metal", 18, 5)
    part.lathe(b, Y, [(0.055, 0.155), (0.062, 0.195), (0.048, 0.240)], "ffc24e", "glass", 18, cap0=False,
               cap1=False)
    for k in range(4):
        a = tau * k / 4 + pi / 4
        part.tube([b + V((0.064 * cos(a), 0.16, 0.064 * sin(a))), b + V((0.052 * cos(a), 0.245, 0.052 * sin(a)))],
                  0.006, BRASS_HI, "metal", 4)
    part.lathe(b, Y, [(0.066, 0.238), (0.040, 0.264), (0.012, 0.272), (0.016, 0.282), (0, 0.292)], BRASS_HI,
               "metal", 18)
    for p in (part, detail):
        inside(p, (-0.57, 0.03, -0.96), (0.57, 1.46, 0.96))
    assert 1.40 < part.bounds()[1].y < 1.47
    return part, detail


def build_collector():
    body, detail = sweeper_body()
    fender = sweeper_fender()
    wheel = sweeper_wheel()
    tread = sweeper_tread()
    total = body.triangles() + detail.triangles() + 4 * (fender.triangles() + wheel.triangles() + tread.triangles())
    print(f"PROP collector assembled triangles {total}", flush=True)
    assert total <= 22200, total  # twelve-sided jacks and lamps add under 2,600 in game
    shade = Shade(0.50, 0.14)
    export("campaign_collector_body.glb", [body, detail, fender], shade, {"Detail": [body, detail]})
    export("campaign_collector_wheel.glb", [wheel, tread], shade, {"Tread": [wheel, tread]})


# ================================================================== cockpit
# Camera-local set inside the 0.46 rig, drawn unshaded: light is baked in.

C_INK, C_RUBBER, C_STEEL, C_TEAL, C_JADE, C_CHROME = "111525", "232c3b", "526477", "126668", "24908c", "acc1cc"
# The column envelope cab_clearance.gd projects against the HUD.
ENVELOPE = (V((-0.308, -0.519, -0.918)), V((-0.222, -0.279, -0.722)))


def cockpit_cowl():
    part = Part("Cowl")
    mat = "paint"
    # Deep firewall with a swept, arched top and gilt beading.
    half = [(0.0, -0.405), (0.10, -0.388), (0.22, -0.405), (0.34, -0.375), (0.46, -0.362), (0.58, -0.372),
            (0.68, -0.356), (0.78, -0.372), (0.83, -0.43)]
    top = [(-x, y) for x, y in reversed(half)] + half[1:]
    outline = [(-0.80, -0.74), (0.80, -0.74)] + list(reversed(top))
    part.prism(outline, -1.115, -1.055, C_INK, mat, 0.022)
    part.tube([(x, y, -1.053) for x, y in top], 0.012, BRASS_HI, mat, 6)
    part.tube([(x, y - 0.028, -1.050) for x, y in top], 0.006, BRASS, mat, 5)
    for side in (-1, 1):
        # Speed-line enamel wings on the firewall.
        for k, color in enumerate((C_JADE, C_TEAL, C_JADE)):
            y = -0.470 - k * 0.030
            part.tube([(side * 0.27, y - 0.016, -1.050), (side * 0.47, y + 0.004, -1.050),
                       (side * 0.66, y + 0.026, -1.050)], 0.009 - k * 0.001, color, mat, 6)
        # Curved brush hood behind each roller.
        rings = []
        for x in (side * 0.215, side * 0.685):
            ring = []
            for r, angles in ((0.098, range(0, 9)), (0.084, range(8, -1, -1))):
                for i in angles:
                    a = radians(84 + 72 * i / 8)
                    ring.append(V((x, -0.436 + r * sin(a), -0.977 + r * cos(a))))
            rings.append(ring)
        part.rings(rings, C_TEAL, mat, cap0=True, cap1=True, closed=True)
        for a, color, r in ((radians(84), BRASS_HI, 0.0085), (radians(120), BRASS, 0.004)):
            p = V((0, -0.436 + 0.099 * sin(a), -0.977 + 0.099 * cos(a)))
            part.tube([p + X * side * 0.215, p + X * side * 0.685], r, color, mat, 6)
        for x in (side * 0.214, side * 0.686):
            part.tube([(x, -0.436 + 0.092 * sin(radians(a)), -0.977 + 0.092 * cos(radians(a)))
                       for a in (84, 100, 118, 137, 156)], 0.011, BRASS, mat, 7)
            part.cyl((x, -0.436, -0.977), X, 0.030, 0.026, BRASS_HI, mat, 14)

    # Sculpted teardrop fender pods with brass speed strakes and jewels.
    for side in (-1, 1):
        x = side * 0.768
        for z0, z1, w, h, color, bevel in ((-1.09, -0.945, 0.108, 0.175, C_RUBBER, 0.028),
                                           (-1.04, -0.915, 0.098, 0.158, BRASS, 0.016),
                                           (-1.00, -0.895, 0.086, 0.146, C_TEAL, 0.040)):
            part.prism(rounded(w, h, x, -0.505, min(w, h) * 0.72, 6), z0, z1, color, mat, bevel)
        part.ball((x, -0.368, -0.93), (0.085, 0.040, 0.085), C_JADE, mat, 18, 8)
        part.torus((x, -0.405, -0.893), Z, 0.033, 0.009, BRASS_HI, mat, 20, 6)
        part.ball((x, -0.405, -0.892), (0.028, 0.028, 0.018), IVORY, mat, 14, 6)
        part.tube([(x, -0.352, -0.90), (x, -0.326, -0.945), (x, -0.335, -1.02)], [0.007, 0.012, 0.004],
                  BRASS_HI, mat, 6)
        for i in range(4):
            w = 0.064 - i * 0.009
            y = -0.468 - i * 0.033
            part.tube([(x - w, y, -0.891), (x, y + 0.006, -0.885), (x + w, y, -0.891)], 0.0075,
                      BRASS_HI if i == 0 else C_INK, mat, 6)
        for k in (-1, 1):
            part.ball((x + k * 0.052, -0.60, -0.893), 0.010, BRASS_HI, mat, 8, 4)

    # Receiving slot: stepped, beveled brass bezel around a deep recess.
    part.prism(chamfered(0.252, 0.088, 0, -0.428, 0.040), -1.056, -0.985, C_RUBBER, mat, 0.012)
    part.prism(chamfered(0.232, 0.073, 0, -0.428, 0.032), -1.000, -0.966, BRASS, mat, 0.014)
    part.prism(chamfered(0.213, 0.058, 0, -0.428, 0.022), -0.975, -0.959, C_INK, mat, 0.003)
    part.tube([(x, y, -0.958) for x, y in chamfered(0.217, 0.062, 0, -0.428, 0.024)], 0.0055, BRASS_HI, mat,
              6, loop=True)
    part.tube([(-0.17, -0.475, -0.958), (0.17, -0.475, -0.958)], 0.005, C_STEEL, mat, 5)

    # Dashboard: enamel body, mahogany fascia, brass lip and leather roll.
    body = [(-0.70, -0.74), (0.70, -0.74), (0.765, -0.66), (0.755, -0.565), (0.70, -0.522), (-0.70, -0.522),
            (-0.755, -0.565), (-0.765, -0.66)]
    part.prism(body, -0.930, -0.800, C_TEAL, mat, 0.026)
    part.prism(chamfered(0.665, 0.074, 0, -0.624, 0.040), -0.810, -0.786, MAHOGANY, mat, 0.010)
    part.tube([(x, y, -0.785) for x, y in chamfered(0.673, 0.080, 0, -0.624, 0.043)], 0.008, BRASS_HI, mat, 6,
              loop=True)
    for y in (-0.578, -0.606, -0.652, -0.678):
        part.tube([(-0.64, y, -0.785), (-0.33, y - 0.004, -0.785)], 0.0022, "9a5636", mat, 4)
        part.tube([(0.33, y - 0.004, -0.785), (0.64, y, -0.785)], 0.0022, "9a5636", mat, 4)
    part.tube([(-0.700, -0.529, -0.801), (0.700, -0.529, -0.801)], 0.0095, BRASS_HI, mat, 8)
    part.tube([(-0.69, -0.536, -0.912), (0.69, -0.536, -0.912)], 0.016, "45261f", mat, 8)
    # Sunburst centrepiece and paired dials with needles and ticks.
    hub = V((0, -0.682, -0.782))
    for k in range(-5, 6):
        a = radians(k * 15)
        length = 0.092 if k % 2 == 0 else 0.070
        part.tube([hub + V((sin(a) * 0.030, cos(a) * 0.030, 0)),
                   hub + V((sin(a) * length * 1.35, cos(a) * length, 0))], [0.0032, 0.0062], BRASS_HI if k % 2 == 0
                  else BRASS, mat, 5)
    part.ball(hub, (0.028, 0.026, 0.012), C_JADE, mat, 14, 6)
    for x, lean in ((-0.175, -0.7), (0.175, 0.5), (-0.455, 0.9), (0.455, -0.4)):
        c = V((x, -0.624, -0.784))
        radius = 0.050 if abs(x) < 0.3 else 0.040
        part.torus(c, Z, radius, 0.0105, BRASS, mat, 24, 8)
        part.cyl(c - Z * 0.001, Z, radius - 0.006, 0.006, C_INK, mat, 24, 0)
        part.torus(c + Z * 0.003, Z, radius - 0.012, 0.0018, IVORY, mat, 24, 4)
        for i in range(7):
            a = radians(-105 + i * 35)
            d = V((sin(a), cos(a), 0))
            part.tube([c + Z * 0.004 + d * (radius - 0.022), c + Z * 0.004 + d * (radius - 0.013)], 0.0018,
                      IVORY, mat, 4)
        part.tube([c + Z * 0.006, c + Z * 0.006 + V((sin(lean), cos(lean), 0)) * (radius - 0.016)],
                  [0.0038, 0.0012], RED, mat, 5)
        part.ball(c + Z * 0.008, 0.0065, BRASS_HI, mat, 8, 4)
    for side in (-1, 1):
        for i in range(4):
            y = -0.590 - i * 0.022
            part.tube([(side * (0.55 + i * 0.004), y, -0.782), (side * 0.63, y, -0.782)], 0.0055, C_INK, mat, 5)
    # Airflow grille under the jaw.
    part.prism(rounded(0.208, 0.028, 0, -0.490, 0.022), -0.822, -0.800, C_TEAL, mat, 0.005)
    part.prism(rounded(0.192, 0.021, 0, -0.490, 0.017), -0.812, -0.793, C_INK, mat, 0.003)
    for i in range(3):
        y = -0.478 - 0.012 * i
        span = 0.170 - 0.010 * i
        part.tube([(-span, y, -0.790), (span, y, -0.790)], 0.0032, C_CHROME if i == 0 else C_STEEL, mat, 5)

    # Instrument pod: recessed faces in a beveled brass bezel on a neck.
    part.prism(rounded(0.105, 0.070, 0.413, -0.466, 0.030), -0.810, -0.757, C_RUBBER, mat, 0.012)
    part.prism(chamfered(0.142, 0.064, 0.402, -0.393, 0.034), -0.800, -0.750, BRASS, mat, 0.012)
    part.prism(chamfered(0.127, 0.051, 0.402, -0.393, 0.025), -0.760, -0.7345, C_INK, mat, 0.002)
    part.tube([(x, y, -0.7345) for x, y in chamfered(0.132, 0.055, 0.402, -0.393, 0.028)], 0.0065, BRASS_HI,
              mat, 8, loop=True)
    part.torus((0.461, -0.392, -0.7285), Z, 0.0435, 0.0065, BRASS_HI, mat, 28, 8)
    part.tube([(0.412, -0.364, -0.732), (0.412, -0.420, -0.732)], 0.0025, C_STEEL, mat, 4)
    for x, y in ((0.287, -0.391), (0.519, -0.391)):
        part.ball((x, y, -0.730), 0.0075, C_CHROME, mat, 8, 4)
    # Rivets along the dash shoulders.
    for x in (-0.68, -0.60, -0.52, -0.40, -0.12, -0.04, 0.04, 0.12, 0.30, 0.52, 0.60, 0.68):
        part.ball((x, -0.552, -0.794), 0.0065, BRASS_HI, mat, 6, 3)
    low, high = ENVELOPE
    for f in part.faces:
        for i in f[0]:
            p = part.v[i]
            assert not all(low[a] <= p[a] <= high[a] for a in range(3)), ("steering column envelope", p)
    inside(part, (-0.88, -0.76, -1.12), (0.88, -0.30, -0.70))
    return part


def cockpit_wheel():
    """Hub at the origin, facing +Z. Outer radius stays at the tested 145 mm."""
    part = Part("Wheel")
    mat = "paint"
    R, r, z = 0.1325, 0.0125, -0.0065

    def grain(j):
        return "8d4428" if (j // 4) % 2 else "74341f"

    part.torus((0, 0, z), Z, R, r, "8d4428", mat, 56, 12, stripes=grain)
    part.torus((0, 0, z + 0.0112), Z, R, 0.0028, "c9824f", mat, 56, 6)
    part.torus((0, 0, z), Z, R - 0.0125, 0.0032, BRASS, mat, 48, 6)
    for i in range(4):
        a = pi / 2 * i + pi / 2
        d = V((cos(a), sin(a), 0))
        t = V((-sin(a), cos(a), 0))
        part.tube([d * (R - 0.001) + t * k + Z * z for k in (-0.009, 0.009)], 0.0122 if i else 0.01245,
                  IVORY if i == 0 else BRASS_HI, mat, 12)
    for i in range(24):
        a = tau * (i + 0.5) / 24
        part.ball((0.1195 * cos(a), 0.1195 * sin(a), z - 0.004), 0.0042, "5e2a1a", mat, 6, 3)
    for angle in (-1.31, 1.31, pi):
        d = V((-sin(angle), cos(angle), 0))
        part.tube([d * 0.030 + Z * -0.002, d * 0.072 + Z * -0.008, d * 0.122 + Z * -0.008],
                  [0.0155, 0.0095, 0.0125], BRASS, mat, 10)
        part.tube([d * 0.050 + Z * 0.008, d * 0.105 + Z * 0.001], 0.0033, BRASS_HI, mat, 5)
        part.ball(d * 0.108 + Z * 0.003, 0.0068, C_CHROME, mat, 8, 4)
    part.lathe((0, 0, 0), Z, [(0.052, -0.016), (0.055, 0.004), (0.050, 0.012), (0.046, 0.013)], BRASS, mat, 32)
    part.torus((0, 0, 0.012), Z, 0.043, 0.0048, BRASS_HI, mat, 32, 6)
    part.lathe((0, 0, 0), Z, [(0.039, 0.012), (0.033, 0.019), (0.018, 0.022), (0, 0.0225)], C_TEAL, mat, 32,
               cap0=False)
    for i in range(2):
        peak = V((0, 0.017 - 0.017 * i, 0.0235))
        for side in (-1, 1):
            part.tube([peak, peak + V((0.017 * side, -0.014, 0))], 0.0030, IVORY, mat, 5)
    low, high = part.bounds()
    assert max(sqrt(part.v[i].x ** 2 + part.v[i].y ** 2) for f in part.faces for i in f[0]) <= 0.14501
    assert -0.024 <= low.z <= -0.012 and high.z <= 0.027, (low, high)
    return part


def build_cockpit():
    cowl = cockpit_cowl()
    wheel = cockpit_wheel()
    shade = Shade(0.55, 0.09, light=(-0.22, 0.75, 0.62))
    export("campaign_collector_cockpit.glb", [cowl, wheel], shade, budget=40000)


# ================================================================== marquee
# "Head" is centred on the sign, front -Z. "Post" stands on its foot.

def marquee_face(part, front):
    """Framed panel. front is -1 for the room side and +1 for the reverse."""
    def z(depth):
        return front * depth

    part.prism(chamfered(0.722, 0.119, 0, 0, 0.050), z(0.040), z(0.0755), "123134", "lacquer", 0.005)
    part.tube([(x, y, z(0.0755)) for x, y in chamfered(0.734, 0.126, 0, 0, 0.052)], 0.0125, "e6b56f", "brass", 8,
              loop=True)
    part.tube([(x, y, z(0.077)) for x, y in chamfered(0.695, 0.100, 0, 0, 0.040)], 0.0032, "e6b56f", "brass", 5,
              loop=True)
    for side in (-1, 1):
        # Three stepped speed fins of light beside the lettering.
        for i in range(3):
            width = 0.092 - i * 0.012
            x = side * (0.752 + width * 0.5)
            y = 0.040 * (1 - i)
            part.rbox((x, y, z(0.072)), (width, 0.015, 0.022), "75f6df", "neon", 0.006)
            part.rbox((x, y - 0.014, z(0.064)), (width + 0.016, 0.008, 0.016), "e6b56f", "brass", 0.003)
        # Art-Deco fin lamp standing proud of each rolled end.
        fin = [(side * 0.858, -0.098), (side * 0.884, -0.064), (side * 0.884, 0.064), (side * 0.858, 0.098),
               (side * 0.846, 0.064), (side * 0.846, -0.064)]
        part.prism(fin, z(0.050), z(0.091), "75f6df", "neon", 0.008)
        part.tube([(x, y, z(0.058)) for x, y in fin], 0.006, "e6b56f", "brass", 5, loop=True)
        for y in (-0.100, 0.100):
            part.ball((side * 0.690, y, z(0.082)), (0.0085, 0.0085, 0.006), "e6b56f", "brass", 8, 4)


def marquee_head():
    part = Part("Head")
    part.prism(chamfered(0.880, 0.142, 0, 0, 0.068), 0.050, -0.052, "123134", "lacquer", 0.014)
    part.tube([(x, y, -0.046) for x, y in chamfered(0.880, 0.141, 0, 0, 0.066)], 0.008, "e6b56f", "brass", 6,
              loop=True)
    part.tube([(x, y, 0.044) for x, y in chamfered(0.880, 0.141, 0, 0, 0.066)], 0.008, "e6b56f", "brass", 6,
              loop=True)
    marquee_face(part, -1)
    for side in (-1, 1):
        # Rolled brass end with turned beads and finials.
        x = side * 0.899
        part.lathe((x, 0, 0), Y, [(0.030, -0.135), (0.041, -0.118), (0.035, -0.106), (0.035, 0.106),
                                  (0.041, 0.118), (0.030, 0.135)], "e6b56f", "brass", 20)
        for y in (-0.078, 0.078):
            part.torus((x, y, 0), Y, 0.035, 0.0055, "e6b56f", "brass", 20, 6)
        for end in (-1, 1):
            part.lathe((x, end * 0.135, 0), Y * end, [(0.024, 0), (0.012, 0.008), (0.019, 0.019),
                                                       (0.010, 0.028), (0, 0.033)], "e6b56f", "brass", 14)
    # A small sunrise crest; the lettering plate below stays flat.
    part.prism([(-0.135, 0.130), (0.135, 0.130), (0.090, 0.152), (-0.090, 0.152)], 0.030, -0.060, "e6b56f",
               "brass", 0.006)
    for k in range(-4, 5):
        a = radians(k * 19)
        part.tube([(sin(a) * 0.036, 0.142 + cos(a) * 0.012, -0.045),
                   (sin(a) * 0.092, 0.142 + cos(a) * 0.033, -0.045)], [0.0045, 0.0028], "e6b56f", "brass", 5)
    part.ball((0, 0.150, -0.045), (0.028, 0.018, 0.018), "75f6df", "neon", 14, 6)
    inside(part, (-0.941, -0.171, -0.095), (0.941, 0.180, 0.095))
    for f in part.faces:
        for i in f[0]:
            p = part.v[i]
            assert not (abs(p.x) < 0.66 and abs(p.y) < 0.085 and p.z < -0.0758), ("lettering", p)
    return part


def marquee_reverse():
    part = Part("Reverse")
    marquee_face(part, 1)
    inside(part, (-0.941, -0.15, 0.030), (0.941, 0.15, 0.095))
    return part


def marquee_post():
    part = Part("Post")
    part.lathe((0, 0, 0), Y, [(0.052, -0.001), (0.058, 0.006), (0.056, 0.020), (0.040, 0.032), (0.044, 0.052),
                              (0.034, 0.070), (0.026, 0.084), (0.040, 0.104), (0.040, 0.118), (0.025, 0.132)],
               "e6b56f", "brass", 24)
    # Fluted shaft with entasis: sixteen shallow channels.
    seg = 48
    rings = []
    for y, radius in ((0.128, 0.026), (0.24, 0.0275), (0.36, 0.0265), (0.47, 0.024), (0.515, 0.023)):
        ring = []
        for j in range(seg):
            a = tau * j / seg
            k = radius - (0.0045 if j % 3 == 2 else 0.0)
            ring.append(V((k * cos(a), y, k * sin(a))))
        rings.append(ring)
    part.rings(rings, "e6b56f", "brass", smooth=False, closed=True, cap0=True, cap1=True)
    part.lathe((0, 0, 0), Y, [(0.026, 0.512), (0.038, 0.526), (0.026, 0.538), (0.028, 0.550), (0.043, 0.578),
                              (0.043, 0.592), (0.030, 0.601)], "e6b56f", "brass", 24)
    inside(part, (-0.059, -0.0011, -0.059), (0.059, 0.6011, 0.059))
    return part


def build_marquee():
    export("campaign_station_marquee.glb", [marquee_head(), marquee_reverse(), marquee_post()])


# =============================================================== unload sack
# Every part stays within the envelope the flight path was tuned to.

CLOTH, CLOTH_DEEP, CORD, TAG = "1f8d89", "0f545b", "e8c27a", "fff1cd"


def radial(p):
    return sqrt(p.x * p.x + p.z * p.z)


def sack_ring(y, radius, pleat, twist=0.0, sag=0.0, folds=12, count=48):
    ring = []
    for j in range(count):
        a = tau * j / count
        wave = cos(folds * a + twist)
        uneven = 0.45 * sin(3 * a + 1.3) + 0.3 * sin(5 * a - 0.7)
        r = radius - pleat * (0.5 - 0.5 * wave) ** 0.8 * 2.0 + pleat * uneven * 0.6
        r = max(0.0, min(0.174, r))
        ring.append(V((sin(a) * r, y + sag * sin(2 * a + 0.6), -cos(a) * r)))
    return ring


def sack_base():
    part = Part("Base")
    profile = [(-0.149, 0.050, 0.000, 0.0), (-0.146, 0.103, 0.004, 0.0), (-0.135, 0.138, 0.007, 0.002),
               (-0.114, 0.164, 0.009, 0.003), (-0.090, 0.173, 0.008, 0.004), (-0.064, 0.170, 0.006, 0.004),
               (-0.038, 0.173, 0.006, 0.004), (-0.010, 0.171, 0.007, 0.003), (0.016, 0.164, 0.009, 0.002),
               (0.040, 0.146, 0.012, 0.002), (0.064, 0.116, 0.013, 0.001), (0.086, 0.084, 0.012, 0.0),
               (0.104, 0.062, 0.010, 0.0), (0.118, 0.050, 0.007, 0.0), (0.124, 0.047, 0.006, 0.0)]
    rings = [sack_ring(y, r, p, twist=y * 5.0, sag=s) for y, r, p, s in profile]
    for ring in rings:
        for p in ring:
            p.y = max(-0.149, min(0.124, p.y))
            # The claim tag presses a shallow flat into the front of the cloth.
            weight = 1.0 - smoothstep(0.046, 0.080, abs(p.x - 0.014))
            if weight > 0 and p.z < 0 and -0.052 < p.y < 0.085:
                flat = -0.140 - (0.078 - p.y) * 0.29 + 0.007
                p.z += max(0.0, flat - p.z) * weight

    def dye(c):
        if c.y < -0.138:
            return CLOTH_DEEP
        if -0.070 < c.y < -0.040:
            return BRASS
        return CLOTH

    part.rings(rings, dye, "cloth", cap0=True, cap1=True, closed=True)
    # Stitched seams either side of the woven band.
    for y in (-0.072, -0.038):
        for j in range(48):
            a = tau * j / 48
            radius = 0.1718
            part.tube([(sin(a - 0.028) * radius, y, -cos(a - 0.028) * radius),
                       (sin(a + 0.028) * radius, y, -cos(a + 0.028) * radius)], 0.0018, CORD, "cloth", 3,
                      caps=False)
    inside(part, (-0.174, -0.149, -0.174), (0.174, 0.124, 0.174))
    return part


def sack_top():
    part = Part("Top")
    outer = [(0.122, 0.040, 0.004), (0.136, 0.046, 0.007), (0.152, 0.058, 0.012), (0.172, 0.074, 0.015),
             (0.190, 0.086, 0.015), (0.198, 0.090, 0.013)]
    inner = [(0.194, 0.082, 0.012), (0.180, 0.066, 0.010), (0.166, 0.040, 0.006)]
    rings = [sack_ring(y, r, p, twist=y * 14, sag=0.004 if y > 0.18 else 0.0, folds=10) for y, r, p in outer + inner]
    # Skin the outside and the mouth lining apart so the dye never patches the pleats.
    # Open shells keep their authored winding, so run each from the top down to face outward.
    part.rings(rings[:len(outer)][::-1], CLOTH, "cloth", cap1=True)
    part.rings(rings[len(outer) - 1:][::-1], CLOTH_DEEP, "cloth", cap0=True)
    part.tube(sack_ring(0.1965, 0.087, 0.013, twist=0.198 * 14, sag=0.004, folds=10), 0.0028, "73e9ca",
              "cloth", 5, loop=True)
    inside(part, (-0.093, 0.118, -0.093), (0.093, 0.203, 0.093))
    return part


def sack_collar():
    part = Part("Collar")
    part.lathe((0, 0, 0), Y, [(0.0605, 0.1148), (0.0630, 0.1185), (0.0570, 0.1220), (0.0555, 0.1385),
                              (0.0600, 0.1420), (0.0560, 0.1452)], BRASS_HI, "cloth", 32)
    for j in range(32):
        a = tau * j / 32
        part.tube([(sin(a) * 0.0572, 0.123, -cos(a) * 0.0572), (sin(a) * 0.0562, 0.137, -cos(a) * 0.0562)],
                  0.0024, BRASS, "cloth", 4)
    inside(part, (-0.0631, 0.1145, -0.0631), (0.0631, 0.1456, 0.0631))
    return part


def sack_cord():
    """Braided drawstring with two knotted, tasselled tails."""
    part = Part("Cord")
    for phase, color in ((0.0, CORD), (pi, "b8894a")):
        path = []
        for i in range(96):
            a = tau * i / 96
            twist = a * 18 + phase
            radius = 0.0605 + 0.0032 * cos(twist)
            path.append(V((sin(a) * radius, 0.1105 + 0.0032 * sin(twist), -cos(a) * radius)))
        part.tube(path, 0.0034, color, "cloth", 5, loop=True)
        for side in (-1, 1):
            tail = []
            for i in range(10):
                f = i / 9
                twist = f * 17 + phase
                tail.append(V((side * (0.014 + 0.052 * f) + 0.0028 * cos(twist),
                               0.108 - 0.074 * f ** 1.5 + 0.0028 * sin(twist),
                               -(0.062 + 0.094 * sin(f * pi / 2)))))
            part.tube(tail, 0.0031, color, "cloth", 5)
    part.ball((0, 0.110, -0.064), (0.014, 0.010, 0.009), CORD, "cloth", 10, 6)
    for side in (-1, 1):
        end = V((side * 0.066, 0.034, -0.156))
        part.ball(end, 0.0065, BRASS, "cloth", 8, 5)
        for k in (-1, 0, 1):
            part.tube([end, end + V((k * 0.005, -0.022, -0.001))], [0.003, 0.0012], CORD, "cloth", 4)
    inside(part, (-0.174, -0.02, -0.174), (0.174, 0.124, 0.174))
    return part


def sack_tag():
    """Claim check hanging from a string, tipped towards the cleaner."""
    part = Part("Ticket")
    top = V((0.012, 0.078, -0.140))
    down = V((0.03, -1.0, -0.285)).normalized()
    right = V((1, 0.10, 0)).normalized()
    right = (right - down * right.dot(down)).normalized()
    front = right.cross(-down).normalized()
    if front.z > 0:
        front = -front

    def at(x, y, lift=0.0):
        return top + right * x + down * y + front * lift

    def slab(outline, lift, color):
        pts = [at(x, y, lift) for x, y in outline]
        back = [at(x, y, lift - 0.004) for x, y in outline]
        part.rings([back, pts], color, "cloth", smooth=False, cap0=True, cap1=True, closed=True)

    slab([(-0.018, 0.0), (0.018, 0.0), (0.034, 0.018), (0.034, 0.105), (-0.034, 0.105), (-0.034, 0.018)],
         0.0, TAG)
    slab([(-0.027, 0.034), (0.027, 0.034), (0.027, 0.047), (-0.027, 0.047)], 0.0018, "193e46")
    for x in (-0.024, -0.012, -0.003, 0.011, 0.019):
        slab([(x, 0.058), (x + 0.0055, 0.058), (x + 0.0055, 0.078), (x, 0.078)], 0.0018, "193e46")
    slab([(-0.027, 0.087), (0.027, 0.087), (0.027, 0.096), (-0.027, 0.096)], 0.0018, "d58029")
    part.torus(at(0, 0.016, 0.002), front, 0.0072, 0.0026, BRASS, "cloth", 14, 5)
    part.tube([at(0, 0.014, 0.003), (0.006, 0.096, -0.116), (0.002, 0.108, -0.076), (0.0, 0.112, -0.052)],
              0.0022, CORD, "cloth", 5)
    inside(part, (-0.174, -0.149, -0.174), (0.174, 0.124, 0.174))
    return part


def build_sack():
    parts = [sack_base(), sack_top(), sack_collar(), sack_tag(), sack_cord()]
    shade = Shade(0.55, 0.06)
    export("campaign_unload_sack.glb", parts, shade, {p.name: parts for p in parts})


# ============================================================ exhibit plaques
# Nameplate, reliefs and rope are in marker space (+Z out of the wall).
# The stanchions stand on the floor, 77.5 mm in front of that plane.

POSTS, POST_PLANE = 1.02, 0.0775


def nameplate():
    part = Part("Nameplate")
    part.prism(chamfered(0.612, 0.128, 0, 0, 0.044), 0.0, 0.011, "ffc06b", "gold", 0.004)
    part.prism(chamfered(0.588, 0.108, 0, 0, 0.032), 0.006, 0.016, "11272e", "inlay", 0.002)
    part.tube([(x, y, 0.016) for x, y in chamfered(0.598, 0.116, 0, 0, 0.037)], 0.0100, "ffc06b", "gold", 8,
              loop=True)
    part.tube([(x, y, 0.017) for x, y in chamfered(0.567, 0.090, 0, 0, 0.024)], 0.0026, "ffc06b", "gold", 5,
              loop=True)
    for side in (-1, 1):
        part.rbox((side * 0.359, 0, 0.019), (0.009, 0.150, 0.008), "ffc06b", "gold", 0.003)
        for dx in (-0.016, 0.016):
            part.rbox((side * 0.359 + dx, 0, 0.018), (0.003, 0.108, 0.006), "ffc06b", "gold", 0.001)
        # Stepped Art-Deco ears with a turned rosette.
        for k, (w, h) in enumerate(((0.016, 0.094), (0.012, 0.064), (0.008, 0.036))):
            part.rbox((side * (0.620 + k * 0.015), 0, 0.009), (w, h * 2 - 0.012 * k, 0.016 - 0.002 * k), "ffc06b",
                      "gold", 0.004)
        for x in (side * 0.540,):
            for y in (-0.074, 0.074):
                part.lathe((x, y, 0.015), Z, [(0.012, 0), (0.010, 0.006), (0.005, 0.009), (0, 0.010)], "ffc06b",
                           "gold", 12)
    # The seal ring that frames the live check mark.
    part.torus((0.467, 0, 0.034), Z, 0.079, 0.008, "ffc06b", "gold", 32, 8)
    # A sunburst crowns the plate inside the picking height.
    part.rbox((0, 0.131, 0.012), (0.20, 0.010, 0.014), "ffc06b", "gold", 0.003)
    for k in range(-4, 5):
        a = radians(k * 20)
        part.tube([(sin(a) * 0.028, 0.134 + cos(a) * 0.006, 0.012),
                   (sin(a) * 0.082, 0.134 + cos(a) * 0.022, 0.012)], [0.0045, 0.0022], "ffc06b", "gold", 5)
    inside(part, (-0.66, -0.142, -0.001), (0.66, 0.160, 0.043))
    for f in part.faces:
        for i in f[0]:
            p = part.v[i]
            assert not (abs(p.x) < 0.33 and abs(p.y) < 0.07 and p.z > 0.0215), ("inscription", p)
    return part


def relief(i):
    part = Part(f"Relief{i}")

    def gold(path, radius, sides=7):
        part.tube([(x, y, z) for x, y, z in path], radius, "ffc06b", "gold", sides)

    if i == 0:  # party popper, streamers and confetti
        gold([(-0.533, -0.068, 0.028), (-0.458, 0.012, 0.030)], [0.007, 0.019], 14)
        part.torus((-0.458, 0.012, 0.030), (0.68, 0.73, 0), 0.020, 0.0035, "ffc06b", "gold", 16, 6)
        for f in (0.3, 0.62):
            c = V((-0.533, -0.068, 0.028)).lerp(V((-0.458, 0.012, 0.030)), f)
            part.torus(c, (0.68, 0.73, 0), 0.007 + 0.012 * f, 0.0028, "ffc06b", "gold", 14, 5)
        for k, spread in enumerate((0.1, 0.79, 1.48)):
            path = []
            for j in range(8):
                f = j / 7
                r = 0.028 + 0.056 * f
                wig = 0.009 * sin(f * 9 + k)
                path.append((-0.45 + cos(spread) * r - sin(spread) * wig,
                             0.021 + sin(spread) * r + cos(spread) * wig, 0.025))
            gold(path, 0.0042, 5)
        for x, y in ((-0.40, 0.085), (-0.372, 0.048), (-0.452, 0.094), (-0.392, -0.012)):
            part.rbox((x, y, 0.022), (0.012, 0.012, 0.010), "ffc06b", "gold", 0.003)
    elif i == 1:  # monocle and chain
        part.torus((-0.485, 0.019, 0.028), Z, 0.056, 0.0095, "ffc06b", "gold", 32, 10)
        part.torus((-0.485, 0.019, 0.022), Z, 0.043, 0.0028, "ffc06b", "gold", 28, 5)
        gold([(-0.515, 0.030, 0.022), (-0.487, 0.054, 0.022)], 0.0034, 5)
        for j in range(10):
            f = j / 9
            x = -0.428 + 0.022 * sin(f * pi) - 0.020 * f
            y = 0.012 - 0.096 * f
            part.torus((x, y, 0.023), Z if j % 2 else (0.7, 0, 0.7), 0.0072, 0.0024, "ffc06b", "gold", 10, 4)
    else:  # broom
        gold([(-0.492, 0.006, 0.027), (-0.428, 0.091, 0.027)], 0.0092, 10)
        part.ball((-0.425, 0.095, 0.027), 0.013, "ffc06b", "gold", 10, 6)
        for f in (0.0, 1.0):
            gold([(-0.507 + f * 0.014, 0.010 + f * 0.018, 0.031), (-0.482 + f * 0.014, -0.010 + f * 0.018, 0.031)],
                 0.0058)
        for j in range(9):
            f = j / 8
            gold([(-0.500 + 0.016 * f, 0.010 - 0.018 * f, 0.026 + 0.003 * (j % 2)),
                  (-0.570 + 0.104 * f, -0.040 - 0.052 * f, 0.022 + 0.003 * (j % 2))], [0.0075, 0.0030], 5)
    inside(part, (-0.60, -0.11, 0.004), (-0.362, 0.11, 0.056))
    return part


def stanchions():
    part = Part("Stanchion")
    for side in (-1, 1):
        x = side * POSTS
        part.lathe((x, 0, 0), Y, [(0.052, 0.0), (0.055, 0.016), (0.042, 0.026), (0.047, 0.036), (0.028, 0.058),
                                  (0.020, 0.075), (0.026, 0.094), (0.017, 0.110), (0.0155, 0.54),
                                  (0.027, 0.556), (0.018, 0.570), (0.024, 0.590), (0.030, 0.612),
                                  (0.020, 0.630), (0.012, 0.638)], "ffc06b", "gold", 24)
        part.ball((x, 0.658, 0), 0.024, "ffc06b", "gold", 16, 10)
        for y in (0.20, 0.47):
            part.torus((x, y, 0), Y, 0.019, 0.0055, "ffc06b", "gold", 20, 6)
        part.torus((x - side * 0.024, 0.612, 0), Z, 0.012, 0.0036, "ffc06b", "gold", 14, 5)
    inside(part, (-1.08, -0.001, -0.056), (1.08, 0.684, 0.056))
    return part


def rope():
    part = Part("Rope")
    start = 0.612 - 0.806  # world height of the hooks in marker space
    reach = POSTS - 0.052

    def centre(f):
        x = -reach + 2 * reach * f
        return V((x, start - 0.118 * (1 - (x / reach) ** 2), POST_PLANE))

    for phase in (0.0, tau / 3, 2 * tau / 3):
        path = []
        for i in range(121):
            f = i / 120
            a = f * tau * 22 + phase
            path.append(centre(f) + V((0, 0.0085 * cos(a), 0.0085 * sin(a))))
        part.tube(path, 0.0115, "8d2740", "velvet", 6)
    for side in (-1, 1):
        f = 0.0 if side < 0 else 1.0
        end = centre(f)
        part.cyl(end, X, 0.022, 0.040, "ffc06b", "gold", 16)
        part.torus(end + X * side * 0.028, Z, 0.012, 0.0038, "ffc06b", "gold", 14, 5)
    inside(part, (-1.02, -0.34, 0.05), (1.02, -0.16, 0.105))
    return part


def build_plaques():
    export("campaign_exhibit_plaque.glb", [nameplate(), relief(0), relief(1), relief(2), stanchions(), rope()])


# ====================================================================== main

BUILDERS = {"mail_ship": build_mail_ship, "collector": build_collector, "cockpit": build_cockpit,
            "marquee": build_marquee, "sack": build_sack, "plaques": build_plaques}


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in wanted or BUILDERS:
        BUILDERS[name]()
    print("PROPS complete", flush=True)


main()
