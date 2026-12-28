"""Rebuilt trim of the Aurora hall: south pavilion, terrace lamp, valley
balustrade, barometer and flower box.

Run with Blender --background --factory-startup --python this_file.py.
Authored in Godot metres (+Y up, +Z front) with the atelier.gd palette. That
script folds each part into one vertex-coloured surface: "Lantern glass" and
"Snow" get their own finish, bright emission becomes lamplight, metal brass.
"""
import sys
from math import cos, sin, pi, tau
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
from hero_foundry_orbital_express_aurora_w2 import (
    O, X, Y, Z, v, commit, export, radial, sweep, turn, disk, rod, tube,
    ball, chance, rough, curve, material, cuboid, fan, prism)

SIDES = (-1, 1)
gold = material("Terrace gold", "efa542", .55, .26)
edge = material("Terrace champagne", "ffdd87", .55, .26)
bronze = material("Terrace bronze", "965127", .55, .26)
ink = material("Terrace ink", "112942", .05, .5)
blue = material("Terrace blue", "145775", .05, .5)
teal = material("Terrace teal", "12646c", .05, .5)
teal_deep = material("Terrace teal shade", "0c444f", .05, .5)
wine = material("Pavilion burgundy", "752038", .05, .5)
wine_deep = material("Pavilion burgundy shade", "511329", .05, .5)
cream = material("Terrace porcelain", "fff3da", .05, .4)
dial = material("Lit dial", "f0ddb4", .0, .3, 2)
stone = material("Pavilion stone", "c1a790", .05, .6)
ruby = material("Terrace ruby", "c4263f", .05, .5)
orange = material("Signal orange", "ff7627", .05, .5)
snow = material("Snow", "daefff", .0, .8)
glass = material("Lantern glass", "ffde84", .0, .3, 2)
amber = material("Salon amber", "f58a34", .0, .3, 2)
honey = material("Salon honey", "ffb255", .0, .3, 2)
candle = material("Salon candlelight", "ffd98c", .0, .3, 2)
frost_low = material("Passage dusk", "1f5f9c", .0, .3, 2)
frost_mid = material("Passage ice", "3f9cc9", .0, .3, 2)
frost_high = material("Passage frost", "8fdcea", .0, .3, 2)
gem = material("Diamond aqua", "7ff0e6", .0, .3, 2)
leaf_mid = material("Cyclamen leaf", "2f7a55", .0, .7)
leaf_dark = material("Cyclamen leaf shade", "1c5247", .0, .7)
leaf_pale = material("Cyclamen marbling", "8fc49a", .0, .7)
petals = [material("Cyclamen crimson", "c81f55", .0, .6), material("Cyclamen rose", "f0659f", .0, .6),
          material("Cyclamen blush", "ffd0e0", .0, .6)]
throats = [material("Cyclamen crimson throat", "7d1038", .0, .6), material("Cyclamen rose throat", "b92a68", .0, .6),
           material("Cyclamen blush throat", "ee7fae", .0, .6)]


# ------------------------------------------------------------------- Shapes
def solid(rows, paint, closed=False, caps=True):
    """Sweep whose faces point outwards however the outline was drawn."""
    n, count = len(rows[0]), len(rows)
    c = sum((p for r in rows for p in r), O)/(n*count)
    volume = 0
    for j in range(count if closed else count-1):
        for i in range(n):
            a, b, d = rows[j][i]-c, rows[j][(i+1) % n]-c, rows[(j+1) % count][i]-c
            volume += a.dot(b.cross(d))
    sweep(rows if volume > 0 else [list(reversed(r)) for r in rows], paint, closed, caps)


def flat(points, paint, out):
    """Single face whose front looks towards out."""
    normal = sum(((a-points[0]).cross(b-points[0]) for a, b in zip(points[1:], points[2:])), O)
    fan(points if normal.dot(out) > 0 else points[::-1], paint)


def plan(w, d, r, y, n=3):
    """Rounded rectangle at height y."""
    pts = []
    for k, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(n+1):
            a = (k+i/n)*pi/2
            pts.append(v(sx*(w/2-r)+r*cos(a), y, sz*(d/2-r)+r*sin(a)))
    return pts


def stack(c, steps, paint, r=.012, n=2):
    """Moulded block: (y, width, depth) steps with rounded corners."""
    solid([[c+p for p in plan(w, d, min(r, w*.4, d*.4), y, n)] for y, w, d in steps], paint)


def slab(c, w, d, y0, y1, paint, r=.02, cut=.01, n=3):
    stack(c, [(y0, w-2*cut, d-2*cut), (y0+cut, w, d), (y1-cut, w, d), (y1, w-2*cut, d-2*cut)], paint, r, n)


def hoop(c, r, wire, paint, axis=Z, n=32, sides=4):
    turn(c, axis, [(wire*sin(tau*i/sides), r+wire*cos(tau*i/sides)) for i in range(sides)], paint, n, True)


def arched(half, height, drop=0.0, n=12):
    """Outline (u, up) of an opening with a round head."""
    return [(-half, -drop), (half, -drop)]+[(half*cos(pi*i/n), height+half*sin(pi*i/n)) for i in range(n+1)]


def frame(o, u, inner, outer, z0, z1, paint, slope=0.0):
    n = u.cross(Y)
    rows = [[o+u*a+Y*b+n*z0, o+u*a+Y*b+n*(z1-slope), o+u*c+Y*d+n*z1, o+u*c+Y*d+n*z0]
            for (a, b), (c, d) in zip(inner, outer)]
    if inner[0][1] == inner[1][1] == outer[0][1] == outer[1][1]:
        # A doorway without a sill. Cap the two jambs individually instead
        # of folding a zero-height threshold back over itself.
        solid(rows[1:] + rows[:1], paint)
    else:
        solid(rows, paint, True)


def pane(o, u, shape, z, paint):
    n = u.cross(Y)
    flat([o+u*a+Y*b+n*z for a, b in shape], paint, n)


def star(c, r, n, bright, dark, points=8, thick=.02):
    """Compass star folded up from the plane, the long points on the axes."""
    u = Y.cross(n)
    for i in range(points):
        ray = radial(tau*i/points, u, Y)
        side = radial(tau*i/points+pi/2, u, Y)
        tip = c+ray*r*(1 if i % 2 == 0 else .6)
        root = c+ray*r*.27
        flat([c+n*thick, root-side*r*.115, tip], dark, n)
        flat([c+n*thick, tip, root+side*r*.115], bright, n)


# ------------------------------------------------------------ Terrace lamp
def lamp():
    """Sibling of the Midnight Express lantern: .52 m tall from its foot, with
    a snow-dusted hood and an ice-blue finial."""
    k, n = .85, 12
    at = lambda h: Y*h*k
    # A single turned profile with open joints under the next band. The
    # six glazing bars land on actual vertices of the twelve-sided glass.
    def band(profile, paint):
        sweep([[at(h)+radial(-tau*i/n, X, Z)*(k*r) for i in range(n)]
               for h, r in profile], paint, caps=False)

    flat([radial(-tau*i/n, X, Z)*(.112*k) for i in range(n)], bronze, -Y)
    band([(0, .112), (.026, .118), (.045, .087)], gold)
    band([(.045, .087), (.09, .048), (.133, .089)], teal)
    band([(.133, .089), (.153, .126), (.174, .12), (.184, .104)], edge)
    band([(.184, .104), (.240, .151), (.305, .170), (.371, .155), (.423, .12)], glass)
    for i in range(6):
        a = radial(tau*i/6, X, Z)
        tube([at(h)+a*(r*k) for h, r in ((.175,.11), (.24,.156), (.305,.176), (.371,.16), (.42,.125))],
             .011*k, bronze, 3)
        # A tiny lozenge rivets each bar to the globe.
        prism([(0,-.036), (.018,0), (0,.036), (-.018,0)], .012, gold, at(.305)+a*.151, Y.cross(a))
    band([(.423,.12), (.404,.170), (.415,.186)], gold)
    band([(.415,.186), (.443,.172), (.477,.122)], blue)
    # Uneven settled snow sits over the dark enamel eave.
    drift = [(.5 + .5*sin(2.8*i+.5))*.028 for i in range(n)]
    sweep([[at(h-drift[i]*weight)+radial(-tau*i/n, X, Z)*(r*k) for i in range(n)]
           for h, r, weight in ((.459,.127,1), (.48,.165,1), (.506,.104,.24), (.522,.042,0))],
          snow, caps=False)
    band([(.522,.042), (.533,.052), (.55,.03)], gold)
    turn(at(.54), Y, [(0,.014), (.023,.036), (.059,.018), (.065,.004)], gem, 6)
    commit("TerraceLamp", crease=.86)


# ------------------------------------------------------------- Balustrade
def post():
    """Newel .967 m tall. The square base closes the joint of two rail runs."""
    stack(O, [(0, .22, .22), (.15, .22, .22), (.17, .19, .19)], ink, .02, 1)
    stack(O, [(.168, .19, .19), (.225, .19, .19), (.262, .13, .13)], bronze, .02, 1)
    stack(O, [(.255, .118, .118), (.83, .118, .118)], teal, .02, 1)
    for n in (Z, -Z):
        u = Y.cross(n)
        flat([n*.0605+u*a+Y*b for a, b in ((0, .36), (.034, .5), (0, .74), (-.034, .5))], gold, n)
    stack(O, [(.75, .122, .122), (.768, .148, .148), (.784, .148, .148), (.802, .122, .122)], gold, .024, 2)
    stack(O, [(.8, .124, .124), (.85, .15, .15), (.88, .186, .186), (.928, .186, .186), (.946, .16, .16),
              (.967, .13, .13)], edge, .03, 2)
    commit("RailPost", crease=.6)


def knob():
    turn(O, Y, [(-.004, .052), (.022, .03), (.05, .055), (.085, .066), (.115, .054), (.138, .016), (.163, .003)],
         gold, 12)
    commit("RailKnob", crease=1.0)


def rail():
    """One metre of kerb, foot rail and moulded handrail along X, centred."""
    def moulding(profile, paint):
        solid([[v(x, y, z) for z, y in profile] for x in (-.5, .5)], paint)

    def mirrored(half):
        return half+[(-z, y) for z, y in reversed(half)]

    moulding(mirrored([(.1, 0), (.1, .135), (.085, .155)]), ink)
    moulding(mirrored([(.08, .15), (.095, .162), (.095, .186), (.07, .202), (.034, .215)]), gold)
    moulding(mirrored([(.028, .738), (.034, .752), (.03, .772)]), bronze)
    moulding(mirrored([(.03, .77), (.036, .796), (.058, .812), (.062, .838), (.05, .862), (.026, .877)]), gold)
    commit("RailSection", crease=.6)


def medallion():
    """Open compass star in its cast ring, 0.477 m above the deck."""
    c = Y*.477
    # The compass is held by two sockets, even on low graphics where the
    # side braces are omitted. Both faces are visible across the well.
    hoop(c, .22, .02, gold, Z, 24)
    for s in SIDES:
        sweep([[c+Y*(s*h)+radial(-s*tau*i/6, X, Z)*r for i in range(6)]
               for h, r in ((.222,.029), (.25,.022), (.278,.037))], teal, caps=False)
        star(c, .216, Z*s, edge, bronze, thick=.026)
        turn(c+Z*s*.012, Z*s, [(0,.047), (.016,.035)], teal, 6)
        turn(c+Z*s*.026, Z*s, [(0,.032), (.019,.009)], gem, 6)
    commit("RailMedallion", crease=.7)


def brace():
    """Scrolled struts from the medallion (x=0) to a post (x=1), scaled along X."""
    c = Y*.477
    for s in SIDES:
        path = curve(v(-.03, s*.05, 0), v(.45, s*.06, 0), v(.62, s*.2, 0), v(1, s*.262, 0), 7)
        solid([[c+p+Y*.015, c+p+Z*.015, c+p-Y*.015, c+p-Z*.015] for p in path], gold if s > 0 else bronze, caps=False)
    solid([[c+v(x, r*cos(tau*i/4), r*sin(tau*i/4)) for i in range(4)]
           for x, r in ((-.03, .011), (.52, .011), (.66, .032), (.8, .011), (1, .011))], gold, caps=False)
    commit("RailBrace", crease=.7)


# ---------------------------------------------------------- South pavilion
FACE = 11.17
BACK = 11.63
U = -X          # to the right for somebody in the hall
OUT = -Z
BAYS = [-10.14, -9.32, -5.61, -1.92, 1.70, 5.67, 9.32, 10.14]
SALON = (-4.55, -2.98)
PORTAL = 3.71


def on(x, y, out=0.0):
    return v(x, y, FACE-out)


def run(profile, x0, x1, paint):
    """Moulding along the wall; profile is (out, y)."""
    solid([[on(x, y, o) for o, y in profile] for x in (x0, x1)], paint)


def block(x0, x1, y0, y1, paint, out=0.0, back=None):
    z0, z1 = FACE-out, BACK if back is None else FACE-back
    cuboid(v((x0+x1)/2, (y0+y1)/2, (z0+z1)/2), x1-x0, y1-y0, z1-z0, paint)


def arch_bay(x, width, half, sill, spring, top, paint, n=12):
    """Wall with an arched opening right through it."""
    if sill > 0:
        block(x-width/2, x+width/2, 0, sill, paint)
    block(x-width/2, x-half, sill, top, paint)
    block(x+half, x+width/2, sill, top, paint)
    pts = [(half*cos(pi*i/n), spring+half*sin(pi*i/n)) for i in range(n+1)]
    for (a, b), (c, d) in zip(pts, pts[1:]):
        flat([on(x+c, d), on(x+a, b), on(x+a, top), on(x+c, top)], paint, OUT)


def raised(x0, x1, y0, y1, trim, field, cut=.05):
    """Raised panel with notched corners inside a rounded brass bead."""
    def shape(e, k):
        a, b, c, d = x0+e, x1-e, y0+e, y1-e
        return [(a+k, c), (b-k, c), (b, c+k), (b, d-k), (b-k, d), (a+k, d), (a, d-k), (a, c+k)]
    # On the narrow mullions the standard inset would cross the centreline.
    inset = min(.045, .24*(x1-x0))
    solid([[on(x, y, o) for x, y in shape(e, cut)] for e, o in
           ((inset, 0), (inset, .012), (min(.075, .33*(x1-x0)), .026))], field)
    solid([[on(x, y, o) for (x, y) in ring] for ring, o in
           ((shape(0, cut), 0), (shape(.004, cut), .02), (shape(.014, cut), .024), (shape(.024, cut), .012),
            (shape(.026, cut), 0))], trim, caps=False)


def drape(x, s, top, bottom, width, z):
    """Tied curtain hanging at one side of a window (s towards the middle)."""
    rows = []
    for j in range(11):
        t = j/10
        y = top+(bottom-top)*t
        pull = 1-.55*max(0, 1-abs(t-.74)/.45)**1.3
        row = []
        for i in range(9):
            f = i/8
            row.append(v(x+s*width*pull*f, y, z-.022*cos(f*pi*6)*(.6+.4*pull)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(8):
            flat([a[i], a[i+1], b[i+1], b[i]], wine if i % 2 else ruby, OUT)
    y = top+(bottom-top)*.74
    tube([v(x, y+.05, z-.03), v(x+s*width*.25, y, z-.045), v(x+s*width*.47, y-.03, z-.03)], .018, edge, 5)


def salon_window(x):
    half, sill, spring = .6, 1.02, 2.39
    o = on(x, sill)
    h = spring-sill
    # Lamplight pools in the middle of the room behind the glass.
    for k, paint, z in ((1, amber, .33), (.8, honey, .325), (.55, candle, .32)):
        pane(o+Y*h*.16*(1-k), U, [(a*k, b*k) for a, b in arched(half, h)], -z, paint)
    for s in SIDES:
        drape(x-s*half, s, spring+half*.72, sill+.03, .4, FACE+.27)
    swag = [v(x-half+2*half*i/12, spring-.05-.1*sin(pi*(i % 6)/6), FACE+.235) for i in range(13)]
    for i in range(12):
        a, b = swag[i], swag[i+1]
        top = lambda p: spring+(max(0, (half-.01)**2-(p.x-x)**2))**.5
        flat([a, b, v(b.x, top(b), b.z+.02), v(a.x, top(a), a.z+.02)], ruby if i % 2 else wine, OUT)
    tube(swag, .014, edge, 5)
    # A shaded table lamp on the inside of the sill.
    turn(v(x, sill+.03, FACE+.27), Y, [(0, .07), (.02, .07), (.04, .02), (.2, .016)], bronze, 10)
    turn(v(x, sill+.2, FACE+.27), Y, [(0, .13), (.17, .07)], amber, 12)
    # Deep reveal, stepped surround, glazing bars and fanlight.
    frame(o, U, arched(half-.02, h, -.02), arched(half+.01, h, .01), -.4, .004, stone)
    frame(o, U, arched(half-.004, h, -.004), arched(half+.05, h, .03), -.01, .055, gold, .02)
    frame(o, U, arched(half+.046, h, .03), arched(half+.086, h, .05), -.01, .03, edge, -.012)
    bar_z = FACE+.19
    cuboid(v(x, sill+(h+half)*.5, bar_z), .038, h+half, .045, gold)
    for y in (sill+h*.5, spring):
        cuboid(v(x, y, bar_z), half*2, .034 if y < spring else .05, .045, gold)
    for a in (pi*.25, pi*.75):
        rod(v(x, spring, bar_z), v(x+cos(a)*half, spring+sin(a)*half, bar_z), .014, gold, 5)
    tube([v(x+cos(pi*i/12)*half*.5, spring+sin(pi*i/12)*half*.5, bar_z) for i in range(13)], .014, gold, 5)
    # Keystone and a bracketed sill holding a little snow.
    solid([[on(x+a*k, spring+b, z) for a, b in ((-.055, .55), (.055, .55), (.095, .82), (-.095, .82))]
           for z, k in ((0, 1), (.075, 1), (.09, .8))], edge)
    prism([(0, .63), (.028, .69), (0, .75), (-.028, .69)], .02, gem, on(x, spring, .092), U, Y)
    solid([[on(a, y, o) for o, y in ((0, sill-.09), (.05, sill-.085), (.075, sill-.05), (.12, sill-.04),
                                     (.12, sill-.008), (0, sill+.004))] for a in (x-half-.1, x+half+.1)], edge)
    solid([[on(x+a, sill+y*k, o) for o, y in ((-.02, -.01), (.105, -.01), (.11, .02), (.06, .046), (-.02, .05))]
           for a, k in ((-half-.06, .3), (-half*.7, .9), (-half*.2, .7), (half*.35, 1), (half*.8, .8), (half+.06, .25))], snow)


def portal():
    """Frosted garden doors behind the Arctic beacon."""
    half, spring = .92, 1.72
    o = on(PORTAL, 0)
    for k, paint, z in ((1, frost_low, .33), (.78, frost_mid, .325), (.5, frost_high, .32)):
        pane(o+Y*(1-k)*.95, U, [(a*k, b*k) for a, b in arched(half, spring)], -z, paint)
    # Fir silhouettes in the light of the passage.
    for x, h, w in ((-.62, 1.15, .3), (-.2, .8, .22), (.33, 1.0, .27), (.7, 1.35, .3)):
        for k in range(3):
            y = .18+h*k*.24
            r = w*(1-k*.24)
            flat([on(PORTAL-x-r, y, -.31+k*.002), on(PORTAL-x+r, y, -.31+k*.002), on(PORTAL-x, y+h*.46, -.31+k*.002)],
                 ink, OUT)
    pane(o, U, [(-half, 0), (half, 0), (half, .2), (.3, .27), (-.3, .2), (-half, .28)], -.305, snow)
    frame(o, U, arched(half-.02, spring, 0), arched(half+.01, spring, .0), -.4, .004, stone)
    frame(o, U, arched(half-.004, spring, 0), arched(half+.075, spring, 0), -.01, .06, gold, .024)
    frame(o, U, arched(half+.07, spring, 0), arched(half+.12, spring, 0), -.01, .032, edge, -.014)
    z = FACE+.17
    for s in SIDES:
        # Two leaves: stiles, a panelled foot and glazing bars.
        for a, w, top in ((.032, .05, spring+half-.01), (half-.03, .06, spring)):
            cuboid(v(PORTAL+s*a, top/2, z), w, top, .055, blue)
        m = PORTAL+s*half*.5
        cuboid(v(m, .3, z), half-.06, .52, .05, blue)
        solid([[v(m+a*k, .3+b*k, d) for a, b in ((-.3, -.17), (.3, -.17), (.3, .17), (-.3, .17))]
               for d, k in ((z-.02, 1), (z-.034, 1), (z-.044, .86))], teal)
        for y in (.58, 1.15, spring):
            cuboid(v(m, y, z), half-.06, .05, .055, gold)
        cuboid(v(m, 1.15, z), .032, 1.15, .045, gold)
        rod(v(PORTAL+s*.075, .95, z-.07), v(PORTAL+s*.075, 1.3, z-.07), .016, edge, 8)
        for y in (.97, 1.28):
            rod(v(PORTAL+s*.075, y, z-.07), v(PORTAL+s*.05, y, z-.02), .012, edge, 6)
    for i in range(1, 6):
        a = pi*i/6
        rod(v(PORTAL, spring, z), v(PORTAL+cos(a)*half, spring+sin(a)*half, z), .015, gold, 5)
    tube([v(PORTAL+cos(pi*i/14)*half*.48, spring+sin(pi*i/14)*half*.48, z) for i in range(15)], .016, gold, 5)
    solid([[on(PORTAL+a*k, spring+b, d) for a, b in ((-.06, half-.06), (.06, half-.06), (.1, half+.17), (-.1, half+.17))]
           for d, k in ((0, 1), (.08, 1), (.095, .8))], edge)


def sunburst(x):
    """Blind arch with a gilt sun over the station counter."""
    half, foot, spring = 1.02, 1.12, 2.42
    o = on(x, foot)
    h = spring-foot
    solid([[p+OUT*z for p in [on(x+a, foot+b) for a, b in arched(half, h, 0, 16)]] for z in (0, .008)], wine_deep)
    frame(o, U, arched(half-.01, h, 0, 16), arched(half+.06, h, .0, 16), 0, .05, gold, .02)
    frame(o, U, arched(half+.055, h, 0, 16), arched(half+.1, h, .0, 16), 0, .028, edge, -.012)
    run([(0, spring-.045), (.05, spring-.04), (.062, spring), (.05, spring+.04), (0, spring+.045)], x-half, x+half, gold)
    c = on(x, spring+.03)
    for i in range(1, 16):
        a = pi*i/16
        ray, side = radial(a), radial(a+pi/2)
        r = .9 if i % 2 == 0 else .68
        root, wide = c+ray*.27, c+ray*r*.72
        ridge = wide+OUT*.045
        tip = c+ray*r+OUT*.01
        w = .05
        for s, paint in ((-1, bronze if i % 2 else gold), (1, gold if i % 2 else edge)):
            flat([root+OUT*.02, wide+side*s*w+OUT*.009, ridge], paint, OUT)
            flat([wide+side*s*w+OUT*.009, tip, ridge], paint, OUT)
    solid([[c+radial(pi*i/12)*r+OUT*z for i in range(13)] for z, r in ((0, .27), (.05, .27), (.075, .22), (.09, .1))], edge)
    hoop_path = [c+radial(pi*i/14)*.3+OUT*.05 for i in range(15)]
    tube(hoop_path, .018, bronze, 5)
    for s in SIDES:
        raised(x+s*.5-.44, x+s*.5+.44, foot+.05, spring-.1, gold, wine)


def pilaster(x):
    """Fluted pilaster .29 m wide, front at z = 10.86, from floor to frieze."""
    c = v(x, 0, FACE-.13)
    d = .3
    stack(c, [(0, .286, d), (.2, .286, d), (.215, .27, d-.02)], ink, .012)
    stack(c, [(.21, .28, d), (.235, .288, d), (.262, .288, d), (.29, .25, d-.03), (.31, .262, d-.02), (.335, .236, d-.045)], gold, .012)
    shaft = d-.07
    front = c+OUT*shaft/2
    stack(c, [(.33, .22, shaft), (3.28, .22, shaft)], blue, .014)
    for a in (-.066, 0, .066):
        # Reeds between flutes, with a drop at either end.
        rod(front+v(a, 1.06, -.002), front+v(a, 3.1, -.002), .019, gold, 6)
        rod(front+v(a, .42, -.002), front+v(a, .8, -.002), .019, gold, 6)
        for y in (.42, .8, 1.06, 3.1):
            ball(front+v(a, y, -.002), .026, edge, 6)
    stack(c, [(.855, .24, shaft+.02), (.875, .282, shaft+.055), (.945, .282, shaft+.055), (.97, .24, shaft+.02)], gold, .012)
    prism([(0, .87), (.05, .91), (0, .95), (-.05, .91)], .016, gem, front+OUT*.03, U, Y)
    # Capital: necking, a palmette fan and the abacus.
    stack(c, [(3.2, .23, shaft+.01), (3.215, .262, shaft+.04), (3.24, .262, shaft+.04), (3.255, .23, shaft+.01)], edge, .012)
    stack(c, [(3.25, .22, shaft), (3.4, .235, shaft+.012), (3.5, .275, shaft+.05)], teal, .012)
    for i in range(5):
        a = pi*(i+.5)/5
        tip = front+v(cos(a)*.105, 3.275+sin(a)*.175, -.012)
        tube([front+v(cos(a)*.02, 3.275, -.012), front.lerp(tip, .55)+v(0, (3.275+sin(a)*.1)*.45, -.014), tip],
             lambda f: .013+.009*f, edge, 5)
    stack(c, [(3.49, .27, d-.04), (3.505, .288, d), (3.565, .288, d), (3.58, .272, d-.02)], gold, .012)


def wall():
    top = 4.1
    left = SALON[0]-.785
    right = SALON[1]+.785
    block(-10.25, left, 0, top, wine)
    for x in SALON:
        arch_bay(x, 1.57, .6, 1.02, 2.39, top, wine)
        salon_window(x)
    block(right, PORTAL-1.3, 0, top, wine)
    arch_bay(PORTAL, 2.6, .92, 0, 1.72, top, wine)
    portal()
    block(PORTAL+1.3, 10.25, 0, top, wine)
    # Skirting, dado and chair rail stop either side of the passage doors.
    gap = (PORTAL-1.05, PORTAL+1.05)
    for a, b in ((-10.2, gap[0]), (gap[1], 10.2)):
        run([(0, 0), (.06, 0), (.06, .15), (.045, .165), (0, .165)], a, b, ink)
        run([(0, .16), (.058, .16), (.07, .175), (.058, .195), (.02, .205), (0, .205)], a, b, gold)
        run([(0, .855), (.03, .86), (.04, .885), (.075, .9), (.08, .935), (.06, .955), (0, .96)], a, b, gold)
    # Dado panels between the pilasters, clear of doors and passage.
    for a, b, count in ((-5.61, -1.92, 4), (-1.92, 1.70, 4), (1.70, gap[0]-.02, 1), (gap[1]+.02, 5.67, 1)):
        lo, hi = a+(.2 if a in BAYS else .03), b-(.2 if b in BAYS else .03)
        w = (hi-lo)/count
        for i in range(count):
            raised(lo+w*i+.03, lo+w*(i+1)-.03, .27, .79, gold, wine_deep)
    # Upper fields: slim panels beside the arches, and one behind the name board.
    for a, b in ((-5.42, -5.29), (-2.24, -2.11), (-1.73, -1.28), (1.06, 1.51), (1.89, 2.56), (4.86, 5.48)):
        raised(a, b, 1.08, 3.42, edge if b-a > .2 else gold, wine_deep, .05 if b-a > .2 else .02) if b-a > .2 else \
            raised(a, b, 1.08, 3.42, gold, wine, .02)
    raised(2.66, 4.76, 2.94, 3.42, edge, wine_deep)
    sunburst(-.11)
    # Colonnette between the salon windows.
    c = on((SALON[0]+SALON[1])/2, 0, .01)
    turn(c, Y, [(.96, .062), (1.03, .062), (1.06, .04), (1.1, .036), (2.3, .032), (2.33, .05), (2.37, .034),
                (2.44, .066), (2.5, .07), (2.52, .02)], gold, 10)
    ball(c+Y*2.56, .045, edge, 8)
    for x in BAYS:
        pilaster(x)
    # Entablature: architrave, frieze with lozenges, dentils and crown.
    run([(0, 3.57), (.1, 3.57), (.1, 3.6), (.125, 3.615), (.125, 3.655), (.1, 3.67), (0, 3.67)], -10.25, 10.25, gold)
    run([(0, 3.66), (.085, 3.66), (.085, 3.96), (0, 3.96)], -10.25, 10.25, ink)
    for x0, x1 in zip(BAYS, BAYS[1:]):
        if x1-x0 < 1:
            continue
        n = round((x1-x0)/.6)
        for i in range(n):
            c = on(x0+(x1-x0)*(i+.5)/n, 3.815, .086)
            prism([(.12, 0), (0, .055), (-.12, 0), (0, -.055)], .016, gold, c, U, Y)
            prism([(.055, 0), (0, .026), (-.055, 0), (0, -.026)], .026, gem if i % 2 else edge, c, U, Y)
    for x in BAYS:
        stack(v(x, 0, FACE-.1), [(3.575, .27, .26), (3.94, .27, .26)], teal, .01)
        prism([(0, .1), (.07, 0), (0, -.1), (-.07, 0)], .02, edge, v(x, 3.79, FACE-.235), U, Y)
    count = 114
    for i in range(count):
        cuboid(on(-10.25+20.5*(i+.5)/count, 4.0, .08), .1, .07, .16, stone)
    run([(0, 3.95), (.1, 3.95), (.1, 3.965), (0, 3.965)], -10.25, 10.25, gold)
    run([(-.4, 4.035), (.175, 4.035), (.185, 4.06), (.2, 4.1), (.235, 4.15), (.275, 4.185), (.295, 4.215),
         (.295, 4.25), (-.4, 4.25)], -10.3, 10.3, gold)
    # Seamed slate edge of the roof under its snow, with lamp pedestals.
    run([(.265, 4.245), (.265, 4.29), (.07, 4.4), (-.46, 4.42), (-.46, 4.245)], -10.27, 10.27, ink)
    lumps = 96
    rows = []
    for i in range(lumps+1):
        x = -10.28+20.56*i/lumps
        k = .0 if i in (0, lumps) else .5+.5*rough(v(x*1.4, 3, 1))+.25*rough(v(x*4.1, 1, 7))
        lip = .2+.1*k
        low = 4.402-(lip-.07)*.56-.02*k
        rows.append([on(x, y, o) for o, y in ((-.46, 4.4), (lip, low-.012), (lip+.022, low+.035+.02*k),
            (lip-.05, low+.1+.045*k), (-.06, 4.5+.06*k), (-.3, 4.5+.08*k), (-.46, 4.46))])
    solid(rows, snow)
    for x in BAYS:
        c = v(x, 0, 10.968)
        stack(c, [(4.24, .3, .24), (4.5, .3, .24)], ink, .012)
        stack(c, [(4.49, .31, .26), (4.51, .34, .28), (4.555, .34, .28), (4.59, .28, .24)], gold, .014)
    # Short returns at both ends.
    for s in SIDES:
        x = 10.17*s
        c = v(x, 0, 10.69)
        cuboid(c+Y*2.05, .15, 4.1, 1.36, wine)
        stack(c, [(0, .18, 1.38), (.15, .18, 1.38), (.165, .16, 1.37)], ink, .01)
        for y0, y1 in ((.16, .205), (.86, .955), (3.57, 3.67), (4.04, 4.16)):
            stack(c, [(y0, .17, 1.37), (y0+.015, .197, 1.38), (y1-.015, .197, 1.38), (y1, .17, 1.37)], gold, .01)
        stack(c, [(3.66, .17, 1.375), (4.05, .17, 1.375)], ink, .01)
        rows = []
        for i in range(9):
            z = 10.01+1.36*i/8
            k = .3 if i in (0, 8) else 1+.4*rough(v(z*4, s, 0))
            rows.append([v(x+a, y, z) for a, y in ((-.09, 4.15), (.09, 4.15), (.1, 4.15+.04*k), (.05, 4.15+.1*k),
                                                   (-.05, 4.15+.1*k), (-.1, 4.15+.04*k))])
        solid(rows, snow)
        for n in SIDES:
            u = Z*n
            for y0, y1, field in ((.27, .79, wine_deep), (1.04, 3.48, wine_deep)):
                w, h = 1.1, y1-y0
                o = v(x+n*.075, y0, 10.62)
                inner = [(-w/2+.03, .03), (w/2-.03, .03), (w/2-.03, h-.03), (-w/2+.03, h-.03)]
                outer = [(-w/2, 0), (w/2, 0), (w/2, h), (-w/2, h)]
                nrm = u.cross(Y)
                sign = 1 if nrm.x*n > 0 else -1
                frame(o, u*sign, inner, outer, -.004, .016, gold)
                pane(o, u*sign, inner, .004, field)
    commit("SouthWall", crease=.6)


# --------------------------------------------------------------- Barometer
DIAL = v(0, 2.016, 0)


def dial_inlay(face, u, n):
    """Enamel landscape and weather key, behind the needle's swept plane."""
    def enamel(points, lift, paint):
        flat([face+u*x+Y*y+n*lift for x, y in points], paint, n)

    # A miniature of the pass in a gold-edged lunette. Build each colour
    # separately so even the snow line holds up at arm's length.
    for r, h, lift, paint in ((.283,.29,0,bronze), (.271,.276,.002,edge), (.258,.261,.004,ink)):
        enamel([(r*cos(pi*i/20), -.261-h*sin(pi*i/20)) for i in range(21)], lift, paint)
    for x, w, y, foot, lift, paint in ((-.116,.092,-.317,-.412,.006,blue),
                                       (.123,.086,-.335,-.403,.006,blue),
                                       (.005,.145,-.301,-.457,.010,teal)):
        enamel([(x-w,foot), (x,y), (x+w,foot)], lift, paint)
        enamel([(x,y), (x+w*.52,y+(foot-y)*.52), (x,foot)], lift+.001, teal_deep)
        enamel([(x-w*.38,y+(foot-y)*.38), (x,y), (x+w*.38,y+(foot-y)*.38),
                (x+w*.05,y+(foot-y)*.25), (x-w*.12,y+(foot-y)*.35)], lift+.002, snow)
    for x, y, r in ((-.186,-.312,.019), (-.063,-.299,.012), (.081,-.318,.027), (.188,-.303,.013)):
        star(face+u*x+Y*y+n*.006, r, n, gem, edge, points=4, thick=.003)
    star(face-Y*.472+n*.013, .041, n, edge, gold, thick=.005)

    # Six branches with forked tips, and eight tapered sun rays.
    for i in range(6):
        d = radial(pi*i/3+pi/2, u)
        side = n.cross(d)
        root = face-u*.332-Y*.02+n*.003
        flat([root-side*.007, root+d*.082-side*.006, root+d*.082+side*.006, root+side*.007], blue, n)
        for s in SIDES:
            flat([root+d*.033, root+d*.056+side*s*.025, root+d*.065+side*s*.021, root+d*.049], blue, n)
    sun = face+u*.332-Y*.02
    for i in range(8):
        d = radial(tau*i/8, u)
        tip = sun+d*(.084 if i%2 == 0 else .072)+n*.004
        side = n.cross(d)*.012
        flat([sun+d*.046-side, sun+d*.046+side, tip], gold, n)
    turn(sun, n, [(0,.039), (.006,.039), (.012,.027)], gold, 16)
    # The pointer sweeps towards world +X on both faces.
    cloud = face-X*.058+Y*.342
    for i, (x, y, r) in enumerate(((-.051,0,.039), (.043,.002,.035), (-.004,.020,.052))):
        flat([cloud+u*x+Y*y+n*(.002+i*.001)+radial(tau*j/16,u)*r for j in range(16)], frost_mid, n)
    flat([cloud+u*x+Y*y+n*.005 for x, y in ((-.052,-.039),(.045,-.039),(.045,.002),(-.052,.002))], frost_mid, n)
    for i in range(3):
        p = cloud+u*(i-1)*.043-Y*.051
        flat([p+u*.008, p-u*.010-Y*.039, p-u*.021-Y*.030, p-u*.006], blue, n)


def barometer():
    slab(O, 1.62, 1.34, 0, .13, ink, .12, .018, 5)
    slab(O, 1.56, 1.28, .125, .17, gold, .1, .014, 5)
    slab(O, 1.44, 1.16, .165, .24, blue, .08, .014, 5)
    turn(O, Y, [(.235, .52), (.262, .535), (.3, .535), (.33, .5), (.35, .45)], gold, 32)
    turn(O, Y, [(.34, .47), (.4, .455), (.46, .385), (.52, .33), (.55, .32)], teal, 32)
    turn(O, Y, [(.54, .33), (.56, .352), (.59, .352), (.61, .325)], edge, 32)
    # Fluted column, slightly waisted.
    turn(O, Y, [(.6, .3), (.8, .275), (1.02, .262), (1.14, .27)], teal, 32)
    for i in range(12):
        a = tau*(i+.5)/12
        ray = radial(a, X, Z)
        tube([ray*r+Y*y for y, r in ((.64, .298), (.8, .278), (1.02, .265), (1.11, .27))], .017, gold, 5)
    for s in SIDES:
        c = v(0, .85, s*.292)
        turn(c, Z*s, [(0, .15), (.014, .158), (.03, .15), (.034, .13), (.02, .126)], gold, 28)
        turn(c+Z*s*.016, Z*s, [(0, .13), (.004, .128)], ink, 28)
        star(c+Z*s*.022, .12, Z*s, edge, bronze, thick=.03)
    turn(O, Y, [(1.12, .275), (1.14, .315), (1.17, .32), (1.19, .29), (1.22, .3), (1.265, .4), (1.285, .41),
                (1.315, .4), (1.33, .33)], gold, 32)
    # Two scrolled arms cradle the case.
    for s in SIDES:
        path = [v(s*.3, 1.3, 0)]
        for i in range(9):
            a = -pi*.5+pi*.42*(i+1.5)/9
            path.append(DIAL+v(s*cos(a)*.775, sin(a)*.775, 0))
        end = path[-1]
        for i in range(1, 9):
            a = i*pi*1.5/8
            r = .085*(1-i*.07)
            path.append(end+v(s*(r-r*cos(a)), r*sin(a), 0))
        rows = []
        for i, p in enumerate(path):
            ahead = (path[min(i+1, len(path)-1)]-path[max(i-1, 0)]).normalized()
            n = Z.cross(ahead)
            t = .034-.0008*i
            rows.append([p+n*t+Z*.07, p-n*t+Z*.07, p-n*t-Z*.07, p+n*t-Z*.07])
        solid(rows, gold)
        ball(end+v(s*.085, .0, 0), .05, edge, 10)
    stack(v(0, 0, 0), [(1.3, .34, .3), (1.36, .3, .3)], teal, .04)
    # The aneroid case with a dial on both sides.
    turn(DIAL, Z, [(-.25, .69), (-.225, .719), (-.08, .719), (-.06, .7), (.06, .7), (.08, .719), (.225, .719), (.25, .69)], teal, 48)
    turn(DIAL, Z, [(-.045, .69), (-.045, .716), (.045, .716), (.045, .69)], gold, 48, True)
    for i in range(16):
        ball(DIAL+radial(tau*i/16)*.716, .02, edge, 6)
    for s in SIDES:
        f = DIAL+Z*s*.24
        n = Z*s
        u = Y.cross(n)
        turn(f, n, [(-.02, .7), (.02, .722), (.06, .715), (.095, .68), (.1, .65), (.075, .625), (.05, .618), (0, .618)], gold, 48)
        turn(f, n, [(.03, .628), (.062, .622), (.07, .606), (.03, .6)], edge, 48, True)
        turn(f, n, [(.0, .625), (.045, .622)], dial, 48)
        face = f+n*.049

        def band(r0, r1, a0, a1, paint, lift=0.0, steps=10):
            for i in range(steps):
                a, b = (a0+(a1-a0)*k/steps for k in (i, i+1))
                flat([face+n*lift+radial(a, u)*r0, face+n*lift+radial(b, u)*r0,
                      face+n*lift+radial(b, u)*r1, face+n*lift+radial(a, u)*r1], paint, n)

        # Blue enamel bezel with slotted brass screws. All attachments
        # sit outside the radius of the pointer, on both faces.
        band(.648, .678, 0, tau, teal_deep, .053, 64)
        for i in range(8):
            a = tau*i/8
            d = radial(a, u)
            c = face+d*.663+n*.054
            turn(c, n, [(-.003,.021), (.003,.021), (.008,.016)], edge, 8)
            b = radial(a+.7, u)
            flat([c+n*.009+b*x+n.cross(b)*y for x, y in ((-.014,-.004),(.014,-.004),(.014,.004),(-.014,.004))],
                 bronze, n)
        # Weather scale from storm to fair, over 270 degrees.
        zones = [ink, blue, frost_mid, gold, ruby]
        for i, paint in enumerate(zones):
            band(.47, .515, pi*1.25-pi*1.5*i/5-.012, pi*1.25-pi*1.5*(i+1)/5+.012, paint)
        band(.44, .449, -.21*pi, 1.21*pi, bronze, steps=40)
        band(.121, .13, 0, tau, bronze, steps=32)
        band(.14, .146, 0, tau, gold, steps=32)
        for i in range(16):
            a = tau*i/16
            d = radial(a,u)
            side = radial(a+pi/2,u)*.015
            flat([face+d*.153-side, face+d*(.21 if i%2 == 0 else .18), face+d*.153+side], gold, n)
        for i in range(41):
            a = pi*1.25-pi*1.5*i/40
            ray = radial(a, u)
            long = i % 5 == 0
            side = radial(a+pi/2, u)*(.011 if long else .0055)
            foot = face+ray*(.53 if long else .55)
            tip = face+ray*.592
            flat([foot-side, tip-side, tip+side, foot+side], ink, n)
        dial_inlay(face, u, n)
    # Spindle for the wind cups, with a collar where it leaves the case.
    turn(O, Y, [(2.7, .15), (2.735, .16), (2.77, .13), (2.8, .07), (2.84, .085), (2.87, .05), (3.02, .036)], gold, 20)
    rod(Y*3.0, Y*3.31, .03, edge, 10)
    turn(O, Y, [(3.27, .034), (3.29, .05), (3.32, .05), (3.35, .02), (3.42, .003)], gold, 12)
    # Flagstaff with a swallow-tailed signal pennant.
    pole = v(-.69, 0, -.47)
    turn(pole, Y, [(.165, .07), (.21, .07), (.23, .05), (.3, .042), (.34, .03)], gold, 14)
    rod(pole+Y*.3, pole+Y*3.76, .021, gold, 8)
    turn(pole+Y*3.75, Y, [(0, .022), (.012, .045), (.03, .03), (.05, .048), (.075, .04), (.1, .004)], edge, 12)
    rows = []
    count = 16
    for i in range(count+1):
        t = i/count
        w = .165-.045*t
        c = pole+v(.02+1.2*t, 3.5+.04*sin(t*7.6), .075*sin(9*t)*min(1, t*3))
        rows.append((c+Y*w, c+Y*w*.55, c-Y*w*.55, c-Y*w))
    tail = [rows[-1][0]+X*.1, rows[-1][3]+X*.1]
    for a, b in zip(rows, rows[1:]):
        for k, paint in ((0, gold), (1, orange), (2, gold)):
            fan([a[k], b[k], b[k+1], a[k+1]], paint)
    r = rows[-1]
    mid = rows[-3][1].lerp(rows[-3][2], .5)
    fan([r[0], tail[0], r[1]], gold)
    fan([r[3], r[2], tail[1]], gold)
    commit("Barometer", crease=.6)

    # Needle for both dials, turning about the middle of the case.
    for s in SIDES:
        c = Z*s*.312
        def blade(pts, t, paint):
            solid([[c+v(a, b, z*s) for a, b in pts] for z in (0, t)], paint)
        blade([(-.019, -.17), (.019, -.17), (.011, .43), (-.011, .43)], .012, ink)
        blade([(-.05, .33), (0, .28), (.05, .33), (0, .52)], .014, ruby)
        blade([(-.035, -.21), (.035, -.21), (.025, -.13), (-.025, -.13)], .014, ruby)
        flat([c+v(x,y,.015*s) for x,y in ((0,.316), (.023,.351), (0,.463), (-.023,.351))], edge, Z*s)
        turn(c, Z*s, [(-.03, .05), (.01, .066), (.028, .06), (.034, .045)], gold, 20)
        turn(c, Z*s, [(.034,.045), (.042,.035)], teal_deep, 16)
        turn(c, Z*s, [(.042,.025), (.053,.017), (.056,.006)], gem, 8)
    commit("AneroidNeedle", crease=.6)

    # Three hemispherical cups that catch the wind, hub at the origin.
    turn(O, Y, [(-.075, .04), (-.06, .075), (-.02, .095), (.03, .095), (.07, .07), (.1, .036)], gold, 18)
    hoop(O, .096, .014, edge, Y, 18)
    for i in range(3):
        ray = radial(tau*i/3, X, Z)
        side = ray.cross(Y)
        rod(ray*.07, ray*.42, .017, gold, 8)
        c = ray*.545
        r = .145
        # Leave the mouth open. A capped lathe here reads as a flat white
        # disc when the cups spin past the player.
        def cup(profile, paint):
            sweep([[c+side*h+radial(tau*j/18, ray, Y)*radius for j in range(18)]
                   for h, radius in profile], paint, caps=False)

        angles = [pi*.5*k/6 for k in range(1, 7)]
        outer = [(-r*cos(a), r*sin(a)) for a in angles]
        inner = [(-(r-.016)*cos(a), (r-.016)*sin(a)) for a in reversed(angles)]
        cup(outer, ruby)
        cup([outer[-1], (.003, .156), (.015, .152), (.018, .135), inner[0]], gold)
        cup(inner[:4], wine)
        cup(inner[3:], wine_deep)
        for (h, radius), out in ((outer[0], -side), (inner[-1], side)):
            flat([c+side*h+radial(tau*j/18, ray, Y)*radius for j in range(18)], bronze, out)
        rod(ray*.398, ray*.43, .031, edge, 8)
    commit("WindCups", crease=.7)


# -------------------------------------------------------------- Flower box
def cyclamen(foot, tip, size, k, twist):
    """A nodding bud with five petals swept up and back."""
    path = curve(foot, foot+(tip-foot)*.4+Y*.03, tip+Y*.045, tip, 5)
    tube(path, .0045, throats[0], 3)
    lean = (tip-foot)
    lean = v(lean.x*.5, 0, .35+lean.z).normalized()
    up = (Y+lean*.35).normalized()
    u = up.orthogonal().normalized()
    w = up.cross(u)
    turn(tip-up*size*.12, up, [(0, size*.12), (size*.12, size*.2), (size*.26, size*.17)], throats[k], 6)
    for i in range(5):
        a = tau*i/5+twist
        ray, side = radial(a, u, w), radial(a+pi/2, u, w)
        root = tip+ray*size*.12
        mid = tip+ray*size*.5+up*size*.34
        high = tip+ray*size*.44+up*size*.86+side*size*.12
        half = size*.27
        fan([root, mid-side*half, mid-ray*size*.07], petals[k])
        fan([root, mid-ray*size*.07, mid+side*half], petals[k])
        fan([mid-side*half, high-side*half*.55, high, mid-ray*size*.07], petals[k])
        fan([mid-ray*size*.07, high, high+side*half*.55, mid+side*half], petals[k])
        fan([high-side*half*.55, high+up*size*.17, high], petals[k])
        fan([high, high+up*size*.17, high+side*half*.55], petals[k])


def heart(c, size, out, paint):
    """Heart-shaped leaf with a pale marbled middle."""
    n = (Y*.8+out*.75).normalized()
    side = Y.cross(out).normalized()
    along = side.cross(n)*-1
    if along.dot(out) < 0:
        along = -along
    pts = [(0, -.32), (.3, -.52), (.55, -.25), (.5, .15), (.24, .5), (0, .72), (-.24, .5), (-.5, .15), (-.55, -.25), (-.3, -.52)]
    at = lambda a, b, h: c+side*a*size+along*b*size+n*h*size
    rim = [at(a, b, -.1*abs(a)-.12*max(0, b)) for a, b in pts]
    mid = [at(a*.55, b*.55, .03) for a, b in pts]
    core = at(0, .02, .0)
    for i in range(10):
        j = (i+1) % 10
        fan([rim[i], rim[j], mid[j], mid[i]], paint)
        fan([mid[i], mid[j], core], leaf_pale if i % 2 else paint)


def flower_box():
    """Teal box 1.55 m wide hanging on the front of a railing (z = 0)."""
    w = 1.55
    # The tapered trough hangs clear of the rail bars on two straps.
    solid([[v(s*(w/2-e), y, z) for y, z in ((.035, .062), (.045, .185), (.225, .215), (.225, .055))]
           for s, e in ((-1, .012), (1, .012))], teal)
    for y0, y1, a, b in ((.218, .25, .05, .232), (.028, .05, .056, .2)):
        slab(v(0, 0, (a+b)/2), w+.012, b-a, y0, y1, gold, .012, .007, 2)
    for i in range(4):
        x = (i-1.5)*w/4
        lo, hi = x-w*.105, x+w*.105
        front = lambda a, y, lift: v(a, y, .185+(y-.045)/.18*.03+lift)
        pts = [(lo, .075), (hi, .075), (hi, .195), (lo, .195)]
        solid([[front(a, y, l) for a, y in pts] for l in (-.002, .007)], teal_deep)
        solid([[front(a, y, l) for a, y in ((x-.045, .135), (x, .098), (x+.045, .135), (x, .172))] for l in (.0, .018)], edge)
    for x in (-w*.5+.03, 0, w*.5-.03):
        cuboid(v(x, .135, .208), .03, .215, .022, gold)
    for x in (-w*.3, w*.3):
        cuboid(v(x, .24, .045), .035, .024, .1, gold)
    # Foliage mounds over the rim and trails down in front.
    for i in range(46):
        x = (chance(i, 1)-.5)*w*.95
        z = .075+.15*chance(i, 2)
        out = v((chance(i, 3)-.5)*1.1, 0, .25+1.0*chance(i, 4)).normalized()
        y = .27+.085*chance(i, 5)*(1-(z-.075)/.2)
        heart(v(x, y, z)+out*.025, .085+.035*chance(i, 6), out, leaf_mid if i % 3 else leaf_dark)
    for i in range(12):
        x = (i-5.5)*w/12.4
        heart(v(x, .235+.02*chance(i, 9), .245), .068+.016*chance(i, 7), v(.4*(chance(i, 8)-.5), -.25, 1).normalized(),
              leaf_dark if i % 2 else leaf_mid)
    count = 27
    for i in range(count):
        t = (i+.5)/count-.5
        front = i % 3
        foot = v(t*w*.92, .27, .1+.03*front)
        tip = v(t*w*.98+.03*(chance(i, 11)-.5), .49-.07*front+.06*chance(i, 12), .085+.065*front)
        cyclamen(foot, tip, .112+.016*chance(i, 13), (i*2+i//4) % 3 if i % 5 else 0, i*1.7)
    commit("FlowerBox", crease=1.0)


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for build in (lamp, post, knob, rail, medallion, brace, wall, barometer, flower_box):
        build()
    for obj in bpy.data.objects:
        obj.data.calc_loop_triangles()
        print("PART", obj.name, len(obj.data.loop_triangles), "tris", len(obj.data.materials), "materials",
              [round(d, 3) for d in obj.dimensions])
    export("aurora_terrace_kit")
