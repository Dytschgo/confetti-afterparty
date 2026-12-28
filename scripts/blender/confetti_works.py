"""Confetti Works hero models. Run with Blender 5.3 --background --factory-startup --python.
Coordinates are Godot metres, Y up. Named mesh origins are gameplay pivots.
For a targeted export append e.g. -- valley_detonator dynamite_trunk.
"""
import sys
import re
from random import Random
from math import cos, sin, pi, tau, sqrt, exp
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import box, beam, cylinder, lathe, material, merge, mesh, tube_ring, bevel

OUT = Path(__file__).resolve().parents[2] / "game/factory/valley/assets"
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
SIDES = (-1, 1)


# Layout is also the runtime source of truth. Flag survey changes on export.
SURVEY = (OUT.parent / "layout.gd").read_text(encoding="utf-8")


def const(key):
    return re.search(r"^const " + key + r" := (.*)$", SURVEY, re.M)[1]


SITES = [tuple(map(float, coords.split(","))) for coords in re.findall(r"Vector3\(([^)]+)\)", const("SITES"))]
BRIDGES = list(map(float, const("BRIDGES").strip("[]").split(",")))
LANE, GATE, BAY = map(lambda k: float(const(k)), ("ROAD_HALF", "GATE_Z", "BAY"))
RIVER, CANAL = float(const("RIVER_HALF")), float(const("CANAL_HALF"))
OUTLETS = [(x - (8 if x > 0 else -8), y, z + float(const("OUTFALL_Z"))) for x, y, z in SITES]
ROADS = [(x-LANE, z+GATE, x+LANE, 8) for x, _, z in SITES]
ROADS += [(x-6, 18, x+6, 75) for x in BRIDGES] + [(-54, 8, 54, 18), (-50, 38, 50, 48)]
CHANNELS = [(-RIVER, -92, RIVER, max(z for _, _, z in OUTLETS)+CANAL)]
for x, _, z in OUTLETS:
    edge = RIVER if x > 0 else -RIVER
    cap = x + (CANAL if x > 0 else -CANAL)
    CHANNELS.append((min(edge,cap), z-CANAL, max(edge,cap), z+CANAL))


def road_clearance(x, z):
    return min(sqrt(max(a-x, 0, x-c)**2 + max(b-z, 0, z-d)**2) for a,b,c,d in ROADS)


def survey():
    assert len(SITES) == 4 and GATE == 9 and LANE < 4-.417-.057
    for i, (x,y,z) in enumerate(SITES):
        assert (ROADS[i][0]+ROADS[i][2])/2 == x and ROADS[i][1] == z+GATE
        assert min(9,max(0,(-z-GATE-36)*.5)) == y
        assert all(i == j or abs(x-other[0]) > 14+LANE for j, other in enumerate(SITES))
        assert x % BAY == 0 and z+GATE < float(const("ARCADE_Z"))-1.6
        # The impost extends to 4.58. Bound the entire polygonal intrados
        # conservatively by the smallest keystone radius minus chord error.
        local = LANE*12/BAY
        clear = (4.58-local)*BAY/12
        head = 3+sqrt(4.49**2-local**2)-.06
        assert clear >= 2.2 and head >= 4.5
        a,b,c,d = CHANNELS[i+1]
        ox,oy,oz = OUTLETS[i]
        assert a <= ox-1.5 and ox+1.5 <= c and b <= oz-.7 and oz+.7 <= d
        assert (a == RIVER or c == -RIVER) and b >= CHANNELS[0][1] and d <= CHANNELS[0][3]
        assert b >= z+GATE and (d <= -54 if oy else b >= -36)
        print("SURVEY",i,"threshold", (x,y,z+GATE),"pier margin",round(clear,2),
              "headroom",round(head,2),"outfall",OUTLETS[i], "channel",CHANNELS[i+1],flush=True)


def verify_arcade(obj):
    # Check the exported triangles, including the keystone and mouldings.
    # Intersect every edge with the two road edges in the scaled bay.
    half = LANE*12/BAY
    floor = .06
    head = float("inf")
    margin = float("inf")
    for f in obj.data.polygons:
        pts = [obj.matrix_world @ obj.data.vertices[k].co for k in f.vertices]
        for a,b in zip(pts,pts[1:]+pts[:1]):
            if abs(a.x) <= half:
                head = min(head, a.z-floor)
            if a.z < 3.08:
                margin = min(margin, abs(a.x)*BAY/12-LANE)
            for edge in (-half, half):
                if min(a.x,b.x) < edge < max(a.x,b.x):
                    head = min(head,a.z+(b.z-a.z)*(edge-a.x)/(b.x-a.x)-floor)
    assert margin >= 2.2 and head >= 4.5, (margin, head)
    print("SURVEY exported arcade pier margin %.3f m, headroom %.3f m" % (margin,head),flush=True)


def palette():
    global gold, brass, bronze, ink, iron, teal, red, lamp, leather, chrome, rubber
    gold = material("Sunlit gold", "ffd582", .54, .24, .09)
    brass = material("Hammered brass", "e79a3b", .57, .31, .06)
    bronze = material("Aged bronze", "854123", .43, .35)
    ink = material("Recesses", "20121c", .12, .46)
    iron = material("Blue iron", "213945", .44, .33)
    teal = material("Bottle green enamel", "008473", .32, .23)
    red = material("Oxblood lacquer", "a31531", .28, .27)
    lamp = material("Incandescent", "ffe6a1", .08, .19, 2.5)
    leather = material("Chestnut leather", "963822", .05, .44)
    chrome = material("Polished nickel", "dee6e8", .66, .19)
    rubber = material("Vulcanised rubber", "151421", .05, .58)


def finish(name, origin=(0, 0, 0)):
    parts = [o for o in bpy.context.scene.objects if not o.get("finished")]
    obj = merge(name, parts, origin)
    obj["finished"] = True


def oval(p, radii, mat, n=16):
    # Smooth ellipsoid with a single vertex at each pole.
    p = V(p)
    rx, ry, rz = radii
    rows = n // 2
    verts = [p - Z * rz, p + Z * rz]
    faces = []
    for j in range(1, rows):
        a = pi * j / rows
        for i in range(n):
            b = tau * i / n
            verts.append(p + V((rx * cos(b) * sin(a), ry * sin(b) * sin(a), -rz * cos(a))))
            k = 2 + (j - 1) * n + i
            h = 2 + (j - 1) * n + (i + 1) % n
            if j == 1:
                faces.append((0, h, k))
            else:
                faces.append((k - n, h - n, h, k))
            if j == rows - 1:
                faces.append((1, k, h))
    return mesh("Repousse", verts, faces, mat, True)


def pipe(points, width, mat, n=8):
    points = list(map(V, points))
    verts, faces = [], []
    u = (points[1] - points[0]).orthogonal().normalized()
    for j, p in enumerate(points):
        d = (points[min(j + 1, len(points) - 1)] - points[max(j - 1, 0)]).normalized()
        v = d.cross(u).normalized()
        u = v.cross(d)
        for i in range(n):
            a = tau * i / n
            verts.append(p + width * (u * cos(a) + v * sin(a)))
            k, h = j * n + i, j * n + (i + 1) % n
            if j:
                faces.append((k - n, h - n, h, k))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))])
    return mesh("Piping", verts, faces, mat, True)


def solid(name, points, depth, mat, edge=0):
    # XY polygon, counterclockwise as seen from positive Z.
    n = len(points)
    vertices = [V(p) + Z * (s * depth / 2) for s in SIDES for p in points]
    faces = [tuple(reversed(range(n))), tuple(range(n, n * 2))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, j + n, i + n))
    obj = mesh(name, vertices, faces, mat)
    bevel(obj, edge)
    return obj


def sun(center, radius, ornate=True, *, miniature=False):
    def at(x, y, z):
        return V(center) + V((x, y, z)) * radius

    for i in range(24):
        a = i * tau / 24
        ray, side = V((sin(a), cos(a), 0)), V((cos(a), -sin(a), 0))
        tip = 1.64 if i % 2 == 0 else 1.31
        root = ray * .87
        points = [root - side * .218, root + side * .218, ray * tip, ray * 1.01 + Z * .312,
                  ray * .98 - Z * .18]
        obj = mesh("Faceted sunbeam", [at(*p) for p in points],
                   [(0, 1, 3), (1, 2, 3), (2, 0, 3), (1, 0, 4), (2, 1, 4), (0, 2, 4)], brass)
        obj.data.materials.append(gold if i % 2 == 0 else bronze)
        obj.data.polygons[1].material_index = 1
        if not miniature:
            bevel(obj, radius * .012)
    rim_sides = 32 if miniature else 64
    cylinder("Bezel", center, Z, radius, .23 * radius, bronze, rim_sides)
    for r, z, w, mat in [(.99, .10, .044, brass), (.934, .14, .026, gold), (.90, .13, .018, bronze)]:
        tube_ring("Milled border", at(0, 0, z), Z, radius * r, radius * w, mat, rim_sides)
    if ornate:
        for i in range(48):
            a = tau * (i + .5) / 48
            oval(at(.963 * sin(a), .963 * cos(a), .145), [.016 * radius] * 3, gold, 8)

    # One continuous relief, including cheekbones, chin, eye sockets and a projecting nose.
    def relief(x, y):
        u = abs(x)

        def dome(cx, cy, w, h):
            return exp(-((u - cx) / w)**2 - ((y - cy) / h)**2)

        return (.105 + .31 * sqrt(max(0, 1 - (x*x + y*y) / .87))
                + .147 * dome(.51, -.086, .235, .203)
                + .075 * dome(.368, .27 - 2.65*(u-.36)**2, .204, .065)
                - .063 * dome(.507, -.152, .043, .095)
                - .042 * dome(.07, -.32 + .69*x*x, .397, .049)
                + .075 * dome(0, -.52, .29, .12)
                - .052 * dome(.355, .19, .25, .12) + .07 * dome(.32, .37, .27, .105)
                + .11 * dome(0, .13, .094, .26) + .16 * dome(0, -.035, .14, .105)
                + .054 * dome(.12, -.07, .057, .06))

    verts, faces = [at(0, 0, relief(0, 0))], []
    rows, cols = (16, 40) if miniature else (38, 96) if ornate else (20, 56)
    for j in range(rows):
        for i in range(cols):
            a, r = tau * i / cols, .925 * (j + 1) / rows
            x, y = r * cos(a), r * sin(a)
            verts.append(at(x, y, relief(x, y)))
            k, h = 1 + j * cols + i, 1 + j * cols + (i + 1) % cols
            faces.append((k - cols, k, h, h - cols) if j else (0, k, h))
    mesh("Smiling relief", verts, faces, brass, True)

    def trace(xs, fn, thickness, mat):
        samples = xs[::2] if miniature else xs
        pipe([at(x, fn(x), relief(x, fn(x)) + .009) for x in samples], thickness * radius, mat,
             6 if miniature else 8)

    for sign in SIDES:
        xs = [sign * (.17 + .39 * j / 16) for j in range(17)]
        trace(xs, lambda x: .283 - 2.65 * (abs(x) - .36)**2, .019, gold)
        trace(xs, lambda x: .23 - 2.65 * (abs(x) - .36)**2, .034, ink)
        trace(xs, lambda x: .41 - 2.15 * (abs(x) - .34)**2, .031, bronze)
        trace(xs, lambda x: .456 - 2.15 * (abs(x) - .34)**2, .017, gold)
        oval(at(sign * .098, -.093, relief(.098, -.093)), V((.039, .018, .016)) * radius, bronze, 10)
    trace([j / 40 for j in range(-21, 22)], lambda x: -.32 + .69 * x*x, .039, ink)
    trace([j / 40 for j in range(-13, 14)], lambda x: -.38 + .77 * x*x, .028, gold)


def emblem():
    sun((0, 0, 0), 1)
    finish("SolarCrest")


def trunk_latch():
    # A hinged brass hasp sits over the darker iron plate between the panels.
    shield = [(0,-.35),(.23,-.22),(.28,.036),(.233,.224),(-.233,.224),(-.28,.036),(-.23,-.22)]
    for scale, z, depth, paint in [(1.14,.865,.08,iron), (1,.927,.08,gold), (.85,.973,.032,bronze)]:
        solid("Hasp", [(x*scale,.925+y*scale,z) for x,y in shield], depth, paint, .013)
    for i in (-1, 0, 1):
        cylinder("Lock hinge", (i*.172,1.145,.975), X, .065, .165, brass if i else gold, 12)
    cylinder("Escutcheon", (0,.902,.993), Z, .161, .032, brass, 28)
    tube_ring("Lock lip", (0,.902,1.012), Z, .149, .013, gold, 28)
    cylinder("Keyhole", (0,.944,1.014), Z, .06, .021, ink, 24, False)
    solid("Slot", [(-.052,.808,1.015),(.052,.808,1.015),(.017,.932,1.015),(-.017,.932,1.015)], .013, ink)
    for x,y in [(-.183,1.012),(.183,1.012),(0,.708)]:
        oval((x,y,.998), (.024,.024,.015), gold, 8)


def padded_lining(velvet):
    # Diamond quilting between the velvet welt and the cast sun. The upper
    # edge of each column follows the curve of the lid.
    points, faces = [], []
    for j in range(25):
        t = j/24
        for i in range(49):
            x = (i/24-1)*1.249
            y = 1.26+t*(1.208+.344*sqrt(1-(x/1.269)**2))
            height = abs(sin((i+j)*pi/8)*sin((i-j)*pi/8))
            points.append((x,y,-.647+.06*height))
            k = j*49+i
            if i and j:
                faces.append((k-50,k-49,k,k-1))
            if i%4 == j%4 == 0 and (i+j)%8 == 0 and 0 < i < 48 and 0 < j < 24 and abs(x) > .56:
                oval((x,y,-.634), (.024,.024,.021), gold, 8)
    mesh("Quilted velvet", points, faces, velvet, True)
    pipe([points[0], *points[-49:], points[48]], .021, gold)


def trunk():
    velvet = material("Tufted velvet", "650b26", 0, .79)
    box("Chest", (0, .61, 0), (2.73, 1.19, 1.65), red, .09)
    for y in (.13, 1.17):
        box("Brass binding", (0, y, 0), (2.82, .135, 1.73), brass, .041)
        box("Bright edge", (0, y + .047, 0), (2.83, .024, 1.75), gold, .01)
    for x in (-1.295, -.81, .81, 1.295):
        box("Corner band", (x, .64, 0), (.133, 1.19, 1.71), brass, .023)
        for y in (.16, .34, .88, 1.12):
            oval((x, y, .865), (.047, .047, .029), iron, 8)
        box("Strap inlay", (x,.61,.858), (.026,.385,.012), gold, 0)
    for s in SIDES:
        for z in (-.79, .79):
            box("Foot", (s * 1.25, .16, z), (.32, .32, .2), brass, .056)
        pipe([(1.36*s, .8, -.32), (1.51*s, .78, -.32), (1.54*s, .5, -.24),
              (1.54*s, .5, .24), (1.51*s, .78, .32), (1.36*s, .8, .32)], .047, gold)
        for z in (-.32, .32):
            cylinder("Handle mount", (s*1.385, .8, z), X, .12, .083, bronze)
        # Embossed diamonds on the narrow outer boards and stepped lines
        # that lead from the lock out to the straps.
        x = s*1.053
        for dx, dy, z, paint in [(.15,.36,.836,bronze),(.119,.293,.852,gold),(.082,.19,.866,red)]:
            solid("Lozenge", [(x+u,.648+v,z) for u,v in [(0,-dy),(dx,0),(0,dy),(-dx,0)]], .024, paint, .005)
        oval((x,.648,.887), (.039,.039,.021), gold, 8)
        for i in range(3):
            box("Pinstripe", (s*(.50-.031*i),.396+.067*i,.832), (.411-.062*i,.024,.023), gold, .006)
        pipe([(s*.343,.733,.836), (s*.537,.733,.836), (s*.677,.873,.836),
              (s*.677,1.053,.836), (s*.359,1.053,.836)], .016, gold, 6)
    trunk_latch()
    for i in range(11):
        oval(((i-5)*.23, 1.24, 0), (.145, .091, .75), velvet, 12)
    for inset, z, depth, mat in [(0, -.91, .32, brass), (.075, -.74, .091, gold), (.13, -.68, .06, velvet)]:
        w = 1.4 - inset
        lid = [(-w, 1.2, z), (w, 1.2, z)]
        lid += [(w*cos(i*pi/28), 2.48+(.49-inset)*sin(i*pi/28), z) for i in range(29)]
        solid("Vaulted lid", lid, depth, mat, .024)
    padded_lining(velvet)
    for i in range(-6, 7):
        x = .185*i
        oval((x, 2.48+.43*sqrt(1-(x/1.32)**2), -.677), [.032]*3, bronze, 10)
    sun((0, 2.04, -.582), .478, False)
    finish("TreasureChest")

    glow = material("Scarlet glow", "ff112b", .16, .25, 1.35)
    pivot = V((.67, 1.98, .5))
    for i in range(6):
        q = pivot + .219 * V((cos(i*tau/6), 0, sin(i*tau/6)))
        cylinder("Scarlet paper", q, Y, .112, .85, glow)
        cylinder("Cap", q + Y*.427, Y, .094, .024, red, 16)
        for s in SIDES:
            cylinder("Wrapper seam", q + Y*(s*.384), Y, .114, .026, red, 16, False)
    for y in (-.24, .24):
        cylinder("Binding", pivot + Y*y, Y, .337, .092, bronze, 36)
        tube_ring("Braid", pivot + Y*y, Y, .337, .021, gold)
    cylinder("Seal", pivot + Z*.32, Z, .179, .053, gold, 32)
    cylinder("Wax", pivot + Z*.35, Z, .153, .021, red, 28)
    # A folded eight-point spark on the pickup matches the lit fuse.
    for i in range(8):
        a = i*tau/8
        d = V((cos(a), sin(a), 0))
        side = Z.cross(d)
        root = pivot + Z*.364
        mesh("Spark", [root, root+d*.06-side*.03, root+d*(.14 if i%2 == 0 else .107),
                       root+d*.06+side*.03, root+Z*.038],
             [(0,1,4),(1,2,4),(2,3,4),(3,0,4)], lamp)
    pipe([pivot + V((.26*t*t, .415+.225*sin(t*2.05), 0)) for t in [j/12 for j in range(13)]], .033, ink)
    oval(pivot + V((.26, .614, 0)), [.066]*3, lamp)
    finish("Pickup", pivot)


def collector():
    box("Running board", (0, .52, 0), (2.33, .285, 3.68), iron, .1)
    box("Gold skirt", (0, .62, 0), (2.45, .093, 3.75), brass, .042)
    box("Coach", (0, .816, 0), (2.2, .46, 3.57), teal, .15)
    for s in SIDES:
        # Rolled mudguards with a raised pinstripe along the outer edge.
        for end in SIDES:
            hub = V((1.116*s, .513, end*1.174))
            tube_ring("Tyre", hub, X, .378, .127, rubber, 40, 12)
            cylinder("Wheel", hub, X, .31, .216, teal, 36)
            tube_ring("Sidewall", hub+X*s*.125, X, .38, .018, chrome)
            tube_ring("Rim", hub+X*s*.122, X, .289, .025, gold)
            cylinder("Hub", hub, X, .124, .30, brass)
            for j in range(10):
                a = j*tau/10
                p = hub + X*s*.12
                beam("Wire wheel", p, p + .27*V((0, sin(a), cos(a))), .024, .032, gold)
            verts, faces, stripe = [], [], []
            for i in range(25):
                a = -.30 + i*(pi+.60)/24
                d = V((0, sin(a), cos(a)))
                for j, (x, r) in enumerate([(-.25,.565), (.25,.565), (.26,.62), (.20,.69), (0,.715), (-.25,.68)]):
                    verts.append(hub + X*x + d*r)
                    if i:
                        k, h = i*6+j, i*6+(j+1)%6
                        faces.append((k-6, h-6, h, k))
                stripe.append(hub + X*.25*s + d*.648)
            guard = mesh("Rolled fender", verts, faces, teal, True)
            for face in guard.data.polygons:
                face.flip()
            pipe(stripe, .023, gold)
        box("Step", (s*1.22,.475,0), (.38,.084,.97), gold, .04)
        for j in range(4):
            box("Tread", (s*(1.12+.072*j),.526,0), (.037,.03,.87), rubber, .013)
        pipe([(s*1.07,.9,-.67), (s*1.07,1.15,-.5), (s*1.07,1.15,.65),
              (s*1.07,.97,.83)], .046, gold)
    for end in SIDES:
        hood = V((0, 1.013, end*1.31))
        box("Bonnet", hood, (1.96,.685,1.18), teal, .209)
        oval(hood + Y*.277, (.9,.14,.58), teal, 28)
        pipe([hood + V((0, .431-.12*t*t, t*end*.549)) for t in [j/10 for j in range(-10,11)]], .025, gold)
        box("Radiator", (0,.99,1.886*end), (1.054,.685,.114), brass, .054)
        box("Grille", (0,.99,1.936*end), (.958,.606,.087), rubber, .041)
        for j in range(5):
            box("Nickel fins", (0, .778+.104*j, 1.991*end), (.902,.044,.049), chrome, .018)
        cylinder("Crest", (0,1.257,2.019*end), Z, .079, .04, gold)
        box("Bumper", (0,.596,end*1.987), (2.57,.14,.24), gold, .063)
        for s in SIDES:
            head = V((.812*s,1.081,1.855*end))
            oval(head, (.253,.253,.23), brass, 20)
            tube_ring("Headlight", head+Z*end*.162, Z, .198, .035, gold)
            oval(head+Z*end*.183, (.19,.19,.083), lamp)
            cylinder("Marker", head-Y*.32, Z, .076, .198, red if end == 1 else lamp)
            beam("Fork", (s*1.08,.54,end*1.65), (s*1.32,.391,end*2.25), .091,.084,iron)
    box("Seat", (0,1.072,.275), (1.936,.264,.91), leather, .115)
    box("Backrest", (0,1.399,.706), (1.93,.814,.267), bronze, .117)
    for j in range(-4,5):
        x = j*.207
        oval((x,1.48,.692), (.137,.386,.206), leather)
        oval((x,1.176,.185), (.131,.077,.387), leather)
        for end in SIDES:
            oval((x,1.5,.692+end*.206), [.033]*3, brass, 8)
    wheel = V((.428,1.701,-.365))
    axle = V((0,.81,.586)).normalized()
    pipe([wheel-axle*.84, wheel], .052, chrome)
    tube_ring("Steering wheel", wheel, axle, .378,.047,rubber,40,10)
    for j in range(3):
        a = j*tau/3
        beam("Steering spoke", wheel, wheel + .378*(X*cos(a)+axle.cross(X)*sin(a)), .048,.048,gold)
    cylinder("Horn", wheel, axle, .09,.136,brass)
    for j in range(25):
        cylinder("Trailing brush", ((j-12)*.093,.286,2.047), X,.276,.091,
                 leather if j%3 else bronze,16,False)
    finish("Coachwork")
    pivot = V((0,.39,-2.24))
    cylinder("Brush core", pivot, X,.315,3.08,rubber)
    for j in range(-16,17):
        cylinder("Bristle", pivot+X*j*.093, X,.383,.086, leather if j%2 else bronze,22,False)
    for j in range(8):
        pipe([pivot + X*(i*.097) + V((0,.38*cos(a),.38*sin(a)))
              for i in range(-16,17) for a in [j*tau/8+i*.081]], .02, rubber)
    for s in SIDES:
        cylinder("End cap", pivot+X*s*1.55, X,.261,.113,brass)
        cylinder("Bearing", pivot+X*s*1.605, X,.113,.105,gold)
    finish("SweeperRoller", pivot)


def loft(pink, frame):
    # Rolling stock from the mezzanine is split into coloured webs, threaded
    # alternately above and below the idlers. Local Z faces the entrance.
    stock = [pink] + [material("Paper "+rgb, rgb, .08, .4, .09) for rgb in
                      ("ff6241", "ffc126", "5ada86", "10c9f6", "9644ef")]
    runs = [(1.85,6.56), (5.1,5.86), (8.9,7.46), (12.75,6.21), (15.36,7.68)]
    for j,(x,y) in enumerate(runs):
        p = V((x,y,-.48))
        cylinder("Calender", p, Z,.59,3.77,pink if j%2 else brass,36)
        for side in SIDES:
            q = p+Z*1.97*side
            beam("Suspension",q,q+Y*(9.73-y),.24,.27,frame)
            for i in range(int((9.72-y)*3)):
                oval(q+Y*(i*.33)+Z*.14,[.049]*3,gold,8)
            cylinder("Drum cheek",q,Z,.72,.25,bronze,32)
            tube_ring("Brightwork",q+Z*.14,Z,.631,.067,gold,32)
            cylinder("Spindle",q+Z*.163,Z,.341,.31,frame,24)
            cylinder("Axle nut",q+Z*.35,Z,.193,.158,gold,6)
            for k in range(12):
                d = X*cos(k*pi/6)+Y*sin(k*pi/6)
                cylinder("Rivet",q+Z*.136+d*.49,Z,.052,.068,gold,8,False)
    # Two overlapping colour runs. Keep a clear sight line to the open arch.
    for route in range(2):
        guide = []
        for j,(x,y) in enumerate(runs):
            side = 1 if (j+route)%2==0 else -1
            for i in range(-4,5):
                a = .124*i
                guide.append(V((x+.636*sin(a),y+side*.636*cos(a),-.48)))
        path = []
        for i,p in enumerate(guide):
            if i and i%9 == 0:
                for step in range(1,10):
                    t = step/10
                    path.append((guide[i-1].lerp(p,t),sin(pi*t)))
            path.append((p,0))
        for lane in range(6):
            vertices, faces = [], []
            for i,(p,twist) in enumerate(path):
                for k in range(6):
                    u = (lane+(k/5)*.969)/6
                    dy = twist*((u-.5)*1.22-.46)+.034*sin(pi*k/5)
                    vertices.append(p+Z*((u-.5)*1.76+(.92 if route else -.92))+Y*dy)
                    n = len(vertices)-1
                    # Die-cut registration holes in the two margins of each web.
                    if i and k and not (k in (2,4) and i%3==1):
                        faces.append((n-7,n-1,n,n-6))
            m = stock[(lane+route*2)%6]
            m.use_backface_culling = False
            mesh("Satin web",vertices,faces,m,True)
            pipe(vertices[::6],.014,m,6)
    # Return manifold with a rolled elbow and bolted split flanges.
    x = -2.83
    path = [(x,.38,-3.66),(x,7.34,-3.66)]
    path += [(x+1.48*(1-cos(i*pi/20)),7.34+1.48*sin(i*pi/20),-3.66) for i in range(1,11)]
    path.append((16,8.82,-3.66))
    pipe(path,.41,frame,20)
    for height in (1.16,3.6,6.1):
        cylinder("Expansion joint",(x,height,-3.66),Y,.49,.31,brass)
    for x in (-.8,1.5,3.8,6.1,8.4,10.7,13,15.3):
        p = V((x,8.82,-3.66))
        cylinder("Bolted flange",p,X,.55,.18,brass)
        for i in range(8):
            a = i*pi/4
            cylinder("Stud",p+.47*(Y*cos(a)+Z*sin(a)),X,.048,.27,gold,6,False)


def press():
    pink = material("Fuchsia stock", "e81083", .09,.45,.06)
    edge = material("Cut edge", "ff71bc", .07,.38)
    frame = material("Petrol cast iron", "08515a", .42,.32)
    box("Sill", (0,.24,0), (7.52,.48,2.48), iron,.116)
    box("Sill edging", (0,.418,0), (7.53,.072,2.52), brass,.032)
    for s in SIDES:
        x = s*2.958
        box("Foot", (x,.67,0), (1.12,.54,2.85), frame,.127)
        box("Casting", (x,3.24,0), (.66,5.24,1.46), frame,.178)
        oval((x,5.8,0), (.34,.657,.722), frame)
        box("Inlay", (x,3.35,.724), (.41,4.82,.061), iron,.027)
        for dx in (-.208,.208):
            pipe([(x+dx,.95,.755),(x+dx,5.76,.755)],.026,brass)
        for j in range(11):
            oval((x,1.12+j*.438,.762), [.057]*3,gold,8)
        for y in (.93,3.62,5.95):
            box("Flange", (x,y,0), (.79,.155,1.59), brass,.048)
        pipe([(s*3.51,.65,.976),(s*3.51,3.61,.976),(s*3.48,3.82,.976),
              (s*3.26,3.94,.976),(x,3.94,.976),(x,3.94,.54)],.098, brass,12)
        for y in (1,2.95,3.48):
            cylinder("Coupling",(s*3.51,y,.976),Y,.138,.146,iron)
        for y in (2.16,5.08):
            q = V((x,y,0))
            box("Bearing housing",q,(.753,1.47,1.89),frame,.175)
            box("Bearing cap",q+Y*.644,(.887,.241,2.13),bronze,.073)
            for t in SIDES:
                cylinder("Stud",q+Y*.796+Z*t*.838,Y,.122,.168,gold,6,False)
            tube_ring("Race",q+X*s*.357,X,.612,.118,brass,28)
            box("Oil reservoir",q+Z*.973,(.413,.526,.149),brass,.064)
            cylinder("Sight glass",q+Z*1.059,Z,.147,.08,teal,16)
        cylinder("Adjuster",(x,6.529,0),Y,.178,.861,bronze,12)
        tube_ring("Handwheel",(x,6.944,0),Y,.605,.081,red,24)
        for k in range(3):
            beam("Spoke",(x,6.944,0),(x+.612*cos(k*tau/3),6.944,.612*sin(k*tau/3)),.097,.095,brass)
    # A curved brass feed bed and a turned lip under the paper.
    for s in SIDES:
        pipe([(s*2.237,.68+.93*(1-i/16)**2,1.03+1.28*i/16) for i in range(17)], .089, gold)
    cylinder("Chute nose", (0,.55,2.23),X,.119,4.61,brass)
    path = [(3.62,.38),(3.58,.74),(3.42,1.03),(3.08,1.29),(2.65,1.43),
            (2.01,1.49),(1.61,1.57),(1.21,1.69),(.95,1.95),(.86,2.28),
            (.74,2.47),(.45,2.54),(.25,2.7),(.17,2.95),(.265,3.24),(.136,3.52)]
    for bed in (True,False):
        verts, faces = [], []
        for j,(y,z) in enumerate(path[6:11] if bed else path):
            for i in range(33):
                t = i/16-1
                fold = .064*sin(12*t+j*.79)*min(1,j/11)
                verts.append((t*(2.28 if bed else 2.055), y-.23 if bed else y+fold, z-.14 if bed else z+fold))
                k = 33*j+i
                if j and i:
                    faces.append((k-34, k-1, k, k-33))
        obj = mesh("Chute" if bed else "Falling ribbon",verts,faces,brass if bed else pink,True)
        mod = obj.modifiers.new("Paper thickness","SOLIDIFY")
        mod.thickness = .075 if bed else .026
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        if not bed:
            for i in (0,32):
                pipe(verts[i::33],.019,edge)
    loft(pink,frame)
    finish("CastIronPress")
    gantry(frame)
    for i,y in enumerate((2.16,5.08)):
        pivot = Y*y
        cylinder("Paper roll",pivot,X,1.421,5.018,pink,64)
        cylinder("Drive shaft",pivot,X,.328,7.47,iron,32)
        for s in SIDES:
            for j in range(7):
                tube_ring("Wound stock", pivot+X*s*2.51, X, .62+j*.119,.013, edge,44)
            cylinder("Collar",pivot+X*s*2.588,X,1.434,.126,brass,48)
            cylinder("Axle seat",pivot+X*s*2.681,X,.788,.129,iron,36)
            center = pivot + X*s*3.395
            lathe("Gear web",center,X,[(1.073,-.119),(1.372,-.119),(1.372,.119),(1.073,.119)], brass,56)
            tube_ring("Gear rim",center+X*s*.121,X,1.252,.036,gold,56)
            cylinder("Bearing",center,X,.493,.418,bronze,32)
            cylinder("Boss",center+X*s*.23,X,.354,.192,gold,24)
            cylinder("Bolt",center+X*s*.354,X,.188,.107,iron,6)
            for j in range(24):
                a = (j+i*.5)*tau/24
                d = V((0,cos(a),sin(a)))
                box("Tooth",center+d*1.438,(.236,.212,.172),brass,.024,d)
                if j%3 == 0:
                    beam("Spoke",center+d*.291,center+d*1.18,.16,.148,brass)
                    oval(center+d*1.162+X*s*.125,[.056]*3,gold,8)
        finish("Roll%d" % i, pivot)


class Painted:
    """Batch facets in one surface. Store the palette on face corners, including baked crevice tones."""
    def __init__(self, seed):
        self.rng = Random(seed)
        self.vertices, self.faces, self.colors = [], [], []

    def face(self, points, color):
        n = len(self.vertices)
        self.vertices.extend(points)
        self.faces.append(tuple(range(n, len(self.vertices))))
        self.colors.extend([color]*len(points))

    def draw(self, name):
        mat = material(name+" paint", "ffffff", .02, .86)
        obj = mesh(name, self.vertices, self.faces, mat)
        data = obj.data.color_attributes.new(name="Patina", type="BYTE_COLOR", domain="CORNER")
        palette = {rgb: tuple(c/255 for c in bytes.fromhex(rgb))+(1,) for rgb in set(self.colors)}
        for loop, col in zip(data.data,self.colors):
            loop.color_srgb = palette[col]
        return obj

    def stone(self, p, radius, moss=False):
        rng = self.rng
        rx,ry,rz = radius
        # An eroded outcrop with off-axis beds, undercut lip and a broken top.
        n = 7
        offsets = [tau*(i+rng.uniform(-.19,.19))/n for i in range(n)]
        slope = rng.uniform(-.29,.29)
        last = []
        for j,(y,r) in enumerate([(-1,.83),(-.08,1),(.72,.85),(1,.62)]):
            rim = []
            for a in offsets:
                s = r*rng.uniform(.86,1.14)
                rim.append(V(p)+V((rx*(s*cos(a)+.13*y),
                                  ry*(y+cos(a)*slope+rng.uniform(-.13,.13)),rz*s*sin(a))))
            if j:
                for i in range(n):
                    color = rng.choice(GRASS if moss and j == 3 else ROCK[j-1:j+2])
                    self.face([last[i-1],rim[i-1],rim[i],last[i]],color)
            last = rim
        self.face(list(reversed(last)),rng.choice(GRASS if moss else ROCK[2:]))

    def fir(self,p,h):
        # Asymmetric branch fans with drooping tips and recessed dark undersides.
        rng = self.rng
        phase = rng.random()*tau
        for j in range(4):
            a = phase+j*.56
            base = V(p)+Y*h*(.06+.19*j)
            peak = base+Y*h*(.43-.02*j)
            r = h*(.22-.037*j)
            ring = [base+V((cos(a+k*pi/5),0,sin(a+k*pi/5)))*r*rng.uniform(.82,1.25)*
                    (.59 if k%2 else 1)+Y*h*(.075 if k%2 else -.047) for k in range(10)]
            for k in range(10):
                self.face([ring[k-1],peak,ring[k]],rng.choice(PINE[j:j+3]))
            self.face(ring,PINE[0])


ROCK = ["33384e","494959","605c6a","756d73","93898b","b2a099"]
GRASS = ["315a37","46783f","659645","89ae4b","aac64d"]
PINE = ["0e393b","104845","155349","206453","2d7556","53884d"]


def mountains():
    rock = Painted(453)
    rng = rock.rng
    # A continuous fractured skyline rather than isolated radial peaks. The
    # second ridge appears through notches in the nearer cirques.
    for layer in range(2):
        skyline = [(i*12+rng.uniform(-4,4),rng.uniform(39,58)+layer*7+
                    (rng.uniform(12,25) if i%3 == layer else 0)) for i in range(-18,19)]
        last = []
        for row in range(13):
            t = row/12
            band = []
            for i in range(288):
                k = i//8
                x0,y0 = skyline[k]
                x1,y1 = skyline[k+1]
                u = (i%8)/8
                x = x0+(x1-x0)*u
                crest = y0+(y1-y0)*u+1.37*sin(i*2.78)+1.66*cos(i*.89)
                spur = 3*sin(i*.7)+5*cos(i*.32)+1.58*sin(i*1.64)
                x += (1-t)*10*sin(i*.079)+rng.uniform(-.3,.3)
                y = 6+(crest-6)*t+rng.uniform(-1.34,1.34)
                z = 38-54*t-layer*32+spur+5*sin(.057*i+t*3)+rng.uniform(-1.2,1.2)
                p = V((x,y,z))
                band.append(p)
                if i and row:
                    a,b,c,d = last[i-1],last[i],p,band[i-1]
                    for tri in ((a,b,d),(b,c,d)):
                        normal = (tri[1]-tri[0]).cross(tri[2]-tri[0]).normalized()
                        snow = y > 41+layer*3+5*sin(i*.19)-11*normal.y and normal.y > -.07
                        if snow:
                            colors = ["9ebbe1","c6def6","ecf6fc","fff9ec"]
                        elif y < 28 and normal.y > .33:
                            colors = ["264857","315858","417264","638975"]
                        else:
                            colors = ["394264","4b5b7c","687c9e","899fc0"]
                        shade = int(1.5+normal.y*1.6-normal.x*1.4+rng.uniform(-.61,.61))
                        rock.face(tri,colors[max(0,min(3,shade))])
            last = band
    for i in range(165):
        x = rng.uniform(-145,145)
        rock.fir((x,14+3*sin(.24*x),rng.uniform(25,29)),rng.uniform(4,10))
    rock.draw("AlpineDivide")


def cliff():
    wall = Painted(841)
    rng = wall.rng
    # Three overlapping escarpments, each with exposed strata below a rolling turf shelf.
    for level in range(3):
        last = []
        for row,(v,depth) in enumerate([(-1,0),(.21,.6),(.58,-.3),(.86,-.84),
                                         (.94,-.46),(1,-1.3),(1.02,-4.8),(.93,-8.5)]):
            band = []
            for i in range(81):
                x = (i-40)*1.45
                h = 10+level*8+2.16*sin(i*.33+level*2)+2.4*cos(i*.12)+1.21*sin(i*1.77)
                z = -level*4.32+1.4*sin(i*.43)+1.02*cos(i*.95+level)
                p = V((x+rng.uniform(-.36,.36), h+(v-1)*10+rng.uniform(-.27,.27),
                       z+depth+rng.uniform(-.36,.36)))
                band.append(p)
                if row and i:
                    a,b,c,d = last[i-1],last[i],p,band[i-1]
                    tones = GRASS if row >= 5 else ROCK[1:5] if row > 1 else ROCK[:3]
                    wall.face([a,b,c],rng.choice(tones))
                    wall.face([a,c,d],rng.choice(tones))
                if row == 5 and i%2 == 0:
                    wall.stone(p-Y*rng.uniform(1.6,4.5)+Z*.52,
                               (rng.uniform(1.2,3.6),rng.uniform(1.54,3.9),rng.uniform(.86,2.17)),i%6==0)
                if row == 6 and rng.random() < .92:
                    wall.fir(p-Y*.5,rng.uniform(2.2,7.3))
            last = band
    wall.draw("GraniteTerraces")


def basin():
    # The walking surface follows elevation(z) exactly, even at both slope breaks.
    soil = material("Meadow","4b9843",0,.93)
    verts, faces = [], []
    # Cut open beds in the walking mesh. No hidden turf beneath the moving paper.
    edges = sorted({-92, -54, -36, 22, 32, 92} | {v for _,b,_,d in CHANNELS for v in (b,d)})
    def height(z):
        return min(9, max(0, (-z-36)*.5))
    for z0,z1 in zip(edges,edges[1:]):
        if z0 == 22:
            continue
        left = -92
        h0,h1 = height(z0),height(z1)
        for a,b,c,d in sorted(CHANNELS)+[(92,-92,92,92)]:
            if b <= z0 and d >= z1:
                if a > left:
                    n = len(verts)
                    verts.extend([(left,h0,z0),(left,h1,z1),(a,h1,z1),(a,h0,z0)])
                    faces.append((n,n+1,n+2,n+3))
                left = c
    assert all(not (a < (verts[n][0]+verts[n+2][0])/2 < c and b < (verts[n][2]+verts[n+2][2])/2 < d)
               for n in range(0,len(verts),4) for a,b,c,d in CHANNELS)
    mesh("WildflowerMeadow",verts,faces,soil)
    mesh("MillRace",[(-96,-3.5,22),(-96,-3.5,32),(96,-3.5,32),(96,-3.5,22)],
         [(0,1,2,3)],material("Glacier runoff","1daab9",.04,.21))
    bank = Painted(850)
    rng = bank.rng
    for side in SIDES:
        z = 27+side*5
        for i in range(-46,46):
            x = 2*i
            bank.face([(x,-5,z),(x+2,-5,z),(x+2,0,z),(x,0,z)][::-side],ROCK[1])
            if road_clearance(x,z) < 2.2+4.0:
                continue
            bank.stone((x,-2.18,z+side*.53),(rng.uniform(1.07,2.2),2.09,1.55),True)
            if i%2:
                bank.stone((x+1,-3.46,z-side*1.1),(1.6,.81,1.2))
    bank.draw("Riverbank")
    grove = Painted(837)
    for i in range(144):
        x,z = rng.uniform(-79,79),rng.uniform(-78,78)
        if (abs(x)>67 or (16<abs(x)<32 and z>51)) and not 19<z<35 and road_clearance(x,z) >= 2.2+2.0:
            grove.fir((x,min(9,max(0,(-z-36)*.5))-.12,z),rng.uniform(3.2,7.2))
    grove.draw("Larches")
    for painted in (grove, bank):
        # Test whole projected faces, including branch tips and boulder overhangs.
        for f in painted.faces:
            if painted is bank and len(f)==4 and min(painted.vertices[k][1] for k in f) == -5:
                continue  # Vertical retaining wall below the deck.
            xs,_,zs = zip(*(painted.vertices[k] for k in f))
            assert all(max(a-max(xs),min(xs)-c,b-max(zs),min(zs)-d) >= 2.2
                       for a,b,c,d in ROADS), (xs,zs)
    print("SURVEY bank and pine face clearance >= 2.2 m",flush=True)


def aqueduct():
    mortar = material("Dressed basalt","57515f",0,.9)
    sandstone = [material("Limestone "+rgb,rgb,0,.76) for rgb in
                 ("897076","ac8d82","cda17d","ebc28b")]
    # Twelve-metre repeating arcade with a true through-vault and projecting voussoirs.
    def arc(a,r,z):
        return (r*cos(a),3+r*sin(a),z)
    vault = [(-6,3,0)]+[arc(pi-i*pi/28,4.85,0) for i in range(29)]+[(6,3,0),(6,8.88,0),(-6,8.88,0)]
    solid("Barrel vault",vault,2.55,mortar)
    for side in SIDES:
        for i in range(5):
            box("Ashlar",(side*5.425,.3+i*.6,0),(1.15,.59,2.61),sandstone[i%2],.036)
        for y in (.32,2.88):
            box("Impost",(side*5.29,y,0),(1.42,.39,2.96),sandstone[2],.05)
        z = side*1.32
        for j in range(19):
            a,b = pi*(j+.015)/19,pi*(j+.985)/19
            inner,outer = (4.53,5.88) if j == 9 else (4.73,5.48)
            solid("Arch stone",[arc(a,inner,z),arc(a,outer,z),arc(b,outer,z),arc(b,inner,z)],
                  .43 if j == 9 else .29,sandstone[3 if j%3==0 else 2],.025)
        for sign in SIDES:
            p = V((sign*4.73,6.87,z))
            cylinder("Roundel",p,Z,.77,.27,sandstone[1],24)
            tube_ring("Moulding",p+Z*side*.18,Z,.61,.086,sandstone[3],24)
            cylinder("Inlay",p+Z*side*.154,Z,.48,.074,teal,16)
            cylinder("Boss",p+Z*side*.21,Z,.25,.11,gold,8)
    for y,w,h,m in [(8.64,2.84,.38,sandstone[1]),(8.96,3,.26,sandstone[3]),(9.21,3.14,.24,brass)]:
        box("Cornice",(0,y,0),(12,h,w),m,.035)
    finish("Arcade")
    for side in SIDES:
        z = side*1.37
        for j in range(6):
            p = V((j*2-5,9.84,z))
            cylinder("Picket",p,Y,.066,1.1,iron,8,False)
            oval(p+Y*.642,[.136]*3,lamp,8)
        for y in (9.62,10.31):
            beam("Handrail",(-6,y,z),(6,y,z),.105,.099,gold)
    finish("Parapet")


def curb():
    # Six metres of hand-set chamfered granite, repeated with MultiMesh.
    stones = Painted(631)
    rng = stones.rng
    for i in range(10):
        z = i*.6-2.7
        h = rng.uniform(.135,.18)
        last = []
        shade = rng.choice(["9b7f75","bc9b83","aa907d","887481"])
        for y,r in [(-.17,1),(h-.035,1),(h,.84)]:
            ring = [V((x*.221*r,y,z+dz*.291*r)) for x,dz in
                    [(1,.76),(.78,1),(-.77,1),(-1,.72),(-1,-.81),(-.76,-1),(.8,-1),(1,-.73)]]
            if last:
                for k in range(8):
                    stones.face([last[k-1],ring[k-1],ring[k],last[k]],shade if r==1 else "ddb88e")
            last = ring
        stones.face(list(reversed(last)),shade)
    stones.draw("Coping")


def waterfall():
    # UV.x identifies tributaries and foam. UV.y is distance travelled, also
    # across the horizontal pools between successive lips.
    rng = Random(441)
    verts, faces, uv = [], [], []
    profile = [(24,-15),(24.1,-12.6),(24,-11.15),(23.7,-10.3),(22.7,-9.63),
               (20.2,-8.94),(17.2,-8.37),(14.5,-8.02),(14.4,-7.23),(14.6,-6.4),
               (14.25,-5.57),(13,-5.03),(10.4,-4.44),(7,-3.95),(6.7,-3.53),
               (6.75,-2.59),(6.4,-1.84),(4.95,-1.12),(2.7,-.55),(.12,0),(.09,1.22)]
    for lane,(offset,width) in enumerate([(-3.1,1.22),(-1.04,.95),(.97,1.24),(3.28,.69),(4.53,.32)]):
        distance = 0
        for j,(y,z) in enumerate(profile):
            if j:
                distance += (V((y,z))-V(profile[j-1])).length
            for i in range(13):
                u = i/6-1
                wave = sin(i*2.1+j*.19+lane)
                x = offset*(1+(24-y)*.021)+width*u*(1+.18*cos(y))+.62*sin(j*.38+lane*.39)
                x += .92*sin(.42*j) + .3*lane*cos(.31*j)
                x += .074*wave+.085*sin(j*.55+lane)
                verts.append((x,y+.083*wave,z+.38*sin(lane*5.8)+.21*wave+.24*u*u))
                uv.append((lane*.22+u*.108,1-distance/7))
                k = len(verts)-1
                if i and j:
                    faces.append((k-14,k-1,k,k-13))
    # Scalloped foam fans, tumbling spray and a scalloped spreading basin.
    for y,z,w in [(14.59,-7.14,4.54),(6.82,-2.72,5.38),(.19,.91,6.47)]:
        for j in range(62):
            spray = j >= 31
            p = V((rng.uniform(-w,w), y, z+rng.uniform(-.44,.61)))
            if spray:
                p += Y*rng.uniform(.41,1.97)+Z*rng.uniform(.2,.93)
            r = rng.uniform(.07,.29) if spray else rng.uniform(.48,1.37)
            n = len(verts)
            verts.append(p+Y*r*.78)
            uv.append((2.5,1))
            for row in range(1,4):
                for k in range(9):
                    a = tau*k/9
                    v = row/3
                    verts.append(p+V((r*v*cos(a),r*(.78-.88*v*v),r*v*sin(a))))
                    uv.append((2.5+v*.37*cos(a),1-v*.37*sin(a)))
                    b = n+1+(row-1)*9+k
                    c = n+1+(row-1)*9+(k+1)%9
                    faces.append((n,c,b) if row == 1 else (b-9,c-9,c,b))
        if y < 1:
            n = len(verts)
            verts.append((0,.084,.63))
            uv.append((.5,-4))
            for i in range(48):
                a = tau*i/48
                verts.append(((7.6+.68*sin(7*a))*cos(a),.045,.63+(3.1+.52*sin(11*a))*sin(a)))
                uv.append((.5+cos(a)*.5,-4.3-sin(a)*.53))
                faces.append((n,n+1+(i+1)%48,n+1+i))
    obj = mesh("Whitewater",verts,faces,material("Spindrift","88ddff",.08,.24),True)
    layer = obj.data.uv_layers.new(name="Flow")
    for loop in obj.data.loops:
        layer.data[loop.index].uv = uv[loop.vertex_index]
    ledges = Painted(493)
    for y,z in [(23.68,-11.2),(14.13,-6.45),(6.18,-2.72)]:
        for i in range(-4,5):
            ledges.stone((i*1.61,y-4.8,z-2.87),(2.76,4.83,3.11),abs(i)>2)
        for side in SIDES:
            p = V((side*6.45,y-1.14,z-1.24))
            ledges.stone(p,(2.4,3.27,2.7),True)
            ledges.fir(p+Y*1.48,rng.uniform(3.6,5.37))
            for j in range(3):
                ledges.stone(p+V((side*(1.7+j),-1.12*j-1.4,.83*j)),(2.3,2.65,1.92),True)
                ledges.fir(p+V((side*(1.9+j),-1.12*j+.22,.83*j)),rng.uniform(2.45,5.37))
    ledges.draw("WetGranite")



def radial(a):
    return X*cos(a) + Y*sin(a)


def hoop(p, axis, r, width, depth, mat, n=40):
    return lathe("Rolled rim", p, axis, [(r-width,-depth/2), (r,-depth/2),
                 (r,depth/2), (r-width,depth/2)], mat, n)


def train():
    # Each car has its own origin on the track centreline. The track head is at -0.225.
    stock = [material("Ticket "+rgb, rgb, .08, .43, .14) for rgb in
             ("ff2872", "ffa719", "05ddec", "a437ff", "ffe446", "64ed91")]
    rng = Random(1876)
    for car, label in enumerate(("Locomotive", "Mango", "Raspberry", "Lagoon")):
        p = -X*car*4.5
        box("Running board", p+Y*.74, (4.02,.24,2.02), iron, .064)
        box("Pinstripe", p+Y*.865, (4.06,.077,2.08), gold)
        for s in SIDES:
            box("Buffer beam", p+X*s*1.98+Y*.64, (.18,.32,2.13), red, .037)
            for t in SIDES:
                cylinder("Buffer",p+X*s*2.13+Y*.64+Z*t*.58,X,.146,.245,bronze,12)
            for dx in ((-1.31,0,1.38) if not car else (-1.23,1.23)):
                r = .55 if not car and dx < 1 else .433
                q = p+X*dx+Y*(r-.225)+Z*s*.82
                cylinder("Wheel",q,Z,r,.25,ink,24)
                hoop(q+Z*s*.135,Z,r*.936,.077,.089,brass,24)
                for k in range(4):
                    d = radial(k*pi/4)*r*.81
                    beam("Spoke",q+Z*s*.16-d,q+Z*s*.16+d,.067,.068,gold)
                cylinder("Crank",q+Z*s*.194,Z,.158,.142,red,12)
                cylinder("Hub nut",q+Z*s*.284,Z,.092,.072,gold,6,False)
            if not car:
                beam("Connecting rod",p+V((-1.31,.31,s*1.09)),p+V((1.4,.21,s*1.09)),.094,.089,chrome)
        if not car:
            q = p+V((.61,1.61,0))
            cylinder("Boiler",q,X,.738,2.56,teal,36)
            for x in (-.49,.12,.82,1.46,1.79):
                cylinder("Boiler strap",X*x+Y*1.61,X,.775,.094,brass,32)
            cylinder("Smokebox door",q+X*1.3,X,.65,.16,iron,32)
            tube_ring("Door seal",q+X*1.39,X,.54,.044,gold)
            cylinder("Headlight",q+X*1.44,X,.253,.21,brass)
            oval(q+X*1.57,(.12,.208,.208),lamp)
            lathe("Bell stack",(1.29,2.22,0),Y,[(.12,0),(.33,0),(.21,.21),(.23,.66),
                  (.417,.92),(.41,1.13),(.32,1.13),(.15,.69)],iron,24)
            for y,r in ((2.47,.241),(3.29,.446)):
                cylinder("Stack collar",(1.29,y,0),Y,r,.118,brass)
            oval((.17,2.33,0),(.29,.37,.29),brass)
            box("Cab",(-1.19,1.54,0),(1.42,1.37,1.84),teal,.105)
            for s in SIDES:
                for x in (-1.82,-.56):
                    cylinder("Cab post",(x,2.41,s*.815),Y,.098,1.39,brass,12)
                box("Cab inset",(-1.19,1.56,s*.93),(.94,.78,.064),iron,.03)
                tube_ring("Roundel",(-1.19,1.56,s*.986),Z,.29,.048,gold,18)
                cylinder("Badge",(-1.19,1.56,s*.99),Z,.17,.092,brass,8)
            for i in range(-5,6):
                z = i*.217
                box("Canopy",(-1.19,3.19-.22*z*z,z),(1.94,.15,.243),teal,.037)
            for s in SIDES:
                pipe([(-1.19+s*.976,3.19-.22*(i*.217)**2,i*.217) for i in range(-5,6)],.084,gold)
        else:
            paint, load = stock[(1,0,2)[car-1]], stock[(4,3,5)[car-1]]
            box("Wagon",p+Y*1.36,(3.61,.93,1.91),paint,.115)
            for y in (1.01,1.82):
                box("Beaded rail",p+Y*y,(3.78,.107,2.06),brass,.038)
            for s in SIDES:
                for k in range(-2,3):
                    q = p+V((k*.845,1.39,s*.967))
                    box("Rail strap",q,(.093,.8,.084),bronze)
                    for y in (-.274,.274):
                        oval(q+Y*y+Z*s*.043,[.052]*3,gold,8)
            oval(p+Y*1.83,(1.83,.69,.978),load,24)
            scraps = [([],[]) for _ in stock]
            for i in range(320):
                a, r = rng.random()*tau, sqrt(rng.random())*.997
                q = p+V((1.81*cos(a)*r,1.87+.7*sqrt(1-r*r),.969*sin(a)*r))
                u = radial(rng.random()*tau)*.125
                v = Z*.078+Y*rng.uniform(-.081,.081)
                verts,faces = scraps[rng.randrange(len(stock))]
                faces.append(tuple(range(len(verts),len(verts)+4)))
                verts.extend([q-u-v,q+u-v,q+u+v,q-u+v])
            for (verts,faces),paper in zip(scraps,stock):
                mesh("Loose tickets",verts,faces,paper)
        finish(label,p)


def waterwheel():
    wood = material("Oiled oak","874225",.04,.53)
    cedar = material("Honey cedar","cb7642",.06,.52)
    for s in SIDES:
        q = Z*s*.76
        hoop(q,Z,5.36,.82,.28,wood,72)
        for r in (4.58,5.37):
            tube_ring("Tyre",q+Z*s*.143,Z,r,.098,brass,72)
        for i in range(12):
            d = radial(i*pi/6)
            beam("Spoke",q+d*.62,q+d*4.72,.34,.34,cedar)
            beam("Inlay",q+d*.91+Z*s*.179,q+d*4.57+Z*s*.179,.085,.082,gold)
            beam("Brace",q+d*3.05,q+radial((i+.95)*pi/6)*4.58,.207,.219,wood)
            for j in range(2):
                a = tau*(2*i+j)/24
                b = q+radial(a)*4.967+Z*s*.16
                beam("Cleat",b-radial(a)*.356,b+radial(a)*.356,.21,.095,teal)
                cylinder("Peg",b+Z*s*.085,Z,.108,.145,gold,8,False)
        cylinder("Hub plate",q,Z,1.24,.51,iron,36)
        tube_ring("Hub rim",q+Z*s*.265,Z,1.1,.11,brass)
        for i in range(12):
            cylinder("Hub bolt",q+radial(i*pi/6)*.864+Z*s*.31,Z,.106,.167,gold,6)
    for j in range(24):
        a = j*pi/12
        # Hollow spoon section turns back on itself just beneath the bucket lip.
        d, tangent = radial(a),radial(a+pi/2)
        path = [d*(4.43+1.24*i/10)+tangent*(.46*(i/10)**2-.21) for i in range(11)]
        solid("Bent paddle",path+[v+tangent*.125 for v in reversed(path)],1.71,cedar if j%2 else wood)
        cylinder("Bucket shoe",path[-1]+tangent*.065,Z,.105,1.86,brass,12,False)
    cylinder("Spindle",(0,0,0),Z,.623,2.81,bronze,32)
    cylinder("Cap",Z*1.426,Z,.523,.265,gold,10)
    finish("Runner")
    cylinder("Axle",Z*-1.25,Z,.542,2.21,iron)
    cylinder("Pillow block",Z*-1.64,Z,1.42,.52,teal)
    for s in SIDES:
        beam("Oak strut",Z*-1.53,X*s*2.38-Y*5.84-Z*1.53,.56,.55,wood)
    finish("AxleMount")


def stacks():
    ivory = material("Porcelain stripe","ffe6b5",.12,.37)
    brick = [material("Brick "+c,c,.04,.68) for c in ("a63725","732831","ca542e")]
    for i,h in enumerate((10,18)):
        p = X*i*4
        def radius(y):
            return 1.34-.435*y/h
        for j in range(7):
            a,b = h*j/7,h*(j+1)/7
            # Close support loops stop the stripe normals bulging out at the bands.
            lathe("Taper",p,Y,[(.69,a),(radius(a),a),(radius(a+.036),a+.036),
                  (radius(b-.036),b-.036),(radius(b),b),(.69,b)],red if j%2==0 else ivory,32)
            hoop(p+Y*a,Y,radius(a)+.059,.08,.102,bronze if j%2 else brass,32)
        for j in range(5):
            y = (.159+j*.33) if j<3 else h-.48+(j-3)*.343
            r = (1.69-j*.11) if j<3 else 1.026+(j-3)*.116
            for k in range(16):
                a,b = [tau*(k+.5*(j%2)+u)/16 for u in (.014,.986)]
                shape = [p+Y*t+(X*cos(v)+Z*sin(v))*w for t in (y-.161,y+.161)
                         for v,w in ((a,r),(b,r),(b,r-.24),(a,r-.24))]
                mesh("Corbel",shape,[(0,1,2,3),(7,6,5,4),(4,5,1,0),(5,6,2,1),
                     (6,7,3,2),(7,4,0,3)],brick[(j+k)%3])
        for y,r in ((1.06,1.48),(h-.78,1.067),(h+.09,1.19)):
            hoop(p+Y*y,Y,r,.24,.178,brass,32)
            tube_ring("Fillet",p+Y*(y+.08),Y,r,.039,gold,32)
        hoop(p+Y*(h+.235),Y,1.13,.458,.154,iron,32)
        cylinder("Soot",p+Y*(h-.3),Y,.705,.12,ink,32)
        finish(("ShortStack","TallStack")[i],p)


def lantern():
    lathe("Standard",(0,0,0),Y,[(.03,0),(.25,0),(.25,.14),(.181,.225),(.142,.72),
          (.09,.93),(.069,3.48),(.026,3.64)],iron,16)
    for j in range(10):
        a = j*pi/5
        d = X*cos(a)+Z*sin(a)
        pipe([d*.155+Y*.235,d*.119+Y*.704,d*.087+Y*.923,d*.065+Y*2.74],.018,bronze,5)
    for y,r in ((.132,.244),(.71,.174),(.868,.137),(2.62,.119),(3.43,.128)):
        cylinder("Ferrule",Y*y,Y,r,.086,brass,12,False)
    pipe([(0,3.24,0),(.12,3.44,0),(.36,3.6,0),(.593,3.58,0),(.756,3.48,0),(.8,3.36,0)],.049,iron)
    pipe([(0,2.69,0),(.21,3.07,0)]+[(.366+(.23-.009*i)*cos(i*.31-1.96),
          3.291+(.23-.009*i)*sin(i*.31-1.96),0) for i in range(20)],.032,brass,6)
    oval((0,3.655,0),(.088,.159,.088),gold,10)
    p = V((.8,2.78,0))
    lathe("Pane",p,Y,[(.02,-.35),(.213,-.35),(.305,.28),(.02,.28)],lamp,6)
    for k in range(6):
        # Match the lathe helper's local radial basis.
        u = Y.orthogonal().normalized()
        d = u*cos(k*pi/3)+Y.cross(u)*sin(k*pi/3)
        pipe([p+d*.218-Y*.35,p+d*.31+Y*.284],.032,iron,6)
    lathe("Hood",p,Y,[(.01,.274),(.391,.274),(.37,.328),(.154,.454),(.06,.59),(.01,.59)],iron,6)
    for y,r in ((-.35,.249),(.284,.408)):
        cylinder("Lip",p+Y*y,Y,r,.067,gold,6,False)
    oval(p-Y*.432,(.084,.147,.084),brass,10)
    finish("Gaslight")



def window(x, sill, spring, z, r, glass):
    # Recessed fanlight with splayed tracery and raised archivolt.
    c = V((x,spring,z))
    h = spring-sill
    for offset,w,depth,mat in ((0,.19,.14,bronze),(.091,0,.08,glass)):
        outline = [c+V((-r-w,-h-w,offset)),c+V((r+w,-h-w,offset))]
        outline += [c+radial(i*pi/18)*(r+w)+Z*offset for i in range(19)]
        solid("Light well",outline,depth,mat)
    for rr,t,mat in ((r+.124,.095,brass),(r,.048,gold)):
        pipe([c+V((rr,-h,.214))]+[c+radial(i*pi/18)*rr+Z*.214 for i in range(19)]
             +[c+V((-rr,-h,.214))],t,mat)
    for i in range(-1,2):
        box("Mullion",(x+i*r*.49,sill+h/2,z+.169),(.07,h,.083),iron,0)
    for y in (sill,sill+h*.5,spring):
        box("Transom",(x,y,z+.18),(r*2+.2,.1,.14),bronze,0)
    for j in range(1,6):
        pipe([c+Z*.18,c+radial(j*pi/6)*r+Z*.18],.039,iron,6)
    box("Window sill",(x,sill-.16,z+.14),(2*r+.62,.23,.58),brass,.05)


def dome(x,y,z,r,h,copper):
    p = V((x,y,z))
    section = [(r*cos(i*pi/24),h*sin(i*pi/24)) for i in range(12)]
    lathe("Spun copper",p,Y,[(.05,0)]+section+[(.05,h)],copper,36)
    for j in range(12):
        d = X*cos(j*pi/6)+Z*sin(j*pi/6)
        pipe([p+d*(w+.015)+Y*t for w,t in section],.058,brass,6)
    for t,w in ((0,r),(h,.16*r)):
        cylinder("Beading",p+Y*t,Y,w+.09,.23,brass,32,False)
        tube_ring("Fillet",p+Y*(t+.114),Y,w+.064,.058,gold,36)
    oval(p+Y*(h+.46),(.256,.475,.256),gold)


def hall():
    # Open 7.4 m gate, matching the walkable shell. Keep side and rear bays open to daylight.
    wall = material("Mill enamel","007d83",.2,.36)
    glass = material("Honey skylight","ffb14a",.12,.22,.56)
    copper = material("Verdigris","177777",.42,.28)
    for s in SIDES:
        box("Wing",(s*8,5,9),(8,10,.53),wall,.051)
        for x in (6,10):
            window(x*s,2.34,7.27,9.32,1.328,glass)
            for j in range(7):
                dx = x*s+(j-3)*.463
                awning = gold if j%2 else wall
                beam("Canvas",(dx,9.007,9.57),(dx,8.39,10.48),.472,.136,awning)
                oval((dx,8.36,10.48),(.233,.21,.079),awning,10)
            box("Spandrel",(s*x,1.26,9.29),(3.14,1.28,.24),bronze,.08)
            box("Inset",(s*x,1.26,9.39),(2.92,1.12,.19),wall,.065)
            for k in range(5):
                box("Vent",(s*x+(k-2)*.51,1.26,9.501),(.135,.76,.06),iron,.024)
        for x in (4,8,12):
            p = V((s*x,0,9.42))
            cylinder("Pilaster",p+Y*5,Y,.286,10,brass,12,False)
            for y,r,h in ((.47,.417,.88),(1.04,.356,.18),(8.98,.342,.16),(9.44,.426,.52)):
                cylinder("Capital",p+Y*y,Y,r,h,bronze,12,False)
                tube_ring("Astragal",p+Y*(y+h*.5),Y,r,.057,gold,12)
        # Large return pipe follows the visible side of the building, then turns in over the roof.
        for j in range(2):
            x,z = s*(12.73+.468*j), 7.54-1.12*j
            h = 10.1+j*.71
            path = [(x,.58,z),(x,h,z)]
            path += [(x-s*1.33*(1-cos(i*pi/20)),h+1.33*sin(i*pi/20),z) for i in range(1,11)]
            pipe(path+[(s*6.25,h+1.33,z)],.301,brass if j else copper,12)
            for t in range(5):
                cylinder("Expansion joint",(x,1.3+t*2.07,z),Y,.38,.212,bronze,12,False)
                tube_ring("Flange",(x,1.406+t*2.07,z),Y,.363,.051,gold,12)
        for z in (-6,0,6):
            for r,t,mat in ((2.62,.167,wall),(2.43,.066,gold)):
                pipe([(s*12,6.64+r*sin(j*pi/18),z+r*cos(j*pi/18)) for j in range(19)],t,mat)
            for j in range(-2,3):
                h = 5.24+sqrt(6-j*j*1.42)
                box("Casement",(s*12,1.4+h/2,z+j*1.19),(.102,h,.107),brass,0)
            for y in (1.46,3.91,6.64):
                box("Transom",(s*12,y,z),(.18,.14,5.4),gold,0)
    for y,h,w,mat in ((9.65,.33,24.91,bronze),(9.906,.24,25.28,brass),
                      (10.18,.344,25.79,wall),(10.397,.162,26,gold)):
        box("Molded cornice",(0,y,0),(w,h,w-5.22),mat,.052)
    for j in range(-19,20):
        box("Dentil",(j*.635,9.61,9.99),(.348,.411,.415),gold,.03)
    c = V((0,5.79,9.72))
    for r,w,mat in ((4.04,.33,iron),(4.29,.123,gold),(3.787,.108,brass)):
        pipe([c+radial(i*pi/28)*r for i in range(29)],w,mat,12)
    for j in range(17):
        d = radial((j+.5)*pi/17)
        oval(c+d*4.032+Z*.327,[.105]*3,gold,8)
    for j in range(1,10):
        pipe([c,c+radial(j*pi/10)*3.76],.078,brass)
    cylinder("Gate rose",c,Z,.762,.38,bronze,32)
    tube_ring("Rim",c+Z*.182,Z,.736,.074,gold)
    oval(c+Z*.22,(.49,.49,.24),brass)
    box("Lintel",c,(7.66,.252,.46),brass,.03)
    rear_bay()
    finish("MillFacade")
    for s in SIDES:
        p = V((s*8.45,0,.93))
        cylinder("Lantern drum",p+Y*11.49,Y,3.58,2.12,wall,36)
        for j in range(16):
            d = X*cos(j*pi/8)+Z*sin(j*pi/8)
            pipe([p+d*3.58+Y*10.54,p+d*3.58+Y*12.48],.113,brass)
        dome(p.x,12.49,p.z,3.66,3.21,copper)
    finish("SideCupolas")
    crown(0)
    stock_roll()


def crown(kind):
    wall = material("Crown enamel",("00847f","aa1d38","007eb5")[kind],.21,.28)
    copper = material("Patinated copper",("227e75","b25132","128f9b")[kind],.44,.27)
    glass = material("Caramel glass","ffae38",.09,.27,.62)
    h = (5.24,13.36,7.32)[kind]
    box("Tower",(0,h/2,0),(9.49,h,9.64),wall,.16)
    for y in (0,h-.69,h):
        box("Frieze",(0,y,0),(10.01,.436,10.08),bronze,.06)
        box("Gilded crown",(0,y+.2,0),(10.36,.19,10.36),gold,.047)
    for s in SIDES:
        for z in (-4.58,4.58):
            p = V((s*4.58,0,z))
            cylinder("Turret",p+Y*h/2,Y,.68,h+.8,wall,16,False)
            for y in (.48,h-.86,h+.37):
                cylinder("Band",p+Y*y,Y,.764,.23,brass,16,False)
            dome(p.x,h+.47,z,.74,1.37,copper)
        for j in range(3):
            x = s*(3.51+.2*j)
            pipe([(x,.32,4.901),(x,h-.64,4.901)],.068,gold if j==0 else bronze)
    dome(0,h+.34,0,4.93,3.11 if kind!=1 else 2.25,copper)
    if kind == 1:
        for x in (-2.51,0,2.51):
            window(x,.62,2.66,4.844,.848,glass)
        p = V((0,8.12,5.06))
        face = material("Parchment","ffdfa0",.12,.32,.18)
        cylinder("Dial",p,Z,3.981,.592,bronze,64)
        cylinder("Chapter ring",p+Z*.304,Z,3.633,.148,face,64)
        for r in (3.91,3.62,2.67):
            tube_ring("Bezel",p+Z*.395,Z,r,.115 if r>3.8 else .059,gold,64)
        for i in range(60):
            d = radial(i*pi/30)
            if i%5==0:
                beam("Hour",p+d*2.83+Z*.43,p+d*3.46+Z*.43,.196,.156,ink)
                oval(p+d*3.829+Z*.476,[.119]*3,brass,10)
            else:
                pipe([p+d*3.288+Z*.431,p+d*3.48+Z*.431],.039,bronze,5)
        for v in (V((-2.34,1.74,0)),V((1.32,1.428,0))):
            beam("Hand",p+Z*.64-v*.19,p+Z*.64+v,.237,.165,iron)
            oval(p+Z*.655+v*.67,[.243]*3,ink,10)
        cylinder("Escapement",p+Z*.73,Z,.304,.22,brass)
    elif kind == 2:
        for x in (-2.48,0,2.48):
            window(x,.52,4.68,4.88,.941,glass)
        for s in SIDES:
            for j in range(5):
                a = (j-2)*.182
                path = [(s*i*.365*cos(a),3.47+i*.365*sin(a),5.65+.56*sin(i*pi/10)) for i in range(11)]
                pipe(path,.181,gold if j%2 else brass)
        oval((0,3.47,5.69),(.906,.906,.761),brass)
    finish(("MillRoof","ClockHouse","PackHouse")[kind])



def gantry(frame):
    # Press space is offset (-7, .06, -3) from the centre of the hall.
    for side in SIDES:
        x = 7+side*10.54
        for k in range(72):
            box("Grid",(x,4.94,-5.87+k*.25),(2.38,.086,.084),iron,0)
        for k in range(10):
            box("Grate",(x+(k-4.5)*.255,4.91,3),(.069,.14,18),frame,0)
        for s in SIDES:
            rail = x+s*1.184
            box("Plate girder",(rail,4.751,3),(.19,.458,18),frame,.039)
            for h in (4.53,4.987,5.61,6.16):
                pipe([(rail,h,-6),(rail,h,12)],.066,brass if h>4.54 else bronze)
            for i in range(10):
                z = -6+i*2
                pipe([(rail,4.98,z),(rail,6.18,z)],.067,brass)
                oval((rail,6.187,z),[.107]*3,gold,8)
                for j in range(4 if i<9 else 1):
                    oval((rail+s*.098,4.76,z+j*.49),[.047]*3,gold,6)
    # Bridge over the feed bed, just in front of the rollers.
    for i in range(38):
        box("Grating",(-3.74+.19*i,5.38,2.528),(.072,.089,1.24),iron,0)
    for j in range(7):
        box("Grating",(-.229,5.339,1.927+.2*j),(7.32,.11,.077),frame,0)
    for z in (1.94,3.124):
        box("Girder",(-.229,5.148,z),(7.36,.396,.188),frame,.03)
        for y in (4.96,5.386,5.992,6.55):
            pipe([(-3.84,y,z),(3.43,y,z)],.058,brass)
        for j in range(7):
            x = -3.804+j*1.2
            pipe([(x,5.38,z),(x,6.57,z)],.058,brass)
            for i in range(3 if j<6 else 1):
                oval((x+.37*i,5.18,z+.117),[.056]*3,gold,6)
    for z in (-5,0,5,10):
        arc = [V((7+11.6*cos(j*pi/28),5.64+3.78*sin(j*pi/28),z)) for j in range(29)]
        pipe(arc,.195,frame)
        pipe([q-Y*.192 for q in arc],.049,brass)
        beam("Tie",(-4.75,9.48,z),(18.75,9.48,z),.265,.297,iron)
        for j,q in enumerate(arc):
            if abs(j-14)>3:
                p = V((q.x,9.49,z))
                beam("Strut",q,p,.137,.142,frame)
                if j>0:
                    beam("Truss",arc[j-1],p,.108,.12,bronze)
            oval(q+Z*.181,[.076]*3,gold,8)
    finish("IronGalleries")


def flywheel(p,r,n=24):
    hoop(p,Z,r*.979,r*.196,r*.157,brass,48)
    for s in SIDES:
        tube_ring("Flange",p+Z*s*r*.081,Z,r*.892,.027*r,gold,48)
    for i in range(n):
        d = radial(tau*i/n)
        box("Tooth",p+d*r*1.019,(.123*r,.133*r,.135*r),bronze,.014*r,d)
        if i%3==0:
            beam("Web",p+d*r*.16,p+d*r*.815,.109*r,.113*r,brass)
            cylinder("Rivet",p+d*r*.828+Z*.092*r,Z,.042*r,.06*r,gold,8,False)
    cylinder("Axle seat",p,Z,.27*r,.269*r,iron,24)
    cylinder("Boss",p+Z*r*.166,Z,.207*r,.14*r,brass,16)
    cylinder("Nut",p+Z*r*.26,Z,.115*r,.059*r,bronze,6,False)


def debris():
    flywheel(V((0,0,0)),2.66)
    finish("Gear")
    p = X*5
    # Both jagged ends expose the hollow flue and fractured lining.
    rng = Random(46)
    lip = [rng.uniform(-.6,.54) for i in range(26)]
    for j in range(3):
        verts,faces = [],[]
        for i in range(26):
            d = X*cos(i*pi/13)+Z*sin(i*pi/13)
            lo = -2.62+lip[i] if not j else j*1.75-2.62
            hi = 2.63+lip[(i+7)%26] if j==2 else j*1.75-.87
            verts.extend([p+d*r+Y*y for r,y in ((1.22,lo),(1.22,hi),(.856,hi),(.856,lo))])
            for k in range(4):
                a,b = 4*i+k,4*i+(k+1)%4
                faces.append((a,b,(b+4)%104,(a+4)%104))
        mesh("Fractured flue",verts,faces,red if j!=1 else chrome)
    for y in (-1.81,.86,1.81):
        hoop(p+Y*y,Y,1.34,.167,.172,brass,28)
    finish("FlueShard",p)
    p = X*11
    # A piece of the gilded solar archivolt, still bearing two rays.
    stone = material("Broken terra cotta","ac5034",.04,.69)
    outline = [p+V((x,y,0)) for x,y in ((-1.86,.81),(-1.14,.31),(-1.49,-.17),(-.7,-.34),
                (-.52,-.95),(.29,-.63),(.59,-.245),(1.599,-.19),(1.23,.29),(1.97,.699))]
    solid("Cracked voussoir",outline,.864,stone,.076)
    for k in range(3):
        d = radial(pi/2+(k-1)*.41)
        t = Z.cross(d)
        c = p-Y*2.24+d*3
        solid("Ray",[c-t*.498,c+t*.498,c+d*(2.27 if k==1 else 1.39)],.58,brass,.077)
        pipe([c+Z*.31,c+d*(2.1 if k==1 else 1.27)+Z*.31],.061,gold)
    for r in (2.67,3.05):
        pipe([p-Y*2.24+radial(pi/2+i*.07)*r+Z*.45 for i in range(-9,10)],.126,gold)
    finish("SunShard",p)
    for k, color in enumerate(("ff458c","00d5df","fbb126")):
        satin = material("Streamer "+color,color,.19,.28,.18)
        satin.use_backface_culling = False
        p = X*(17+5*k)
        verts, faces = [],[]
        for j in range(57):
            t = j/56
            a = t*9.7+k
            q = p+V((1.46*cos(a),7*(t-.5),1.46*sin(a)))
            v = V((cos(a),.33*sin(2*a),sin(a)))*.56
            verts.extend((q-v,q+v))
            if j:
                faces.append((2*j-2,2*j-1,2*j+1,2*j))
        mesh("Curl",verts,faces,satin,True)
        pipe(verts[::2],.028,gold,6)
        finish("Ribbon%d"%k,p)



def portrait():
    """Bake the pleated costume, chain and ray crown once. The HUD lights the moving face."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    from prop_mesh import point
    velvet = material("Midnight velvet","211727",.05,.62)
    satin = material("Satin facings","302433",.22,.43)
    wine = material("Garnet silk","9c0f26",.19,.4)
    leaf = material("Burnished gold","d68429",.78,.29)
    bright = material("Gold piping","ffc169",.77,.23)
    dark = material("Tarnish","653010",.72,.39)
    for mat in (velvet,satin,wine):
        shader = mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Sheen Weight"].default_value = .21 if mat == velvet else .12
        shader.inputs["Sheen Tint"].default_value = (.147,.097,.12,1)

    def fabric(rows,cols,sample,mat,depth=.017,smooth=False):
        verts,faces = [],[]
        for i in range(rows+1):
            for j in range(cols+1):
                verts.append(sample(i/rows,j/cols,j))
                n = len(verts)-1
                if i and j:
                    faces.append((n-cols-2,n-1,n,n-cols-1))
        cloth = mesh("Pleating",verts,faces,mat,smooth)
        mod = cloth.modifiers.new("Hem","SOLIDIFY")
        mod.thickness = depth
        lip = cloth.modifiers.new("Welt","BEVEL")
        lip.width = depth*.39
        lip.segments = 3

    def button(p,r):
        cylinder("Mount",p,Z,r,.072,dark,36)
        tube_ring("Lip",p+Z*.046,Z,.91*r,.075*r,bright)
        oval(p+Z*.058,(r*.825,r*.825,r*.39),leaf,32)

    # A mannequin with dropped shoulders and a vertically fluted shirt.
    oval((0,-3.61,-.89),(4.73,3.45,1.63),velvet,72)
    fabric(32,80,lambda t,u,j: ((u-.5)*(1.76-.67*t),-.38-3.41*t,
           .68+.098*sin(t*pi)+.041*cos(u*pi*19)),satin,.023,True)
    for i in range(3):
        button(V((0,-1.983-i*.618,.896)),.132)
    for s in SIDES:
        oval((s*3.672,-3.94,-.78),(2.96,3.13,1.38),velvet,64)
        def sleeve(t,u,j):
            a = (u-.5)*2.54
            r = .97+1.22*t+.053*sin(38*u+1.72*t)
            return (s*(3.574+1.42*t+sin(a)*r),-.971-3.13*t,-.56+.85*r*cos(a))
        fabric(24,84,sleeve,velvet,.048,True)
        lapel = [V((s*x,y,z)) for x,y,z in ((.432,-.412,.921),(1.91,-.51,.807),
                 (2.627,-1.109,.67),(2.133,-1.248,.692),(2.537,-1.437,.733),(.654,-3.82,.936))]
        solid("Notched lapel",lapel if s<0 else lapel[::-1],.132,satin,.043)
        pipe([q+Z*.084 for q in lapel],.034,leaf,10)
        pipe([(.589*s,-1.64,.883),(.482*s,-3.65,.907)],.016,dark)
        button(V((s*2.286,-1.592,.896)),.116)
        # Nested bellows drop down over each shoulder. Fold peaks catch both strip lights.
        for tier in range(3):
            def fold(t,u,j):
                a = (u-.5)*2.94
                peak = 1 if j%2 else -1
                radius = .171+t*(1.645-.44*tier+.061*peak)
                x = 3.515+radius*sin(a)+.23*t
                y = -.86-t*(.68+1.09*cos(a))*(1-.284*tier) - .38*t*sin(a)
                z = .433+radius*.392*cos(a)+.187*tier+t*(.111*peak-.126)+.193*sin(t*pi)
                return (s*x,y,z)
            fabric(8,34,fold,[leaf,velvet,leaf][tier],.029)
            pipe([fold(1,j/34,j) for j in range(35)],.012,bright if tier!=1 else satin)
        button(V((s*3.55,-.835,1.124)),.235)
        def pleat(t,u,j):
            a = (u-.5)*1.27
            peak = 1 if j%2 else -1
            r = .14+t*(1.396+.072*peak)
            return (s*(.048+r*cos(a)), -1.21+sin(a)*r, 1.26+.146*sin(pi*t)+peak*(.013+.065*t))
        fabric(11,16,pleat,wine,.025)
        for i in range(1,17,2):
            pipe([pleat(j/11,i/16,i) for j in range(12)],.009,wine)
    box("Knot",(0,-1.21,1.429),(.41,.443,.319),wine,.121)
    for i in range(9):
        pipe([(i*.039-.156,-1.4+t*.038,1.571+.024*sin(t*pi/10)) for t in range(11)],.012,wine)
    for i in range(37):
        t = i/36
        p = V((2.294-.81*t,-1.653-.71*sin(t*pi)-.298*t,.987))
        axis = Z if i%2 else V((.58,.61*cos(pi*t),.56))
        tube_ring("Chain",p,axis,.041,.012,bright,16)
    c = Y*1.18
    for i in range(32):
        angle = tau*i/32+.039
        d = radial(angle)
        tangent = Z.cross(d)
        length = (2.54+.17*cos(i*1.17)) if i%2==0 else 1.984
        base = c+d*1.203-Z*.088
        ray = mesh("Sunburst",[base-tangent*.287,base+tangent*.287,c+d*length,
                   c+d*1.612+Z*.292,c+d*1.411-Z*.243],
                   [(0,3,1),(1,3,2),(2,3,0),(0,1,4),(1,2,4),(2,0,4)],leaf)
        ray.data.materials.append(dark)
        ray.data.polygons[1].material_index = 1
        bevel(ray,.016)
    cylinder("Shadow mask",c+Z*.245,Z,1.469,.28,dark,112)
    tube_ring("Medal",c+Z*.432,Z,1.478,.07,leaf,128,12)
    tube_ring("Edge",c+Z*.451,Z,1.546,.017,bright,128)
    scene = bpy.context.scene
    bpy.ops.object.camera_add(location=point((0,0,16)),rotation=(pi/2,0,0))
    scene.camera = bpy.context.object
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 12.8
    for pos,color,power,size in [
            ((6,3.4,1.86),(1,.54,.19),872,2.02),
            ((-5.4,2.1,-3.81),(.39,.61,1),1580,2.12),
            ((1.36,2.9,5.52),(1,.69,.43),216,3.32),
            ((-3.71,-.8,4.39),(.52,.58,1),63,3.76)]:
        bpy.ops.object.light_add(type="AREA",location=point(pos))
        obj = bpy.context.object
        obj.rotation_euler = (-point(pos)).to_track_quat('-Z','Y').to_euler()
        obj.data.energy, obj.data.color, obj.data.size = power,color,size
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 22
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.resolution_x,scene.render.resolution_y = 1920,1080
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = str(OUT/"valley_portrait.png")
    bpy.ops.render.render(write_still=True)



def freight():
    # A paired pulley rides on each wire. The handle clears the domed paper load.
    for s in SIDES:
        q = X*s*.287
        cylinder("Sheave",q,Z,.203,.187,iron,12,False)
        tube_ring("Cheek",q+Z*.106,Z,.167,.041,brass,12)
        cylinder("Nut",q+Z*.142,Z,.084,.086,gold,6,False)
    beam("Carrier",(-.29,0,.13),(.29,0,.13),.119,.121,bronze)
    pipe([(0,0,.13),(0,-.419,.13),(0,-.525,0)],.067,iron)
    pipe([(1.04*cos(j*pi/20),-1.64+1.14*sin(j*pi/20),0) for j in range(21)],.063,brass)
    lathe("Pail",(0,0,0),Y,[(.04,-2.972),(.704,-2.972),(.965,-1.612),(.041,-1.612)],bronze,20)
    for j in range(12):
        d = X*cos(j*pi/6)+Z*sin(j*pi/6)
        pipe([d*.719-Y*2.94,d*.956-Y*1.65],.048,brass,6)
    for y,r in ((-2.956,.762),(-2.76,.788),(-1.767,.956),(-1.59,1.025)):
        tube_ring("Trim",Y*y,Y,r,.061,gold,24)
    paper = material("Cargo","ff5ebc",.05,.49,.13)
    oval(-Y*1.624,(.975,.537,.975),paper,20)
    rng = Random(1011)
    for j in range(38):
        a = j*2.39996
        p = (X*cos(a)+Z*sin(a))*sqrt(j/42)-Y*(1.615-.57*sqrt(1-j/42))
        v = radial(rng.random()*pi)*.125
        mesh("Chips",[p-v-Z*.09,p+v-Z*.09,p+v+Z*.09,p-v+Z*.09],[(0,1,2,3)],gold if j%5==0 else paper)
    finish("CableSkip")


def stock_roll():
    paper = material("Violet stock","8a1bea",.09,.35,.12)
    cylinder("Stock",(0,0,0),X,1.476,6.46,paper,44)
    for s in SIDES:
        p = X*3.31*s
        cylinder("End plate",p,X,1.51,.21,bronze,36)
        for r in (.67,1.346,1.516):
            tube_ring("Flange",p+X*.119*s,X,r,.072,gold,36)
        cylinder("Pillow",p+X*s*.226,X,.534,.39,iron,24)
        cylinder("Nut",p+X*s*.474,X,.31,.23,brass,6)
        for j in range(12):
            d = Y*cos(j*pi/6)+Z*sin(j*pi/6)
            cylinder("Bolt",p+X*.111*s+d*1.171,X,.079,.112,brass,8,False)
    for j in range(9):
        a = j*tau/9
        for k in range(13):
            d = Y*cos(a+.26*sin(k*.3))+Z*sin(a+.26*sin(k*.3))
            cylinder("Foil stamp",X*(k*.5-3)+d*1.476,d,.076,.025,gold,6,False)
    finish("ExteriorRoll")


def rear_bay():
    frame = material("Deep iron trim","103c45",.29,.39)
    box("Back wall",(-5,5,-9),(14,10,.5),frame,.064)
    c = V((7,4.8,-8.88))
    box("Plinth",(7,.48,-9),(10,.96,.5),frame,.063)
    box("Sill",(7,1.03,-8.84),(9.4,.18,.72),brass,.039)
    arch = [c+radial(j*pi/28)*4.51 for j in range(29)]
    solid("Spandrel",[c+V((-5,0,0))]+arch[::-1]+[c+V((5,0,0)),c+V((5,5.2,0)),c+V((-5,5.2,0))],
          .51,frame)
    for r,w,z,mat in ((4.55,.289,0,frame),(4.5,.096,.32,gold),(4.972,.063,.28,bronze)):
        pipe([c+radial(j*pi/28)*r+Z*z for j in range(29)],w,mat)
    for j in range(27):
        oval(c+radial((j+.5)*pi/27)*4.762+Z*.256,[.076]*3,gold,8)
    for i in range(9):
        pipe([(3+i,1,-8.66),(3+i,1.71,-8.66)],.053,brass)
    pipe([(2.38,1.71,-8.66),(11.62,1.71,-8.66)],.071,gold)
    for x in (2.48,11.52):
        cylinder("Pier",(x,2.4,-8.78),Y,.28,4.8,frame,16,False)
        cylinder("Trim",(x,2.4,-8.5),Y,.083,4.8,gold,12,False)
    for s in SIDES:
        box("Base",(s*12,.7,0),(.5,1.4,18),frame,.038)
        box("Frieze",(s*12,9.6,0),(.5,.8,18),frame,.043)
        for z in (-9,-3,3,9):
            box("Post",(s*12,5,z),(.9,10,.8),frame,.055)
            beam("Knee",(s*11.5,2.85,z),(s*9.42,4.76,z),.24,.24,frame)
            for y in (.52,4.61,6.6,9.2):
                box("Post band",(s*12,y,z),(1.13,.22,1.09),brass,.036)


def strike_plate():
    # Recessed enamel annulus under the sliding handle. The short rays are
    # flush inlays so the grips clear the plate even at the end of the stroke.
    lathe("Enamel dial", (0, 1.125, 0), Y,
          [(.45, -.008), (.821, -.008), (.812, .013), (.45, .013)], iron, 56)
    for r, width, paint in [(.814, .019, brass), (.765, .009, gold), (.476, .018, gold)]:
        tube_ring("Dial wire", (0, 1.137, 0), Y, r, width, paint, 48, 5)
    for i in range(32):
        d = V((sin(tau*i/32), 0, cos(tau*i/32)))
        across = Y.cross(d)
        base = Y*1.142
        w = .042 if i%2 == 0 else .021
        tip = .736 if i%2 == 0 else .634
        points = [base+d*.512-across*w, base+d*tip, base+d*.512+across*w,
                  base+d*.563+Y*.009]
        mesh("Ray", points, [(0, 1, 3), (1, 2, 3), (2, 0, 3)], gold if i%2 == 0 else brass)
    cylinder("Piston guide", (0, 1.318, 0), Y, .265, .036, iron, 32)
    tube_ring("Gland", (0, 1.331, 0), Y, .179, .016, gold, 32)
    for i in range(8):
        d = V((sin(tau*i/8), 0, cos(tau*i/8)))
        cylinder("Hex nut", d*.399+Y*1.251, Y, .03, .038, gold, 6, False)


def circuit_panel():
    # Bend a dark enamel escutcheon around the drum behind the four live
    # lenses. The outer pair need deeper seats on the curved wall.
    def at(angle, radius, height):
        return V((radius*sin(angle), height, radius*cos(angle)))

    rows = []
    for i in range(33):
        angle = .965*(i/16-1)
        half = .244-.102*(abs(i-16)/16)**12
        rows.append([at(angle, .875, .68+sign*half) for sign in SIDES])
    mesh("Instrument panel", [p for row in rows for p in row],
         [(i, i+2, i+3, i+1) for i in range(0, 64, 2)], iron, True)
    for side in (0, -1):
        pipe([row[side] for row in rows], .017, gold, 6)
        pipe(rows[side], .017, gold, 6)
    for i in range(4):
        x = (i-1.5)*.335
        z = sqrt(.86**2-x*x)
        cylinder("Socket", (x, .68, z-.048), Z, .164, .266, bronze, 28)
        tube_ring("Jewel bevel", (x, .68, z+.087), Z, .144, .022, gold, 28)
        tube_ring("Gasket", (x, .68, z+.103), Z, .122, .012, ink, 24)
        angle = (i-1.5)*.407
        pipe([at(angle, r, y) for r, y in [(.86,.47), (.875,.407), (.934,.36), (.94,.307)]],
             .026, brass)


def fight_register():
    """A three-place ticket validator between the two trays at the tonic stand.
    Faces point towards the avenue. The glass takes the player's belt icons.
    """
    box("Pedestal", (0, .028, 0), (.752, .056, .315), bronze, .022)
    box("Foot", (0, .055, 0), (.738, .026, .295), gold, .012)
    box("Cabinet", (0, .184, -.021), (.716, .263, .204), iron, .038)
    box("Enamel", (0, .193, .078), (.702, .239, .052), teal, .019)
    for side in SIDES:
        for x in (.347, .321):
            cylinder("Fluting", (side*x, .181, .096), Y, .009, .229, brass, 10)
        for y in (.075, .307):
            cylinder("Rail", (side*.176, y, .095), X, .009, .355, gold, 10)
        for z in (-.082, -.046, -.01):
            cylinder("Runner", (side*.214, .316, z), X, .005, .197, brass, 8)
    # The central medallion sits higher, under a sunburst crown.
    for i in range(-1, 2):
        at = V((.219*i, .192 if i else .221, .115))
        cylinder("Escutcheon", at, Z, .112, .036, bronze, 24)
        cylinder("Glass", at + Z*.021, Z, .099, .009, ink, 28)
        tube_ring("Bezel", at + Z*.020, Z, .103, .009, gold, 32, 6)
        tube_ring("Edge", at + Z*.026, Z, .089, .003, brass, 28, 4)
        for sign in SIDES:
            cylinder("Fastener", at + Z*.024 + Y*.103*sign, Z, .0075, .015, gold, 8, False)
        for n in range(5):
            x = at.x + (n-2)*.021
            box("Reading teeth", (x, .078, .125), (.013, .011, .024), gold, .002)
    for i in range(-3, 4):
        p = V((sin(i*.23), cos(i*.23), 0))
        base = V((0, .221, .077))
        beam("Sunray", base + p*.08, base + p*(.146 if i%2 == 0 else .132), .012, .014, brass)
    finish("FightRegister")


def detonator():
    # Stepped brass base, four independent jewel lights and a sliding T-handle.
    for y,r,h,m in [(.065,1.17,.13,iron),(.16,1.08,.08,gold),(.25,.99,.13,bronze),
                    (.63,.86,.69,red),(.98,.95,.11,brass),(1.08,.9,.09,gold),
                    (1.17,.46,.16,iron),(1.28,.36,.08,brass)]:
        cylinder("Pedestal",(0,y,0),Y,r,h,m,48 if r > .8 else 32)
    strike_plate()
    circuit_panel()
    for i in range(24):
        d = V((sin(i*pi/12),0,cos(i*pi/12)))
        oval(d*.999+Y*.211,[.036]*3,gold,8)
        if abs(d.x) > .85 or (d.z < 0 and abs(d.x) > .4):
            pipe([d*.86+Y*.31,d*.86+Y*.95],.036,brass)
    # The relief faces +Z. Resolve the bezel's local rotation before turning
    # the entire casting to face the rear of the drum, clear of the fluting.
    before = set(bpy.context.scene.objects)
    sun((0,.64,.866),.198,False,miniature=True)
    bpy.context.view_layer.update()
    rear = Matrix.Rotation(pi, 4, 'Z')
    for part in set(bpy.context.scene.objects)-before:
        part.matrix_world = rear @ part.matrix_world
    finish("MasterPedestal")
    for i in range(4):
        x = (i-1.5)*.335
        pos = (x,.68,sqrt(.86**2-x*x)+.095)
        jewel = oval((0,0,0),(.12,.12,.08),lamp)
        jewel.location = (pos[0],-pos[2],pos[1])
        jewel.name = "Circuit"+str(i)
        jewel["finished"] = True
    cylinder("Ram",(0,1.49,0),Y,.134,.81,chrome)
    cylinder("Collar",(0,1.857,0),Y,.178,.09,brass,28)
    cylinder("Handle",(0,1.976,0),X,.112,1.61,bronze)
    # Raised palm block. Its twin chevrons echo the downward stroke.
    box("Palm rest", (0,1.988,0), (.46,.292,.32), brass, .056)
    for s in SIDES:
        box("Inset", (0,1.988,s*.158), (.372,.231,.025), red, .012)
        for y in (1.955, 2.034):
            for flank in SIDES:
                beam("Press", (flank*.111,y+.027,s*.176), (0,y-.027,s*.176), .032, .024, gold)
        tube_ring("Stroke mark", (0,1.53+s*.102,0), Y, .133, .009, bronze, 20, 5)
    for side in SIDES:
        cylinder("Grip",(.52*side,1.976,0),X,.15,.578,red)
        for i in range(7):
            tube_ring("Knurl",((.258+i*.087)*side,1.976,0),X,.147,.016,gold if i in (0,6) else leather,20,5)
        oval((.82*side,1.976,0),(.097,.143,.143),gold)
    finish("Plunger",(0,1.976,0))


def citadel():
    # Two hinged cathedral wings frame the eclipse chamber. Keep the gnomon and
    # lantern separate so the animated mask can emerge through the central iris.
    obsidian = material("Midnight basalt","221933",.32,.41)
    wine = material("Imperial garnet","721433",.28,.34)
    fire = material("Furnace","ff7733",.08,.24,2.7)
    violet = material("Eclipsed glass","bb67ff",.19,.23,2.2)
    for y,r,h,m in [(2,35,4,obsidian),(4.6,33,1.3,bronze),(6,30,1.6,iron),(7.2,28,.9,gold)]:
        cylinder("Buttress",(0,y,-8),Y,r,h,m,48)
    box("Vault",(0,21,-3),(29,31,20),obsidian,.49)
    for j in range(-4,5):
        window(j*3,8,22,7.15,1.07,fire)
    dome(0,36,-3,14.5,14,wine)
    for i in range(3):
        tube_ring("Iris",(0,32,8+i*.52),Z,12.7-i*.94,.61,[bronze,gold,violet][i],72)
    cylinder("Abyss",(0,32,8.78),Z,11.6,.62,ink,64)
    finish("EclipseVault")
    for side in SIDES:
        for i in range(3):
            x = side*(17+i*8)
            h = [36,29,21][i]
            z = [2,0,-3][i]
            box("Keep",(x,h/2,z),(8.3,h,15),wine if i%2 else iron,.33)
            for y in [5,9,h-2,h]:
                box("Stringcourse",(x,y,z),(8.84,.46,15.62),brass,.09)
            for dx in (-2.48,0,2.48):
                window(x+dx,10,h-5,z+7.56,.82,fire if i%2 else violet)
            dome(x,h,z,4.67,6.5,obsidian)
            top = h+15+i*2
            cylinder("Chimney",(x,top/2,-7),Y,2.24,top,obsidian,20)
            for dy in (0,1.5,5,9):
                cylinder("Flashing",(x,top-dy,-7),Y,2.61,.79,brass if dy else fire,24)
            pipe([(x,8,8+z),(x,6,11+z),(x+side*3,6,11+z),(x+side*3,h-2,11+z)],.362,bronze)
        finish("EastKeep" if side>0 else "WestKeep",(side*14,7,0))
    sun((0,32,10.22),9.6)
    finish("DawnSeal",(0,32,10.22))


BUILDERS = {"valley_detonator": detonator, "valley_grand_factory": citadel,
            "valley_fight_register": fight_register,
            "valley_cableway": freight, "valley_train": train, "valley_waterwheel": waterwheel,
            "valley_smokestack": stacks, "valley_lamp": lantern,
            "valley_mill_hall": hall, "valley_clocktower": lambda: crown(1),
            "valley_pack_works": lambda: crown(2), "valley_debris": debris,
            "valley_mountains": mountains, "valley_cliff_terrace": cliff, "valley_aqueduct": aqueduct,
            "valley_waterfall": waterfall, "valley_basin": basin, "valley_curb": curb,
            "sun_clock_emblem": emblem, "dynamite_trunk": trunk, "rail_collector": collector,
            "mill_roller_press": press}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    survey()
    requested = set(sys.argv[sys.argv.index("--")+1:]) if "--" in sys.argv else set()
    requested.discard("--portrait")
    assert requested <= BUILDERS.keys(), requested - BUILDERS.keys()
    if "--portrait" in sys.argv or (not requested and not (OUT / "valley_portrait.png").exists()):
        portrait()
    for name, build in BUILDERS.items():
        if requested and name not in requested:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        palette()
        build()
        out_path = OUT / (name + ".glb")
        pivots = {obj.name: obj.location.copy() for obj in bpy.context.scene.objects}
        result = bpy.ops.export_scene.gltf(
            filepath=str(out_path), export_format='GLB', export_yup=True, export_materials='EXPORT',
            export_normals=True, export_texcoords=name == "valley_waterfall", export_vertex_color='ACTIVE',
            export_animations=False, export_cameras=False, export_lights=False)
        assert 'FINISHED' in result and out_path.stat().st_size > 0, name
        bpy.ops.wm.read_factory_settings(use_empty=True)
        assert 'FINISHED' in bpy.ops.import_scene.gltf(filepath=str(out_path)), name
        meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
        assert {o.name for o in meshes} == set(pivots), (pivots, [o.name for o in meshes])
        for obj in meshes:
            assert (obj.location - pivots[obj.name]).length < .0001, obj.name
            assert len(obj.data.polygons) and not obj.data.validate(), obj.name
            if obj.name in {"AlpineDivide", "GraniteTerraces", "Riverbank", "Larches", "Coping", "WetGranite"}:
                assert obj.data.color_attributes.active_color, obj.name
            if obj.name == "Arcade":
                verify_arcade(obj)
            if obj.name in {"GraniteTerraces","AlpineDivide","WetGranite"}:
                # Nearest terrain extent after rotating each copy around the basin.
                limit = {"GraniteTerraces":87-75-2.2, "AlpineDivide":143-75-2.2,
                         "WetGranite":(79.7-62-2.2)/1.12}[obj.name]
                nearest = max(-(obj.matrix_world @ v.co).y for v in obj.data.vertices)
                if obj.name == "WetGranite":
                    # Worst north-facing cataract yaw and lateral scale.
                    nearest += .1*1.53*max(abs((obj.matrix_world @ v.co).x) for v in obj.data.vertices)
                assert nearest <= limit, obj.name
            if obj.name == "Whitewater":
                assert obj.data.uv_layers.active
        print("VERIFIED", name, out_path.stat().st_size, "bytes", sum(len(o.data.polygons) for o in meshes),
              "triangles", flush=True)
