"""Hotel polish models. Blender 5.3 -b --factory-startup -noaudio
--python-exit-code 1 -P scripts/blender/polish_hotel.py [-- kit prizes doors skyline chandelier wall]

Godot metres, Y up. Every part is one mesh in one batch: the finish travels in
the vertices, so a single material covers brass, enamel and dark reveals.
COLOR holds the sRGB tint. UV.x is the finish (matte, metal, enamel, glow) and
UV.y the role, which lets the game replace a tint per machine or per door.
"""
from contextlib import contextmanager
from math import atan2, cos, hypot, pi, radians, sin, sqrt, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import material, point

OUT = Path(__file__).resolve().parents[2] / "assets/props/rebuild"
MATTE, METAL, ENAMEL, GLOW, METER = range(5)
LITERAL, DYE, TRIM = range(3)


def rgb(code):
    return tuple(c / 255 for c in bytes.fromhex(code))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


WHITE = (1.0, 1.0, 1.0)


class Ink:
    """A finish: sRGB tint, surface kind and the role it plays in the game."""
    def __init__(self, tint, kind=MATTE, role=LITERAL):
        self.tint = rgb(tint) if isinstance(tint, str) else tint
        self.kind, self.role = kind, role

    def shade(self, k):
        return Ink(tuple(min(1, c * k) for c in self.tint), self.kind, self.role)


def rounded(w, h, r, n=4):
    """Rounded rectangle, counterclockwise from the right."""
    r = min(r, w / 2 - 1e-5, h / 2 - 1e-5)
    pts = []
    for k, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(n + 1):
            a = pi / 2 * (k + i / n)
            pts.append((sx * (w / 2 - r) + r * cos(a), sy * (h / 2 - r) + r * sin(a)))
    return pts


def clipped(w, h, c):
    a, b = w / 2, h / 2
    return [(a, -b + c), (a, b - c), (a - c, b), (-a + c, b),
            (-a, b - c), (-a, -b + c), (-a + c, -b), (a - c, -b)]


def circle(r, n=32, phase=0.0):
    return [(r * cos(phase + tau * i / n), r * sin(phase + tau * i / n)) for i in range(n)]


def inset(path, d):
    if not d:
        return list(path)
    out, n = [], len(path)
    for i in range(n):
        p, q, r = (V(path[j % n]) for j in (i - 1, i, i + 1))
        a, b = (q - p).normalized(), (r - q).normalized()
        na, nb = V((-a.y, a.x)), V((-b.y, b.x))
        out.append(tuple(q + (na + nb) * d / max(0.35, 1 + na.dot(nb))))
    return out


class Part:
    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.inks = [], [], []
        self.frame = Matrix()

    @contextmanager
    def at(self, x=0.0, y=0.0, z=0.0, turn=0.0, pitch=0.0, yaw=0.0):
        old = self.frame
        self.frame = (old @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, "Y")
                      @ Matrix.Rotation(pitch, 4, "X") @ Matrix.Rotation(turn, 4, "Z"))
        yield self
        self.frame = old

    def add(self, verts, faces, ink):
        base = len(self.verts)
        self.verts.extend(self.frame @ V(v) for v in verts)
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.inks.append(ink)

    def extrude(self, path, z0, z1, ink, bevel=0.0, steps=2, face=None, back=False):
        """Outline extruded along +Z with a rolled front edge and flat caps."""
        rings = [(0.0, z0), (0.0, z1 - bevel)]
        if back and bevel:
            rings = [(bevel * (1 - sin(pi / 2 * k / steps)), z0 + bevel * (1 - cos(pi / 2 * k / steps)))
                     for k in range(steps + 1)] + [(0.0, z1 - bevel)]
        if bevel:
            rings += [(bevel * (1 - cos(pi / 2 * k / steps)), z1 - bevel + bevel * sin(pi / 2 * k / steps))
                      for k in range(1, steps + 1)]
        n = len(path)
        verts = [(x, y, z) for d, z in rings for x, y in inset(path, d)]
        sides = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i)
                 for k in range(len(rings) - 1) for i in range(n)]
        self.add(verts, sides, ink)
        self.add(verts[-n:], [tuple(range(n))], face or ink)
        self.add(verts[:n], [tuple(reversed(range(n)))], ink)

    def plate(self, x, y, w, h, z0, z1, r, ink, bevel=0.0, turn=0.0, n=3, face=None, steps=2):
        if bevel < .0021:   # Two millimetres never fill more than a pixel or two.
            n, steps = min(n, 3 if r > .006 else 2), 1
        with self.at(x, y, turn=turn):
            self.extrude(rounded(w, h, r, n), z0, z1, ink, bevel, steps, face)

    def lathe(self, profile, ink, n=32, start=0.0, bands=None):
        """Revolve (radius, z) about +Z. Run outside walls from back to front."""
        rows, verts = [], []
        for r, z in profile:
            if r < 1e-6:
                rows.append([len(verts)] * n)
                verts.append((0, 0, z))
            else:
                rows.append(range(len(verts), len(verts) + n))
                verts.extend((r * cos(start + tau * i / n), r * sin(start + tau * i / n), z) for i in range(n))
        for k in range(len(rows) - 1):
            faces = []
            for i in range(n):
                j = (i + 1) % n
                f = []
                for v in (rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]):
                    if v not in f:
                        f.append(v)
                if len(f) > 2:
                    faces.append(tuple(f))
            if faces:
                self.add(verts, faces, (bands or {}).get(k, ink))

    def ring(self, radius, wire, z, ink, n=40, sides=8, start=0.0):
        loop = [(radius + wire * cos(a), z + wire * sin(a))
                for a in (-pi / 2 + tau * i / sides for i in range(sides + 1))]
        self.lathe(loop, ink, n, start)

    def tube(self, path, radius, ink, sides=8, closed=False, squash=1.0, up=(0, 0, 1)):
        path = [V(p) for p in path]
        n = len(path)
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * n
        verts = []
        for i, p in enumerate(path):
            a = path[(i - 1) % n] if closed or i else p
            b = path[(i + 1) % n] if closed or i < n - 1 else p
            t = (b - a).normalized()
            u = V(up).cross(t)
            u = u.normalized() if u.length > 1e-4 else t.orthogonal().normalized()
            v = t.cross(u)
            verts.extend(p + radii[i] * (u * cos(tau * j / sides) + v * squash * sin(tau * j / sides))
                         for j in range(sides))
        faces = [(i * sides + j, i * sides + (j + 1) % sides, (i + 1) % n * sides + (j + 1) % sides,
                  (i + 1) % n * sides + j) for i in range(n if closed else n - 1) for j in range(sides)]
        if not closed:
            faces += [tuple(reversed(range(sides))), tuple(range((n - 1) * sides, n * sides))]
        self.add(verts, faces, ink)

    def dome(self, x, y, z, r, rise, ink, n=16, rows=4):
        with self.at(x, y, z):
            self.lathe([(r * cos(pi / 2 * k / rows), rise * sin(pi / 2 * k / rows)) for k in range(rows)]
                       + [(0, rise)], ink, n)

    def bolt(self, x, y, z, r, ink, slot, turn=0.4):
        with self.at(x, y, z, turn=turn):
            self.lathe([(r, 0), (r, r * .34), (r * .78, r * .62), (0, r * .62)], ink, 10)
            self.extrude(rounded(r * 1.3, r * .26, .0001, 1), r * .62, r * .66, slot)

    def ball(self, c, r, ink, n=16, rows=10, bands=None):
        with self.at(*c):
            self.lathe([(r * sin(pi * k / rows), -r * cos(pi * k / rows)) for k in range(rows + 1)],
                       ink, n, bands=bands)

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)

    def build(self, mats=None, angle=34, smooth=True):
        """mats: optional callable from an ink to a Blender material."""
        g = bpy.data.meshes.new(self.name)
        g.from_pydata([point(v) for v in self.verts], [], self.faces)
        slots = {}
        if not mats:
            tint = g.color_attributes.new("Tint", "FLOAT_COLOR", "CORNER")
            uv = g.uv_layers.new(name="Finish")
        for poly, ink in zip(g.polygons, self.inks):
            poly.use_smooth = smooth
            for k in () if mats else poly.loop_indices:
                tint.data[k].color = (*ink.tint, 1.0)
                # The exporter flips V. Write the role so that Godot reads it back.
                uv.data[k].uv = (ink.kind, 1.0 - ink.role)
            mat = mats(ink) if mats else shared()
            if mat.name not in slots:
                slots[mat.name] = len(slots)
                g.materials.append(mat)
            poly.material_index = slots[mat.name]
        if not mats:
            g.color_attributes.active_color = tint
        g.set_sharp_from_angle(angle=radians(angle))
        g.update()
        obj = bpy.data.objects.new(self.name, g)
        bpy.context.collection.objects.link(obj)
        print("PART %-22s %5d triangles" % (self.name, self.triangles()), flush=True)
        return obj


def shared():
    return bpy.data.materials.get("Hotel fittings") or material("Hotel fittings", "ffffff", 0.3, 0.4)


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(name):
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"hotel_{name}.glb"), export_format="GLB",
                              export_vertex_color="ACTIVE", export_animations=False,
                              export_cameras=False, export_lights=False)
    print("EXPORT", name, flush=True)


# ---------------------------------------------------------------- vacuum kit
STEEL = Ink("c5c3bc", METAL)
IRON = Ink("25292c", METAL)
DARK = Ink("172128", MATTE)
BRASS = Ink("dfac5d", METAL)
FIT = Ink(WHITE, METAL, TRIM)
TINT = Ink(WHITE, ENAMEL, DYE)
LAMP = Ink(WHITE, GLOW)
DYES = ["29dece", "ff9c48", "49deff", "b596ff", "ffcc52", "77ffc8", "ff823d", "6bffff", "ffc34d"]


def glow(code):
    return Ink(code, GLOW)


def blades(p, r, count, ink, z=0.0, pitch=.10, hub=.24, tip=.80, sweep=.62, thick=.022, edge=None):
    """Cambered vanes with real thickness and a rolled pale leading edge."""
    rows, cols = 4, 4
    for b in range(count):
        a0 = tau * b / count
        span = tau / count * sweep
        top, low = [], []
        for i in range(rows + 1):
            s = i / rows
            rad = r * (hub + (tip - hub) * s)
            width = span * (1.0 - .18 * s)
            for j in range(cols + 1):
                t = j / cols
                a = a0 + .34 * tau / count * s + width * t
                h = z + r * (pitch * (1 - t) + .045 * sin(pi * t))
                top.append((rad * cos(a), rad * sin(a), h + r * thick / 2))
                low.append((rad * cos(a), rad * sin(a), h - r * thick / 2))
        n, w = len(top), cols + 1
        up = [(i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1, i * w + j + 1)
              for i in range(rows) for j in range(cols)]
        lead = [f for k, f in enumerate(up) if k % cols == 0]
        rest = [f for k, f in enumerate(up) if k % cols]
        p.add(top, rest, ink)
        p.add(top, lead, edge or ink.shade(1.0))
        rim = ([i for i in range(cols)], [i * w + cols for i in range(rows)],
               [rows * w + j for j in range(cols, 0, -1)], [i * w for i in range(rows, 0, -1)])
        loop = [k for side in rim for k in side]
        p.add(top + low, [(k, m, m + n, k + n) for k, m in zip(loop[1:] + loop[:1], loop)], edge or ink)


def rotor(name, r, count, ink, hub, sweep=.62):
    p = Part(name)
    blades(p, r, count, ink, z=-.004, sweep=sweep, edge=Ink("fff3d8", METAL) if hub is not STEEL else STEEL)
    p.lathe([(.27 * r, -.10 * r), (.27 * r, .05 * r), (.235 * r, .10 * r), (.15 * r, .125 * r),
             (.135 * r, .115 * r), (.135 * r, .165 * r), (.10 * r, .20 * r), (0, .21 * r)], hub, 20,
            bands={3: DARK, 4: DARK})
    return p


def well(p, x, y, z, r, rim, depth=.017):
    """Rolled engine mouth around a dark recess. Rotors spin inside it."""
    with p.at(x, y, z):
        p.lathe([(r * .985, -.004), (r, .004), (r, depth * .75), (r * .975, depth + .002), (r * .93, depth + .005),
                 (r * .885, depth + .002), (r * .865, depth - .004), (r * .86, .002)], rim, 40)
        p.lathe([(r * .86, .002), (r * .60, .0005), (0, .0005)], DARK, 40)
        p.ring(r * .60, r * .018, .001, IRON, 24, 4)


def slat(p, x, y, z, w, h, d, ink):
    """Louvre blade with a round nose and a downward tail."""
    prof = [(-h * .5, 0), (h * .05, d * .55), (h * .30, d * .88), (h * .5, d), (h * .5, d * .72), (h * .16, 0)]
    prof = prof[::-1]
    n = len(prof)
    vs = [(x + s * w / 2, y + a, z + b) for s in (-1, 1) for a, b in prof]
    fs = [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    fs += [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    p.add(vs, fs, ink)


def housing(rank):
    h, l = Part(f"Housing{rank}"), Part(f"Lens{rank}")
    if rank == 0:   # Stand the first louvre clear of the swelling shell.
        h.frame = l.frame = Matrix.Translation((-.006, 0, .016))
    dye = glow(DYES[rank])
    y = -.019
    if rank == 0:
        h.plate(0, y, .153, .083, -.036, .014, .016, IRON, .005, n=5)
        h.plate(0, y - .003, .131, .063, .0135, .0145, .008, DARK, n=4)
        for i in range(4):
            slat(h, 0, y + (i - 1.62) * .0152, .0142, .117, .0125, .013, STEEL)
        for s in (-1, 1):
            h.plate(s * .0615, y - .003, .006, .066, .014, .027, .003, STEEL, .002)
        l.plate(0, y + .0345, .089, .0044, .012, .0165, .0022, dye, .001)
    elif rank == 1:
        h.plate(0, y, .282, .147, -.047, .022, .040, IRON, .007, n=6)
        h.plate(0, y, .262, .129, .021, .030, .036, FIT.shade(.55), .003, n=6)
        for s in (-1, 1):
            well(h, s * .067, y, .030, .061, FIT)
            for v in (-1, 1):
                h.bolt(s * .117, y + v * .049, .0295, .0062, STEEL, DARK, .5 * s * v)
        h.plate(0, y - .058, .034, .012, .029, .035, .004, STEEL, .002)
        l.plate(0, y + .0655, .110, .0064, .027, .0335, .003, dye, .0015)
    elif rank == 2:
        h.plate(0, y, .221, .154, -.047, .016, .026, IRON, .006, n=5)
        for i in range(4):
            fx, fy, w = .011 * i, y + .046 * i - .059, .248 - .023 * i
            h.plate(fx, fy, w, .037, .010, .066, .0175, FIT, .0065, n=5, steps=3)
            h.plate(fx, fy, w - .022, .0215, .0655, .0675, .0105, DARK, n=5)
            h.plate(fx, fy + .0125, w - .026, .0035, .066, .0715, .0016, FIT, .0012)
            l.plate(fx, fy - .001, w - .034, .0105, .067, .071, .005, dye, .002, n=4)
    elif rank == 3:
        h.lathe([(.098, -.044), (.106, -.036), (.106, .018), (.101, .026), (0, .026)], DARK, 40)
        for z in (-.012, .004):
            h.ring(.106, .0032, z, FIT, 40, 6)
        well(h, 0, 0, .026, .097, FIT, .021)
        for k in range(6):
            a = tau * (k + .5) / 6
            h.bolt(.0995 * cos(a), .0995 * sin(a), .030, .0052, STEEL, DARK, a)
        l.ring(.081, .0024, .031, dye, 40, 6)
    elif rank == 4:
        h.plate(0, 0, .253, .193, -.043, .025, .024, DARK, .006, n=5)
        for s in (-1, 1):
            h.plate(.102 * s, 0, .038, .192, .018, .071, .013, Ink("e3a929", ENAMEL), .006, n=4, steps=3)
            h.plate(.102 * s, 0, .012, .092, .0705, .0735, .005, DARK, .001)
            for v in (-.070, .070):
                h.bolt(.102 * s, v, .0705, .0085, STEEL, DARK, .7 * s)
        for i in range(6):
            sy = (i - 2.5) * .028
            h.tube([(-.084, sy, .038), (.084, sy, .038)], .0068, STEEL, 10)
            for s in (-1, 1):
                with h.at(s * .078, sy, .038, yaw=pi / 2):
                    h.lathe([(.0088, -.005), (.0096, -.003), (.0096, .003), (.0088, .005)], BRASS, 12)
            l.plate(0, sy + .014, .139, .0072, .0245, .0315, .0034, dye, .002, n=3)
    elif rank == 5:
        h.lathe([(.092, -.044), (.106, -.030), (.106, .026), (.099, .037), (0, .037)], DARK, 8, pi / 8)
        h.lathe([(.108, -.004), (.111, 0), (.111, .014), (.108, .018)], FIT, 8, pi / 8)
        h.lathe([(.1055, .034), (.108, .038), (.106, .0425), (.101, .0445), (.096, .0425), (.0945, .037)], FIT, 48)
        well(h, 0, 0, .037, .080, STEEL, .018)
        l.ring(.0875, .0032, .0395, dye, 40, 6)
    elif rank == 6:
        h.plate(0, 0, .192, .208, -.043, .034, .020, DARK, .006, n=5)
        h.plate(0, -.090, .212, .026, .030, .070, .010, FIT, .005, n=4, steps=3)
        for s in (-1, 1):
            h.tube([(.081 * s, -.080, .045), (.081 * s, .098, .045)], .0072, STEEL, 12)
            with h.at(.081 * s, .096, .045, pitch=-pi / 2):
                h.lathe([(.0105, -.004), (.0112, 0), (.009, .007), (0, .0085)], BRASS, 14)
            l.plate(.0675 * s, .006, .0045, .166, .0335, .0375, .002, dye, .001)
        for i in range(11):
            h.tube([(-.058, -.078 + i * .0155, .040), (.058, -.078 + i * .0155, .040)], .0088,
                   Ink("5b3027", ENAMEL), 8)
    elif rank == 7:
        h.lathe([(.088, -.060), (.106, -.046), (.109, -.030), (.109, .004), (.104, .012), (0, .012)], DARK, 44)
        h.lathe([(.100, .010), (.106, .014), (.1075, .026), (.106, .036), (.1005, .041), (.095, .038),
                 (.0935, .030)], STEEL, 48)
        h.lathe([(.0935, .036), (.070, .031), (0, .029)], Ink("123c52", ENAMEL), 48)
        for k in range(4):
            a = tau * (k + .5) / 4
            with h.at(.1015 * cos(a), .1015 * sin(a), .0385, turn=a):
                h.extrude(circle(.0062, 6), -.002, .0078, BRASS, .0015, 1)
        l.ring(.0905, .0030, .0385, dye, 40, 6)
    else:
        h.plate(0, 0, .270, .164, -.049, .030, .027, DARK, .007, n=5)
        h.plate(.060, 0, .134, .052, .0295, .0325, .010, IRON, .001)
        well(h, -.062, 0, .031, .067, FIT, .017)
        for s in (-1, 1):
            h.plate(.060, s * .041, .139, .0155, .028, .061, .006, FIT, .004, n=4, steps=3)
            for x in (.004, .116):
                h.bolt(x, s * .041, .0605, .0050, STEEL, DARK, x * 9)
            l.plate(.060, s * .0625, .116, .0075, .029, .039, .0035, dye, .002)
    h.build()
    l.build()


def nautilus(p, r0, r1, turns, ink_a, ink_b, z=.0, count=44):
    """Chambered shell: a growing tube with alternating pearl walls."""
    path, rad = [], []
    for i in range(count + 1):
        s = i / count
        a = tau * turns * s
        rr = r0 + (r1 - r0) * s ** 1.12
        path.append(V((rr * cos(a), rr * sin(a), z)))
        rad.append(.0055 + (r1 - r0) / turns * .37 * s)
    sides = 10
    for i in range(count):
        t = (path[min(i + 1, count)] - path[max(i - 1, 0)]).normalized()
        t2 = (path[min(i + 2, count)] - path[i]).normalized()
        rows = []
        for q, tt, ra in ((path[i], t, rad[i]), (path[i + 1], t2, rad[i + 1])):
            u = V((0, 0, 1)).cross(tt).normalized()
            rows += [q + ra * (u * cos(tau * j / sides) + tt.cross(u) * .62 * sin(tau * j / sides))
                     for j in range(sides)]
        ink = Ink(mix(ink_b.tint, ink_a.tint, (i % 6) / 5), ENAMEL)
        p.add(rows, [(j, (j + 1) % sides, (j + 1) % sides + sides, j + sides) for j in range(sides)], ink)
        if i == count - 1:
            p.add(rows[sides:], [tuple(range(sides))], ink_b)


def shell_rotor(name, r):
    p = Part(name)
    nautilus(p, .020 * r / .09, .74 * r, 2.15, Ink("f3ecff", ENAMEL), Ink("50dfe6", ENAMEL), .001)
    p.dome(0, 0, -.002, .20 * r, .012 * r / .09, Ink("fff4eb", METAL), 18)
    p.dome(0, 0, .007 * r / .09, .10 * r, .010 * r / .09, BRASS, 14)
    return p


def arm(rank, side):
    tag = "Left" if side < 0 else "Right"
    b, l = Part(f"Arm{rank}{tag}"), Part(f"ArmLamp{rank}{tag}")
    x0 = side * .058
    if rank == 2:       # Shared by the slim intakes of ranks two to five.
        b.plate(0, 0, .128, .078, -.032, .070, .015, IRON, .006, n=4, steps=3)
        b.plate(0, 0, .118, .070, .0695, .080, .012, FIT, .004, n=4, steps=3)
        b.plate(0, 0, .100, .052, .0795, .0815, .009, DARK, n=4)
        for s in (-1, 1):
            b.plate(0, s * .0395, .096, .004, -.018, .050, .0015, FIT, .001)
        for i in range(3):
            l.plate((i - 1) * .029, 0, .0135, .041, .081, .0865, .006, LAMP, .0025, n=3)
    elif rank == 6:
        b.plate(0, -.008, .132, .068, .034, .170, .015, IRON, .006, n=4)
        b.plate(x0, -.031, .176, .088, .070, .176, .018, Ink("612d27", ENAMEL), .007, n=5, steps=3)
        b.plate(x0, -.031, .150, .010, .1755, .1795, .004, FIT, .001)
        for i in range(2):
            x, h = x0 + side * (i * .082 - .041), .117 + .040 * i
            with b.at(x, 0, .126, pitch=-pi / 2):
                b.lathe([(.036, .004), (.0385, .008), (.0385, .016), (.032, .021), (.0305, .026), (.0305, h - .026),
                         (.034, h - .022), (.040, h - .016), (.041, h - .008), (.0385, h - .001), (.031, h),
                         (.027, h - .003), (.026, h - .03), (0, h - .03)], FIT, 24,
                        bands={10: DARK, 11: DARK, 12: DARK})
                b.ring(.0312, .0026, h * .30, STEEL, 24, 6)
                l.lathe([(.0255, h - .020), (.012, h - .017), (0, h - .017)], glow("ffe687"), 20)
            for v in range(3 + i):
                yy = .034 + v * .0215
                l.plate(x, yy, .030, .0105, .1545, .1585, .005, glow(DYES[6]), .0015, n=3)
    elif rank == 7:
        b.plate(0, -.008, .132, .068, .034, .170, .015, IRON, .006, n=4)
        with b.at(x0, .039, .066):
            pearl = Ink("e9e2fa", ENAMEL)
            b.lathe([(0, -.014), (.060, -.014), (.084, .002), (.097, .030), (.101, .060), (.101, .086), (.0985, .098),
                     (.094, .107), (.0885, .1105), (.0835, .108), (.081, .100), (.070, .097), (0, .096)], pearl, 36,
                    bands={0: DARK, 1: DARK, 2: DARK, 7: STEEL, 8: STEEL, 9: DARK, 10: Ink("123c52", ENAMEL),
                           11: Ink("123c52", ENAMEL)})
            b.ring(.1005, .0036, .060, BRASS, 36, 6)
            for k in range(4):
                a = tau * (k + .5) / 4
                with b.at(.0935 * cos(a), .0935 * sin(a), .106):
                    b.extrude(circle(.0062, 6), -.002, .0085, BRASS, .0015, 1)
        with l.at(x0, .039, .066):
            l.ring(.0815, .0030, .1065, glow(DYES[7]), 32, 6)
    else:
        b.plate(0, -.008, .132, .068, .034, .170, .015, IRON, .006, n=4)
        b.plate(x0, .016, .094, .152, .070, .150, .012, IRON, .005, n=4)
        for i in range(3):
            w = .147 + .049 * i
            x, y = side * (w / 2 - .026), -.039 + i * .055
            b.plate(x, y, w, .050, .056, .181, .0215, Ink("202733", ENAMEL), .012, n=5, steps=3)
            b.plate(x, y, w - .010, .034, .178, .1865, .0155, FIT, .0035, n=5, steps=2)
            b.plate(x, y, w - .022, .021, .186, .1875, .010, DARK, n=4)
            l.plate(x, y, w - .032, .0095, .187, .1905, .0046, glow("ffedbc"), .0015, n=4)
    b.build()
    l.build()


def water_wheel(name, r, side):
    """Brass-lipped turbine face: three swept pearl fins inside a telescoping barrel."""
    p = Part(name)
    p.lathe([(.955 * r, -.018), (.965 * r, -.002), (r, .000), (r * 1.0, .004), (.965 * r, .0085), (.915 * r, .0075),
             (.885 * r, .002), (.880 * r, -.010)], BRASS, 40, bands={0: IRON, 6: DARK})
    for b in range(3):
        rows, low = [], []
        for i in range(9):
            s = i / 8
            a = side * (b * tau / 3 + s * 1.47)
            for q, z in ((.90, .003), (.75 + .05 * s, .0085), (.53 + .27 * s, .0045)):
                rows.append((q * r * cos(a), q * r * sin(a), z))
                low.append((q * r * cos(a), q * r * sin(a), z - .004))
        n = len(rows)
        up = [(i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3) for i in range(8) for j in range(2)]
        if side > 0:
            up = [tuple(reversed(f)) for f in up]
        for k, f in enumerate(up):
            p.add(rows, [f], Ink(mix(rgb("50fff1"), rgb("ecffff"), (k // 2) / 7), ENAMEL))
        edge = [i * 3 + 2 for i in range(9)]
        fs = [(a, b2, b2 + n, a + n) for a, b2 in zip(edge, edge[1:])]
        p.add(rows + low, fs if side > 0 else [tuple(reversed(f)) for f in fs], Ink("fff1aa", METAL))
    p.build()


def kit():
    fresh()
    for rank in range(9):
        housing(rank)
    for name, r, n, ink, hub in (("Rotor1", .061, 7, Ink(DYES[1], ENAMEL), STEEL),
                                 ("Rotor3", .097, 9, Ink(DYES[3], ENAMEL), BRASS),
                                 ("Rotor5", .080, 5, Ink(DYES[5], ENAMEL), STEEL),
                                 ("Rotor8", .067, 8, Ink(DYES[8], METAL), BRASS)):
        rotor(name, r, n, ink, hub).build()
    shell_rotor("Rotor7", .0905).build()
    shell_rotor("ArmRotor7", .080).build()
    # Six pale studs ride one thin carrier, just proud of the emerald lens.
    crown = Part("Crown5")
    crown.lathe([(.0868, .000), (.0868, .004), (.0892, .004), (.0892, .000)][::-1], STEEL, 40)
    for k in range(6):
        a = tau * k / 6
        with crown.at(.088 * cos(a), .088 * sin(a), 0, turn=a):
            crown.lathe([(.0088, .001), (.0088, .004), (.0055, .0085), (0, .0095)], Ink("fff9ce", ENAMEL), 6)
    crown.build()
    for name, w in (("Pleat6", .143), ("PleatCap6", .188)):
        p = Part(name)
        p.plate(0, 0, w, .0155, 0, .024, .0074, FIT, .0055, n=4, steps=3)
        p.plate(0, 0, w - .017, .0066, .0235, .0262, .003, Ink(DYES[6], GLOW), .001, n=3)
        p.build()
    slide = Part("Crosshead8")
    slide.plate(0, 0, .034, .064, 0, .023, .010, STEEL, .005, n=4, steps=3)
    slide.plate(0, 0, .018, .046, .0225, .0245, .006, IRON, .001)
    slide.tube([(.015, 0, .0105), (.056, 0, .0105)], .0088, FIT, 12)
    with slide.at(.050, 0, .0105, yaw=pi / 2):
        slide.lathe([(.0108, -.004), (.012, -.002), (.012, .003), (.0108, .005)], STEEL, 14)
    slide.build()
    rod = Part("Coupler8")
    rod.extrude([(0, -.0062), (.030, -.0052), (.084, -.0052), (.114, -.0062), (.114, .0062), (.084, .0052),
                 (.030, .0052), (0, .0062)], 0, .0075, FIT, .0018)
    for x in (0, .114):
        with rod.at(x, 0):
            rod.lathe([(.0060, -.010), (.0060, 0), (.0142, .0006), (.0150, .003), (.0150, .010), (.0135, .0125),
                       (.0085, .0125), (.0080, .0145), (.0055, .0165), (0, .0168)], STEEL, 20,
                      bands={6: BRASS, 7: BRASS, 8: BRASS})
    rod.build()
    for i in range(4):
        kit_fin(i)
    for n in range(1, 5):
        h = n * .033
        p = Part(f"Manifold{n}")
        p.plate(-.030, h / 2 - .006, .051, h + .009, -.016, .009, .008, DARK, .003, n=3)
        for i in range(n):
            p.plate(-.030, i * .033 + .012, .053, .005, -.0155, .0105, .002, IRON, .0012)
        p.build()
    rack()
    instrument()
    for rank in (2, 6, 7, 8):
        for side in (-1, 1):
            arm(rank, side)
    intake()
    reel = Part("IntakeReel")
    reel.lathe([(.040, 0), (.0405, .003), (.039, .006), (.035, .007), (.033, .004)], STEEL, 28)
    reel.lathe([(.033, .004), (0, .003)], DARK, 28)
    blades(reel, .040, 6, TINT, z=.0055, pitch=.07, sweep=.6, edge=STEEL)
    reel.dome(0, 0, .005, .0095, .006, BRASS, 14)
    reel.build()
    water_wheel("RiptideLeft", .089, -1)
    water_wheel("RiptideRight", .089, 1)
    water_wheel("RiptideShoulder", .099, 1)
    star()
    export("vacuum_kit")


def kit_fin(i):
    """One cast cooling vane. X runs from the manifold to the tip and telescopes."""
    p = Part(f"Louvre{i + 1}")
    span = .138 + i * .021
    alloy = Ink(WHITE, METAL, TRIM) if i < 3 else BRASS
    lit = Ink(tuple(min(1, .86 + .05 * i) for _ in range(3)), GLOW, DYE)
    prof = [(0, -.009), (0, .042), (.002, .047), (.0055, .049), (.0085, .0465), (.0085, .040), (.0165, .040),
            (.0165, .052), (.0190, .0555), (.0225, .0555), (.0255, .052), (.0262, .046), (.0262, -.009)]
    inks = [alloy.shade(.6), alloy, alloy, alloy, DARK, lit, DARK, alloy, alloy, alloy, alloy, alloy.shade(.9),
            alloy.shade(.5)]
    n = len(prof)
    left = [(-span - z * .28, y, z) for y, z in prof]
    nose = [(-span - z * .28 - .0035, .0131 + (y - .0131) * .80, -.009 + (z + .009) * .93) for y, z in prof]
    right = [(-z * .11, y, z) for y, z in prof]
    for j in range(n):
        k = (j + 1) % n
        p.add([left[j], right[j], right[k], left[k]], [(0, 1, 2, 3)], inks[j])
        p.add([nose[j], left[j], left[k], nose[k]], [(0, 1, 2, 3)], alloy)
    p.add(nose, [tuple(reversed(range(n)))], alloy.shade(.8))
    p.add(right, [tuple(range(n))], alloy.shade(.8))
    p.build(angle=28)


def rack():
    p = Part("CellRack")
    p.plate(0, 0, .251, .123, -.028, .006, .016, DARK, .004, n=4)
    for s in (-1, 1):
        p.plate(0, s * .0525, .251, .017, .004, .022, .0065, FIT, .0045, n=4, steps=3)
        for e in (-1, 1):
            p.bolt(.112 * e, s * .0525, .0215, .0052, STEEL, DARK, .6 * e * s)
    for i in range(4):
        x = (i - 1.5) * .053
        for a, b, c, d in ((-.0215, 0, .003, .089), (.0215, 0, .003, .089)):
            p.plate(x + a, b, c, d, .005, .013, .0012, IRON, .001)
        p.plate(x, 0, .040, .088, .005, .0072, .005, DARK.shade(.6))
        for v in (-1, 1):
            p.plate(x, v * .0395, .016, .006, .006, .012, .002, BRASS, .001)
    p.build()
    # Sealed glass cells: brass caps and a collar around three lit chambers.
    c, l = Part("Cell"), Part("CellLamp")
    for v in (-1, 1):
        with c.at(0, v * .0405, .0165, pitch=-v * pi / 2):
            c.lathe([(.0150, -.013), (.0172, -.011), (.0172, -.002), (.0155, .001), (.008, .002), (0, .002)], FIT, 12)
    for y in (-.0092, .0092):
        with c.at(0, y, .0165, pitch=-pi / 2):
            c.lathe([(.0150, -.0016), (.0165, -.001), (.0165, .001), (.0150, .0016)], FIT, 12)
    c.plate(0, 0, .036, .010, .008, .012, .003, FIT, .001)
    with l.at(0, 0, .0165, pitch=-pi / 2):
        rows = [(.0145, y) for y in (-.0285, -.0105, -.008, .008, .0105, .0285)]
        tone = Ink((.88, .88, .88), GLOW)
        l.lathe(rows, LAMP, 12, bands={0: Ink((.80, .80, .80), GLOW), 2: tone, 4: LAMP})
    c.build()
    l.build()


def instrument():
    p = Part("Instrument")
    p.plate(0, 0, .226, .125, -.026, .014, .020, IRON, .005, n=5)
    p.extrude(rounded(.218, .118, .018, 5), .013, .0275, FIT, .0045, 3)
    p.plate(0, 0, .197, .097, .0270, .0280, .011, DARK, n=4)
    for s in (-1, 1):
        for v in (-1, 1):
            p.bolt(.0935 * s, .0445 * v, .0265, .0068, STEEL, DARK, .7 * s * v + .3)
    # Round dial seat for the drive emblem.
    with p.at(-.042, .003, .0275):
        p.lathe([(.0415, 0), (.0415, .002), (.0398, .004), (.0380, .0035), (.0375, .001)], FIT, 36)
        p.lathe([(.0375, .001), (.030, .0006), (0, .0006)], DARK.shade(.75), 36)
    for k in range(4):
        p.plate(.017 + k * .017, .016, .0138, .034, .0278, .0292, .0045, IRON, .0006)
        p.plate(.017 + k * .017, .016, .0108, .031, .0290, .0294, .0035, DARK.shade(.7))
    p.plate(-.042, -.0445, .070, .0065, .0278, .0290, .002, IRON)
    p.build()
    for name, ink in (("SkillPip", BRASS), ("SkillPipOff", IRON)):
        q = Part(name)
        q.plate(0, 0, .0155, .0078, .0275, .0312, .003, ink, .0014, n=3)
        q.build()
    q = Part("MotorLamp")
    q.plate(0, 0, .0092, .0285, .0292, .0325, .0042, LAMP, .0016, n=3)
    q.build()
    q = Part("DialLamp")
    q.plate(-.042, -.0445, .066, .0045, .0285, .0312, .002, LAMP, .001)
    q.build()
    for name, r in (("Needle0", .033), ("Needle1", .0175), ("StockRotor", .039)):
        q = Part(name)
        q.lathe([(r, -.001), (r, .003), (r * .95, .0045), (r * .89, .004), (r * .87, .0015)], STEEL, 28)
        q.lathe([(r * .87, .0015), (0, .001)], DARK, 28)
        blades(q, r, 6, TINT if name != "StockRotor" else Ink("9fe9df", ENAMEL), z=.0032, pitch=.07, sweep=.62,
               edge=STEEL)
        q.dome(0, 0, .0025, r * .25, r * .16, BRASS, 14)
        q.build()


def intake():
    p = Part("IntakeSpine")
    p.plate(0, -.080, .557, .061, .203, .237, .014, IRON, .005, n=4)
    p.plate(0, -.080, .546, .052, .2365, .2425, .011, FIT, .003, n=4, steps=3)
    p.plate(0, -.080, .526, .034, .2420, .2432, .008, DARK, n=4)
    for s in (-1, 1):
        p.bolt(.2665 * s, -.080, .2420, .0045, STEEL, DARK, .5 * s)
    p.build()
    for segments in range(5, 16, 2):
        q = Part(f"IntakeBand{segments}")
        pitch = .508 / segments
        for i in range(segments):
            q.plate((i - (segments - 1) / 2) * pitch, -.080, pitch - .009, .0165, .2428, .2480, .0065, LAMP, .002)
        q.build()


def star():
    p = Part("PinballStar")
    p.lathe([(.0250, -.022), (.0270, -.018), (.0270, -.005), (.0250, -.001), (.0225, 0), (0, 0)], BRASS, 28,
            bands={0: IRON, 1: IRON, 4: Ink("2a1a52", ENAMEL)})
    pts = [((.0235 if k % 2 == 0 else .0105) * -sin(tau * k / 10), (.0235 if k % 2 == 0 else .0105) * cos(tau * k / 10))
           for k in range(10)]
    vs = [(x, y, .001) for x, y in pts] + [(0, 0, .0105)]
    for k in range(10):
        p.add(vs, [(k, (k + 1) % 10, 10)], Ink("ffd057" if k % 2 else "ffe9a0", METAL))
    p.build(angle=5)


# ------------------------------------------------------------ machine prizes
# Same metals and glass as the nine room keys below them on the wall.
CASTS = {
    "gold": ("Gilded edges", "ffdc86", .64, .23, .14), "brass": ("Spun brass", "e79b3f", .69, .29, .10),
    "bronze": ("Foundry bronze", "a14b26", .61, .39, .08), "ink": ("Obsidian", "191b2c", .46, .26, 0),
    "pearl": ("Mother of pearl", "f4f0ff", .22, .16, .26), "milk": ("Eggshell", "fff0cf", .06, .29, .16),
    "cyan": ("Aqua glass", "4fe9e6", .12, .14, .42), "sea": ("Lagoon enamel", "14b8b4", .26, .19, .24),
    "deep": ("Deep lagoon", "0b7f8f", .28, .2, .16), "iris": ("Iris glass", "a48dff", .16, .18, .34),
    "green": ("Railway enamel", "0f6a63", .3, .2, .14), "steel": ("Polished steel", "d5dbe2", .72, .2, .08),
    "mint": ("Mint opal", "8dffe2", .1, .16, .62), "coral": ("Coral enamel", "ff8465", .14, .2, .26),
    "glass": ("Clear lens", "d9fffb", .0, .04, .10),
}


def cast(ink):
    title, tint, metal, rough, light = CASTS[ink.tint]
    known = bpy.data.materials.get(title)
    if known:
        return known
    mat = material(title, tint, metal, rough, light)
    if ink.tint == "glass":
        mat.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = .2
        mat.surface_render_method = "BLENDED"
    return mat


def C(name):
    ink = Ink(WHITE)
    ink.tint = name
    return ink


def cut_stone(p, w, h, z0, z1, ink):
    """Emerald cut: a stepped table with crisp facets."""
    c = min(w, h) * .28
    p.extrude(clipped(w, h, c), z0, z0 + (z1 - z0) * .45, ink)
    vs = [(x, y, z) for z, k in ((z0 + (z1 - z0) * .45, 1), (z1, .62)) for x, y in clipped(w * k, h * k, c * k)]
    p.add(vs, [(i, (i + 1) % 8, (i + 1) % 8 + 8, i + 8) for i in range(8)] + [tuple(range(8, 16))], ink)


def gravity_lens():
    p = Part("GravityLens")
    p.lathe([(.196, -.017), (.203, -.029), (.214, -.033), (.219, -.040), (.236, -.044), (.254, -.040), (.262, -.028),
             (.2665, -.018), (.2665, .018), (.262, .028), (.254, .040), (.236, .044), (.219, .040), (.214, .033),
             (.203, .029), (.196, .017), (.196, -.017)], C("brass"), 64,
            bands={7: C("bronze"), 2: C("gold"), 12: C("gold"), 15: C("bronze")})
    for face in (0, pi):
        with p.at(yaw=face):
            for i in range(48):
                a = tau * i / 48
                if min(abs((a - q * pi / 2 + pi) % tau - pi) for q in range(4)) < .22:
                    continue
                with p.at(.236 * cos(a), .236 * sin(a), 0, turn=a):
                    w = .021 if i % 4 == 0 else .012
                    p.extrude(rounded(w, .0036, .0015, 1), .042, .0458, C("ink"))
            for k in range(4):
                with p.at(turn=k * pi / 2):
                    with p.at(.241, 0):
                        p.extrude(rounded(.098, .066, .012, 3), 0, .0455, C("gold"), .008)
                        p.extrude(rounded(.074, .044, .008, 3), .045, .0475, C("bronze"), .001)
                        cut_stone(p, .062, .034, .0465, .0555, C("cyan"))
    # Two gimbals carry the glass. Each turns on real trunnions in its neighbour.
    for r, wire, name in ((.183, .0125, "milk"), (.151, .0125, "sea")):
        p.lathe([(r - wire, -wire * .8), (r - wire * .7, -wire * 1.2), (r + wire * .7, -wire * 1.2), (r + wire, -wire * .8),
                 (r + wire, wire * .8), (r + wire * .7, wire * 1.2), (r - wire * .7, wire * 1.2), (r - wire, wire * .8),
                 (r - wire, -wire * .8)], C(name), 56)
        for z in (-1, 1):
            p.ring(r, .0022, z * wire * 1.2, C("gold"), 56, 5)
    for k in range(4):
        r0, r1 = (.190, .204) if k % 2 else (.158, .176)
        with p.at(turn=k * pi / 2):
            with p.at((r0 + r1) / 2, 0, 0, yaw=pi / 2):
                p.lathe([(0, -.011), (.0085, -.011), (.0085, .011), (0, .011)], C("steel"), 12)
    # A little banded world floats behind its clear lens.
    rows, bands = 22, {}
    for i, name in enumerate("iris iris iris iris iris deep sea sea sea cyan milk milk milk milk coral milk sea sea deep "
                             "iris iris iris".split()):
        bands[i] = C(name)
    with p.at(pitch=-pi / 2 + .22, yaw=.12):
        p.ball((0, 0, 0), .114, C("sea"), 40, rows, bands)
        p.lathe([(.1155, -.014), (.1175, -.010), (.1175, -.006), (.1155, -.002)], C("gold"), 48)
    p.ball((0, 0, 0), .1335, C("glass"), 36, 18)
    return p


def pearl_impeller():
    p = Part("PearlImpeller")
    for z in (-.052, .052):
        p.ring(.310, .0125, z, C("gold"), 64, 10)
    p.lathe([(.3005, -.044), (.3065, -.044), (.3065, .044), (.3005, .044), (.3005, -.044)], C("deep"), 64)
    for i in range(6):
        a = tau * i / 6
        with p.at(turn=a):
            # Pearl drop in a claw, on a bolted lug across both rings.
            with p.at(.310, 0, 0):
                p.extrude(rounded(.030, .044, .008, 3), -.062, .062, C("brass"), .006, back=True)
            with p.at(.322, 0, 0, yaw=pi / 2):
                p.lathe([(0, 0), (.030, 0), (.034, .006), (.031, .013), (.024, .016)], C("gold"), 20)
                p.lathe([(.024, .013), (.0315, .024), (.0335, .036), (.030, .050), (.021, .066), (.011, .080),
                         (.0045, .091), (0, .096)], C("pearl"), 20)
    # Six cupped blades reach from the hub into the ring.
    sweep = tau / 6
    for b in range(6):
        rows, cols, top, low = 7, 6, [], []
        for i in range(rows + 1):
            s = i / rows
            r = .058 + .240 * s
            for j in range(cols + 1):
                t = j / cols - .5
                a = b * sweep + .42 * s + t * sweep * (.40 + .26 * sin(pi * min(1, s * 1.05)))
                z = -.062 * t * (1 - .25 * s) + .020 * cos(pi * t) * s
                top.append((r * cos(a), r * sin(a), z + .0035))
                low.append((r * cos(a), r * sin(a), z - .0035))
        n, w = len(top), cols + 1
        up = [(i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1, i * w + j + 1) for i in range(rows) for j in range(cols)]
        for off, vs in ((0, top), (1, low)):
            for j, name in enumerate(("pearl", "cyan", "sea", "sea", "sea", "deep")):
                fs = [up[i * cols + j] for i in range(rows)]
                p.add(vs, [tuple(reversed(f)) for f in fs] if off else fs, C(name))
        rim = ([*range(cols)], [i * w + cols for i in range(rows)], [rows * w + j for j in range(cols, 0, -1)],
               [i * w for i in range(rows, 0, -1)])
        loop = [k for side in rim for k in side]
        p.add(top + low, [(k, m, m + n, k + n) for k, m in zip(loop[1:] + loop[:1], loop)], C("gold"))
    for face in (0, pi):
        with p.at(yaw=face):
            p.lathe([(.078, 0), (.078, .030), (.074, .038), (.062, .042), (.060, .048), (.055, .050)], C("brass"), 36,
                    bands={3: C("bronze"), 4: C("gold")})
            p.lathe([(.055, .048), (.053, .058), (.044, .068), (.030, .0755), (.014, .0795), (0, .0805)], C("pearl"), 32)
            for i in range(6):
                a = tau * (i + .5) / 6
                p.dome(.0685 * cos(a), .0685 * sin(a), .038, .0050, .0045, C("gold"), 8, 2)
    return p


def conductors_cam():
    p = Part("ConductorsCam")
    # Twelve crowned teeth cut in one brass wheel.
    outline = []
    for i in range(12):
        a = tau * i / 12
        for da, r in ((-.170, .243), (-.128, .250), (-.112, .2745), (-.090, .2815), (.090, .2815), (.112, .2745),
                      (.128, .250), (.170, .243)):
            outline.append((r * cos(a + da + pi / 2), r * sin(a + da + pi / 2)))
    p.extrude(outline, -.040, .040, C("brass"), .007, 2, back=True)
    for face in (0, pi):
        with p.at(yaw=face):
            p.lathe([(.226, .038), (.226, .047), (.221, .053), (.213, .054), (.207, .050), (.205, .046)], C("gold"), 64)
            p.lathe([(.205, .046), (.182, .044), (.180, .050)], C("ink"), 64)
            p.lathe([(.180, .048), (.178, .058), (.171, .062), (.164, .060)], C("gold"), 64)
            p.lathe([(.164, .060), (.120, .0665), (0, .070)], C("green"), 64)
            for i in range(24):         # Engine-turned rays, broken by the eccentric.
                a = tau * i / 24
                if abs((a - pi / 2 + pi) % tau - pi) < .8 or abs((a + pi / 2 + pi) % tau - pi) < .72:
                    continue
                q = V((cos(a), sin(a), 0))
                p.tube([q * .128 + V((0, 0, .0655)), q * .157 + V((0, 0, .0615))], .0022, C("gold"), 5)
            with p.at(0, .054, 0):
                p.lathe([(.104, .060), (.104, .082), (.099, .089), (.088, .092), (.078, .089), (.0745, .083),
                         (.0735, .076)], C("brass"), 48, bands={2: C("gold"), 3: C("gold")})
                p.lathe([(.0735, .076), (.060, .074), (.058, .092), (.054, .097), (.047, .098), (.044, .094)], C("steel"), 40,
                        bands={0: C("ink"), 1: C("ink")})
                p.lathe([(.044, .092), (.042, .108), (.034, .121), (.022, .130), (.010, .1345), (0, .1355)], C("mint"), 32)
                for i in range(5):
                    a = tau * (i + .25) / 5
                    p.dome(.089 * cos(a), .089 * sin(a), .0905, .0050, .0045, C("bronze"), 8, 2)
            for i in range(3):
                x = (i - 1) * .064
                p.extrude([(x - .023, -.127), (x + .003, -.127), (x + .029, -.066), (x + .003, -.066)], .060, .0745,
                          C("gold"), .003)
                p.extrude([(x - .0155, -.1225), (x + .0005, -.1225), (x + .0215, -.0705), (x + .0055, -.0705)], .074,
                          .0800, C("mint"), .003)
    return p


def prizes():
    for name, make in (("gravity_lens", gravity_lens), ("pearl_impeller", pearl_impeller),
                       ("conductors_cam", conductors_cam)):
        fresh()
        make().build(cast, 36)
        export(name)


# ------------------------------------------------------------- passage doors
# UV.x follows passage_door.gdshader here: lacquer, metal, glass, meter. UV.y
# says whose colour it is: its own, the destination's or the room's.
D_METAL, D_GLASS, D_METER = 1, 2, 3
TARGET, LENS, ROOM, ROOM_LENS = 1, 2, 3, 4
NIGHT, COAL = Ink("13202a"), Ink("0c1219")
BRONZE, GOLD, EDGE = Ink("89502c", D_METAL), Ink("d69b56", D_METAL), Ink("ffe1a0", D_METAL)
OPAL = Ink("fff3ce", D_GLASS)
ENAMEL_T, GLASS_T = Ink(WHITE, 0, TARGET), Ink(WHITE, D_GLASS, LENS)
ENAMEL_R, GLASS_R = Ink(WHITE, 0, ROOM), Ink(WHITE, D_GLASS, ROOM_LENS)


def moulding(p, path, section, inks):
    """Sweep a section of (inset, z) pairs round a closed outline, outside to inside."""
    n = len(path)
    loops = [inset(path, d) for d, z in section]
    for k in range(len(section) - 1):
        a, b = loops[k], loops[k + 1]
        vs = [(x, y, section[k][1]) for x, y in a] + [(x, y, section[k + 1][1]) for x, y in b]
        p.add(vs, [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)],
              inks[k] if isinstance(inks, (list, tuple)) else inks)


def flat(p, path, z, ink):
    p.add([(x, y, z) for x, y in path], [tuple(range(len(path)))], ink)


def rib(p, path, section, ink, closed=False, scale=None):
    """Sweep (across, z) section points along a flat path with mitred joints."""
    path = [V(q) for q in path]
    n, m = len(path), len(section)
    verts = []
    for i, q in enumerate(path):
        a = path[(i - 1) % n] if closed or i else None
        b = path[(i + 1) % n] if closed or i < n - 1 else None
        t0 = (q - a).normalized() if a is not None else None
        t1 = (b - q).normalized() if b is not None else None
        t0, t1 = t0 or t1, t1 or t0
        n0, n1 = V((-t0.y, t0.x)), V((-t1.y, t1.x))
        side = (n0 + n1) / max(.4, 1 + n0.dot(n1))
        k = scale(i / (n - 1)) if scale else 1
        verts += [(q.x + side.x * w * k, q.y + side.y * w * k, z) for w, z in section]
    faces = [(i * m + j, (i + 1) % n * m + j, (i + 1) % n * m + (j + 1) % m, i * m + (j + 1) % m)
             for i in range(n if closed else n - 1) for j in range(m)]
    if not closed:
        faces += [tuple(range(m)), tuple(reversed(range((n - 1) * m, n * m)))]
    p.add(verts, faces, ink)


def cushion(w, z0, z1, k=.45):
    """Half-round bead section of width w, listed from right to left."""
    h = z1 - z0
    return [(-w / 2, z0), (-w / 2, z0 + h * k), (-w * .32, z0 + h * .86), (0, z1), (w * .32, z0 + h * .86),
            (w / 2, z0 + h * k), (w / 2, z0)]


def bead(p, a, b, w, z0, z1, ink):
    """Half-round reed with domed ends."""
    a, b = V(a), V(b)
    t = (b - a).normalized() * w * .5
    rib(p, [a, a + t * .5, a + t, b - t, b - t * .5, b], cushion(w, z0, z1), ink,
        scale=lambda s: {0: .25, 1: .25}.get(s, .8 if s in (.2, .8) else 1))


def gem(p, x, y, r, z0, z1, ink, mount=GOLD):
    """Lozenge stone in a raised bezel."""
    lozenge = [(r, 0), (0, r), (-r, 0), (0, -r)]
    with p.at(x, y):
        moulding(p, [(a * 1.55, b * 1.55) for a, b in lozenge],
                 [(0, z0), (0, z0 + (z1 - z0) * .45), (r * .16, z0 + (z1 - z0) * .7), (r * .38, z0 + (z1 - z0) * .3)], mount)
        vs = [(a, b, z0 + (z1 - z0) * .3) for a, b in lozenge] + [(a * .45, b * .45, z1) for a, b in lozenge]
        p.add(vs, [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)] + [(4, 5, 6, 7)], ink)


def block(p, x, y, w, h, z0, z1, ink, bevel=.008, r=.004, n=2, steps=2):
    with p.at(x, y):
        p.extrude(rounded(w, h, r, n), z0, z1, ink, bevel, steps)


def panel_block(p, x, y, w, h, z0, z1, field, stone):
    """Moulded post block: dark core, gilt frame, sunk enamel and one lozenge."""
    block(p, x, y, w, h, z0, z1 - .012, NIGHT, .006)
    with p.at(x, y):
        path = clipped(w - .055, h - .055, .022)
        moulding(p, path, [(0, z1 - .0125), (0, z1 - .003), (.005, z1), (.013, z1), (.019, z1 - .006)], GOLD)
        flat(p, inset(path, .019), z1 - .006, field)
    gem(p, x, y, .036, z1 - .008, z1 + .003, stone)


def post(p, side):
    x = side * 1.26
    block(p, x, 1.55, .48, 3.1, .010, .185, NIGHT, .010)
    block(p, x, 1.54, .412, 2.60, .180, .196, BRONZE, .005)
    block(p, x, 1.54, .372, 2.58, .190, .205, ENAMEL_T, .003)
    for dx in (-.163, -.130, -.097, .097, .130, .163):
        bead(p, (x + dx, .345), (x + dx, 2.695), .0205, .202, .2235, GOLD)
    with p.at(x, 1.52):
        path = clipped(.146, 2.31, .062)
        moulding(p, path, [(0, .203), (0, .217), (.004, .2225), (.012, .2225), (.019, .213), (.019, .2065)],
                 [GOLD, GOLD, EDGE, GOLD, BRONZE])
        flat(p, inset(path, .019), .2065, COAL)
        # One glass gauge tube with a brass collar at every tenth.
        tube_ = clipped(.070, 2.12, .034)
        moulding(p, tube_, [(0, .206), (0, .211), (.010, .2185), (.022, .2215)], Ink("fff3ce", D_METER))
        flat(p, inset(tube_, .022), .2215, Ink("fff3ce", D_METER))
        for tick in range(1, 10):
            block(p, 0, -1.06 + tick * .212, .078, .012, .206, .2245, BRONZE, .003, .001, 1, 1)
    for y in (.185, 2.855):
        panel_block(p, x, y, .476, .300, .180, .258, ENAMEL_T, GLASS_T)
        for dy, d in ((-.139, .2655), (.139, .2655)):
            rib(p, [(x - .2425, y + dy), (x + .2425, y + dy)],
                [(-.0145, .19), (-.0145, .250), (-.008, d - .003), (0, d), (.008, d - .003), (.0145, .250), (.0145, .19)], GOLD)


def cornice(p, y, w, h, z, ink):
    """Rolled moulding with returned ends."""
    b = min(h * .42, .022)
    with p.at(0, y):
        p.extrude(rounded(w, h, min(.012, h * .3), 2), .010, z, ink, b, 3)


def casing(name, width, depth, room, south):
    p = Part(name)
    block(p, 0, 1.64, width, 3.28, depth, .010, COAL, 0)
    block(p, 0, 1.44, 2.06, 2.88, .009, .030, NIGHT, 0)
    block(p, .90, 1.45, .26, 2.82, .029, .040, OPAL, .004)
    # Worn brass threshold, chamfered toward the player and ribbed for grip.
    prof = [(0, .010), (0, .2660), (.014, .2660), (.032, .240), (.032, .010)]
    n = len(prof)
    p.add([(s * 1.49, y, z) for s in (-1, 1) for y, z in prof],
          [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)] + [tuple(range(n)), tuple(reversed(range(n, 2 * n)))],
          BRONZE)
    for i in range(4):
        z = .128 + i * .026
        p.tube([(-1.0, .0315, z), (1.0, .0315, z)], .0048, EDGE if i == 3 else GOLD, 6)
    for side in (-1, 1):
        post(p, side)
    block(p, 0, 3.1, 2.98, .40, .010, .222, NIGHT, .008)
    cornice(p, 3.296, 3.0, .065, .262, GOLD)
    cornice(p, 3.3585, 2.62, .068, .237, BRONZE)
    cornice(p, 3.413, 2.31, .046, .217, EDGE)
    cornice(p, 2.905, 2.02, .030, .236, GOLD)
    with p.at(0, 3.086):
        path = clipped(2.80, .262, .082)
        moulding(p, path, [(0, .218), (0, .231), (.006, .2385), (.013, .2385), (.022, .229), (.022, .225)],
                 [GOLD, GOLD, EDGE, GOLD, BRONZE])
        flat(p, inset(path, .022), .225, ENAMEL_T)
        for i in range(-6, 7):
            w, h = .150, .156 - .013 * abs(i)
            c = clipped(w, h, .032)
            with p.at(i * .188, 0):
                moulding(p, [(a * 1.0, b_ * 1.0) for a, b_ in inset(c, -.007)],
                         [(0, .224), (0, .231), (.004, .234), (.008, .231)], GOLD)
                moulding(p, c, [(0, .229), (.010, .2395), (.026, .2435)], GLASS_T)
                flat(p, inset(c, .026), .2435, GLASS_T)
    if room:
        reveal(p, south)
    return p


def reveal(p, south):
    for s in (-1, 1):
        x = s * 1.545
        # Reeded pilaster in the room's own enamel, on a stepped foot.
        block(p, x, 1.875, .136, 3.75, -.015, .092, ENAMEL_R, .010, .006)
        for dx in (-.036, 0, .036):
            bead(p, (x + dx, 1.085), (x + dx, 3.655), .0215, .089, .1085 if dx else .1125, GOLD)
        block(p, x, .42, .166, .84, -.05, .128, ENAMEL_R, .010, .006)
        with p.at(x, .485):
            path = clipped(.122, .56, .026)
            moulding(p, path, [(0, .127), (0, .134), (.005, .1375), (.011, .1375), (.017, .130)], GOLD)
            flat(p, inset(path, .017), .130, NIGHT)
            cut = clipped(.050, .40, .024)
            moulding(p, cut, [(0, .129), (.010, .1365), (.018, .1375)], GOLD)
            flat(p, inset(cut, .018), .1375, GOLD)
        block(p, x, .070, .170, .140, -.09, .151, BRONZE, .012, .006)
        block(p, x, .152, .170, .026, -.05, .143, GOLD, .008, .003)
        # Cast shoes wrap the adjoining pier, above the sconce and on the dado.
        for h in (.93, 3.81):
            block(p, s * 1.636, h, .350, .226, -.350, .128, NIGHT, .010, .006)
            with p.at(s * 1.636, h):
                path = clipped(.326, .200, .040)
                moulding(p, path, [(0, .127), (0, .1395), (.006, .1455), (.014, .1455), (.022, .137)], GOLD)
                flat(p, inset(path, .022), .137, ENAMEL_R)
                for q in (-1, 1):
                    bead(p, (q * .062, 0), (q * .118, 0), .013, .136, .143, GOLD)
            gem(p, s * 1.636, h, .034, .136, .1505, GLASS_R)
        # Swept bracket: a rolled scroll that starts in the lintel.
        path = [(s * (1.04 + .47 * sin(i * pi / 28)), 3.38 + .43 * (1 - cos(i * pi / 28))) for i in range(15)]
        if s < 0:
            path = path[::-1]
        rib(p, path, [(-.065, .108), (-.065, .150), (-.056, .164), (-.044, .168), (-.034, .160), (-.020, .158), (0, .170),
                      (.020, .158), (.034, .160), (.044, .168), (.056, .164), (.065, .150), (.065, .108)], GOLD)
    if not south:
        return
    arch = [(1.224 * cos(pi * i / 40), 3.38 + .958 * sin(pi * i / 40)) for i in range(41)]
    rib(p, arch, [(-.055, .018), (-.055, .078), (-.047, .092), (-.034, .096), (-.022, .086), (.022, .086), (.034, .096),
                  (.047, .092), (.055, .078), (.055, .018)], BRONZE)
    rib(p, arch, cushion(.026, .085, .1005), EDGE)
    rib(p, [(.50 * cos(pi * i / 24), 3.42 + .40 * sin(pi * i / 24)) for i in range(25)], cushion(.026, .040, .092), GOLD)
    for i in range(1, 8):
        a = pi * i / 8
        rib(p, [(.13 * cos(a), 3.42 + .11 * sin(a)), (1.19 * cos(a), 3.38 + .925 * sin(a))],
            cushion(.030, .040, .088), GOLD, scale=lambda k: 1.15 - .45 * k)
    # Half-sun boss at the springing of the rays.
    half = [(.150 * cos(pi * i / 16), 3.425 + .150 * sin(pi * i / 16)) for i in range(17)]
    moulding(p, half, [(0, .012), (0, .118), (.008, .130), (.022, .134), (.034, .122)], [NIGHT, GOLD, EDGE, GOLD])
    inner = inset(half, .034)
    moulding(p, inner, [(0, .122), (.020, .142), (.045, .152)], GLASS_T)
    flat(p, inset(inner, .045), .152, GLASS_T)


def door_leaf():
    p = Part("Leaf")
    block(p, 0, 1.46, 2.08, 2.84, .055, .101, ENAMEL_T, .006, .004)
    for y, h in ((.805, 1.12), (2.49, .658)):
        with p.at(0, y):
            path = clipped(1.84, h, .116)
            moulding(p, path, [(0, .099), (0, .112), (.007, .1205), (.017, .1215), (.026, .114), (.034, .114), (.040, .119),
                               (.046, .119), (.054, .1075)], [BRONZE, GOLD, EDGE, GOLD, NIGHT, GOLD, EDGE, GOLD])
            flat(p, inset(path, .054), .1075, ENAMEL_T.shade(.79))
    for side in (-1, 1):
        for i in range(3):
            x = side * (.34 + i * .09)
            hh = (.85 - i * .14) / 2
            bead(p, (x, .795 - hh), (x, .795 + hh), .019, .1065, .1195, GOLD)
            w = .43 if i == 1 else .33
            bead(p, (side * .54 - w / 2, 2.49 + (i - 1) * .068), (side * .54 + w / 2, 2.49 + (i - 1) * .068), .022,
                 .1065, .1205, GOLD)
    with p.at(0, .80):
        path = clipped(.41, .78, .2049)
        path = [q for k, q in enumerate(path) if k not in (3, 7)]
        moulding(p, path, [(0, .106), (0, .119), (.007, .1265), (.014, .1265), (.022, .118)], [GOLD, GOLD, EDGE, GOLD])
        flat(p, inset(path, .022), .118, NIGHT)
        stone = clipped(.128, .384, .0639)
        stone = [q for k, q in enumerate(stone) if k not in (3, 7)]
        moulding(p, inset(stone, -.012), [(0, .117), (0, .126), (.006, .130), (.014, .124)], GOLD)
        moulding(p, stone, [(0, .122), (.022, .141)], GLASS_T)
        flat(p, inset(stone, .022), .141, GLASS_T)
    block(p, 0, .135, 1.90, .126, .099, .1185, BRONZE, .006, .010, 3)
    for y in (.094, .176):
        bead(p, (-.915, y), (.915, y), .011, .1175, .1245, EDGE)
    for s in (-1, 1):
        for x in (.30, .88):
            p.bolt(s * x, .135, .1183, .013, GOLD, NIGHT, x * 5 * s)
    # Turned pull on two flanged stand-offs over an inlaid escutcheon.
    with p.at(.715, 1.026):
        path = clipped(.158, .61, .044)
        moulding(p, path, [(0, .1065), (0, .130), (.006, .1365), (.012, .1365), (.018, .131)], [BRONZE, GOLD, EDGE, GOLD])
        flat(p, inset(path, .018), .131, NIGHT)
        for v in (-.275, .275):
            p.bolt(0, v, .1305, .009, GOLD, NIGHT, v * 3)
    for y in (.828, 1.224):
        with p.at(.715, y):
            p.lathe([(.034, .130), (.034, .139), (.030, .145), (.022, .148), (.0165, .156), (.0145, .176), (.0165, .198),
                     (.021, .210), (.021, .232)], GOLD, 20, bands={2: EDGE})
    with p.at(.715, 1.026, .2325, pitch=-pi / 2):
        prof = [(0, -.255), (.009, -.2535), (.014, -.247), (.0155, -.240), (.011, -.232), (.013, -.226), (.0205, -.222),
                (.0225, -.212), (.0225, -.184), (.0205, -.176), (.0155, -.171), (.0145, -.160), (.0175, -.120),
                (.0205, -.050), (.0212, 0)]
        prof = prof + [(r, -z) for r, z in prof[-2::-1]]
        p.lathe(prof, GOLD, 20, bands={6: EDGE, 9: BRONZE, 10: BRONZE, 17: BRONZE, 18: BRONZE, 21: EDGE})
    # Destination casting: clipped frame around one still, sunk field.
    with p.at(0, 1.81):
        path = clipped(1.963, .638, .085)
        moulding(p, path, [(0, .099), (0, .132), (.008, .1435), (.018, .1455), (.027, .1455), (.033, .140), (.038, .1365)],
                 [BRONZE, BRONZE, BRONZE, EDGE, GOLD, GOLD])
        flat(p, inset(path, .038), .1365, NIGHT)
    bead(p, (-.745, 1.758), (.745, 1.758), .0105, .136, .1425, GOLD)
    for s in (-1, 1):
        gem(p, s * .865, 1.665, .017, .136, .145, EDGE, GOLD)
    return p


def crest(target):
    """Cloisonne emblem: raised glass strokes in a turned roundel."""
    p = Part(f"Crest{target}")
    top, low, ink = .1505, .138, GLASS_T

    def path(points, w=.026, closed=False):
        rib(p, points, [(-w / 2, low), (-w / 2, top - .005), (-w / 2 + .004, top), (w / 2 - .004, top), (w / 2, top - .005),
                        (w / 2, low)], ink, closed)

    def arc(c, rx, ry, a, b, w, tilt=0.0, n=None):
        n = n or max(6, int((b - a) * 7))
        whole = abs(b - a - tau) < 1e-6
        pts = []
        for i in range(n + (0 if whole else 1)):
            t = a + (b - a) * i / n
            x, y = rx * cos(t), ry * sin(t)
            pts.append((c[0] + x * cos(tilt) - y * sin(tilt), c[1] + x * sin(tilt) + y * cos(tilt)))
        path(pts, w, whole)

    def bar(x, y, w, h, r=.012, turn=0.0, tone=None):
        with p.at(x, y, turn=turn):
            p.extrude(rounded(w, h, r, 2), low, top, tone or ink, .004, 1)

    def ray(a, r0, r1, w, c=(0, 0)):
        path([(c[0] + r0 * cos(a), c[1] + r0 * sin(a)), (c[0] + r1 * cos(a), c[1] + r1 * sin(a))], w)

    with p.at(0, 2.49):
        p.lathe([(.293, .106), (.293, .128), (.288, .136), (.281, .1425), (.272, .1425), (.265, .1375), (.259, .1375),
                 (.2555, .1415), (.2485, .1415), (.245, .1385), (0, .1385)], NIGHT, 56,
                bands={0: BRONZE, 1: GOLD, 2: GOLD, 3: EDGE, 4: GOLD, 6: GOLD, 7: EDGE, 8: GOLD})
        if target == 0:
            arc((0, -.052), .145, .155, 0, pi, .031, n=18)
            path([(-.175, -.105), (.175, -.105)], .034)
            path([(-.034, .146), (.034, .146)], .034)
        elif target == 1:
            for i, h in enumerate((.13, .32, .20, .367, .156)):
                bar((i - 2) * .071, 0, .042, h)
        elif target == 2:
            arc((0, -.054), .094, .094, 0, pi, .024, n=14)
            for i in range(7):
                ray(pi * i / 6, .134, .204, .022, (0, -.054))
            path([(-.154, -.106), (.154, -.106)], .027)
        elif target == 3:
            for i in range(6):
                a = tau * i / 6
                ray(a, .012, .20, .022)
                for s in (-1, 1):
                    q = V((cos(a), sin(a)))
                    e = q * .145 + V((-q.y, q.x)) * s * .048
                    path([tuple(q * .097), tuple(e)], .017)
        elif target == 4:
            path([(-.18, 0), (-.10, -.094), (.10, -.094), (.18, 0)], .026, True)
            bar(-.04, .07, .18, .052)
            bar(-.065, .133, .048, .053, .006)
        elif target == 5:
            path([(.095, .177), (-.115, -.015), (.108, .015), (-.09, -.178)], .044)
        elif target == 6:
            for tilt in (-.61, .61):
                arc((0, 0), .204, .077, 0, tau, .018, tilt, 40)
        elif target == 7:
            for i in range(-4, 5):
                bar(i * .041, .056 * sin(i), .024, .252 - .036 * abs(i), tone=ink if i < 1 else OPAL)
        elif target == 8:
            arc((0, 0), .117, .117, 0, tau, .043, n=36)
            for i in range(8):
                ray(tau * i / 8, .132, .194, .053)
        elif target == 9:
            for row in (-1, 0, 1):
                path([((i - 12) * .014, row * .084 + sin(i * pi / 12) * .035) for i in range(25)])
        elif target == 10:
            arc((0, 0), .149, .149, 0, tau, .024, n=36)
            path([(0, .093), (0, 0), (.072, -.036)])
            for s in (-1, 1):
                path([(s * .165, 0), (s * .222, 0)], .033)
        elif target == 11:
            path([(-.101, -.161), (-.101, .155)], .027)
            for i in range(4):
                for j in range(3):
                    if (i + j) % 2 == 0:
                        bar(-.062 + i * .057, j * .057, .0565, .0565, .002)
        else:   # The smiling sun of the Confetti Works.
            sun = Ink("ffc04d", D_GLASS)
            ink = sun
            for i in range(12):
                ray(tau * i / 12, .142, .222 if i % 2 == 0 else .194, .024)
            p.lathe([(.130, .138), (.130, .147), (.125, .152), (.114, .153), (.110, .149), (.060, .1515), (0, .152)], sun, 40,
                    bands={1: Ink("ffe1a0", D_GLASS), 2: Ink("ffe1a0", D_GLASS)})
            for s in (-1, 1):
                p.dome(s * .043, .029, .150, .0145, .006, NIGHT, 14, 3)
            rib(p, [(.068 * cos(a), .062 * sin(a) + .006) for a in (-pi * (.82 - .64 * i / 14) for i in range(15))],
                cushion(.017, .149, .1565), NIGHT)
    return p


def doors():
    fresh()
    for name, width, depth, room, south in (("CasingHotel", 3.0, -.18, False, False), ("CasingTour", 3.26, -.42, True, False),
                                            ("CasingTidal", 3.56, -.42, True, False),
                                            ("CasingTourSouth", 3.26, -.42, True, True),
                                            ("CasingTidalSouth", 3.56, -.42, True, True)):
        casing(name, width, depth, room, south).build()
    door_leaf().build()
    for target in range(13):
        crest(target).build()
    export("passage_door")


# ------------------------------------------------------- Sunrise Ballroom
CRYSTAL = Ink("e4eef8", 5)
FLAME = Ink("ffe08e", GLOW)
OPALINE = Ink("ffe9bd", GLOW)
GILT = Ink("e2a552", METAL)
GILT_LIGHT = Ink("f6cf84", METAL)
GILT_DARK = Ink("9a5f2c", METAL)
WALL = Ink("a7566f")
WALL_LIGHT = Ink("cb767d")
PIER = Ink("8f4566")
ROOF = Ink("745486")
DARK_PANE = Ink("6d3659")
LIT_PANE = Ink("ffdf9e", GLOW)
TRIM_LINE = Ink("e8a06a")
UP = -pi / 2   # Pitch that stands a lathe upright: its axis becomes world Y.


def storey(p, w, d, y0, y1, ink, roof=None):
    a, b = w / 2, d / 2
    vs = [(x, y, z) for y in (y0, y1) for x, z in ((-a, b), (a, b), (a, -b), (-a, -b))]
    p.add(vs, [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)], ink)
    p.add(vs, [(4, 5, 6, 7)], roof or ink)


def fin(p, x, w, y0, y1, z, depth, ink):
    """Vertical masonry pier: front, both cheeks and its cap."""
    a = w / 2
    p.add([(x + s * a, y, z + k * depth) for y in (y0, y1) for s, k in ((-1, 0), (-1, 1), (1, 1), (1, 0))],
          [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (4, 5, 6, 7)], ink)


def tier(p, w, d, y0, y1, cols, rows, rng, cheeks=1, band=.16):
    """One setback: recessed windows between piers under a pale cornice."""
    storey(p, w, d, y0, y1 - band, WALL)
    storey(p, w + .2, d + .2, y1 - band, y1, WALL_LIGHT, ROOF)
    for yaw, wide, off, n in ((0, w, d / 2, cols), (pi / 2, d, w / 2, cheeks), (-pi / 2, d, w / 2, cheeks)):
        if not n:
            continue
        with p.at(yaw=yaw):
            pitch = wide / n
            if yaw == 0:
                for i in range(n + 1):
                    x = -wide / 2 + pitch * i
                    fin(p, max(-wide / 2 + .1, min(wide / 2 - .1, x)), .2, y0, y1 - band, off, .1, WALL_LIGHT if i in (0, n) else PIER)
            floor = (y1 - band - y0) / rows
            for i in range(n):
                for j in range(rows):
                    x, y = -wide / 2 + pitch * (i + .5), y0 + floor * (j + .54)
                    a, b = pitch * (.29 if yaw == 0 else .24), floor * .33
                    p.add([(x - a, y - b, off + .045), (x + a, y - b, off + .045), (x + a, y + b, off + .045), (x - a, y + b, off + .045)],
                          [(0, 1, 2, 3)], LIT_PANE if rng.random() < .36 else DARK_PANE)


def mast(p, y0, y1, r, ink=TRIM_LINE, tip=.02):
    with p.at(0, y0, 0, pitch=UP):
        p.lathe([(r, 0), (r * .55, (y1 - y0) * .4), (tip, y1 - y0)], ink, 6)


def tower_spire(p, rng):
    for w, d, y0, y1, cols, rows in ((4.0, 3.2, 0, 7.4, 6, 9), (3.2, 2.6, 7.4, 9.6, 5, 3),
                                     (2.4, 2.0, 9.6, 11.1, 3, 1), (1.5, 1.4, 11.1, 12.1, 1, 1)):
        tier(p, w, d, y0, y1, cols, rows, rng)
    mast(p, 12.1, 15, .34)


def tower_crown(p, rng):
    """Nested sunburst arches over a slim shaft."""
    tier(p, 3.3, 3.0, 0, 7.6, 4, 7, rng)
    tier(p, 2.7, 2.5, 7.6, 9.4, 3, 1, rng)
    for k in range(4):
        r, top = 1.22 - .24 * k, 10.0 + .92 * k
        arch = [(r, 9.4), (r, top)] + [(r * cos(pi * i / 8), top + r * 1.15 * sin(pi * i / 8)) for i in range(1, 8)] + [(-r, top), (-r, 9.4)]
        depth = 1.12 - .22 * k
        p.extrude(arch, -depth, depth, WALL_LIGHT if k % 2 == 0 else TRIM_LINE)
        for i in range(5):
            a = pi * (i + .5) / 5
            c, s = cos(a), sin(a)
            q, t = r * .92, r * .11
            p.add([(c * q, top + s * q * 1.15, depth + .03), (c * q * .72 - s * t, top + s * q * .8 + c * t, depth + .03),
                   (c * q * .72 + s * t, top + s * q * .8 - c * t, depth + .03)], [(0, 1, 2)], LIT_PANE)
    mast(p, 13.2, 16, .24)


def tower_slab(p, rng):
    """Stepped shoulders either side of a tall central shaft."""
    tier(p, 5.0, 2.2, 0, 6.2, 6, 5, rng)
    tier(p, 3.8, 2.7, 0, 9.0, 4, 8, rng)
    tier(p, 2.3, 3.2, 0, 12, 3, 11, rng, 2)
    storey(p, 1.5, 1.8, 12, 12.5, WALL_LIGHT, ROOF)


def tower_dome(p, rng):
    tier(p, 3.9, 3.4, 0, 5.4, 5, 5, rng)
    with p.at(0, 5.4, 0, pitch=UP):
        p.lathe([(1.5, 0), (1.5, 2.3)], WALL, 8, pi / 8)
        p.lathe([(1.62, 2.3), (1.62, 2.55), (1.4, 2.55), (1.32, 3.1), (1.02, 3.65), (.55, 4.0), (.3, 4.1)], ROOF, 12,
                bands={0: WALL_LIGHT, 1: WALL_LIGHT})
        p.lathe([(.26, 4.05), (.26, 4.75), (.38, 4.75), (0, 5.3)], TRIM_LINE, 8, bands={0: LIT_PANE})
    for i in range(3):
        with p.at(0, 5.4, 0, yaw=(i - 1) * pi / 4):
            z = 1.5 * cos(pi / 8) + .04
            arch = [(.28, .35), (.28, 1.6), (.2, 1.82), (0, 1.92), (-.2, 1.82), (-.28, 1.6), (-.28, .35)]
            flat(p, arch, z, LIT_PANE if i != 2 else DARK_PANE)
    mast(p, 10.6, 11.8, .09)


def tower_pyramid(p, rng):
    tier(p, 3.4, 3.2, 0, 7.6, 4, 7, rng)
    tier(p, 2.7, 2.6, 7.6, 8.6, 3, 1, rng)
    for x, z in ((-1.45, 1.35), (1.45, 1.35)):
        with p.at(x, 7.6, z, pitch=UP):
            p.lathe([(.2, 0), (.2, .7), (0, 1.35)], WALL_LIGHT, 6)
    a, b = 1.28, .22
    p.add([(x * r, y, z * r) for r, y in ((a, 8.6), (b, 11)) for x, z in ((-1, 1), (1, 1), (1, -1), (-1, -1))],
          [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)], ROOF)
    storey(p, .56, .56, 11, 11.5, LIT_PANE, TRIM_LINE)
    mast(p, 11.5, 12.6, .3)


def tower_terrace(p, rng):
    """Low waterfront block with a roof tank; fills the gaps between towers."""
    tier(p, 5.6, 3.0, 0, 2.7, 7, 2, rng)
    tier(p, 3.9, 2.4, 2.7, 3.7, 5, 1, rng)
    with p.at(1.1, 3.7, 0, pitch=UP):
        p.lathe([(.42, .0), (.42, .75), (.5, .75), (0, 1.15)], ROOF, 8, bands={0: PIER})
    with p.at(-1.0):
        mast(p, 3.7, 5.2, .07, PIER)


def skyline():
    from random import Random
    fresh()
    rng = Random(29)
    for name, make in (("Spire", tower_spire), ("Crown", tower_crown), ("Slab", tower_slab),
                       ("Dome", tower_dome), ("Pyramid", tower_pyramid), ("Terrace", tower_terrace)):
        p = Part(name)
        make(p, rng)
        p.build()
    p = Part("Quay")
    storey(p, 60, 9, 0, .5, PIER, ROOF)
    storey(p, 60.1, 9.1, .42, .56, WALL_LIGHT, ROOF)
    p.build()
    export("skyline")


def prism(p, r, h, ink, n=6):
    """Cut drop hanging from the origin, axis along Z."""
    p.lathe([(0, -h), (r * .55, -h * .9), (r, -h * .66), (r * .42, -h * .12), (0, 0)], ink, n)


def strand(p, a, b, sag, count, r, ink):
    """Bead chain between two points, hanging in local Z."""
    for i in range(count):
        t = (i + .5) / count
        q = V(a).lerp(V(b), t)
        with p.at(q.x, q.y, q.z - sag * 4 * t * (1 - t)):
            k = r * (1.3 if i == count // 2 else 1)
            p.lathe([(0, -k), (k, 0), (0, k)], ink, 4)
    line = [V(a).lerp(V(b), i / 8) - V((0, 0, sag * 4 * (i / 8) * (1 - i / 8))) for i in range(9)]
    p.tube(line, r * .22, GILT_LIGHT, 3)


def gallery_rail(p, r, z, w, h, n):
    """Rolled brass hoop with a pierced-looking dark channel between two beads."""
    p.lathe([(r + w * .3, z - h / 2), (r + w / 2, z - h / 2), (r + w * .62, z - h * .36), (r + w * .5, z - h * .22),
             (r + w * .28, z - h * .18), (r + w * .28, z + h * .18), (r + w * .5, z + h * .22), (r + w * .62, z + h * .36),
             (r + w / 2, z + h / 2), (r - w / 2, z + h / 2), (r - w / 2, z - h / 2), (r + w * .3, z - h / 2)],
            GILT, n, bands={4: GILT_DARK, 2: GILT_LIGHT, 7: GILT_LIGHT})


def chandelier(name, top, seat, rings, foot, arms, drops, s, rose, crown):
    """Two hoops, scrolled candle arms, prism fringes and bead swags. Heights in room metres."""
    p = Part(name)
    (r1, y1), (r2, y2) = rings
    with p.at(pitch=UP):
        # Ceiling rose, stem and turned knops.
        p.lathe([(rose * .2, top - .34 * s), (rose * .34, top - .22 * s), (rose * .52, top - .17 * s), (rose * .6, top - .10 * s),
                 (rose * .86, top - .08 * s), (rose, top - .03 * s), (rose, seat)], GILT, 24, bands={1: GILT_DARK, 4: GILT_LIGHT})
        hub = y1 - .30 * s
        p.lathe([(.032 * s, hub), (.032 * s, top - .3 * s)], GILT, 8)
        for y, r in ((crown + .32 * s, .085 * s), (crown + (top - crown) * .55, .07 * s)):
            p.lathe([(.03 * s, y - .09 * s), (r * .7, y - .06 * s), (r, y), (r * .7, y + .06 * s), (.03 * s, y + .09 * s)], GILT_LIGHT, 12)
        # Small crown from which the swags fall.
        rc = r1 * .20
        gallery_rail(p, rc, crown, .05 * s, .09 * s, 20)
        p.lathe([(.03 * s, crown - .02 * s), (rc, crown - .02 * s), (rc, crown + .02 * s), (.03 * s, crown + .05 * s)], GILT, 20)
        for i in range(10):
            with p.at(rc * cos(tau * i / 10), rc * sin(tau * i / 10), crown - .04 * s):
                prism(p, .03 * s, .19 * s, CRYSTAL)
        # Baluster hub, bowl and finial.
        p.lathe([(.05 * s, y2 - .10 * s), (.15 * s, y2 - .02 * s), (.19 * s, y2 + .08 * s), (.10 * s, y2 + .18 * s), (.07 * s, hub - .1 * s),
                 (.13 * s, hub - .03 * s), (.17 * s, hub + .04 * s), (.10 * s, hub + .12 * s), (.05 * s, hub + .22 * s), (.032 * s, hub + .3 * s)],
                GILT, 16, bands={1: GILT_LIGHT, 5: GILT_LIGHT, 2: GILT_DARK})
        gallery_rail(p, r1, y1, .11 * s, .15 * s, 48)
        gallery_rail(p, r2, y2, .10 * s, .12 * s, 36)
        for i in range(arms):
            with p.at(turn=tau * i / arms):
                # Two opposed scrolls carry each hoop and its candle.
                path = [(.14 * s, 0, hub + .02 * s)]
                for t in range(1, 11):
                    u = t / 10
                    path.append((.14 * s + (r1 - .19 * s) * u, 0, hub + .02 * s + .30 * s * u - .30 * s * sin(pi * u * 1.0) * (1 - .35 * u)))
                p.tube(path, [.030 * s] * 4 + [.026 * s] * 7, GILT, 6)
                curl = [(r1 * .60 + (.13 - .010 * t) * s * cos(-pi / 2 + t * .72), 0, hub + .10 * s + (.13 - .010 * t) * s * sin(-pi / 2 + t * .72))
                        for t in range(9)]
                p.tube(curl, [.022 * s - .0014 * s * t for t in range(9)], GILT_LIGHT, 5)
                p.tube([(.09 * s, 0, y2 + .15 * s), (r2 * .55, 0, y2 + .10 * s), (r2 - .03 * s, 0, y2)], .018 * s, GILT, 5)
                with p.at(r1, 0, y1 + .07 * s):
                    p.lathe([(.025 * s, 0), (.04 * s, .05 * s), (.13 * s, .075 * s), (.135 * s, .09 * s), (.05 * s, .10 * s), (.06 * s, .19 * s),
                             (.045 * s, .20 * s)], GILT, 12, bands={1: GILT_LIGHT, 4: GILT_DARK})
                    p.lathe([(.034 * s, .19 * s), (.034 * s, .40 * s), (0, .41 * s)], Ink("e9cfa4", ENAMEL), 8)
                    p.lathe([(.012 * s, .405 * s), (.036 * s, .455 * s), (.026 * s, .51 * s), (0, .59 * s)], FLAME, 8)
                    for k in range(4):
                        with p.at(.12 * s * cos(tau * (k + .5) / 4), .12 * s * sin(tau * (k + .5) / 4), .075 * s):
                            prism(p, .016 * s, .09 * s, CRYSTAL, 5)
                # Swag from the crown to the hoop.
                strand(p, (rc, 0, crown - .03 * s), (r1 - .05 * s, 0, y1 + .08 * s), .20 * s, 18, .030 * s, CRYSTAL)
        for r, y, n, big in ((r1 + .012 * s, y1 - .075 * s, drops, .32 * s), (r2 + .012 * s, y2 - .06 * s, round(drops * .66), .28 * s)):
            for i in range(n):
                a = tau * (i + .5) / n
                with p.at(r * cos(a), r * sin(a), y, turn=a):
                    p.lathe([(0, -.05 * s), (.016 * s, -.025 * s), (0, 0)], GILT_LIGHT, 5)
                    with p.at(z=-.05 * s):
                        prism(p, .052 * s, big if i % 2 else big * .72, CRYSTAL)
        # Basket of bead chains gathered into the cut-glass finial.
        n = round(drops * .5)
        for i in range(n):
            a = tau * i / n
            c, s_ = cos(a), sin(a)
            strand(p, (r2 * .93 * c, r2 * .93 * s_, y2 - .06 * s), (.09 * s * c, .09 * s * s_, foot + .30 * s), .10 * s, 11, .031 * s, CRYSTAL)
        p.lathe([(.03 * s, foot + .22 * s), (.10 * s, foot + .27 * s), (.11 * s, foot + .32 * s), (.05 * s, foot + .36 * s), (.045 * s, y2)],
                GILT, 14, bands={1: GILT_LIGHT})
        p.lathe([(0, foot), (.05 * s, foot + .03 * s), (.105 * s, foot + .11 * s), (.09 * s, foot + .18 * s), (.03 * s, foot + .24 * s)], CRYSTAL, 8)
    return p.build(angle=28)


def chandeliers():
    fresh()
    # The rose is a drum deep enough to swallow the vault rib and its lamp strip.
    chandelier("Ballroom", 11.16, 11.34, ((1.52, 7.08), (.89, 6.40)), 5.55, 8, 40, 1.0, .46, 8.35)
    chandelier("Gallery", 7.224, 7.226, ((.66, 5.73), (.42, 5.42)), 4.94, 6, 22, .52, .085, 6.36)
    export("chandelier")


def sunburst(p, y, z):
    """Stepped rays rising from one bar, all seated on a dark lacquer fan."""
    count = 13
    tips = []
    for i in range(count):
        a = pi * (i + .5) / count
        r = (.96 if i % 2 == 0 else .74) + .26 * abs(cos(a)) ** 2
        tips.append((a, r))
    fan = []
    for a, r in tips:
        fan += [(r * .93 * cos(a - .075), r * .93 * sin(a - .075)), (r * .985 * cos(a), r * .985 * sin(a)),
                (r * .93 * cos(a + .075), r * .93 * sin(a + .075)), (.60 * cos(a + pi / count / 2), .60 * sin(a + pi / count / 2))]
    fan = [(1.16, 0)] + fan[:-1] + [(-1.16, 0)]
    with p.at(0, y, z):
        n = len(fan)
        p.add([(x, v, 0) for x, v in fan] + [(x, v, .028) for x, v in fan] + [(0, 0, .028)],
              [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], GILT)
        p.add([(x, v, .028) for x, v in fan] + [(0, 0, .028)], [(i, i + 1, n) for i in range(n - 1)], Ink("3a1a30"))
        for i, (a, r) in enumerate(tips):
            c, s = cos(a), sin(a)
            # Ridge blade: two sloping cheeks that widen to a chiselled tip.
            rows = ((.25, .020, .040), (r * .86, .054, .066), (r * .96, 0, .032))
            vs = []
            for q, w, h in rows:
                vs += [(c * q + s * w, s * q - c * w, .028), (c * q, s * q, h), (c * q - s * w, s * q + c * w, .028)]
            p.add(vs, [(0, 3, 4, 1), (1, 4, 5, 2), (3, 6, 7, 4), (4, 7, 8, 5)], GILT if i % 2 else GILT_LIGHT)
            if i % 2:
                p.dome(c * (r + .055), s * (r + .055), 0, .036, .05, GILT_LIGHT, 10, 2)
        half = [(cos(pi * i / 20), sin(pi * i / 20)) for i in range(21)]
        for r, z0, z1, ink in ((.33, .02, .062, GILT), (.27, .062, .078, GILT_DARK), (.235, .078, .10, OPALINE)):
            p.extrude([(x * r, v * r) for x, v in half], z0, z1, ink, .012, 2)
        for i in range(1, 6):
            a = pi * i / 6
            bead(p, (.05 * cos(a), .05 * sin(a) + .01), (.215 * cos(a), .215 * sin(a)), .012, .098, .108, GILT)
    # The bar ties hub, rays and wall together.
    p.plate(0, y - .02, 2.40, .075, z, z + .075, .02, GILT, .018)
    p.plate(0, y - .078, 1.70, .05, z, z + .055, .015, GILT_DARK, .012)
    p.plate(0, y - .125, 1.05, .05, z, z + .045, .015, GILT, .012)
    for side in (-1, 1):
        p.dome(side * 1.20, y - .02, z, .062, .10, GILT_LIGHT, 14, 4)
    p.dome(0, y, z + .10, .05, .035, GILT_LIGHT, 12, 3)


def egg(p, x, y, a, b, z0, z1, ink, n=10):
    """Low oval boss of a carved run."""
    vs = [(x + a * k * cos(tau * i / n), y + b * k * sin(tau * i / n), z0 + (z1 - z0) * h)
          for k, h in ((1, 0), (.82, .58), (.45, .9)) for i in range(n)] + [(x, y, z1)]
    p.add(vs, [(q * n + i, q * n + (i + 1) % n, (q + 1) * n + (i + 1) % n, (q + 1) * n + i) for q in (0, 1) for i in range(n)]
          + [(2 * n + i, 2 * n + (i + 1) % n, 3 * n) for i in range(n)], ink)


def carved_frame(p, y):
    """Square gilt frame. Its lip covers the canvas edge by a few millimetres."""
    lip = 1.0975
    outer = 1.375
    square = [(outer, -outer), (outer, outer), (-outer, outer), (-outer, -outer)]
    ground, ivory = Ink("44203a", ENAMEL), Ink("f2dfb8", ENAMEL)
    with p.at(0, y):
        section = [(0, .080), (0, .205), (.010, .222), (.030, .228), (.044, .218), (.050, .198), (.062, .196),
                   (.066, .212), (.078, .240), (.104, .262), (.130, .262), (.152, .244), (.160, .224),
                   (.166, .222), (.200, .222), (.206, .232), (.222, .246), (.236, .246), (.244, .236),
                   (.2475, .234), (.262, .284), (.272, .288), (outer - lip, .278), (outer - lip, .262)]
        inks = [GILT_DARK, GILT, GILT_LIGHT, GILT, GILT_DARK, GILT_DARK, GILT, GILT, GILT, GILT_LIGHT, GILT, GILT, GILT_DARK, ground,
                GILT, GILT, GILT_LIGHT, GILT, GILT_DARK, ivory, GILT_LIGHT, GILT, GILT_DARK]
        moulding(p, square, section, inks)
        # Egg and dart runs along the high roll, beads along the inner fillet.
        mid = outer - .117
        for side in range(4):
            with p.at(turn=side * pi / 2):
                for i in range(-9, 10):
                    x = i * .118
                    if abs(x) > 1.07:
                        continue
                    egg(p, x, mid, .042, .024, .256, .284, GILT_LIGHT)
                    p.dome(x + .059, mid, .258, .010, .012, GILT, 6, 2)
                for i in range(-13, 14):
                    p.dome(i * .083, outer - .183, .221, .012, .010, GILT_LIGHT, 6, 2)
                # Corner shell: a fan of five gadroons from a round boss.
                with p.at(outer - .150, outer - .150, .0, turn=pi / 4):
                    p.extrude([(q * cos(t), q * sin(t)) for q, t in [(.20, -pi / 2 + pi * i / 12) for i in range(13)]] + [(-.13, .15), (-.13, -.15)],
                              .20, .268, GILT, .014, 2)
                    for i in range(5):
                        t = (i - 2) * .56
                        bead(p, (.035 * cos(t), .035 * sin(t)), (.178 * cos(t), .178 * sin(t)), .060, .266, .292, GILT_LIGHT)
                    p.dome(-.02, 0, .266, .052, .030, GILT, 14, 3)
        # Centre cartouche on the top rail.
        with p.at(0, outer - .110):
            p.extrude(clipped(.44, .150, .055), .20, .272, GILT, .014, 2)
            p.extrude(clipped(.36, .092, .036), .270, .280, ground, .004, 1)
            gem(p, 0, 0, .030, .279, .300, OPALINE, GILT_LIGHT)
            for s in (-1, 1):
                bead(p, (s * .065, 0), (s * .145, 0), .014, .279, .288, GILT_LIGHT)


def picture_lamp(p, y):
    for side in (-1, 1):
        x = side * .43
        with p.at(x, y, .080):
            p.lathe([(.062, 0), (.062, .012), (.050, .022), (.030, .028), (.022, .045), (0, .045)], GILT, 18, bands={2: GILT_LIGHT})
        path = [(x, y, .11), (x, y + .012, .19), (x, y + .055, .27), (x, y + .085, .34), (x, y + .07, .41), (x, y + .02, .437)]
        p.tube(path, .0165, GILT, 8, up=(1, 0, 0))
        p.ball((x, y + .012, .435), .034, GILT_LIGHT, 12, 6)
    # Half-round reeded shade, closed ends and an opal tube under it.
    n, r = 14, .092
    arc_ = [(r * cos(-.25 + (pi + .5) * i / n), r * sin(-.25 + (pi + .5) * i / n)) for i in range(n + 1)]
    inner = [(a * .90, b * .90) for a, b in reversed(arc_)]
    with p.at(-.70, y - .055, .437, yaw=pi / 2):
        p.extrude(arc_ + inner, 0, 1.40, GILT)
        for x in (0, .05, 1.35, 1.40):
            band = [(a * 1.07, b * 1.07) for a, b in arc_] + [(a * .88, b * .88) for a, b in reversed(arc_)]
            p.extrude(band, x - .012, x + .012, GILT_LIGHT, .003, 1, back=True)
        for x, s in ((0, -1), (1.40, 1)):
            p.extrude(arc_, x - .006, x + .006, GILT)
            with p.at(0, .01, x, yaw=0 if s > 0 else pi):
                p.dome(0, 0, .010, .040, .042, GILT_LIGHT, 14, 3)
    p.tube([(-.67, y - .070, .437), (.67, y - .070, .437)], .052, OPALINE, 12)
    # The bay's title plate, where the plain one was.
    p.plate(0, .501, .72, .19, .080, .160, .03, GILT, .016)


def sconce():
    """Fluted opal tube in a stepped brass bracket. Origin on the wall, centre height."""
    p = Part("Sconce")
    p.extrude(clipped(.27, 1.72, .07), 0, .050, GILT, .014, 2)
    p.extrude(clipped(.215, 1.66, .055), .049, .056, Ink("44203a", ENAMEL), .003, 1)
    with p.at(0, -.60, .100, pitch=UP):
        n = 20
        section = [(.058 if i % 2 else .049) for i in range(n)]
        vs = [(q * cos(tau * i / n), q * sin(tau * i / n), z) for z in (0, 1.20) for i, q in enumerate(section)]
        p.add(vs, [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], OPALINE)
    for s in (-1, 1):
        with p.at(0, s * .60, .100, pitch=UP * s):
            p.lathe([(.064, -.045), (.072, -.035), (.072, .0), (.060, .012), (.060, .040), (.046, .052), (.046, .080),
                     (.030, .092), (.022, .120), (.030, .138), (.018, .160), (0, .172)], GILT, 18,
                    bands={1: GILT_LIGHT, 3: GILT_DARK, 5: GILT_LIGHT, 7: GILT_LIGHT})
        p.plate(0, s * .605, .07, .09, .05, .10, .02, GILT, .006)
        for i in range(-1, 2):
            bead(p, (i * .055, s * (.745 - .02 * abs(i))), (i * .055, s * (.80 - .02 * abs(i))), .024, .055, .068, GILT_LIGHT)
    p.build()


def wall():
    fresh()
    p = Part("Bay")
    carved_frame(p, 2.05)
    picture_lamp(p, 3.64)
    sunburst(p, 4.28, .080)
    p.build()
    sconce()
    export("gallery_wall")


JOBS = {"kit": kit, "prizes": prizes, "doors": doors, "skyline": skyline, "chandelier": chandeliers, "wall": wall}

if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else JOBS
    for job in names:
        JOBS[job]()
