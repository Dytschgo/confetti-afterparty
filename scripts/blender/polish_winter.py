"""Winter Garden close-up kit: rockery, citrus trees, market kiosk, plants, lamps.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/polish_winter.py [-- winter_rockery ...]

Every number is a Godot metre (+Y up). Colours live in vertex colours. All but
the citrus trees wear the room's own finish shader (maps/winter/craft.gd), whose
colour alpha is a finish index: 1 matte, 0.5 metal, 0.07 lit from inside.
"""
from math import atan2, cos, hypot, pi, sin, sqrt, tau
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector as V, noise

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_winter_ocean_tidal import Kit, UP, X, Z, bez, icosphere, ortho  # noqa: E402
from prop_mesh import point  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/props/rebuild"
GOLDEN = 2.399963


def ink(hexes, finish=1.0, slot=0):
    return tuple(c / 255 for c in bytes.fromhex(hexes)) + (finish, slot)


def shade(c, f):
    return tuple(min(1.0, max(0.0, x * f)) for x in c[:3]) + c[3:]


def mix(a, b, t):
    t = min(1.0, max(0.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a[:3], b[:3])) + a[3:]


def step(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def n3(p, f=1.0, seed=0.0):
    return noise.noise(V(p) * f + V((seed * 1.7, seed * 0.9, seed * 2.3)))


# The room palette, copied from craft.gd.
INK, DEEP, JADE, MALACHITE = ink("103342"), ink("0b414a"), ink("126064"), ink("298483")
BRONZE, GOLD, EDGE = ink("ae672e", .5), ink("edaf54", .5), ink("ffda88", .5)
IVORY, LAMP, HONEY = ink("ffeac7"), ink("fff2bc", .067), ink("ffc168", .067)
RASPBERRY, PLUM, PORCELAIN = ink("ce344f"), ink("863645"), ink("fff1d7")


class Paint(Kit):
    """A Kit whose "material" is the colour itself; tint() repaints vertices."""

    def __init__(self):
        super().__init__()
        self.over, self.normal = {}, {}

    def mark(self):
        return len(self.v)

    def tint(self, start, fn):
        for i in range(start, len(self.v)):
            self.over[i] = fn(self.v[i])

    def face_out(self, start, fn):
        for i in range(start, len(self.v)):
            self.normal[i] = fn(self.v[i])

    def block(self, c, size, col, bev=0.012, axes=None):
        """A box with chamfered edges."""
        c = V(c)
        axes = axes or (X, UP, Z)
        h = [s / 2 for s in size]
        b = min(bev, min(h) * 0.8)
        pts, at = [], {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    s = (sx, sy, sz)
                    for face in range(3):
                        at[s, face] = len(pts)
                        q = [s[i] * (h[i] if i == face else h[i] - b) for i in range(3)]
                        pts.append(c + axes[0] * q[0] + axes[1] * q[1] + axes[2] * q[2])
        faces = []
        for f in range(3):
            a, d = (f + 1) % 3, (f + 2) % 3
            for s in (-1, 1):
                def key(u, w):
                    k = [0, 0, 0]
                    k[f], k[a], k[d] = s, u, w
                    return tuple(k)
                quad = [at[key(-1, -1), f], at[key(1, -1), f], at[key(1, 1), f], at[key(-1, 1), f]]
                faces.append(quad if s > 0 else quad[::-1])
            for u in (-1, 1):
                for w in (-1, 1):
                    def end(t):
                        k = [0, 0, 0]
                        k[f], k[a], k[d] = t, u, w
                        return tuple(k)
                    quad = [at[end(-1), a], at[end(1), a], at[end(1), d], at[end(-1), d]]
                    faces.append(quad if u * w > 0 else quad[::-1])
        for s in {key for key, _ in at}:
            tri = [at[s, 0], at[s, 1], at[s, 2]]
            faces.append(tri if s[0] * s[1] * s[2] > 0 else tri[::-1])
        self.poly(pts, faces, col, False, True)

    def turned(self, at, rows, seg, axis=UP, phase=0.0):
        """A lathe whose rows are (radius, height, colour of the band above)."""
        start = len(self.m)
        self.lathe(at, [r[:2] for r in rows], None, seg, axis, phase=phase)
        for i in range(len(rows) - 1):
            for j in range(seg):
                self.m[start + i * seg + j] = rows[i][2]

    def build(self, name, slots=None, linear=False, sharp=38):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([point(p) for p in self.v], [], self.f)
        for m in slots or [bpy.data.materials.new(name + "Paint")]:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", [c[4] for c in self.m])
        mesh.polygons.foreach_set("use_smooth", self.sm)
        layer = mesh.color_attributes.new("Paint", "FLOAT_COLOR", "CORNER")
        for face, col in zip(mesh.polygons, self.m):
            for c in face.loop_indices:
                q = self.over.get(mesh.loops[c].vertex_index, col)[:4]
                if linear:
                    q = tuple(((x + .055) / 1.055) ** 2.4 if x > .04045 else x / 12.92 for x in q[:3]) + (1.0,)
                layer.data[c].color = q
        mesh.color_attributes.active_color = layer
        mesh.update()
        if sharp:
            mesh.set_sharp_from_angle(angle=sharp * pi / 180)
        if self.normal:
            mesh.normals_split_custom_set_from_vertices(
                [point(self.normal[i]) if i in self.normal else V() for i in range(len(self.v))])
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def ship(stem, objects, limits):
    """Export the objects and hold each to its box and triangle budget."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        low, high, budget = limits[obj.name]
        obj.data.calc_loop_triangles()
        tris = len(obj.data.loop_triangles)
        pts = [V((p.co.x, p.co.z, -p.co.y)) for p in obj.data.vertices]
        lo = [round(min(p[i] for p in pts), 3) for i in range(3)]
        hi = [round(max(p[i] for p in pts), 3) for i in range(3)]
        print(f"POLISH {stem}/{obj.name}: {tris} tris {lo} {hi}", flush=True)
        assert tris <= budget, (obj.name, tris, budget)
        assert all(lo[i] >= low[i] - 1e-3 and hi[i] <= high[i] + 1e-3 for i in range(3)), (obj.name, lo, hi)
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / (stem + ".glb")), export_format="GLB", use_selection=True,
                              export_yup=True, export_normals=True, export_texcoords=False,
                              export_vertex_color="ACTIVE", export_animations=False, export_cameras=False,
                              export_lights=False)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()


# ------------------------------------------------------------- plant kit

PETALS = {"Blush": "ff96b2", "Rose": "f34583", "Snowdrop": "fff4ea", "Poppy": "ff5452"}
GREENS = [ink("1f7048"), ink("52963c"), ink("8fba42"), ink("2f8a58")]


def petal(k, angle, rows, hue, throat, tip, notch, twist):
    """A folded blade. Roll one shoulder forward so petals overlap like a pinwheel."""
    d, s = V((cos(angle), sin(angle), 0)), V((-sin(angle), cos(angle), 0))
    start, pts, faces, cols = k.mark(), [], [], []
    for i, (r, w, z) in enumerate(rows):
        t = i / (len(rows) - 1)
        c = mix(throat, hue, t * 1.9) if t < .53 else mix(hue, tip, (t - .53) * 2.1)
        p = d * r + Z * (z + twist * t * t) + s * (.072 * t * t)
        if not i:
            pts.append(p)
            cols.append(throat)
            continue
        shoulder = (s + Z * .23) * w
        pts += [p - shoulder, p - d * (notch if t == 1 else 0) - Z * w * .33, p + shoulder]
        cols += [shade(c, .88), mix(c, throat, .47 * sin(t * pi)), mix(c, tip, .24)]
        if i == 1:
            faces += [(0, 2, 1), (0, 3, 2)]
        else:
            a = len(pts) - 6
            faces += [(a, a + 1, a + 4, a + 3), (a + 1, a + 2, a + 5, a + 4)]
    k.poly(pts, faces, hue)
    for i, c in enumerate(cols):
        k.over[start + i] = c


def bloom(name, double, low):
    k = Paint()
    hue = ink(PETALS[name])
    throat = mix(hue, ink("a31547") if name != "Snowdrop" else ink("ffac47"), .82)
    tip = mix(hue, ink("fffaf2"), .56)
    # Reach, spread and cup in the XY plane used by the thaw shader.
    profiles = {
        "Blush": (5, .07, [(.08,0,.03), (.40,.255,.16), (.73,.37,.24), (.90,.31,.25), (.99,.155,.21)]),
        "Rose": (5, -.045, [(.07,0,.03), (.42,.34,.14), (.70,.465,.21), (.88,.34,.24), (.95,.18,.31)]),
        "Snowdrop": (6, -.095, [(.07,0,.03), (.38,.20,.12), (.66,.27,.26), (.81,.18,.29), (.91,.072,.22)]),
        "Poppy": (4, .04, [(.07,0,.03), (.39,.35,.13), (.69,.52,.24), (.88,.44,.27), (.97,.21,.20)]),
    }
    count, notch, rows = profiles[name]
    for i in range(count):
        a = tau * i / count
        petal(k, a, rows[::2] if low else rows, shade(hue, 1 + .065 * sin(3.7 * i)), throat, tip,
              notch, .065 * sin(2.5 * i))
        if double and not low:
            petal(k, a + pi / count, [(.08,0,.08), (.41,.26,.30), (.56,.14,.40)],
                  hue, throat, tip, -.035, .042 * cos(2.1 * i))
    # A single fluted pollen head with a luminous centre.
    start = k.mark()
    heart = .215 if double else .16
    lobes = 5 if low or double else 6
    pts = [Z * (heart + .09)]
    for i in range(2 * lobes):
        d = X * cos(pi * i / lobes) + UP * sin(pi * i / lobes)
        pts.append(d * (.123 if i % 2 else .216) + Z * (heart + (.0 if i % 2 else .065)))
    pts.append(Z * .012)
    faces = []
    for i in range(2 * lobes):
        j = (i + 1) % (2 * lobes) + 1
        faces += [(0, i + 1, j), (len(pts) - 1, j, i + 1)]
        k.over[start + 1 + i] = ink("db7523", .067) if i % 2 else LAMP
    k.poly(pts, faces, HONEY, False)
    k.over[start] = ink("ffd75b", .067)
    # Keep the corolla forward of the hosta blades as the beds open.
    if name == "Rose":
        for p in k.v:
            p.z += .115
    k.lathe((0, 0, 0), [(0, -.09), (.145, .17 if name == "Rose" else .05)], GREENS[0], 6, Z)
    return k.build(name + ("Low" if low else ""), sharp=0)


def blade(k, base, way, up, length, width, col, arch, rows=4, fold=.35, twist=0):
    """An arching leaf with a creased midrib and a pointed tip."""
    side = way.cross(UP).normalized()
    start, pts, cols, faces = k.mark(), [], [], []
    for i in range(rows):
        t = i / rows
        w = width * (.16 + .84 * sin(pi * (t * .86 + .12)) ** .8) if i else width * .16
        p = base + way * length * (.30 * t + .70 * t * t) + UP * up * (t * (1 + arch) - arch * t ** 2.4)
        lift = UP * w * fold
        c = mix(shade(col, .58), shade(col, 1.10), t * 1.25)
        if twist:
            # A slight corkscrew exposes the pale margins on the hostas.
            p += side * (twist * width * t * t)
            across = side * w + UP * (twist * w * t)
            edge = mix(c, ink("dbeb80"), (.45 if width > .10 else .17) * t)
            pts += [p - across + lift, p, p + across + lift]
            cols += [edge, shade(c, .73), shade(edge, 1.08)]
        else:
            pts += [p - side * w + lift, p, p + side * w + lift]
            cols += [c, shade(c, .84), shade(c, 1.09)]
        if i:
            a = i * 3 - 3
            faces += [(a, a + 1, a + 4, a + 3), (a + 1, a + 2, a + 5, a + 4)]
    pts.append(base + way * length + UP * up + side * (twist * width))
    cols.append(shade(col, 1.24))
    a = rows * 3 - 3
    faces += [(a, a + 1, a + 3), (a + 1, a + 2, a + 3)]
    if twist:
        # Veins meet at a single point beneath the soil line.
        pts, cols = [pts[1]] + pts[3:], [cols[1]] + cols[3:]
        faces = [(0, 2, 1), (0, 3, 2)] + [tuple(i - 2 for i in f) for f in faces[2:]]
    k.poly(pts, faces, col)
    for i, c in enumerate(cols):
        k.over[start + i] = c


def fronds(variant, low):
    """0: arching strap leaves. 1: broad hosta leaves with a few spears."""
    k = Paint()
    n = (6 if low else 9) if variant == 0 else (6 if low else 8)
    for i in range(n):
        a = i * GOLDEN + variant
        d = V((cos(a), 0, sin(a)))
        s = (i % 4) / 3
        if variant == 0:
            blade(k, d * .03, d, .745 - .385 * s, .30 + .36 * s, .075 + .012 * (i % 3), GREENS[i % 4], .35 + .75 * s,
                  2 if low else 4, twist=.68 * cos(a * 2))
        else:
            blade(k, d * .02, d, .74 - .50 * s, .34 + .28 * s, .135 - .02 * (i % 2), GREENS[(i + 1) % 4],
                  .55 + .75 * s, 2 if low else 4, .28, twist=.80 * cos(a * 2))
    # Narrow upright shoots behind the blooms. Keep taller leaves close to
    # the root axis, where they cannot reach through the outer petals.
    for sign in (-1, 1):
        blade(k, V(), X * sign, .99 + .06 * sign, .057, .047, GREENS[3], .16, 2, twist=sign * .38)
    return k.build(f"Fronds{variant}" + ("Low" if low else ""), sharp=0)


def ivy(low):
    k = Paint()

    def at(t):
        return V((.036 * sin(5.2 * t), -t, .13 * sqrt(t)))
    path = [at(i / 7) for i in range(8)]
    k.sheet([[p - X * .006, p + X * .006] for p in path], shade(GREENS[0], .8))
    n = 8 if low else 15
    for i in range(n):
        t = (i + .6) / n
        p = at(t)
        sgn = 1 if i % 2 else -1
        size = .150 - .070 * t
        way = (X * sgn * .85 - UP * (.45 + .3 * (i % 3)) + Z * (.30 + .25 * cos(i * 1.7))).normalized()
        face = (Z * .9 + UP * .5 + X * sgn * .2).normalized()
        side = way.cross(face).normalized()
        face = side.cross(way)
        # A heart-shaped leaf: two shoulders, two flanks and the tip.
        rim = [(.10, .46), (.42, .50), (.72, .27), (1.0, 0), (.72, -.27), (.42, -.50), (.10, -.46)]
        start = k.mark()
        heart = p + way * size * .16
        pts = [heart] + [p + way * size * u + side * size * w - face * size * (.55 * w * w + .22 * u * u)
                         for u, w in rim] + [heart + way * size * .02]
        k.poly(pts, [(0, j, j + 1) for j in range(1, 7)], GREENS[0])
        base = GREENS[(1, 0, 3, 2)[i % 4]]
        for j in range(len(pts)):
            k.over[start + j] = shade(base, .80 if j in (0, 8) else (1.18 if j == 4 else 1.0 + .07 * (j < 4)))
    return k.build("Maidenhair" + ("Low" if low else ""), sharp=0)


def glazing(k, rows, seg, bars, r, out):
    """Thin bronze bars that follow a turned glass profile."""
    for i in range(bars):
        a = tau * i / bars
        d = V((cos(a), 0, sin(a)))
        k.tube([d * (rr + out) + UP * h for rr, h in rows], r, BRONZE, 3, caps=False)


def lantern(low):
    k = Paint()
    seg = 8 if low else 12
    glass = [(.108, .072), (.136, .17), (.142, .26), (.128, .372)]
    k.turned((0, 0, 0), [(.160, 0, BRONZE), (.166, .024, GOLD), (.150, .048, DEEP), (.112, .062, EDGE),
                         (.106, .076, BRONZE)], seg)
    start = k.mark()
    k.lathe((0, 0, 0), glass, LAMP, seg)
    k.tint(start, lambda p: mix(LAMP, HONEY, abs(p.y - .22) / .16))
    cap = [(.126, .366, BRONZE), (.196, .374, EDGE), (.204, .392, DEEP), (.144, .417, JADE),
           (.062, .488, EDGE), (.026, .505, GOLD), (.040, .530, GOLD), (.0, .570, GOLD)]
    # Raised gilded ribs divide the bell roof into six enamel leaves.
    start = k.mark()
    k.turned((0, 0, 0), cap, seg)
    for i in range(seg):
        for j in (2, 3, 4):
            if i % 2:
                k.v[start + j * seg + i].y += .013 if j == 3 else -.005
            elif not low and j == 3:
                k.over[start + j * seg + i] = MALACHITE
        if not low and not i % 2:
            d = (k.v[start + 2 * seg + i] - UP * cap[2][1]).normalized()
            k.tube([d * (r + .002) + UP * (y + .003) for r, y, _ in cap[2:5]], .006, GOLD, 3, caps=False)
    glazing(k, [glass[0], glass[2], glass[3]], seg, 4 if low else 6, .009, .009)
    return k.build("Gaslights" + ("Low" if low else ""), sharp=50)


def globe(low):
    k = Paint()
    seg = 10 if low else 12
    rows = 5 if low else 6
    # Glass sphere centred at -0.02, cap and hanging stem above it.
    k.turned((0, 0, 0), [(0, -.236, GOLD), (.022, -.222, GOLD), (.014, -.206, GOLD), (.052, -.194, BRONZE),
                         (.058, -.180, BRONZE)], seg)
    ball = []
    for i in range(rows + 1):
        th = .29 + (2.62 - .29) * i / rows
        ball.append((.200 * sin(th), -.018 - .186 * cos(th)))
    start = k.mark()
    k.lathe((0, 0, 0), ball, HONEY, seg)
    k.tint(start, lambda p: mix(ink("ffdc96", .067), HONEY, abs(p.y + .03) / .16))
    k.turned((0, 0, 0), [(.108, .136, GOLD), (.140, .142, EDGE), (.144, .156, JADE), (.112, .186, MALACHITE),
                         (.050, .212, GOLD), (.036, .228, GOLD), (.036, .290, BRONZE), (0, .290, BRONZE)], seg)
    if not low:
        glazing(k, ball, seg, 6, .006, .003)
        k.turned((0, 0, 0), [(.194, -.011, GOLD), (.208, -.003, DEEP),
                              (.208, .015, EDGE), (.194, .022, GOLD)], seg)
    return k.build("PendantLamps" + ("Low" if low else ""), sharp=50)


def pool_stone(low):
    """A water-worn boulder of unit radius with a wet foot and a pale crown."""
    k = Paint()
    verts, faces = icosphere(1 if low else 2)
    pts = []
    for d in verts:
        r = 1 + .30 * n3(d, 1.1, 3) + .10 * n3(d, 2.7, 8)
        p = V((d.x, d.y, d.z)) * r
        p.y = min(p.y, .74 + .10 * n3(p, 1.5, 4))
        pts.append(p)
    k.poly(pts, faces, INK, True, True)
    slate = [ink("8794a3"), ink("a3adb8"), ink("77869a")]

    def tone(p):
        band = p.y * 2.6 + p.x * .7 + n3(p, 1.3, 5)
        c = slate[int(band * 1.4) % 3]
        c = mix(shade(c, .55), c, step(-.7, .25, p.y))
        return mix(c, ink("d5dad8"), .55 * step(.35, .9, p.y))
    k.tint(0, tone)
    return k.build("PoolStones" + ("Low" if low else ""), sharp=0)


def winter_plant_kit():
    objects = []
    for low in (False, True):
        objects += [bloom(name, name in ("Rose", "Poppy"), low) for name in PETALS]
        objects += [fronds(0, low), fronds(1, low), ivy(low), lantern(low), globe(low), pool_stone(low)]
    one = ((-1.4, -1.4, -1.4), (1.4, 1.4, 1.4))
    lamp = ((-.25, -.24, -.25), (.25, .575, .25))
    budget = {"Gaslights": 480, "PendantLamps": 800, "PoolStones": 320, "Rose": 130, "Poppy": 130}
    limits = {}
    for obj in objects:
        stem = obj.name.removesuffix("Low")
        limits[obj.name] = (*(lamp if stem in ("Gaslights", "PendantLamps") else one),
                            budget.get(stem, 130) if stem == obj.name else {"PoolStones": 80}.get(stem, 310))
    ship("winter_plant_kit", objects, limits)


# ------------------------------------------------------------- rockery

LIP_S, LIP_N = V((-.27, 4.34, 1.15)), V((.06, 2.76, -1.43))
COPING = [(x - 6.55, z + 9.85) for x, z in [
    (5.17, -12.46), (6.47, -13.48), (7.72, -13.02), (8.48, -11.56), (8.27, -9.22), (7.64, -7.13), (7.50, -5.52),
    (6.77, -4.07), (5.35, -3.51), (4.33, -4.37), (4.22, -5.74), (4.91, -7.67), (5.26, -9.14), (4.86, -10.98)]]
SLATE = [ink("5d6f88"), ink("74859a"), ink("4d5d76"), ink("8b93a6"), ink("6f7088"), ink("a39c9c")]
MOSS = [ink("3f7a4a"), ink("6a9a45"), ink("7ea64a")]
ICE = ink("cdeeff", .5)


def coping_reach(a):
    ux, uz = cos(a), sin(a)
    best = 9.0
    for (ax, az), (bx, bz) in zip(COPING, COPING[1:] + COPING[:1]):
        dx, dz = bx - ax, bz - az
        det = ux * dz - uz * dx
        if abs(det) < 1e-6:
            continue
        reach, edge = (ax * dz - az * dx) / det, (ax * uz - az * ux) / det
        if reach > 0 and 0 <= edge <= 1:
            best = min(best, reach)
    return best


def winter_rockery():
    k = Paint()
    rng = Random(735)
    N = 96

    def base(a, y):
        """The big shape: a broad foot, a waist above the falls, a wide crown."""
        t = y / 7.0
        wide = 1.88 - .84 * step(.0, .82, t) + .26 * step(.86, 1.0, t)
        deep = 1.44 - .40 * step(.1, .82, t) + .20 * step(.86, 1.0, t)
        r = 1 / hypot(cos(a) / wide, sin(a) / deep)
        d = V((cos(a), 0, sin(a)))
        r *= 1 + .20 * noise.noise(d * 1.25 + UP * y * .22) + .10 * noise.noise(d * 2.8 + UP * y * .3 + X * 7)
        # Four leaning clefts split the cliff into buttresses.
        for c, turn, depth in ((.45, .12, .46), (2.45, -.08, .40), (3.55, .07, .46), (5.65, -.10, .42)):
            gap = abs((a - c - turn * y + pi) % tau - pi)
            r -= depth * max(0.0, 1 - gap / .21) ** 1.4 * (1 - .75 * step(.80, .95, t))
        p = d * r
        # Keep the rock behind both sheets of water, and cut back the throats.
        for lip, side in ((LIP_S, 1), (LIP_N, -1)):
            off = abs(p.x - lip.x)
            ahead = p.z * side
            if ahead <= 0:
                continue
            face = abs(lip.z) - .13
            if y < lip.y:
                limit = face - .05
            else:
                limit = face - .62 * (1 - step(.62, 1.0, (y - lip.y) / 1.0))
            blend = 1 - step(.66, .92, off)
            if ahead > limit:
                r *= 1 - blend * (1 - limit / ahead)
        return r

    # Stratified beds. Each is a course of offset blocks with an undercut
    # foot, a leaning face and a chamfered shoulder.
    beds, y = [], .0
    while y < 6.62:
        h = rng.choice((.34, .52, .78, 1.0)) * rng.uniform(.88, 1.12)
        beds.append((y, min(6.95, y + h)))
        y += h
    beds[-1] = (beds[-1][0], 6.95)
    # Each bedding plane steps up and down from block to block.
    planes = []
    for b in range(len(beds) + 1):
        line, j, level = [], 0, 0.0
        while j < N:
            level = rng.uniform(-.15, .15)
            run = rng.randrange(7, 15)
            line += [level] * run
            j += run
        planes.append(line[:N])
    rows, info = [], []
    for b, (y0, y1) in enumerate(beds):
        out = (.0, .10, -.06, .04, .15, -.05)[b % 6] if 0 < b < len(beds) - 1 else .03
        joints, j = {}, rng.randrange(5)
        while j < N:
            joints[j] = rng.uniform(-.13, .13)
            j += rng.randrange(6, 15)
        keys = sorted(joints)
        angle = [tau * j / N for j in range(N)]
        for q in joints:
            # Draw the neighbours in, so a joint is a crack and not a trough.
            angle[q - 1] = tau * q / N - .022
            angle[(q + 1) % N] = tau * q / N + .022 - (tau if q + 1 == N else 0)
        if 0 in joints:
            angle[N - 1] += tau
        push = [joints[max((q for q in keys if q <= j), default=keys[-1])] for j in range(N)]
        slope = [.16 * sin(tau * j / N + 1.1) + .06 * sin(tau * 2 * j / N + .8) for j in range(N)]
        for q, (t, dr) in enumerate(((0, -.085), (.10, .0), (.52, .014), (.87, -.012), (1.0, -.07))):
            row = []
            for j in range(N):
                a = angle[j]
                yy = y0 + (y1 - y0) * t
                r = base(a, yy) + out + push[j] + dr
                if j in joints:
                    r -= .085
                r += .055 * n3((cos(a) * 3, yy * 2.2, sin(a) * 3), 1.3, b)
                edge = coping_reach(a) - .19
                r = min(r, edge) if yy < 1.6 else min(r, max(edge, .9))
                tilt = slope[j] + planes[b][j] * (1 - t) + planes[b + 1][j] * t
                fade = step(.05, .5, yy) * (1 - step(6.2, 6.9, yy))
                near = max(1 - abs(yy - LIP_S.y) / .5 if sin(a) > .4 else 0, 1 - abs(yy - LIP_N.y) / .5 if sin(a) < -.4 else 0)
                row.append(V((cos(a) * r, yy + tilt * fade * (1 - max(0, near)), sin(a) * r)))
            rows.append(row)
            info.append((b, q, joints, push))
    k.rings(rows, SLATE[0], True, cap1=True)
    count = len(rows) * N
    wet_lines = ((LIP_S, 1, .68), (LIP_N, -1, .52))
    for i in range(count):
        b, q, joints, push = info[i // N]
        p = k.v[i]
        c = SLATE[(b * 5 + (b // 3)) % 6]
        c = mix(c, SLATE[(b * 5 + 2) % 6], .5 + .6 * n3(p, 1.3, 2))
        c = shade(c, (.55, .90, 1.0, 1.12, 1.22)[q] * (1 + .16 * n3(p, 3.1, 6)) * (1 + 1.1 * push[i % N]))
        if i % N in joints:
            c = shade(c, .42)
        cleft = base(atan2(p.z, p.x) % tau, p.y)
        c = shade(c, .74 + .30 * step(.62, 1.15, cleft))
        green = n3(p, 1.15, 11) + .25 * n3(p, 3.5, 4) + (.30 if q == 4 else .12 if q == 0 else .04 if q == 3 else -.60)
        c = mix(c, MOSS[int(abs(n3(p, 2.0, 9)) * 7) % 3], .92 * step(.16, .25, green))
        for lip, side, half in wet_lines:
            if p.y < lip.y + .2 and p.z * side > .2:
                damp = (1 - step(half, half + .30, abs(p.x - lip.x)))
                c = mix(c, ink("2c4258"), .80 * damp)
                if damp > .7:
                    c = c[:3] + (.5, 0)
        c = shade(c, .70 + .30 * step(.0, .9, p.y))
        k.over[i] = c
    # The crown soil under the pavilion.
    k.tint(count, lambda p: mix(MOSS[0], MOSS[1], .5 + n3(p, 2, 3)))

    # Two worn spillways carry the water over the lips.
    for lip, side, half in wet_lines:
        grid = []
        for i in range(7):
            t = i / 6
            z = side * (abs(lip.z) + .015 - .80 * (1 - t))
            row = []
            for j in range(9):
                u = j / 4 - 1
                edge = abs(u) ** 3
                row.append(V((lip.x + u * (half + .16) * (1 + .05 * sin(i * 2.1 + side)),
                              lip.y - .045 + .15 * edge * (1 - .5 * t) + (-.03 if i == 6 else 0), z - side * .10 * edge * t)))
            grid.append(row)
        under = [[V((p.x * .96 + lip.x * .04, lip.y - .26 + .05 * abs(j / 4 - 1), p.z - side * (.12 if i == 6 else 0)))
                  for j, p in enumerate(row)] for i, row in enumerate(grid)]
        rim = [top + bottom[::-1] for top, bottom in zip(grid, under)]
        start = k.mark()
        k.rings(rim, ink("31465c", .5), True, cap0=True, cap1=True)
        k.tint(start, lambda p, lip=lip, half=half: mix(ink("31465c", .5), ink("66809a", .5),
                                                        step(half - .02, half + .14, abs(p.x - lip.x))))

    # Moss cushions and hart's-tongue ferns sit on the shoulders of the beds.
    shoulders = [(i, j) for i, (b, q, _, _) in enumerate(info) if q == 4 and rows[i][0].y > .5 for j in range(N)]
    rng.shuffle(shoulders)
    placed, ferns = [], 0
    for i, j in shoulders:
        p, inner = rows[i][j], rows[min(i + 1, len(rows) - 1)][j]
        ledge = hypot(p.x, p.z) - hypot(inner.x, inner.z)
        if len(placed) >= 40:
            break
        if ledge < .05 or p.y > 6.7 or any((p - q).length < .34 for q in placed):
            continue
        if any(abs(p.x - lip.x) < half + .18 and p.z * side > .2 and p.y < lip.y + .8 for lip, side, half in wet_lines):
            continue
        placed.append(p)
        d = V((p.x, 0, p.z)).normalized()
        s = V((-d.z, 0, d.x))
        r = rng.uniform(.13, .24)
        start = k.mark()
        verts, faces = icosphere(1)
        k.poly([p - d * .06 + s * n.x * r * 1.35 + UP * n.y * r * .42 + d * n.z * r * .72
                + n * .05 * n3(n, 2.4, i) for n in verts], faces, MOSS[0], True, True)
        k.tint(start, lambda q, p=p: mix(shade(MOSS[0], .72), MOSS[len(placed) % 2 + 1], step(-.07, .10, q.y - p.y)))
        if len(placed) % 2 == 0 and ferns < 18:
            ferns += 1
            for f in range(6):
                a = atan2(d.z, d.x) + (f - 2.5) * .50
                w = V((cos(a), 0, sin(a)))
                blade(k, p - d * .05 + UP * r * .25, w, .10 + .15 * (f % 2), rng.uniform(.26, .40), .042,
                      GREENS[(f + ferns) % 4], 1.6, 3)

    # Icicles hang where spray freezes: beside both lips and under the crown.
    def icicle(p, length, r):
        k.tube([p + UP * .05, p - UP * length * .28, p - UP * length * .68, p - UP * length],
               [r, r * .86, r * .42, 0], ICE, 6)
    for lip, side, half in wet_lines:
        for i in range(9):
            sgn = -1 if i % 2 else 1
            x = lip.x + sgn * (half + .10 + .022 * (i // 2))
            icicle(V((x, lip.y - .19, lip.z - side * (.17 + .07 * (i % 4)))), rng.uniform(.18, .52) - .02 * i,
                   rng.uniform(.018, .032))
    eaves = [(i, j) for i in range(1, len(rows)) if info[i][1] == 0 and rows[i][0].y > 1.8 for j in range(N)]
    rng.shuffle(eaves)
    hung = []
    for i, j in eaves:
        p, wall = rows[i][j], rows[i - 1][j]
        if len(hung) >= 30:
            break
        if hypot(p.x, p.z) - hypot(wall.x, wall.z) < .07 or any((p - q).length < .12 for q in hung):
            continue
        if any(abs(p.x - lip.x) < half + .15 and p.z * side > .2 for lip, side, half in wet_lines):
            continue
        hung.append(p)
        icicle(p, rng.uniform(.14, .36), rng.uniform(.014, .026))

    # White water where each sheet lands: a low torn collar and flying beads.
    # It wears the moving cascade shader, in room-aligned coordinates.
    foam = Paint()
    white = ink("e8fdff")
    for lip, side, half, throw in ((LIP_S, 1, .80, 1.94), (LIP_N, -1, .61, 1.21)):
        mid = V((lip.x, .235, lip.z + side * throw))
        for i in range(22):
            a = i * GOLDEN
            rr = sqrt((i + .5) / 22)
            p = mid + V((cos(a) * rr * (half + .14), 0, sin(a) * rr * .34 + side * .05))
            r = rng.uniform(.13, .21) * (1.15 - .45 * rr)
            foam.blob(p, r, white, 2 if rr < .45 else 1, .42, 2.6, i + side, (1.25, .62 + .5 * (1 - rr), 1.0))
        for i in range(13):
            a = rng.uniform(0, tau)
            lift = rng.uniform(.10, .46)
            p = mid + V((cos(a) * (half * .85 + rng.uniform(0, .26)), lift, sin(a) * rng.uniform(.10, .46)))
            foam.blob(p, rng.uniform(.010, .024), white, 1, 0, 1, 0, (1, 1.35, 1))
    ship("winter_rockery", [k.build("Falls", sharp=26), foam.build("PlungeFoam", sharp=0)], {
        "Falls": ((-2.4, -.12, -1.75), (2.0, 7.3, 1.75), 19500),
        "PlungeFoam": ((-1.6, -.05, -3.3), (1.3, .95, 3.8), 9000)})


# ------------------------------------------------------------- citrus trees

def citrus_tree(variant):
    k = Paint()
    rng = Random(4401 + 97 * variant)
    bark, furrow = ink("7b5238"), ink("4f3222")
    lean = V((.07 * (1 if variant else -1), 0, .05))
    top = V((lean.x, 1.02 + .06 * variant, lean.z))
    path = []
    for i in range(10):
        t = i / 9
        path.append(top * t + V((.035 * sin(t * 7.1 + variant), 0, .03 * cos(t * 6.3 + 2 * variant))) * sin(t * pi))
    rings = []
    for i, p in enumerate(path):
        t = i / 9
        r = .105 - .036 * t + .075 * (1 - t) ** 6
        rings.append([p + V((cos(tau * j / 14), 0, sin(tau * j / 14)))
                      * r * (1 + .16 * cos(tau * j * 4 / 14 + i * .75) + .10 * n3((j, i, variant), .9)) for j in range(14)])
    start = k.mark()
    k.rings(rings, bark, True, cap0=True)
    for i in range(10):
        for j in range(14):
            k.over[start + i * 14 + j] = mix(furrow, bark, .5 + .6 * cos(tau * j * 4 / 14 + i * .75))
    for r in range(5):
        a = r * tau / 5 + .4 * variant
        d = V((cos(a), 0, sin(a)))
        k.tube([UP * .20 + d * .07, UP * .08 + d * .17, d * .28 + UP * .012, d * .36 - UP * .02],
               [.050, .042, .026, .012], bark, 7)
    crown = V((lean.x * .6, 1.60 + .07 * variant, lean.z * .6))
    boughs = [(crown + UP * .36, .40)]
    for j in range(11):
        a = j * GOLDEN + variant
        y = rng.uniform(-.30, .25)
        out = .50 * sqrt(max(.15, 1 - (y / .5) ** 2))
        boughs.append((crown + V((cos(a) * out, y, sin(a) * out)), rng.uniform(.29, .37)))
    for j in range(7):
        c, r = boughs[1 + j]
        k.tube(bez(top - UP * .04, top + UP * .16, c.lerp(top, .3), c, 6), [.055, .046, .036, .024, .015, .008],
               bark, 6, caps=False)
    # Dim leafy hearts close the crown; the leaves give it its outline.
    greens = [ink("3a8a3c", 1, 1), ink("5ba83c", 1, 1), ink("8cc445", 1, 1), ink("b8d85c", 1, 1)]
    dark = ink("28703a", 1, 1)

    def buried(p, own, depth=.90):
        return any(j != own and (p - c).length < r * depth for j, (c, r) in enumerate(boughs))

    for i, (c, r) in enumerate(boughs):
        start = k.mark()
        k.blob(c, r * .72, dark, 1, .20, 2.4, i * 3.1 + variant, (1, .94, 1))
        k.tint(start, lambda p, c=c, r=r: mix(shade(dark, .72), greens[0], step(-.6, 1.0, (p.y - c.y) / r)))
        n = 215
        for q in range(n):
            y = 1 - 2 * (q + .5) / n
            ring = sqrt(1 - y * y)
            a = q * GOLDEN + i
            d = V((cos(a) * ring, y, sin(a) * ring))
            p = c + d * r * rng.uniform(.78, .97)
            if buried(p, i):
                continue
            # Shingled like real foliage: out, then drooping with the light on top.
            down = (UP * -.55 + d * d.y * .55 + V((rng.uniform(-.7, .7), 0, rng.uniform(-.7, .7))))
            way = (d * .62 + down).normalized()
            face = d + UP * .35
            face = (face - way * face.dot(way)).normalized()
            side = way.cross(face)
            L, w = rng.uniform(.125, .170), rng.uniform(.027, .036)
            pts = [p]
            for u, v, drop in ((.30, .92, 0), (.66, .80, .05)):
                pts += [p + way * L * u + side * w * v - face * L * drop, p + way * L * u - side * w * v - face * L * drop]
            pts.append(p + way * L - face * L * .18)
            faces = [(0, 2, 1), (1, 2, 4, 3), (3, 4, 5)]
            start = k.mark()
            k.poly(pts, faces, dark)
            light = .40 + .45 * d.y + .30 * (p.y - crown.y) / .7 + rng.uniform(-.22, .22)
            tone = mix(dark, greens[0], light * 3) if light < .33 else (
                mix(greens[0], greens[1], light * 3 - 1) if light < .66 else mix(greens[1], greens[2], light * 3 - 2))
            if light > .95 and q % 4 == 0:
                tone = greens[3]
            for m, f in enumerate((.70, 1.08, .84, 1.14, .90, 1.16)):
                k.over[start + m] = shade(tone, f)
            soft = (d * .75 + face * .45 + UP * .15).normalized()
            k.face_out(start, lambda _p, soft=soft: soft)
    # Oranges hang from the outer and lower boughs, half tucked into leaves.
    skins = [ink("f7941f", 1, 2), ink("fb8a1c", 1, 2), ink("ee7418", 1, 2)]
    fruit = []
    for _ in range(900):
        if len(fruit) >= 24:
            break
        i = rng.randrange(1, len(boughs))
        c, r = boughs[i]
        d = V((rng.uniform(-1, 1), rng.uniform(-.85, .35), rng.uniform(-1, 1))).normalized()
        p = c + d * (r + .012)
        if buried(p, i, 1.0) or (p - crown).length < .44 or any((p - q).length < .15 for q in fruit):
            continue
        fruit.append(p)
        size = rng.uniform(.060, .074)
        start = k.mark()
        k.ellipsoid(p, (size, size * .94, size), skins[len(fruit) % 3], 12, 8)
        hue = skins[len(fruit) % 3]
        k.tint(start, lambda q, p=p, size=size, hue=hue: mix(shade(hue, .84), mix(hue, ink("ffc04a"), .30),
                                                             step(-.8, .9, (q.y - p.y) / size)))
        k.tube([p + UP * size * .86, p + UP * (size + .045) - d * .02], .008, ink("55803a", 1, 1), 4, caps=False)
        for s in (-1, 1):
            way = (d.cross(UP).normalized() * s + UP * .10 + d * .3).normalized()
            stem = p + UP * (size * .92)
            k.leaf(stem, way, UP, .105, .026, greens[2 if s > 0 else 1], .2)
    white, pollen = ink("fff8ec", 1, 1), ink("ffcf4a", 1, 1)
    flowers = 0
    for _ in range(500):
        if flowers >= 22:
            break
        i = rng.randrange(len(boughs))
        c, r = boughs[i]
        d = V((rng.uniform(-1, 1), rng.uniform(-.1, 1), rng.uniform(-1, 1))).normalized()
        if buried(c + d * r, i, 1.0):
            continue
        k.flower(c + d * (r + .045), d, rng.uniform(.044, .056), white, pollen, roll=flowers * .7)
        flowers += 1

    def matter(name, rough):
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        m.use_nodes = True
        m.use_backface_culling = False
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = rough
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (1, 1, 1, 1)
        return m
    return k.build(f"CitrusTree{variant}", [matter("Citrus bark", .82), matter("Citrus leaf", .85),
                                            matter("Citrus peel", .30)], linear=True, sharp=0)


def winter_citrus_tree():
    box = ((-1.3, -.06, -1.3), (1.3, 2.85, 1.3), 15000)
    ship("winter_citrus_tree", [citrus_tree(0), citrus_tree(1)], {"CitrusTree0": box, "CitrusTree1": box})


# ------------------------------------------------------------- market kiosk

BREAD, CRUST, GLACE, CREAM = ink("dd8c3a"), ink("a74e26"), ink("f58691"), ink("fff6e2")


def cake_stand(k, p, r=.285):
    k.turned(p, [(.125, 0, PORCELAIN), (.115, .016, PORCELAIN), (.048, .032, PORCELAIN), (.042, .062, GOLD),
                 (.060, .072, PORCELAIN), (r - .03, .084, PORCELAIN), (r, .098, GOLD), (r - .004, .110, GOLD),
                 (r - .022, .106, PORCELAIN), (0, .100, PORCELAIN)], 26)
    return p + UP * .101


def berry(k, p, r, col=RASPBERRY):
    k.lathe(p, [(0, 0), (r * .85, r * .30), (r, r * .75), (r * .62, r * 1.45), (0, r * 1.85)], col, 8)


def cake(k, p, sponge, filling, icing, topping):
    """A layer cake with one slice taken, so the layers show."""
    p = cake_stand(k, p)
    r, first, sweep, n = .205, .55, tau * 5.05 / 6, 20
    dirs = [V((cos(first + sweep * i / n), 0, sin(first + sweep * i / n))) for i in range(n + 1)]
    bands = [(0, .058, sponge, 0), (.058, .080, filling, .007), (.080, .138, sponge, 0), (.138, .160, filling, .007),
             (.160, .205, sponge, 0)]
    for y0, y1, col, out in bands:
        k.sheet([[p + d * (r + out) + UP * y for d in dirs] for y in (y0, y1)], col)
        for d in (dirs[0], dirs[-1]):
            k.poly([p + UP * y0, p + d * (r + out) + UP * y0, p + d * (r + out) + UP * y1, p + UP * y1], [(0, 1, 2, 3)],
                   col, False)
    # Poured icing with uneven drips.
    drip = [.030 + .030 * abs(sin(i * 1.9)) + .018 * (i % 3 == 0) for i in range(n + 1)]
    k.sheet([[p + d * (r + .008) + UP * (.205 - drip[i]) for i, d in enumerate(dirs)],
             [p + d * (r + .016) + UP * (.210 - drip[i] * .4) for i, d in enumerate(dirs)],
             [p + d * (r + .010) + UP * .220 for d in dirs],
             [p + d * (r - .020) + UP * .230 for d in dirs]], icing)
    k.poly([p + UP * .230] + [p + d * (r - .020) + UP * .230 for d in dirs],
           [(0, i + 1, i + 2) for i in range(n)], icing, False)
    for d in (dirs[0], dirs[-1]):
        k.poly([p + UP * .205, p + d * (r + .010) + UP * .205, p + d * (r - .02) + UP * .230, p + UP * .230],
               [(0, 1, 2, 3)], icing, False)
    for i in range(7):
        a = first + sweep * (i + .5) / 7
        q = p + V((cos(a), 0, sin(a))) * .150 + UP * .228
        k.lathe(q, [(.040, 0), (.044, .012), (.026, .024), (.030, .030), (0, .048)], CREAM, 9)
        berry(k, q + UP * .026, .025, topping)


def tarts(k, p):
    p = cake_stand(k, p)
    for i in range(6):
        a = i * tau / 5 + .3
        q = p + (V((cos(a), 0, sin(a))) * .172 if i < 5 else V())
        rim = 12
        k.rings([[q + V((cos(tau * j / rim), 0, sin(tau * j / rim))) * rr * (1 + (.045 if j % 2 else -.02)) + UP * h
                  for j in range(rim)] for rr, h in ((.056, .0), (.080, .048), (.070, .050), (.066, .040))], BREAD)
        custard = ink("ffdc7c") if i % 2 else CREAM
        k.lathe(q, [(.068, .040), (.045, .052), (0, .056)], custard, 12)
        for j in range(4):
            b = j * tau / 3 + i
            d = V((cos(b), 0, sin(b))) * (.034 if j < 3 else 0)
            col = (RASPBERRY, ink("5c3f8f"), ink("f2912c"))[(i + (j == 3)) % 3]
            k.ellipsoid(q + d + UP * (.064 if j < 3 else .080), (.022, .021, .022), col, 6, 4)


def croissants(k, p):
    p = cake_stand(k, p)
    spots = [(V((.09, .040, .10)), .3), (V((-.10, .040, .08)), 1.9), (V((-.05, .040, -.11)), 3.6),
             (V((.12, .040, -.07)), 5.1), (V((.01, .105, .00)), .9)]
    for spot, yaw in spots:
        rings, cols = [], []
        n = 13
        for i in range(n):
            t = 2 * i / (n - 1) - 1
            a = t * 1.25
            mid = V((sin(a) * .098, 0, (1 - cos(a)) * .105 - .030))
            out = V((sin(a), 0, -cos(a)))
            r = .046 * (1 - abs(t) ** 2.2 * .80) * (1.10 if i % 2 else .90)
            u = V((cos(yaw) * out.x - sin(yaw) * out.z, 0, sin(yaw) * out.x + cos(yaw) * out.z))
            c = p + spot + V((cos(yaw) * mid.x - sin(yaw) * mid.z, 0, sin(yaw) * mid.x + cos(yaw) * mid.z))
            rings.append([c + u * r * cos(tau * j / 8) + UP * r * .90 * sin(tau * j / 8) for j in range(8)])
            cols.append(ink("e79b46") if i % 2 else ink("a85a24"))
        start = k.mark()
        k.rings(rings, BREAD, True, cap0=True, cap1=True)
        for i in range(n * 8):
            top = (k.v[start + i].y - p.y - spot.y) / .046
            k.over[start + i] = mix(shade(cols[i // 8], .85), shade(cols[i // 8], 1.06), .5 + .5 * top)


def macarons(k, p):
    p = cake_stand(k, p, .26)
    cone = ink("fbe3dc")
    k.lathe(p, [(.150, 0), (.020, .400), (0, .402)], cone, 16)
    tones = [ink("f4869c"), ink("a8d5a2"), ink("ffd27a"), ink("b79ae0"), ink("fff0d8")]
    for tier, count in enumerate((9, 8, 6, 5, 3)):
        y = .040 + tier * .078
        r = .150 * (1 - y / .42) + .030
        for j in range(count):
            a = tau * (j + .5 * (tier % 2)) / count
            d = V((cos(a), .22, sin(a))).normalized()
            q = p + V((cos(a) * r, y, sin(a) * r))
            col = tones[(j + tier * 2) % 5]
            k.turned(q, [(0, -.024, col), (.030, -.020, col), (.038, -.007, CREAM), (.035, 0, CREAM),
                         (.038, .007, col), (.030, .020, col), (0, .024, col)], 10, d)
    k.lathe(p + UP * .385, [(.030, 0), (.034, .012), (.018, .026), (0, .050)], tones[0], 10)


def tonic_jar(k, p, col):
    """A round-shouldered apothecary jar with a paper label and a brass lid."""
    k.turned(p, [(.066, 0, GOLD), (.084, .008, GOLD), (.086, .020, col), (.098, .034, col), (.102, .080, col),
                 (.102, .162, col), (.092, .192, col), (.070, .210, GOLD), (.072, .222, GOLD), (.086, .226, EDGE),
                 (.086, .242, GOLD), (.052, .262, GOLD), (.014, .270, GOLD), (.022, .284, GOLD), (0, .302, GOLD)], 14)
    for side in (-1, 1):
        rows = []
        for y in (.062, .150):
            rows.append([p + V((sin(a) * .1035, y, cos(a) * .1035 * side)) for a in (-.62, -.31, 0, .31, .62)])
        k.sheet(rows, PORCELAIN)
        k.ellipsoid(p + V((0, .106, .1035 * side)), (.020, .024, .005), mix(col, GOLD, .25), 6, 3)


def kiosk_post(k, p, r, y0, y1):
    """A turned iron post with its own foot, collar and capital."""
    k.turned(p, [(r * 1.9, y0, GOLD), (r * 1.9, y0 + .030, GOLD), (r * 1.25, y0 + .062, JADE), (r, y0 + .11, JADE),
                 (r * .92, 2.56, GOLD), (r * 1.5, 2.585, GOLD), (r * 1.5, 2.615, JADE), (r, 2.65, JADE),
                 (r, y1 - .10, GOLD), (r * 1.7, y1 - .03, GOLD), (r * 1.7, y1, GOLD)], 10)


def winter_market_kiosk():
    """Local to the shop centre: +X faces Market Gate, +Z faces Florist Lane."""
    k = Paint()
    L, W = 1.84, 1.00
    k.block((0, .06, 0), (3.70, .12, 2.02), INK, .015)
    k.block((0, .50, 0), (3.62, .84, 1.94), DEEP, .02)
    k.block((0, .145, 0), (3.72, .05, 2.04), GOLD, .015)
    k.block((0, .925, 0), (3.74, .055, 2.06), GOLD, .018)
    k.block((0, .992, 0), (3.80, .078, 2.12), IVORY, .024)
    k.block((0, 3.39, 0), (3.68, .34, 2.00), DEEP, .02)
    # A coffered ceiling above the pass instead of a bare slab.
    for x in (-1.38, -.46, .46, 1.38):
        k.block((x, 3.195, 0), (.07, .06, 1.84), JADE, .01)
    for z in (-.55, 0, .55):
        k.block((0, 3.20, z), (3.50, .045, .05), GOLD, .008)
    faces = [(V((0, 0, W)), Z, L, 4), (V((0, 0, -W)), -Z, L, 4), (V((L, 0, 0)), X, W, 2), (V((-L, 0, 0)), -X, W, 2)]
    for at, front, half, panels in faces:
        side = UP.cross(front)
        axes = (side, UP, front)
        bay = 2 * half / panels
        for j in range(panels):
            mid = at + side * (-half + bay * (j + .5)) + UP * .535
            w, h = bay - .17, .60
            k.block(mid - front * .022, (w, h, .030), MALACHITE, .012, axes)
            for s in (-1, 1):
                k.block(mid + UP * s * h / 2 - front * .010, (w + .045, .045, .045), BRONZE, .013, axes)
                k.block(mid + side * s * w / 2 - front * .010, (.045, h + .045, .045), BRONZE, .013, axes)
            k.block(mid - front * .012, (w - .16, h - .16, .034), JADE, .016, axes)
            # A cut brass lozenge with four facets.
            g = mid + front * .006
            rim = [g + side * .092, g + UP * .092, g - side * .092, g - UP * .092]
            k.poly(rim + [g + front * .030], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], GOLD, False)
            if j:
                kiosk_post(k, at + side * (-half + bay * j) - front * .075, .024, 1.031, 3.11)
            arch = [mid - UP * .535 - front * .075 - side * (bay * .5 * cos(pi * q / 9))
                    + UP * (2.61 + .49 * sin(pi * q / 9)) for q in range(10)]
            k.tube(arch, .018, GOLD, 5, caps=False)
        k.block(at + UP * 3.165 - front * .075, (2 * half - .06, .12, .075), GOLD, .015, axes)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p = V((sx * L, 0, sz * W))
            k.block(p + UP * .52, (.150, 1.04, .150), JADE, .022)
            k.block(p + UP * .09, (.190, .18, .190), GOLD, .022)
            k.block(p + UP * .925, (.186, .06, .186), GOLD, .016)
            k.block(p + UP * .992, (.196, .080, .196), IVORY, .020)
            kiosk_post(k, p, .052, 1.031, 3.72)
            k.lathe(p + UP * 3.72, [(.030, 0), (.072, .06), (.070, .11), (.026, .17), (0, .24)], GOLD, 12)

    # The serving hutch: plum lacquer, two shelves on both sides, lit niches.
    top = 1.031
    k.block((0, top + .03, 0), (2.24, .06, .47), GOLD, .014)
    k.block((0, top + .335, 0), (2.10, .57, .035), ink("ffd9a4"), .004)
    for x in (-1.065, -.532, 0, .532, 1.065):
        k.block((x, top + .335, 0), (.050, .57, .42), PLUM, .012)
        for s in (-1, 1):
            k.block((x, top + .335, s * .212), (.022, .53, .012), GOLD, .004)
    k.block((0, top + .345, 0), (2.10, .022, .385), PLUM, .006)
    for s in (-1, 1):
        k.block((0, top + .345, s * .196), (2.09, .030, .014), GOLD, .005)
        k.block((0, top + .600, s * .200), (2.10, .050, .030), PLUM, .010)
    k.block((0, top + .690 - .035, 0), (2.18, .055, .45), PLUM, .012)
    k.block((0, top + .715, 0), (2.32, .050, .52), GOLD, .018)
    for s in (-1, 1):
        for b in range(4):
            x = -.798 + .532 * b
            for shelf, y in ((0, top + .060), (1, top + .357)):
                kind = (b * 2 + shelf + (s > 0)) % 4
                z = s * .115
                if kind == 0:
                    for q in (-1, 1):
                        c = V((x + q * .105, y, z))
                        k.turned(c, [(.030, 0, PORCELAIN), (.066, .012, GOLD), (.068, .017, PORCELAIN),
                                     (.024, .015, PORCELAIN), (.028, .026, PORCELAIN), (.046, .066, GOLD),
                                     (.047, .072, ink("7a4527")), (0, .066, CRUST)], 8)
                        k.tube([c + V((.044, .058, 0)), c + V((.066, .056, 0)), c + V((.062, .034, 0)),
                                c + V((.038, .030, 0))], .005, GOLD, 3, caps=False)
                elif kind == 1:
                    for q, (w, h) in enumerate(((.17, .115), (.12, .165))):
                        c = V((x - .10 + q * .185, y + h / 2, z))
                        col = (MALACHITE, RASPBERRY)[(b + q) % 2]
                        k.block(c, (w, h, .125), col, .008)
                        k.block(c, (.022, h + .006, .131), EDGE, .003)
                        for t in (-1, 1):
                            k.ellipsoid(c + V((t * .026, h / 2 + .012, 0)), (.028, .013, .016), EDGE, 6, 3)
                elif kind == 2:
                    for q in range(3):
                        c = V((x - .12 + q * .12, y + .036, z))
                        start = k.mark()
                        k.ellipsoid(c, (.050, .046, .082), BREAD, 8, 6)
                        k.tint(start, lambda p, c=c: mix(BREAD, ink("f3c27c"), step(.4, .9, sin((p.z - c.z) * 95))
                                                         * step(0, .03, p.y - c.y)))
                else:
                    for q in range(3):
                        c = V((x - .13 + q * .13, y, z))
                        jam = (RASPBERRY, ink("f2912c"), ink("5c3f8f"))[(q + b) % 3]
                        k.turned(c, [(.040, 0, jam), (.046, .010, jam), (.046, .085, jam), (.036, .100, PORCELAIN),
                                     (.050, .104, PORCELAIN), (.046, .126, PORCELAIN), (0, .134, PORCELAIN)], 8)
    for i in range(7):
        tonic_jar(k, V(((i - 3) * .277, top + .740, 0)), RASPBERRY if i % 2 == 0 else MALACHITE)

    y = 1.031
    pink, cocoa = (ink("b0602f"), CREAM, GLACE, RASPBERRY), (ink("7a4527"), GLACE, ink("5a2c1d"), ink("d9213c"))
    # Every stand sits in the middle of a bay, clear of the posts.
    macarons(k, V((-.46, y, .65)))
    cake(k, V((.46, y, .65)), *pink)
    tarts(k, V((1.38, y, .60)))
    croissants(k, V((-.46, y, -.65)))
    cake(k, V((1.38, y, -.60)), *cocoa)
    ship("winter_market_kiosk", [k.build("MarketKiosk", sharp=50)],
         {"MarketKiosk": ((-1.96, 0, -1.12), (1.96, 3.98, 1.12), 29000)})


BUILDERS = {f.__name__: f for f in (winter_plant_kit, winter_rockery, winter_citrus_tree, winter_market_kiosk)}

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else BUILDERS:
        BUILDERS[name]()
