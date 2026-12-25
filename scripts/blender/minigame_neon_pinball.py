"""Build the Golden Star table. Blender 5.3 --background --python this_file [-- --proof].

Plan coordinates are Trials' (x, z), with height measured from the lacquer.
Mechanisms export at rest. Local origins are the actual axles, sockets and stops.
"""
from math import cos, sin, pi, tau, sqrt, atan2
from pathlib import Path
import sys
import tempfile

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/minigames/neon_pinball.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
from prop_mesh import material

ink = material("Obsidian", "080f22", .21, .35, .09)
night = material("Midnight lacquer", "142041", .27, .24, .22)
blue = material("Peacock enamel", "125577", .34, .26, .17)
plum = material("Wine enamel", "6e214b", .35, .29, .14)
gold = material("Champagne brass", "efb559", .71, .23, .21)
bronze = material("Engraved bronze", "966031", .63, .31, .13)
steel = material("Palladium", "d4e6ff", .83, .18, .17)
mirror = material("Mirror silver", "eff9ff", .96, .085, .21)
rubber = material("Vermilion rubber", "d91c4b", .02, .54, .14)
ivory = material("Opal", "fff1c8", .27, .22, .37)
cyan = material("Lagoon neon", "30e9ff", .08, .24, 1.35)
pink = material("Rose neon", "ff327d", .08, .24, 1.35)
amber = material("Honey neon", "ffbc35", .09, .25, 1.42)
warm = material("Marquee bulb", "fff1bc", .06, .26, 1.7)
dim = material("Smoked glass", "46577c", .2, .32, .35)
glass = material("Opaline crystal", "cbfaff", .09, .14, .11)
glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = .24
glass.surface_render_method = 'BLENDED'

BUMPS = [(-1.22, -2.25), (1.22, -2.25), (0, -.85)]
BALL = .24
SEAT = 5.93
HEAD = 4.45 + BALL


def polar(p, r, a):
    return (p[0] + r*cos(a), p[1] + r*sin(a))


def circle(p, r, n=48):
    return [polar(p, r, tau*i/n) for i in range(n)]


def star(p, r, teeth=5, ratio=.47):
    return [polar(p, r if i % 2 == 0 else r*ratio, i*pi/teeth - pi/2)
            for i in range(2*teeth)]


def rectangle(p, w, d, cut=0):
    x, z = p
    a, b = w/2, d/2
    if cut:
        return [(x-a+cut, z-b), (x+a-cut, z-b), (x+a, z-b+cut), (x+a, z+b-cut),
                (x+a-cut, z+b), (x-a+cut, z+b), (x-a, z+b-cut), (x-a, z-b+cut)]
    return [(x-a, z-b), (x+a, z-b), (x+a, z+b), (x-a, z+b)]


def offset(path, width, closed=False):
    """Offset a strip to its non-playing side with exact mitred joins."""
    points = list(map(Vector, path))
    pairs = zip(points, points[1:] + (points[:1] if closed else []))
    normals = [Vector((a.y-b.y, b.x-a.x)).normalized() for a, b in pairs]
    if not closed:
        normals = [normals[0]] + normals + [normals[-1]]
    else:
        normals = [normals[-1]] + normals
    return [p + (a+b) * (width / (1+a.dot(b)))
            for p, a, b in zip(points, normals, normals[1:])]


class Part:
    """Batch static ornament by mechanism and finish, retaining moving pivots."""
    def __init__(self):
        self.vertices, self.faces, self.finishes, self.smooth = [], [], [], []

    def loop(self, coords):
        first = len(self.vertices)
        self.vertices.extend((x, -z, h) for x, z, h in coords)
        return list(range(first, len(self.vertices)))

    def face(self, ids, mat, smooth=False):
        self.faces.append(ids)
        self.finishes.append(mat)
        self.smooth.append(smooth)

    def bridge(self, a, b, mat, smooth=False, closed=True):
        for i in range(0 if closed else 1, len(a)):
            self.face([a[i-1], b[i-1], b[i], a[i]], mat, smooth)

    def plate(self, path, lo, hi, mat, bevel=0, smooth=False):
        # CCW on the plan is clockwise in Blender XY.
        if sum(a[0]*b[1]-a[1]*b[0] for a, b in zip(path, path[1:]+path[:1])) < 0:
            path = path[::-1]
        def at(points, height):
            return self.loop((x, z, height) for x, z in points)
        if lo == hi:
            self.face(at(path, hi)[::-1], mat)
            return
        base = at(path, lo)
        self.face(base, mat)
        if bevel:
            rim = at(path, hi-bevel)
            top = at(offset(path, bevel, True), hi)
            self.bridge(base, rim, mat, smooth)
            self.bridge(rim, top, mat, smooth)
        else:
            top = at(path, hi)
            self.bridge(base, top, mat, smooth)
        self.face(top[::-1], mat)

    def block(self, p, w, d, lo, hi, mat, bevel=0, cut=0):
        self.plate(rectangle(p, w, d, cut), lo, hi, mat, bevel)

    def disc(self, p, r, lo, hi, mat, bevel=0, n=48):
        self.plate(circle(p, r, n), lo, hi, mat, bevel, True)

    def stripe(self, path, width, h, mat):
        self.plate(offset(path, -width/2) + offset(path, width/2)[::-1], h, h, mat)

    def ring(self, p, r, width, h, mat, n=64):
        inside, outside = [self.loop((x, z, h) for x, z in circle(p, rad, n))
                           for rad in (r-width/2, r+width/2)]
        self.bridge(outside, inside, mat)

    def turned(self, p, profile, mat, n=48, axial=False):
        # Radial section runs from inner to outer on the bottom, back on top.
        rows = []
        for r, h in profile:
            if axial:
                rows.append(self.loop((p[0]+x, h, p[1]-z) for x, z in circle((0, 0), r, n)))
            else:
                rows.append(self.loop((x, z, h) for x, z in circle(p, r, n)))
        for i in range(len(rows)):
            self.bridge(rows[i-1], rows[i], mat, True)

    def wire(self, p, r, h, gauge, mat, n=48):
        self.turned(p, circle((r, h), gauge, 8), mat, n)

    def make(self, name, at=(0, 0), height=0, parent=None, angle=0):
        data = bpy.data.meshes.new(name)
        data.from_pydata(self.vertices, [], self.faces)
        materials = list(dict.fromkeys(self.finishes))
        for m in materials:
            data.materials.append(m)
        for face, mat, smooth in zip(data.polygons, self.finishes, self.smooth):
            face.material_index = materials.index(mat)
            face.use_smooth = smooth
        data.update()
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        obj.location = (at[0], -at[1], height)
        obj.rotation_euler.z = -angle
        return obj


def casework():
    case = Part()
    p = (.43, 0)
    for w, d, lo, hi, mat, edge in [
        (8.08, 12.32, -.89, -.77, bronze, .04),
        (8.06, 12.30, -.77, -.54, ink, .035),
        (8.10, 12.36, -.54, -.49, pink, .012),
        (8.17, 12.42, -.49, -.19, blue, .034),
        (8.23, 12.48, -.19, -.06, gold, .034),
        (8.13, 12.38, -.06, 0, night, .022),
    ]:
        case.block(p, w, d, lo, hi, mat, edge, .31)
    for s, neon in [(-1, cyan), (1, pink)]:
        x = .43+s*3.91
        case.block((x, .08), .27, 11.78, 0, .38, steel, .045, .085)
        case.block((x, .08), .173, 11.59, .38, .40, ink, .008, .056)
        case.block((x, .08), .056, 11.19, .40, .423, neon, .008)
        for z in [-5.61, -3.54, -.87, 1.8, 4.47, 5.73]:
            case.disc((x, z), .086, .405, .452, gold, .013, 16)
            case.disc((x, z), .044, .452, .47, ink, .006, 6)
        # Stepped corner fans flanking the curved return.
        for i in range(6):
            u = .43+s*(3.57-.18*i)
            case.block((u, -4.81-.112*i), .139, 1.89-.224*i, 0, .124, bronze, .024, .04)
            case.block((u, -4.81-.112*i), .047, 1.64-.224*i, .124, .142, neon if i%3 == 0 else gold)
    for x0, x1 in [(-3.425, 3.39), (3.81, 4.285)]:
        case.block(((x0+x1)/2, 6.045), x1-x0, .286, 0, .369, steel, .05, .093)
        case.block(((x0+x1)/2, 6.045), x1-x0-.22, .094, .369, .39, gold, .01)
    case.make("LacquerCabinet")


def rails():
    frame = Part()
    # First path edge is the zero-thickness contact line from Trials._build_table.
    def rail(path, width, h, tint):
        def band(a, b, lo, hi, mat, bevel):
            frame.plate(offset(path, a) + offset(path, b)[::-1], lo, hi, mat, bevel)
        band(0, width, 0, h, steel, .021)
        band(width*.18, width*.82, h, h+.018, ink, .005)
        band(width*.33, width*.67, h+.018, h+.04, tint, .008)

    dome = [(.43+3.53*cos(i*pi/18), -2.4-3.2*sin(i*pi/18)) for i in range(19)]
    rail([(3.96, 5.87), *dome, (-3.10, 2.55), (-1.68-.16, 3.95-.16*1.4/1.42)],
         .154, .36, cyan)
    rail([(3.10, -2.35), (3.10, 2.55), (1.84, 3.95-.16*1.4/1.42)], -.16, .32, pink)
    # A straight continuation behind the right funnel forms the shooter wall.
    frame.block((3.18, 4.233), .16, 3.234, 0, .32, steel, .02)
    frame.block((3.18, 4.233), .054, 3.19, .32, .35, pink, .007)
    for s in (-1, 1):
        rail([(1.68*s, 4.15), (1.68*s, 5.85)], -.14*s, .28, amber)
    frame.make("ChromeRails")

    gate = Part()
    a, b = (3.26, -2.375), (3.94, -2.545)
    gate.plate([a, b, *offset([a, b], .042)[::-1]], .174, .3, gold, .008)
    gate.stripe(offset([a, b], .021), .022, .301, amber)
    gate.make("ShooterGate")


def artwork():
    """Screen-printed stepped rays, orbital traces and the sunset district."""
    art = Part()
    hub = (0, .52)
    for i in range(48):
        a = i*tau/48
        r = 2.25 if i % 2 else 2.5
        art.plate([polar(hub, .87, a), polar(hub, r, a-.047), polar(hub, r, a+.047)],
                  .0006, .0006, (blue, ink, blue, plum)[i % 4])
    for r, width, mat in [(1.05, .034, gold), (1.12, .017, gold), (1.76, .034, bronze),
                          (1.85, .018, gold), (2.43, .025, blue)]:
        art.ring(hub, r, width, .001, mat, 96)
    art.disc(hub, 1., .0011, .0011, ink, n=80)
    # The horizontal lines are cut to chords of a disk.
    for i in range(12):
        z = -.79+.135*i
        w = sqrt(.86**2-z*z)*2
        c = [amber, gold, gold, rubber, rubber, pink, pink, plum, plum, blue, blue, blue][i]
        art.block((0, .52+z), w, .114-.003*i, .0016, .0016, c, cut=.03)
    for i, h in enumerate([.25, .32, .68, .5, .87, 1.24, .85, .58, .42, .67, .34]):
        x = (i-5)*.131
        art.block((x, 1.13-h/2), .132, h, .0021, .0021, ink)
        art.block((x, 1.13-h), .07, .113, .0022, .0022, ink)
        for j in range(int(h/.15)):
            art.block((x, 1.05-.14*j), .033, .054, .0026, .0026, gold if i%2 else blue)
    for s in [-1, 1]:
        for i in range(3):
            x = 2.91-.1*i
            art.stripe([(s*x, -2.37), (s*x, -1.28), (s*(x-.45), -.83),
                        (s*(x-.45), .12), (s*(1.62-.11*i), .95)],
                       .033 if i != 1 else .051, .0015, [gold, blue, gold][i])
        for i in range(8):
            z = -3.34+i*.41
            art.plate(star((s*(2.13+.17*sin(i*2)), z), .083 if i%3 else .13, 4, .31),
                      .002, .002, ivory)
        # A stepped sunburst over the cup.
        for i in range(8):
            a = -pi/2+s*(.09+i*.17)
            p = (0, -3.95)
            r = 1.35 + .17*(i%2)
            art.plate([polar(p, .69, a), polar(p, r, a-.061), polar(p, r, a+.061)],
                      .001, .001, bronze if i%2 else gold)
        for i in range(3):
            x = 2.77-.12*i
            art.stripe([(s*x, 1.4), (s*x, 2.46), (s*(x-1.1), 3.56)],
                       .026, .0017, gold if not i else blue)
        # Recessed apron flanks with graduated grille slots and a compass rose.
        panel = [(s*x, z) for x, z in [(1.9, 4.12), (2.96, 3.06), (2.96, 5.73), (1.9, 5.73)]]
        art.plate(panel, 0, .108, gold, .026)
        art.plate(offset(panel, .074*s, True), .108, .128, ink, .014)
        for i in range(5):
            art.block((s*2.43, 5.47-.126*i), .74-i*.081, .056, .128, .151,
                      cyan if i == 0 else bronze, .01, .021)
        rose = (s*2.43, 4.35)
        art.disc(rose, .344, .128, .17, blue, .02)
        art.wire(rose, .335, .165, .02, gold)
        art.plate(star(rose, .296, 8, .41), .17, .19, gold, .008)
        art.plate(star(rose, .18, 4, .4), .19, .21, ink, .007)
        art.disc(rose, .052, .21, .24, pink, .01, 12)
    for i in range(3):
        z = 2.6+i*.31
        art.stripe([(-.38, z+.19), (0, z), (.38, z+.19)], .076, .002,
                   [amber, gold, bronze][i])
    for i in range(12):
        z = 3.65-i*.471
        art.stripe([(3.42, z+.16), (3.6, z), (3.78, z+.16)], .053, .002,
                   cyan if i%3 == 2 else blue)
    art.block((0, 5.52), 3.22, .63, .001, .001, bronze, cut=.15)
    art.block((0, 5.52), 3.12, .54, .002, .002, ink, cut=.12)
    for i in range(-9, 10):
        art.block((i*.15, 5.52), .062, .43, .003, .003, blue, cut=.023)
    for i in range(5):
        x = (i-2)*.77
        p = (x, 2.14-.34*x*x)
        for r, h, mat in [(.342, .0028, ink), (.303, .0033, gold), (.276, .0038, night)]:
            art.disc(p, r, h, h, mat, n=32)
        light = Part()
        light.plate(star((0, 0), .244), .0044, .0044, dim)
        light.make(f"StarInlay{i}", p)
    art.make("SunsetMarquetry")


def pop_bumpers():
    for i, (p, neon) in enumerate(zip(BUMPS, (cyan, pink, amber))):
        foot = Part()
        foot.ring((0, 0), .62, .026, -.0012, gold)
        for j in range(16):
            foot.disc(polar((0, 0), .556, j*tau/16), .023, -.0007, -.0007, neon, n=8)
        foot.disc((0, 0), .448, 0, .11, gold, .022)
        foot.disc((0, 0), .407, .11, .19, ink, .012)
        foot.disc((0, 0), .46, .19, .29, rubber, .012)
        foot.disc((0, 0), .434, .29, .332, steel, .014)
        foot.disc((0, 0), .22, .332, .536, gold, .022)
        foot.wire((0, 0), .409, .143, .021, neon)
        foot.make(f"BumperBase{i}", p)
        # Hollow guide collar slides over the .22 stem throughout the stroke.
        cap = Part()
        cap.turned((0, 0), [(.233, -.035), (.288, -.035), (.303, .073), (.233, .073)], steel)
        cap.disc((0, 0), .443, .073, .135, gold, .018)
        cap.disc((0, 0), .394, .135, .149, night)
        cap.wire((0, 0), .406, .153, .022, neon)
        cap.turned((0, 0), [(.381, .15), (.4, .158), (.387, .219), (.354, .26),
                            (.318, .27), (.32, .248), (.37, .206)], glass)
        cap.disc((0, 0), .319, .256, .271, glass, .006)
        body = cap.make(f"BumperCap{i}", p, .467)
        light = Part()
        light.plate(star((0, 0), .331), .149, .193, neon, .012)
        light.wire((0, 0), .348, .17, .012, neon)
        light.make(f"BumperStar{i}", parent=body)


def side_hardware():
    for i, s in enumerate((-1, 1)):
        p = (s*2.78, -.55)
        # The rear 0.02 of the target's circular collider is inside the rail.
        def clipped(r):
            return [(s*min(.314, x), z) for x, z in circle((0, 0), r)]
        socket = Part()
        socket.plate(clipped(.34), 0, .106, gold, .01)
        for lo, hi, mat in [(.106, .156, ink), (.156, .259, rubber), (.259, .29, gold)]:
            rows = [socket.loop((x, z, h) for x, z in clipped(r))
                    for r, h in [(.282, lo), (.34, lo), (.34, hi), (.282, hi)]]
            for j in range(4):
                a, b = rows[j-1], rows[j]
                if s < 0:
                    a, b = b, a
                socket.bridge(a, b, mat, j % 2 == 0)
        socket.make(f"TargetSocket{i}", p)
        vane = Part()
        vane.disc((0, 0), .274, -.026, .175, steel, .022)
        vane.disc((0, 0), .243, .175, .21, blue if i == 0 else plum, .01)
        vane.wire((0, 0), .234, .207, .015, gold)
        body = vane.make(f"DropTarget{i}", p, .29)
        light = Part()
        light.plate(star((0, 0), .203), .21, .228, cyan if i == 0 else pink, .007)
        light.make(f"TargetStar{i}", parent=body)

        tri = [(s*2.48, 1.5), (s*2.48, 2.48), (s*1.75, 2.78)]
        sling = Part()
        sling.plate(tri, 0, .16, steel, .014)
        sling.plate(tri, .16, .305, rubber, .01)
        sling.plate(tri, .305, .378, gold, .016)
        sling.plate(offset(tri, .048*s, True), .378, .402, ink, .006)
        for stud in offset(tri, .084*s, True):
            sling.disc(stud, .038, .402, .434, steel, .008, 8)
        sling.make(f"Slingshot{i}")
        strip = Part()
        strip.plate(offset(tri, .133*s, True), .402, .42, pink, .006)
        strip.make(f"SlingLight{i}")


def crown():
    p = (0, -3.95)
    cup = Part()
    cup.disc((0, 0), .56, .002, .002, ink)
    cup.ring((0, 0), .46, .023, .003, bronze)
    cup.ring((0, 0), .651, .026, .003, gold)
    cup.make("FinishCup", p)
    lamp = Part()
    lamp.ring((0, 0), .589, .058, .004, amber)
    lamp.make("CupLight", p)
    seal = Part()
    seal.disc((0, 0), .42, .003, .31, steel, .041)
    seal.disc((0, 0), .36, .31, .357, plum, .019)
    seal.wire((0, 0), .32, .36, .024, gold)
    seal.plate(star((0, 0), .269), .357, .4, bronze, .015)
    seal.make("CupSeal", p)
    prize = Part()
    prize.plate(star((0, 0), .43), 0, .102, gold, .026)
    prize.plate(star((0, 0), .321), .102, .151, amber, .018)
    prize.plate(star((0, 0), .217), .151, .184, warm, .012)
    # Stored beneath the closed seal. The view raises it after unlock.
    prize.make("GoldenStar", p, -.3)


def flippers():
    def paddle(base, tip):
        return ([polar((0, 0), base, pi/2+pi*j/16) for j in range(17)] +
                [polar((1.36, 0), tip, -pi/2+pi*j/16) for j in range(17)])

    for i, (x, angle, tint) in enumerate([(-1.68, .46, cyan), (1.68, pi-.46, pink)]):
        pivot = (x, 3.95)
        axle = Part()
        axle.disc((0, 0), .129, 0, .063, gold, .009)
        axle.disc((0, 0), .091, .063, .084, steel)
        axle.disc((0, 0), .088, .374, .409, steel, .01)
        axle.disc((0, 0), .058, .409, .435, ink, .006, 6)
        axle.block((0, 0), .068, .016, .435, .439, steel)
        axle.make(("LeftAxle", "RightAxle")[i], pivot)
        bat = Part()
        bat.plate(paddle(.122, .107), .084, .154, gold, .01)
        bat.plate(paddle(.099, .087), .154, .309, ink)
        bat.plate(paddle(.127, .099), .309, .344, gold, .012)
        bat.plate(paddle(.109, .08), .344, .374, ivory, .012)
        bat.plate([(.15, -.045), (.15, .045), (1.24, 0)], .374, .383, blue, .003)
        bat.disc((1.36, 0), .049, .374, .392, tint, .006, 16)
        body = bat.make(("LeftFlipper", "RightFlipper")[i], pivot, angle=angle)
        band = Part()
        loops = [band.loop((u, z, h) for u, z in paddle(r, tip))
                 for r, tip, h in [(.099, .087, .154), (.119, .119, .154),
                                   (.13, .13, .17), (.13, .13, .295),
                                   (.118, .118, .309), (.099, .087, .309)]]
        for j in range(len(loops)):
            band.bridge(loops[j-1], loops[j], rubber, j in (0, 3))
        band.make(("LeftSleeve", "RightSleeve")[i], parent=body)


def shooter():
    # The striker's local origin is its contact face. The spring spans [0, 1]
    # in local +Z so the far end remains seated when the face retracts.
    def barrel(part, r, start, end, mat, inside=.001, bevel=.007):
        part.turned((0, 0), [(inside, start), (r-bevel, start), (r, start+bevel),
                             (r, end-bevel), (r-bevel, end), (inside, end)], mat, 32, True)

    head = Part()
    barrel(head, .197, 0, .05, rubber)
    barrel(head, .207, .05, .112, steel)
    barrel(head, .18, .112, .15, amber)
    barrel(head, .055, .15, 1.73, mirror)
    barrel(head, .118, 1.73, 1.87, gold)
    barrel(head, .21, 1.87, 2.1, rubber, bevel=.055)
    barrel(head, .145, 2.1, 2.144, gold)
    head.make("PlungerHead", (3.60, HEAD), BALL)
    seat = Part()
    barrel(seat, .205, 0, .28, steel, .072, .022)
    barrel(seat, .173, .28, .353, gold, .072)
    seat.make("PlungerSeat", (3.60, SEAT), BALL)
    spring = Part()
    prev = None
    for i in range(241):
        a = i*tau/24
        row = spring.loop(((.128+r)*cos(a), .017+.966*i/240+z, (.128+r)*sin(a))
                          for r, z in circle((0, 0), .017, 8))
        if prev is not None:
            spring.bridge(prev, row, steel, True)
        prev = row
    coil = spring.make("PlungerSpring", (3.60, HEAD+.15), BALL)
    coil.scale.y = SEAT - (HEAD+.15)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=28, radius=BALL,
                                         location=(3.6, -4.45, BALL))
    ball = bpy.context.object
    ball.name = ball.data.name = "ChromeBall"
    ball.data.materials.append(mirror)
    for poly in ball.data.polygons:
        poly.use_smooth = True


def marquee():
    # Canted backglass, with a stepped wing motif on either side of the title.
    frame = Part()
    frame.block((0, 0), 7.82, 1.86, -.32, 0, gold, .048, .24)
    frame.block((0, 0), 7.66, 1.7, 0, .056, ink, .026, .21)
    frame.block((0, 0), 7.48, 1.54, .056, .072, blue, .008, .18)
    frame.block((0, 0), 7.34, 1.41, .072, .102, night, .01, .15)
    for s in (-1, 1):
        for j in range(4):
            x = s*(3.14-.135*j)
            z = -.457+j*.217
            frame.block((x, z), .89-j*.11, .132, .102, .157, [pink, gold, gold, cyan][j], .016, .04)
        frame.plate(star((s*2.39, -.062), .406, 4, .264), .158, .21, gold, .015)
        frame.disc((s*2.39, -.062), .092, .21, .229, warm, .008, 16)
        frame.block((s*1.7, .432), 1.165, .045, .102, .139, gold, .009)
    for j in range(23):
        frame.disc(((j-11)*.309, -.824), .037, .058, .092, warm, .01, 12)
    sign = frame.make("Backglass", (.43, -6.26), 1.005)
    sign.rotation_euler.x = 1.16
    for i in range(5):
        p = ((i-2)*.444, .43)
        lamp = Part()
        lamp.wire(p, .145, .129, .021, gold, 24)
        lamp.make(f"LampBezel{i}", parent=sign)
        light = Part()
        light.disc(p, .123, .104, .153, dim, .018, 24)
        light.make(f"BackLamp{i}", parent=sign)
    bpy.ops.object.text_add()
    text = bpy.context.object
    text.data.body = "STAR PINBALL"
    text.data.align_x = 'CENTER'
    text.data.align_y = 'CENTER'
    text.data.size = .508
    text.data.space_character = 1.19
    text.data.extrude = .023
    text.data.bevel_depth = .006
    text.data.bevel_resolution = 1
    text.data.resolution_u = 5
    text.data.materials.append(amber)
    bpy.ops.object.convert(target='MESH')
    text.name = "MarqueeLetters"
    text.parent = sign
    text.location = (0, .18, .134)


def proof():
    """Inspect a round trip through glTF, with no proof lighting in the asset."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(OUT))
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (.032, .044, .092)
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 6
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.resolution_x = 850
    scene.render.resolution_y = 1240
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    center = Vector((.43, 0, .25))
    for pos, energy, color, size in [
        ((-4, -2, 8), 660, (.79, .89, 1), 5),
        ((4, 4, 6), 470, (1, .63, .43), 4),
        ((-4, 5, 3), 270, (.33, .78, 1), 2),
        ((6, -4, 3), 235, (1, .14, .38), 2),
    ]:
        bpy.ops.object.light_add(type='AREA', location=pos)
        light = bpy.context.object
        light.data.energy, light.data.size, light.data.color = energy, size, color
        light.rotation_euler = (center-light.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.camera_add(location=(.43, -9.65, 15.55))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (Vector((.43, -.57, .17))-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 42.5
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "collection06_star_pinball.png")
    bpy.ops.render.render(write_still=True)
    # Second inspection pose exercises all the mechanical limits together.
    rig = bpy.data.objects
    for name, yaw in [("LeftFlipper", .54), ("RightFlipper", -pi-.54)]:
        rig[name].rotation_mode = 'XYZ'
        rig[name].rotation_euler = (0, 0, yaw)
    for name in ("ChromeBall", "PlungerHead", "PlungerSpring"):
        rig[name].location.y -= .45
    rig["PlungerSpring"].scale.y -= .45
    rig["ShooterGate"].hide_render = True
    for i in range(3):
        rig[f"BumperCap{i}"].location.z += .078
    for i in range(2):
        rig[f"DropTarget{i}"].location.z -= .146
    rig["CupSeal"].hide_render = True
    rig["GoldenStar"].location.z = .59
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "collection06_pinball_limits.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    casework()
    rails()
    artwork()
    pop_bumpers()
    side_hardware()
    crown()
    flippers()
    shooter()
    marquee()
    # Screen print sits below the invisible protective film at local height zero.
    for name in ["LacquerCabinet", "SunsetMarquetry", "FinishCup", "CupLight",
                 *(f"StarInlay{i}" for i in range(5))]:
        bpy.data.objects[name].location.z -= .0044
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True,
                              export_animations=False, export_texcoords=False)
    if "--proof" in sys.argv:
        proof()
