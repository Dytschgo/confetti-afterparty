"""Blender 5.3 --background --python scripts/blender/minigame_ocean_island.py [-- render]
All dimensions are in the trial's local metres, +Y up and bow towards -Z.
The GLB is a small assembled diorama. Its rigid parts keep their own pivots.
"""
import random
import sys
from math import cos, sin, pi, tau, sqrt
from pathlib import Path

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_winter_ocean_tidal import Kit, V, UP, X, Z, point, finish, reset

OUT = Path(__file__).resolve().parents[2] / "assets/props/minigames/ocean_island.glb"
rng = random.Random(3703)
random_range = rng.uniform
ORIGIN = V((0, 0, 0))
SIDES = (-1, 1)
INK, IRON, BLUE, GLINT = "11283f", "304b60", "126984", "72dfe3"
IVORY, CHALK, RED, OXIDE = "ffebc4", "fff9e7", "eb4035", "a3282c"
TEAL, GOLD, WOOD, PINE = "00ac90", "ffb635", "a55637", "247567"
BRASS, LIGHT, GLASS, RAY = "Brass", "Light", "Glass", "Ray"
ROCK = ["334c64", "495d72", "627689", "7c8b97", "94a19c"]
MOSS = ["3e9165", "75ae58", "a5c751"]
MATERIALS = {}


def radial(a):
    return X * sin(a) + Z * cos(a)


class Part(Kit):
    """Batch enamel colours in one sRGB corner attribute per rigid part."""
    def emit(self, name, at=ORIGIN):
        slots = []
        colours = []
        for i, tint in enumerate(self.m):
            key = tint if tint in MATERIALS else "Enamel"
            if key not in slots:
                slots.append(key)
            self.m[i] = slots.index(key)
            colours.append(bytes.fromhex(tint if key == "Enamel" else "ffffff"))
        self.mats = [MATERIALS[key] for key in slots]
        obj = self.build(name)
        obj.location = point(at)
        mesh = obj.data
        assert len(mesh.polygons) == len(colours)
        if "Enamel" in slots:
            attr = mesh.color_attributes.new(name="Paint", type="BYTE_COLOR", domain="CORNER")
            attr.data.foreach_set("color_srgb", [v / 255 for rgb, face in zip(colours, self.f)
                                                 for _ in face for v in (*rgb, 255)])
        mesh.calc_loop_triangles()
        print(name, len(mesh.loop_triangles), "triangles", slots)
        return obj

    def turn(self, p, profile, tint, n=32, axis=UP):
        self.lathe(p, profile, tint, n, axis, cap0=True, cap1=True)

    def trim(self, p, r, wire, tint, axis=UP, n=32):
        self.torus(p, r, wire, tint, axis, n, 6)


def materials():
    paint = finish("Salt enamel", "ffffff", .045, .52)
    nodes = paint.node_tree.nodes
    colour = nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "Paint"
    paint.node_tree.links.new(colour.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    MATERIALS.update(Enamel=paint, Brass=finish("Brushed brass", "ffc15b", .58, .28),
                     Light=finish("Lamp oil", "ffe182", .06, .19, 2.4),
                     Glass=finish("Sea glass", "9dedff", .12, .14, 0, .17, True),
                     Ray=finish("Light shaft", "ffe395", 0, .6, .55, .13, True))


def crag(k, p, w, d, h, n=7, moss=False):
    """Fractured columns with a wet foot, slanted shoulder and broken crown."""
    a = random_range(0, tau)
    rim = [(radial(a + tau*(i + random_range(-.17, .17))/n) * random_range(.86, 1.11))
           for i in range(n)]
    tilt = V((random_range(-.19, .19)*w, 0, random_range(-.17, .17)*d))
    last = None
    tone = rng.randrange(1, 3)
    for t, r, tint in [(0, 1, 0), (.24, .96, 0), (.32, .94, 1), (.83, .81, tone),
                       (1, .60, tone+1)]:
        row = [p + tilt*t + V((v.x*w*r, h*(t + .055*v.x + .065*v.z), v.z*d*r)) for v in rim]
        if last:
            for i in range(n):
                col = ROCK[min(4, tint + rng.choice([0, 0, 0, 1]))]
                k.poly([last[i], last[i-1], row[i-1], row[i]], [(0, 3, 2), (0, 2, 1)], col, False)
        last = row
    k.poly(row, [tuple(range(n))], rng.choice(MOSS) if moss else ROCK[tone+1], False)
    if moss:
        k.ellipsoid(p + tilt + UP*h, (.64*w, .085*h, .63*d), rng.choice(MOSS), 8, 4, smooth=False)


def coast():
    k = Part()
    # Continuous crown beneath the perimeter of individually cut basalt blocks.
    rim = [radial(tau*i/44)*random_range(.95, 1.04) for i in range(44)]
    k.rings([[V((v.x*8.35*r, y, v.z*7.5*r)) for v in rim]
             for r, y in [(1, -1), (.91, 2.64), (.87, 2.84)]], ROCK[1], False, cap0=True, cap1=True)
    k.rings([[V((v.x*8.35*r, y, v.z*7.5*r)) for v in rim]
             for r, y in [(.89, 2.70), (.85, 3)]], MOSS[1], False, cap0=True, cap1=True)
    for i in range(40):
        v = radial(i*tau/40)
        p = V((v.x*7.42, -.85, v.z*6.76))
        if p.z > 4 and -3.55 < p.x < -.37:
            continue
        crag(k, p, random_range(1.03, 1.55), 1.20, random_range(3.1, 4.23), moss=True)
        for j in range(2):
            q = p + v*(1.08+j*.85) + X*random_range(-.59, .59)
            crag(k, q, random_range(.61, 1.40), .93, random_range(1.31, 2.73)-j*.55)
        if i % 3 == 0:
            crag(k, p + v*3.3, .72, .76, 1.45, 5)
    # Gorse, wildflowers and bent coastal pines silhouette the two headlands.
    for i in range(58):
        a = random_range(0, tau)
        p = V((6.38*sin(a), 3, 5.76*cos(a)))
        if p.z > 0 and -3.37 < p.x < -.6:
            continue
        k.ellipsoid(p, (.55, random_range(.23, .46), .40), rng.choice(MOSS), 7, 4, smooth=False)
        for j in range(3):
            q = p + V((random_range(-.3, .3), .24, .28))
            k.ellipsoid(q, (.075, .067, .071), GOLD if j else CHALK, 5, 3)
    for x, z, h in [(-5.2, .32, 2.7), (-4, -1, 3.05), (-5.7, 1.6, 1.55), (5.37, -1.7, 2.42)]:
        p = V((x, 3, z))
        q = p + V((-.39, h*.66, .1))
        k.tube([p, p+UP*.71, q], [.21, .16, .1], WOOD, 7)
        for i in range(5):
            tip = q + V((.45*(i-2)-.27, h*(.31-.05*abs(i-2)), .37*cos(i*2.4)))
            k.tube([q, tip], [.09, .04], WOOD, 5)
            k.ellipsoid(tip, (.78, .34, .74), PINE if i % 2 else MOSS[0], 8, 5, smooth=False)
    for i in range(9):
        t = i / 8
        p = V((-1.94 + 1.87*t - .26*sin(t*pi), 3.012, 6.10 - 3.62*t))
        k.ellipsoid(p, (.60, .042, .232), "d8bf8f" if i%3 else "e7d2ab", 8, 4, smooth=False)
    for i in range(6):
        k.ellipsoid((.64+i*.585, 3.017, 2.55+.39*sin(i*pi/5)), (.26, .043, .38),
                    "e1c698", 7, 4, smooth=False)
    k.emit("SeaCliffs")
    k = Part()
    for x, z, h in [(0, 0, 3.15), (-1.1, .6, 1.96), (1.16, -.2, 2.36), (.93, 1.24, 1.2),
                    (-1.8, -.47, 1.4), (.24, -1.4, 1.23)]:
        crag(k, V((x, -.72, z)), 1.11, .98, h, 6, h > 3)
    assert max(v.length for v in k.v) < 3.6
    k.emit("Skerries", (-10.7, 0, 5))


def arch():
    k = Part()
    for s in SIDES:
        for x, h, z in [(7.74, 5.05, 0), (9.3, 4.53, .45), (10.8, 2.5, -.67), (11.3, 1.72, 1)]:
            crag(k, V((x*s, -1, z)), 1.57, 1.41, h, 8, True)
    # A continuous stone vault. The throat remains open above the tracking camera.
    rows = []
    for i in range(25):
        a = pi*i/24
        x, y = cos(a), sin(a)
        r = random_range(8.27, 8.94)
        p = V((6.04*x, 2.64+5.0*y, 0))
        q = V((r*x, 2.64+(r-.59)*y, 0))
        rows.append([p-Z*1.08, p+Z*1.08, p.lerp(q, .22)+Z*1.42, q+Z*1.27,
                     q+UP*.20+Z*.94, q+UP*.20-Z*1.01, q-Z*1.4])
        if i:
            for j in range(7):
                tint = [ROCK[2], ROCK[0], ROCK[1], rng.choice(ROCK[1:4]), MOSS[0], MOSS[1], ROCK[2]][j]
                k.poly([rows[-2][j-1], rows[-1][j-1], rows[-1][j], rows[-2][j]],
                       [(3, 2, 1, 0)], tint, False)
        if i % 2:
            k.ellipsoid(q + Z*.82, (.84, .48, .73), rng.choice(MOSS), 8, 4, smooth=False)
            crag(k, p.lerp(q, .32)+Z*1.21, .53, .38, .84, 5)
    assert all(abs(p.x) > 5.58 or p.y > 3.83 for p in k.v)
    k.emit("SeaArch", (0, 0, -15))


def cottage():
    k = Part()
    k.box((0, .89, 0), (3.24, 1.8, 2.68), IVORY)
    k.box((0, .13, 0), (3.39, .26, 2.81), ROCK[2])
    k.slab([(-1.62, 1.78), (1.62, 1.78), (0, 2.63)], ORIGIN, X, UP, 2.68, IVORY)
    for s in SIDES:
        a, b = UP*2.67, V((1.89*s, 1.68, 0))
        k.bar(a, b, 3.17, .12, OXIDE)
        for i in range(19):
            off = Z*(i-9)*.17 + UP*.054
            k.tube([a+off, b+off], .075, RED, 7)
        k.bar(a+Z*1.59, b+Z*1.59, .10, .17, CHALK)
        p = V((s*1.04, 1.02, 1.36))
        k.box(p, (.63, .85, .09), CHALK)
        k.box(p+Z*.055, (.5, .72, .04), BLUE)
        for v in SIDES:
            k.box(p+X*v*.40, (.17, .83, .12), TEAL)
        k.box(p+Z*.09, (.044, .76, .04), CHALK)
        k.box(p+Z*.09, (.5, .04, .04), CHALK)
        k.box(p-UP*.44, (.78, .08, .21), WOOD)
    k.box((0, .73, 1.39), (.83, 1.49, .16), BLUE)
    k.box((0, .09, 1.64), (1.04, .18, .42), ROCK[3])
    k.cyl((0, 1.14, 1.48), .174, .055, LIGHT, Z)
    k.trim(V((0, 1.14, 1.515)), .174, .025, BRASS, Z, 16)
    k.box((1.05, 2.39, -.71), (.40, 1.1, .44), IVORY)
    k.box((1.05, 2.98, -.71), (.50, .14, .54), OXIDE)
    k.emit("KeepersHouse", (3.68, 3, .5))


def pier():
    k = Part()
    for s in SIDES:
        k.box((s*.84, .69, -4.02), (.19, .25, 8.34), WOOD)
        for z in (-5.13, -6.25, -7.48):
            k.cyl((s*.84, -.17, z), .16, 1.78, IRON, seg=10)
        k.bar((s*1.06, .66, -5.06), (s*1.06, 2.63, -8.13), .12, .20, WOOD)
        for i in (0, 4, 8, 11):
            k.cyl((s*1.04, 1.30+i*.175, -5.05-i*.275), .061, .94, WOOD, seg=8)
        k.tube([(s*1.04, 1.77, -5.05), (s*1.04, 3.695, -8.075)], .06, IVORY, 8)
        for i in range(4):
            p = V((s*1.08, 0, -.22-i*1.77))
            k.cyl(p+UP*.29, .137, 2.04, IRON, seg=10)
            k.cyl(p+UP*1.30, .163, .15, IVORY, seg=10)
            for y in [.84, .92, 1]:
                k.trim(p+UP*y, .14, .033, GOLD, n=10)
            if i and (s < 0 or i > 1):
                k.tube([p+UP*1.15, p+UP*1.01+Z*.88, p+UP*1.15+Z*1.77], .033, IVORY, 6)
    for i in range(15):
        p = V((0, .831, -i*.337))
        k.box(p, (2.13, .13, .32), ["d89257", "ca8248", "e5a46a"][i%3])
        for s in SIDES:
            k.cyl(p+X*.82*s+UP*.068, .026, .013, INK, seg=6)
    for i in range(12):
        h = .90+(i+1)*.175
        k.box((0, (h+.45)*.5, -5.057-.275*i), (2.09, h-.45, .274), WOOD)
        k.box((0, h-.042, -5.05-.275*i), (2.16, .087, .29), "e9a25f")
    # Bridge the irregular lip of the cliff to the highest tread.
    for j in range(5):
        k.box((0, 2.921, -8.378-.30*j), (2.15, .15, .292), "cf864c" if j%2 else "e9a25f")
    for s in SIDES:
        k.box((s*.84, 2.74, -8.97), (.19, .23, 1.82), WOOD)
        k.cyl((s*.84, 1.06, -8.41), .14, 3.53, IRON, seg=10)
    k.cyl((.81, 2.49, -1.2), .052, 3.22, BRASS)
    k.ellipsoid((.81, 4.12, -1.2), (.10, .10, .10), BRASS)
    k.emit("LandingPier", (-1.94, 0, 15.6))


def lighthouse():
    k = Part()
    k.turn(ORIGIN, [(1.93, -.08), (1.93, .21), (1.81, .29), (1.8, .50), (1.57, .64)], ROCK[1], 48)
    k.trim(UP*.54, 1.66, .067, IVORY, n=48)
    # Stagger the vertical joints on each painted course, leaving recessed mortar.
    def radius(y):
        return 1.62 - .102*y
    for band in range(5):
        y0 = .58 + 1.04*band
        k.turn(ORIGIN, [(radius(y)-.013, y) for y in [y0, y0+1.04]], OXIDE if band%2 else "d9bd99", 48)
        for row in range(4):
            y = y0+row*.26
            for j in range(16):
                a = tau*(j+row*.5)/16
                angles = [a+.006, a+pi/16, a+pi/8-.006]
                tint = rng.choice([RED, RED, "e83831", "f34937"] if band%2 else
                                  [IVORY, IVORY, "f6dfb9", "ffefcf"])
                rings = []
                for t in [y+.007, y+.253]:
                    rings.append([radial(b)*(radius(t)+dr)+UP*t for b, dr in
                                  [(angles[0], 0), (angles[1], 0), (angles[2], 0),
                                   (angles[2], -.055), (angles[1], -.055), (angles[0], -.055)]])
                k.rings(rings, tint, False, cap0=True, cap1=True)
    # Blue arched service door, brass lock, lintel and inset bull's-eye windows.
    for r, depth, tint in [(.52, 1.51, CHALK), (.415, 1.60, BLUE)]:
        k.slab([(-r, .45), (r, .45)]+[(r*cos(i*pi/14), 1.34+r*sin(i*pi/14)) for i in range(15)],
               Z*depth, X, UP, .23, tint)
    for i in range(7):
        k.box(((i-3)*.106, .96, 1.721), (.012, .78, .022), INK)
    k.cyl((0, 1.45, 1.723), .19, .04, GLINT, Z)
    k.trim(V((0, 1.45, 1.75)), .194, .027, BRASS, Z)
    k.ellipsoid((.27, 1.02, 1.75), (.066, .066, .066), BRASS)
    for i in range(3):
        k.box((0, .073+i*.143, 2.19-i*.246), (1.24, .148, .27), ROCK[3])
    for row, y in enumerate([2.14, 3.18, 4.22, 5.26]):
        for j in range(4):
            n = radial(j*pi/2 + (.45 if row%2 else -.26))
            p = UP*y + n*radius(y)
            k.cyl(p, .279, .135, INK, n, 20)
            k.cyl(p+n*.072, .219, .027, BLUE, n, 20)
            k.trim(p+n*.093, .23, .027, BRASS, n, 20)
            k.box(p+n*.095, (.043, .42, .035), IVORY, (UP.cross(n), UP, n))
            k.box(p+n*.095, (.42, .043, .035), IVORY, (UP.cross(n), UP, n))
    k.turn(ORIGIN, [(1.10, 5.55), (1.18, 5.73), (1.68, 5.96), (1.73, 6.09)], INK, 48)
    k.trim(UP*6.055, 1.719, .039, BRASS, n=48)
    for i in range(16):
        n = radial(tau*i/16)
        k.bar(n*1.03+UP*5.33, n*1.61+UP*5.99, .105, .116, IRON)
    k.emit("Lighthouse", UP*3)

    k = Part()
    for i in range(24):
        p = radial(tau*i/24)*1.63
        k.cyl(p+UP*.348, .031, .72, INK, seg=8)
        k.cyl(p+UP*.059, .058, .12, BRASS, seg=8)
        if i%3 == 0:
            k.ellipsoid(p+UP*.722, (.065, .065, .065), BRASS, 8, 5)
    for y in [.15, .42, .71]:
        k.trim(UP*y, 1.63, .037 if y < .7 else .05, INK, n=48)
    k.emit("IronGallery", UP*9.09)

    k = Part()
    k.turn(ORIGIN, [(1.08, -1.11), (1.04, -.94), (.98, -.84), (.98, -.74)], IRON)
    k.trim(-UP*.79, .99, .046, BRASS)
    for s in SIDES:
        k.cyl(UP*.737*s, .19, .019, IRON, seg=24)
    for i in range(12):
        n = radial((i+.5)*tau/12)
        v = radial((i+1.5)*tau/12)
        k.cyl(n*.935, .043, 1.54, INK, seg=8)
        k.poly([n*.93-UP*.75, v*.93-UP*.75, v*.93+UP*.75, n*.93+UP*.75],
               [(0, 1, 2, 3)], GLASS, False)
        k.tube([n*.954+UP*.49, v*.954+UP*.49], .022, BRASS, 6)
    k.cyl(UP*.83, 1.11, .19, INK, seg=36)
    k.trim(UP*.77, 1.11, .036, BRASS)
    k.turn(ORIGIN, [(1.19, .92), (1.17, .99), (.96, 1.07), (.65, 1.37), (.26, 1.53),
                    (.16, 1.68)], RED, 36)
    for i in range(12):
        n = radial(tau*i/12)
        k.tube([n*r+UP*y for r, y in [(1.18, .99), (.96, 1.07), (.65, 1.37), (.26, 1.53)]],
               .029, OXIDE, 6)
    k.turn(ORIGIN, [(.23, 1.62), (.23, 1.72), (.066, 1.8), (.032, 2.33)], BRASS, 16)
    k.ellipsoid(UP*1.93, (.139, .139, .139), BRASS)
    k.emit("LanternRoom", UP*10.2)

    k = Part()
    k.cyl(ORIGIN, .16, 1.448, BRASS)
    k.turn(ORIGIN, [(.29, -.5), (.40, -.28), (.42, 0), (.40, .28), (.29, .5)], LIGHT)
    for s in SIDES:
        k.cyl(UP*s*.56, .515, .11, BRASS, seg=32)
        for i in range(4):
            k.trim(UP*s*(.195+.086*i), .442-.024*i, .039, GOLD)
        # Opposed bull's-eye optics. Both rotate with the light axis.
        k.cyl(Z*s*.44, .425, .135, BRASS, Z, 32)
        k.ellipsoid(Z*s*.515, (.37, .37, .107), LIGHT, 24, 12)
        for r in [.105, .19, .275, .35]:
            k.trim(Z*s*(.521+.104*sqrt(1-(r/.37)**2)), r, .019, GOLD, Z)
        for x in SIDES:
            k.cyl(V((x*.455, 0, s*.153)), .035, 1.13, IRON, seg=8)
    assert max(sqrt(p.x*p.x+p.z*p.z) for p in k.v) < .71
    assert max(abs(p.y) for p in k.v) < .735
    k.emit("FresnelLens", UP*10.2)

    k = Part()
    k.lathe(ORIGIN, [(.155, 1.06), (1.49, 17.5)], RAY, 28, Z)
    assert .155+(1.75-1.06)*1.335/16.44 < 10.2-9.09-.79
    k.emit("BeaconBeam", UP*10.2)


def buoy(side):
    k = Part()
    tint = RED if side < 0 else TEAL
    k.turn(ORIGIN, [(.20, -.32), (.367, -.12), (.401, .072), (.397, .18), (.345, .25)], INK, 20)
    k.turn(ORIGIN, [(.395, .128), (.414, .185), (.386, .32), (.32, .405)], tint, 20)
    k.turn(ORIGIN, [(.33, .392), (.287, .56)], CHALK, 20)
    k.turn(ORIGIN, [(.294, .55), (.291, .608), (.28 if side < 0 else .104, .986)], tint, 20)
    k.trim(UP*.152, .40, .024, BRASS, n=20)
    k.trim(UP*.562, .293, .016, BRASS, n=20)
    k.cyl(UP*1.088, .074, .23, IRON)
    k.cyl(UP*1.18, .212, .074, BRASS)
    k.cyl(UP*1.328, .148, .224, LIGHT)
    for i in range(6):
        k.cyl(radial(i*tau/6)*.164+UP*1.327, .016, .24, IRON, seg=6)
        k.ellipsoid(radial(i*tau/6)*.343+UP*.351, (.029, .032, .029), BRASS, 6, 4)
    k.turn(ORIGIN, [(.216, 1.43), (.203, 1.49), (.085, 1.56), (.06, 1.6)], BRASS, 16)
    k.trim(UP*1.624, .067, .018, IRON, Z, 12)
    k.emit("PortCan" if side < 0 else "StarboardCone", (side*2.72-5.05, 0, 19))


def cutter():
    k = Part()
    # A flared, round-bilged hull lofted through transverse stations.
    stations = [(-1.18, .018, .135), (-1.06, .19, .104), (-.83, .342, .058),
                (-.57, .418, .018), (-.18, .445, 0), (.34, .438, 0), (.79, .401, .012),
                (.966, .333, .036), (1.025, .227, .048)]
    def sheer(y, w, length=1):
        return [V((s*x*w, y+rise, z*length)) for s in SIDES
                for z, x, rise in (stations if s < 0 else stations[::-1])]

    k.rings([sheer(-.376, .21, .73), sheer(-.27, .67, .89), sheer(-.11, .91, .96),
             sheer(.065, .993)], OXIDE, True, cap0=True, cap1=True)
    k.rings([sheer(.06, 1), sheer(.21, 1.025), sheer(.355, 1)], RED, True, cap0=True)
    k.rings([sheer(.353, 1), sheer(.379, .96)], IVORY, False, cap1=True)
    k.rings([sheer(.38, .925, .976), sheer(.386, .925, .976)], "ca8349", False, cap1=True)
    for y, w, r, tint in [(.072, 1, .017, IVORY), (.229, 1.023, .039, INK),
                          (.296, 1.012, .014, GOLD), (.372, 1, .021, IVORY)]:
        k.loop(sheer(y, w), r, tint, 7)
    for i in range(-3, 4):
        k.bar((i*.076, .389, .27), (i*.076, .425, .941), .008, .007, WOOD)
    # Glazed pilothouse with a stepped roof, visor, side doors and aft mail insignia.
    k.box((0, .483, -.158), (.674, .196, .819), BLUE)
    k.box((0, .645, -.163), (.633, .195, .773), IVORY)
    k.box((0, .822, -.161), (.595, .278, .741), INK)
    for s in SIDES:
        for i in range(3):
            p = V((s*.299, .821, -.404+.244*i))
            k.box(p, (.013, .211, .209), BLUE)
            k.bar(p+V((s*.01, -.087, -.068)), p+V((s*.01, .091, .029)), .012, .018, GLINT)
        for z in [-.54, -.282, -.03, .22]:
            k.box((s*.30, .819, z), (.037, .287, .032), IVORY)
        for z in [-.536, .214]:
            k.box((s*.143, .82, z), (.24, .205, .018), BLUE)
            k.box((0, .82, z), (.032, .278, .025), IVORY)
        k.box((s*.364, .994, -.17), (.068, .067, .91), INK)
        k.cyl((s*.323, .591, -.28), .068, .018, INK, X)
        k.trim(V((s*.335, .591, -.28)), .067, .011, BRASS, X, 16)
        for z in [-.51, .05, .63]:
            k.trim(V((s*(.523 if z < .3 else .495), .262, z)), .084, .031, INK, X, 16)
            k.tube([(s*.409, .39, z), (s*(.523 if z < .3 else .495), .34, z)], .014, IVORY, 5)
        path = []
        for z, x, rise in stations[:4]:
            p = V((s*x*.968, .375+rise, z))
            path.append(p+UP*.142)
            k.tube([p, path[-1]], .012, IVORY, 6)
        k.tube(path, .016, BRASS, 6)
        for z in (.54, .867):
            k.cyl((s*.341, .476, z), .029, .14, IRON, seg=8)
            k.cyl((s*.341, .549, z), .043, .025, BRASS, seg=10)
    k.box((0, .989, -.17), (.742, .073, .958), INK)
    k.box((0, 1.035, -.17), (.707, .043, .912), CHALK)
    k.box((0, 1.066, -.302), (.366, .039, .325), TEAL)
    for s in SIDES:
        k.cyl((s*.323, 1.077, -.475), .046, .069, RED if s < 0 else TEAL, seg=10)
    # Raked funnel with a hollow lip and a white company band.
    base = V((-.17, 1.048, .069))
    axis = V((0, 1, .223)).normalized()
    k.turn(base, [(.106, 0), (.092, .339)], RED, 18, axis)
    k.cyl(base+axis*.213, .101, .068, IVORY, axis)
    k.cyl(base+axis*.338, .112, .047, INK, axis)
    k.trim(base+axis*.36, .093, .012, BRASS, axis, 18)
    p = V((.089, 1.049, -.12))
    k.tube([p, p+UP*.581], [.028, .013], BRASS)
    k.cyl(p+UP*.577, .039, .071, LIGHT)
    k.cyl(p+UP*.37, .019, .456, INK, X)
    k.slab([(0, 0), (.21, -.048), (.001, -.125)], p+UP*.54, X, UP, .012, RED)
    k.trim(V((.161, .665, .264)), .117, .037, RED, Z, 24)
    for i in range(4):
        n = X*sin(i*pi/2)+UP*cos(i*pi/2)
        k.cyl(V((.161, .665, .264))+n*.117, .039, .046, CHALK, Z.cross(n), 8)
    k.box((-.159, .633, .236), (.231, .141, .033), CHALK)
    for s in SIDES:
        k.bar((-.159+s*.111, .699, .257), (-.159, .614, .257), .012, .014, BLUE)
    # Lash three mail crates into the afterwell, leaving the capstan clear.
    for x, z, h in [(-.151, .465, .252), (.136, .498, .157), (-.078, .77, .19)]:
        p = V((x, .411+h*.5, z))
        k.box(p, (.246, h, .236), "db9353")
        for s in SIDES:
            k.box(p+X*.074*s, (.028, h+.009, .244), WOOD)
        k.box(p+UP*(h*.5+.005), (.092, .008, .071), IVORY)
    k.cyl((.234, .47, .783), .062, .135, INK)
    k.cyl((.234, .54, .783), .078, .028, BRASS)
    for i in range(3):
        k.trim(V((.234, .46+i*.024, .783)), .071, .013, IVORY, n=14)
    # Radius of the horizontal capsule used by the channel marks in island.gd.
    assert max(sqrt(v.x**2+max(0, abs(v.z)-.72)**2) for v in k.v) <= .56
    k.emit("PilotCutter", (-5.05, 0, 21.8))


def render():
    import tempfile
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 6
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = 1056, 760
    scene.world = bpy.data.worlds.new("Skylight")
    scene.world.color = (.52, .72, .94)
    scene.view_settings.view_transform = "AgX"
    bpy.ops.object.light_add(type="SUN", location=(3, -6, 12))
    sun = bpy.context.object
    sun.rotation_euler = (.63, -.42, -.37)
    sun.data.energy = 3.5
    sun.data.angle = .16
    bpy.ops.mesh.primitive_plane_add(size=190)
    bpy.context.object.data.materials.append(finish("Tide", "158895", .13, .28))
    bpy.ops.object.camera_add()
    bpy.data.objects["SeaArch"].hide_render = True
    scene.camera = cam = bpy.context.object
    cam.data.type = "ORTHO"
    for name, eye, target, scale in [("island", (-10, 13, 33), (0, 4.00, 1.65), 27.8),
                                     ("boat", (-8.8, 2.83, 26), (-5.05, .62, 21.8), 3.35)]:
        cam.location = point(eye)
        cam.rotation_euler = (point(target)-cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = scale
        scene.render.filepath = str(Path(tempfile.gettempdir()) / f"ocean_lighthouse_{name}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    reset()
    materials()
    coast()
    arch()
    cottage()
    pier()
    lighthouse()
    buoy(-1)
    buoy(1)
    cutter()
    OUT.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                              export_normals=True, export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)
    if "--" in sys.argv and "render" in sys.argv[sys.argv.index("--")+1:]:
        render()
