"""The Velvet Limited: the mail car and hidden saloon behind the Express sign.

Run with Blender --background --factory-startup --python this_file.py.
Authored in Godot metres (+Y up). Colours are stored per vertex under four
finishes, which express_passage.gd replaces with its own shared materials, so
each repeated piece draws at most once per finish.

Pieces that stand against a side wall are authored in wall space: x runs along
the wall, y up and z out into the carriage from the panelling, 3.2 m from the
aisle's centre line.
"""
import sys
from contextlib import contextmanager
from math import cos, sin, pi, tau, sqrt
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import hero_foundry_orbital_aurora as kit
from hero_foundry_orbital_aurora import O, X, Y, Z, v, add, radial, sweep, turn, disk, rod, bar, strut, tube, ball
from prop_mesh import material, mesh

SIDES = (-1, 1)
WALL = 3.2
BAY = 3.0

# Finish name and colour. The palette follows express_pullman and the station.
FINISHES = {
    "Lacquer": material("Lacquer", "ffffff", .04, .42),
    "Brass": material("Brass", "ffffff", .52, .28),
    "Velvet": material("Velvet", "ffffff", .0, .8),
    "Lamp": material("Lamp", "ffffff", .0, .4, 1.0),
    "Signal": material("Signal", "ffffff", .0, .4, 1.0),
}
brass = ("Brass", "e79335")
honey = ("Brass", "ffce72")
steel = ("Brass", "2a2c44")
wine = ("Lacquer", "7a1c3a")
wine_deep = ("Lacquer", "4c1026")
rosewood = ("Lacquer", "743327")
rosewood_deep = ("Lacquer", "4a1f22")
pine = ("Lacquer", "103f49")
jade = ("Lacquer", "1a716c")
ink = ("Lacquer", "15172c")
cream = ("Lacquer", "f3dcb2")
linen = ("Lacquer", "ddb98a")
ruby_case = ("Lacquer", "c62a45")
navy = ("Lacquer", "2c57a8")
plum = ("Lacquer", "7d3a78")
tan = ("Lacquer", "d98a3c")
strap = ("Lacquer", "3c1c28")
night = ("Lacquer", "232a5e")
plank = [("Velvet", c) for c in ("9a5238", "8b4733", "a55d40", "7f402f")]
seam = ("Velvet", "4a2420")
ruby = ("Velvet", "bd1f40")
ruby_deep = ("Velvet", "8c1735")
drape_dark = ("Velvet", "5c1230")
carpet = ("Velvet", "7c1d3b")
carpet_dark = ("Velvet", "591430")
carpet_gold = ("Velvet", "d9963f")
runner = ("Velvet", "17625f")
runner_dark = ("Velvet", "104a50")
canvas = ("Velvet", "d8b27c")
lamp = ("Lamp", "ffc868")
shade = ("Lamp", "ffb04a")
rose_lamp = ("Lamp", "ffc07a")
mint_lamp = ("Lamp", "64ffcb")
signal = ("Signal", "ffffff")


# ------------------------------------------------------------------- Shapes
@contextmanager
def moved(place):
    """Move everything added inside the block."""
    start = len(kit.vertices)
    yield
    for i in range(start, len(kit.vertices)):
        kit.vertices[i] = place(kit.vertices[i])


def on_wall(side, z=0.0):
    """Wall space to carriage space, for the right (+1) or left (-1) wall."""
    return moved(lambda p: v(side*(WALL-p.z), p.y, z+side*p.x))


def turned_about(z=0.0):
    return moved(lambda p: v(-p.x, p.y, z-p.z))


def shifted(x=0.0, y=0.0, z=0.0):
    return moved(lambda p: p+v(x, y, z))


def flat(points, paint, toward):
    """One polygon facing roughly toward the given direction."""
    n = (points[1]-points[0]).cross(points[2]-points[1])
    if n.dot(toward) < 0:
        points = points[::-1]
    add(points, [tuple(range(len(points)))], paint)


def extrude(profile, a, b, paint, o=O, u=X, up=Y):
    """Solid with a (u, up) outline between two offsets along u x up."""
    area = sum(p[0]*q[1]-q[0]*p[1] for p, q in zip(profile, profile[1:]+profile[:1]))
    if area < 0:
        profile = profile[::-1]
    n = u.cross(up)
    sweep([[o+u*x+up*y+n*h for x, y in profile] for h in (a, b)], paint)


def moulding(profile, x0, x1, paint):
    """A (z, y) section run along the wall."""
    extrude([(y, z) for z, y in profile], x0, x1, paint, O, Y, Z)


def outline(w, d, r, y, n=4):
    r = min(r, w*.49, d*.49)
    pts = []
    for k, (sz, sx) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(n+1):
            a = (k+i/n)*pi/2
            pts.append(v(sx*(w/2-r)+r*sin(a), y, sz*(d/2-r)+r*cos(a)))
    return pts


def slab(c, w, d, r, y0, y1, paint, cut=.012, n=3):
    """Rounded block between two heights with softened edges."""
    sweep([[c+p for p in outline(w-2*e, d-2*e, max(r-e, .004), y, n)]
           for y, e in ((y0, cut), (y0+cut, 0), (y1-cut, 0), (y1, cut))], paint)


def cushion(c, w, d, h, paint, r=.055, crown=.02):
    """Stuffed cushion standing on c."""
    rows = [(0, r*.7), (r*.35, r*.12), (r, 0), (h-r, 0), (h-r*.4, r*.1), (h-r*.1, r*.42), (h, r), (h+crown, r+min(w, d)*.2)]
    sweep([[c+p for p in outline(w-2*e, d-2*e, .07, y, 3)] for y, e in rows], paint)


def bead(o, w, h, r, paint):
    """Thin raised rectangle on a face looking along +Z."""
    pts = [o+v(x*w*.5, y*h*.5) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for a, b in zip(pts, pts[1:]+pts[:1]):
        d = (b-a).normalized()*r*.7
        rod(a-d, b+d, r, paint, 4)


def panel(o, w, h, paint, line=honey, depth=.022):
    """Raised field with a bevelled edge and a gilt bead, on a +Z face."""
    e = .035
    rows = [[o+v(x*(w*.5-k), y*(h*.5-k), z) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for k, z in ((0, -.005), (0, .004), (e, depth))]
    sweep(rows, paint)
    bead(o+Z*.006, w+.05, h+.05, .009, line)


def ring(c, r, wire, paint, axis=Z, n=24):
    turn(c, axis, [(wire*sin(i*tau/4), r+wire*cos(i*tau/4)) for i in range(4)], paint, n, True)


def crest(o, s, rim=honey, heart=jade):
    """The station's winged diamond, on a +Z face."""
    for k, z, paint in ((1, .012, rim), (.62, .024, heart)):
        extrude([(k*s, 0), (0, k*s), (-k*s, 0), (0, -k*s)], 0, z, paint, o)
    for side in SIDES:
        for i in range(3):
            a = o+v(side*s*(1.08-i*.2), s*(.2-.27*i), .012)
            b = a+v(side*s*(1.5-.24*i), s*.36)
            u = (b-a).normalized()
            w = Z.cross(u)*.06*s
            extrude([(0, -.06*s), ((b-a).length, -.045*s), ((b-a).length, .02*s), (0, .06*s)], -.012, .012, rim, a, u, Z.cross(u))


def diamond(x, z, a, b, y, paint):
    flat([v(x-a, y, z), v(x, y, z+b), v(x+a, y, z), v(x, y, z-b)], paint, Y)


def lath(x0, x1, z0, z1, y, paint):
    flat([v(x0, y, z0), v(x1, y, z0), v(x1, y, z1), v(x0, y, z1)], paint, Y)


def commit(name, crease=.6):
    """Turn the collected faces into one mesh with a surface per finish."""
    used = list(dict.fromkeys(p[0] for p in kit.finishes))
    obj = mesh(name, kit.vertices, kit.faces, FINISHES[used[0]], smooth=True)
    for finish in used[1:]:
        obj.data.materials.append(FINISHES[finish])
    obj.data.polygons.foreach_set("material_index", [used.index(p[0]) for p in kit.finishes])
    obj.data.set_sharp_from_angle(angle=crease)
    # Plain sRGB values: eight bits per channel keep the dark lacquers clean.
    tint = obj.data.color_attributes.new("Tint", "FLOAT_COLOR", "CORNER")
    colors = []
    for face, paint in zip(kit.faces, kit.finishes):
        colors += [*(c/255 for c in bytes.fromhex(paint[1])), 1.0]*len(face)
    tint.data.foreach_set("color", colors)
    assert not obj.data.validate(), name
    triangles = sum(len(f)-2 for f in kit.faces)
    print("PIECE %-14s %6d triangles, %d finishes" % (name, triangles, len(used)))
    kit.vertices.clear()
    kit.faces.clear()
    kit.finishes.clear()


# ---------------------------------------------------------------- The shell
HALF, SILL, SPRING, RISE = 1.14, 1.09, 2.27, .29


def opening(grow=0.0, n=14):
    """Window outline, counterclockwise from the lower left corner."""
    pts = [(-HALF, SILL), (HALF, SILL)]
    for i in range(n+1):
        a = pi*i/n
        # A flattened arch: nearly square shoulders, like the Pullman's.
        x = HALF*(1 if cos(a) >= 0 else -1)*abs(cos(a))**.55
        pts.append((x, SPRING+RISE*sin(a)**.8))
    if not grow:
        return pts
    wide = []
    for i, p in enumerate(pts):
        p = v(*p)
        a = (p-v(*pts[i-1])).normalized()
        b = (v(*pts[(i+1) % len(pts)])-p).normalized()
        out = (a.cross(Z)+b.cross(Z)).normalized()
        wide.append(tuple(p+out*grow/out.dot(a.cross(Z)))[:2])
    return wide


def hoop(section, paint):
    """Moulding around the window from (grow, z) section points."""
    if sum(p[0]*q[1]-q[0]*p[1] for p, q in zip(section, section[1:]+section[:1])) > 0:
        section = section[::-1]
    rings = [[v(x, y, z) for x, y in opening(g)] for g, z in section]
    sweep([[r[i] for r in rings] for i in range(len(rings[0]))], paint, True)


def side_wall(field, dado):
    """One bay of panelling with its window, in wall space."""
    top = 2.9
    h = BAY*.5
    flat([v(-h, 0), v(h, 0), v(h, .98), v(-h, .98)], dado, Z)
    pts = opening()
    flat([v(-h, .98), v(h, .98), v(h, SILL), v(-h, SILL)], field, Z)
    for s in SIDES:
        flat([v(s*h, SILL), v(s*HALF, SILL), v(s*HALF, SPRING), v(s*h, SPRING)], field, Z)
        flat([v(s*h, SPRING), v(s*HALF, SPRING), v(s*HALF, top), v(s*h, top)], field, Z)
    for (a, b), (c, d) in zip(pts[2:], pts[3:]):
        flat([v(a, b), v(c, d), v(c, top), v(a, top)], field, Z)
    # Deep reveal, rosewood casing and a rolled gilt lip.
    hoop([(.012, .02), (0, .0), (0, -.115), (.012, -.115)], rosewood_deep)
    hoop([(.0, -.012), (.0, .034), (.07, .034), (.09, .018), (.09, -.012)], rosewood)
    hoop([(.0+.013*cos(k*tau/4), .036+.013*sin(k*tau/4)) for k in range(4)], honey)
    # Glazing bars, clear of the glass behind them.
    for x in (-.62, .62):
        bar(v(x, (SILL+SPRING+RISE)*.5, -.07), (.034, SPRING+RISE-SILL-.01, .04), brass)
    bar(v(0, 2.1, -.07), (HALF*2, .034, .034), brass)
    # Sill and skirting.
    moulding([(0, .985), (.1, .985), (.13, 1.0), (.13, 1.035), (.115, 1.05), (0, 1.05)], -h, h, rosewood)
    rod(v(-h, 1.018, .131), v(h, 1.018, .131), .011, honey, 5)
    moulding([(0, 0), (.035, 0), (.035, .13), (.02, .16), (0, .16)], -h, h, rosewood_deep)


def pier(x, paint, line=honey):
    """Pilaster between two windows."""
    for w, z, y0, y1, tone in ((.26, .05, .98, 2.9, paint), (.31, .07, 1.05, 1.2, rosewood_deep), (.31, .07, 2.68, 2.82, rosewood_deep)):
        slab(v(x, 0, z*.5), w, z+.02, .012, y0, y1, tone, .008, 1)
    for d in (-.06, 0, .06):
        bar(v(x+d, 1.94, .062), (.022, 1.3, .016), line)
    crest(v(x, 2.75, .07), .035)
    slab(v(x, 0, .02), .26, .06, .01, .14, .985, rosewood, .008, 1)


def cornice(front, line=honey):
    h = BAY*.5
    moulding([(0, 2.82), (.06, 2.82), (.09, 2.86), (.09, 2.95), (.15, 3.0), (.15, 3.05), (0, 3.05)], -h, h, front)
    rod(v(-h, 2.835, .068), v(h, 2.835, .068), .014, line, 5)
    rod(v(-h, 3.02, .152), v(h, 3.02, .152), .02, line, 6)


# Half of the roof line from wall to crown: cove, clerestory step, shallow top.
COVE = [(WALL*1.0-.0, 3.04)]+[(1.3+1.9*cos(pi/2*i/8), 3.04+.42*sin(pi/2*i/8)) for i in range(1, 9)]
CLERE = [(1.3, 3.46), (1.3, 3.66)]
CROWN = [(1.3*cos(pi/2*i/5), 3.66+.13*sin(pi/2*i/5)) for i in range(6)]


def roof(cove, crown, slats):
    h = BAY*.5
    for s in SIDES:
        for line, paint in ((COVE, cove), (CROWN, crown)):
            rows = [[v(s*x, y, z) for x, y in line] for z in (-h, h)]
            n = len(line)
            quads = [(i, i+1, n+i+1, n+i) for i in range(n-1)]
            add(rows[0]+rows[1], [q if s < 0 else q[::-1] for q in quads], paint)
        flat([v(s*1.3, 3.46, -h), v(s*1.3, 3.46, h), v(s*1.3, 3.66, h), v(s*1.3, 3.66, -h)], rosewood_deep, X*-s)
        # Ventilator lights in the clerestory.
        for i in range(4):
            z = (i-1.5)*.68
            bar(v(s*1.292, 3.565, z), (.02, .105, .5), rose_lamp)
            for k in (-.27, .27):
                bar(v(s*1.285, 3.56, z+k), (.03, .17, .03), brass)
        rod(v(s*1.3, 3.462, -h), v(s*1.3, 3.462, h), .022, honey, 6)
        rod(v(s*1.29, 3.655, -h), v(s*1.29, 3.655, h), .013, honey, 5)
        if slats:
            for i in range(1, 8):
                x, y = COVE[i]
                rod(v(s*x, y, -h), v(s*x, y, h), .012, rosewood_deep, 4)
        else:
            # Gilt lining on the enamelled cove.
            for i in (2, 6):
                x, y = COVE[i]
                rod(v(s*x, y, -h+.2), v(s*x, y, h-.2), .008, honey, 4)
            for z in (-h+.2, h-.2):
                tube([v(s*x, y, z) for x, y in COVE[2:7]], .008, honey, 4)


def rib(z):
    """Roof bow over a pier."""
    half = [*COVE, *CLERE[1:], *CROWN[1:]]
    line = [v(x, y, z) for x, y in half]+[v(-x, y, z) for x, y in half[-2::-1]]
    rows, gilt = [], []
    for i, p in enumerate(line):
        d = (line[min(i+1, len(line)-1)]-line[max(i-1, 0)]).normalized()
        inward = Z.cross(d) if Z.cross(d).dot(v(0, 2.2, z)-p) > 0 else -Z.cross(d)
        section = [(-.02, .1), (.055, .1), (.075, .07), (.075, -.07), (.055, -.1), (-.02, -.1)]
        rows.append([p+inward*a+Z*b for a, b in section])
        gilt.append(p+inward*.078)
    sweep([r[::-1] for r in rows], rosewood)
    tube(gilt, .016, honey, 5)


def boards():
    """Floor boards. The top sits below y = 0 so paper lies clear of it."""
    lath(-3.3, 3.3, -BAY*.5, BAY*.5, -.03, seam)
    count = 22
    for j in range(count):
        x = (j-(count-1)*.5)*.3
        k = j*7 % 4
        joint = -BAY*.5+BAY*((j*5 % 11)+1)/12
        for a, b, tone in ((-BAY*.5, joint-.003, k), (joint+.003, BAY*.5, (k+1+j % 2) % 4)):
            lath(x-.146, x+.146, a, b, -.018, plank[tone])


def mail_lamp():
    """Guarded porter's lamp on the crown of the roof."""
    turn(v(0, 3.79, 0), -Y, [(0, .2), (.03, .2), (.05, .15), (.2, .13), (.24, .24), (.3, .27), (.33, .25)], brass, 20)
    turn(v(0, 3.47, 0), -Y, [(0, .225), (.06, .22), (.13, .17), (.17, .1), (.185, .02)], lamp, 20)
    ring(v(0, 3.4, 0), .235, .012, honey, Y, 20)
    for i in range(6):
        ray = radial(tau*i/6, X, Z)
        tube([v(0, 3.46, 0)+ray*.25, v(0, 3.39, 0)+ray*.24, v(0, 3.31, 0)+ray*.17, v(0, 3.27, 0)+ray*.03], .01, brass, 4)
    turn(v(0, 3.285, 0), -Y, [(0, .04), (.02, .045), (.04, .01)], honey, 10)


def saloon_lamp():
    """Stepped opal bowl under a gilded rose."""
    turn(v(0, 3.79, 0), -Y, [(0, .34), (.025, .34), (.04, .28), (.065, .27), (.08, .16), (.2, .05), (.3, .045)], honey, 24)
    for y, r, h in ((3.47, .36, .075), (3.4, .27, .07), (3.335, .17, .07)):
        turn(v(0, y, 0), -Y, [(0, r-.02), (.012, r), (h-.02, r*.98), (h, r*.86)], lamp, 24)
        turn(v(0, y+.006, 0), -Y, [(-.012, r-.02), (-.012, r+.022), (.008, r+.026), (.012, r-.02)], brass, 24)
    turn(v(0, 3.268, 0), -Y, [(0, .06), (.02, .062), (.05, .03), (.07, .034), (.1, .006)], honey, 12)


def mail_bay():
    boards()
    for s in SIDES:
        with on_wall(s):
            side_wall(jade, pine)
            pier(s*BAY*.5, rosewood, brass)
            cornice(pine)
        # Runner on each side of the trolley.
        x = s*1.62
        lath(x-.925, x+.925, -1.5, 1.5, -.012, runner_dark)
        lath(x-.86, x+.86, -1.5, 1.5, -.009, carpet_gold)
        lath(x-.83, x+.83, -1.5, 1.5, -.006, runner)
        for i in range(4):
            z = (i-1.5)*.75
            for d in SIDES:
                diamond(x+d*.7, z, .045, .11, -.003, carpet_gold)
    roof(linen, jade, True)
    rib(BAY*.5)
    mail_lamp()
    commit("MailBay")


def drape(top, bottom, outward, width, pleats=5, tie=.55):
    """Gathered curtain with a gilt tie, hanging in front of a +Z face."""
    for i in range(pleats):
        k = i/(pleats-1)
        path = []
        for t in (0, .2, .4, tie, .66, .82, 1):
            pull = max(0, 1-abs(t-tie)/.45)**1.3
            x = (k-.5)*width*(1-.5*pull)+outward*width*.24*pull
            path.append(top.lerp(bottom, t)+v(x, 0, .03 if i % 2 else 0))
        tube(path, lambda t: width*(.115+.03*abs(t-tie)), ruby if i % 2 else ruby_deep, 7)
    c = top.lerp(bottom, tie)+v(outward*width*.24, 0, .015)
    # Rope tie around the gathered cloth, and its tassel.
    loop = outline(width*.5+.08, .15, .06, 0, 3)
    rows = []
    for i, p in enumerate(loop):
        d = (loop[(i+1) % len(loop)]-loop[i-1]).normalized()
        rows.append([c+p+Y*p.x*outward*.12+radial(tau*m/6, Y.cross(d), Y)*.017 for m in range(6)])
    sweep(rows, honey, True)
    turn(c+v(-outward*width*.12, -.02, .095), -Y, [(0, .012), (.03, .026), (.05, .014), (.06, .024), (.15, .032), (.155, .01)], honey, 10)


def pelmet():
    """Scalloped valance with a gilt fringe under a rosewood box."""
    n = 5
    w = 2.52/n
    for i in range(n):
        x = (i-(n-1)*.5)*w
        edge = [(w*.5*cos(pi*j/8), -.13*sin(pi*j/8)) for j in range(9)]
        shape = [(a, b) for a, b in edge]+[(-w*.5, .2), (w*.5, .2)]
        extrude(shape, .15, .175, ruby if i % 2 == 0 else ruby_deep, v(x, 2.62, 0))
        tube([v(x+a, 2.62+b, .17) for a, b in edge], .013, honey, 5)
        turn(v(x+w*.5, 2.63, .175), -Y, [(0, .012), (.02, .024), (.05, .02), (.1, .026), (.105, .006)], honey, 6)
    turn(v(-w*n*.5, 2.63, .175), -Y, [(0, .012), (.02, .024), (.05, .02), (.1, .026), (.105, .006)], honey, 6)
    slab(v(0, 0, .1), 2.62, .2, .02, 2.76, 2.85, rosewood, .012, 2)


def saloon_bay():
    boards()
    for s in SIDES:
        with on_wall(s):
            side_wall(wine, wine_deep)
            pier(s*BAY*.5, rosewood)
            cornice(wine)
            pelmet()
            for side in SIDES:
                drape(v(side*1.13, 2.79, .075), v(side*1.15, 1.07, .075), side, .34)
    # Broad carpet: gilt double border, a chain of diamonds and one rosette.
    for a, y, paint in ((2.02, -.015, carpet_dark), (1.84, -.012, carpet_gold), (1.8, -.009, carpet_dark), (1.7, -.006, carpet_gold),
                        (1.675, -.003, carpet)):
        lath(-a, a, -1.5, 1.5, y, paint)
    for s in SIDES:
        for i in range(6):
            diamond(s*1.93, (i-2.5)*.5, .045, .13, -.011, carpet_gold)
    for i in range(16):
        a = tau*i/16
        long = i % 2 == 0
        p, q = radial(a, X, Z), radial(a+pi/2, X, Z)
        r = .98 if long else .66
        flat([p*.24+Y*-.0015, p*r*.62+q*.075+Y*-.0015, p*r+Y*-.0015, p*r*.62-q*.075+Y*-.0015], carpet_gold if long else carpet_dark, Y)
    flat([radial(tau*i/20, X, Z)*.19+Y*-.0015 for i in range(20)], carpet_dark, Y)
    diamond(0, 0, .1, .1, -.0008, carpet_gold)
    roof(cream, wine, False)
    rib(BAY*.5)
    saloon_lamp()
    commit("SaloonBay")


# ------------------------------------------------------------------ Luggage
def straps(o, w, d, h, at=.27):
    for s in SIDES:
        bar(o+v(s*w*at, h*.5, 0), (.05, h+.012, d+.016), strap)
        bar(o+v(s*w*at, h*.63, d*.5+.012), (.066, .06, .016), honey)
        bar(o+v(s*w*at, h*.63, d*.5+.017), (.03, .026, .016), strap)


def corners(o, w, d, h, size=.062):
    for s in SIDES:
        for z in SIDES:
            for y in (size*.42, h-size*.42):
                bar(o+v(s*(w*.5-size*.4), y, z*(d*.5-size*.4)), (size, size*.95, size), brass)


def grip(o, w, paint=strap):
    """Carrying handle on a +Z face."""
    tube([o+v(x*w, y, z) for x, y, z in ((-1, .012, 0), (-.95, .008, .03), (-.6, -.014, .042), (.6, -.014, .042), (.95, .008, .03), (1, .012, 0))],
         .012, paint, 6)
    for s in SIDES:
        bar(o+v(s*w, .012, .004), (.036, .036, .014), honey)


def suitcase(o, w, d, h, paint):
    slab(o, w, d, .035, 0, h, paint, .016, 3)
    slab(o, w+.01, d+.01, .038, h*.6, h*.6+.014, honey, .003, 3)
    corners(o, w, d, h, .055)
    straps(o, w, d, h)
    grip(o+v(0, h*.4, d*.5), .075)


def steamer(o, w, d, h, paint, trim=rosewood):
    """Cabin trunk: domed lid, wooden slats, brass lock and rivets."""
    lid = h*.66
    slab(o, w, d, .02, 0, lid, paint, .01, 2)
    n = 8
    dome = [(d*.5, lid)]+[(d*.5*cos(pi*i/n), lid+.02+(h-lid-.02)*sin(pi*i/n)**.75) for i in range(n+1)]+[(-d*.5, lid)]
    for a, b, grow, tone in ((-w*.5, w*.5, 0, paint), (-w*.5-.008, -w*.5+.045, .008, brass), (w*.5-.045, w*.5+.008, .008, brass),
                             (-w*.2-.03, -w*.2+.03, .01, trim), (w*.2-.03, w*.2+.03, .01, trim)):
        extrude([(y+(grow if y > lid+.03 else 0), z*(1+grow*2/d)) for z, y in dome], a, b, tone, o, Y, Z)
    slab(o, w+.014, d+.014, .022, lid-.012, lid+.014, honey, .004, 2)
    for x in (-w*.2, w*.2):
        bar(o+v(x, lid*.5, 0), (.06, lid-.03, d+.02), trim)
    for s in SIDES:
        for z in SIDES:
            bar(o+v(s*(w*.5-.022), lid*.5, z*(d*.5-.022)), (.06, lid+.004, .06), brass)
    slab(o, w+.012, d+.012, .022, .0, .035, brass, .006, 2)
    bar(o+v(0, lid-.005, d*.5+.012), (.085, .11, .02), brass)
    disk(o+v(0, lid-.02, d*.5+.024), .02, .012, honey, Z, 10)
    for s in SIDES:
        for y in (.09, .19):
            ball(o+v(s*w*.2, y, d*.5+.014), .011, honey, 6)


def hatbox(o, r, h, paint, lid):
    turn(o, Y, [(0, r-.008), (.008, r), (h, r)], paint, 22)
    turn(o+Y*(h-.055), Y, [(0, r), (.0, r+.012), (.05, r+.012), (.062, r+.002), (.068, r-.02)], lid, 22)
    ring(o+Y*(h-.052), r+.01, .008, honey, Y, 22)
    tube([o+v(-r*.55, h+.01, 0), o+v(-r*.3, h+.05, 0), o+v(r*.3, h+.05, 0), o+v(r*.55, h+.01, 0)], .009, strap, 5)


def mailbag(o, r, h, paint=canvas):
    """Slumped canvas sack, tied at the neck."""
    rows = []
    for t, k in ((0, .78), (.06, .98), (.25, 1.06), (.5, .98), (.68, .74), (.77, .34), (.82, .26), (.88, .36), (1, .5)):
        rows.append([o+v(0, t*h, 0)+radial(-tau*i/14, X, Z)*r*k*(1+.05*sin(3*tau*i/14+t*5)*(1 if t > .5 else .4)) for i in range(14)])
    sweep(rows, paint)
    ring(o+Y*h*.8, r*.31, .014, ruby_case, Y, 12)
    extrude([(-.07, -.045), (.07, -.045), (.07, .045), (-.07, .045)], 0, .012, cream, o+v(0, h*.36, r*1.03))
    extrude([(-.035, -.012), (.035, -.012), (.035, .012), (-.035, .012)], .01, .016, ruby_case, o+v(0, h*.36, r*1.03))


def locker():
    """Low cabinet under a mail car window: three doors with label holders."""
    d = .42
    slab(v(0, 0, d*.5+.01), 2.5, d-.04, .02, 0, .07, ink, .008, 2)
    slab(v(0, 0, d*.5+.01), 2.54, d, .02, .06, .44, pine, .008, 2)
    slab(v(0, 0, d*.5+.01), 2.58, d+.03, .025, .435, .48, rosewood, .01, 2)
    rod(v(-1.27, .457, d+.027), v(1.27, .457, d+.027), .012, honey, 5)
    for i in range(3):
        o = v((i-1)*.835, .25, d+.012)
        panel(o, .7, .24, jade, brass)
        bar(o+v(0, .035, .026), (.17, .062, .012), honey)
        bar(o+v(0, .035, .03), (.14, .036, .012), cream)
        ball(o+v(0, -.05, .034), .018, honey, 8)
    for x in (-.4175, .4175):
        bar(v(x, .25, d+.012), (.03, .33, .016), brass)
    # Low gallery so nothing slides off on the curves.
    rod(v(-1.25, .56, d+.0), v(1.25, .56, d+.0), .01, honey, 6)
    for i in range(7):
        rod(v((i-3)*.416, .475, d), v((i-3)*.416, .56, d), .008, honey, 5)


def load(name, parts):
    locker()
    for x, part in zip((-.84, 0, .84), parts):
        with shifted(x, .48, .2):
            part()
    commit(name)


def loads():
    def pile(a, b):
        def build():
            suitcase(O, .72, .36, .21, a)
            suitcase(v(.03, .222, -.01), .58, .32, .16, b)
        return build
    load("LuggageA", (lambda: steamer(O, .7, .36, .43, ruby_case), pile(navy, tan), lambda: (hatbox(v(-.17, 0, 0), .165, .24, cream, ruby_case),
         hatbox(v(.2, 0, .01), .14, .2, jade, honey_card))))
    load("LuggageB", (pile(plum, cream), lambda: (mailbag(v(-.17, 0, 0), .165, .43), mailbag(v(.2, 0, .01), .15, .37)),
         lambda: steamer(O, .7, .36, .43, jade)))


honey_card = ("Lacquer", "f0b04e")


def trolley():
    """Sorting trolley: .95 x 3.04 m decks at the old heights, on spoked wheels."""
    posts = [(x, z) for x in (-.405, .405) for z in (-1.4, 0, 1.4)]
    for y, top in ((.31, True), (1.01, True), (1.74, False)):
        slab(v(0, y-.045, 0), .91, 3.0, .05, 0, .06, rosewood, .012, 4)
        # Rolled brass rim around each deck.
        path = [v(p.x, y-.012, p.z) for p in outline(.93, 3.02, .06, 0, 4)]
        rows = []
        for i, p in enumerate(path):
            d = (path[(i+1) % len(path)]-path[i-1]).normalized()
            n = Y.cross(d)
            rows.append([p+radial(tau*k/6, n, Y)*.024 for k in range(6)])
        sweep(rows, brass, True)
        for j in range(5):
            bar(v((j-2)*.168, y+.018, 0), (.15, .012, 2.86), tan_board[j % 2])
        if top:
            for x in (-.43, .43):
                rod(v(x, y+.16, -1.38), v(x, y+.16, 1.38), .011, honey, 6)
    for x, z in posts:
        turn(v(x, .33, z), Y, [(0, .04), (.03, .042), (.05, .024), (.62, .024), (.645, .04), (.72, .04), (.745, .024), (1.35, .024), (1.375, .04), (1.41, .04)],
             honey, 10)
        turn(v(x, 1.755, z), Y, [(0, .034), (.02, .036), (.035, .018), (.055, .03), (.08, .022), (.09, .004)], honey, 10)
    # Rail around the top with a canvas mail roll and flat parcels.
    for a, b in ((v(-.405, 1.83, -1.4), v(-.405, 1.83, 1.4)), (v(.405, 1.83, -1.4), v(.405, 1.83, 1.4))):
        rod(a, b, .011, honey, 6)
    for x in SIDES:
        for z in SIDES:
            c = v(x*.34, .145, z*1.29)
            turn(c, X, [(-.03, .105), (-.03, .142), (.03, .142), (.03, .105)], ink, 20, True)
            for s in SIDES:
                ring(c+X*s*.03, .112, .009, honey, X, 20)
            for i in range(8):
                ray = radial(tau*i/8, Y, Z)
                rod(c+ray*.02, c+ray*.112, .011, ruby_case, 5)
            turn(c, X, [(-.045, .03), (-.03, .042), (.03, .042), (.045, .03)], brass, 12)
            for s in SIDES:
                bar(c+v(s*.062, .055, 0), (.014, .15, .07), steel)
            bar(c+v(0, .125, 0), (.14, .02, .1), steel)
    rod(v(-.34, .145, 1.29), v(.34, .145, 1.29), .016, steel, 8)
    rod(v(-.34, .145, -1.29), v(.34, .145, -1.29), .016, steel, 8)
    # Sign boards between the end posts. Their faces stop short of the labels.
    for s in SIDES:
        y = 1.48 if s > 0 else 1.41
        h = .44
        with moved(lambda p: v(s*p.x, p.y, s*p.z)):
            z = 1.5
            slab(v(0, 0, z+.045), .94, .05, .012, y-h*.5-.03, y+h*.5+.03, rosewood, .01, 2)
            slab(v(0, 0, z+.058), .92, .035, .012, y-h*.5-.022, y+h*.5+.022, honey, .008, 2)
            slab(v(0, 0, z+.066), .87, .03, .01, y-h*.5, y+h*.5, ink, .006, 2)
            for x in SIDES:
                for q in (-.13, .13):
                    bar(v(x*.405, y+q, 1.45), (.05, .035, .12), honey)

    with shifted(0, .334, 0):
        with turned_quarter():
            steamer(v(-.88, 0, 0), .74, .5, .46, ruby_case)
            suitcase(v(0, 0, 0), .72, .5, .24, jade)
            suitcase(v(.02, .252, 0), .6, .42, .18, cream)
            steamer(v(.88, 0, 0), .74, .5, .46, navy)
    with shifted(0, 1.034, 0):
        with turned_quarter():
            suitcase(v(-.9, 0, 0), .74, .52, .26, tan)
            suitcase(v(-.88, .272, 0), .62, .42, .2, plum)
            steamer(v(0, 0, 0), .76, .5, .5, wine)
            suitcase(v(.92, 0, 0), .66, .5, .22, navy)
            hatbox(v(.78, .232, 0), .19, .26, cream, ruby_case)
    with shifted(0, 1.764, 0):
        with turned_quarter():
            suitcase(v(-.8, 0, 0), .8, .5, .15, jade)
            for k, (r, tone) in enumerate(((.075, canvas), (.075, canvas), (.075, linen))):
                y = .078+(.128 if k == 2 else 0)
                z = 0 if k == 2 else (k-.5)*.155
                rod(v(.25, y, z), v(1.0, y, z), r, tone, 14)
                for x in (.42, .83):
                    turn(v(x-.018, y, z), X, [(0, r), (0, r+.007), (.036, r+.007), (.036, r)], ruby_case, 14, False)
    commit("Trolley")


tan_board = (("Velvet", "c98a55"), ("Velvet", "b97a48"))


def turned_quarter():
    """Case fronts face the aisle on the right."""
    return moved(lambda p: v(p.z, p.y, -p.x))


# ---------------------------------------------------------------- Partition
def bulkhead(field, dado, inner, clear=.12):
    """One face of a cross wall: panelling from the portal to the side wall."""
    for s in SIDES:
        flat([v(s*inner, 0), v(s*3.4, 0), v(s*3.4, 3.9), v(s*inner, 3.9)], field, Z)
        w = 3.06-inner-clear
        c = s*(3.06-w*.5)
        extrude([(s*inner, .92), (s*3.4, .92), (s*3.4, 1.0), (s*inner, 1.0)], 0, .035, rosewood)
        rod(v(s*inner, .96, .038), v(s*3.4, .96, .038), .012, honey, 5)
        extrude([(s*inner, 0), (s*3.4, 0), (s*3.4, .15), (s*inner, .15)], 0, .03, rosewood_deep)
        panel(v(c, .54), w, .56, dado)
        panel(v(c, 1.9), w, 1.55, dado)
        crest(v(c, 1.9, .022), .11)


def leaf(s):
    """One sliding leaf, 1.31 m wide, front to +Z with its foot at y = 0."""
    x = s*.655
    slab(v(x, 0, 0), 1.3, .09, .01, .012, 2.63, jade, .008, 1)
    for y, h in ((.46, .6), (1.28, .5)):
        panel(v(x, y, .046), 1.04, h, pine)
    crest(v(x, 1.28, .068), .1)
    # Arched light of ribbed night glass over the sign.
    shape = [(-.46, 0), (.46, 0)]+[(.46*cos(pi*i/12), .24+.22*sin(pi*i/12)) for i in range(13)]
    o = v(x, 2.06, .046)
    extrude(shape, -.004, .012, night, o)
    for i in range(-3, 4):
        k = i*.12
        rod(o+v(k, .01, .012), o+v(k, .24+.22*sqrt(1-(k/.46)**2)-.01, .012), .008, brass, 4)
    path = [o+v(a, b, .012) for a, b in shape]
    for a, b in zip(path, path[1:]+path[:1]):
        if (b-a).length > 1e-6:
            rod(a, b, .017, honey, 6)
    bar(v(x, .085, .05), (1.22, .11, .012), brass)
    bar(v(s*.035, 1.32, .052), (.05, 2.58, .03), brass)
    # Tall pull with turned ends.
    px = s*.105
    tube([v(px, .86, .045), v(px, .87, .1), v(px, .93, .115), v(px, 1.27, .115), v(px, 1.33, .1), v(px, 1.34, .045)], .018, honey, 8)
    for y in (.87, 1.33):
        disk(v(px, y, .052), .034, .014, brass, Z, 12)


def gate():
    for s in SIDES:
        leaf(s)
    slab(v(0, 0, .125), 1.86, .05, .02, 1.58, 1.98, brass, .012, 2)
    slab(v(0, 0, .148), 1.79, .03, .015, 1.61, 1.95, ink, .006, 2)
    for x in (-.86, .86):
        for y in (1.65, 1.91):
            disk(v(x, y, .165), .014, .01, honey, Z, 8)
    commit("Partition")


def portal():
    """Fixed bulkhead between the cars, around the leaves."""
    with shifted(z=-10.5):
        for s, field, dado in ((1, jade, pine), (-1, wine, wine_deep)):
            with moved(lambda p: v(p.x*s, p.y, p.z*s)):
                with shifted(z=.105):
                    bulkhead(field, dado, 1.45, .36)
                    flat([v(-1.45, 2.64), v(1.45, 2.64), v(1.45, 3.9), v(-1.45, 3.9)], field, Z)
                    # Name board over the door.
                    slab(v(0, 0, .035), 2.96, .1, .02, 2.68, 3.24, brass, .014, 2)
                    slab(v(0, 0, .065), 2.86, .05, .015, 2.73, 3.19, ink if s > 0 else wine_deep, .008, 2)
                    if s < 0:
                        crest(v(0, 2.96, .09), .13)
                    for x in (-1.3, 1.3):
                        crest(v(x, 2.96, .09), .055)
                    for side in SIDES:
                        # Interlock lamps turn mint when the leaves open.
                        x = side*1.64
                        rod(v(x, 1.12, .055), v(x, 2.02, .055), .03, signal, 10)
                        for y0 in (1.07, 1.99):
                            turn(v(x, y0, .055), Y, [(0, .03), (.012, .045), (.068, .045), (.08, .03)], honey, 12)
                            bar(v(x, y0+.04, .02), (.05, .05, .07), brass)
        for s in SIDES:
            slab(v(s*1.395, 0, 0), .17, .33, .02, 0, 2.7, rosewood, .012, 2)
            for z in (-.168, .168):
                bar(v(s*1.395, 1.36, z), (.05, 2.5, .016), brass)
            slab(v(s*1.395, 0, 0), .2, .37, .02, 0, .16, brass, .012, 2)
        slab(v(0, 0, 0), 2.62, .24, .01, 2.645, 2.72, rosewood, .01, 1)
        extrude([(-1.31, -.02), (1.31, -.02), (1.31, -.004), (-1.31, -.004)], -.16, .16, brass)


def platform_doors():
    """Boarding doors at the near end, facing down the car."""
    with moved(lambda p: v(-p.x, p.y, 1.275-p.z)):
        bulkhead(jade, pine, 1.2)
        flat([v(-1.2, 0), v(1.2, 0), v(1.2, 3.9), v(-1.2, 3.9)], jade, Z)
        for s in SIDES:
            slab(v(s*1.13, 0, .06), .16, .15, .02, 0, 2.54, rosewood_deep, .012, 2)
            bar(v(s*1.13, 1.3, .137), (.045, 2.4, .012), brass)
            x = s*.53
            slab(v(x, 0, .045), 1.03, .1, .01, .01, 2.53, rosewood, .008, 1)
            panel(v(x, .56, .095), .74, .72, rosewood_deep)
            shape = [(-.33, 0), (.33, 0)]+[(.33*cos(pi*i/12), .72+.33*sin(pi*i/12)) for i in range(13)]
            o = v(x, 1.2, .095)
            extrude(shape, -.004, .008, night, o)
            path = [o+v(a, b, .01) for a, b in shape]
            for a, b in zip(path, path[1:]+path[:1]):
                if (b-a).length > 1e-6:
                    rod(a, b, .022, honey, 6)
            bar(o+v(0, .52, .01), (.026, 1.03, .024), brass)
            bar(o+v(0, .6, .01), (.65, .026, .022), brass)
            tube([v(s*.075, .98, .095), v(s*.075, .99, .15), v(s*.075, 1.05, .16), v(s*.075, 1.35, .16), v(s*.075, 1.41, .15), v(s*.075, 1.42, .095)],
                 .016, honey, 8)
            bar(v(x, .1, .098), (.94, .13, .01), brass)
        bar(v(0, 1.27, .1), (.03, 2.5, .02), brass)
        slab(v(0, 0, .07), 2.5, .16, .02, 2.5, 2.88, brass, .014, 2)
        slab(v(0, 0, .12), 2.4, .06, .015, 2.545, 2.835, ink, .008, 2)
        for x in (-.95, .95):
            crest(v(x, 2.69, .15), .05)


def ray_shape(r0, r1, w0, w1):
    return [(r0, -w0), (r1-w1, -w1), (r1, 0), (r1-w1, w1), (r0, w0)]


def sunburst():
    """Far wall of the saloon: a locomotive headlamp as a gilded sun."""
    with shifted(z=-18.905):
        flat([v(-3.4, 0), v(3.4, 0), v(3.4, 3.9), v(-3.4, 3.9)], pine, Z)
        extrude([(-3.4, 0), (3.4, 0), (3.4, .15), (-3.4, .15)], 0, .03, rosewood_deep)
        for s in SIDES:
            # Fluted pilasters carry the roof bow at either side.
            x = s*1.78
            slab(v(x, 0, .035), .34, .09, .015, .0, 3.4, rosewood, .01, 2)
            for d in (-.09, 0, .09):
                bar(v(x+d, 1.72, .078), (.03, 2.7, .02), honey)
            slab(v(x, 0, .045), .4, .11, .015, .0, .26, rosewood_deep, .01, 2)
            slab(v(x, 0, .045), .4, .11, .015, 3.12, 3.3, brass, .01, 2)
            panel(v(s*2.5, 2.02), .84, 1.6, jade)
            crest(v(s*2.5, 2.02, .022), .13, honey, wine)
            panel(v(s*2.5, .6), .84, .72, jade)
        c = v(0, 1.64, 0)
        turn(c, Z, [(0, 1.42), (.045, 1.42), (.06, 1.4), (.06, 1.33), (.035, 1.3)], brass, 64)
        turn(c, Z, [(.02, 1.31), (.036, 1.31)], ink, 64)
        ring(c+Z*.05, 1.415, .016, honey, Z, 64)
        for i in range(32):
            a = tau*i/32
            u = radial(a)
            kind = 0 if i % 4 == 0 else (1 if i % 2 == 0 else 2)
            r1, w0, w1, h, tone = ((1.27, .05, .034, .07, honey), (1.17, .042, .028, .06, brass), (1.0, .032, .02, .05, honey))[kind]
            # Ridged ray: two sloping faces meeting on the crown.
            w = Z.cross(u)
            base = [(r0, k) for r0, k in ray_shape(.6, r1, w0, w1)]
            low = [c+u*p+w*q+Z*.034 for p, q in base]
            crown = [c+u*.6+Z*h, c+u*(r1-w1*1.4)+Z*h]
            pts = low+crown
            add(pts, [(0, 1, 6, 5), (1, 2, 6), (2, 3, 6), (3, 4, 5, 6)], tone)
        turn(c, Z, [(.03, .74), (.075, .74), (.1, .71), (.1, .655), (.08, .64)], honey, 48)
        for i in range(32):
            ball(c+radial(tau*(i+.5)/32)*.685+Z*.105, .017, brass, 6)
        turn(c, Z, [(.05, .65), (.085, .65), (.115, .61), (.125, .5)], wine, 48)
        ring(c+Z*.118, .575, .009, honey, Z, 48)
        for s in SIDES:
            crest(c+v(0, s*.36, .125), .06)
    # Full curtains close the two window corners against this wall.
    for s in SIDES:
        with on_wall(s, -18.0):
            x = -s*.72
            for i in range(6):
                k = x+(i-2.5)*.05
                z = .105 if i % 2 else .075
                tube([v(k, 2.79, z), v(k-.004, 2.0, z+.01), v(k+.006*(i-2.5), 1.07, z)], .036, ruby if i % 2 else ruby_deep, 7)


def fittings():
    portal()
    platform_doors()
    commit("MailFittings")
    sunburst()
    commit("SaloonFittings")


# ------------------------------------------------------------ Saloon pieces
def sofa(length=2.1):
    """Channel-backed banquette in wall space, front edge at z = 1.12."""
    half = length*.5
    slab(v(0, 0, .6), length-.1, .9, .03, 0, .1, ink, .01, 2)
    slab(v(0, 0, .6), length-.04, .98, .04, .09, .26, rosewood, .012, 3)
    slab(v(0, 0, .6), length-.02, 1.0, .05, .245, .28, honey, .01, 3)
    for i in range(7):
        x = (i-3)*.27
        bar(v(x, .175, 1.092), (.17, .085, .012), rosewood_deep)
        if i < 6:
            bar(v(x+.135, .175, 1.094), (.02, .12, .014), brass)
    inner = half-.17
    for i in range(3):
        w = inner*2/3
        cushion(v((i-1)*w, .275, .7), w-.008, .82, .21, ruby, .06, .022)
    # Back: upright rolls that rise toward the middle.
    n = 13
    w = inner*2/n
    crown = lambda x: 1.02+.16*cos(x/inner*pi/2)**.8 if abs(x) < inner else 1.02
    for i in range(n):
        x = (i-(n-1)*.5)*w
        h = crown(x)
        rows = []
        for y, z, k in ((.42, .345, .9), (.6, .36, 1), (h-.2, .3, 1), (h-.1, .275, .98), (h-.05, .255, .88), (h-.018, .24, .66), (h, .225, .3)):
            rows.append([v(x+w*.51*k*cos(tau*j/14), y, z+.085*k*sin(tau*j/14)) for j in range(14)])
        sweep([r[::-1] for r in rows], ruby if i % 2 == 0 else ruby_deep)
    shape = [(-half+.02, .1), (half-.02, .1), (half-.02, .98)]+[(inner*(1-2*j/16), crown(inner*(1-2*j/16)*.999)+.012) for j in range(17)]+[(-half+.02, .98)]
    extrude(shape, .145, .215, rosewood)
    tube([v(-half+.02, .985, .19)]+[v(-inner+inner*2*j/16, crown((-inner+inner*2*j/16)*.999)+.02, .19) for j in range(17)]+[v(half-.02, .985, .19)], .022, honey, 7)
    # Rolled arms with gilded rosettes.
    for s in SIDES:
        x = s*(half-.085)
        slab(v(x, 0, .62), .15, .9, .04, .255, .6, ruby_deep, .02, 3)
        turn(v(x, .62, .18), Z, [(0, .09), (.02, .1), (.88, .1), (.905, .088)], ruby, 16)
        disk(v(x, .62, 1.088), .07, .02, honey, Z, 16)
        disk(v(x, .62, 1.1), .032, .02, brass, Z, 10)
        bar(v(x, .43, 1.075), (.06, .24, .018), honey)
    commit("Sofa")


def table():
    """Corner table with a pleated lamp and a cup, in wall space."""
    o = v(0, 0, .5)
    turn(o, Y, [(0, .17), (.025, .175), (.045, .15), (.07, .06), (.11, .04), (.36, .034), (.4, .055), (.44, .034), (.66, .04), (.7, .12), (.715, .14)], brass, 18)
    slab(o, .56, .66, .1, .71, .75, rosewood, .012, 5)
    slab(o, .575, .675, .105, .72, .738, honey, .005, 5)
    slab(o, .47, .57, .07, .745, .756, wine_deep, .003, 5)
    foot = v(0, .755, .38)
    turn(foot, Y, [(0, .085), (.012, .088), (.03, .06), (.045, .028), (.09, .022), (.115, .04), (.14, .024), (.27, .018), (.3, .03)], honey, 16)
    # Pleated shade: lit cloth between two gilt hoops.
    n = 32
    rows = []
    for y, r in ((.235, .165), (.25, .172), (.44, .095), (.452, .085)):
        rows.append([foot+v(0, y, 0)+radial(-tau*i/n, X, Z)*(r+(.006 if i % 2 else -.004)) for i in range(n)])
    sweep(rows, shade)
    ring(foot+Y*.24, .17, .011, honey, Y, 20)
    ring(foot+Y*.446, .094, .009, honey, Y, 16)
    ball(foot+Y*.475, .022, honey, 8)
    for i in range(12):
        p = foot+radial(tau*i/12, X, Z)*.17+Y*.23
        ball(p-Y*.014, .009, honey, 4)
    cup = v(.1, .755, .68)
    turn(cup, Y, [(0, .04), (.006, .068), (.014, .072), (.012, .05)], cream, 16)
    turn(cup+Y*.01, Y, [(0, .022), (.02, .034), (.055, .043), (.055, .038), (.045, .034)], jade, 14)
    commit("LampTable")


# ---------------------------------------------------------------- Drive cam
def drive_cam():
    """Conductor's Cam: a toothed wheel with an eccentric bearing on both faces."""
    n = 12
    pts = []
    for i in range(n):
        for a, r in ((-.5, .222), (-.3, .228), (-.2, .282), (.2, .282), (.3, .228), (.5, .222)):
            if a < .5:
                t = tau*(i+a)/n
                pts.append((r*sin(t), r*cos(t)))
    e = .008
    ccw = pts[::-1]
    sweep([[v(x*k, y*k, z) for x, y in ccw] for z, k in ((-.043, .965), (-.036, 1), (.036, 1), (.043, .965))], brass)
    for s in SIDES:
        with moved(lambda p: v(p.x*s, p.y, p.z*s)):
            turn(O, Z, [(.03, .212), (.056, .212), (.066, .2), (.056, .186), (.03, .186)], honey, 36)
            turn(O, Z, [(.03, .19), (.05, .19), (.056, .18)], pine, 36)
            ring(Z*.056, .172, .005, honey, Z, 32)
            hub = v(0, .054, .05)
            turn(hub, Z, [(0, .108), (.03, .106), (.046, .092), (.046, .08), (.03, .076)], honey, 28)
            turn(hub, Z, [(0, .08), (.036, .078)], ink, 24)
            turn(hub, Z, [(.03, .052), (.05, .048), (.064, .034), (.07, .012)], mint_lamp, 20)
            ring(hub+Z*.036, .058, .007, brass, Z, 20)
            for i in range(3):
                x = (i-1)*.06
                extrude([(-.026, -.034), (-.002, -.034), (.026, .034), (.002, .034)], 0, .012, mint_lamp, v(x, -.098, .055))
            for i in range(8):
                p = radial(tau*(i+.5)/8)*.2
                ball(p+Z*.064, .008, brass, 5)
    commit("DriveCam")


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for build in (mail_bay, saloon_bay, loads, trolley, gate, fittings, sofa, table, drive_cam):
        build()
    bpy.ops.export_scene.gltf(filepath=str(kit.OUT/"velvet_carriage.glb"), export_format="GLB", export_yup=True,
        export_materials="EXPORT", export_normals=True, export_texcoords=False, export_animations=False,
        export_cameras=False, export_lights=False, export_vertex_color="NAME", export_vertex_color_name="Tint")
