"""Murano casting machine. Blender 5.3 --background --factory-startup --python
scripts/blender/minigame_foundry_glassworks.py [-- --proof <temporary PNG> [--pour]].

Coordinates are Godot metres relative to BOARD_C. The loose parts are a mesh
library, with local origins at the turntable axes, lip, mould and cursor.
"""
import sys
from math import cos, sin, tau, pi, radians, hypot
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "assets/props/minigames/foundry_glassworks.glb"
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from prop_mesh import material, mesh, point

bpy.ops.wm.read_factory_settings(use_empty=True)
O, X, Y, Z = map(Vector, ((0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)))
V = Vector
iron = material("Blued wrought iron", "283040", .55, .36, .12)
ink = material("Furnace black", "130f1b", .25, .59, .07)
teal = material("Lagoon enamel", "126065", .38, .29, .14)
brass = material("Cast brass", "d99042", .64, .31, .19)
gold = material("Burnished wire", "ffcf77", .58, .23, .25)
bronze = material("Antique bronze", "935132", .54, .38, .16)
stone = material("Firebrick", "847069", .09, .81, .11)
char = material("Firebrick edge", "503e3c", .15, .74, .09)
channel = material("GlassChannel", "301720", .14, .29, .16)
ivory = material("Ivory enamel", "ffedc7", .08, .41, .46)
ruby = material("Vermilion", "f04014", .27, .28, .44)
hot = material("Hot honey", "ff630c", .09, .16, 1.55)
light = material("White heat", "ffcc48", .06, .21, 1.85)
aqua = material("Lagoon glass", "68ffef", .1, .19, .95)

verts, faces, paints, uv = [], [], [], {}
parts = {}


def add(positions, polygons, paint, coords=None):
    start = len(verts)
    verts.extend(positions)
    for face in polygons:
        faces.append(tuple(i+start for i in face))
        paints.append(paint)
    if coords:
        uv.update({start+i: pair for i, pair in enumerate(coords)})


def finish(name, origin=O):
    palette = list(dict.fromkeys(paints))
    obj = mesh(name, verts, faces, palette[0], smooth=True)
    obj.location = point(origin)
    data = obj.data
    for paint in palette[1:]:
        data.materials.append(paint)
    data.polygons.foreach_set("material_index", [palette.index(p) for p in paints])
    assert not data.validate(), name
    data.set_sharp_from_angle(angle=.72)
    if uv:
        layer = data.uv_layers.new(name="Flow")
        for loop in data.loops:
            layer.data[loop.index].uv = uv[loop.vertex_index]
    parts[name] = obj
    verts.clear()
    faces.clear()
    paints.clear()
    uv.clear()
    return obj


def sweep(rows, paint, closed=False):
    n, m = len(rows[0]), len(rows)
    polys = []
    for j in range(m if closed else m-1):
        a, b = j*n, ((j+1) % m)*n
        for i in range(n):
            k = (i+1) % n
            polys.append((a+i, a+k, b+k, b+i))
    if not closed:
        polys += [tuple(reversed(range(n))), tuple(range((m-1)*n, m*n))]
    add([p for row in rows for p in row], polys, paint)


def ray(a):
    return X*cos(a)+Y*sin(a)


def turn(c, profile, paint, n=32, axis=Z, closed=False):
    u = axis.orthogonal().normalized()
    w = axis.cross(u)
    dirs = [u*cos(tau*i/n)+w*sin(tau*i/n) for i in range(n)]
    sweep([[c+axis*h+d*r for d in dirs] for h, r in profile], paint, closed)


def disk(c, r, h, paint, n=24, axis=Z):
    b = min(h*.22, r*.13)
    turn(c, [(-h/2, r-b), (-h/2+b, r), (h/2-b, r), (h/2, r-b)], paint, n, axis)


def ring(c, r, w, paint, n=44, axis=Z):
    turn(c, [(w*sin(i*tau/8), r+w*cos(i*tau/8)) for i in range(8)], paint, n, axis, True)


def pipe(points, r, paint, n=6):
    rows = []
    for i, p in enumerate(points):
        tangent = (points[min(i+1, len(points)-1)]-points[max(0, i-1)]).normalized()
        side = tangent.cross(Z).normalized()
        width = r(i/(len(points)-1)) if callable(r) else r
        rows.append([p+width*(side*cos(k*tau/n)+tangent.cross(side)*sin(k*tau/n)) for k in range(n)])
    sweep(rows, paint)


def plate(path, back, front, paint, bevel=0):
    # Counter-clockwise outlines. Local bevels preserve the carved, concave banks.
    pts = [X*x+Y*y+Z*z for z in (back, front) for x, y in path]
    n = len(path)
    polys = [(i, (i+1) % n, n+(i+1) % n, n+i) for i in range(n)]
    polys += [tuple(reversed(range(n))), tuple(range(n, n*2))]
    if not bevel:
        add(pts, polys, paint)
        return
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    for face in polys:
        bm.faces.new([vs[i] for i in face])
    bm.normal_update()
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES",
                    clamp_overlap=True)
    bm.verts.index_update()
    add([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces], paint)
    bm.free()


def rect(x, y, w, h, back, front, paint, cut=.016):
    a, b = w/2, h/2
    k = min(a*.8, b*.8, cut)
    plate([(x+u, y+v) for u, v in [(-a+k, -b), (a-k, -b), (a, -b+k), (a, b-k),
                                    (a-k, b), (-a+k, b), (-a, b-k), (-a, -b+k)]],
          back, front, paint)


def jewel(c, a, length, width, depth, paint):
    u, v = ray(a)*length, ray(a+pi/2)*width
    add([c+u, c+v, c-u, c-v, c+Z*depth],
        [(i, (i+1) % 4, 4) for i in range(4)]+[(3, 2, 1, 0)], paint)


def stud(c, r=.034):
    disk(c, r*1.28, .016, bronze, 8)
    disk(c+Z*.014, r, .023, gold, 8)


def gauge(x, y, angle):
    c = V((x, y, 0))
    disk(c-Z*.135, .245, .31, iron, 36)
    ring(c+Z*.012, .216, .031, brass)
    disk(c+Z*.027, .184, .022, ivory, 40)
    ring(c+Z*.044, .179, .007, gold)
    for i in range(21):
        d = ray(radians(-40+i*13))
        pipe([c+d*(.106 if i % 5 == 0 else .128)+Z*.045, c+d*.16+Z*.045],
             .007 if i % 5 else .011, ruby if i <= 4 else iron)
    jewel(c+Z*.057+ray(angle)*.045, angle, .1, .018, .009, ruby)
    disk(c+Z*.065, .029, .022, iron, 12)
    disk(c+Z*.08, .014, .009, gold, 10)
    for i in (-1, 0, 1):
        rect(x+i*.028, y-.082, .016, .028, .04, .046, ink)


def scroll(x, y, z, sign, scale):
    # Hammered S-scroll with a diminishing terminal.
    c = V((x, y, z))
    path = [c+V((sign*t, .112*sin(t*pi/.57), 0))*scale for t in (i*.038 for i in range(16))]
    for i in range(1, 23):
        a = -.58-i*.242
        r = .135*(1-i*.039)
        path.append(c+V((sign*(.458+r*cos(a)), -.073+r*sin(a), 0))*scale)
    pipe(path, lambda t: .019*(1-.68*t), gold)
    disk(path[-1], .023, .023, brass, 10)
    for t in (3, 6, 9):
        jewel(path[t]+Y*.046, .85*sign, .07*scale, .025*scale, .019, brass)


def frame():
    rect(0, .2, 6.10, 4.20, -.5, -.27, iron, .14)
    rect(0, 0, 5.62, 3.42, -.29, -.111, ink, .1)
    for s in (-1, 1):
        rect(3.075*s, .2, .21, 4.32, -.55, -.24, bronze, .08)
        rect(2.95*s, .12, .32, 3.82, -.26, -.073, teal, .07)
        for d in (2.795, 3.116):
            pipe([V((s*d, -1.85, -.065)), V((s*d, 1.72, -.065))], .036, brass, 10)
        for i in range(9):
            y = (i-4)*.38
            stud(V((s*2.941, y, -.046)), .049)
            if i != 8:
                jewel(V((s*2.941, y+.19, -.057)), pi/2, .09, .045, .026, brass)
        for x in (2.04, 2.51):
            rect(s*x, -1.867, .33, .22, -.39, -.099, iron, .045)
            stud(V((s*x, -1.86, -.065)), .049)
        for i in range(3):
            rect(s*3.19, -.98+i*.98, .16, .22, -.48, -.138, brass, .05)
            rect(s*3.2, -.98+i*.98, .19, .095, -.49, -.106, iron)
        for i in range(2):
            scroll(s*(.09+i*.80), -1.815, -.052, s, .96)
        for i in range(3):
            scroll(s*(.48+i*.70), 1.934, -.184, s, .98)
        gauge(s*2.98, -1.86, 1.4+s*.65)
        gauge(s*2.98, 2.086, 1.8+s*1.02)
    rect(0, -1.84, 6.27, .245, -.52, -.083, teal, .08)
    for y, z in ((1.673, -.155), (2.29, -.208), (-1.704, -.088), (-1.96, -.092)):
        pipe([V((-3.11, y, z)), V((3.11, y, z))], .046, brass, 10)
        pipe([V((-3.11, y, z+.041)), V((3.11, y, z+.041))], .011, gold)
    for i in range(15):
        x, y = (i % 5-2)*1.1, (1-i//5)*1.1
        disk(V((x, y, -.11)), .505, .013, bronze, 32)
        if i % 5 < 4 and i < 10:
            c = V((x+.55, y-.55, -.066))
            jewel(c, 0, .167, .167, .041, bronze)
            stud(c+Z*.046, .055)
    # The hero crest caps a stepped arched pediment.
    for s in (-1, 1):
        line = [V((s*(.22+u*1.43), 2.30+.39*(1-u)**3, -.16)) for u in (i/18 for i in range(19))]
        pipe(line, .048, brass, 10)
        for i in range(6):
            disk(line[2+i*2]+Z*.051, .019, .021, gold, 10)
    c = V((0, 2.188, -.14))
    disk(c, .493, .17, iron, 60)
    ring(c+Z*.09, .464, .035, brass, 56)
    disk(c+Z*.096, .416, .033, teal, 56)
    for i in range(24):
        a = i*tau/24
        jewel(c+Z*.12+ray(a)*.297, a, .124 if i % 2 == 0 else .088, .036, .05, gold if i % 2 else hot)
    disk(c+Z*.134, .19, .079, hot, 40)
    ring(c+Z*.177, .191, .017, gold)
    disk(c+Z*.178, .142, .02, light, 40)
    for i in range(8):
        a = i*tau/8
        jewel(c+Z*.19+ray(a)*.083, a, .055, .025, .021, hot)
    # Rear gantry and sliding hoist guide leave the ladle's sweep clear.
    for x in (-2.93, -1.50):
        rect(x, 2.88, .104, 1.37, -.52, -.31, iron)
        rect(x, 2.87, .028, 1.37, -.314, -.29, brass)
        for y in (2.46, 3.24, 3.5):
            rect(x, y, .19, .076, -.55, -.268, brass)
    rect(-2.215, 3.36, 1.68, .184, -.46, -.21, bronze, .055)
    for y in (3.298, 3.422):
        rect(-2.215, y, 1.74, .045, -.22, -.159, gold)
    finish("CastingFrame")


def cw(pt, q):
    x, y = pt
    return ((x, y), (y, -x), (-x, -y), (-y, x))[q % 4]


def bank(span, margin):
    # Inner boundary of one continuous island between successive open ports.
    if span == 2:
        return [(margin, .5), (margin, -.5)]
    sign = 1 if span == 1 else -1
    radius = .3-sign*margin
    return [(margin, .5)]+[(sign*(.3-radius*cos(a)), .3-radius*sin(a))
                            for a in (i*pi/24 for i in range(13))]+[(.5*sign, margin*sign)]


def tile(kind, ports):
    corners = [(.214, .5), (.5, .214)]
    outline = [cw(pt, k) for k in range(4) for pt in corners]
    plate(outline[::-1], -.15, .072, char, .018)
    plate([(x*.992, y*.992) for x, y in outline[::-1]], .067, .104, ink)
    for i, q in enumerate(ports):
        span = (ports[(i+1) % len(ports)]-q) % 4
        edge = [cw(p, k) for k in range(q, q+span) for p in corners]
        path = [cw(p, q) for p in bank(span, .137)]
        plate(path+edge[::-1], .101, .185, stone, .019)
        for margin, width, paint in ((.17, .023, brass), (.2, .0065, bronze)):
            pipe([V((*cw(p, q), .186)) for p in bank(span, margin)], width, paint, 8)
        for k in range(q, q+span):
            a, b = (V((*cw((x*.925, y*.925), k), .183)) for x, y in corners)
            pipe([a, b], .009, bronze)
            stud(V((*cw((.282, .282), k), .189)), .026)
        if span >= 2:
            jewel(V((*cw((.348, 0), q), .186)), -q*pi/2, .086, .049, .019, bronze)
            jewel(V((*cw((.348, 0), q), .206)), -q*pi/2, .043, .019, .009, gold)
    obj = finish("Tile"+kind)
    assert max(hypot(v.co.x, v.co.z) for v in obj.data.vertices) < .545
    if kind in ("Straight", "Corner"):
        # A shallow convex meniscus in a real recess. UV.x follows arc length,
        # so either port can be the leading edge without splitting the elbow.
        if kind == "Straight":
            stations = [(0, .5, 0, 0), (0, -.5, 0, 1)]
        else:
            length = .4+.3*pi/2
            stations = [(0, .5, 0, 0)]
            for j in range(17):
                a = j*pi/32
                stations.append((.3-.3*cos(a), .3-.3*sin(a), a, (.2+.3*a)/length))
            stations.append((.5, 0, pi/2, 1))
        profile = [(-.134, .122), (-.112, .136), (-.078, .15), (0, .158),
                   (.078, .15), (.112, .136), (.134, .122)]
        n = len(profile)
        positions = [V((x+w*cos(a), y+w*sin(a), h)) for x, y, a, u in stations for w, h in profile]
        coords = [(u, w/.268+.5) for x, y, a, u in stations for w, h in profile]
        add(positions, [(j, j+n, j+n+1, j+1) for j in range(len(positions)-n) if (j+1) % n],
            channel, coords)
    else:
        # Reserved junction inserts. The current Trials model routes two ports.
        border = []
        for i, q in enumerate(ports):
            span = (ports[(i+1) % len(ports)]-q) % 4
            border.extend(cw(pt, q) for pt in bank(span, .135))
        plate(border[::-1], .108, .153, channel, .008)
    finish("Glass"+kind)


def indicators():
    for s in (-1, 1):
        for d in (-1, 1):
            # Leave the middle of each side free for flowing glass.
            path = [V((s*x, d*y, 0)) for x, y in ((.178, .57), (.49, .57), (.57, .49), (.57, .178))]
            pipe(path, .03, ivory, 8)
            jewel(V((s*.524, d*.524, .017)), 0, .064, .064, .021, ivory)
    finish("SelectionFrame")
    for s in (-1, 1):
        for d in (-1, 1):
            pipe([V((s*x, d*y, 0)) for x, y in ((.214, .51), (.368, .51), (.51, .368), (.51, .214))],
                 .04, ruby, 8)
    finish("BlockedFrame")
    rect(0, 0, .164, .103, -.022, .0, hot)
    rect(0, 0, .046, .103, -.002, .005, light)
    finish("GlassBridge")


def ladle():
    # Flared ceramic bowl, pinched into a V at +X. Project the oval mouth
    # towards the player. Body, lip and glass share a single trunnion.
    def bowl(profile, paint, closed=False):
        rows = []
        for y, r, pinch in profile:
            row = []
            for i in range(56):
                a = i*tau/56
                t = max(0, cos(a))**26*pinch
                row.append(V((r*cos(a)+.15*t, y-.295*r*sin(a)-.13*t, .50*r*sin(a))))
            rows.append(row)
        # The successive rows advance up +Y, so wind the XZ rings clockwise.
        sweep([row[::-1] for row in rows], paint, closed)

    bowl([(-.38, .275, 0), (-.35, .344, 0), (-.24, .422, 0), (.055, .497, .17),
          (.27, .512, .93), (.337, .492, 1), (.336, .436, 1), (.25, .422, .72),
          (-.25, .328, 0), (-.292, .24, 0)], iron)
    bowl([(.245, .513, .93), (.302, .533, 1), (.35, .508, 1), (.36, .44, 1),
          (.321, .426, 1), (.255, .48, .93)], brass, True)
    bowl([(.312, .439, 1), (.348, .443, 1), (.354, .385, .77)], hot)
    bowl([(.356, .358, .6), (.361, .326, .5)], light)
    bowl([(-.304, .39, 0), (-.25, .435, 0), (-.208, .448, 0),
          (-.195, .415, 0), (-.28, .366, 0)], bronze, True)
    for y, r in ((-.236, .443), (.103, .525), (.168, .537)):
        bowl([(y-.015, r-.026, .35 if y > 0 else 0), (y, r, .35 if y > 0 else 0),
              (y+.021, r-.008, .35 if y > 0 else 0), (y+.015, r-.05, 0)], gold, True)
    for i in range(9):
        a = (i+1)*pi/10
        # Follow the oval wall. The pins enter the casting behind each head.
        axis = V((.5*cos(a), 0, sin(a))).normalized()
        p = V((.462*cos(a), -.119, .231*sin(a)))
        disk(p-axis*.016, .032, .059, bronze, 10, axis)
        disk(p+axis*.02, .024, .022, gold, 10, axis)
    disk(Z*.252-Y*.068, .137, .052, bronze, 28)
    disk(Z*.283-Y*.068, .107, .028, teal, 26)
    for i in range(8):
        jewel(Z*.303-Y*.068+ray(i*pi/4)*.063, i*pi/4, .034, .016, .02, gold)
    disk(Z*.309-Y*.068, .04, .021, hot)
    # Molten lip terminates exactly at the animation anchor.
    pipe([V((.386, .32, 0)), V((.52, .292, 0)), V((.609, .25, 0)), V((.65, .20, 0))],
         lambda t: .068-.016*t, hot, 12)
    pipe([V((.399, .364, .029)), V((.537, .334, .029)), V((.648, .229, .029))], .019, light, 8)
    ring(V((-.576, .03, 0)), .142, .036, brass, 28)
    disk(V((-.46, .03, 0)), .079, .145, bronze, 12, X)
    finish("PourLadle", V((-2.2, 2.48, .29)))
    # A fixed rail carries a sliding bearing behind the rotating bowl.
    rect(0, .41, .128, .88, -.432, -.396, iron)
    rect(0, .52, .042, .64, -.397, -.376, gold)
    rect(0, .88, .407, .292, -.434, -.34, iron, .047)
    for x in (-.107, .107):
        disk(V((x, .88, -.324)), .076, .084, brass, 18)
        stud(V((x, .88, -.274)))
    disk(V((0, 0, -.326)), .09, .281, bronze)
    finish("Bearing", V((-2.2, 2.48, .29)))
    # Axial unit stream, with a narrow waist and an impact flare.
    turn(O, [(0, .051), (.13, .064), (.6, .042), (.9, .047), (1, .079)], hot, 20, -Y)
    turn(Z*.048, [(0, .014), (.17, .019), (.62, .012), (1, .019)], light, 10, -Y)
    finish("PourStream")


def mould():
    c = V((3.7, -1.1, .1))
    disk(-Z*.133, .78, .26, iron, 64)
    ring(Z*.01, .765, .042, bronze, 72)
    disk(Z*.028, .745, .084, teal, 72)
    ring(Z*.087, .739, .021, gold, 72)
    ring(Z*.081, .678, .018, brass, 64)
    disk(Z*.075, .65, .039, ink, 72)
    ring(Z*.113, .369, .026, gold, 64)
    disk(Z*.105, .339, .04, bronze, 56)
    for k in range(48):
        a = k*tau/48
        if k % 4 == 0:
            stud(ray(a)*.708+Z*.093, .022)
        else:
            jewel(ray(a)*.709+Z*.084, a, .018, .034, .016, gold)
    for k in range(12):
        a = k*tau/12
        jewel(ray(a)*.516+Z*.097, a, .14, .111, .035, brass)
        jewel(ray(a+pi/12)*.548+Z*.1, a+pi/12, .079, .027, .021, gold)
    # Narrow throat between tile 14 and the mould's western rim.
    rect(-.809, 0, .274, .264, -.017, .098, ink)
    for s in (-1, 1):
        rect(-.809, s*.139, .274, .044, .01, .138, brass)
    finish("SunMould", c)
    rect(-.842, 0, .32, .166, .101, .143, hot)
    rect(-.842, 0, .32, .05, .139, .15, light)
    finish("MouldInlet", c)
    turn(O, [(.127, .323), (.144, .335), (.159, .314), (.185, .235), (.199, .089)], channel, 64)
    finish("SunHeart", c)
    for k in range(12):
        a = k*tau/12
        jewel(ray(a)*.516+Z*.135, a, .119, .083, .041, channel)
    finish("SunRays", c)
    ring(Z*.16, .283, .009, gold, 56)
    for k in range(12):
        a = k*tau/12
        jewel(ray(a)*.205+Z*.194, a, .068, .028, .018, brass)
    disk(Z*.203, .129, .018, gold, 48)
    disk(Z*.216, .107, .017, bronze, 44)
    jewel(Z*.23, 0, .104, .046, .024, gold)
    jewel(Z*.231, pi/2, .104, .046, .024, gold)
    disk(Z*.256, .031, .017, aqua, 18)
    finish("SunChasing", c)


def check_clearance():
    """Sample the travel against the actual triangle surfaces, including trim."""
    from mathutils.bvhtree import BVHTree

    def tree(name, pos, angle=0):
        data = parts[name].data
        tr = Matrix.Translation(point(pos)) @ Matrix.Rotation(-angle, 4, "Y")
        return BVHTree.FromPolygons([tr @ v.co for v in data.vertices],
                                   [p.vertices[:] for p in data.polygons])

    frame = tree("CastingFrame", O)
    mould = tree("SunMould", (3.7, -1.1, .1))
    for i in range(39):
        t = i/38
        pivot = (-2.2-t*(.65*cos(radians(76))+.2*sin(radians(76))), 2.48, .29)
        pot = tree("PourLadle", pivot, -radians(76)*t)
        assert not pot.overlap(frame), ("Casting frame hits ladle", i)
        assert not tree("Bearing", pivot).overlap(frame), ("Bearing touches frame", i)
    for kind in ("TileStraight", "TileCorner"):
        for i in range(19):
            angle = radians(5*i)
            for x, y in ((-2.2, 1.1), (2.2, -1.1), (0, 0)):
                stone = tree(kind, (x, y, .05), angle)
                assert not stone.overlap(frame), (kind, i, x, y, "frame")
                assert not stone.overlap(mould), (kind, i, x, y, "mould")


def proof(path):
    """Lay out the starting board as a render-only instance test."""
    check_clearance()
    scene = bpy.context.scene
    for name, ob in parts.items():
        ob.hide_render = name.startswith(("Tile", "Glass")) or name in ("MouldInlet", "PourStream")
    for i, (kind, q) in enumerate(zip("BSBBS" "SBSBS" "BSBSS", (1,0,2,0,0,1,3,1,1,1,2,0,3,1,0))):
        for prefix in ("Tile", "Glass"):
            ob = parts[prefix+("Corner" if kind == "B" else "Straight")].copy()
            scene.collection.objects.link(ob)
            ob.hide_render = False
            ob.location = point(((i % 5-2)*1.1, (1-i//5)*1.1, .05))
            ob.rotation_euler.y = q*pi/2
    for name, depth in (("SelectionFrame", .37), ("BlockedFrame", .31)):
        parts[name].location = point((-2.2, 1.1, depth))
    if "--pour" in sys.argv:
        angle = radians(76)
        for name in ("PourLadle", "Bearing"):
            parts[name].location.x -= .65*cos(angle)+.20*sin(angle)
        parts["PourLadle"].rotation_euler.y = angle
        stream = parts["PourStream"]
        stream.hide_render = False
        stream.location = point((-2.2, 2.48-.65*sin(angle)+.2*cos(angle), .29))
        drop = point((-2.2, 1.6, .21))-stream.location
        stream.rotation_euler = point(-Y).rotation_difference(drop).to_euler()
        stream.scale.z = drop.length
    world = bpy.data.worlds.new("Smoke")
    scene.world = world
    world.color = (.052, .035, .055)
    for location, color, size, watts in [
        ((-3, 4, 5), (1, .72, .49), 4.2, 640),
        ((4, 1, 3), (.51, .87, 1), 4, 450),
        ((1, -3, 1), (1, .43, .17), 2.7, 185),
    ]:
        bpy.ops.object.light_add(type="AREA", location=point(location))
        obj = bpy.context.object
        obj.data.energy, obj.data.color, obj.data.size = watts, color, size
        obj.rotation_euler = (-obj.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add(location=point((.45, .5, 10.2)))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (point((.45, .52, 0))-cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 42
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 5
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1560, 1080
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


frame()
for kind, ports in (("Straight", [0, 2]), ("Corner", [0, 1]), ("Tee", [0, 1, 3]), ("Cross", [0, 1, 2, 3])):
    tile(kind, ports)
indicators()
ladle()
mould()
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                          export_animations=False, export_cameras=False, export_lights=False,
                          export_materials="EXPORT", export_texcoords=True, export_normals=True)
if "--proof" in sys.argv:
    proof(Path(sys.argv[sys.argv.index("--proof")+1]))

